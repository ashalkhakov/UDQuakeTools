/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDTextEdit.h — not in the engine: a change of a file's text, as an editor
 * that rewrites only the tokens it changes makes it (a menu's keyword, a
 * config's value or line), and where what was recorded of the text before
 * it is after it.
 *
 * The text is the file's bytes as the game reads them: Latin-1, a byte to
 * a character, so a range of its bytes is the same range of the text's
 * characters.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// A change of a text: the bytes of @a range replaced.
@interface UDTextEdit : NSObject
- (instancetype)initWithRange:(NSRange)range replacement:(NSString *)replacement tokenStart:(NSUInteger)tokenStart;
@property (nonatomic, readonly) NSRange range;
@property (nonatomic, readonly, copy) NSString *replacement;
/// Where what it writes starts to be read in the text after it (a menu's
/// keyword; NSNotFound for an edit that writes none: a removal).
@property (nonatomic, readonly) NSUInteger tokenStart;
/// The replacement's length in bytes.
@property (nonatomic, readonly) NSUInteger replacementLength;
/// The text after it.
- (NSData *)applyTo:(NSData *)text;
/// Where @a range, of the text before it, is in the text after it: moved
/// when it is after the edit, longer or shorter when it holds it.
- (NSRange)rangeAfter:(NSRange)range;
@end

/// The bytes of @a string in the files' text (Latin-1, lossy).
NSData *UDLatin1Data(NSString *string);
/// @a range of @a text, as a string.
NSString *UDLatin1String(NSData *text, NSRange range);
/// A number as a value is written: whole numbers without a point.
NSString *UDNumberText(float value);

NS_ASSUME_NONNULL_END
