/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtDataEditorTests.m — Jedi Academy's ext_data and siege files' tabs,
 * opened through the extension in a Jedi Academy project of the test's own
 * files: NPCs, sabers, a siege class and a team. The view loads from its
 * XIB, connected; each edit writes its tokens and nothing else, one Undo
 * that puts the text back as it was, and Redo; the names a value may be
 * are the games' tables and the blocks the project has; what the games
 * print is in Issues.
 */

#import "UDQuarryTestCase.h"
#import "UQProject.h"
#import "UDBaseDocument.h"
#import "UDExtDataEditorViewController.h"
#import "UDReferencePicker.h"
#import <objc/runtime.h>

static NSString *const UDTestNPCs =
    @"ud_guard\n"
    @"{\n"
    @"\tplayerModel\tud_guard\n"
    @"\tsaber\tud_staff\n"
    @"\thealth\t50\n"
    @"}\n"
    @"\n"
    @"ud_scout\n"
    @"{\n"
    @"\tplayerModel\tud_scout\n"
    @"}\n";

static NSString *const UDTestSabers =
    @"ud_staff\n"
    @"{\n"
    @"\tname\t\"UD Staff\"\n"
    @"\tsaberModel\tmodels/weapons2/ud_staff/ud_staff.glm\n"
    @"}\n"
    @"\n"
    @"ud_dagger\n"
    @"{\n"
    @"\tname\t\"UD Dagger\"\n"
    @"}\n";

static NSString *const UDTestClass =
    @"ClassInfo\n"
    @"{\n"
    @"\tname\t\"UD Scout\"\n"
    @"}\n";

static NSString *const UDTestTeam =
    @"name\t\"UD Rebels\"\n"
    @"Classes\n"
    @"{\n"
    @"\tclass1\t\"UD Scout\"\n"
    @"\tclass2\t\"UD Nobody\"\n"
    @"}\n";

static NSString *const UDNPCPath = @"ext_data/npcs/ud.npc";
static NSString *const UDTeamPath = @"ext_data/Siege/Teams/ud_rebels.team";

@interface UDExtDataEditorTests : UDQuarryTestCase
@end

@implementation UDExtDataEditorTests

- (UDExtDataEditorViewController *)open:(NSString *)path {
    NSString *base = [self.scratchDirectory stringByAppendingPathComponent:@"install-jka"];
    NSDictionary<NSString *, NSString *> *files = @{
        [@"base/" stringByAppendingString:UDNPCPath]: UDTestNPCs,
        @"base/ext_data/sabers/ud.sab": UDTestSabers,
        @"base/ext_data/Siege/Classes/ud_scout.scl": UDTestClass,
        [@"base/" stringByAppendingString:UDTeamPath]: UDTestTeam,
    };
    for (NSString *file in files) {
        NSString *full = [base stringByAppendingPathComponent:file];
        [[NSFileManager defaultManager] createDirectoryAtPath:full.stringByDeletingLastPathComponent
                                  withIntermediateDirectories:YES attributes:nil error:NULL];
        XCTAssertTrue([[files[file] dataUsingEncoding:NSISOLatin1StringEncoding] writeToFile:full atomically:YES]);
    }
    UQTestWindow *controller = [self openWorkspaceWithSettings:@{
        @"game": @"jka", @"gamedir": @"base", @"fs_basepath": base, @"fs_savepath": base, @"fs_homepath": base,
        @"fs_cdpath": @"", @"fs_game": @"", @"fs_caseSensitiveOS": @YES}];
    if (controller == nil) return nil;
    [controller.window orderFront:nil];   // NSTabView sizes its views only in a window that is shown
    [controller showURL:[UQProject URLOfGamePath:path]];
    UDExtDataEditorViewController *editor = (UDExtDataEditorViewController *)controller.selectedEditor;
    XCTAssertTrue([editor isKindOfClass:[UDExtDataEditorViewController class]], @"%@ opens in the ext_data editor, not %@", path, editor);
    return [editor isKindOfClass:[UDExtDataEditorViewController class]] ? editor : nil;
}

- (NSTableColumn *)column:(NSString *)identifier of:(NSTableView *)table {
    return [table tableColumnWithIdentifier:identifier];
}

- (void)choose:(NSInteger)row of:(NSTableView *)table {
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
}

/// Undo of @a name puts back @a before; Redo, @a after.
- (void)assertUndoOf:(NSString *)name in:(UDExtDataEditorViewController *)editor
              before:(NSString *)before after:(NSString *)after {
    NSUndoManager *undoManager = editor.document.undoManager;
    XCTAssertEqualObjects(undoManager.undoActionName, name);
    [self finishEvent];
    [undoManager undo];
    XCTAssertEqualObjects(editor.currentText, before, @"Undo of %@ puts the text back", name);
    [undoManager redo];
    XCTAssertEqualObjects(editor.currentText, after, @"and Redo makes it again");
    [self finishEvent];
}

- (void)testAnNPCFileOpensInItsTables {
    UDExtDataEditorViewController *editor = [self open:UDNPCPath];
    if (editor == nil) return;
    XCTAssertFalse(editor.showsSource);
    XCTAssertFalse(editor.editorDocument.isDocumentEdited, @"opening it is no edit");
    for (NSString *outlet in @[ @"viewerView", @"sectionsTable", @"rowsTable", @"namesTable", @"addKeyButton",
                                @"namesFilter", @"documentationField", @"statusField" ]) {
        XCTAssertNotNil([editor valueForKey:outlet], @"%@ connected", outlet);
    }
    for (NSTableView *table in @[ editor.sectionsTable, editor.rowsTable, editor.namesTable ]) {
        XCTAssertEqual(table.dataSource, (id)editor);
        XCTAssertEqual(table.delegate, (id)editor);
    }
    XCTAssertTrue(sel_isEqual(editor.rowsTable.action, @selector(rowsClicked:)));
    XCTAssertEqual(editor.source.games, UDExtGameBoth);

    NSTableView *sections = editor.sectionsTable, *rows = editor.rowsTable;
    XCTAssertEqual(sections.numberOfRows, 2);
    XCTAssertEqualObjects([editor tableView:sections objectValueForTableColumn:[self column:@"name" of:sections] row:1], @"ud_scout");
    XCTAssertEqual(editor.shownSection, 0, @"the first chosen");
    XCTAssertEqual(rows.numberOfRows, 3);
    XCTAssertEqualObjects([editor tableView:rows objectValueForTableColumn:[self column:@"key" of:rows] row:2], @"health");
    XCTAssertEqualObjects([editor tableView:rows objectValueForTableColumn:[self column:@"0" of:rows] row:2], @"50");
    XCTAssertTrue(editor.addKeyButton.isEnabled);

    // the saber's names: the blocks the project's .sab files have
    [self choose:1 of:rows];
    XCTAssertTrue([editor.documentationField.stringValue hasPrefix:@"saber <saber>"], @"%@", editor.documentationField.stringValue);
    XCTAssertEqualObjects(editor.shownNames, (@[ @"ud_staff", @"ud_dagger" ]));
    editor.namesFilter.stringValue = @"dag";
    [editor filterNames:nil];
    XCTAssertEqualObjects(editor.shownNames, @[ @"ud_dagger" ]);
    editor.namesFilter.stringValue = @"";
    [editor filterNames:nil];

    // a number's: none
    [self choose:2 of:rows];
    XCTAssertEqual(editor.shownNames.count, 0u, @"health is a number");
}

- (void)testNPCEditsWriteTheirTokens {
    UDExtDataEditorViewController *editor = [self open:UDNPCPath];
    if (editor == nil) return;
    NSTableView *sections = editor.sectionsTable, *rows = editor.rowsTable;
    NSString *text = UDTestNPCs;

    // a value, through the table; a word where the game reads a number refused
    [editor tableView:rows setObjectValue:@"75" forTableColumn:[self column:@"0" of:rows] row:2];
    NSString *after = [text stringByReplacingOccurrencesOfString:@"\thealth\t50" withString:@"\thealth\t75"];
    XCTAssertEqualObjects(editor.currentText, after);
    [self assertUndoOf:@"Value of health" in:editor before:text after:after];
    text = after;
    NSString *problem = nil;
    XCTAssertFalse([editor setValue:@"lots" part:0 ofRow:2 problem:&problem]);
    XCTAssertNotNil(problem);
    XCTAssertEqualObjects(editor.currentText, text);

    // a name picked
    [self choose:1 of:rows];
    [self choose:1 of:editor.namesTable];
    [editor useName:nil];
    after = [text stringByReplacingOccurrencesOfString:@"\tsaber\tud_staff" withString:@"\tsaber\tud_dagger"];
    XCTAssertEqualObjects(editor.currentText, after);
    [self assertUndoOf:@"Value of saber" in:editor before:text after:after];
    [editor.document.undoManager undo];
    [self finishEvent];

    // a key renamed
    [editor tableView:rows setObjectValue:@"customSkin" forTableColumn:[self column:@"key" of:rows] row:0];
    after = [text stringByReplacingOccurrencesOfString:@"\tplayerModel\tud_guard" withString:@"\tcustomSkin\tud_guard"];
    XCTAssertEqualObjects(editor.currentText, after);
    [self assertUndoOf:@"Key" in:editor before:text after:after];
    [editor.document.undoManager undo];
    [self finishEvent];

    // a key added and taken out
    // found in the picker by part of its name
    [self pick:0 action:@selector(addKey:) under:editor.view sheetOver:editor.view.window
          with:^(UDReferencePicker *picker) {
              XCTAssertGreaterThan(picker.shownNames.count, 50u, @"the keys an NPC takes");
              XCTAssertTrue([picker.shownNames containsObject:@"health"], @"one it has, too");
              picker.filterField.stringValue = @"RAN";
              [picker filterChanged:picker.filterField];
              XCTAssertTrue([picker.shownNames containsObject:@"rank"], @"%@", picker.shownNames);
              for (NSString *name in picker.shownNames) {
                  XCTAssertTrue([name.lowercaseString containsString:@"ran"], @"%@", name);
              }
              [self choose:@"rank" in:picker];
          } picker:^UDReferencePicker *{ return editor.keyPicker; }];
    XCTAssertNil(editor.keyPicker, @"let go once chosen");
    after = editor.currentText;
    XCTAssertEqual(rows.numberOfRows, 4);
    XCTAssertEqual(rows.selectedRow, 3, @"the new key chosen");
    XCTAssertTrue([after containsString:@"\thealth\t75\n\trank\t"], @"%@", after);
    [self assertUndoOf:@"Add Key" in:editor before:text after:after];
    [editor.document.undoManager undo];
    [self finishEvent];
    [self choose:2 of:rows];
    [editor removeKey:nil];
    after = [text stringByReplacingOccurrencesOfString:@"\thealth\t75\n" withString:@""];
    XCTAssertEqualObjects(editor.currentText, after);
    [self assertUndoOf:@"Remove Key" in:editor before:text after:after];
    [editor.document.undoManager undo];
    [self finishEvent];

    // the second NPC taken out, and a block added
    [self choose:1 of:sections];
    XCTAssertEqual(rows.numberOfRows, 1);
    [editor removeBlock:nil];
    after = editor.currentText;
    XCTAssertFalse([after containsString:@"ud_scout"]);
    XCTAssertEqual(sections.numberOfRows, 1);
    [self assertUndoOf:@"Remove Block" in:editor before:text after:after];
    [editor.document.undoManager undo];
    [self finishEvent];
    XCTAssertEqualObjects(editor.currentText, text);
    [editor addBlock:nil];
    XCTAssertEqual(sections.numberOfRows, 3);
    XCTAssertEqual(editor.shownSection, 2, @"the new one chosen");
    after = editor.currentText;
    XCTAssertTrue([after hasPrefix:text]);
    [self assertUndoOf:@"Add Block" in:editor before:text after:after];
}

- (void)testASiegeTeamsGroupsAreItsSections {
    UDExtDataEditorViewController *editor = [self open:UDTeamPath];
    if (editor == nil) return;
    XCTAssertNotNil(editor.source.siege);
    NSArray<NSString *> *messages = [editor.source.problems valueForKey:@"message"];
    XCTAssertEqualObjects(messages, @[ @"there is no siege class named 'UD Nobody' in ext_data/Siege/Classes" ], @"the project's classes looked in");

    NSTableView *sections = editor.sectionsTable, *rows = editor.rowsTable;
    XCTAssertEqual(sections.numberOfRows, 2);
    [self choose:1 of:sections];
    XCTAssertEqual(rows.numberOfRows, 2);
    [self choose:1 of:rows];
    XCTAssertEqualObjects(editor.shownNames, @[ @"UD Scout" ]);
    [self choose:0 of:editor.namesTable];
    [editor useName:nil];
    NSString *text = UDTestTeam;
    NSString *after = [text stringByReplacingOccurrencesOfString:@"\"UD Nobody\"" withString:@"\"UD Scout\""];
    XCTAssertEqualObjects(editor.currentText, after);
    XCTAssertEqual(editor.source.problems.count, 0u, @"the class there is");
    [self assertUndoOf:@"Value of class2" in:editor before:text after:after];

    // a key no group of its kind takes
    NSString *problem = nil;
    XCTAssertFalse([editor addKeyNamed:@"ud_nothing" problem:&problem]);
    XCTAssertNotNil(problem);

    // the groups are the game's to ask for
    [editor removeBlock:nil];
    [editor addBlock:nil];
    XCTAssertEqualObjects(editor.currentText, after);
}

@end
