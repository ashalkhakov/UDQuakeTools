/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuScriptsController.h — the menu editor's Scripts pane (the GUI
 * editor's Scripts, for a menu's scripts): a window's events (the
 * keywords whose values are scripts, its dialect's: onOpen …, action …),
 * added from a menu of those it has none for, taken out; the chosen
 * event's statements, a row each, added from a menu of the commands (the
 * menu system's, the game's own after "uiScript"), taken out, dragged
 * into another order; the chosen statement's arguments, a field each,
 * named and of the kind its command reads (an item, a menu, a cvar, a
 * sound, a colour …), the ones that name something picked from a list
 * (the menu's items and groups, the menus, the cvars the game registers
 * and the menus name, the sounds and shaders). Each change is the event's
 * keyword's, its other statements and its lines as they were
 * (UDMenuScript), one Undo. Laid out in UDMenuViewerView.xib.
 */

#import <Cocoa/Cocoa.h>
#import "UDMenuDialect.h"

@class UDMenuDisplay, UDMenuWindow, UDGameWorkspace, UDReferencePicker, UDMenuScriptsController, UDMenuScript;

NS_ASSUME_NONNULL_BEGIN

/// The editor whose window's scripts the pane shows.
@protocol UDMenuScriptsEditing <NSObject>
/// @a window's @a keyword's value as the text has it, nil where it has none.
- (nullable NSString *)valueOfKeyword:(NSString *)keyword ofWindow:(UDMenuWindow *)window;
/// @a window's @a keyword made @a value (nil: taken out), one Undo named
/// @a name, the editor shown again; NO, nothing changed and why in
/// @a problem, where it does not read.
- (BOOL)scriptsController:(UDMenuScriptsController *)controller setKeyword:(NSString *)keyword value:(nullable NSString *)value
                 ofWindow:(UDMenuWindow *)window named:(NSString *)name problem:(NSString *_Nullable *_Nullable)problem;
@end

@interface UDMenuScriptsController : NSObject <NSTableViewDataSource, NSTableViewDelegate>

@property (nonatomic, weak, nullable) id<UDMenuScriptsEditing> editor;
/// Where the windows are, and the game's files (the sound and shader pickers').
@property (nonatomic, weak, nullable) UDMenuDisplay *display;
@property (nonatomic, weak, nullable) UDGameWorkspace *workspace;

/// What the pane shows: @a window's scripts, the event and the statement
/// chosen before still chosen where it is the same window (by its place in
/// the file); nothing, for none.
- (void)showWindow:(nullable UDMenuWindow *)window;
@property (nonatomic, weak, readonly, nullable) UDMenuWindow *window;
/// The chosen event's keyword ("onOpen"), and its script.
@property (nonatomic, copy, readonly, nullable) NSString *eventKeyword;
@property (nonatomic, strong, readonly, nullable) UDMenuScript *script;

@property (weak) IBOutlet NSTextField *titleField;
@property (weak) IBOutlet NSTextField *noneField;
@property (weak) IBOutlet NSTextField *problemField;
@property (weak) IBOutlet NSTableView *eventsTable;
@property (weak) IBOutlet NSPopUpButton *addEventPopUp;
@property (weak) IBOutlet NSButton *removeEventButton;
@property (weak) IBOutlet NSTableView *statementsTable;
@property (weak) IBOutlet NSPopUpButton *addStatementPopUp;
@property (weak) IBOutlet NSButton *removeStatementButton;
/// The chosen statement's syntax and what it does.
@property (weak) IBOutlet NSTextField *helpField;
/// Its arguments' rows: a label (tag 100 + n), a field (n), a "…" (200 + n),
/// n from 1 to 7.
@property (weak) IBOutlet NSView *argumentsView;

/// An event's script added (an empty one), or the chosen one taken out.
- (IBAction)addEvent:(nullable id)sender;
- (IBAction)removeEvent:(nullable id)sender;
/// The command of the item chosen (its representedObject: its first words)
/// added after the chosen statement (or the last), chosen; the chosen one
/// taken out.
- (IBAction)addStatement:(nullable id)sender;
- (IBAction)removeStatement:(nullable id)sender;
/// The statement as its fields have it.
- (IBAction)argumentEdited:(nullable id)sender;
/// An argument's "…": what it names, picked (a colour: the colour panel).
- (IBAction)pickArgument:(nullable id)sender;
@property (nonatomic, strong, readonly, nullable) UDReferencePicker *referencePicker;

/// The chosen event's statement at @a from moved to @a to (what a drop does).
- (BOOL)moveStatementAtIndex:(NSUInteger)from toIndex:(NSUInteger)to;
/// The field (and label) of argument row @a n (1 …).
- (nullable NSTextField *)argumentField:(NSInteger)n;
- (nullable NSTextField *)argumentLabel:(NSInteger)n;
- (nullable NSButton *)argumentPick:(NSInteger)n;

/// The cvars a picker offers for @a display: the game's (each one's
/// detail who registers it and its default), then those its menus name
/// that the game does not register (where they are named).
+ (NSArray<NSString *> *)cvarNamesOfDisplay:(UDMenuDisplay *)display details:(NSMutableArray<NSString *> *)details;

@end

NS_ASSUME_NONNULL_END
