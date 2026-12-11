/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusTokenizer.m — an ICARUS script's tokens.
 *
 * The bytes come from a stack of inputs: the text at the bottom, above it
 * the values of the defines being expanded. Each input keeps the bytes
 * given back to it, to be read again before its own.
 */

#import "UDIcarusTokenizer.h"

/// The longest string's content, name, define value and pre-read line.
enum {
    UDIcarusStringLimit = 256,
    UDIcarusNameLimit = 128,
    UDIcarusValueLimit = 127,
    UDIcarusLineLimit = 2047,
};

/// A '#' met outside strings and comments; never handed out.
static const int UDIcarusTokenDirective = 1000;

/// A byte read: its value (-1 at the end of the text) and where it is (for
/// a define's value, where the name expanded is).
typedef struct UDIcarusByte {
    int value;
    NSUInteger location;
} UDIcarusByte;

@implementation UDIcarusToken

- (instancetype)initWithType:(int)type text:(NSString *)text range:(NSRange)range {
    if ((self = [super init])) {
        _type = type;
        _text = [text copy];
        _range = range;
    }
    return self;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<%d '%@' %@>", _type, _text, NSStringFromRange(_range)];
}

@end

float UDIcarusFloatOfDigits(const char *text) {
    uint32_t whole = 0;
    for (; *text >= '0' && *text <= '9'; text++) whole = whole * 10u + (uint32_t)(*text - '0');
    float sum = (float)(int32_t)whole;
    if (*text != '.') return sum;
    float step = 1.0f;
    for (text++; *text >= '0' && *text <= '9'; text++) {
        step = (float)((double)step / 10.0);
        sum = (float)((double)sum + (double)(*text - '0') * (double)step);
    }
    return sum;
}

#pragma mark - Inputs

/// The text, or a define's value being read in place of its name.
@interface UDIcarusInput : NSObject
@property (nonatomic, readonly) NSData *bytes;
@property (nonatomic) NSUInteger position;
/// The defines this input is the expansion of (none for the text).
@property (nonatomic, readonly) NSSet<NSString *> *expanding;
/// The name expanded; tokens read from the value have its range.
@property (nonatomic, readonly) NSRange nameRange;
@property (nonatomic, readonly, getter=isText) BOOL text;
/// A line's bytes the compiler does not see (from a zero byte to the
/// line's break); NSNotFound for none.
@property (nonatomic) NSRange hidden;
@end

@implementation UDIcarusInput {
    NSMutableData *_givenBack;
}

- (instancetype)initWithBytes:(NSData *)bytes expanding:(NSSet<NSString *> *)expanding nameRange:(NSRange)nameRange
                         text:(BOOL)text {
    if ((self = [super init])) {
        _bytes = bytes;
        _expanding = expanding;
        _nameRange = nameRange;
        _text = text;
        _hidden = NSMakeRange(NSNotFound, 0);
        _givenBack = [NSMutableData data];
    }
    return self;
}

/// The position, past the hidden bytes where it has reached them.
- (NSUInteger)visiblePosition {
    if (_hidden.location != NSNotFound && _position >= _hidden.location && _position < NSMaxRange(_hidden)) {
        _position = NSMaxRange(_hidden);
        _hidden = NSMakeRange(NSNotFound, 0);
    }
    return _position;
}

- (BOOL)hasUnread {
    return _givenBack.length > 0 || [self visiblePosition] < _bytes.length;
}

/// The next byte; NO at the end.
- (BOOL)read:(UDIcarusByte *)byte {
    if (_givenBack.length) {
        NSUInteger last = _givenBack.length - sizeof *byte;
        memcpy(byte, (const char *)_givenBack.bytes + last, sizeof *byte);
        _givenBack.length = last;
        return YES;
    }
    NSUInteger at = [self visiblePosition];
    if (at >= _bytes.length) return NO;
    byte->value = ((const unsigned char *)_bytes.bytes)[at];
    byte->location = _text ? at : _nameRange.location;
    _position = at + 1;
    return YES;
}

- (void)giveBack:(UDIcarusByte)byte {
    [_givenBack appendBytes:&byte length:sizeof byte];
}

@end

#pragma mark - Conditional groups

/// An #ifdef's or #ifndef's group.
@interface UDIcarusGroup : NSObject
@property (nonatomic) BOOL skipping;
/// Whether the group it is in skips (then its #else changes nothing).
@property (nonatomic) BOOL inSkipping;
@property (nonatomic) BOOL elseSeen;
@end

@implementation UDIcarusGroup
@end

#pragma mark - The tokenizer

static BOOL UDIsDigit(int c) { return c >= '0' && c <= '9'; }
static BOOL UDIsLetter(int c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'; }
static BOOL UDIsNameByte(int c) { return UDIsLetter(c) || UDIsDigit(c) || c == '-'; }
static int UDHexDigit(int c) {
    if (UDIsDigit(c)) return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

/// The byte a backslash and @a c stand for; -1 where they stand for none.
static int UDEscapedByte(int c) {
    switch (c) {
        case 'n': return '\n';
        case '\\': return '\\';
        case '\'': return '\'';
        case '?': return '?';
        case 'a': return 0x07;
        case 'b': return 0x08;
        case 'f': return 0x0C;
        case 'r': return 0x0D;
        case 't': return 0x09;
        case 'v': return 0x0B;
        case '0': return 0x00;
        default: return -1;
    }
}

static NSString *UDLatin1(const void *bytes, NSUInteger length) {
    return [[NSString alloc] initWithBytes:bytes length:length encoding:NSISOLatin1StringEncoding] ?: @"";
}

/// A character literal's text: the byte, or its escape.
static NSString *UDCharacterText(int c) {
    switch (c) {
        case 0x00: return @"\\0";
        case '\n': return @"\\n";
        case '\\': return @"\\\\";
        case '\'': return @"\\'";
        case '?': return @"\\?";
        case 0x07: return @"\\a";
        case 0x08: return @"\\b";
        case 0x0C: return @"\\f";
        case 0x0D: return @"\\r";
        case 0x09: return @"\\t";
        case 0x0B: return @"\\v";
        default: {
            unsigned char byte = (unsigned char)c;
            return UDLatin1(&byte, 1);
        }
    }
}

static int UDSymbolType(int c) {
    switch (c) {
        case '{': return UDIcarusTK_BLOCK_START;
        case '}': return UDIcarusTK_BLOCK_END;
        case '<': return UDIcarusTK_VECTOR_START;
        case '>': return UDIcarusTK_VECTOR_END;
        case '(': return UDIcarusTK_OPEN_PARENTHESIS;
        case ')': return UDIcarusTK_CLOSED_PARENTHESIS;
        case '=': return UDIcarusTK_EQUALS;
        case '!': return UDIcarusTK_NOT;
        default: return 0;
    }
}

@implementation UDIcarusTokenizer {
    NSData *_textBytes;
    UDIcarusInput *_text;
    NSMutableArray<UDIcarusInput *> *_inputs;
    /// The input the last byte came from.
    UDIcarusInput *_lastInput;
    /// How far into the text it has read.
    NSUInteger _textRead;
    NSMutableDictionary<NSString *, NSData *> *_defines;
    NSMutableArray<UDIcarusGroup *> *_groups;
    NSMutableArray<UDConfigProblem *> *_problems;
}

- (instancetype)initWithText:(NSData *)text {
    if (!(self = [super init])) return nil;
    _textBytes = [text copy];
    _text = [[UDIcarusInput alloc] initWithBytes:_textBytes expanding:[NSSet set] nameRange:NSMakeRange(0, 0) text:YES];
    _inputs = [NSMutableArray arrayWithObject:_text];
    _defines = [NSMutableDictionary dictionary];
    _groups = [NSMutableArray array];
    _problems = [NSMutableArray array];
    return self;
}

- (NSArray<UDConfigProblem *> *)problems {
    return _problems;
}

- (void)report:(NSString *)message {
    NSUInteger at = _textRead > 0 ? _textRead - 1 : 0;
    [_problems addObject:[[UDConfigProblem alloc] initWithMessage:message location:at error:YES]];
}

- (BOOL)skipping {
    return _groups.lastObject.skipping;
}

#pragma mark Bytes

- (UDIcarusByte)readByte {
    UDIcarusByte byte = { -1, _textBytes.length };
    for (;;) {
        UDIcarusInput *input = _inputs.lastObject;
        if ([input read:&byte]) {
            _lastInput = input;
            if (input.isText && byte.location + 1 > _textRead) _textRead = byte.location + 1;
            return byte;
        }
        if (input.isText) {
            _lastInput = input;
            byte.value = -1;
            byte.location = _textBytes.length;
            return byte;
        }
        [_inputs removeLastObject];
    }
}

- (void)giveBack:(UDIcarusByte)byte {
    if (byte.value >= 0) [_inputs.lastObject giveBack:byte];
}

- (BOOL)hasUnreadText {
    for (UDIcarusInput *input in _inputs) {
        if ([input hasUnread]) return YES;
    }
    return NO;
}

/// Reads through the next line break.
- (void)skipLine {
    for (UDIcarusByte byte = [self readByte]; byte.value >= 0 && byte.value != '\n'; byte = [self readByte]) {
    }
}

- (void)preReadLine {
    if (_inputs.lastObject != _text) return;
    const unsigned char *bytes = _textBytes.bytes;
    NSUInteger length = _textBytes.length;
    NSUInteger start = [_text visiblePosition];
    _text.hidden = NSMakeRange(NSNotFound, 0);
    NSUInteger end = start;
    while (end < length && bytes[end] != '\n') end++;
    if (end - start >= UDIcarusLineLimit) {
        start += UDIcarusLineLimit;
        _text.position = start;
        if (start > _textRead) _textRead = start;
        [self report:@"line longer than 2046 characters: its first 2047 are skipped"];
    }
    for (NSUInteger at = start; at < end; at++) {
        if (bytes[at] == 0) {
            _text.hidden = NSMakeRange(at, end - at);
            break;
        }
    }
}

#pragma mark Tokens

- (UDIcarusToken *)nextTokenWithLineBreaks:(BOOL)lineBreaks {
    for (;;) {
        UDIcarusToken *token = [self readTokenWithLineBreaks:lineBreaks];
        if (token == nil) continue;
        if (token.type == UDIcarusTokenDirective) {
            [self obeyDirectiveWithLineBreaks:lineBreaks];
            continue;
        }
        if (token.type == UDIcarusTK_EOF || ![self skipping]) return token;
    }
}

- (UDIcarusToken *)endToken {
    return [[UDIcarusToken alloc] initWithType:UDIcarusTK_EOF text:@"" range:NSMakeRange(_textBytes.length, 0)];
}

/// The range of a token from @a first to @a last read from @a input.
static NSRange UDTokenRange(UDIcarusInput *input, UDIcarusByte first, UDIcarusByte last) {
    if (!input.isText) return input.nameRange;
    NSUInteger end = MAX(last.location + 1, first.location + 1);
    return NSMakeRange(first.location, end - first.location);
}

/// One token as the bytes make it, a define's name expanded; nil where
/// they make none (an ignored byte, a comment, what it cannot read).
- (UDIcarusToken *)readTokenWithLineBreaks:(BOOL)lineBreaks {
    for (;;) {
        UDIcarusByte first = [self readByte];
        UDIcarusInput *input = _lastInput;
        int c = first.value;
        if (c < 0) return [self endToken];
        if (c == '\n' && lineBreaks) {
            return [[UDIcarusToken alloc] initWithType:UDIcarusTK_EOL text:@"\n" range:UDTokenRange(input, first, first)];
        }
        if (c <= 0x20) continue;
        if (c == '/') {
            UDIcarusByte next = [self readByte];
            if (next.value == '/') {
                [self skipLine];
            } else if (next.value == '*') {
                [self skipBlockComment];
            } else {
                [self giveBack:next];
            }
            continue;
        }
        if (c == '"') return [self readStringFrom:first input:input];
        if (c == '\'') return [self readCharacterFrom:first input:input];
        if (UDIsLetter(c)) return [self readNameFrom:first input:input];
        if (UDIsDigit(c) || c == '.') return [self readNumberFrom:first start:first input:input negative:NO];
        if (c == '-') {
            UDIcarusByte next = [self readByte];
            if (UDIsDigit(next.value) || next.value == '.') {
                return [self readNumberFrom:next start:first input:input negative:YES];
            }
            [self giveBack:next];
            continue;
        }
        if (c == '#') {
            return [[UDIcarusToken alloc] initWithType:UDIcarusTokenDirective text:@"#" range:UDTokenRange(input, first, first)];
        }
        int symbol = UDSymbolType(c);
        if (symbol) {
            unsigned char byte = (unsigned char)c;
            return [[UDIcarusToken alloc] initWithType:symbol text:UDLatin1(&byte, 1) range:UDTokenRange(input, first, first)];
        }
    }
}

- (void)skipBlockComment {
    int previous = 0;
    for (UDIcarusByte byte = [self readByte]; byte.value >= 0; byte = [self readByte]) {
        if (previous == '*' && byte.value == '/') return;
        previous = byte.value;
    }
}

- (UDIcarusToken *)readStringFrom:(UDIcarusByte)first input:(UDIcarusInput *)input {
    NSMutableData *content = [NSMutableData data];
    for (;;) {
        UDIcarusByte byte = [self readByte];
        if (byte.value < 0) return nil;
        if (byte.value == '"') {
            const char *bytes = content.bytes;
            const char *zero = content.length ? memchr(bytes, 0, content.length) : NULL;
            if (zero) content.length = (NSUInteger)(zero - bytes);
            UDIcarusToken *token = [[UDIcarusToken alloc] initWithType:UDIcarusTK_STRING
                                                                  text:UDLatin1(content.bytes, content.length)
                                                                 range:UDTokenRange(input, first, byte)];
            token.bytes = content;
            return token;
        }
        unsigned char c = (unsigned char)byte.value;
        if (c == '\\') {
            UDIcarusByte next = [self readByte];
            int escaped = UDEscapedByte(next.value);
            if (escaped >= 0) {
                c = (unsigned char)escaped;
            } else {
                [self giveBack:next];
            }
        }
        [content appendBytes:&c length:1];
        if (content.length >= UDIcarusStringLimit) {
            [self report:@"string longer than 255 characters"];
            return nil;
        }
    }
}

- (UDIcarusToken *)readCharacterFrom:(UDIcarusByte)first input:(UDIcarusInput *)input {
    NSString *problem = @"a character literal needs one character between single quotes";
    UDIcarusByte byte = [self readByte];
    if (byte.value < 0) {
        [self report:problem];
        return nil;
    }
    if (byte.value == '\\') {
        UDIcarusByte next = [self readByte];
        if (next.value < 0) {
            [self report:problem];
            return nil;
        }
        int escaped = UDEscapedByte(next.value);
        if (escaped >= 0) {
            byte.value = escaped;
        } else {
            [self giveBack:next];
        }
    }
    UDIcarusByte close = [self readByte];
    if (close.value < 0) {
        [self report:problem];
        return nil;
    }
    if (close.value != '\'') {
        [self report:problem];
        [self giveBack:close];
        [self giveBack:byte];
        return nil;
    }
    return [[UDIcarusToken alloc] initWithType:UDIcarusTK_CHAR text:UDCharacterText(byte.value)
                                         range:UDTokenRange(input, first, close)];
}

- (UDIcarusToken *)readNameFrom:(UDIcarusByte)first input:(UDIcarusInput *)input {
    char name[UDIcarusNameLimit];
    NSUInteger length = 0;
    name[length++] = (char)first.value;
    UDIcarusByte last = first;
    for (;;) {
        UDIcarusByte byte = [self readByte];
        if (!UDIsNameByte(byte.value)) {
            [self giveBack:byte];
            break;
        }
        name[length++] = (char)byte.value;
        last = byte;
        if (length >= UDIcarusNameLimit) {
            [self report:@"name longer than 127 characters"];
            return nil;
        }
    }
    NSString *text = UDLatin1(name, length);
    NSRange range = UDTokenRange(input, first, last);
    NSData *value = _defines[text];
    if (value != nil && ![input.expanding containsObject:text]) {
        // read on from its value, as if it stood here
        UDIcarusInput *expansion = [[UDIcarusInput alloc] initWithBytes:value
                                                              expanding:[input.expanding setByAddingObject:text]
                                                              nameRange:range
                                                                   text:NO];
        [_inputs addObject:expansion];
        return nil;
    }
    return [[UDIcarusToken alloc] initWithType:UDIcarusTK_IDENTIFIER text:text range:range];
}

/// A number from @a digit (a digit or a point) on; @a start is its first
/// byte, its '-' where @a negative.
- (UDIcarusToken *)readNumberFrom:(UDIcarusByte)digit
                            start:(UDIcarusByte)start
                            input:(UDIcarusInput *)input
                         negative:(BOOL)negative {
    UDIcarusByte last = digit;
    uint32_t whole = 0;
    if (digit.value == '.') return [self readFractionAfter:digit whole:0 start:start input:input negative:negative needsDigit:YES];
    if (digit.value == '0') {
        UDIcarusByte next = [self readByte];
        if (next.value == 'x' || next.value == 'X') {
            last = next;
            for (UDIcarusByte byte = [self readByte];; byte = [self readByte]) {
                int value = UDHexDigit(byte.value);
                if (value < 0) {
                    [self giveBack:byte];
                    break;
                }
                whole = whole * 16u + (uint32_t)value;
                last = byte;
            }
        } else if (next.value >= '0' && next.value <= '7') {
            for (UDIcarusByte byte = next;; byte = [self readByte]) {
                if (byte.value < '0' || byte.value > '7') {
                    [self giveBack:byte];
                    break;
                }
                whole = whole * 8u + (uint32_t)(byte.value - '0');
                last = byte;
            }
        } else if (next.value == '.') {
            return [self readFractionAfter:next whole:0 start:start input:input negative:negative needsDigit:YES];
        } else {
            [self giveBack:next];
        }
        return [self integer:whole start:start last:last input:input negative:negative];
    }
    whole = (uint32_t)(digit.value - '0');
    for (;;) {
        UDIcarusByte byte = [self readByte];
        if (byte.value == '.') {
            return [self readFractionAfter:byte whole:whole start:start input:input negative:negative needsDigit:NO];
        }
        if (!UDIsDigit(byte.value)) {
            [self giveBack:byte];
            break;
        }
        whole = whole * 10u + (uint32_t)(byte.value - '0');
        last = byte;
    }
    return [self integer:whole start:start last:last input:input negative:negative];
}

- (UDIcarusToken *)integer:(uint32_t)whole
                     start:(UDIcarusByte)start
                      last:(UDIcarusByte)last
                     input:(UDIcarusInput *)input
                  negative:(BOOL)negative {
    int value = (int)(negative ? 0u - whole : whole);
    UDIcarusToken *token = [[UDIcarusToken alloc] initWithType:UDIcarusTK_INT text:[NSString stringWithFormat:@"%d", value]
                                                         range:UDTokenRange(input, start, last)];
    token.intValue = value;
    return token;
}

/// The digits after @a point summed onto @a whole. Where @a needsDigit and
/// no digit follows, there is no number (the byte after is read again).
- (UDIcarusToken *)readFractionAfter:(UDIcarusByte)point
                               whole:(uint32_t)whole
                               start:(UDIcarusByte)start
                               input:(UDIcarusInput *)input
                            negative:(BOOL)negative
                          needsDigit:(BOOL)needsDigit {
    UDIcarusByte last = point;
    float sum = (float)(int32_t)whole;
    float step = 1.0f;
    for (BOOL any = NO;; any = YES) {
        UDIcarusByte byte = [self readByte];
        if (!UDIsDigit(byte.value)) {
            [self giveBack:byte];
            if (!any && needsDigit) return nil;
            break;
        }
        step = (float)((double)step / 10.0);
        sum = (float)((double)sum + (double)(byte.value - '0') * (double)step);
        last = byte;
    }
    if (negative) sum = -sum;
    UDIcarusToken *token = [[UDIcarusToken alloc] initWithType:UDIcarusTK_FLOAT
                                                          text:[NSString stringWithFormat:@"%g", (double)sum]
                                                         range:UDTokenRange(input, start, last)];
    token.floatValue = sum;
    return token;
}

#pragma mark Directives

/// The next token itself (no '#' obeyed, nothing skipped).
- (UDIcarusToken *)readOperandWithLineBreaks:(BOOL)lineBreaks {
    for (;;) {
        UDIcarusToken *token = [self readTokenWithLineBreaks:lineBreaks];
        if (token != nil) return token;
    }
}

/// Reports @a message and skips the rest of the line, unless @a token
/// ended it.
- (void)refuse:(NSString *)message at:(UDIcarusToken *)token {
    [self report:message];
    if (token.type != UDIcarusTK_EOL && token.type != UDIcarusTK_EOF) [self skipLine];
}

- (void)obeyDirectiveWithLineBreaks:(BOOL)lineBreaks {
    UDIcarusToken *directive = [self readOperandWithLineBreaks:lineBreaks];
    if (directive.type == UDIcarusTK_EOF) return;
    NSString *name = directive.text;
    if (directive.type != UDIcarusTK_IDENTIFIER) {
        [self refuse:@"unknown directive" at:directive];
        return;
    }
    NSString *needsName = [NSString stringWithFormat:@"#%@ needs a name", name];
    BOOL skipping = [self skipping];
    if ([name isEqualToString:@"define"] || [name isEqualToString:@"undefine"]) {
        if (skipping) return;
        UDIcarusToken *defined = [self readOperandWithLineBreaks:lineBreaks];
        if (defined.type != UDIcarusTK_IDENTIFIER) {
            [self refuse:needsName at:defined];
            return;
        }
        if ([name isEqualToString:@"undefine"]) {
            [_defines removeObjectForKey:defined.text];
            return;
        }
        NSMutableData *value = [NSMutableData data];
        for (UDIcarusByte byte = [self readByte]; byte.value >= 0 && byte.value != '\n'; byte = [self readByte]) {
            unsigned char c = (unsigned char)byte.value;
            if (value.length < UDIcarusValueLimit) [value appendBytes:&c length:1];
        }
        if (_defines[defined.text] == nil) _defines[defined.text] = value;
    } else if ([name isEqualToString:@"ifdef"] || [name isEqualToString:@"ifndef"]) {
        UDIcarusToken *tested = [self readOperandWithLineBreaks:lineBreaks];
        BOOL named = tested.type == UDIcarusTK_IDENTIFIER;
        if (!named) {
            [self refuse:needsName at:tested];
            // a group in skipped text is opened all the same, for its #endif
            if (!skipping) return;
        }
        BOOL defined = named && _defines[tested.text] != nil;
        UDIcarusGroup *group = [[UDIcarusGroup alloc] init];
        group.inSkipping = skipping;
        group.skipping = skipping || ([name isEqualToString:@"ifdef"] ? !defined : defined);
        [_groups addObject:group];
    } else if ([name isEqualToString:@"else"]) {
        UDIcarusGroup *group = _groups.lastObject;
        if (group == nil) {
            [self report:@"#else or #endif without #ifdef or #ifndef"];
        } else if (!group.elseSeen) {
            group.elseSeen = YES;
            if (!group.inSkipping) group.skipping = !group.skipping;
        }
    } else if ([name isEqualToString:@"endif"]) {
        if (_groups.count == 0) {
            [self report:@"#else or #endif without #ifdef or #ifndef"];
        } else {
            [_groups removeLastObject];
        }
    } else if ([name isEqualToString:@"include"]) {
        if (skipping) return;
        UDIcarusToken *file = [self readOperandWithLineBreaks:lineBreaks];
        if (file.type != UDIcarusTK_STRING) {
            [self refuse:@"#include needs a quoted file name" at:file];
            return;
        }
        [self report:[NSString stringWithFormat:@"#include \"%@\": included files are not read", file.text]];
    } else {
        [self refuse:@"unknown directive" at:directive];
    }
}

- (void)finish {
    for (NSUInteger i = 0; i < _groups.count; i++) [self report:@"#ifdef or #ifndef not closed by #endif"];
    [_groups removeAllObjects];
}

@end
