/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtTokenizer.h — not public: an ext_data file's text read a token at a
 * time, as the games' readers read it (docs/specs/jka/extdata.md, "Tokens"):
 * words and quoted tokens between blanks and comments, each kept with its
 * bytes in the text (UDConfigToken).
 */

#import <Foundation/Foundation.h>
#import "UDConfigText.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDExtTokenizer : NSObject

/// A tokenizer of @a text (to its first 0 byte), at its start.
- (instancetype)initWithText:(NSData *)text;

/// Where the next read starts.
@property (nonatomic) NSUInteger position;
/// How long the text is: to its first 0 byte, or all of it.
@property (nonatomic, readonly) NSUInteger length;

/// The next token, line breaks passed over with the blanks and comments;
/// nil at the end of the text.
- (nullable UDConfigToken *)tokenWithLineBreaks;
/// The next token on this line; nil where a line break or the end of the
/// text comes first. The position is then past the blanks after the line
/// break: on the next line's first token or comment.
- (nullable UDConfigToken *)tokenOnLine;
/// The position moved past the next line break (or to the end).
- (void)skipLine;

@end

/// Whether @a token is one the readers take: there, and not empty (the
/// quoted "" is not).
BOOL UDExtIsToken(UDConfigToken *_Nullable token);

NS_ASSUME_NONNULL_END
