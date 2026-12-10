/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuSource.m — ui_shared.c's PC_ functions (ioq3, code/ui/ui_shared.c)
 * over idParser, which reads as botlib's precompiler (l_precomp.c) does:
 * #include and #define, strings concatenated, their escapes read; and Jedi
 * Academy single player's (OpenJK, code/ui/ui_shared.cpp) over COM_ParseExt
 * (q_shared.cpp's, which is ioq3's: UDQShared).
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
    // COM_ParseExt's reading (parseData[]'s bufferStart, bufferCurrent, com_lines)
    const char *_start;
    const char *_current;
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

/// PC_StartParseSession's: @a text (0 ended) read from its start, line 1.
- (instancetype)initWithText:(NSData *)terminated name:(NSString *)name comDialect:(UDMenuDialect *)dialect {
    self = [self initWithParser:nil name:name dialect:dialect];
    if (self) {
        _text = terminated;
        _start = _current = terminated.bytes;
        UD_COM_BeginParseSession(&_session);
    }
    return self;
}

/// trap_PC_LoadGlobalDefines: @a dialect's defines file read through
/// @a parser, its defines kept for the file it loads next (the UI's: the
/// cgame loads none).
static void UDLoadGlobalDefines(idParser *parser, UDMenuDialect *dialect, UDMenuModule module) {
    if (dialect.readsStringEdKeys) [parser setFlags:[parser flags] | LEXFL_ALLOWATSIGNNAMES];
    if (!dialect.globalDefinesFile || module != UDMenuModuleUI) return;
    if (![parser loadFile:dialect.globalDefinesFile isOSPath:NO error:NULL]) return;
    idToken token;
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
        // PC_StartParseSession: ui.FS_ReadFile
        void *buffer = NULL;
        int len = [fileSystem readFile:path buffer:&buffer timestamp:NULL error:NULL];
        if (len <= 0 || !buffer) {
            if (buffer) [fileSystem freeFile:buffer error:NULL];
            return nil;
        }
        NSData *text = [NSData dataWithBytes:buffer length:len];
        [fileSystem freeFile:buffer error:NULL];
        self = [self initWithText:UDTerminated(text) name:path comDialect:dialect];
        _fileSystem = fileSystem;
        _module = module;
        return self;
    }
    idParser *parser = [[idParser alloc] initWithFileSystem:fileSystem];
    NSMutableArray *diagnostics = [NSMutableArray array];
    parser.diagnostics = diagnostics;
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
        self = [self initWithText:terminated name:path comDialect:dialect];
        _fileSystem = fileSystem;
        _module = module;
        return self;
    }
    idParser *parser = [[idParser alloc] initWithFileSystem:fileSystem];
    NSMutableArray *diagnostics = [NSMutableArray array];
    parser.diagnostics = diagnostics;
    if (fileSystem) UDLoadGlobalDefines(parser, dialect, module);
    else if (dialect.readsStringEdKeys) [parser setFlags:[parser flags] | LEXFL_ALLOWATSIGNNAMES];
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

#pragma mark - COM_ParseExt's words (Jedi Academy single player)

/// COM_ParseExt( &bufferCurrent, allowLineBreaks ) into @a token: NO where
/// the text has ended (bufferCurrent NULL), where the engine's reading would
/// go on reading "" for ever.
- (BOOL)comParse:(idToken *)token allowLineBreaks:(BOOL)allowLineBreaks {
    char com_token[UD_MAX_TOKEN_CHARS];
    idToken_Clear(token);
    if (!_current) return NO;
    UD_COM_ParseExtIn(&_session, &_current, allowLineBreaks, com_token);
    snprintf(token->text, MAX_TOKEN_CHARS, "%s", com_token);
    token->length = (int)strlen(token->text);
    token->type = TT_NAME;
    if (_session.tokenStart) {
        _comTokenStart = (int)(_session.tokenStart - _start);
        _comTokenEnd = _current ? (int)(_current - _start) : (int)(_text.length - 1);
    }
    return _current != NULL || token->text[0];
}

/*
PC_ParseString (ui_shared.cpp): COM_ParseString's word, the line breaks
before it skipped. (COM_ParseString's check of its EOF compares the pointer,
never NULL: it never fails, and the empty words of the line breaks are
skipped until there is one; at the end of the text that is for ever. An
empty quoted string is skipped too.)
*/
- (BOOL)comParseString:(idToken *)token {
    while ([self comParse:token allowLineBreaks:NO]) {
        if (token->text[0]) return YES;
    }
    return NO;
}

#pragma mark - Reading

- (BOOL)readToken:(idToken *)token {
    if (!_parser) {
        // PC_ParseExt: COM_ParseExt( &bufferCurrent, qtrue )
        return [self comParse:token allowLineBreaks:YES];
    }
    BOOL read = [_parser readToken:token error:NULL];
    if (_diagnostics.count) [self takeDiagnostics];
    if (!read) idToken_Clear(token);
    return read;
}

- (BOOL)readWord:(idToken *)token {
    return _parser ? [self readToken:token] : [self comParseString:token];
}

- (int)tokenStart { return _parser ? [_parser baseTokenStart] : _comTokenStart; }
- (int)tokenEnd { return _parser ? [_parser baseTokenEnd] : _comTokenEnd; }
- (int)line { return _parser ? [_parser lineNum] : UD_COM_GetCurrentParseLine(&_session); }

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

    if (!_parser) {
        [self comParse:&token allowLineBreaks:NO];
        if (token.text[0] == 0) {
            [self warning:@"unexpected EOF in COM_ParseFloat"];
            return NO;
        }
        *f = atof(token.text);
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
    if (!_parser) {
        [self comParse:&token allowLineBreaks:NO];
        if (token.text[0] == 0) {
            [self warning:@"unexpected EOF in COM_ParseInt"];
            return NO;
        }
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

    if (!_parser) {
        if (![self comParseString:&token])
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
PC_Script_Parse: the dialect's buffer; Jedi Academy single player's reads
PC_ParseExt's words, a brace their first character
=================
*/
- (BOOL)parseScript:(NSString *__strong *)out {
    int size = MIN(self.dialect.scriptLength, UD_MAX_SCRIPT_LENGTH);
    char script[UD_MAX_SCRIPT_LENGTH];
    idToken token;
    BOOL words = (_parser == nil);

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
