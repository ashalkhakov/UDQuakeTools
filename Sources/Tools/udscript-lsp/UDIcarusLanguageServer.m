//
//  UDIcarusLanguageServer.m
//  udscript-lsp
//

#import "UDIcarusLanguageServer.h"
#import "UDIcarusText.h"
#import "UDIcarusLanguage.h"
#import "idFileSystem.h"

// LSP's CompletionItemKind
enum { UDCompletionVariable = 6, UDCompletionProperty = 10, UDCompletionValue = 12, UDCompletionKeyword = 14,
       UDCompletionFile = 17, UDCompletionReference = 18, UDCompletionEnumMember = 20, UDCompletionEvent = 23 };

@implementation UDIcarusLanguageServer {
    /// The scripts read, by their paths' lower case.
    NSMutableDictionary<NSString *, UDIcarusText *> *_texts;
}

- (instancetype)initWithFileSystem:(idFileSystem *)fileSystem {
    if (!(self = [super initWithName:@"udscript-lsp" fileSystem:fileSystem])) return nil;
    _texts = [NSMutableDictionary dictionary];
    [self.connection setRequestAction:@selector(definition:) forMethod:@"textDocument/definition"];
    [self.connection setRequestAction:@selector(completion:) forMethod:@"textDocument/completion"];
    [self.connection setRequestAction:@selector(hover:) forMethod:@"textDocument/hover"];
    return self;
}

- (NSDictionary *)capabilities {
    return @{ @"definitionProvider": @YES, @"hoverProvider": @YES,
              @"completionProvider": @{ @"triggerCharacters": @[ @"\"" ] } };
}

#pragma mark - Files

- (BOOL)readsPath:(NSString *)path {
    return [UDIcarusScript isSourcePath:path] || [UDIcarusScript isCompiledPath:path];
}

/// @a path's script as it is now, read once until it changes; nil, none.
- (UDIcarusText *)textOfScript:(NSString *)path {
    NSString *key = path.lowercaseString;
    UDIcarusText *text = _texts[key];
    if (text != nil) return text;
    NSString *written = [self readsPath:path] ? [self textOfPath:path] : nil;
    if (written == nil) return nil;
    text = [UDIcarusText textOfData:[written dataUsingEncoding:NSUTF8StringEncoding]];
    _texts[key] = text;
    return text;
}

- (void)pathDidChange:(NSString *)path {
    [_texts removeObjectForKey:path.lowercaseString];
    if (![self readsPath:path]) return;
    UDIcarusText *text = [self openTextOfDocument:[[self class] URIForPath:path]] ? [self textOfScript:path] : nil;
    [self publishProblems:text.problems ?: @[] ofPath:path source:@"ICARUS"];
}

/// The names the game runs the project's scripts by (run's, a
/// SET_…SCRIPT's): their sources' and compiled scripts', once each.
- (NSArray<NSString *> *)scriptNames {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSString *extension in [UDIcarusLanguage scriptFileExtensions]) {
        for (NSString *path in [self pathsInDirectory:[UDIcarusLanguage scriptsFolder] extension:extension]) {
            NSString *name = [UDIcarusLanguage scriptNameOfPath:path];
            if (name.length == 0 || [seen containsObject:name.lowercaseString]) continue;
            [seen addObject:name.lowercaseString];
            [names addObject:name];
        }
    }
    return names;
}

/// The files the script @a name names that are there: its source, its
/// compiled script.
- (NSArray<NSString *> *)pathsOfScriptNamed:(NSString *)name {
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    for (NSString *path in [UDIcarusLanguage pathsOfScriptNamed:name]) {
        if ([self textOfPath:path] != nil || [self fileSystemHasPath:path]) {
            [paths addObject:path];
        }
    }
    return paths;
}

#pragma mark - Places

/// The script of @a params' document, the place its position is at, and
/// the byte the position is.
- (UDIcarusPlace *)placeOfParams:(NSDictionary *)params path:(NSString **)path text:(UDIcarusText **)text
                          cursor:(NSUInteger *)cursor {
    NSString *uri = nil;
    NSUInteger index = 0;
    NSString *written = [self textOfPositionParams:params uri:&uri index:&index];
    NSString *read = [[self class] pathForURI:uri];
    if (written == nil || read == nil || ![self readsPath:read]) return nil;
    UDIcarusText *script = [self textOfScript:read];
    if (script == nil) return nil;
    NSUInteger byte = [[written substringToIndex:MIN(index, written.length)] lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    if (path) *path = read;
    if (text) *text = script;
    if (cursor) *cursor = byte;
    return [script placeAt:byte];
}

/// A completion item: @a label put in @a range.
static void UDAdd(NSMutableArray *items, NSDictionary *range, NSString *label, NSInteger kind, NSString *detail,
                  NSString *documentation) {
    NSMutableDictionary *item = [@{ @"label": label, @"kind": @(kind),
                                    @"textEdit": @{ @"range": range, @"newText": label } } mutableCopy];
    if (detail.length) item[@"detail"] = detail;
    if (documentation.length) item[@"documentation"] = documentation;
    [items addObject:item];
}

#pragma mark - Requests

- (id)completion:(NSDictionary *)params {
    UDIcarusText *text = nil;
    NSString *path = nil;
    NSUInteger cursor = 0;
    UDIcarusPlace *place = [self placeOfParams:params path:&path text:&text cursor:&cursor];
    if (place == nil || place.kind == UDIcarusPlaceNone) return [NSNull null];
    NSUInteger start = MIN(place.range.location, cursor);
    NSData *data = text.data;
    NSDictionary *range = @{ @"start": [[self class] positionOfByte:start inData:data],
                             @"end": [[self class] positionOfByte:cursor inData:data] };
    NSMutableArray *items = [NSMutableArray array];
    UDIcarusLanguage *language = [UDIcarusLanguage language];

    if (place.kind == UDIcarusPlaceCommand) {
        BOOL inCall = place.call.parent != nil;
        for (UDIcarusCommand *command in language.commands) {
            if (command.value && !inCall) continue;
            UDAdd(items, range, command.name, UDCompletionKeyword, command.syntax, command.summary);
        }
        return @{ @"isIncomplete": @NO, @"items": items };
    }

    NSString *name = place.call.name;
    for (NSString *word in [language wordsOfArgument:place.argument ofCommand:name] ?: @[]) {
        UDAdd(items, range, word, UDCompletionEnumMember, nil, [language summaryOfWord:word ofCommand:name]);
    }
    if (!place.string) {
        // a value's function goes where a value does
        if ([language commandTakesValueFunctions:name]) {
            for (UDIcarusCommand *command in language.commands) {
                if (command.value) UDAdd(items, range, command.name, UDCompletionKeyword, command.syntax, command.summary);
            }
        }
        return @{ @"isIncomplete": @NO, @"items": items };
    }

    if ([text isKeyAt:place]) {
        for (UDIcarusSetKey *key in language.setKeys) {
            if (key.games == 0) continue;
            UDAdd(items, range, key.name, UDCompletionProperty, key.valueDescription, key.documentation);
        }
    }
    NSString *maker = [text makerOfNameAt:place];
    if (maker != nil) {
        NSMutableSet<NSString *> *seen = [NSMutableSet set];
        NSInteger kind = [maker isEqualToString:@"declare"] ? UDCompletionVariable
                       : [maker isEqualToString:@"task"] ? UDCompletionReference : UDCompletionEvent;
        for (UDIcarusArgument *made in [text madeNamesAt:place]) {
            if (made.text.length == 0 || [seen containsObject:made.text]) continue;
            [seen addObject:made.text];
            UDAdd(items, range, made.text, kind, maker, nil);
        }
    }
    UDIcarusSetKey *valued = [text keyOfValueAt:place];
    for (NSString *value in valued.valueNames ?: @[]) UDAdd(items, range, value, UDCompletionEnumMember, valued.table, nil);
    if (valued.filesFolder) {
        for (NSString *file in [self pathsInDirectory:valued.filesFolder extension:valued.filesExtension]) {
            UDAdd(items, range, file, UDCompletionFile, nil, nil);
        }
    }
    if ([text namesScriptAt:place]) {
        for (NSString *script in [self scriptNames]) UDAdd(items, range, script, UDCompletionFile, nil, nil);
    }
    NSString *folder = [language filesFolderOfArgument:place.argument ofCommand:name];
    if (folder) {
        for (NSString *file in [self pathsInDirectory:folder extension:@""]) UDAdd(items, range, file, UDCompletionFile, nil, nil);
    }
    return @{ @"isIncomplete": @NO, @"items": items };
}

- (id)hover:(NSDictionary *)params {
    UDIcarusText *text = nil;
    UDIcarusPlace *place = [self placeOfParams:params path:NULL text:&text cursor:NULL];
    if (place == nil || place.range.length == 0) return [NSNull null];
    UDIcarusLanguage *language = [UDIcarusLanguage language];
    NSString *value = nil;
    if (place.kind == UDIcarusPlaceCommand) {
        UDIcarusCommand *command = [language commandNamed:place.text];
        if (command != nil) value = [NSString stringWithFormat:@"%@\n\n%@", command.syntax, command.summary];
    } else if (place.kind == UDIcarusPlaceArgument) {
        UDIcarusSetKey *key = [text keyAt:place];
        NSString *word = [language summaryOfWord:place.text ofCommand:place.call.name];
        if (key != nil) {
            value = key.documentation;
        } else if (word != nil) {
            value = [NSString stringWithFormat:@"%@\n\n%@", place.text, word];
        } else if ([text namesScriptAt:place]) {
            NSArray<NSString *> *paths = [self pathsOfScriptNamed:place.text];
            value = paths.count ? [paths componentsJoinedByString:@"\n"]
                                : [NSString stringWithFormat:@"%@ (not found)", [UDIcarusLanguage compiledPathOfScriptNamed:place.text]];
        } else {
            value = [text keyOfValueAt:place].documentation;
        }
    }
    if (value == nil) return [NSNull null];
    return @{ @"contents": @{ @"kind": @"plaintext", @"value": value } };
}

/// A script's name: its source and compiled script; a task's, a
/// variable's, a signal's: where the script makes it.
- (id)definition:(NSDictionary *)params {
    UDIcarusText *text = nil;
    NSString *path = nil;
    UDIcarusPlace *place = [self placeOfParams:params path:&path text:&text cursor:NULL];
    if (place == nil || place.kind != UDIcarusPlaceArgument || place.text.length == 0) return [NSNull null];
    NSMutableArray *locations = [NSMutableArray array];
    if ([text namesScriptAt:place]) {
        for (NSString *file in [self pathsOfScriptNamed:place.text]) {
            [locations addObject:[[self class] locationWithURI:[[self class] URIForPath:file] line:0 character:0 length:0]];
        }
        return locations;
    }
    if ([text makerOfNameAt:place] == nil) return [NSNull null];
    NSString *uri = [[self class] URIForPath:path];
    for (UDIcarusArgument *made in [text madeNamesAt:place]) {
        if ([made.text caseInsensitiveCompare:place.text] != NSOrderedSame) continue;
        NSDictionary *start = [[self class] positionOfByte:made.range.location inData:text.data];
        NSDictionary *end = [[self class] positionOfByte:NSMaxRange(made.range) inData:text.data];
        [locations addObject:@{ @"uri": uri, @"range": @{ @"start": start, @"end": end } }];
    }
    return locations;
}

@end
