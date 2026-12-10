//
//  UDWolfScriptLanguageServer.m
//  udscript-lsp
//

#import "UDWolfScriptLanguageServer.h"
#import "UDWolfScript.h"

// LSP's CompletionItemKind, DiagnosticSeverity
enum { UDCompletionFunction = 3, UDCompletionProperty = 10, UDCompletionClass = 7, UDCompletionEnumMember = 20,
       UDCompletionEvent = 23 };
enum { UDSeverityError = 1, UDSeverityWarning = 2 };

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

static NSDictionary *UDPosition(NSData *data, NSUInteger location);

@implementation UDWolfScriptLanguageServer {
    /// The scripts read, by their paths' lower case.
    NSMutableDictionary<NSString *, UDWolfScript *> *_scripts;
}

- (instancetype)initWithFileSystem:(idFileSystem *)fileSystem {
    if (!(self = [super initWithName:@"udscript-lsp" fileSystem:fileSystem])) return nil;
    _scripts = [NSMutableDictionary dictionary];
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
    if (![self readsPath:path]) return;
    NSString *uri = [[self class] URIForPath:path];
    NSMutableArray *diagnostics = [NSMutableArray array];
    if ([self openTextOfDocument:uri] != nil) {
        UDWolfScript *script = [self scriptOfPath:path];
        NSData *data = [[self textOfPath:path] dataUsingEncoding:NSUTF8StringEncoding];
        for (UDConfigProblem *problem in script.problems) {
            NSUInteger end = problem.location;
            const char *bytes = data.bytes;
            while (end < data.length && (unsigned char)bytes[end] > ' ') end++;
            [diagnostics addObject:@{
                @"range": @{ @"start": UDPosition(data, problem.location), @"end": UDPosition(data, end) },
                @"severity": @(problem.isError ? UDSeverityError : UDSeverityWarning),
                @"source": script.language.parserName,
                @"message": problem.message }];
        }
    }
    // a closed one's are taken away
    [self.connection sendNotification:@"textDocument/publishDiagnostics"
                               params:@{ @"uri": uri, @"diagnostics": diagnostics }];
}

#pragma mark - Positions

/// The LSP position of byte @a location in UTF-8 @a data.
static NSDictionary *UDPosition(NSData *data, NSUInteger location) {
    const char *bytes = data.bytes;
    location = MIN(location, data.length);
    NSUInteger line = 0, lineStart = 0;
    for (NSUInteger i = 0; i < location; i++) {
        if (bytes[i] == '\n') { line++; lineStart = i + 1; }
    }
    NSString *prefix = [[NSString alloc] initWithBytes:bytes + lineStart length:location - lineStart encoding:NSUTF8StringEncoding];
    return @{ @"line": @(line), @"character": @(prefix.length) };
}

/// A Location of @a token in @a path's script.
- (NSDictionary *)locationOfToken:(UDConfigToken *)token inPath:(NSString *)path {
    NSData *data = [[self textOfPath:path] dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *start = UDPosition(data, token.range.location);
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
    if (place.inStringOrComment || place.lineWords.count > 0) return [NSNull null];

    NSString *name = [text substringWithRange:range];
    UDWolfScriptWord *word = place.depth == 1 ? [language eventNamed:name]
        : place.depth == 2 && [place.opener caseInsensitiveCompare:@"attributes"] != NSOrderedSame ? [language actionNamed:name]
        : nil;
    if (word == nil) return [NSNull null];
    NSString *value = word.syntax.length > 0 ? word.syntax : word.name;
    if (word.summary.length > 0) value = [NSString stringWithFormat:@"%@\n\n%@", value, word.summary];
    return @{ @"contents": @{ @"kind": @"plaintext", @"value": value } };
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
    if (place.inStringOrComment || !place.isInTrigger || place.lineWords.count > 2) return [NSNull null];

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

@end
