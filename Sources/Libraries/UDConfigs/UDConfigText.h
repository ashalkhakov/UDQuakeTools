/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDConfigText.h — not in the engine: what the configs' readers note of
 * the text they read (each token's place, what the engine printed of it),
 * so that an editor rewrites a token, or adds or takes out a line, and
 * nothing else of the file (its spacing, its comments).
 *
 * The text is the file's bytes (Latin-1, a byte to a character), and ends
 * in a 0 as the engine's buffer does (UDConfigTextBytes).
 */

#import <Foundation/Foundation.h>
#import "UDTextEdit.h"

NS_ASSUME_NONNULL_BEGIN

/// A token as the file has it: its text (a quoted one's without its
/// quotes), and its bytes in the file (a quoted one's with them).
@interface UDConfigToken : NSObject
- (instancetype)initWithText:(NSString *)text range:(NSRange)range;
@property (nonatomic, copy) NSString *text;
@property (nonatomic) NSRange range;
/// Moved (or longer, shorter) as @a edit moves what follows it.
- (void)followEdit:(UDTextEdit *)edit;
@end

/// What the engine printed reading a file (a warning, or why it gave up:
/// an error), and where in the text it was (moved with the edits).
@interface UDConfigProblem : NSObject
- (instancetype)initWithMessage:(NSString *)message location:(NSUInteger)location error:(BOOL)error;
@property (nonatomic, readonly, copy) NSString *message;
@property (nonatomic, readonly) NSUInteger location;
@property (nonatomic, readonly, getter=isError) BOOL error;
/// The line it is on in @a text (1 for the first).
- (int)lineIn:(NSData *)text;
- (void)followEdit:(UDTextEdit *)edit;
/// Jedi Academy's two games' problems of one text, one where both have it:
/// at one place, single player's own first ("Single player: …"), then
/// multiplayer's ("Multiplayer: …"), then both's, in the text's order.
+ (NSArray<UDConfigProblem *> *)problemsOfSinglePlayer:(NSArray<UDConfigProblem *> *)singlePlayer
                                           multiplayer:(NSArray<UDConfigProblem *> *)multiplayer;
/// @a problems in the text's order, those at one place as they were.
+ (void)sortStably:(NSMutableArray<UDConfigProblem *> *)problems;
@end

/// @a text's bytes and a 0 after them: the engine's buffer.
NSData *UDConfigTextBytes(NSData *text);

/// Whether @a text is a whole number (an optional sign, digits), as atoi
/// reads it all; a number as atof reads it all.
BOOL UDConfigIsInteger(NSString *text);
BOOL UDConfigIsFloat(NSString *text);

/// Whether @a value is written as one token (COM_Parse's word: something,
/// no blank, quote or comment in it), as an edit must write it.
BOOL UDConfigIsWord(NSString *value);

/// The whole lines @a range is on: from its line's start (its indentation
/// with it) to its last line's end, the line break before it with them (or,
/// on the file's first line, the one after them), so taking them out
/// leaves the lines around them as they were.
NSRange UDConfigLinesOf(NSData *text, NSRange range);

/// Where the line @a location is on ends (its line break, or the text's end).
NSUInteger UDConfigLineEnd(NSData *text, NSUInteger location);

/// The blanks @a location's line starts with.
NSString *UDConfigIndentAt(NSData *text, NSUInteger location);

/// The line a byte is on (1 for the first).
int UDConfigLineAt(NSData *text, NSUInteger location);

NS_ASSUME_NONNULL_END
