//
//  UDExtDataLanguageServer.m
//  udscript-lsp
//

#import "UDExtDataLanguageServer.h"
#import "UDExtSource.h"
#import "UDExtBlockIndex.h"
#import "UDEffectDialect.h"

// LSP's CompletionItemKind
enum { UDCompletionProperty = 10, UDCompletionValue = 12, UDCompletionFile = 17, UDCompletionReference = 18,
       UDCompletionEnumMember = 20 };

@interface UDExtDataLanguageServer () <UDExtFiles>
@end

@implementation UDExtDataLanguageServer {
    /// The files read, by their paths' lower case.
    NSMutableDictionary<NSString *, UDExtSource *> *_sources;
    /// The blocks the values name, where the games look for them.
    UDExtBlockIndex *_blocks;
}

- (instancetype)initWithFileSystem:(idFileSystem *)fileSystem {
    if (!(self = [super initWithName:@"udscript-lsp" fileSystem:fileSystem])) return nil;
    _sources = [NSMutableDictionary dictionary];
    _blocks = [[UDExtBlockIndex alloc] initWithFiles:self];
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
    return [UDExtSource isSourcePath:path];
}

/// @a path's file as it is now, read once until something changes; nil, none.
- (UDExtSource *)sourceOfPath:(NSString *)path {
    NSString *key = path.lowercaseString;
    UDExtSource *source = _sources[key];
    if (source != nil) return source;
    NSString *text = [self readsPath:path] ? [self textOfPath:path] : nil;
    if (text == nil) return nil;
    // with no file system, everything it names is there
    source = [UDExtSource sourceOfText:[text dataUsingEncoding:NSUTF8StringEncoding] path:path
                                blocks:self.fileSystem ? _blocks : nil];
    _sources[key] = source;
    return source;
}

- (void)pathDidChange:(NSString *)path {
    // what is there is every file's problem: all read again
    [_sources removeAllObjects];
    [_blocks forget];
    if (![self readsPath:path]) return;
    UDExtSource *source = [self openTextOfDocument:[[self class] URIForPath:path]] ? [self sourceOfPath:path] : nil;
    [self publishProblems:source.problems ?: @[] ofPath:path source:@"ext_data"];
}

#pragma mark - The files the index reads (UDExtFiles)

- (NSArray<NSString *> *)pathsInFolder:(NSString *)folder extension:(NSString *)extension {
    return [self pathsInDirectory:folder extension:extension];
}

- (NSData *)dataOfPath:(NSString *)path {
    return [[self textOfPath:path] dataUsingEncoding:NSUTF8StringEncoding];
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

#pragma mark - Places

/// The source of @a params' document and the place its position is at.
- (UDExtPlace *)placeOfParams:(NSDictionary *)params source:(UDExtSource **)source text:(NSString **)text
                        index:(NSUInteger *)index {
    NSString *uri = nil;
    NSString *written = [self textOfPositionParams:params uri:&uri index:index];
    NSString *path = [[self class] pathForURI:uri];
    if (written == nil || path == nil || ![self readsPath:path]) return nil;
    UDExtSource *read = [self sourceOfPath:path];
    if (read == nil) return nil;
    if (source) *source = read;
    if (text) *text = written;
    NSUInteger byte = [[written substringToIndex:MIN(*index, written.length)] lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    return [read placeAt:byte];
}

/// The LSP position of byte @a location of @a source's text.
- (NSDictionary *)positionOfByte:(NSUInteger)location in:(UDExtSource *)source {
    return [[self class] positionOfByte:location inData:source.text];
}

/// A key's syntax and what it does, and which game alone reads it.
static NSString *UDKeyDocumentation(UDExtKey *key) {
    NSString *summary = key.summary.length ? key.summary : @"";
    if (key.games == UDExtGameSinglePlayer) summary = [summary stringByAppendingString:@"\n\nSingle player only."];
    else if (key.games == UDExtGameMultiplayer) summary = [summary stringByAppendingString:@"\n\nMultiplayer only."];
    return [summary stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

/// Whether a value of @a kind is a list, its names between '|'s.
static BOOL UDIsList(UDExtValueKind kind) {
    return kind == UDExtValueNameList || kind == UDExtValueForcePowerLevels || kind == UDExtValueSkins;
}

#pragma mark - Requests

- (id)completion:(NSDictionary *)params {
    UDExtSource *source = nil;
    NSString *text = nil;
    NSUInteger index = 0;
    UDExtPlace *place = [self placeOfParams:params source:&source text:&text index:&index];
    if (place == nil) return [NSNull null];
    if (place.kind != UDExtPlaceKey && place.kind != UDExtPlaceValue) return @{ @"isIncomplete": @NO, @"items": @[] };

    // what is written replaced: the word from its start (a list's name
    // from the '|' before it) to the cursor
    NSUInteger cursor = [[text substringToIndex:index] lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    NSUInteger start = MIN(place.range.location, cursor);
    const char *bytes = source.text.bytes;
    if (place.kind == UDExtPlaceValue && UDIsList(place.valueKind)) {
        for (NSUInteger i = start; i < cursor && i < source.text.length; i++) {
            if (bytes[i] == '|' || bytes[i] == '"') start = i + 1;
        }
    }
    NSDictionary *range = @{ @"start": [self positionOfByte:start in:source], @"end": [self positionOfByte:cursor in:source] };

    NSMutableArray *items = [NSMutableArray array];
    if (place.kind == UDExtPlaceKey) {
        for (UDExtKey *key in place.keys) {
            NSMutableDictionary *item = [@{ @"label": key.name, @"kind": @(UDCompletionProperty),
                                            @"documentation": UDKeyDocumentation(key),
                                            @"textEdit": @{ @"range": range, @"newText": key.name } } mutableCopy];
            if (key.syntax.length > 0) item[@"detail"] = key.syntax;
            [items addObject:item];
        }
        return @{ @"isIncomplete": @NO, @"items": items };
    }
    if (place.valueKind == UDExtValueEffect) {
        for (NSString *file in [self pathsInDirectory:@"effects" extension:@".efx"]) {
            NSString *name = [file.lowercaseString hasPrefix:@"effects/"] ? [file substringFromIndex:@"effects/".length] : file;
            name = name.stringByDeletingPathExtension;
            if (name.length == 0) continue;
            [items addObject:@{ @"label": name, @"kind": @(UDCompletionFile), @"detail": file,
                                @"textEdit": @{ @"range": range, @"newText": name } }];
        }
        return @{ @"isIncomplete": @NO, @"items": items };
    }
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (UDExtNamedBlock *block in [_blocks blocksNamedBy:place.valueKind]) {
        if ([seen containsObject:block.name.lowercaseString]) continue;
        [seen addObject:block.name.lowercaseString];
        // a name with a blank in it is quoted
        BOOL quote = [block.name rangeOfCharacterFromSet:NSCharacterSet.whitespaceCharacterSet].location != NSNotFound
                     && !(start > 0 && bytes[start - 1] == '"');
        NSString *written = quote ? [NSString stringWithFormat:@"\"%@\"", block.name] : block.name;
        [items addObject:@{ @"label": block.name, @"kind": @(UDCompletionReference), @"detail": block.path,
                            @"textEdit": @{ @"range": range, @"newText": written } }];
    }
    for (NSString *name in [source namesOfPart:place.valueIndex ofKey:place.key]) {
        [items addObject:@{ @"label": name, @"kind": @(UDCompletionEnumMember),
                            @"textEdit": @{ @"range": range, @"newText": name } }];
    }
    return @{ @"isIncomplete": @NO, @"items": items };
}

- (id)hover:(NSDictionary *)params {
    UDExtSource *source = nil;
    NSUInteger index = 0;
    UDExtPlace *place = [self placeOfParams:params source:&source text:NULL index:&index];
    if (place == nil || place.range.length == 0) return [NSNull null];
    NSString *value = nil;
    if (place.kind == UDExtPlaceKey && place.key != nil) {
        NSString *syntax = place.key.syntax.length ? [NSString stringWithFormat:@"%@ %@", place.key.name, place.key.syntax]
                                                   : place.key.name;
        NSString *documentation = UDKeyDocumentation(place.key);
        value = documentation.length ? [NSString stringWithFormat:@"%@\n\n%@", syntax, documentation] : syntax;
    } else if (place.kind == UDExtPlaceValue && place.valueKind == UDExtValueEffect && place.text.length) {
        NSMutableArray *lines = [NSMutableArray array];
        for (NSString *file in UDPathsOfEffect(place.text)) {
            BOOL there = self.fileSystem == nil || [self textOfPath:file] != nil;
            [lines addObject:there ? file : [file stringByAppendingString:@" (not found)"]];
        }
        value = [lines componentsJoinedByString:@"\n"];
    } else if (place.kind == UDExtPlaceValue && [UDExtSource folder:NULL extension:NULL ofBlocksNamedBy:place.valueKind]
               && place.text.length) {
        NSArray<UDExtNamedBlock *> *blocks = [_blocks blocksNamed:place.text namedBy:place.valueKind];
        if (blocks.count == 0) {
            value = [NSString stringWithFormat:@"%@ (not found)", place.text];
        } else {
            NSMutableArray *lines = [NSMutableArray array];
            for (UDExtNamedBlock *block in blocks) {
                NSString *line = [NSString stringWithFormat:@"%@, line %d", block.path, block.line];
                [lines addObject:lines.count == 0 ? line : [line stringByAppendingString:@" (not used: the first is)"]];
            }
            value = [lines componentsJoinedByString:@"\n"];
        }
    } else if (place.kind == UDExtPlaceValue && place.key != nil) {
        value = [NSString stringWithFormat:@"%@ %@\n\n%@", place.key.name, place.key.syntax, UDKeyDocumentation(place.key)];
    }
    if (value == nil) return [NSNull null];
    return @{ @"contents": @{ @"kind": @"plaintext", @"value": value } };
}

/// A saber's, an NPC's, a vehicle weapon's, a siege class's or team's name:
/// its blocks (the first the games take); an effect's name: its file,
/// wherever either game looks for it.
- (id)definition:(NSDictionary *)params {
    UDExtSource *source = nil;
    NSUInteger index = 0;
    UDExtPlace *place = [self placeOfParams:params source:&source text:NULL index:&index];
    if (place == nil || place.kind != UDExtPlaceValue || place.text.length == 0) return [NSNull null];
    NSMutableArray *locations = [NSMutableArray array];
    if (place.valueKind == UDExtValueEffect) {
        for (NSString *file in UDPathsOfEffect(place.text)) {
            if ([self textOfPath:file] == nil) continue;
            [locations addObject:[[self class] locationWithURI:[[self class] URIForPath:file] line:0 character:0 length:0]];
        }
        return locations;
    }
    if (![UDExtSource folder:NULL extension:NULL ofBlocksNamedBy:place.valueKind]) return [NSNull null];
    for (UDExtNamedBlock *block in [_blocks blocksNamed:place.text namedBy:place.valueKind]) {
        NSData *data = [[self textOfPath:block.path] dataUsingEncoding:NSUTF8StringEncoding] ?: [NSData data];
        NSDictionary *start = [[self class] positionOfByte:block.range.location inData:data];
        NSDictionary *end = [[self class] positionOfByte:NSMaxRange(block.range) inData:data];
        [locations addObject:@{ @"uri": [[self class] URIForPath:block.path], @"range": @{ @"start": start, @"end": end } }];
    }
    return locations;
}

@end
