//
//  UDEffectLanguageServer.m
//  udscript-lsp
//

#import "UDEffectLanguageServer.h"
#import "UDEffectFile.h"

// LSP's CompletionItemKind
enum { UDCompletionModule = 9, UDCompletionClass = 7, UDCompletionProperty = 10, UDCompletionFile = 17,
       UDCompletionEnumMember = 20 };

/// A word as both games know it: the first's, and which know it.
@interface UDEffectServerWord : NSObject
@property (nonatomic, strong) UDEffectWord *word;
@property (nonatomic, strong) NSMutableArray<UDEffectDialect *> *dialects;
@end

@implementation UDEffectServerWord

/// What it does, and which game alone knows it, if one does.
- (NSString *)documentation {
    NSString *summary = self.word.summary;
    if (self.dialects.count == 1) {
        summary = [NSString stringWithFormat:@"%@\n\n%@ only.", summary, self.dialects[0].displayName];
    }
    return summary;
}

@end

@interface UDEffectLanguageServer () <UDEffectFiles>
@end

@implementation UDEffectLanguageServer {
    /// The files read, by their paths' lower case.
    NSMutableDictionary<NSString *, UDEffectFile *> *_files;
}

- (instancetype)initWithFileSystem:(idFileSystem *)fileSystem {
    if (!(self = [super initWithName:@"udscript-lsp" fileSystem:fileSystem])) return nil;
    _files = [NSMutableDictionary dictionary];
    [self.connection setRequestAction:@selector(definition:) forMethod:@"textDocument/definition"];
    [self.connection setRequestAction:@selector(completion:) forMethod:@"textDocument/completion"];
    [self.connection setRequestAction:@selector(hover:) forMethod:@"textDocument/hover"];
    return self;
}

- (NSDictionary *)capabilities {
    return @{ @"definitionProvider": @YES, @"hoverProvider": @YES, @"completionProvider": @{} };
}

#pragma mark - Files

- (BOOL)readsPath:(NSString *)path {
    return [path.pathExtension caseInsensitiveCompare:@"efx"] == NSOrderedSame;
}

/// UDEffectFiles: whether the effect at @a path is there (open, or in the
/// file system), and how long it is.
- (long)lengthOfEffectFileAtPath:(NSString *)path {
    NSString *text = [self textOfPath:path];
    return text ? (long)[text lengthOfBytesUsingEncoding:NSUTF8StringEncoding] : -1;
}

/// @a path's file as it is now, read once until something changes; nil, none.
- (UDEffectFile *)fileOfPath:(NSString *)path {
    NSString *key = path.lowercaseString;
    UDEffectFile *file = _files[key];
    if (file != nil) return file;
    NSString *text = [self readsPath:path] ? [self textOfPath:path] : nil;
    if (text == nil) return nil;
    // with no file system, every effect it names is there
    file = [UDEffectFile fileOfText:[text dataUsingEncoding:NSUTF8StringEncoding] files:self.fileSystem ? self : nil];
    _files[key] = file;
    return file;
}

- (void)pathDidChange:(NSString *)path {
    // whether an effect is there is every file's problem: all read again
    [_files removeAllObjects];
    if (![self readsPath:path]) return;
    UDEffectFile *file = [self openTextOfDocument:[[self class] URIForPath:path]] ? [self fileOfPath:path] : nil;
    [self publishProblems:file.problems ?: @[] ofPath:path source:@"efx"];
}

#pragma mark - Words

/// The words either game takes at @a place, single player's first, each once.
- (NSArray<UDEffectServerWord *> *)wordsAt:(UDGPPlace *)place {
    NSMutableArray<UDEffectServerWord *> *words = [NSMutableArray array];
    NSMutableDictionary<NSString *, UDEffectServerWord *> *seen = [NSMutableDictionary dictionary];
    for (UDEffectDialect *dialect in [UDEffectDialect allDialects]) {
        for (UDEffectWord *word in [dialect wordsAt:place]) {
            NSString *key = word.name.lowercaseString;
            UDEffectServerWord *known = seen[key];
            if (known == nil) {
                known = [[UDEffectServerWord alloc] init];
                known.word = word;
                known.dialects = [NSMutableArray array];
                seen[key] = known;
                [words addObject:known];
            }
            [known.dialects addObject:dialect];
        }
    }
    return words;
}

/// Whether @a place names effects, to either game.
static BOOL UDNamesEffects(UDGPPlace *place) {
    for (UDEffectDialect *dialect in [UDEffectDialect allDialects]) {
        if ([dialect namesEffectsAt:place]) return YES;
    }
    return NO;
}

/// The effect files @a name leads to (each game's), as either game looks.
static NSArray<NSString *> *UDPathsOfEffect(NSString *name) {
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    for (UDEffectDialect *dialect in [UDEffectDialect allDialects]) {
        NSString *path = [dialect pathOfEffectNamed:name];
        if (![paths containsObject:path]) [paths addObject:path];
    }
    return paths;
}

static BOOL UDIsBlank(unichar c) {
    return c <= ' ';
}

/// The word (what is not blank) of @a text around @a index.
static NSRange UDWordRangeAt(NSString *text, NSUInteger index) {
    NSUInteger from = index, to = index;
    while (from > 0 && !UDIsBlank([text characterAtIndex:from - 1])) from--;
    while (to < text.length && !UDIsBlank([text characterAtIndex:to])) to++;
    return NSMakeRange(from, to - from);
}

#pragma mark - Requests

- (id)completion:(NSDictionary *)params {
    NSString *uri = nil;
    NSUInteger index = 0;
    NSString *text = [self textOfPositionParams:params uri:&uri index:&index];
    NSString *path = [[self class] pathForURI:uri];
    if (text == nil || path == nil || ![self readsPath:path]) return [NSNull null];
    UDGPPlace *place = [UDGPPlace placeAt:index inText:text];
    if (place.kind == UDGPPlaceComment) return @{ @"isIncomplete": @NO, @"items": @[] };

    // what is written replaced: a name or effect's from its start, a flag's from its line's last blank
    NSUInteger start = place.range.length > 0 ? MIN(place.range.location, index) : index;
    if (place.kind != UDGPPlaceName && !UDNamesEffects(place)) {
        while (start < index && start < text.length && UDIsBlank([text characterAtIndex:start])) start++;
        NSUInteger blank = start;
        for (NSUInteger i = start; i < index; i++) {
            if (UDIsBlank([text characterAtIndex:i])) blank = i + 1;
        }
        start = blank;
    }
    NSDictionary *range = @{ @"start": [[self class] positionOfIndex:start inText:text],
                             @"end": [[self class] positionOfIndex:index inText:text] };

    NSMutableArray *items = [NSMutableArray array];
    if (UDNamesEffects(place)) {
        for (NSString *file in [self pathsInDirectory:@"effects" extension:@".efx"]) {
            NSString *name = [file.lowercaseString hasPrefix:@"effects/"] ? [file substringFromIndex:@"effects/".length] : file;
            name = name.stringByDeletingPathExtension;
            if (name.length == 0) continue;
            [items addObject:@{ @"label": name, @"kind": @(UDCompletionFile), @"detail": file,
                                @"textEdit": @{ @"range": range, @"newText": name } }];
        }
    } else {
        UDEffectDialect *any = [UDEffectDialect multiplayer];
        for (UDEffectServerWord *known in [self wordsAt:place]) {
            UDEffectWord *word = known.word;
            NSInteger kind = place.kind != UDGPPlaceName ? UDCompletionEnumMember
                : [UDEffectDialect word:word.name in:any.primitiveTypes] && place.groups.count == 0 ? UDCompletionClass
                : [UDEffectDialect word:word.name in:any.primitiveGroups] && place.groups.count == 1 ? UDCompletionModule
                : UDCompletionProperty;
            NSMutableDictionary *item = [@{ @"label": word.name, @"kind": @(kind),
                                            @"documentation": [known documentation],
                                            @"textEdit": @{ @"range": range, @"newText": word.name } } mutableCopy];
            if (word.syntax.length > 0) item[@"detail"] = word.syntax;
            [items addObject:item];
        }
    }
    return @{ @"isIncomplete": @NO, @"items": items };
}

- (id)hover:(NSDictionary *)params {
    NSString *uri = nil;
    NSUInteger index = 0;
    NSString *text = [self textOfPositionParams:params uri:&uri index:&index];
    NSString *path = [[self class] pathForURI:uri];
    if (text == nil || path == nil || ![self readsPath:path]) return [NSNull null];
    UDGPPlace *place = [UDGPPlace placeAt:index inText:text];
    if (place.kind == UDGPPlaceComment || place.range.length == 0) return [NSNull null];

    NSString *value = nil;
    if (UDNamesEffects(place)) {
        NSMutableArray *lines = [NSMutableArray array];
        for (NSString *file in UDPathsOfEffect(place.text)) {
            BOOL there = self.fileSystem == nil || [self textOfPath:file] != nil;
            [lines addObject:there ? file : [file stringByAppendingString:@" (not found)"]];
        }
        value = [lines componentsJoinedByString:@"\n"];
    } else {
        NSString *name = place.text;
        if (place.kind != UDGPPlaceName) {
            NSRange word = UDWordRangeAt(text, index);
            if (word.length == 0) return [NSNull null];
            name = [text substringWithRange:word];
        }
        for (UDEffectServerWord *known in [self wordsAt:place]) {
            if ([known.word.name caseInsensitiveCompare:name] != NSOrderedSame) continue;
            NSString *syntax = known.word.syntax.length > 0
                ? [NSString stringWithFormat:@"%@ %@", known.word.name, known.word.syntax] : known.word.name;
            value = [NSString stringWithFormat:@"%@\n\n%@", syntax, [known documentation]];
            break;
        }
    }
    if (value == nil) return [NSNull null];
    return @{ @"contents": @{ @"kind": @"plaintext", @"value": value } };
}

/// An effect's name (playfx, impactfx, deathfx, emitfx): its file, wherever
/// either game looks for it.
- (id)definition:(NSDictionary *)params {
    NSString *uri = nil;
    NSUInteger index = 0;
    NSString *text = [self textOfPositionParams:params uri:&uri index:&index];
    NSString *path = [[self class] pathForURI:uri];
    if (text == nil || path == nil || ![self readsPath:path]) return [NSNull null];
    UDGPPlace *place = [UDGPPlace placeAt:index inText:text];
    if (place.range.length == 0 || !UDNamesEffects(place)) return [NSNull null];
    NSMutableArray *locations = [NSMutableArray array];
    for (NSString *file in UDPathsOfEffect(place.text)) {
        if ([self textOfPath:file] == nil) continue;
        [locations addObject:[[self class] locationWithURI:[[self class] URIForPath:file] line:0 character:0 length:0]];
    }
    return locations;
}

@end
