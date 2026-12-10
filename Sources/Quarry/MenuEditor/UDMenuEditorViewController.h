/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuEditorViewController.h — a Team Arena menu file's tab (ui/*.menu):
 * its menus running (UDMenuPlayer, in a UDMenuView) as the game runs them,
 * one of them open (the file's first, or the one chosen), their clock
 * running or stopped; or, in Design, the open menu on a canvas
 * (UDMenuCanvas): its items selected, moved and sized, their keywords in
 * the inspector. Each edit is a keyword's: its tokens written in the text
 * and nothing else of it, the window reading it again (UDMenuEditing), one
 * Undo. Under Editor | Source, its text in the code editor (the text
 * editor's, whose document saves it). Back from the source, an edited text
 * is run instead, what parsing it said in the tab's Issues.
 */

#import "UDTextEditorViewController.h"
#import "UDBaseEditorViewController.h"

@class UDMenuPlayer, UDMenuView, UDMenuCanvas, UDMenuWindow;

NS_ASSUME_NONNULL_BEGIN

@interface UDMenuEditorViewController : UDTextEditorViewController <UDSourceRepresenting, UDInspecting, NSTableViewDataSource, NSTableViewDelegate>

@property (nonatomic, strong, readonly, nullable) UDMenuPlayer *player;

/// The text as it is now: the source's.
@property (nonatomic, readonly) NSString *currentText;
/// @a text the menu file's, one edit the undo manager undoes; run.
- (void)replaceTextUndoably:(NSString *)text;
/// @a text the menu file's (reverted to the file's), not an edit; run.
- (void)reloadText:(NSString *)text;

/// Run | Design: the menus run, or the open one designed (its clock
/// stopped while it is).
@property (nonatomic) BOOL designing;
@property (nonatomic, strong, readonly) UDMenuCanvas *canvas;

/// @a window's @a keyword made @a value (nil: taken out of it), one edit
/// named @a name; NO, nothing changed and why in @a problem, where the
/// value does not read as the keyword's.
- (BOOL)setKeyword:(NSString *)keyword value:(nullable NSString *)value ofWindow:(UDMenuWindow *)window
             named:(NSString *)name problem:(NSString *_Nullable *_Nullable)problem;

// UDMenuViewerView.xib
@property (strong) IBOutlet NSView *viewerView;
@property (weak) IBOutlet UDMenuView *menuView;
@property (weak) IBOutlet NSPopUpButton *menuPopUp;
@property (weak) IBOutlet NSButton *playButton;
@property (weak) IBOutlet NSTextField *statusField;
@property (weak) IBOutlet NSSegmentedControl *modeControl;

/// The menu chosen in the pop-up opened (the others closed).
- (IBAction)chooseMenu:(nullable id)sender;
/// Loaded again, its time 0 again.
- (IBAction)restart:(nullable id)sender;
/// The clock stopped, or run.
- (IBAction)togglePlaying:(nullable id)sender;
/// Run or Design, as the mode control has it.
- (IBAction)changeMode:(nullable id)sender;

/// Designing, the open menu's items: a new one added (a button's look,
/// named "item<N>"); the selected ones copied (their "itemDef { … }" as
/// the text has them, on the pasteboard), cut or deleted (their lines taken
/// out); the pasteboard's itemDefs pasted after the last item. Each one
/// edit, one Undo; the items added selected. The view's Cut, Copy, Paste
/// and Delete come here (its design target), and the design menu's.
@property (strong) IBOutlet NSMenu *designMenu;
/// The pasteboard Copy and Paste use (the general one, unless set).
@property (nonatomic, strong, null_resettable) NSPasteboard *pasteboard;
- (IBAction)newItem:(nullable id)sender;
- (IBAction)cutItems:(nullable id)sender;
- (IBAction)copyItems:(nullable id)sender;
- (IBAction)pasteItems:(nullable id)sender;
- (IBAction)deleteItems:(nullable id)sender;
/// Whether @a action (one of the five above) can be done now.
- (BOOL)validateDesignAction:(SEL)action;

/// The inspector's Layout: the first selected window's "rect" (an item's
/// in its menu); an edit moves or sizes every selected one by as much.
@property (strong) IBOutlet NSView *layoutView;
@property (weak) IBOutlet NSTextField *layoutPlaceholder;
@property (weak) IBOutlet NSTextField *layoutXField;
@property (weak) IBOutlet NSTextField *layoutYField;
@property (weak) IBOutlet NSTextField *layoutWField;
@property (weak) IBOutlet NSTextField *layoutHField;
- (IBAction)layoutChanged:(nullable id)sender;

/// The inspector's Keywords: the first selected window's keywords as the
/// file has them, each value editable; + adds one of its table's
/// (Menu_Parse's, Item_Parse's), − takes the selected one out.
@property (strong) IBOutlet NSView *keywordsView;
@property (weak) IBOutlet NSTableView *keywordsTable;
@property (weak) IBOutlet NSPopUpButton *addKeywordPopUp;
@property (weak) IBOutlet NSButton *removeKeywordButton;
@property (weak) IBOutlet NSTextField *keywordsProblemField;
- (IBAction)addKeyword:(nullable id)sender;
- (IBAction)removeKeyword:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
