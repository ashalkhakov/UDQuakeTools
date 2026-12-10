/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuSource.m — ui_shared.c's PC_ functions (ioq3, code/ui/ui_shared.c)
 * over idParser, which reads as botlib's precompiler (l_precomp.c) does:
 * #include and #define, strings concatenated, their escapes read.
 */

#import "UDMenuSource.h"
#import "idParser.h"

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
    idParser *_parser;
    NSData *_text;              // what a memory source reads (the lexer does not copy it)
    NSMutableArray<NSDictionary *> *_diagnostics;
    NSString *_baseFullName;    // the lexer's name of the file (its full path)
}

- (instancetype)initWithParser:(idParser *)parser name:(NSString *)name {
    self = [super init];
    if (self) {
        _parser = parser;
        _fileName = [name copy];
        _baseFullName = [parser fileName];
        _problems = [NSMutableArray array];
    }
    return self;
}

- (instancetype)initWithFile:(NSString *)path fileSystem:(id<idFileSystemReading>)fileSystem {
    idParser *parser = [[idParser alloc] initWithFileSystem:fileSystem];
    NSMutableArray *diagnostics = [NSMutableArray array];
    parser.diagnostics = diagnostics;
    if (![parser loadFile:path isOSPath:NO error:NULL]) return nil;
    self = [self initWithParser:parser name:path];
    _diagnostics = diagnostics;
    return self;
}

- (instancetype)initWithText:(NSData *)text name:(NSString *)path fileSystem:(id<idFileSystemReading>)fileSystem {
    idParser *parser = [[idParser alloc] initWithFileSystem:fileSystem];
    NSMutableArray *diagnostics = [NSMutableArray array];
    parser.diagnostics = diagnostics;
    NSMutableData *terminated = [text mutableCopy];
    [terminated appendBytes:"" length:1];
    [parser loadMemory:terminated.bytes length:(int)text.length name:path error:NULL];
    self = [self initWithParser:parser name:path];
    _text = terminated;
    _diagnostics = diagnostics;
    return self;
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

- (BOOL)readToken:(idToken *)token {
    BOOL read = [_parser readToken:token error:NULL];
    if (_diagnostics.count) [self takeDiagnostics];
    if (!read) idToken_Clear(token);
    return read;
}

- (int)tokenStart { return [_parser baseTokenStart]; }
- (int)tokenEnd { return [_parser baseTokenEnd]; }
- (int)line { return [_parser lineNum]; }

- (void)error:(NSString *)format, ... {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSString *file = [self nameOfFile:[_parser fileName]];
    [self.problems addObject:[[UDMenuProblem alloc] initWithFile:file line:[_parser lineNum] message:message isError:YES]];
}

/*
=================
PC_Float_Parse
=================
*/
- (BOOL)parseFloat:(float *)f {
    idToken token;
    int negative = NO;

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
PC_Color_Parse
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
PC_Int_Parse
=================
*/
- (BOOL)parseInt:(int *)i {
    idToken token;
    int negative = NO;

    if (!i)
        return NO;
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
PC_Rect_Parse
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

/*
=================
PC_String_Parse
=================
*/
- (BOOL)parseString:(NSString *__strong *)out {
    idToken token;

    if (![self readToken:&token])
        return NO;

    *out = [NSString stringWithUTF8String:token.text] ?: [NSString stringWithCString:token.text encoding:NSISOLatin1StringEncoding];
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
PC_Script_Parse
=================
*/
- (BOOL)parseScript:(NSString *__strong *)out {
    char script[UD_MAX_SCRIPT_LENGTH];
    idToken token;

    memset(script, 0, sizeof(script));
    // scripts start with { and have ; separated command lists.. commands are command, arg..
    // basically we want everything between the { } as it will be interpreted at run time

    if (![self readToken:&token])
        return NO;
    if (strcasecmp(token.text, "{") != 0) {
        return NO;
    }

    while ( 1 ) {
        if (![self readToken:&token])
            return NO;

        if (strcasecmp(token.text, "}") == 0) {
            *out = [NSString stringWithUTF8String:script] ?: [NSString stringWithCString:script encoding:NSISOLatin1StringEncoding];
            return YES;
        }

        char quoted[MAX_TOKEN_CHARS + 3];
        if (token.text[1] != '\0') {
            snprintf(quoted, sizeof(quoted), "\"%s\"", token.text);
        } else {
            snprintf(quoted, sizeof(quoted), "%s", token.text);
        }
        Q_strcat(script, UD_MAX_SCRIPT_LENGTH, quoted);
        Q_strcat(script, UD_MAX_SCRIPT_LENGTH, " ");
    }
    return NO;
}

@end
