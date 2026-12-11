/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusScript.m — an ICARUS script's text compiled to the blocks of its
 * .IBI (docs/specs/jka/icarus.md, sections c to e).
 */

#import "UDIcarusScript.h"
#import "UDIcarusTokenizer.h"

#pragma mark - Words

typedef struct UDIcarusWord {
    const char *word;
    int code;
} UDIcarusWord;

/// The statements' names (Data/icarus.json's statementWords): a block's
/// code, a value function's, or a variable's type.
static const UDIcarusWord UDStatementWords[] = {
    { "affect", UDIcarusID_AFFECT }, { "sound", UDIcarusID_SOUND }, { "move", UDIcarusID_MOVE },
    { "rotate", UDIcarusID_ROTATE }, { "wait", UDIcarusID_WAIT }, { "set", UDIcarusID_SET },
    { "loop", UDIcarusID_LOOP }, { "print", UDIcarusID_PRINT }, { "tag", UDIcarusID_TAG },
    { "use", UDIcarusID_USE }, { "flush", UDIcarusID_FLUSH }, { "run", UDIcarusID_RUN },
    { "kill", UDIcarusID_KILL }, { "remove", UDIcarusID_REMOVE }, { "camera", UDIcarusID_CAMERA },
    { "get", UDIcarusID_GET }, { "random", UDIcarusID_RANDOM }, { "if", UDIcarusID_IF },
    { "else", UDIcarusID_ELSE }, { "rem", UDIcarusID_REM }, { "float", UDIcarusTK_FLOAT },
    { "vector", UDIcarusTK_VECTOR }, { "string", UDIcarusTK_STRING }, { "task", UDIcarusID_TASK },
    { "do", UDIcarusID_DO }, { "declare", UDIcarusID_DECLARE }, { "free", UDIcarusID_FREE },
    { "dowait", UDIcarusID_DOWAIT }, { "signal", UDIcarusID_SIGNAL }, { "waitsignal", UDIcarusID_WAITSIGNAL },
    { "play", UDIcarusID_PLAY },
};

/// The words written as numbers (typeWords).
static const UDIcarusWord UDTypeWords[] = {
    { "ANGLES", UDIcarusTYPE_ANGLES }, { "ORIGIN", UDIcarusTYPE_ORIGIN }, { "INSERT", UDIcarusTYPE_INSERT },
    { "FLUSH", UDIcarusTYPE_FLUSH }, { "FLOAT", UDIcarusTK_FLOAT }, { "INT", UDIcarusTK_INT },
    { "VECTOR", UDIcarusTK_VECTOR }, { "STRING", UDIcarusTK_STRING }, { "PAN", UDIcarusTYPE_PAN },
    { "ZOOM", UDIcarusTYPE_ZOOM }, { "MOVE", UDIcarusTYPE_MOVE }, { "FADE", UDIcarusTYPE_FADE },
    { "PATH", UDIcarusTYPE_PATH }, { "ENABLE", UDIcarusTYPE_ENABLE }, { "DISABLE", UDIcarusTYPE_DISABLE },
    { "SHAKE", UDIcarusTYPE_SHAKE }, { "ROLL", UDIcarusTYPE_ROLL }, { "TRACK", UDIcarusTYPE_TRACK },
    { "FOLLOW", UDIcarusTYPE_FOLLOW }, { "DISTANCE", UDIcarusTYPE_DISTANCE },
};

/// @a word's code among @a words (case ignored); 0 for none.
static int UDCodeOfWord(NSString *word, const UDIcarusWord *words, size_t count) {
    const char *text = word.UTF8String;
    for (size_t i = 0; i < count; i++) {
        if (strcasecmp(text, words[i].word) == 0) return words[i].code;
    }
    return 0;
}

static int UDStatementCode(NSString *word) {
    return UDCodeOfWord(word, UDStatementWords, sizeof UDStatementWords / sizeof UDStatementWords[0]);
}

static int UDTypeCode(NSString *word) {
    return UDCodeOfWord(word, UDTypeWords, sizeof UDTypeWords / sizeof UDTypeWords[0]);
}

static BOOL UDIsWord(UDIcarusToken *token, const char *word) {
    return token.type == UDIcarusTK_IDENTIFIER && strcasecmp(token.text.UTF8String, word) == 0;
}

/// What a token is, in a message.
static NSString *UDKindOfToken(UDIcarusToken *token) {
    switch (token.type) {
        case UDIcarusTK_STRING: return @"a string";
        case UDIcarusTK_CHAR: return @"a character";
        case UDIcarusTK_IDENTIFIER: return @"a name";
        case UDIcarusTK_FLOAT: return @"a decimal number";
        case UDIcarusTK_INT: return @"an integer";
        default: return @"something else";
    }
}

/// A string literal's or character literal's bytes as a member holds
/// them: each '#' a line break, then a zero byte.
static NSData *UDStringMemberData(UDIcarusToken *token) {
    NSMutableData *data = [(token.bytes ?: [token.text dataUsingEncoding:NSISOLatin1StringEncoding
                                                       allowLossyConversion:YES] ?: [NSData data]) mutableCopy];
    unsigned char *bytes = data.mutableBytes;
    for (NSUInteger i = 0; i < data.length; i++) {
        if (bytes[i] == '#') bytes[i] = '\n';
    }
    [data appendBytes:"" length:1];
    return data;
}

#pragma mark - The compilation

@interface UDIcarusCompilation ()
- (instancetype)initWithBlocks:(NSArray<UDIcarusBlock *> *)blocks
                      problems:(NSArray<UDConfigProblem *> *)problems
                      badBlock:(int)badBlock;
@end

@implementation UDIcarusCompilation

- (instancetype)initWithBlocks:(NSArray<UDIcarusBlock *> *)blocks
                      problems:(NSArray<UDConfigProblem *> *)problems
                      badBlock:(int)badBlock {
    if ((self = [super init])) {
        _blocks = [blocks copy];
        _problems = [problems copy];
        _badBlock = badBlock;
        _data = badBlock == 0 ? [UDIcarusBlockStream dataOfBlocks:_blocks] : nil;
    }
    return self;
}

@end

#pragma mark - The compiler

/// Reads a text's statements and writes their blocks.
@interface UDIcarusCompiler : NSObject
- (instancetype)initWithText:(NSData *)text;
- (UDIcarusCompilation *)compile;
@end

@implementation UDIcarusCompiler {
    UDIcarusTokenizer *_tokenizer;
    /// The token given back, to be read again.
    UDIcarusToken *_givenBack;
    /// Where the last token read starts: where a problem is.
    NSUInteger _location;
    NSMutableArray<UDIcarusBlock *> *_blocks;
    NSMutableArray<UDConfigProblem *> *_problems;
    /// The block being read.
    UDIcarusBlock *_block;
    /// The variables declared by float, vector and string.
    NSMutableSet<NSString *> *_variables;
}

- (instancetype)initWithText:(NSData *)text {
    if ((self = [super init])) {
        _tokenizer = [[UDIcarusTokenizer alloc] initWithText:text];
        _blocks = [NSMutableArray array];
        _problems = [NSMutableArray array];
        _variables = [NSMutableSet set];
    }
    return self;
}

#pragma mark Tokens

- (UDIcarusToken *)takeWithLineBreaks:(BOOL)lineBreaks {
    UDIcarusToken *token = _givenBack;
    _givenBack = nil;
    if (token == nil) token = [_tokenizer nextTokenWithLineBreaks:lineBreaks];
    _location = token.range.location;
    return token;
}

/// The next token of a statement's arguments (line breaks among the blanks).
- (UDIcarusToken *)take {
    return [self takeWithLineBreaks:NO];
}

- (void)giveBack:(UDIcarusToken *)token {
    _givenBack = token;
}

- (UDIcarusToken *)look {
    UDIcarusToken *token = [self take];
    [self giveBack:token];
    return token;
}

/// Whether the top level has more to read: text, or a name or a symbol
/// given back.
- (BOOL)hasMore {
    if (_givenBack != nil) {
        switch (_givenBack.type) {
            case UDIcarusTK_INT:
            case UDIcarusTK_FLOAT:
            case UDIcarusTK_STRING:
            case UDIcarusTK_CHAR:
            case UDIcarusTK_EOF:
                break;
            default:
                return YES;
        }
    }
    return _tokenizer.hasUnreadText;
}

/// Reports @a message at the last token read; NO, for the reader to return.
- (BOOL)fail:(NSString *)message {
    [_problems addObject:[[UDConfigProblem alloc] initWithMessage:message location:_location error:YES]];
    return NO;
}

#pragma mark The top level

- (UDIcarusCompilation *)compile {
    int statements = 0, braces = 0, parentheses = 0;
    int badBlock = 0;
    NSString *stop = nil;
    [_tokenizer preReadLine];
    while (stop == nil && badBlock == 0 && [self hasMore]) {
        UDIcarusToken *token = [self takeWithLineBreaks:YES];
        switch (token.type) {
            case UDIcarusTK_EOL:
                [_tokenizer preReadLine];
                break;
            case UDIcarusTK_IDENTIFIER:
                statements++;
                if (![self readStatement:token]) badBlock = statements;
                break;
            case UDIcarusTK_STRING:
            case UDIcarusTK_CHAR:
                stop = @"a string cannot start a statement";
                break;
            case UDIcarusTK_INT:
                stop = @"an integer cannot start a statement";
                break;
            case UDIcarusTK_FLOAT:
                stop = @"a decimal number cannot start a statement";
                break;
            case UDIcarusTK_BLOCK_START:
                if (parentheses > 0) stop = @"a brace inside parentheses";
                else braces++;
                break;
            case UDIcarusTK_BLOCK_END:
                if (parentheses > 0) {
                    stop = @"a brace inside parentheses";
                } else {
                    [_blocks addObject:[[UDIcarusBlock alloc] initWithID:UDIcarusID_BLOCK_END]];
                    braces--;
                }
                break;
            case UDIcarusTK_OPEN_PARENTHESIS:
                braces++;
                parentheses++;
                break;
            case UDIcarusTK_CLOSED_PARENTHESIS:
                braces--;
                parentheses--;
                if (parentheses < 0) stop = @"')' closes no '('";
                break;
            case UDIcarusTK_VECTOR_START:
            case UDIcarusTK_VECTOR_END:
                stop = @"a vector cannot start a statement";
                break;
            default:
                break;
        }
    }
    if (stop == nil && badBlock == 0) {
        if (braces != 0) stop = @"the braces do not balance: a '{' is not closed or a '}' closes none";
        else if (parentheses != 0) stop = @"a '(' is not closed";
    }
    if (stop != nil) {
        [self fail:stop];
        badBlock = statements == 0 ? 1 : -statements;
    }
    [_tokenizer finish];
    [_problems addObjectsFromArray:_tokenizer.problems];
    [UDConfigProblem sortStably:_problems];
    return [[UDIcarusCompilation alloc] initWithBlocks:_blocks problems:_problems badBlock:badBlock];
}

#pragma mark Statements

/// Reads the statement @a name starts; NO where compiling stops.
- (BOOL)readStatement:(UDIcarusToken *)name {
    NSString *statement = name.text.lowercaseString;
    int code = UDStatementCode(name.text);
    switch (code) {
        case 0:
        case UDIcarusID_RANDOM:
            return [self fail:[NSString stringWithFormat:@"unknown statement '%@'", name.text]];
        case UDIcarusID_GET:
            return [self fail:@"get ( … ) is a value, not a statement"];
        case UDIcarusID_TAG:
            return [self fail:@"tag ( … ) is a value, not a statement"];
        case UDIcarusTK_FLOAT:
        case UDIcarusTK_VECTOR:
        case UDIcarusTK_STRING:
            [self readVariableOfType:code];
            return YES;
        case UDIcarusID_REM:
            [self readRem];
            return YES;
        case UDIcarusID_DOWAIT:
            [self readDowait];
            return YES;
        case UDIcarusID_SIGNAL:
        case UDIcarusID_WAITSIGNAL:
        case UDIcarusID_PLAY:
            // read on: a failure is reported, and compiling goes on
            [self readBlock:code statement:statement];
            return YES;
        default:
            return [self readBlock:code statement:statement];
    }
}

/// Reads a statement that writes one block of @a code, and writes it.
- (BOOL)readBlock:(int)code statement:(NSString *)statement {
    _block = [[UDIcarusBlock alloc] initWithID:code];
    BOOL read;
    switch (code) {
        case UDIcarusID_ELSE:
            read = YES;
            break;
        case UDIcarusID_AFFECT: read = [self readAffect]; break;
        case UDIcarusID_SOUND: read = [self readSound]; break;
        case UDIcarusID_MOVE: read = [self readMove]; break;
        case UDIcarusID_ROTATE: read = [self readRotate]; break;
        case UDIcarusID_WAIT: read = [self readWait]; break;
        case UDIcarusID_SET: read = [self readSet]; break;
        case UDIcarusID_LOOP: read = [self readLoop]; break;
        case UDIcarusID_FLUSH: read = [self expectOpening:statement] && [self expectClosing:statement]; break;
        case UDIcarusID_CAMERA: read = [self readCamera]; break;
        case UDIcarusID_IF: read = [self readIf]; break;
        case UDIcarusID_DECLARE: read = [self readDeclare]; break;
        case UDIcarusID_PLAY:
            read = [self expectOpening:statement] && [self readString] && [self readString] && [self expectClosing:statement];
            break;
        default:
            // print, use, run, kill, remove, task, do, free, signal, waitsignal
            read = [self expectOpening:statement] && [self readString] && [self expectClosing:statement];
            break;
    }
    if (read) [_blocks addObject:_block];
    return read;
}

- (BOOL)expectOpening:(NSString *)name {
    UDIcarusToken *token = [self take];
    if (token.type == UDIcarusTK_OPEN_PARENTHESIS) return YES;
    [self giveBack:token];
    return [self fail:[NSString stringWithFormat:@"%@: expected '(' after its name", name]];
}

- (BOOL)expectClosing:(NSString *)name {
    UDIcarusToken *token = [self take];
    if (token.type == UDIcarusTK_CLOSED_PARENTHESIS) return YES;
    [self giveBack:token];
    return [self fail:[NSString stringWithFormat:@"%@: expected ')' after its arguments", name]];
}

- (BOOL)readAffect {
    if (![self expectOpening:@"affect"] || ![self readString]) return NO;
    UDIcarusToken *mode = [self take];
    if (mode.type != UDIcarusTK_IDENTIFIER) return [self fail:@"affect: expected FLUSH or INSERT"];
    if (UDIsWord(mode, "get")) return [self fail:@"affect: the mode cannot be a get ( … )"];
    int code = UDTypeCode(mode.text);
    if (code != UDIcarusTYPE_FLUSH && code != UDIcarusTYPE_INSERT) {
        return [self fail:[NSString stringWithFormat:@"affect: '%@' is neither FLUSH nor INSERT", mode.text]];
    }
    if (![self expectClosing:@"affect"]) return NO;
    if ([self look].type != UDIcarusTK_BLOCK_START) return [self fail:@"affect: expected '{' after it"];
    [_block writeID:UDIcarusTK_FLOAT float:(float)code];
    return YES;
}

- (BOOL)readSound {
    return [self expectOpening:@"sound"] && [self readName] && [self readString] && [self expectClosing:@"sound"];
}

- (BOOL)readMove {
    if (![self expectOpening:@"move"] || ![self readVector]) return NO;
    UDIcarusToken *next = [self look];
    if (next.type == UDIcarusTK_VECTOR_START || next.type == UDIcarusTK_IDENTIFIER) {
        if (![self readVector]) return NO;
    }
    return [self readNumber] && [self expectClosing:@"move"];
}

- (BOOL)readRotate {
    return [self expectOpening:@"rotate"] && [self readVector] && [self readNumber] && [self expectClosing:@"rotate"];
}

- (BOOL)readWait {
    if (![self expectOpening:@"wait"]) return NO;
    BOOL read = [self look].type == UDIcarusTK_STRING ? [self readString] : [self readNumber];
    return read && [self expectClosing:@"wait"];
}

- (BOOL)readSet {
    if (![self expectOpening:@"set"] || ![self readString]) return NO;
    UDIcarusToken *value = [self take];
    if (UDIsWord(value, "get")) {
        if (![self readGet]) return NO;
    } else if (value.type == UDIcarusTK_INT || value.type == UDIcarusTK_FLOAT) {
        [self giveBack:value];
        if (![self readNumber]) return NO;
    } else if (value.type == UDIcarusTK_STRING) {
        [self giveBack:value];
        if (![self readString]) return NO;
    } else if (value.type == UDIcarusTK_VECTOR_START) {
        [self giveBack:value];
        if (![self readVector]) return NO;
    } else if (UDIsWord(value, "tag")) {
        [self readTag];  // a failure is reported; the statement goes on
    } else if (UDIsWord(value, "random")) {
        [self readRandom];
    } else {
        return [self fail:@"set: the value must be a number, a string, a vector, get, tag or random"];
    }
    return [self expectClosing:@"set"];
}

- (BOOL)readLoop {
    if (![self expectOpening:@"loop"]) return NO;
    if ([self look].type == UDIcarusTK_CLOSED_PARENTHESIS) {
        [_block writeID:UDIcarusTK_FLOAT float:-1.0f];
    } else if (![self readNumber]) {
        return NO;
    }
    return [self expectClosing:@"loop"];
}

- (BOOL)readCamera {
    if (![self expectOpening:@"camera"]) return NO;
    NSString *command = [self readWord];
    if (command == nil) return NO;
    int code = UDTypeCode(command);
    BOOL read = YES;
    switch (code) {
        case UDIcarusTYPE_PAN:
            [_block writeID:UDIcarusTK_FLOAT float:(float)code];
            read = [self readVector] && [self readVector] && [self readNumber];
            break;
        case UDIcarusTYPE_ZOOM:
        case UDIcarusTYPE_SHAKE:
        case UDIcarusTYPE_ROLL:
        case UDIcarusTYPE_DISTANCE:
            [_block writeID:UDIcarusTK_FLOAT float:(float)code];
            read = [self readNumber] && [self readNumber];
            break;
        case UDIcarusTYPE_MOVE:
            [_block writeID:UDIcarusTK_FLOAT float:(float)code];
            read = [self readVector] && [self readNumber];
            break;
        case UDIcarusTYPE_FADE:
            [_block writeID:UDIcarusTK_FLOAT float:(float)code];
            read = [self readVector] && [self readNumber] && [self readVector] && [self readNumber] && [self readNumber];
            break;
        case UDIcarusTYPE_PATH:
            [_block writeID:UDIcarusTK_FLOAT float:(float)code];
            read = [self readString];
            break;
        case UDIcarusTYPE_TRACK:
        case UDIcarusTYPE_FOLLOW:
            [_block writeID:UDIcarusTK_FLOAT float:(float)code];
            read = [self readString] && [self readNumber] && [self readNumber];
            break;
        case UDIcarusTYPE_ENABLE:
        case UDIcarusTYPE_DISABLE:
            [_block writeID:UDIcarusTK_FLOAT float:(float)code];
            break;
        default:
            // another word: nothing written, nothing more read
            break;
    }
    return read && [self expectClosing:@"camera"];
}

- (BOOL)readIf {
    return [self expectOpening:@"if"] && [self readAny] && [self readOperator] && [self readAny]
        && [self expectClosing:@"if"];
}

- (BOOL)readDeclare {
    if (![self expectOpening:@"declare"]) return NO;
    NSString *type = [self readWord];
    if (type == nil) return NO;
    int code = UDTypeCode(type);
    if (code != UDIcarusTK_FLOAT && code != UDIcarusTK_VECTOR && code != UDIcarusTK_STRING) {
        return [self fail:[NSString stringWithFormat:@"declare: '%@' is not FLOAT, VECTOR or STRING", type]];
    }
    [_block writeID:UDIcarusTK_FLOAT float:(float)code];
    return [self readString] && [self expectClosing:@"declare"];
}

/// rem ( [S] ): read on, writes nothing.
- (void)readRem {
    _block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_REM];
    if (![self expectOpening:@"rem"]) return;
    if ([self look].type == UDIcarusTK_CLOSED_PARENTHESIS) {
        [self take];
        return;
    }
    [self readString];
    [self expectClosing:@"rem"];
}

/// dowait ( S ): read on; a do, then a wait for what it names.
- (void)readDowait {
    _block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_DO];
    if (![self expectOpening:@"dowait"] || ![self readString] || ![self expectClosing:@"dowait"]) return;
    NSData *named = _block.members.firstObject.data ?: [NSData data];
    const char *bytes = named.bytes;
    const char *zero = named.length ? memchr(bytes, 0, named.length) : NULL;
    NSMutableData *string = [[named subdataWithRange:NSMakeRange(0, zero ? (NSUInteger)(zero - bytes) : named.length)] mutableCopy];
    [string appendBytes:"" length:1];
    UDIcarusBlock *wait = [[UDIcarusBlock alloc] initWithID:UDIcarusID_WAIT];
    [wait addMember:[[UDIcarusMember alloc] initWithID:UDIcarusTK_STRING data:string]];
    [_blocks addObject:_block];
    [_blocks addObject:wait];
}

/// float, vector or string NAME: read on; a variable of that type.
- (void)readVariableOfType:(int)type {
    UDIcarusToken *name = [self take];
    NSString *text = name.text ?: @"";
    if ([_variables containsObject:text]) {
        [self fail:[NSString stringWithFormat:@"variable '%@' is declared twice", text]];
        return;
    }
    [_variables addObject:text];
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusTYPE_VARIABLE];
    [block writeID:UDIcarusTK_FLOAT float:(float)type];
    [block writeID:UDIcarusTK_STRING string:text];
    [_blocks addObject:block];
}

#pragma mark Arguments

/// A string, or get or random.
- (BOOL)readString {
    UDIcarusToken *token = [self take];
    if (UDIsWord(token, "get")) return [self readGet];
    if (UDIsWord(token, "random")) return [self readRandom];
    if (token.type == UDIcarusTK_STRING || token.type == UDIcarusTK_CHAR) {
        [_block addMember:[[UDIcarusMember alloc] initWithID:UDIcarusTK_STRING data:UDStringMemberData(token)]];
        return YES;
    }
    return [self fail:[NSString stringWithFormat:@"expected a string, found %@", UDKindOfToken(token)]];
}

/// A number, or get or random.
- (BOOL)readNumber {
    UDIcarusToken *token = [self take];
    if (UDIsWord(token, "get")) return [self readGet];
    if (UDIsWord(token, "random")) return [self readRandom];
    if (token.type == UDIcarusTK_INT) {
        [_block writeID:UDIcarusTK_FLOAT float:(float)token.intValue];
        return YES;
    }
    if (token.type == UDIcarusTK_FLOAT) {
        [_block writeID:UDIcarusTK_FLOAT float:token.floatValue];
        return YES;
    }
    return [self fail:[NSString stringWithFormat:@"expected a number, found %@", UDKindOfToken(token)]];
}

/// A bare name, or get.
- (BOOL)readName {
    UDIcarusToken *token = [self take];
    if (UDIsWord(token, "get")) return [self readGet];
    if (token.type == UDIcarusTK_IDENTIFIER) {
        [_block writeID:UDIcarusTK_IDENTIFIER string:token.text];
        return YES;
    }
    return [self fail:[NSString stringWithFormat:@"expected a name, found %@", UDKindOfToken(token)]];
}

/// < x y z >, or tag or get.
- (BOOL)readVector {
    UDIcarusToken *token = [self take];
    if (UDIsWord(token, "tag")) return [self readTag];
    if (UDIsWord(token, "get")) return [self readGet];
    if (token.type != UDIcarusTK_VECTOR_START) {
        [self giveBack:token];
        return [self fail:[NSString stringWithFormat:@"expected a vector, found %@", UDKindOfToken(token)]];
    }
    [_block writeID:UDIcarusTK_VECTOR float:(float)UDIcarusTK_VECTOR];
    // a component that fails is reported; the vector goes on
    for (int i = 0; i < 3; i++) [self readNumber];
    UDIcarusToken *end = [self take];
    if (end.type == UDIcarusTK_VECTOR_END) return YES;
    [self giveBack:end];
    return [self fail:@"expected '>' to end the vector"];
}

/// A word, its text; nil where the token is none.
- (NSString *)readWord {
    UDIcarusToken *token = [self take];
    if (token.type == UDIcarusTK_IDENTIFIER) return token.text;
    [self fail:[NSString stringWithFormat:@"expected a word, found %@", UDKindOfToken(token)]];
    return nil;
}

/// Either side of an if: any value.
- (BOOL)readAny {
    UDIcarusToken *token = [self take];
    if (UDIsWord(token, "get")) return [self readGet];
    if (UDIsWord(token, "random")) return [self readRandom];
    if (UDIsWord(token, "tag")) return [self readTag];
    switch (token.type) {
        case UDIcarusTK_INT:
        case UDIcarusTK_FLOAT:
            [self giveBack:token];
            return [self readNumber];
        case UDIcarusTK_VECTOR_START:
            [self giveBack:token];
            return [self readVector];
        case UDIcarusTK_STRING:
        case UDIcarusTK_CHAR:
            [self giveBack:token];
            return [self readString];
        case UDIcarusTK_IDENTIFIER:
            [self giveBack:token];
            return [self readName];
        default:
            return [self fail:[NSString stringWithFormat:@"if: expected a value, found %@", UDKindOfToken(token)]];
    }
}

/// An if's comparison.
- (BOOL)readOperator {
    UDIcarusToken *token = [self take];
    if (UDIsWord(token, "get") || UDIsWord(token, "random")) {
        return [self fail:@"if: the comparison cannot be a get ( … ) or a random ( … )"];
    }
    int code;
    switch (token.type) {
        case UDIcarusTK_EQUALS: code = UDIcarusTK_EQUALS; break;
        case UDIcarusTK_NOT: code = UDIcarusTK_NOT; break;
        case UDIcarusTK_VECTOR_START: code = UDIcarusTK_LESS_THAN; break;
        case UDIcarusTK_VECTOR_END: code = UDIcarusTK_GREATER_THAN; break;
        default:
            return [self fail:[NSString stringWithFormat:@"expected =, !, < or >, found %@", UDKindOfToken(token)]];
    }
    [_block writeID:code int:0];
    return YES;
}

#pragma mark Value functions

/// get ( TYPE , NAME ), its name read.
- (BOOL)readGet {
    [_block writeID:UDIcarusID_GET float:(float)UDIcarusID_GET];
    if (![self expectOpening:@"get"]) return NO;
    NSString *type = [self readWord];
    if (type == nil) return NO;
    int code = UDTypeCode(type);
    if (code != UDIcarusTK_FLOAT && code != UDIcarusTK_INT && code != UDIcarusTK_VECTOR && code != UDIcarusTK_STRING) {
        return [self fail:[NSString stringWithFormat:@"get: '%@' is not FLOAT, INT, VECTOR or STRING", type]];
    }
    [_block writeID:UDIcarusTK_FLOAT float:(float)code];
    return [self readString] && [self expectClosing:@"get"];
}

/// random ( LOW , HIGH ), its name read.
- (BOOL)readRandom {
    [_block writeID:UDIcarusID_RANDOM float:16777216.0f];
    return [self expectOpening:@"random"] && [self readNumber] && [self readNumber] && [self expectClosing:@"random"];
}

/// tag ( NAME , PART ), its name read.
- (BOOL)readTag {
    [_block writeID:UDIcarusID_TAG float:(float)UDIcarusID_TAG];
    if (![self expectOpening:@"tag"] || ![self readString]) return NO;
    NSString *part = [self readWord] ?: @"";
    int code = UDTypeCode(part);
    if (code != UDIcarusTYPE_ORIGIN && code != UDIcarusTYPE_ANGLES) {
        return [self fail:[NSString stringWithFormat:@"tag: '%@' is neither ORIGIN nor ANGLES", part]];
    }
    [_block writeID:UDIcarusTK_FLOAT float:(float)code];
    return [self expectClosing:@"tag"];
}

@end

#pragma mark - The script

@implementation UDIcarusScript

+ (UDIcarusCompilation *)compileText:(NSData *)text {
    return [[[UDIcarusCompiler alloc] initWithText:text] compile];
}

+ (NSArray<UDIcarusToken *> *)tokensOfText:(NSData *)text {
    UDIcarusTokenizer *tokenizer = [[UDIcarusTokenizer alloc] initWithText:text];
    NSMutableArray<UDIcarusToken *> *tokens = [NSMutableArray array];
    for (UDIcarusToken *token = [tokenizer nextTokenWithLineBreaks:YES]; token.type != UDIcarusTK_EOF;
         token = [tokenizer nextTokenWithLineBreaks:YES]) {
        [tokens addObject:token];
    }
    return tokens;
}

@end
