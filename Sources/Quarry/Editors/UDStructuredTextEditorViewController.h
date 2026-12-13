/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDStructuredTextEditorViewController.h — a game file's tab whose editor
 * is a view of what the file says (a menu file running, a config's tables),
 * over its text, which is the document's: each of the view's edits changes
 * the text's tokens (a UDTextEdit) and the view's model with them, one
 * Undo. Under Editor | Source, the text in the code editor; back from it, an
 * edited text is read again, one Edit Source.
 *
 * A subclass names its XIB (its viewerView, File's Owner the editor), sets
 * up what it shows in viewerDidLoad, and reads the text in readText:.
 */

#import "UDTextEditorViewController.h"
#import "UDTextEdit.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDStructuredTextEditorViewController : UDTextEditorViewController <UDSourceRepresenting>

/// The XIB the view is in (loaded from Quarry's bundle, owner the editor).
@property (nonatomic, readonly) NSString *viewerNibName;
/// The view over the text (the XIB's), shown in place of it.
@property (strong) IBOutlet NSView *viewerView;

/// The text as it is now: the source's.
@property (nonatomic, readonly) NSString *currentText;
/// Its bytes as the game reads them (Latin-1).
@property (nonatomic, readonly) NSData *currentTextData;
/// The text the view was last read from (and edited to since).
@property (nonatomic, readonly, copy, nullable) NSString *shownText;
/// @a text the file's, one edit the undo manager undoes; read.
- (void)replaceTextUndoably:(NSString *)text;
/// @a text the file's (reverted to the file's), not an edit; read.
- (void)reloadText:(NSString *)text;

/// The view's: @a edit made in the text, the text's own undo off (it is the
/// view's edit, which registers its own); the text the view's from now on.
- (void)applyTextEdit:(UDTextEdit *)edit;

/// What its view takes once its XIB is loaded, before the text is read.
- (void)viewerDidLoad;
/// @a text read, and shown (the subclass's).
- (void)readText:(NSString *)text;
/// What takes the keys when the view comes back from the source.
@property (nonatomic, readonly, nullable) NSView *viewerFirstResponder;

/// The tab's Issues of @a source: each problem's line, message and whether
/// it is an error.
- (void)setIssues:(NSArray<NSDictionary *> *)issues source:(NSString *)source;

@end

/// An issue's keys: its line (NSNumber), message, error (NSNumber BOOL).
extern NSString *const UDIssueLine;
extern NSString *const UDIssueMessage;
extern NSString *const UDIssueError;

NS_ASSUME_NONNULL_END
