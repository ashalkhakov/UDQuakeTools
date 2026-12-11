/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDTextEdit.m
 */

#import "UDTextEdit.h"

NSData *UDLatin1Data(NSString *string) {
    return [string dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES] ?: [NSData data];
}

NSString *UDNumberText(float value) {
    if (value == (float)(long)value) {
        return [NSString stringWithFormat:@"%ld", (long)value];
    }
    return [NSString stringWithFormat:@"%g", value];
}

NSString *UDLatin1String(NSData *text, NSRange range) {
    if (range.location == NSNotFound || NSMaxRange(range) > text.length) return @"";
    return [[NSString alloc] initWithData:[text subdataWithRange:range] encoding:NSISOLatin1StringEncoding] ?: @"";
}

#pragma mark - The edit

@implementation UDTextEdit

- (instancetype)initWithRange:(NSRange)range replacement:(NSString *)replacement tokenStart:(NSUInteger)tokenStart {
    self = [super init];
    if (self) {
        _range = range;
        _replacement = [replacement copy];
        _tokenStart = tokenStart;
    }
    return self;
}

- (NSUInteger)replacementLength {
    return UDLatin1Data(self.replacement).length;
}

- (NSData *)applyTo:(NSData *)text {
    NSMutableData *after = [text mutableCopy];
    NSData *bytes = UDLatin1Data(self.replacement);
    [after replaceBytesInRange:self.range withBytes:bytes.bytes length:bytes.length];
    return after;
}

- (NSRange)rangeAfter:(NSRange)range {
    if (range.location == NSNotFound) return range;
    NSUInteger start = self.range.location, end = NSMaxRange(self.range);
    NSInteger delta = (NSInteger)[self replacementLength] - (NSInteger)self.range.length;
    // after it: moved
    if (range.location >= end) {
        return NSMakeRange((NSUInteger)((NSInteger)range.location + delta), range.length);
    }
    // holding it: longer or shorter (a range that ends where text is
    // inserted does not hold what is inserted; one ending where text is
    // replaced does)
    BOOL holds = range.location <= start
        && (NSMaxRange(range) > end || (self.range.length > 0 && NSMaxRange(range) == end));
    if (holds) {
        return NSMakeRange(range.location, (NSUInteger)((NSInteger)range.length + delta));
    }
    return range;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<edit %@ → \"%@\">", NSStringFromRange(self.range), self.replacement];
}

@end

