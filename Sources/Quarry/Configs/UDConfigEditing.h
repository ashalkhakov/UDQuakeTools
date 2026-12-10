/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDConfigEditing.h — what Quarry's editors of Quake 3's configs
 * (animation.cfg, .skin, arenas) share: what the game printed reading the
 * file, as the tab's issues; and whether a value is a number the game reads.
 */

#import "UDStructuredTextEditorViewController.h"
#import "UDConfigText.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDConfigProblem (UDIssue)
/// The problem as one of a tab's issues, in @a text: its line, its message,
/// whether it is an error.
- (NSDictionary *)issueIn:(NSData *)text;
@end

@interface UDStructuredTextEditorViewController (UDConfigEditing)
/// @a problems (each where it is now) the tab's issues of @a source.
- (void)showProblems:(NSArray<UDConfigProblem *> *)problems source:(NSString *)source;
/// The undo manager the view's edits register with: the document's.
@property (nonatomic, readonly, nullable) NSUndoManager *editUndoManager;
@end

/// Whether @a text is a whole number (an optional sign, digits), as atoi reads
/// it all.
BOOL UDConfigIsInteger(NSString *text);
/// Whether @a text is a number as atof reads it all.
BOOL UDConfigIsFloat(NSString *text);

NS_ASSUME_NONNULL_END
