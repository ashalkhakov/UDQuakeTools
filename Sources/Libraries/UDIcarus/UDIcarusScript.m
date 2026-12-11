/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusScript.m — Interpreter.cpp (OpenJK's codemp/icarus, IBIze's
 * interpreter), ported: each statement read token by token and its block
 * written, the first error stopping it as it stops IBIze. What differs: the
 * error is a problem at the token it was found at, not a line printed; the
 * tokens IBIze leaked are freed.
 */

#import "UDIcarusScript.h"
#import "UDIcarusTokenizer.h"

#define UD_TK_EOF UDIcarusTK_EOF

@implementation UDIcarusToken

- (instancetype)initWithType:(int)type text:(NSString *)text range:(NSRange)range {
    self = [super init];
    if (self) {
        _type = type;
        _text = [text copy];
        _range = range;
    }
    return self;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<%d %@ %@>", _type, _text, NSStringFromRange(_range)];
}

@end

@interface UDIcarusCompilation ()
@property (nonatomic, readwrite) NSArray<UDIcarusBlock *> *blocks;
@property (nonatomic, readwrite, nullable) NSData *data;
@property (nonatomic, readwrite) NSArray<UDConfigProblem *> *problems;
@property (nonatomic, readwrite) int badBlock;
@end

@implementation UDIcarusCompilation
@end

#pragma mark - The tables

// m_symbolKeywords
static const UDIcarusKeyword UDSymbolKeywords[] = {
    { "{", UDIcarusTK_BLOCK_START },
    { "}", UDIcarusTK_BLOCK_END },
    { "<", UDIcarusTK_VECTOR_START },
    { ">", UDIcarusTK_VECTOR_END },
    { "(", UDIcarusTK_OPEN_PARENTHESIS },
    { ")", UDIcarusTK_CLOSED_PARENTHESIS },
    { "=", UDIcarusTK_EQUALS },
    { "!", UDIcarusTK_NOT },
    { "", UDIcarusTK_EOF },
};

// m_IDKeywords
static const UDIcarusKeyword UDIDKeywords[] = {
    { "AFFECT", UDIcarusID_AFFECT },
    { "SOUND", UDIcarusID_SOUND },
    { "MOVE", UDIcarusID_MOVE },
    { "ROTATE", UDIcarusID_ROTATE },
    { "WAIT", UDIcarusID_WAIT },
    { "SET", UDIcarusID_SET },
    { "LOOP", UDIcarusID_LOOP },
    { "PRINT", UDIcarusID_PRINT },
    { "TAG", UDIcarusID_TAG },
    { "USE", UDIcarusID_USE },
    { "FLUSH", UDIcarusID_FLUSH },
    { "RUN", UDIcarusID_RUN },
    { "KILL", UDIcarusID_KILL },
    { "REMOVE", UDIcarusID_REMOVE },
    { "CAMERA", UDIcarusID_CAMERA },
    { "GET", UDIcarusID_GET },
    { "RANDOM", UDIcarusID_RANDOM },
    { "IF", UDIcarusID_IF },
    { "ELSE", UDIcarusID_ELSE },
    { "REM", UDIcarusID_REM },
    { "FLOAT", UDIcarusTK_FLOAT },
    { "VECTOR", UDIcarusTK_VECTOR },
    { "STRING", UDIcarusTK_STRING },
    { "TASK", UDIcarusID_TASK },
    { "DO", UDIcarusID_DO },
    { "DECLARE", UDIcarusID_DECLARE },
    { "FREE", UDIcarusID_FREE },
    { "DOWAIT", UDIcarusID_DOWAIT },
    { "SIGNAL", UDIcarusID_SIGNAL },
    { "WAITSIGNAL", UDIcarusID_WAITSIGNAL },
    { "PLAY", UDIcarusID_PLAY },
    { "", UDIcarusID_EOF },
};

// m_typeKeywords
static const UDIcarusKeyword UDTypeKeywords[] = {
    { "ANGLES", UDIcarusTYPE_ANGLES },
    { "ORIGIN", UDIcarusTYPE_ORIGIN },
    { "INSERT", UDIcarusTYPE_INSERT },
    { "FLUSH", UDIcarusTYPE_FLUSH },
    { "FLOAT", UDIcarusTK_FLOAT },
    { "INT", UDIcarusTK_INT },
    { "VECTOR", UDIcarusTK_VECTOR },
    { "STRING", UDIcarusTK_STRING },
    { "PAN", UDIcarusTYPE_PAN },
    { "ZOOM", UDIcarusTYPE_ZOOM },
    { "MOVE", UDIcarusTYPE_MOVE },
    { "FADE", UDIcarusTYPE_FADE },
    { "PATH", UDIcarusTYPE_PATH },
    { "ENABLE", UDIcarusTYPE_ENABLE },
    { "DISABLE", UDIcarusTYPE_DISABLE },
    { "SHAKE", UDIcarusTYPE_SHAKE },
    { "ROLL", UDIcarusTYPE_ROLL },
    { "TRACK", UDIcarusTYPE_TRACK },
    { "FOLLOW", UDIcarusTYPE_FOLLOW },
    { "DISTANCE", UDIcarusTYPE_DISTANCE },
    { "", UDIcarusTYPE_EOF },
};

#define MAX_STRING_SIZE 256
#define MAX_STRING_LENGTH UD_ICARUS_MAX_STRING_LENGTH

#pragma mark - The interpreter (CInterpreter)

@interface UDIcarusInterpreter : NSObject {
@public
    UDIcarusTokenizer *_tokenizer;
    NSMutableArray<UDIcarusBlock *> *_blocks;
    NSMutableArray<UDConfigProblem *> *_problems;
    NSMutableSet<NSString *> *_vars;
    int _badBlock;
}
@end

static void UDTokenizerError(void *context, const char *message, size_t location) {
    UDIcarusInterpreter *interpreter = (__bridge UDIcarusInterpreter *)context;
    NSString *text = [[NSString alloc] initWithBytes:message length:strlen(message) encoding:NSISOLatin1StringEncoding];
    [interpreter->_problems addObject:[[UDConfigProblem alloc] initWithMessage:text location:location error:YES]];
}

@implementation UDIcarusInterpreter

- (instancetype)init {
    self = [super init];
    if (self) {
        _blocks = [NSMutableArray array];
        _problems = [NSMutableArray array];
        _vars = [NSMutableSet set];
    }
    return self;
}

/// IBIze's Error(): what it prints, at the token it was reading; always false.
- (BOOL)stop:(NSString *)format, ... NS_FORMAT_FUNCTION(1, 2) {
    va_list arguments;
    va_start(arguments, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:arguments];
    va_end(arguments);
    size_t location = 0, end = 0;
    UDIcarusTokenizerLastToken(_tokenizer, &location, &end);
    message = [message stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    [_problems addObject:[[UDConfigProblem alloc] initWithMessage:message location:location error:YES]];
    if (_badBlock == 0) _badBlock = 1;
    return NO;
}

- (void)writeBlock:(UDIcarusBlock *)block {
    [_blocks addObject:block];
}

static NSString *UDString(const char *bytes) {
    return [[NSString alloc] initWithBytes:bytes length:strlen(bytes) encoding:NSISOLatin1StringEncoding] ?: @"";
}

/// CBlock::Write( TK_STRING …): the bytes and their 0.
static void UDWriteString(UDIcarusBlock *block, int memberID, const char *string) {
    [block addMember:[[UDIcarusMember alloc] initWithID:memberID data:[NSData dataWithBytes:string length:strlen(string) + 1]]];
}

- (UDIcarusTok *)getToken {
    return UDIcarusGetToken(_tokenizer, 0, 0);
}

- (void)putBack:(UDIcarusTok *)token {
    UDIcarusPutBackToken(_tokenizer, token, false, NULL, false);
}

#pragma mark Variables

- (BOOL)getVariable:(int)type {
    UDIcarusTok *token = [self getToken];
    NSString *varName = UDString(UDIcarusTokenStringValue(token));
    if ([_vars containsObject:varName]) {
        UDIcarusTokenDelete(token);
        return [self stop:@"\"%@\" : already exists", varName];
    }
    [_vars addObject:varName];
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusTYPE_VARIABLE];
    [block writeID:UDIcarusTK_FLOAT float:(float)type];
    UDWriteString(block, UDIcarusTK_STRING, UDIcarusTokenStringValue(token));
    [self writeBlock:block];
    UDIcarusTokenDelete(token);
    return YES;
}

#pragma mark Matching

static int FindSymbol(const char *name, const UDIcarusKeyword *table) {
    for (const UDIcarusKeyword *ids = table; strcmp(ids->keyword, "") != 0; ids++) {
        if (strcasecmp(name, ids->keyword) == 0) return ids->value;
    }
    return -1;
}

/// MatchTag, MatchGet, MatchRandom: the next token that ID, consumed.
- (BOOL)matchID:(int)wanted {
    UDIcarusTok *token = [self getToken];
    int found = FindSymbol(UDIcarusTokenStringValue(token), UDIDKeywords);
    if (found != wanted) {
        [self putBack:token];
        return NO;
    }
    UDIcarusTokenDelete(token);
    return YES;
}

- (BOOL)matchTag {
    return [self matchID:UDIcarusID_TAG];
}

- (BOOL)matchGet {
    return [self matchID:UDIcarusID_GET];
}

- (BOOL)matchRandom {
    return [self matchID:UDIcarusID_RANDOM];
}

- (BOOL)match:(int)tokenID {
    UDIcarusTok *token = [self getToken];
    if (UDIcarusTokenType(token) != tokenID) {
        [self putBack:token];
        return NO;
    }
    UDIcarusTokenDelete(token);
    return YES;
}

- (int)getNextType {
    UDIcarusTok *token = [self getToken];
    int type = UDIcarusTokenType(token);
    [self putBack:token];
    return type;
}

- (BOOL)lookAhead:(int)tokenID {
    UDIcarusTok *token = [self getToken];
    BOOL found = UDIcarusTokenType(token) == tokenID;
    [self putBack:token];
    return found;
}

static const char *GetTokenName(int tokenID) {
    switch (tokenID) {
        case UDIcarusTK_STRING: return "STRING";
        case UDIcarusTK_CHAR: return "CHARACTER";
        case UDIcarusTK_IDENTIFIER: return "IDENTIFIER";
        case UDIcarusTK_FLOAT: return "FLOAT";
        case UDIcarusTK_INT: return "INTEGER";
        default: return "UNKNOWN";
    }
}

#pragma mark Values

- (BOOL)getVector:(UDIcarusBlock *)block {
    if ([self matchTag]) return [self getTag:block];
    if ([self matchGet]) return [self getGet:block];
    if ([self match:UDIcarusTK_VECTOR_START]) {
        [block writeID:UDIcarusTK_VECTOR float:(float)UDIcarusTK_VECTOR];
        for (int i = 0; i < 3; i++) [self getFloat:block];
        if (![self match:UDIcarusTK_VECTOR_END]) return [self stop:@"syntax error : expected end of vector"];
        return YES;
    }
    return NO;
}

- (BOOL)getFloat:(UDIcarusBlock *)block {
    if ([self matchGet]) return [self getGet:block];
    if ([self matchRandom]) return [self getRandom:block];
    UDIcarusTok *token = [self getToken];
    int type = UDIcarusTokenType(token);
    // floats can accept either int or float values
    if (type != UDIcarusTK_FLOAT && type != UDIcarusTK_INT) {
        UDIcarusTokenDelete(token);
        return [self stop:@"syntax error : expected float; found %s", GetTokenName(type)];
    }
    if (type == UDIcarusTK_FLOAT) [block writeID:UDIcarusTK_FLOAT float:UDIcarusTokenFloatValue(token)];
    else [block writeID:UDIcarusTK_FLOAT float:(float)UDIcarusTokenIntValue(token)];
    UDIcarusTokenDelete(token);
    return YES;
}

- (BOOL)getInteger:(UDIcarusBlock *)block {
    return [self getFloat:block];
}

- (BOOL)getString:(UDIcarusBlock *)block {
    if ([self matchGet]) return [self getGet:block];
    if ([self matchRandom]) return [self getRandom:block];
    UDIcarusTok *token = [self getToken];
    int type = UDIcarusTokenType(token);
    if (type != UDIcarusTK_STRING && type != UDIcarusTK_CHAR) {
        UDIcarusTokenDelete(token);
        return [self stop:@"syntax error : expected string; found %s", GetTokenName(type)];
    }
    // UGLY HACK!!! (a # is a line break)
    const char *temptr = UDIcarusTokenStringValue(token);
    char temp[1024];
    if (strlen(temptr) + 1 > sizeof temp) {
        UDIcarusTokenDelete(token);
        return NO;
    }
    size_t length = strlen(temptr);
    for (size_t i = 0; i < length; i++) temp[i] = temptr[i] == '#' ? '\n' : temptr[i];
    temp[length] = 0;
    UDWriteString(block, UDIcarusTK_STRING, temp);
    UDIcarusTokenDelete(token);
    return YES;
}

- (BOOL)getIdentifier:(UDIcarusBlock *)block {
    if ([self matchGet]) return [self getGet:block];
    UDIcarusTok *token = [self getToken];
    int type = UDIcarusTokenType(token);
    if (type != UDIcarusTK_IDENTIFIER) {
        UDIcarusTokenDelete(token);
        return [self stop:@"syntax error : expected indentifier; found %s", GetTokenName(type)];
    }
    UDWriteString(block, UDIcarusTK_IDENTIFIER, UDIcarusTokenStringValue(token));
    UDIcarusTokenDelete(token);
    return YES;
}

- (BOOL)getEvaluator:(UDIcarusBlock *)block {
    if ([self matchGet]) return NO;
    if ([self matchRandom]) return NO;
    UDIcarusTok *token = [self getToken];
    int type = UDIcarusTokenType(token);
    UDIcarusTokenDelete(token);
    switch (type) {
        case UDIcarusTK_GREATER_THAN:
        case UDIcarusTK_LESS_THAN:
        case UDIcarusTK_EQUALS:
        case UDIcarusTK_NOT:
            break;
        case UDIcarusTK_VECTOR_START:
            type = UDIcarusTK_LESS_THAN;
            break;
        case UDIcarusTK_VECTOR_END:
            type = UDIcarusTK_GREATER_THAN;
            break;
        default:
            return [self stop:@"syntax error : expected operator type, found %s", GetTokenName(type)];
    }
    [block writeID:type int:0];
    return YES;
}

- (BOOL)getAny:(UDIcarusBlock *)block {
    if ([self matchGet]) return [self getGet:block];
    if ([self matchRandom]) return [self getRandom:block];
    if ([self matchTag]) return [self getTag:block];
    UDIcarusTok *token = [self getToken];
    switch (UDIcarusTokenType(token)) {
        case UDIcarusTK_FLOAT:
            [self putBack:token];
            return [self getFloat:block];
        case UDIcarusTK_INT:
            [self putBack:token];
            return [self getInteger:block];
        case UDIcarusTK_VECTOR_START:
            [self putBack:token];
            return [self getVector:block];
        case UDIcarusTK_STRING:
        case UDIcarusTK_CHAR:
            [self putBack:token];
            return [self getString:block];
        case UDIcarusTK_IDENTIFIER:
            [self putBack:token];
            return [self getIdentifier:block];
        default:
            UDIcarusTokenDelete(token);
            return NO;
    }
}

/// GetType: an identifier's name into @a get.
- (BOOL)getType:(char *)get {
    UDIcarusTok *token = [self getToken];
    int type = UDIcarusTokenType(token);
    if (type != UDIcarusTK_IDENTIFIER) {
        UDIcarusTokenDelete(token);
        return [self stop:@"syntax error : expected identifier; found %s", GetTokenName(type)];
    }
    const char *string = UDIcarusTokenStringValue(token);
    if (strlen(string) + 1 > MAX_STRING_LENGTH) {
        UDIcarusTokenDelete(token);
        [self stop:@"string exceeds 256 character limit"];
        return NO;
    }
    strcpy(get, string);
    UDIcarusTokenDelete(token);
    return YES;
}

#pragma mark Statements

- (BOOL)getID:(const char *)idName {
    int identifier = FindSymbol(idName, UDIDKeywords);
    if (identifier == -1) return [self stop:@"'%s' : unknown identifier", idName];
    switch (identifier) {
        case UDIcarusID_AFFECT: return [self getAffect];
        case UDIcarusID_WAIT: return [self getWait];
        case UDIcarusID_SET: return [self getSet];
        case UDIcarusID_LOOP: return [self getLoop];
        case UDIcarusID_PRINT: return [self getStringStatement:UDIcarusID_PRINT name:"print"];
        case UDIcarusID_USE: return [self getStringStatement:UDIcarusID_USE name:"use"];
        case UDIcarusID_FLUSH: return [self getFlush];
        case UDIcarusID_RUN: return [self getStringStatement:UDIcarusID_RUN name:"run"];
        case UDIcarusID_KILL: return [self getStringStatement:UDIcarusID_KILL name:"kill"];
        case UDIcarusID_REMOVE: return [self getStringStatement:UDIcarusID_REMOVE name:"remove"];
        case UDIcarusID_CAMERA: return [self getCamera];
        case UDIcarusID_SOUND: return [self getSound];
        case UDIcarusID_MOVE: return [self getMove];
        case UDIcarusID_ROTATE: return [self getRotate];
        case UDIcarusID_IF: return [self getIf];
        case UDIcarusID_ELSE: return [self getElse];
        case UDIcarusID_GET: return [self stop:@"syntax error : illegal use of \"get\""];
        case UDIcarusID_TAG: return [self stop:@"syntax error : illegal use of \"tag\""];
        case UDIcarusID_TASK: return [self getStringStatement:UDIcarusID_TASK name:"GetTask:"];
        case UDIcarusID_DO: return [self getStringStatement:UDIcarusID_DO name:"do"];
        case UDIcarusID_DECLARE: return [self getDeclare];
        case UDIcarusID_FREE: return [self getStringStatement:UDIcarusID_FREE name:"free"];
        // these IBIze reads on from whatever they found
        case UDIcarusID_REM: [self getRem]; break;
        case UDIcarusID_DOWAIT: [self getDoWait]; break;
        case UDIcarusID_SIGNAL: [self getStringStatement:UDIcarusID_SIGNAL name:"signal"]; break;
        case UDIcarusID_WAITSIGNAL: [self getStringStatement:UDIcarusID_WAITSIGNAL name:"waitsignal"]; break;
        case UDIcarusID_PLAY: [self getPlay]; break;
        // local variable types
        case UDIcarusTK_FLOAT:
        case UDIcarusTK_INT:
        case UDIcarusTK_STRING:
        case UDIcarusTK_VECTOR:
            [self getVariable:identifier];
            break;
        default:
            return [self stop:@"'%s' : unknown identifier", idName];
    }
    return YES;
}

- (BOOL)open {
    if (![self match:UDIcarusTK_OPEN_PARENTHESIS]) return [self stop:@"syntax error : '(' not found"];
    return YES;
}

/// print, use, run, kill, remove, task, do, free, signal, waitsignal:
/// ( STRING ); its error message names it as IBIze's does.
- (BOOL)getStringStatement:(int)identifier name:(const char *)name {
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:identifier];
    if (![self open]) return NO;
    if (![self getString:block]) return NO;
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) {
        if (identifier == UDIcarusID_TASK) return [self stop:@"GetTask: too many parameters"];
        return [self stop:@"%s : too many parameters", name];
    }
    [self writeBlock:block];
    return YES;
}

- (BOOL)getDeclare {
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_DECLARE];
    char typeName[MAX_STRING_LENGTH];
    if (![self open]) return NO;
    if (![self getType:typeName]) return NO;
    int type = FindSymbol(typeName, UDTypeKeywords);
    switch (type) {
        case UDIcarusTK_FLOAT:
        case UDIcarusTK_VECTOR:
        case UDIcarusTK_STRING:
            [block writeID:UDIcarusTK_FLOAT float:(float)type];
            break;
        default:
            return [self stop:@"unknown identifier %s", typeName];
    }
    if (![self getString:block]) return NO;
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"declare : too many parameters"];
    [self writeBlock:block];
    return YES;
}

// if ( ANY EVALUATOR ANY )
- (BOOL)getIf {
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_IF];
    if (![self open]) return NO;
    if (![self getAny:block]) return NO;
    if (![self getEvaluator:block]) return NO;
    if (![self getAny:block]) return NO;
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"if : too many parameters"];
    [self writeBlock:block];
    return YES;
}

- (BOOL)getElse {
    [self writeBlock:[[UDIcarusBlock alloc] initWithID:UDIcarusID_ELSE]];
    return YES;
}

// get( TYPE, NAME )
- (BOOL)getGet:(UDIcarusBlock *)block {
    char typeName[MAX_STRING_LENGTH];
    [block writeID:UDIcarusID_GET float:(float)UDIcarusID_GET];
    if (![self open]) return NO;
    if (![self getType:typeName]) return NO;
    int type = FindSymbol(typeName, UDTypeKeywords);
    switch (type) {
        case UDIcarusTK_FLOAT:
        case UDIcarusTK_INT:
        case UDIcarusTK_VECTOR:
        case UDIcarusTK_STRING:
            [block writeID:UDIcarusTK_FLOAT float:(float)type];
            break;
        default:
            return [self stop:@"unknown identifier %s", typeName];
    }
    if (![self getString:block]) return NO;
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"affect : too many parameters"];
    return YES;
}

/// The value of random's member: the sources write (float) ID_RANDOM, but
/// the IBIze that compiled Jedi Academy's scripts wrote 2^24 (each of the 169
/// randoms in them has it). The game reads only the member's ID and copies
/// the value (Sequence.cpp: "//(float) ID_RANDOM").
static const float UDIcarusRandomMarker = 16777216.0f;

// random( low, high )
- (BOOL)getRandom:(UDIcarusBlock *)block {
    [block writeID:UDIcarusID_RANDOM float:UDIcarusRandomMarker];
    if (![self open]) return NO;
    if (![self getFloat:block]) return NO;
    if (![self getFloat:block]) return NO;
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"affect : too many parameters"];
    return YES;
}

// sound( CHANNEL, NAME )
- (BOOL)getSound {
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_SOUND];
    if (![self open]) return NO;
    if (![self getIdentifier:block]) return NO;
    if (![self getString:block]) return NO;
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"sound : too many parameters"];
    [self writeBlock:block];
    return YES;
}

// move( ORIGIN, [ANGLES,] DURATION )
- (BOOL)getMove {
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_MOVE];
    if (![self open]) return NO;
    if (![self getVector:block]) return NO;
    // angles are optional
    if ([self lookAhead:UDIcarusTK_VECTOR_START] || [self lookAhead:UDIcarusTK_IDENTIFIER]) {
        if (![self getVector:block]) return NO;
    }
    if (![self getFloat:block]) return NO;
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"move : too many parameters"];
    [self writeBlock:block];
    return YES;
}

// rotate( ANGLES, DURATION )
- (BOOL)getRotate {
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_ROTATE];
    if (![self open]) return NO;
    if (![self getVector:block]) return NO;
    if (![self getFloat:block]) return NO;
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"move : too many parameters"];
    [self writeBlock:block];
    return YES;
}

// affect( NAME, TYPE ) {
- (BOOL)getAffect {
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_AFFECT];
    char typeName[MAX_STRING_SIZE];
    if (![self open]) return NO;
    if (![self getString:block]) return NO;
    if (![self lookAhead:UDIcarusTK_IDENTIFIER]) return [self stop:@"syntax error : identifier not found"];
    if ([self matchGet]) return [self stop:@"syntax error : illegal use of \"get\""];
    if (![self getType:typeName]) return NO;
    int type = FindSymbol(typeName, UDTypeKeywords);
    switch (type) {
        case UDIcarusTYPE_INSERT:
        case UDIcarusTYPE_FLUSH:
            [block writeID:UDIcarusTK_FLOAT float:(float)type];
            break;
        default:
            return [self stop:@"'%s': unknown affect type", typeName];
    }
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"affect : too many parameters"];
    if (![self lookAhead:UDIcarusTK_BLOCK_START]) return [self stop:@"syntax error : '{' not found"];
    [self writeBlock:block];
    return YES;
}

- (BOOL)getWait {
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_WAIT];
    if (![self open]) return NO;
    if ([self lookAhead:UDIcarusTK_STRING]) {
        if (![self getString:block]) return NO;
    } else {
        if (![self getFloat:block]) return NO;
    }
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"wait : too many parameters"];
    [self writeBlock:block];
    return YES;
}

- (BOOL)getSet {
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_SET];
    if (![self open]) return NO;
    if (![self getString:block]) return NO;
    // check for get placement
    if ([self matchGet]) {
        if (![self getGet:block]) return NO;
    } else {
        switch ([self getNextType]) {
            case UDIcarusTK_INT:
                if (![self getInteger:block]) return NO;
                break;
            case UDIcarusTK_FLOAT:
                if (![self getFloat:block]) return NO;
                break;
            case UDIcarusTK_STRING:
                if (![self getString:block]) return NO;
                break;
            case UDIcarusTK_VECTOR_START:
                if (![self getVector:block]) return NO;
                break;
            default:
                if ([self matchTag]) {
                    [self getTag:block];
                    break;
                }
                if ([self matchRandom]) {
                    [self getRandom:block];
                    break;
                }
                return [self stop:@"unknown parameter type"];
        }
    }
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"set : too many parameters"];
    [self writeBlock:block];
    return YES;
}

- (BOOL)getLoop {
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_LOOP];
    if (![self open]) return NO;
    if ([self lookAhead:UDIcarusTK_CLOSED_PARENTHESIS]) {
        // -1 denotes an infinite loop
        [block writeID:UDIcarusTK_FLOAT float:-1.0f];
    } else {
        if (![self getInteger:block]) return NO;
    }
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"GetLoop : too many parameters"];
    [self writeBlock:block];
    return YES;
}

- (BOOL)getFlush {
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_FLUSH];
    if (![self open]) return NO;
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"flush : too many parameters"];
    [self writeBlock:block];
    return YES;
}

// rem( [STRING] ): kept for BehavEd, no block written
- (BOOL)getRem {
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_REM];
    if (![self open]) return NO;
    if ([self match:UDIcarusTK_CLOSED_PARENTHESIS]) return YES;
    [self getString:block];
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"rem : function only takes 1 optional parameter"];
    return YES;
}

- (BOOL)getCamera {
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_CAMERA];
    char typeName[MAX_STRING_SIZE];
    if (![self open]) return NO;
    if (![self getType:typeName]) return NO;
    int type = FindSymbol(typeName, UDTypeKeywords);
    switch (type) {
        case UDIcarusTYPE_PAN: // PAN ( ANGLES, ANGLES, DURATION )
            [block writeID:UDIcarusTK_FLOAT float:(float)type];
            if (![self getVector:block]) return NO;
            if (![self getVector:block]) return NO;
            if (![self getFloat:block]) return NO;
            break;
        case UDIcarusTYPE_ZOOM: // ZOOM ( FOV, DURATION )
        case UDIcarusTYPE_SHAKE: // SHAKE ( INTENSITY, DURATION )
        case UDIcarusTYPE_ROLL: // ROLL ( ANGLE, TIME )
        case UDIcarusTYPE_DISTANCE: // DISTANCE ( DISTANCE, INITLERP )
            [block writeID:UDIcarusTK_FLOAT float:(float)type];
            if (![self getFloat:block]) return NO;
            if (![self getFloat:block]) return NO;
            break;
        case UDIcarusTYPE_MOVE: // MOVE ( ORIGIN, DURATION )
            [block writeID:UDIcarusTK_FLOAT float:(float)type];
            if (![self getVector:block]) return NO;
            if (![self getFloat:block]) return NO;
            break;
        case UDIcarusTYPE_FADE: // FADE ( SOURCE(R,G,B,A), DEST(R,G,B,A), DURATION )
            [block writeID:UDIcarusTK_FLOAT float:(float)type];
            if (![self getVector:block]) return NO;
            if (![self getFloat:block]) return NO;
            if (![self getVector:block]) return NO;
            if (![self getFloat:block]) return NO;
            if (![self getFloat:block]) return NO;
            break;
        case UDIcarusTYPE_PATH: // PATH ( FILENAME )
            [block writeID:UDIcarusTK_FLOAT float:(float)type];
            if (![self getString:block]) return NO;
            break;
        case UDIcarusTYPE_ENABLE:
        case UDIcarusTYPE_DISABLE:
            [block writeID:UDIcarusTK_FLOAT float:(float)type];
            break;
        case UDIcarusTYPE_TRACK: // TRACK ( TARGETNAME, SPEED, INITLERP )
        case UDIcarusTYPE_FOLLOW: // FOLLOW ( CAMERAGROUP, SPEED, INITLERP )
            [block writeID:UDIcarusTK_FLOAT float:(float)type];
            if (![self getString:block]) return NO;
            if (![self getFloat:block]) return NO;
            if (![self getFloat:block]) return NO;
            break;
    }
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"camera : too many parameters"];
    [self writeBlock:block];
    return YES;
}

- (BOOL)getDoWait {
    // the "do"
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_DO];
    if (![self open]) return NO;
    if (![self getString:block]) return NO;
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"do : too many parameters"];
    // and the "wait" with it
    UDIcarusBlock *block2 = [[UDIcarusBlock alloc] initWithID:UDIcarusID_WAIT];
    UDIcarusMember *name = block.members.firstObject;
    if (name) [block2 addMember:[[UDIcarusMember alloc] initWithID:UDIcarusTK_STRING data:name.data]];
    [self writeBlock:block];
    [self writeBlock:block2];
    return YES;
}

- (BOOL)getPlay {
    UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:UDIcarusID_PLAY];
    if (![self open]) return NO;
    if (![self getString:block]) return NO;
    if (![self getString:block]) return NO;
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"waitsignal : too many parameters"];
    [self writeBlock:block];
    return YES;
}

// tag( NAME, ORIGIN|ANGLES ): members of the block it is in
- (BOOL)getTag:(UDIcarusBlock *)block {
    char typeName[MAX_STRING_SIZE];
    typeName[0] = 0;
    [block writeID:UDIcarusID_TAG float:(float)UDIcarusID_TAG];
    if (![self open]) return NO;
    if (![self getString:block]) return NO;
    [self getType:typeName];
    int typeID = FindSymbol(typeName, UDTypeKeywords);
    if (typeID != UDIcarusTYPE_ORIGIN && typeID != UDIcarusTYPE_ANGLES) {
        return [self stop:@"syntax error : 'tag' : %s is not a valid look up identifier", typeName];
    }
    [block writeID:UDIcarusTK_FLOAT float:(float)typeID];
    if (![self match:UDIcarusTK_CLOSED_PARENTHESIS]) return [self stop:@"tag : too many parameters"];
    return YES;
}

/// Each line read whole and put back (IBIze keeps it to print with an error).
- (void)readLine {
    UDIcarusTok *line = UDIcarusGetToEndOfLine(_tokenizer, UDIcarusTK_STRING);
    if (line) UDIcarusPutBackToken(_tokenizer, line, false, NULL, true);
}

/// Interpret: 0, or the bad block's number (less than 0 where the error is
/// between blocks).
- (int)interpret {
    int blockLevel = 0, parenthesisLevel = 0;
    [self readLine];
    _badBlock = 0;
    while (UDIcarusTokenizerGetRemainingSize(_tokenizer) > 0) {
        UDIcarusTok *token = UDIcarusGetToken(_tokenizer, UD_TKF_USES_EOL, 0);
        int type = UDIcarusTokenType(token);
        switch (type) {
            case UDIcarusTK_UNDEFINED:
                UDIcarusTokenDelete(token);
                _badBlock = -_badBlock;
                [self stop:@"%d : undefined token", type];
                return _badBlock;
            case UDIcarusTK_EOF:
                UDIcarusTokenDelete(token);
                break;
            case UDIcarusTK_EOL:
                UDIcarusTokenDelete(token);
                [self readLine];
                break;
            case UDIcarusTK_CHAR:
            case UDIcarusTK_STRING:
                UDIcarusTokenDelete(token);
                _badBlock = -_badBlock;
                [self stop:@"syntax error : unexpected string"];
                return _badBlock;
            case UDIcarusTK_INT:
                UDIcarusTokenDelete(token);
                _badBlock = -_badBlock;
                [self stop:@"syntax error : unexpected integer"];
                return _badBlock;
            case UDIcarusTK_FLOAT:
                UDIcarusTokenDelete(token);
                _badBlock = -_badBlock;
                [self stop:@"syntax error : unexpected float"];
                return _badBlock;
            case UDIcarusTK_IDENTIFIER:
                _badBlock++;
                if (![self getID:UDIcarusTokenStringValue(token)]) {
                    UDIcarusTokenDelete(token);
                    return _badBlock;
                }
                UDIcarusTokenDelete(token);
                break;
            case UDIcarusTK_BLOCK_START:
                UDIcarusTokenDelete(token);
                if (parenthesisLevel) {
                    _badBlock = -_badBlock;
                    [self stop:@"syntax error : brace inside parenthesis"];
                    return _badBlock;
                }
                blockLevel++;
                break;
            case UDIcarusTK_BLOCK_END:
                UDIcarusTokenDelete(token);
                if (parenthesisLevel) {
                    _badBlock = -_badBlock;
                    [self stop:@"syntax error : brace inside parenthesis"];
                    return _badBlock;
                }
                [self writeBlock:[[UDIcarusBlock alloc] initWithID:UDIcarusID_BLOCK_END]];
                blockLevel--;
                break;
            case UDIcarusTK_OPEN_PARENTHESIS:
                UDIcarusTokenDelete(token);
                blockLevel++;
                parenthesisLevel++;
                break;
            case UDIcarusTK_CLOSED_PARENTHESIS:
                UDIcarusTokenDelete(token);
                blockLevel--;
                parenthesisLevel--;
                if (parenthesisLevel < 0) {
                    _badBlock = -_badBlock;
                    [self stop:@"syntax error : closed parenthesis with no opening match"];
                    return _badBlock;
                }
                break;
            case UDIcarusTK_VECTOR_START:
            case UDIcarusTK_VECTOR_END:
                UDIcarusTokenDelete(token);
                _badBlock = -_badBlock;
                [self stop:@"syntax error : unexpected vector"];
                return _badBlock;
            default:
                UDIcarusTokenDelete(token);
                break;
        }
    }
    if (blockLevel) {
        _badBlock = -_badBlock;
        [self stop:@"error : open brace was not closed"];
        return _badBlock;
    }
    if (parenthesisLevel) {
        _badBlock = -_badBlock;
        [self stop:@"error: open parenthesis"];
        return _badBlock;
    }
    [_vars removeAllObjects];
    _badBlock = 0;
    return _badBlock;
}

@end

#pragma mark - The script

@implementation UDIcarusScript

/// The tokenizer as IBIze sets it up (see the header).
static UDIcarusTokenizer *UDCreateTokenizer(NSData *text, void *context) {
    UDIcarusTokenizer *tokenizer = UDIcarusTokenizerCreate(0);
    UDIcarusTokenizerSetSymbols(tokenizer, UDSymbolKeywords);
    UDIcarusTokenizerSetErrorProc(tokenizer, UDTokenizerError, NULL, context);
    UDIcarusTokenizerAddParseStream(tokenizer, text.bytes, (long)text.length);
    return tokenizer;
}

+ (UDIcarusCompilation *)compileText:(NSData *)text {
    UDIcarusInterpreter *interpreter = [[UDIcarusInterpreter alloc] init];
    NSData *bytes = [text copy];
    interpreter->_tokenizer = UDCreateTokenizer(bytes, (__bridge void *)interpreter);
    int badBlock = [interpreter interpret];
    UDIcarusTokenizerDelete(interpreter->_tokenizer);
    interpreter->_tokenizer = NULL;
    UDIcarusCompilation *compilation = [[UDIcarusCompilation alloc] init];
    compilation.blocks = interpreter->_blocks;
    compilation.badBlock = badBlock;
    compilation.data = badBlock == 0 ? [UDIcarusBlockStream dataOfBlocks:interpreter->_blocks] : nil;
    NSMutableArray<UDConfigProblem *> *problems = interpreter->_problems;
    [UDConfigProblem sortStably:problems];
    compilation.problems = problems;
    return compilation;
}

+ (NSArray<UDIcarusToken *> *)tokensOfText:(NSData *)text {
    NSData *bytes = [text copy];
    UDIcarusTokenizer *tokenizer = UDCreateTokenizer(bytes, NULL);
    UDIcarusTokenizerSetErrorProc(tokenizer, NULL, NULL, NULL);
    NSMutableArray<UDIcarusToken *> *tokens = [NSMutableArray array];
    while (true) {
        UDIcarusTok *token = UDIcarusGetToken(tokenizer, UD_TKF_USES_EOL, 0);
        int type = UDIcarusTokenType(token);
        if (type == UDIcarusTK_EOF) {
            UDIcarusTokenDelete(token);
            if (UDIcarusTokenizerGetRemainingSize(tokenizer) > 0) continue;
            break;
        }
        NSUInteger location = MIN(token->location, bytes.length);
        NSUInteger end = MIN(MAX(token->end, location), bytes.length);
        [tokens addObject:[[UDIcarusToken alloc] initWithType:type text:UDString(UDIcarusTokenStringValue(token))
                                                        range:NSMakeRange(location, end - location)]];
        UDIcarusTokenDelete(token);
    }
    UDIcarusTokenizerDelete(tokenizer);
    return tokens;
}

@end
