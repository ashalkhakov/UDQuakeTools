/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDConfigText.m
 */

#import "UDConfigText.h"

@implementation UDConfigToken

- (instancetype)initWithText:(NSString *)text range:(NSRange)range {
    self = [super init];
    if (self) {
        _text = [text copy];
        _range = range;
    }
    return self;
}

- (void)followEdit:(UDTextEdit *)edit {
    self.range = [edit rangeAfter:self.range];
}

- (NSString *)description {
    return [NSString stringWithFormat:@"\"%@\" %@", self.text, NSStringFromRange(self.range)];
}

@end

@implementation UDConfigProblem

- (instancetype)initWithMessage:(NSString *)message location:(NSUInteger)location error:(BOOL)error {
    self = [super init];
    if (self) {
        _message = [message copy];
        _location = location;
        _error = error;
    }
    return self;
}

- (int)lineIn:(NSData *)text {
    return UDConfigLineAt(text, self.location);
}

- (void)followEdit:(UDTextEdit *)edit {
    _location = [edit rangeAfter:NSMakeRange(_location, 0)].location;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"@%lu: %@%@", (unsigned long)self.location, self.error ? @"error: " : @"", self.message];
}

@end

NSData *UDConfigTextBytes(NSData *text) {
    NSMutableData *bytes = [text mutableCopy];
    [bytes appendBytes:"" length:1];
    return bytes;
}

BOOL UDConfigIsWord(NSString *value) {
    NSData *bytes = UDLatin1Data(value);
    const unsigned char *c = bytes.bytes;
    if (bytes.length == 0 || c[0] == '"') return NO;
    for (NSUInteger i = 0; i < bytes.length; i++) {
        if (c[i] <= ' ') return NO;
        if (c[i] == '/' && i + 1 < bytes.length && (c[i + 1] == '/' || c[i + 1] == '*')) return NO;
    }
    return YES;
}

NSUInteger UDConfigLineEnd(NSData *text, NSUInteger location) {
    const char *bytes = text.bytes;
    NSUInteger end = location;
    while (end < text.length && bytes[end] != '\n' && bytes[end] != 0) end++;
    return end;
}

NSRange UDConfigLinesOf(NSData *text, NSRange range) {
    const char *bytes = text.bytes;
    NSUInteger start = MIN(range.location, text.length);
    while (start > 0 && bytes[start - 1] != '\n') start--;
    NSUInteger end = UDConfigLineEnd(text, MAX(start, NSMaxRange(range) > 0 ? NSMaxRange(range) - 1 : 0));
    if (start > 0) {
        start--;                        // the break before them
    } else if (end < text.length && bytes[end] == '\n') {
        end++;                          // the first line's: the one after
    }
    return NSMakeRange(start, end - start);
}

NSString *UDConfigIndentAt(NSData *text, NSUInteger location) {
    const char *bytes = text.bytes;
    NSUInteger start = MIN(location, text.length);
    while (start > 0 && bytes[start - 1] != '\n') start--;
    NSUInteger end = start;
    while (end < text.length && (bytes[end] == ' ' || bytes[end] == '\t')) end++;
    return UDLatin1String(text, NSMakeRange(start, end - start));
}

int UDConfigLineAt(NSData *text, NSUInteger location) {
    const char *bytes = text.bytes;
    int line = 1;
    for (NSUInteger i = 0; i < location && i < text.length; i++) {
        if (bytes[i] == '\n') line++;
    }
    return line;
}
