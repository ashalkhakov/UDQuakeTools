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

- (void)pathDidChange:(NSString *)path {
    [_scripts removeObjectForKey:path.lowercaseString];
    // what a world found may have changed with it: its scripts, sounds, models, maps
    [_worlds removeAllObjects];
    if ([UDWolfSoundScripts isSoundScriptPath:path]) _soundScripts = nil;
    if ([UDWolfMap isMapPath:path]) [_maps removeObjectForKey:path.lowercaseString];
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
    NSString *aiPath = mapPath ? [UDWolfMap AIScriptPathOfMapPath:mapPath] : nil;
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

#pragma mark - Requests

/// The UTF-8 offset of @a index in @a text: where a token of a script read from it is.
static NSUInteger UDByteOfIndex(NSString *text, NSUInteger index) {
    return [[text substringToIndex:MIN(index, text.length)] lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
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

/// What @a param can be, as completion items: its words, then the names of what it names.
- (void)addNamesOfParam:(UDWolfScriptParam *)param previous:(NSString *)previous block:(NSString *)block
                  world:(UDWolfScriptWorld *)world language:(UDWolfScriptLanguage *)language
                     to:(NSMutableArray *)items seen:(NSMutableSet<NSString *> *)seen range:(NSDictionary *)range {
    for (NSString *word in param.words) UDAddName(items, seen, range, word, UDCompletionEnumMember, param.name);
    if (param.namesCharacter) {
        for (NSString *name in world.castNames ?: @[]) UDAddName(items, seen, range, name, UDCompletionClass, @"AI character");
    }
    NSArray<NSString *> *fields = param.entityFields;
    if (fields.count > 0) {
        for (UDWolfMapEntity *entity in world.map.entities) {
            if (param.classname != nil && ![entity.classname isEqualToString:param.classname]) continue;
            for (NSString *field in fields) {
                NSString *name = [entity valueOfField:field];
                if (name) UDAddName(items, seen, range, name, UDCompletionVariable, entity.classname);
            }
        }
    }
    if (param.filesFolder) {
        for (NSString *extension in param.filesExtensions) {
            for (NSString *file in [self pathsInDirectory:param.filesFolder extension:extension]) {
                UDAddName(items, seen, range, [param valueOfFile:file], UDCompletionFile, nil);
            }
        }
    }
    switch (param.kind) {
        case UDWolfScriptParamItem:
            for (UDWolfItem *item in language.items) UDAddName(items, seen, range, item.classname, UDCompletionValue, item.pickupName);
            break;
        case UDWolfScriptParamSound:
            for (UDWolfSoundScript *sound in world.soundScripts.sounds) {
                UDAddName(items, seen, range, sound.name, UDCompletionValue, [sound.files componentsJoinedByString:@", "]);
            }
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
            if (model) [lines addObject:[NSString stringWithFormat:@"%@'s model: %@ (%@)", block, model, [UDWolfAnimationConfig pathOfModel:model]]];
            break;
        }
        default:
            break;
    }
    if (param.namesCharacter && [world.castNames containsObject:value]) {
        NSString *model = [world modelOfCast:value language:language];
        [lines addObject:model ? [NSString stringWithFormat:@"An AI character, model %@.", model] : @"An AI character."];
    }
    for (NSString *field in param.entityFields) {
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

/// The script text of @a params' document, its path, its language, and the
/// byte its position is at; nil where it is no script.
- (NSData *)scriptTextOfParams:(NSDictionary *)params path:(NSString **)path language:(UDWolfScriptLanguage **)language
                          byte:(NSUInteger *)byte {
    NSString *uri = nil;
    NSUInteger index = 0;
    NSString *text = [self textOfPositionParams:params uri:&uri index:&index];
    NSString *read = [[self class] pathForURI:uri];
    UDWolfScriptLanguage *of = read ? [UDWolfScriptLanguage languageOfPath:read] : nil;
    if (text == nil || of == nil) return nil;
    *path = read;
    *language = of;
    *byte = UDByteOfIndex(text, index);
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}

- (id)completion:(NSDictionary *)params {
    NSString *path = nil;
    UDWolfScriptLanguage *language = nil;
    NSUInteger byte = 0;
    NSData *data = [self scriptTextOfParams:params path:&path language:&language byte:&byte];
    if (data == nil) return [NSNull null];
    UDWolfScriptPlace *place = [UDWolfScriptPlace placeAt:byte inText:data];

    NSMutableArray *items = [NSMutableArray array];
    UDWolfScriptWord *action = [place actionIn:language];
    if (place.inStringOrComment) {
        // nothing
    } else if (place.depth == 1 && place.lineWords.count == 0) {               // an event
        for (UDWolfScriptWord *word in language.events) [items addObject:UDItem(word, UDCompletionEvent)];
        if (language.kind == UDWolfScriptKindAI) [items addObject:UDNameItem(@"attributes", UDCompletionClass)];
    } else if (place.depth == 1 && language.stateChangeEvent >= 0
               && [language eventNamed:place.lineWords[0]].index == language.stateChangeEvent) {
        for (NSString *state in language.states) [items addObject:UDNameItem(state, UDCompletionEnumMember)];
    } else if (language.kind == UDWolfScriptKindAI && place.isInAttributes) {
        if (place.isAtAttributeName) {
            for (NSString *attribute in language.attributes) [items addObject:UDNameItem(attribute, UDCompletionProperty)];
        }
    } else if (place.depth == 2 && place.lineWords.count == 0) {               // an action
        for (UDWolfScriptWord *word in language.actions) [items addObject:UDItem(word, UDCompletionFunction)];
    } else if (place.isInTrigger && place.lineWords.count <= 2) {              // trigger <name> <event>
        NSMutableSet<NSString *> *seen = [NSMutableSet set];
        for (NSString *other in [UDWolfScriptLanguage triggeredScriptPathsOfPath:path]) {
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
    } else if (action) {                                                        // an action's params
        NSArray<NSString *> *tokens = place.paramTokens;
        NSUInteger start = place.word ? MIN(place.wordRange.location, byte) : byte;
        NSDictionary *range = @{ @"start": [[self class] positionOfByte:start inData:data],
                                 @"end": [[self class] positionOfByte:byte inData:data] };
        UDWolfScript *script = [self scriptOfPath:path];
        NSString *block = [script blockAt:byte].name.text;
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
    NSString *path = nil;
    UDWolfScriptLanguage *language = nil;
    NSUInteger byte = 0;
    NSData *data = [self scriptTextOfParams:params path:&path language:&language byte:&byte];
    if (data == nil) return [NSNull null];
    UDWolfScriptPlace *place = [UDWolfScriptPlace placeOfWordAt:byte inText:data];
    if (place.word == nil || place.inStringOrComment) return [NSNull null];
    if (place.lineWords.count > 0) return [self hoverOnParamAt:place byte:byte path:path language:language];

    NSString *name = place.word;
    UDWolfScriptWord *word = place.depth == 1 ? [language eventNamed:name]
        : place.depth == 2 && !place.isInAttributes ? [language actionNamed:name]
        : nil;
    if (word == nil) return [NSNull null];
    NSString *value = word.syntax.length > 0 ? word.syntax : word.name;
    if (word.summary.length > 0) value = [NSString stringWithFormat:@"%@\n\n%@", value, word.summary];
    return @{ @"contents": @{ @"kind": @"plaintext", @"value": value } };
}

/// The param @a place's word is of its action's: what it is, what it can be, what it names.
- (id)hoverOnParamAt:(UDWolfScriptPlace *)place byte:(NSUInteger)byte path:(NSString *)path
            language:(UDWolfScriptLanguage *)language {
    UDWolfScriptWord *action = [place actionIn:language];
    UDWolfScriptParam *param = [place paramOfWordIn:language];
    if (action == nil || param == nil) return [NSNull null];
    NSString *word = place.word;
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    [lines addObject:[NSString stringWithFormat:@"%@ %@: %@%@", action.name, param.description, param.kindDescription,
                      param.words.count ? [NSString stringWithFormat:@" (or %@)", [param.words componentsJoinedByString:@", "]] : @""]];
    if (param.summary.length) [lines addObject:param.summary];
    NSString *block = [[self scriptOfPath:path] blockAt:byte].name.text;
    NSString *what = [param hasWord:word] ? nil
        : [self describeValue:word param:param block:block world:[self worldOfPath:path] language:language];
    if (what) [lines addObject:what];
    return @{ @"contents": @{ @"kind": @"plaintext", @"value": [lines componentsJoinedByString:@"\n\n"] } };
}

/// "trigger <name> <event>": the block of that name, in the map's .ai and
/// .script; on its event, that block's "trigger <event>".
- (id)definition:(NSDictionary *)params {
    NSString *path = nil;
    UDWolfScriptLanguage *language = nil;
    NSUInteger byte = 0;
    NSData *data = [self scriptTextOfParams:params path:&path language:&language byte:&byte];
    if (data == nil) return [NSNull null];
    UDWolfScriptPlace *place = [UDWolfScriptPlace placeOfWordAt:byte inText:data];
    if (place.word == nil || place.inStringOrComment) return [NSNull null];
    if (!place.isInTrigger || place.lineWords.count > 2) {
        return [self definitionOfParamAt:place byte:byte path:path language:language];
    }

    NSString *word = place.word;
    NSString *name = place.lineWords.count == 1 ? word : place.lineWords[1];
    NSMutableArray *locations = [NSMutableArray array];
    for (NSString *other in [UDWolfScriptLanguage triggeredScriptPathsOfPath:path]) {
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

/// A location of @a length at byte @a location of the file @a path.
- (NSDictionary *)locationOfByte:(NSUInteger)location length:(NSUInteger)length inFile:(NSString *)path data:(NSData *)data {
    NSDictionary *start = [[self class] positionOfByte:location inData:data];
    return [[self class] locationWithURI:[[self class] URIForPath:path] line:[start[@"line"] integerValue]
                               character:[start[@"character"] integerValue] length:(NSInteger)length];
}

/// Where what @a place's word (a param of the line's action) names is: a
/// character's or an entity's block, a sound script's sound, an animation
/// in its model's wolfanim.cfg, a file.
- (id)definitionOfParamAt:(UDWolfScriptPlace *)place byte:(NSUInteger)byte path:(NSString *)path
                 language:(UDWolfScriptLanguage *)language {
    UDWolfScriptParam *param = [place paramOfWordIn:language];
    NSString *word = place.word;
    if (param == nil || [param hasWord:word]) return [NSNull null];
    UDWolfScriptWorld *world = [self worldOfPath:path];
    NSMutableArray *locations = [NSMutableArray array];
    if (param.namesBlock) {
        // the block the game runs for that character or entity, in the map's .ai or .script
        for (NSString *other in [UDWolfScriptLanguage triggeredScriptPathsOfPath:path]) {
            UDWolfScriptBlock *block = [[self scriptOfPath:other] blockNamed:word];
            if (block) [locations addObject:[self locationOfToken:block.name inPath:other]];
        }
        return locations;
    }
    // the file the game looks for: the first there is
    for (NSString *file in [param pathsOfValue:word]) {
        NSDictionary *location = [self locationOfFile:file];
        if (location) {
            [locations addObject:location];
            break;
        }
    }
    if (param.kind == UDWolfScriptParamSound && ![UDWolfSoundScripts nameIsFile:word]) {
        UDWolfSoundScript *sound = [world.soundScripts soundNamed:word];
        NSData *data = sound ? [self wolfContentsOfFile:sound.path] : nil;
        if (data) [locations addObject:[self locationOfByte:sound.location length:sound.name.length inFile:sound.path data:data]];
    } else if (param.kind == UDWolfScriptParamAnimation) {
        NSString *block = [[self scriptOfPath:path] blockAt:byte].name.text;
        NSString *model = block ? [world modelOfCast:block language:language] : nil;
        UDWolfAnimationConfig *config = model ? [world animationsOfModel:model] : nil;
        NSUInteger location = config ? [config locationOfAnimationNamed:word] : NSNotFound;
        NSString *cfg = model ? [UDWolfAnimationConfig pathOfModel:model] : nil;
        NSData *data = location != NSNotFound ? [self wolfContentsOfFile:cfg] : nil;
        if (data) [locations addObject:[self locationOfByte:location length:word.length inFile:cfg data:data]];
    }
    return locations;
}

@end
