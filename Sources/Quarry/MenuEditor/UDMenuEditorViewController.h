/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuEditorViewController.h — a Team Arena menu file's tab (ui/*.menu):
 * its menus running (UDMenuPlayer, in a UDMenuView) as the game runs them,
 * one of them open (the file's first, or the one chosen), their clock
 * running or stopped; and, under Editor | Source, its text in the code
 * editor (the text editor's, whose document saves it). Back from the
 * source, an edited text is run instead, what parsing it said in the tab's
 * Issues.
 */

#import "UDTextEditorViewController.h"
#import "UDBaseEditorViewController.h"

@class UDMenuPlayer, UDMenuView;

NS_ASSUME_NONNULL_BEGIN

@interface UDMenuEditorViewController : UDTextEditorViewController <UDSourceRepresenting>

@property (nonatomic, strong, readonly, nullable) UDMenuPlayer *player;

/// The text as it is now: the source's.
@property (nonatomic, readonly) NSString *currentText;
/// @a text the menu file's, one edit the undo manager undoes; run.
- (void)replaceTextUndoably:(NSString *)text;
/// @a text the menu file's (reverted to the file's), not an edit; run.
- (void)reloadText:(NSString *)text;

// UDMenuViewerView.xib
@property (strong) IBOutlet NSView *viewerView;
@property (weak) IBOutlet UDMenuView *menuView;
@property (weak) IBOutlet NSPopUpButton *menuPopUp;
@property (weak) IBOutlet NSButton *playButton;
@property (weak) IBOutlet NSTextField *statusField;

/// The menu chosen in the pop-up opened (the others closed).
- (IBAction)chooseMenu:(nullable id)sender;
/// Loaded again, its time 0 again.
- (IBAction)restart:(nullable id)sender;
/// The clock stopped, or run.
- (IBAction)togglePlaying:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
