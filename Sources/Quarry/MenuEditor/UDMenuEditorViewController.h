/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuEditorViewController.h — a menu file's tab (ui/*.menu; Team
 * Arena's, RTCW's, Jedi Academy's): its menus running (UDMenuPlayer, in a
 * UDMenuView) as the game runs them, one of them open (the file's first,
 * or the one chosen), their clock running or stopped; or, in Design, the
 * open menu on a canvas (UDMenuCanvas): its items selected, moved and
 * sized, their keywords in the inspector's typed rows. The navigator's
 * outline has the file's menus and items, any of them chosen there, those
 * under others too. Each edit is a keyword's: its tokens written in the
 * text and nothing else of it, the window reading it again
 * (UDMenuEditing), one Undo. Under Editor | Source, its text in the code editor (the text
 * editor's, whose document saves it). Back from the source, an edited text
 * is run instead, what parsing it said in the tab's Issues.
 */

#import "UDStructuredTextEditorViewController.h"
#import "UDMenuScriptsController.h"

@class UDMenuPlayer, UDMenuView, UDMenuCanvas, UDMenuWindow, UDInspectorColumnView, UDReferencePicker;

NS_ASSUME_NONNULL_BEGIN

@interface UDMenuEditorViewController : UDStructuredTextEditorViewController <UDInspecting, UDNavigating, NSOutlineViewDataSource, NSOutlineViewDelegate,
                                                                          NSTableViewDataSource, NSTableViewDelegate, UDMenuScriptsEditing>

@property (nonatomic, strong, readonly, nullable) UDMenuPlayer *player;

/// Run | Design: the menus run, or the open one designed (its clock
/// stopped while it is).
@property (nonatomic) BOOL designing;
@property (nonatomic, strong, readonly) UDMenuCanvas *canvas;

/// @a window's @a keyword made @a value (nil: taken out of it), one edit
/// named @a name; NO, nothing changed and why in @a problem, where the
/// value does not read as the keyword's.
- (BOOL)setKeyword:(NSString *)keyword value:(nullable NSString *)value ofWindow:(UDMenuWindow *)window
             named:(NSString *)name problem:(NSString *_Nullable *_Nullable)problem;
/// @a window's @a keyword's value as the text has it (nil: it has none).
- (nullable NSString *)valueOfKeyword:(NSString *)keyword ofWindow:(UDMenuWindow *)window;

// UDMenuViewerView.xib (its viewerView the menus running)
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

/// The navigator's Menus: the file's menus, each one's items in the order
/// they are drawn (the last on top). A row chosen chooses its window on
/// the canvas, in Design, its menu opened (an item under others chosen
/// there as one on top); the canvas's choice chooses the rows.
@property (strong) IBOutlet NSView *menusView;
@property (weak) IBOutlet NSOutlineView *menusOutline;
/// Under it, + adds a menu (after the file's last, opened, designed) or
/// an item of the type chosen (the dialect's) to the open menu, - takes
/// the chosen rows' windows out (a menu with its items). Each one edit,
/// one Undo.
@property (weak) IBOutlet NSPopUpButton *addWindowPopUp;
@property (weak) IBOutlet NSButton *removeWindowButton;
- (IBAction)addWindow:(nullable id)sender;
- (IBAction)removeWindows:(nullable id)sender;

/// The inspector's Menu: the open menu's keywords, Item: the first chosen
/// item's, a row each, in groups (UDInspectorViews; which shown, the
/// dialect's keywords, and for an item its type's). An edit is the
/// keyword's (setKeyword:…), of each chosen item, one Undo; a rect's
/// moves or sizes each by as much as the first.
@property (strong) IBOutlet NSView *menuInspectorView;
@property (weak) IBOutlet NSScrollView *menuScroll;
@property (weak) IBOutlet UDInspectorColumnView *menuColumn;
@property (weak) IBOutlet NSTextField *menuTitleField;
@property (weak) IBOutlet NSTextField *menuSummaryField;
@property (weak) IBOutlet NSTextField *noMenuField;
@property (weak) IBOutlet NSTextField *menuProblemField;
@property (strong) IBOutlet NSView *itemInspectorView;
@property (weak) IBOutlet NSScrollView *itemScroll;
@property (weak) IBOutlet UDInspectorColumnView *itemColumn;
@property (weak) IBOutlet NSTextField *itemTitleField;
@property (weak) IBOutlet NSTextField *itemSummaryField;
@property (weak) IBOutlet NSTextField *noItemField;
@property (weak) IBOutlet NSTextField *itemProblemField;
/// The Item's type: the dialect's types (menudef.h's names).
@property (weak) IBOutlet NSPopUpButton *itemTypePopUp;

/// The inspector's Scripts: the first chosen item's scripts, or the open
/// menu's (UDMenuScriptsController).
@property (strong) IBOutlet NSView *scriptsInspectorView;
@property (strong) IBOutlet UDMenuScriptsController *scriptsController;

/// The Item's cvars: a cvar field's "…" (a cvar the game registers, its
/// default said, or one the menus name); what cvarTest does (enableCvar,
/// disableCvar, showCvar or hideCvar, or none) and its values, a list; a
/// Multi's choices (cvarStrList or cvarFloatList), a table of names and
/// values. A list's value added, taken out or edited in its table.
- (IBAction)pickCvar:(nullable id)sender;
- (IBAction)chooseCondition:(nullable id)sender;
- (IBAction)chooseChoicesKind:(nullable id)sender;
- (IBAction)addListValue:(nullable id)sender;
- (IBAction)removeListValue:(nullable id)sender;
@property (nonatomic, strong, readonly, nullable) UDReferencePicker *cvarPicker;

/// The canvas's choice changed (its selection action): the inspector and
/// the outline as it is.
- (void)canvasSelectionDidChange:(nullable id)sender;

/// A field's value written (its part of the keyword's), a well's colour,
/// a check box's keyword (put in or taken out; 1 or 0), a pop-up's word
/// (its name where the game reads the name, else its number).
- (IBAction)changeValue:(nullable id)sender;
- (IBAction)setColorOfWell:(nullable id)sender;
- (IBAction)changeFlag:(nullable id)sender;
- (IBAction)chooseValue:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
