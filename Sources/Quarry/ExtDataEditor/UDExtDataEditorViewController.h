/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtDataEditorViewController.h — Jedi Academy's ext_data files (NPCs,
 * sabers, vehicles, vehicle weapons, weapons.dat, items.dat) and siege
 * files (classes, teams, maps) as tables: the blocks (or a siege file's
 * groups), the chosen one's keys a row each with their values a column a
 * token, and the names the chosen value may be (the games' tables, the
 * blocks and effects there are) to pick from. The file is read as each
 * game that reads it reads it (UDExtSource); what they print is the tab's
 * Issues. Each edit writes its tokens alone, one Undo.
 */

#import "UDStructuredTextEditorViewController.h"
#import "UDExtSource.h"

@class UDReferencePicker;

NS_ASSUME_NONNULL_BEGIN

/// The tab's issues' source: what the games printed reading the file.
extern NSString *const UDExtDataSource;

@interface UDExtDataEditorViewController : UDStructuredTextEditorViewController <NSTableViewDataSource, NSTableViewDelegate>

@property (weak) IBOutlet NSTableView *sectionsTable;
@property (weak) IBOutlet NSTableView *rowsTable;
@property (weak) IBOutlet NSTableView *namesTable;
/// Add Key…: the keys the chosen block takes, in a picker.
@property (weak) IBOutlet NSButton *addKeyButton;
@property (weak) IBOutlet NSSearchField *namesFilter;
/// The chosen key's syntax and what it does.
@property (weak) IBOutlet NSTextField *documentationField;
@property (weak) IBOutlet NSTextField *statusField;

/// The file as read (and edited since).
@property (nonatomic, readonly, nullable) UDExtSource *source;
/// The section shown (its index), -1 for none.
@property (nonatomic, readonly) NSInteger shownSection;
/// The value part whose names are shown (the value column last clicked).
@property (nonatomic, readonly) NSUInteger namesPart;
/// The names shown, as the filter leaves them.
@property (nonatomic, readonly) NSArray<NSString *> *shownNames;
/// Add Key's picker, while it is up.
@property (nonatomic, readonly, nullable) UDReferencePicker *keyPicker;

/// The shown section's row's value at @a part made @a value (a number
/// checked as its kind reads it), one Undo; NO, and why in @a problem,
/// where it cannot be.
- (BOOL)setValue:(NSString *)value part:(NSUInteger)part ofRow:(NSUInteger)row
         problem:(NSString *_Nullable *_Nullable)problem;
/// The key @a name added to the shown section, with a value of its kind
/// (its value being typed), one Undo; NO, and why in @a problem, where it
/// cannot be.
- (BOOL)addKeyNamed:(NSString *)name problem:(NSString *_Nullable *_Nullable)problem;
/// The shown section's row's key made @a key, one Undo.
- (BOOL)setKey:(NSString *)key ofRow:(NSUInteger)row problem:(NSString *_Nullable *_Nullable)problem;

/// A block after the last (an NPC's, a saber's …: named to be typed over), chosen.
- (IBAction)addBlock:(nullable id)sender;
/// The chosen block taken out.
- (IBAction)removeBlock:(nullable id)sender;
/// The keys the chosen block takes offered in a picker, filtered as part of
/// a name is typed (each with its syntax and what it does); the one chosen
/// added (addKeyNamed:).
- (IBAction)addKey:(nullable id)sender;
/// The chosen key's line taken out.
- (IBAction)removeKey:(nullable id)sender;
/// The chosen name written as the chosen key's value at namesPart.
- (IBAction)useName:(nullable id)sender;
/// The names shown again, as the filter leaves them.
- (IBAction)filterNames:(nullable id)sender;
/// The keys table clicked: the clicked value column's names shown.
- (IBAction)rowsClicked:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
