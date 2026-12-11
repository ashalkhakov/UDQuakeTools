//
//  UDWolfScriptLanguageServer.m
//  udscript-lsp
//

#import "UDWolfScriptLanguageServer.h"
#import "UDWolfScript.h"
#import "UDWolfScriptWorld.h"

// LSP's CompletionItemKind
enum { UDCompletionFunction = 3, UDCompletionVariable = 6, UDCompletionProperty = 10, UDCompletionClass = 7,
       UDCompletionValue = 12, UDCompletionFile = 17, UDCompletionEnumMember = 20, UDCompletionEvent = 23 };

#pragma mark - Where the cursor is

/// What a script's words say about a place in it, as the parser reads
/// words (COM_ParseExt: separated by white space, a quoted string one word,
/// comments none; "{" and "}" words of their own): how deep in braces it
/// is, the words before it on its line at that depth, and the first word
/// of the statement whose braces it is in ("trigger" in an event's,
/// "attributes" in an AI's attributes).
@interface UDWolfScriptPlace : NSObject
@property (nonatomic) NSInteger depth;
@property (nonatomic) BOOL inStringOrComment;
@property (nonatomic, strong) NSMutableArray<NSString *> *lineWords;
@property (nonatomic, copy) NSString *opener;
/// The words up to @a index in @a text.
+ (instancetype)placeAt:(NSUInteger)index inText:(NSString *)text;
@end

@implementation UDWolfScriptPlace

static BOOL UDIsSpace(unichar c) {
    return c == ' ' || c == '\t' || c == '\r' || c == '\n' || c < ' ';
}

+ (instancetype)placeAt:(NSUInteger)index inText:(NSString *)text {
    UDWolfScriptPlace *place = [[self alloc] init];
    place.lineWords = [NSMutableArray array];
    place.opener = @"";
    NSMutableArray<NSString *> *openers = [NSMutableArray array];
    NSString *statement = @"";      // the first word of the last line with words, at this depth
    NSUInteger i = 0;
    while (i < index) {
        unichar c = [text characterAtIndex:i];
        if (c == '\n') {
            [place.lineWords removeAllObjects];
            i++;
        } else if (UDIsSpace(c)) {
            i++;
        } else if (c == '/' && i + 1 < text.length && [text characterAtIndex:i + 1] == '/') {
            while (i < index && [text characterAtIndex:i] != '\n') i++;
            if (i >= index) { place.inStringOrComment = YES; break; }
        } else if (c == '/' && i + 1 < text.length && [text characterAtIndex:i + 1] == '*') {
            NSRange end = [text rangeOfString:@"*/" options:0 range:NSMakeRange(i + 2, text.length - i - 2)];
            if (end.location == NSNotFound || NSMaxRange(end) > index) { place.inStringOrComment = YES; break; }
            i = NSMaxRange(end);
        } else if (c == '"') {
            NSUInteger close = i + 1;
            while (close < text.length && [text characterAtIndex:close] != '"') close++;
            if (close >= index) { place.inStringOrComment = YES; break; }
            if (place.lineWords.count == 0) statement = [text substringWithRange:NSMakeRange(i + 1, close - i - 1)];
            [place.lineWords addObject:[text substringWithRange:NSMakeRange(i + 1, close - i - 1)]];
            i = close + 1;
        } else {
            NSUInteger end = i;
            while (end < text.length && !UDIsSpace([text characterAtIndex:end])) end++;
            if (end >= index) break;            // the word the cursor is in
            NSString *word = [text substringWithRange:NSMakeRange(i, end - i)];
            if ([word isEqualToString:@"{"]) {
                [openers addObject:statement];
                statement = @"";
                place.depth++;
                [place.lineWords removeAllObjects];
            } else if ([word isEqualToString:@"}"]) {
                if (openers.count > 0) [openers removeLastObject];
                if (place.depth > 0) place.depth--;
                statement = @"";
                [place.lineWords removeAllObjects];
            } else {
                if (place.lineWords.count == 0) statement = word;
                [place.lineWords addObject:word];
            }
            i = end;
        }
    }
    place.opener = openers.lastObject ?: @"";
    return place;
}

/// Whether the words on the line are "trigger …".
- (BOOL)isInTrigger {
    return self.depth == 2 && self.lineWords.count > 0
        && [self.lineWords[0] caseInsensitiveCompare:@"trigger"] == NSOrderedSame;
}

@end

#pragma mark - The server

@interface UDWolfScriptLanguageServer () <UDWolfGameFiles>
@end

@implementation UDWolfScriptLanguageServer {
    /// The scripts read, by their paths' lower case.
    NSMutableDictionary<NSString *, UDWolfScript *> *_scripts;
    /// The maps read (NSNull for none), by their paths' lower case.
    NSMutableDictionary<NSString *, id> *_maps;
    /// What the scripts of a map find, by the map's path's lower case.
    NSMutableDictionary<NSString *, UDWolfScriptWorld *> *_worlds;
    /// The game's sound scripts, read when first asked for.
    UDWolfSoundScripts *_soundScripts;
}

- (instancetype)initWithFileSystem:(idFileSystem *)fileSystem {
    if (!(self = [super initWithName:@"udscript-lsp" fileSystem:fileSystem])) return nil;
    _scripts = [NSMutableDictionary dictionary];
    _maps = [NSMutableDictionary dictionary];
    _worlds = [NSMutableDictionary dictionary];
    [self.connection setRequestAction:@selector(definition:) forMethod:@"textDocument/definition"];
    [self.connection setRequestAction:@selector(completion:) forMethod:@"textDocument/completion"];
    [self.connection setRequestAction:@selector(hover:) forMethod:@"textDocument/hover"];
    return self;
}

- (NSDictionary *)capabilities {
    return @{ @"definitionProvider": @YES, @"hoverProvider": @YES, @"completionProvider": @{} };
}

#pragma mark - Scripts

- (BOOL)readsPath:(NSString *)path {
    return [UDWolfScriptLanguage languageOfPath:path] != nil;
}

/// @a path's script as it is now, read once until it changes; nil, none.
- (UDWolfScript *)scriptOfPath:(NSString *)path {
    NSString *key = path.lowercaseString;
    UDWolfScript *script = _scripts[key];
    if (script != nil) return script;
    UDWolfScriptLanguage *language = [UDWolfScriptLanguage languageOfPath:path];
    NSString *text = language ? [self textOfPath:path] : nil;
    if (text == nil) return nil;
    script = [UDWolfScript scriptOfText:[text dataUsingEncoding:NSUTF8StringEncoding] language:language name:path];
    _scripts[key] = script;
    return script;
}

/// The map's scripts @a path's "trigger" reaches: its own first, then the
/// other of the map's .ai and .script.
- (NSArray<NSString *> *)triggerPathsFromPath:(NSString *)path {
    NSString *base = path.stringByDeletingPathExtension;
    NSString *other = [path.pathExtension caseInsensitiveCompare:@"ai"] == NSOrderedSame
        ? [base stringByAppendingPathExtension:@"script"] : [base stringByAppendingPathExtension:@"ai"];
    return @[ path, other ];
}

- (void)pathDidChange:(NSString *)path {
    [_scripts removeObjectForKey:path.lowercaseString];
    // what a world found may have changed with it: its scripts, sounds, models, maps
    [_worlds removeAllObjects];
    NSString *lower = path.lowercaseString;
    if ([lower hasPrefix:@"sound/scripts/"]) _soundScripts = nil;
    if ([lower hasSuffix:@".bsp"]) [_maps removeObjectForKey:lower];
    if (![self readsPath:path]) return;
    UDWolfScript *script = [self openTextOfDocument:[[self class] URIForPath:path]] ? [self scriptOfPath:path] : nil;
    [self publishProblems:script ? [self problemsOfScript:script path:path] : @[] ofPath:path
                   source:script.language.parserName ?: @""];
}

/// What the game stops at reading @a script, then what it says running it.
- (NSArray<UDConfigProblem *> *)problemsOfScript:(UDWolfScript *)script path:(NSString *)path {
    NSMutableArray<UDConfigProblem *> *problems = [script.problems mutableCopy];
    [problems addObjectsFromArray:[script problemsInWorld:[self worldOfPath:path]]];
    [UDConfigProblem sortStably:problems];
    return problems;
}

#pragma mark - What the scripts find

- (NSData *)wolfContentsOfFile:(NSString *)path {
    NSString *open = [self openTextOfDocument:[[self class] URIForPath:path]];
    return open ? [open dataUsingEncoding:NSUTF8StringEncoding] : [self fileSystemDataOfPath:path];
}

- (BOOL)wolfHasFile:(NSString *)path {
    return [self openTextOfDocument:[[self class] URIForPath:path]] != nil || [self fileSystemHasPath:path];
}

/// The map at @a path (a .bsp), read once; nil for none.
- (UDWolfMap *)mapOfPath:(NSString *)path {
    NSString *key = path.lowercaseString;
    id map = _maps[key];
    if (map == nil) {
        NSData *data = [self fileSystemDataOfPath:path];
        map = (data ? [UDWolfMap mapOfData:data problem:NULL] : nil) ?: [NSNull null];
        _maps[key] = map;
    }
    return map == [NSNull null] ? nil : map;
}

- (UDWolfSoundScripts *)soundScripts {
    if (_soundScripts == nil && self.fileSystem) _soundScripts = [UDWolfSoundScripts soundScriptsOfGameFiles:self];
    return _soundScripts;
}

/// What the script at @a path finds: its map's entities (maps/<map>.bsp),
/// the map's AI script, the game's sound scripts and files; without the
/// game's files, what it says alone.
- (UDWolfScriptWorld *)worldOfPath:(NSString *)path {
    NSString *mapPath = [UDWolfMap mapPathOfScriptPath:path];
    NSString *key = (mapPath ?: path).lowercaseString;
    UDWolfScriptWorld *world = _worlds[key];
    if (world) return world;
    NSString *aiPath = mapPath ? [mapPath.stringByDeletingPathExtension stringByAppendingPathExtension:@"ai"] : nil;
    world = [[UDWolfScriptWorld alloc] initWithFiles:self.fileSystem ? self : nil
                                                 map:mapPath ? [self mapOfPath:mapPath] : nil
                                        soundScripts:self.soundScripts
                                            aiScript:aiPath ? [self scriptOfPath:aiPath] : nil];
    _worlds[key] = world;
    return world;
}

#pragma mark - Positions

/// A Location of @a token in @a path's script.
- (NSDictionary *)locationOfToken:(UDConfigToken *)token inPath:(NSString *)path {
    NSData *data = [[self textOfPath:path] dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *start = [[self class] positionOfByte:token.range.location inData:data];
    return [[self class] locationWithURI:[[self class] URIForPath:path] line:[start[@"line"] integerValue]
                               character:[start[@"character"] integerValue] length:(NSInteger)token.text.length];
}

/// The word (a run of what is not white space) at @a index: its range.
static NSRange UDWordRangeAt(NSString *text, NSUInteger index) {
    NSUInteger from = index, to = index;
    while (from > 0 && !UDIsSpace([text characterAtIndex:from - 1])) from--;
    while (to < text.length && !UDIsSpace([text characterAtIndex:to])) to++;
    return NSMakeRange(from, to - from);
}

#pragma mark - Requests

/// The action whose params the place is in, nil for none.
static UDWolfScriptWord *UDActionOfPlace(UDWolfScriptPlace *place, UDWolfScriptLanguage *language) {
    if (place.inStringOrComment || place.depth != 2 || place.lineWords.count == 0
        || [place.opener caseInsensitiveCompare:@"attributes"] == NSOrderedSame) return nil;
    return [language actionNamed:place.lineWords[0]];
}

/// The UTF-8 offset of @a index in @a text: where a token of a script read from it is.
static NSUInteger UDByteOfIndex(NSString *text, NSUInteger index) {
    return [[text substringToIndex:MIN(index, text.length)] lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
}

/// @a word without the quotes the parser takes away.
static NSString *UDUnquoted(NSString *word) {
    if (word.length >= 2 && [word hasPrefix:@"\""] && [word hasSuffix:@"\""]) return [word substringWithRange:NSMakeRange(1, word.length - 2)];
    return word;
}

/// A completion item, once for its label: @a label put in @a range.
static void UDAddName(NSMutableArray *items, NSMutableSet<NSString *> *seen, NSDictionary *range, NSString *label,
                      NSInteger kind, NSString *detail) {
    if (label.length == 0 || [seen containsObject:label.lowercaseString]) return;
    [seen addObject:label.lowercaseString];
    NSMutableDictionary *item = [@{ @"label": label, @"kind": @(kind) } mutableCopy];
    if (range) item[@"textEdit"] = @{ @"range": range, @"newText": label };
    if (detail.length) item[@"detail"] = detail;
    [items addObject:item];
}

/// The names under @a directory with @a extension: their paths' last parts, without the extension.
- (NSArray<NSString *> *)namesInDirectory:(NSString *)directory extension:(NSString *)extension {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSString *file in [self pathsInDirectory:directory extension:extension]) {
        [names addObject:file.lastPathComponent.stringByDeletingPathExtension];
    }
    return names;
}

/// What @a param can be, as completion items: its words, then the names of what it names.
- (void)addNamesOfParam:(UDWolfScriptParam *)param previous:(NSString *)previous block:(NSString *)block
                  world:(UDWolfScriptWorld *)world language:(UDWolfScriptLanguage *)language
                     to:(NSMutableArray *)items seen:(NSMutableSet<NSString *> *)seen range:(NSDictionary *)range {
    for (NSString *word in param.words) UDAddName(items, seen, range, word, UDCompletionEnumMember, param.name);
    UDWolfScriptParamKind kind = param.kind;
    BOOL targetnames = kind == UDWolfScriptParamMarker || kind == UDWolfScriptParamTarget || kind == UDWolfScriptParamAttached;
    BOOL casts = kind == UDWolfScriptParamCast || kind == UDWolfScriptParamTarget || kind == UDWolfScriptParamScripted;
    BOOL scriptnames = kind == UDWolfScriptParamScripted || kind == UDWolfScriptParamAttached;
    if (casts) {
        for (NSString *name in world.castNames ?: @[]) UDAddName(items, seen, range, name, UDCompletionClass, @"AI character");
    }
    for (UDWolfMapEntity *entity in world.map.entities) {
        NSString *targetname = targetnames ? [entity valueOfField:@"targetname"] : nil;
        if (targetname && (param.classname == nil || [entity.classname isEqualToString:param.classname])) {
            UDAddName(items, seen, range, targetname, UDCompletionVariable, entity.classname);
        }
        NSString *scriptname = scriptnames ? [entity valueOfField:@"scriptname"] : nil;
        if (scriptname) UDAddName(items, seen, range, scriptname, UDCompletionVariable, entity.classname);
    }
    switch (kind) {
        case UDWolfScriptParamItem:
            for (UDWolfItem *item in language.items) UDAddName(items, seen, range, item.classname, UDCompletionValue, item.pickupName);
            break;
        case UDWolfScriptParamSound:
            for (UDWolfSoundScript *sound in world.soundScripts.sounds) {
                UDAddName(items, seen, range, sound.name, UDCompletionValue, [sound.files componentsJoinedByString:@", "]);
            }
            break;
        case UDWolfScriptParamMusic:
            for (NSString *file in [self pathsInDirectory:@"sound/music" extension:@""]) UDAddName(items, seen, range, file, UDCompletionFile, nil);
            break;
        case UDWolfScriptParamCamera:
            for (NSString *name in [self namesInDirectory:@"cameras" extension:@".camera"]) UDAddName(items, seen, range, name, UDCompletionFile, nil);
            break;
        case UDWolfScriptParamMap:
            for (NSString *name in [self namesInDirectory:@"maps" extension:@".bsp"]) UDAddName(items, seen, range, name, UDCompletionFile, nil);
            break;
        case UDWolfScriptParamScriptFile:
            for (NSString *name in [self namesInDirectory:@"maps" extension:@".ai"]) UDAddName(items, seen, range, name, UDCompletionFile, nil);
            for (NSString *name in [self namesInDirectory:@"maps" extension:@".script"]) UDAddName(items, seen, range, name, UDCompletionFile, nil);
            break;
        case UDWolfScriptParamAnimation: {
            NSString *model = block ? [world modelOfCast:block language:language] : nil;
            for (NSString *name in model ? [world animationsOfModel:model].names : @[]) UDAddName(items, seen, range, name, UDCompletionValue, model);
            break;
        }
        case UDWolfScriptParamAnimValue:
            for (NSString *value in previous ? [language valuesOfAnimCondition:previous] ?: @[] : @[]) {
                UDAddName(items, seen, range, value, UDCompletionEnumMember, previous);
            }
            break;
        case UDWolfScriptParamAttribute:
            for (NSString *attribute in language.attributes) UDAddName(items, seen, range, attribute, UDCompletionProperty, nil);
            break;
        default:
            break;
    }
}

/// What @a value of @a param is, in words, nil for nothing known.
- (NSString *)describeValue:(NSString *)value param:(UDWolfScriptParam *)param block:(NSString *)block
                      world:(UDWolfScriptWorld *)world language:(UDWolfScriptLanguage *)language {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    switch (param.kind) {
        case UDWolfScriptParamItem: {
            UDWolfItem *item = [language itemNamed:value];
            if (item) [lines addObject:[NSString stringWithFormat:@"%@: %@ (%@)", item.classname, item.pickupName.length ? item.pickupName : @"no pickup name", item.type]];
            break;
        }
        case UDWolfScriptParamSound: {
            UDWolfSoundScript *sound = [UDWolfSoundScripts nameIsFile:value] ? nil : [world.soundScripts soundNamed:value];
            if (sound) {
                [lines addObject:[NSString stringWithFormat:@"%@, in %@: %@ (%@%@%@)", sound.name, sound.path,
                                  [sound.files componentsJoinedByString:@", "], sound.channel,
                                  sound.toggles.count ? @", " : @"", [sound.toggles componentsJoinedByString:@", "]]];
            }
            break;
        }
        case UDWolfScriptParamAnimation: {
            NSString *model = block ? [world modelOfCast:block language:language] : nil;
            if (model) [lines addObject:[NSString stringWithFormat:@"%@'s model: %@ (models/players/%@/wolfanim.cfg)", block, model, model]];
            break;
        }
        default:
            break;
    }
    if (param.kind == UDWolfScriptParamCast || param.kind == UDWolfScriptParamTarget || param.kind == UDWolfScriptParamScripted) {
        if ([world.castNames containsObject:value]) {
            NSString *model = [world modelOfCast:value language:language];
            [lines addObject:model ? [NSString stringWithFormat:@"An AI character, model %@.", model] : @"An AI character."];
        }
    }
    for (NSString *field in @[ @"targetname", @"scriptname" ]) {
        BOOL names = [field isEqualToString:@"targetname"]
            ? (param.kind == UDWolfScriptParamMarker || param.kind == UDWolfScriptParamTarget || param.kind == UDWolfScriptParamAttached)
            : (param.kind == UDWolfScriptParamScripted || param.kind == UDWolfScriptParamAttached);
        if (!names) continue;
        for (UDWolfMapEntity *entity in [world.map entitiesWithField:field named:value]) {
            NSString *origin = [entity valueOfField:@"origin"];
            [lines addObject:[NSString stringWithFormat:@"A %@'s %@%@.", entity.classname, field,
                              origin ? [NSString stringWithFormat:@", at %@", origin] : @""]];
        }
    }
    return lines.count ? [lines componentsJoinedByString:@"\n"] : nil;
}


static NSDictionary *UDItem(UDWolfScriptWord *word, NSInteger kind) {
    NSMutableDictionary *item = [@{ @"label": word.name, @"kind": @(kind) } mutableCopy];
    if (word.syntax.length > 0) item[@"detail"] = word.syntax;
    if (word.summary.length > 0) item[@"documentation"] = word.summary;
    return item;
}

static NSDictionary *UDNameItem(NSString *name, NSInteger kind) {
    return @{ @"label": name, @"kind": @(kind) };
}

- (id)completion:(NSDictionary *)params {
    NSString *uri = nil;
    NSUInteger index = 0;
    NSString *text = [self textOfPositionParams:params uri:&uri index:&index];
    NSString *path = [[self class] pathForURI:uri];
    UDWolfScriptLanguage *language = path ? [UDWolfScriptLanguage languageOfPath:path] : nil;
    if (text == nil || language == nil) return [NSNull null];
    UDWolfScriptPlace *place = [UDWolfScriptPlace placeAt:index inText:text];

    NSMutableArray *items = [NSMutableArray array];
    if (place.inStringOrComment) {
        // nothing
    } else if (place.depth == 1 && place.lineWords.count == 0) {               // an event
        for (UDWolfScriptWord *word in language.events) [items addObject:UDItem(word, UDCompletionEvent)];
        if (language.kind == UDWolfScriptKindAI) [items addObject:UDNameItem(@"attributes", UDCompletionClass)];
    } else if (place.depth == 1 && language.stateChangeEvent >= 0
               && [language eventNamed:place.lineWords[0]].index == language.stateChangeEvent) {
        for (NSString *state in language.states) [items addObject:UDNameItem(state, UDCompletionEnumMember)];
    } else if (place.depth == 2 && language.kind == UDWolfScriptKindAI
               && [place.opener caseInsensitiveCompare:@"attributes"] == NSOrderedSame) {
        if (place.lineWords.count % 2 == 0) {
            for (NSString *attribute in language.attributes) [items addObject:UDNameItem(attribute, UDCompletionProperty)];
        }
    } else if (place.depth == 2 && place.lineWords.count == 0) {               // an action
        for (UDWolfScriptWord *word in language.actions) [items addObject:UDItem(word, UDCompletionFunction)];
    } else if (place.isInTrigger && place.lineWords.count <= 2) {              // trigger <name> <event>
        NSMutableSet<NSString *> *seen = [NSMutableSet set];
        for (NSString *other in [self triggerPathsFromPath:path]) {
            UDWolfScript *script = [self scriptOfPath:other];
            for (UDWolfScriptBlock *block in script.blocks) {
                if (place.lineWords.count == 1) {
                    if ([seen containsObject:block.name.text.lowercaseString]) continue;
                    [seen addObject:block.name.text.lowercaseString];
                    [items addObject:UDNameItem(block.name.text, UDCompletionClass)];
                } else if ([block.name.text caseInsensitiveCompare:place.lineWords[1]] == NSOrderedSame && block.isRead) {
                    for (UDWolfScriptEvent *event in block.events) {
                        if ([event.name.text caseInsensitiveCompare:@"trigger"] != NSOrderedSame
                            || event.paramsText.length == 0 || [seen containsObject:event.paramsText.lowercaseString]) continue;
                        [seen addObject:event.paramsText.lowercaseString];
                        [items addObject:UDNameItem(event.paramsText, UDCompletionEvent)];
                    }
                }
            }
        }
    } else if (UDActionOfPlace(place, language)) {                              // an action's params
        UDWolfScriptWord *action = UDActionOfPlace(place, language);
        NSArray<NSString *> *tokens = [place.lineWords subarrayWithRange:NSMakeRange(1, place.lineWords.count - 1)];
        NSRange word = UDWordRangeAt(text, index);
        NSUInteger start = MIN(word.location, index);
        NSDictionary *range = @{ @"start": [[self class] positionOfIndex:start inText:text],
                                 @"end": [[self class] positionOfIndex:index inText:text] };
        UDWolfScript *script = [self scriptOfPath:path];
        NSString *block = [script blockAt:UDByteOfIndex(text, index)].name.text;
        UDWolfScriptWorld *world = [self worldOfPath:path];
        NSMutableSet<NSString *> *seen = [NSMutableSet set];
        for (UDWolfScriptParam *param in [action paramsAfterTokens:tokens]) {
            [self addNamesOfParam:param previous:tokens.lastObject block:block world:world language:language
                               to:items seen:seen range:range];
        }
    }
    return @{ @"isIncomplete": @NO, @"items": items };
}

- (id)hover:(NSDictionary *)params {
    NSString *uri = nil;
    NSUInteger index = 0;
    NSString *text = [self textOfPositionParams:params uri:&uri index:&index];
    NSString *path = [[self class] pathForURI:uri];
    UDWolfScriptLanguage *language = path ? [UDWolfScriptLanguage languageOfPath:path] : nil;
    if (text == nil || language == nil) return [NSNull null];
    NSRange range = UDWordRangeAt(text, index);
    if (range.length == 0) return [NSNull null];
    UDWolfScriptPlace *place = [UDWolfScriptPlace placeAt:range.location inText:text];
    if (place.inStringOrComment) return [NSNull null];
    if (place.lineWords.count > 0) return [self hoverOnParam:UDUnquoted([text substringWithRange:range]) place:place
                                                        text:text index:index path:path language:language];

    NSString *name = [text substringWithRange:range];
    UDWolfScriptWord *word = place.depth == 1 ? [language eventNamed:name]
        : place.depth == 2 && [place.opener caseInsensitiveCompare:@"attributes"] != NSOrderedSame ? [language actionNamed:name]
        : nil;
    if (word == nil) return [NSNull null];
    NSString *value = word.syntax.length > 0 ? word.syntax : word.name;
    if (word.summary.length > 0) value = [NSString stringWithFormat:@"%@\n\n%@", value, word.summary];
    return @{ @"contents": @{ @"kind": @"plaintext", @"value": value } };
}

/// The param @a word is of its action's: what it is, what it can be, what it names.
- (id)hoverOnParam:(NSString *)word place:(UDWolfScriptPlace *)place text:(NSString *)text index:(NSUInteger)index
              path:(NSString *)path language:(UDWolfScriptLanguage *)language {
    UDWolfScriptWord *action = UDActionOfPlace(place, language);
    if (action == nil) return [NSNull null];
    NSMutableArray<NSString *> *tokens = [[place.lineWords subarrayWithRange:NSMakeRange(1, place.lineWords.count - 1)] mutableCopy];
    [tokens addObject:word];
    UDWolfScriptParam *param = [action paramsOfTokens:tokens].lastObject;
    if (param == (id)[NSNull null]) return [NSNull null];
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    [lines addObject:[NSString stringWithFormat:@"%@ %@: %@%@", action.name, param.description, param.kindDescription,
                      param.words.count ? [NSString stringWithFormat:@" (or %@)", [param.words componentsJoinedByString:@", "]] : @""]];
    if (param.summary.length) [lines addObject:param.summary];
    UDWolfScript *script = [self scriptOfPath:path];
    NSString *block = [script blockAt:UDByteOfIndex(text, index)].name.text;
    NSString *what = [param hasWord:word] ? nil
        : [self describeValue:word param:param block:block world:[self worldOfPath:path] language:language];
    if (what) [lines addObject:what];
    return @{ @"contents": @{ @"kind": @"plaintext", @"value": [lines componentsJoinedByString:@"\n\n"] } };
}

/// "trigger <name> <event>": the block of that name, in the map's .ai and
/// .script; on its event, that block's "trigger <event>".
- (id)definition:(NSDictionary *)params {
    NSString *uri = nil;
    NSUInteger index = 0;
    NSString *text = [self textOfPositionParams:params uri:&uri index:&index];
    NSString *path = [[self class] pathForURI:uri];
    if (text == nil || path == nil || ![self readsPath:path]) return [NSNull null];
    NSRange range = UDWordRangeAt(text, index);
    if (range.length == 0) return [NSNull null];
    UDWolfScriptPlace *place = [UDWolfScriptPlace placeAt:range.location inText:text];
    if (place.inStringOrComment) return [NSNull null];
    if (!place.isInTrigger || place.lineWords.count > 2) {
        return [self definitionOfParam:UDUnquoted([text substringWithRange:range]) place:place text:text index:index path:path];
    }

    NSString *word = [text substringWithRange:range];
    NSString *name = place.lineWords.count == 1 ? word : place.lineWords[1];
    NSMutableArray *locations = [NSMutableArray array];
    for (NSString *other in [self triggerPathsFromPath:path]) {
        UDWolfScript *script = [self scriptOfPath:other];
        UDWolfScriptBlock *block = [script blockNamed:name];
        if (block == nil) continue;
        if (place.lineWords.count == 1) {
            [locations addObject:[self locationOfToken:block.name inPath:other]];
        } else {
            UDWolfScriptEvent *event = [script eventOfBlock:block named:@"trigger" params:word];
            if (event != nil) [locations addObject:[self locationOfToken:event.name inPath:other]];
        }
    }
    return locations;
}

/// A location at the start of the file @a path, nil where the game has none.
- (NSDictionary *)locationOfFile:(NSString *)path {
    if (![self wolfHasFile:path]) return nil;
    return [[self class] locationWithURI:[[self class] URIForPath:path] line:0 character:0 length:0];
}

/// Where what @a word (a param of the line's action) names is: a character's
/// or an entity's block, a sound script's sound, an animation's line in its
/// model's wolfanim.cfg, a file.
- (id)definitionOfParam:(NSString *)word place:(UDWolfScriptPlace *)place text:(NSString *)text index:(NSUInteger)index
                   path:(NSString *)path {
    UDWolfScriptLanguage *language = [UDWolfScriptLanguage languageOfPath:path];
    UDWolfScriptWord *action = UDActionOfPlace(place, language);
    if (action == nil || place.lineWords.count == 0) return [NSNull null];
    NSMutableArray<NSString *> *tokens = [[place.lineWords subarrayWithRange:NSMakeRange(1, place.lineWords.count - 1)] mutableCopy];
    [tokens addObject:word];
    UDWolfScriptParam *param = [action paramsOfTokens:tokens].lastObject;
    if (param == (id)[NSNull null] || [param hasWord:word]) return [NSNull null];
    UDWolfScriptWorld *world = [self worldOfPath:path];
    NSMutableArray *locations = [NSMutableArray array];
    switch (param.kind) {
        case UDWolfScriptParamCast:
        case UDWolfScriptParamTarget:
        case UDWolfScriptParamScripted:
        case UDWolfScriptParamAttached:
            // the block the game runs for that character or entity, in the map's .ai or .script
            for (NSString *other in [self triggerPathsFromPath:path]) {
                UDWolfScriptBlock *block = [[self scriptOfPath:other] blockNamed:word];
                if (block) [locations addObject:[self locationOfToken:block.name inPath:other]];
            }
            break;
        case UDWolfScriptParamSound: {
            if ([UDWolfSoundScripts nameIsFile:word]) {
                NSDictionary *file = [self locationOfFile:word];
                if (file) [locations addObject:file];
                break;
            }
            UDWolfSoundScript *sound = [world.soundScripts soundNamed:word];
            NSData *data = sound ? [self wolfContentsOfFile:sound.path] : nil;
            if (data) {
                NSDictionary *start = [[self class] positionOfByte:sound.location inData:data];
                [locations addObject:[[self class] locationWithURI:[[self class] URIForPath:sound.path] line:[start[@"line"] integerValue]
                                                         character:[start[@"character"] integerValue] length:(NSInteger)sound.name.length]];
            }
            break;
        }
        case UDWolfScriptParamAnimation: {
            NSString *block = [[self scriptOfPath:path] blockAt:UDByteOfIndex(text, index)].name.text;
            NSString *model = block ? [world modelOfCast:block language:language] : nil;
            NSString *cfg = model ? [NSString stringWithFormat:@"models/players/%@/wolfanim.cfg", model] : nil;
            NSString *config = cfg ? [[NSString alloc] initWithData:[self wolfContentsOfFile:cfg] ?: [NSData data] encoding:NSISOLatin1StringEncoding] : nil;
            NSInteger found = -1, line = 0;
            for (NSString *one in [config componentsSeparatedByString:@"\n"]) {
                NSString *first = [[one stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]
                                   componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet].firstObject;
                if ([first caseInsensitiveCompare:word] == NSOrderedSame) {
                    found = line;
                    break;
                }
                line++;
            }
            if (found >= 0) {
                [locations addObject:[[self class] locationWithURI:[[self class] URIForPath:cfg] line:found character:0 length:(NSInteger)word.length]];
            }
            break;
        }
        case UDWolfScriptParamMusic: {
            NSDictionary *file = word.pathExtension.length ? [self locationOfFile:word]
                : [self locationOfFile:[word stringByAppendingString:@".wav"]] ?: [self locationOfFile:[word stringByAppendingString:@".ogg"]];
            if (file) [locations addObject:file];
            break;
        }
        case UDWolfScriptParamCamera: {
            NSDictionary *file = [self locationOfFile:[NSString stringWithFormat:@"cameras/%@.camera", word.stringByDeletingPathExtension]];
            if (file) [locations addObject:file];
            break;
        }
        case UDWolfScriptParamMap: {
            NSDictionary *file = [self locationOfFile:[NSString stringWithFormat:@"maps/%@.bsp", word]];
            if (file) [locations addObject:file];
            break;
        }
        case UDWolfScriptParamScriptFile: {
            NSString *extension = [action.name isEqualToString:@"aiscriptname"] ? @"ai" : @"script";
            NSDictionary *file = [self locationOfFile:[NSString stringWithFormat:@"maps/%@.%@", word, extension]];
            if (file) [locations addObject:file];
            break;
        }
        default:
            break;
    }
    return locations;
}

@end
