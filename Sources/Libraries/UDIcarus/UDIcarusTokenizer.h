/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusTokenizer.h — an ICARUS script's text read into tokens: strings,
 * character literals, names, numbers and symbols, its # directives obeyed
 * (defines expanded, conditional groups skipped), what it cannot read
 * kept as problems.
 */

#import <Foundation/Foundation.h>
#import "UDIcarusScript.h"

NS_ASSUME_NONNULL_BEGIN

/// The decimal @a text (digits, optionally a point and digits; no sign) as
/// the tokenizer sums it, a digit at a time in single precision.
float UDIcarusFloatOfDigits(const char *text);

@interface UDIcarusToken ()
- (instancetype)initWithType:(int)type text:(NSString *)text range:(NSRange)range;
/// An integer's value.
@property (nonatomic) int intValue;
/// A decimal's value.
@property (nonatomic) float floatValue;
/// A string's bytes, escapes resolved, up to its first zero byte.
@property (nonatomic, copy, nullable) NSData *bytes;
@end

@interface UDIcarusTokenizer : NSObject

- (instancetype)initWithText:(NSData *)text;

/// The next token, line breaks among them when @a lineBreaks; at the end
/// of the text a TK_EOF token at its length.
- (UDIcarusToken *)nextTokenWithLineBreaks:(BOOL)lineBreaks;

/// Whether bytes remain to be read (or read again).
@property (nonatomic, readonly) BOOL hasUnreadText;

/// The compiler's look at the line it is about to read: a zero byte hides
/// the rest of it, and a line of 2047 bytes or more loses its first 2047.
- (void)preReadLine;

/// Reports the conditional groups still open.
- (void)finish;

/// What it could not read, each at the last byte of the text it had read.
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;

@end

NS_ASSUME_NONNULL_END
