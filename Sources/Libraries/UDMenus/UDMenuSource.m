/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuSource.m — ui_shared.c's PC_ functions (ioq3, code/ui/ui_shared.c)
 * over idParser, which reads as botlib's precompiler (l_precomp.c) does:
 * its #include and #define, a dialect's global defines read first. Jedi
 * Academy's single player reads a file a word at a time instead
 * (UD_COM_ParseExt's words; docs/specs/jka/menus.md, section c): the same
 * methods read either way, as the dialect says.
 */

#import "UDMenuSource.h"
#import "idParser.h"
#import "UDQShared.h"
#import <stdlib.h>

@implementation UDMenuProblem
- (instancetype)initWithFile:(NSString *)file line:(NSInteger)line message:(NSString *)message isError:(BOOL)isError {
    self = [super init];
    if (self) {
        _file = [file copy];
        _line = line;
        _message = [message copy];
        _isError = isError;
    }
    return self;
}
- (NSString *)description {
    return [NSString stringWithFormat:@"%@: %@, line %ld: %@", self.isError ? @"ERROR" : @"WARNING", self.file, (long)self.line, self.message];
}
@end

@implementation UDMenuKeyword
- (instancetype)initWithKeyword:(NSString *)keyword range:(NSRange)range line:(NSInteger)line {
    self = [super init];
    if (self) {
        _keyword = [keyword copy];
        _range = range;
        _line = line;
    }
    return self;
}
- (NSString *)description {
    return [NSString stringWithFormat:@"%@ %@ (line %ld)", self.keyword, NSStringFromRange(self.range), (long)self.line];
}
@end

@implementation UDMenuSource {
    idParser *_parser;          // the precompiler's reading; nil for COM_ParseExt's
    NSData *_text;              // what a memory source reads (the lexer does not copy it); COM_ParseExt's text
    NSMutableArray<NSDictionary *> *_diagnostics;
    NSString *_baseFullName;    // the lexer's name of the file (its full path)
    // reading a word at a time: where the next word is (NULL at the end),
    // the lines counted, and the last word's place in the text
    const char *_cursor;
    UDParseSession _session;
    int _comTokenStart, _comTokenEnd;
}

- (instancetype)initWithParser:(idParser *)parser name:(NSString *)name dialect:(UDMenuDialect *)dialect {
    self = [super init];
    if (self) {
        _parser = parser;
        _fileName = [name copy];
        _dialect = dialect;
        _baseFullName = [parser fileName];
        _problems = [NSMutableArray array];
        _comTokenStart = _comTokenEnd = -1;
    }
    return self;
}

/// Whether it reads a word at a time (Jedi Academy single player).
- (BOOL)readsWords {
    return _parser == nil;
}

/// A source read a word at a time from @a text (NUL-ended).
- (instancetype)initWithWords:(NSData *)text name:(NSString *)name dialect:(UDMenuDialect *)dialect {
    self = [super init];
    if (self) {
        _fileName = [name copy];
        _dialect = dialect;
        _problems = [NSMutableArray array];
        _text = text;
        _cursor = text.bytes;
        UD_COM_BeginParseSession(&_session);
        _comTokenStart = _comTokenEnd = -1;
    }
    return self;
}

/// A precompiler of the dialect's: '@' starts a name where its files have
/// StringEd references (both modules).
static idParser *UDNewParser(id<idFileSystemReading> fileSystem, UDMenuDialect *dialect, NSMutableArray *diagnostics) {
    idParser *parser = [[idParser alloc] initWithFileSystem:fileSystem];
    parser.diagnostics = diagnostics;
    if (dialect.readsStringEdKeys) {
        [parser setFlags:[parser flags] | LEXFL_ALLOWATSIGNNAMES];
    }
    return parser;
}

/// The UI's global defines (the dialect's file, read through @a parser and
/// its defines kept for the next source it loads); none for the cgame, or
/// without a file system.
static void UDLoadGlobalDefines(idParser *parser, UDMenuDialect *dialect, UDMenuModule module) {
    NSString *file = dialect.globalDefinesFile;
    if (file == nil || module != UDMenuModuleUI || parser.fileSystem == nil) return;
    if (![parser loadFile:file isOSPath:NO error:NULL]) return;
    idToken token;
    idToken_Init(&token);
    while ([parser readToken:&token error:NULL]) {
    }
    [parser freeSource:YES];
}

static NSData *UDTerminated(NSData *text) {
    NSMutableData *terminated = [text mutableCopy];
    [terminated appendBytes:"" length:1];
    return terminated;
}

- (instancetype)initWithFile:(NSString *)path fileSystem:(id<idFileSystemReading>)fileSystem dialect:(UDMenuDialect *)dialect {
    return [self initWithFile:path fileSystem:fileSystem dialect:dialect module:UDMenuModuleUI];
}

- (instancetype)initWithText:(NSData *)text name:(NSString *)path fileSystem:(id<idFileSystemReading>)fileSystem dialect:(UDMenuDialect *)dialect {
    return [self initWithText:text name:path fileSystem:fileSystem dialect:dialect module:UDMenuModuleUI];
}

- (instancetype)initWithFile:(NSString *)path fileSystem:(id<idFileSystemReading>)fileSystem
                     dialect:(UDMenuDialect *)dialect module:(UDMenuModule)module {
    if (!dialect.readsWithPrecompiler) {
        void *buffer = NULL;
        int len = [fileSystem readFile:path buffer:&buffer timestamp:NULL error:NULL];
        if (len < 0 || buffer == NULL) return nil;
        NSData *text = [NSData dataWithBytes:buffer length:(NSUInteger)len];
        [fileSystem freeFile:buffer error:NULL];
        return [self initWithText:text name:path fileSystem:fileSystem dialect:dialect module:module];
    }
    NSMutableArray *diagnostics = [NSMutableArray array];
    idParser *parser = UDNewParser(fileSystem, dialect, diagnostics);
    UDLoadGlobalDefines(parser, dialect, module);
    [diagnostics removeAllObjects];         // the defines file's, not this one's
    if (![parser loadFile:path isOSPath:NO error:NULL]) return nil;
    self = [self initWithParser:parser name:path dialect:dialect];
    _diagnostics = diagnostics;
    _fileSystem = fileSystem;
    _module = module;
    return self;
}

- (instancetype)initWithText:(NSData *)text name:(NSString *)path fileSystem:(id<idFileSystemReading>)fileSystem
                     dialect:(UDMenuDialect *)dialect module:(UDMenuModule)module {
    NSData *terminated = UDTerminated(text);
    if (!dialect.readsWithPrecompiler) {
        self = [self initWithWords:terminated name:path dialect:dialect];
        _fileSystem = fileSystem;
        _module = module;
        return self;
    }
    NSMutableArray *diagnostics = [NSMutableArray array];
    idParser *parser = UDNewParser(fileSystem, dialect, diagnostics);
    UDLoadGlobalDefines(parser, dialect, module);
    [diagnostics removeAllObjects];
    [parser loadMemory:terminated.bytes length:(int)text.length name:path error:NULL];
    self = [self initWithParser:parser name:path dialect:dialect];
    _text = terminated;
    _diagnostics = diagnostics;
    _fileSystem = fileSystem;
    _module = module;
    return self;
}

- (instancetype)initWithFile:(NSString *)path fileSystem:(id<idFileSystemReading>)fileSystem {
    return [self initWithFile:path fileSystem:fileSystem dialect:[UDMenuDialect teamArena]];
}

- (instancetype)initWithText:(NSData *)text name:(NSString *)path fileSystem:(id<idFileSystemReading>)fileSystem {
    return [self initWithText:text name:path fileSystem:fileSystem dialect:[UDMenuDialect teamArena]];
}

/// A file the parser names: this one by the name it was given (the game's),
/// an #include by the lexer's.
- (NSString *)nameOfFile:(nullable NSString *)file {
    if (file.length == 0 || [file isEqualToString:_baseFullName]) return self.fileName;
    return file;
}

/// The lexer's and the precompiler's own errors and warnings, as problems.
- (void)takeDiagnostics {
    for (NSDictionary *d in _diagnostics) {
        NSString *file = [self nameOfFile:d[@"file"]];
        [self.problems addObject:[[UDMenuProblem alloc] initWithFile:file line:[d[@"line"] integerValue]
                                                             message:d[@"message"] isError:[d[@"error"] boolValue]]];
    }
    [_diagnostics removeAllObjects];
}

- (int)tokenStart {
    return self.readsWords ? _comTokenStart : [_parser baseTokenStart];
}

- (int)tokenEnd {
    return self.readsWords ? _comTokenEnd : [_parser baseTokenEnd];
}

- (int)line {
    return self.readsWords ? UD_COM_GetCurrentParseLine(&_session) : [_parser lineNum];
}

#pragma mark - Reading

- (BOOL)readToken:(idToken *)token {
    if (self.readsWords) {
        return [self readWord:token lineBreaks:YES];
    }
    BOOL read = [_parser readToken:token error:NULL];
    if (_diagnostics.count) [self takeDiagnostics];
    if (!read) idToken_Clear(token);
    return read;
}

/// The next word (across line breaks where @a lineBreaks): NO, @a token
/// cleared, where there is none (on the line, or in the text). An empty
/// quoted string is a word.
- (BOOL)readWord:(idToken *)token lineBreaks:(BOOL)lineBreaks {
    idToken_Clear(token);
    if (_cursor == NULL) {
        return NO;
    }
    char word[UD_MAX_TOKEN_CHARS];
    UD_COM_ParseExtIn(&_session, &_cursor, lineBreaks, word);
    if (_session.tokenStart == NULL) {
        return NO;
    }
    const char *base = _text.bytes;
    _comTokenStart = (int)(_session.tokenStart - base);
    _comTokenEnd = _cursor ? (int)(_cursor - base) : (int)_text.length - 1;
    idToken_AssignFromString(token, word);
    token->type = *_session.tokenStart == '"' ? TT_STRING : TT_NAME;
    token->line = _session.tokenline;
    return YES;
}

- (BOOL)readWord:(idToken *)token {
    if (!self.readsWords) {
        return [self readToken:token];
    }
    while ([self readWord:token lineBreaks:YES]) {
        if (token->text[0]) return YES;
    }
    return NO;
}

/// A number's word, on the line (P1 where there is none).
- (BOOL)readNumberWord:(idToken *)token {
    if (![self readWord:token lineBreaks:NO]) {
        [self warning:@"a number is missing at the end of the line"];
        return NO;
    }
    return YES;
}

- (void)skipNumberOnLine {
    if (!self.readsWords) return;
    const char *cursor = _cursor;
    UDParseSession session = _session;
    int start = _comTokenStart, end = _comTokenEnd;
    idToken token;
    if ([self readWord:&token lineBreaks:NO]) {
        char c = token.text[0];
        if ((c >= '0' && c <= '9') || c == '-' || c == '+' || c == '.') return;
    }
    // not a number: as it was
    _cursor = cursor;
    _session = session;
    _comTokenStart = start;
    _comTokenEnd = end;
}

- (void)problem:(NSString *)message isError:(BOOL)isError {
    NSString *file = _parser ? [self nameOfFile:[_parser fileName]] : self.fileName;
    [self.problems addObject:[[UDMenuProblem alloc] initWithFile:file line:self.line message:message isError:isError]];
}

- (void)error:(NSString *)format, ... {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    [self problem:message isError:YES];
}

- (void)warning:(NSString *)format, ... {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    [self problem:message isError:NO];
}

/*
=================
PC_Float_Parse; Jedi Academy single player's PC_ParseFloat, COM_ParseFloat:
the word on the line, atof's
=================
*/
- (BOOL)parseFloat:(float *)f {
    idToken token;
    int negative = NO;

    if (self.readsWords) {
        if (![self readNumberWord:&token])
            return NO;
        *f = (float)atof(token.text);
        return YES;
    }

    if (![self readToken:&token])
        return NO;
    if (token.text[0] == '-') {
        if (![self readToken:&token])
            return NO;
        negative = YES;
    }
    if (token.type != TT_NUMBER) {
        [self error:@"expected float but found %s", token.text];
        return NO;
    }
    if (negative)
        *f = -idToken_FloatValue(&token);
    else
        *f = idToken_FloatValue(&token);
    return YES;
}

/*
=================
PC_Color_Parse; PC_ParseColor, COM_ParseVec4
=================
*/
- (BOOL)parseColor:(float *)c {
    int i;
    float f;

    for (i = 0; i < 4; i++) {
        if (![self parseFloat:&f]) {
            return NO;
        }
        c[i] = f;
    }
    return YES;
}

/*
=================
PC_Int_Parse; PC_ParseInt, COM_ParseInt: the word on the line, atoi's
=================
*/
- (BOOL)parseInt:(int *)i {
    idToken token;
    int negative = NO;

    if (!i)
        return NO;
    if (self.readsWords) {
        if (![self readNumberWord:&token])
            return NO;
        *i = atoi(token.text);
        return YES;
    }
    if (![self readToken:&token])
        return NO;
    if (token.text[0] == '-') {
        if (![self readToken:&token])
            return NO;
        negative = YES;
    }
    if (token.type != TT_NUMBER) {
        [self error:@"expected integer but found %s", token.text];
        return NO;
    }
    *i = idToken_IntValue(&token);
    if (negative)
        *i = - *i;
    return YES;
}

/*
=================
PC_Rect_Parse; PC_ParseRect
=================
*/
- (BOOL)parseRect:(UDMenuRect *)r {
    if ([self parseFloat:&r->x]) {
        if ([self parseFloat:&r->y]) {
            if ([self parseFloat:&r->w]) {
                if ([self parseFloat:&r->h]) {
                    return YES;
                }
            }
        }
    }
    return NO;
}

static NSString *UDStringOf(const char *text) {
    return [NSString stringWithUTF8String:text] ?: [NSString stringWithCString:text encoding:NSISOLatin1StringEncoding];
}

/*
=================
PC_String_Parse; PC_ParseStringMem (PC_ParseString's word)
=================
*/
- (BOOL)parseString:(NSString *__strong *)out {
    idToken token;

    if (self.readsWords) {
        if (![self readWord:&token])
            return NO;
    } else if (![self readToken:&token])
        return NO;

    *out = UDStringOf(token.text);
    return YES;
}

/// Q_strcat (q_shared.c): what fits of @a src after @a dest. (Its
/// Com_Error "already overflowed" never happens: each copy ends short.)
static void Q_strcat(char *dest, int size, const char *src) {
    int l1 = (int)strlen(dest);
    if (l1 >= size) {
        return;
    }
    strncpy(dest + l1, src, size - l1 - 1);
    dest[size - 1] = 0;
}

/*
=================
PC_Script_Parse; read a word at a time, a brace is a word's first character
=================
*/
- (BOOL)parseScript:(NSString *__strong *)out {
    int size = MIN(self.dialect.scriptLength, UD_MAX_SCRIPT_LENGTH);
    char script[UD_MAX_SCRIPT_LENGTH];
    idToken token;
    BOOL words = self.readsWords;

    memset(script, 0, sizeof(script));
    // scripts start with { and have ; separated command lists.. commands are command, arg..
    // basically we want everything between the { } as it will be interpreted at run time

    if (![self readToken:&token])
        return NO;
    if (words ? token.text[0] != '{' : strcasecmp(token.text, "{") != 0) {
        return NO;
    }

    while ( 1 ) {
        if (![self readToken:&token])
            return NO;

        if (words ? token.text[0] == '}' : strcasecmp(token.text, "}") == 0) {
            *out = UDStringOf(script);
            return YES;
        }

        char quoted[MAX_TOKEN_CHARS + 3];
        if (token.text[0] && token.text[1] != '\0') {
            snprintf(quoted, sizeof(quoted), "\"%s\"", token.text);
        } else {
            snprintf(quoted, sizeof(quoted), "%s", token.text);
        }
        Q_strcat(script, size, quoted);
        Q_strcat(script, size, " ");
    }
    return NO;
}

@end
