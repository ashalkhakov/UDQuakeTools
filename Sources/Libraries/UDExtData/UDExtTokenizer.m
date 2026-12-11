/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtTokenizer.m
 */

#import "UDExtTokenizer.h"
#import "UDExtFileReading.h"

BOOL UDExtIsToken(UDConfigToken *token) {
    return token != nil && token.text.length > 0;
}

@implementation UDExtTokenizer {
    NSData *_text;
    const unsigned char *_bytes;
}

- (instancetype)initWithText:(NSData *)text {
    if (!(self = [super init])) return nil;
    _text = [text copy];
    _bytes = _text.bytes;
    const void *zero = _text.length ? memchr(_bytes, 0, _text.length) : NULL;
    _length = zero ? (NSUInteger)((const unsigned char *)zero - _bytes) : _text.length;
    return self;
}

/// Whether a comment starts at @a i: "//" or "/*".
- (BOOL)_commentAt:(NSUInteger)i {
    return i + 1 < _length && _bytes[i] == '/' && (_bytes[i + 1] == '/' || _bytes[i + 1] == '*');
}

/// Past the blanks and comments from the position; at a line break among
/// the blanks, on the line, nil there.
- (UDConfigToken *)_tokenOnLine:(BOOL)onLine {
    const unsigned char *c = _bytes;
    NSUInteger n = _length, i = _position;
    BOOL lineBreak = NO;
    for (;;) {
        while (i < n && c[i] <= ' ') {
            if (c[i] == '\n') lineBreak = YES;
            i++;
        }
        if (onLine && lineBreak) {
            _position = i;
            return nil;
        }
        if (![self _commentAt:i]) break;
        if (c[i + 1] == '/') {
            while (i < n && c[i] != '\n') i++;
        } else {
            i += 2;
            while (i + 1 < n && !(c[i] == '*' && c[i + 1] == '/')) i++;
            i = i + 1 < n ? i + 2 : n;
        }
    }
    if (i >= n) {
        _position = n;
        return nil;
    }
    NSUInteger start = i, from, to;
    if (c[i] == '"') {
        from = ++i;
        while (i < n && c[i] != '"') i++;
        to = i;
        if (i < n) i++;
    } else {
        from = i;
        while (i < n && c[i] > ' ') i++;
        to = i;
    }
    _position = i;
    // a longer token's rest is read and dropped
    NSUInteger kept = MIN(to - from, (NSUInteger)UDExtTokenBytes);
    NSString *text = [[NSString alloc] initWithBytes:c + from length:kept encoding:NSISOLatin1StringEncoding] ?: @"";
    return [[UDConfigToken alloc] initWithText:text range:NSMakeRange(start, i - start)];
}

- (UDConfigToken *)tokenWithLineBreaks {
    return [self _tokenOnLine:NO];
}

- (UDConfigToken *)tokenOnLine {
    return [self _tokenOnLine:YES];
}

- (void)skipLine {
    NSUInteger i = _position;
    while (i < _length && _bytes[i] != '\n') i++;
    _position = i < _length ? i + 1 : _length;
}

@end
