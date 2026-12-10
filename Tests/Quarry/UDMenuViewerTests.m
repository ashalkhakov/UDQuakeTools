/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuViewerTests.m — a Team Arena menu file's tab, opened through the
 * extension in a Quake 3 project of the test's own files: its menus run
 * (the first opened, its onOpen run), drawn, clicked; another chosen; its
 * edited source run when the viewer comes back, its errors in Issues. In
 * Design: an item dragged, its rect written in the text and nothing else,
 * one Undo; its keywords in the inspector, a value set, a bad one refused,
 * one added and taken out; items added (New Item, Paste), copied, cut and
 * deleted, each one Undo; Tab going from item to item; the game's cursor
 * drawn while the menus run, not while designed.
 */

#import "UDQuarryTestCase.h"
#import "UQProject.h"
#import "UQEditorHost.h"
#import "UDBaseDocument.h"
#import "UDMenuEditorViewController.h"
#import "UDMenuPlayer.h"
#import "UDMenuView.h"
#import "UDMenuDisplay.h"
#import "UDMenuScripting.h"
#import "UDSoftwareRenderer.h"
#import "UDMenuDefs.h"
#import "UDMenuCanvas.h"
#import "UDOverlay.h"
#import <objc/runtime.h>
#import "UDMenuEditing.h"
#import <UDCodeKit/UDDiagnosticStore.h>

// An original menu list, and its menu file: the cursor's shader; a panel,
// and a button whose action sets a cvar, in a menu whose onOpen sets one; a
// second menu.
static NSString *const UDViewerMenuList =
    @"{\n"
     "\tloadMenu { \"ui/udtest.menu\" }\n"
     "}\n";

static NSString *const UDViewerMenuFile =
    @"{\n"
     "\tassetGlobalDef {\n"
     "\t\tcursor \"ui/udcursor\"\n"
     "\t}\n"
     "\tmenuDef {\n"
     "\t\tname \"udtest\"\n"
     "\t\tfullscreen 1\n"
     "\t\trect 0 0 640 480\n"
     "\t\tonOpen { setcvar ud_opened 1 }\n"
     "\t\titemDef {\n"
     "\t\t\tname panel\n"
     "\t\t\tstyle 1\n"
     "\t\t\trect 40 40 300 200\n"
     "\t\t\tbackcolor .2 .3 .5 1\n"
     "\t\t\tvisible 1\n"
     "\t\t\tdecoration\n"
     "\t\t}\n"
     "\t\titemDef {\n"
     "\t\t\tname go\n"
     "\t\t\ttype 1\n"
     "\t\t\tstyle 1\n"
     "\t\t\trect 400 300 160 60\n"
     "\t\t\tbackcolor .8 .2 .2 1\n"
     "\t\t\tvisible 1\n"
     "\t\t\taction { setcvar ud_clicked 1 }\n"
     "\t\t}\n"
     "\t}\n"
     "\tmenuDef {\n"
     "\t\tname \"udother\"\n"
     "\t\trect 100 100 200 100\n"
     "\t\tonOpen { setcvar ud_other 1 }\n"
     "\t}\n"
     "}\n";

@interface UDMenuViewerTests : UDQuarryTestCase
@property (nonatomic, copy) NSString *basePath;
@end

@implementation UDMenuViewerTests

- (UQTestWindow *)openFixture {
    self.basePath = [self.scratchDirectory stringByAppendingPathComponent:@"install-quake3"];
    NSDictionary *files = @{ @"baseq3/ui/menus.txt": UDViewerMenuList, @"baseq3/ui/udtest.menu": UDViewerMenuFile };
    for (NSString *path in files) {
        NSString *full = [self.basePath stringByAppendingPathComponent:path];
        [[NSFileManager defaultManager] createDirectoryAtPath:full.stringByDeletingLastPathComponent
                                  withIntermediateDirectories:YES attributes:nil error:NULL];
        XCTAssertTrue([files[path] writeToFile:full atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    }
    UQTestWindow *controller = [self openWorkspaceWithSettings:@{
        @"game": @"quake3", @"fs_basepath": self.basePath, @"fs_savepath": self.basePath, @"fs_homepath": self.basePath,
        @"fs_cdpath": @"", @"fs_game": @"", @"fs_caseSensitiveOS": @YES}];
    [controller.window orderFront:nil];   // NSTabView sizes its views only in a window that is shown
    return controller;
}

- (UDMenuEditorViewController *)openMenuIn:(UQTestWindow *)controller {
    [controller showURL:[UQProject URLOfGamePath:@"ui/udtest.menu"]];
    UDBaseEditorViewController *editor = controller.selectedEditor;
    XCTAssertTrue([editor isKindOfClass:[UDMenuEditorViewController class]], @"a menu file opens in the menu viewer, not %@", editor);
    return [editor isKindOfClass:[UDMenuEditorViewController class]] ? (UDMenuEditorViewController *)editor : nil;
}

/// A mouse event at @a screenPoint (the menus' 640 × 480) of @a view, sent to it.
- (void)mouse:(NSEventType)type at:(NSPoint)screenPoint in:(UDMenuView *)view {
    NSRect rect = view.screenRect;
    NSPoint point = NSMakePoint(NSMinX(rect) + screenPoint.x * view.scale, NSMinY(rect) + screenPoint.y * view.scale);
    NSPoint location = [view convertPoint:point toView:nil];
    NSEvent *event = [NSEvent mouseEventWithType:type location:location modifierFlags:0 timestamp:0
                                    windowNumber:view.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
    if (type == NSEventTypeLeftMouseDown) [view mouseDown:event];
    else if (type == NSEventTypeLeftMouseUp) [view mouseUp:event];
    else if (type == NSEventTypeLeftMouseDragged) [view mouseDragged:event];
    else [view mouseMoved:event];
}

- (void)testAMenuFileOpensRunning {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    UDMenuPlayer *player = editor.player;
    XCTAssertEqualObjects(player.listFile, @"ui/menus.txt", @"loaded with the list it is in");
    XCTAssertEqualObjects(player.menuNames, (@[@"udtest", @"udother"]));
    XCTAssertEqualObjects(player.openMenuName, @"udtest", @"its first menu open");
    XCTAssertEqualObjects([player.display cvarString:@"ud_opened"], @"1", @"its onOpen run");
    XCTAssertEqual(player.diagnostics.count, 0u, @"%@", player.diagnostics);
    XCTAssertGreaterThan(player.triangles.count, 0u, @"a frame drawn");
    XCTAssertTrue(editor.menuView.drawsWithGL || player.frame != nil, @"with GL, or in software");
    XCTAssertEqualObjects([editor.menuPopUp.itemArray valueForKey:@"title"], (@[@"udtest", @"udother"]));
    XCTAssertEqualObjects(editor.menuPopUp.titleOfSelectedItem, @"udtest");
    XCTAssertTrue([editor.statusField.stringValue hasPrefix:@"ui/menus.txt"], @"%@", editor.statusField.stringValue);
    XCTAssertFalse(editor.showsSource, @"it opens running, not as its text");
    XCTAssertFalse(editor.editorDocument.isDocumentEdited, @"opening it is no edit");
}

- (void)testTheClockRunsAndStops {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    int start = editor.player.time;
    XCTAssertTrue([self spinUntil:^BOOL { return editor.player.time > start + 100; } timeout:10], @"time goes on");
    [editor togglePlaying:editor.playButton];
    XCTAssertEqualObjects(editor.playButton.title, @"Run");
    int stopped = editor.player.time;
    [self spinUntil:^BOOL { return NO; } timeout:0.3];
    XCTAssertEqual(editor.player.time, stopped, @"stopped");
    [editor restart:nil];
    XCTAssertLessThan(editor.player.time, stopped, @"from its start again");
}

- (void)testAClickRunsTheItemsAction {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    UDMenuView *view = editor.menuView;
    NSPoint button = NSMakePoint(480, 330);
    [self mouse:NSEventTypeMouseMoved at:button in:view];
    UDMenu *menu = [editor.player.display menuNamed:@"udtest"];
    XCTAssertEqual(menu.focusedItem, [menu itemNamed:@"go"], @"the mouse over it gives it the focus");
    [self mouse:NSEventTypeLeftMouseDown at:button in:view];
    [self mouse:NSEventTypeLeftMouseUp at:button in:view];
    XCTAssertEqualObjects([editor.player.display cvarString:@"ud_clicked"], @"1", @"its action run");
}

- (void)testChoosingAMenuOpensIt {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    [editor.menuPopUp selectItemWithTitle:@"udother"];
    [NSApp sendAction:editor.menuPopUp.action to:editor.menuPopUp.target from:editor.menuPopUp];
    XCTAssertEqualObjects(editor.player.openMenuName, @"udother");
    XCTAssertEqualObjects(editor.player.display.focusedMenu.fileName, @"ui/udtest.menu");
    XCTAssertEqualObjects([editor.player.display cvarString:@"ud_other"], @"1");
    XCTAssertFalse([editor.player.display menuNamed:@"udtest"]->flags & WINDOW_VISIBLE, @"the other closed");
}

- (void)testAnEditedSourceRunsWhenTheViewerComesBack {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    editor.showsSource = YES;
    XCTAssertTrue([editor.viewerView isHidden], @"the source is shown instead");
    [self typeText:[UDViewerMenuFile stringByReplacingOccurrencesOfString:@"setcvar ud_opened 1" withString:@"setcvar ud_opened 2"]
      intoTextView:editor.editorTextView];
    [self finishEvent];
    editor.showsSource = NO;
    XCTAssertFalse([editor.viewerView isHidden]);
    XCTAssertEqualObjects([editor.player.display cvarString:@"ud_opened"], @"2", @"the edited text runs");
    XCTAssertEqual([editor.player.display menusOfFile:@"ui/udtest.menu"].count, 2u, @"its menus in place of the file's");
    XCTAssertTrue(editor.editorDocument.isDocumentEdited, @"and the tab has an unsaved edit");
}

- (void)testABrokenSourceIsAnIssue {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    editor.showsSource = YES;
    [self typeText:@"{\n\tmenuDef {\n\t\tname \"udtest\"\n\t\titemDef {\n\t\t\tudnosuchkeyword 1\n\t\t}\n\t}\n}\n"
      intoTextView:editor.editorTextView];
    [self finishEvent];
    editor.showsSource = NO;
    NSArray<UDDiagnosticItem *> *issues = editor.diagnosticStore.allDiagnostics;
    XCTAssertGreaterThan(issues.count, 0u, @"the parser's error should be in Issues");
    XCTAssertEqual(issues.firstObject.line, 5, @"at its line");
}

#pragma mark - Design

- (UDMenuItem *)item:(NSString *)name of:(UDMenuEditorViewController *)editor {
    return [[editor.player.display menuNamed:@"udtest"] itemNamed:name];
}

/// The Keywords pane's row of @a keyword, -1 for none.
- (NSInteger)rowOf:(NSString *)keyword in:(UDMenuEditorViewController *)editor {
    NSTableView *table = editor.keywordsTable;
    NSTableColumn *column = [table tableColumnWithIdentifier:@"keyword"];
    for (NSInteger row = 0; row < [editor numberOfRowsInTableView:table]; row++) {
        if ([[editor tableView:table objectValueForTableColumn:column row:row] isEqual:keyword]) return row;
    }
    return -1;
}

/// The Keywords pane's value of @a keyword typed as @a value.
- (void)setValue:(NSString *)value of:(NSString *)keyword in:(UDMenuEditorViewController *)editor {
    NSInteger row = [self rowOf:keyword in:editor];
    XCTAssertGreaterThanOrEqual(row, 0, @"a row for %@", keyword);
    NSTableView *table = editor.keywordsTable;
    [editor tableView:table setObjectValue:value forTableColumn:[table tableColumnWithIdentifier:@"value"] row:row];
}

- (void)testTheDesignsViewsAreConnected {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    XCTAssertNotNil(editor.modeControl);
    XCTAssertEqual(editor.modeControl.segmentCount, 2);
    XCTAssertTrue(sel_isEqual(editor.modeControl.action, @selector(changeMode:)));
    for (NSTextField *field in @[ editor.layoutXField, editor.layoutYField, editor.layoutWField, editor.layoutHField ]) {
        XCTAssertTrue(sel_isEqual(field.action, @selector(layoutChanged:)));
        XCTAssertEqual(field.target, editor);
    }
    XCTAssertNotNil(editor.layoutPlaceholder);
    XCTAssertEqual(editor.keywordsTable.dataSource, (id)editor);
    XCTAssertEqual(editor.keywordsTable.delegate, (id)editor);
    XCTAssertNotNil([editor.keywordsTable tableColumnWithIdentifier:@"value"]);
    XCTAssertTrue(sel_isEqual(editor.addKeywordPopUp.action, @selector(addKeyword:)));
    XCTAssertTrue(sel_isEqual(editor.removeKeywordButton.action, @selector(removeKeyword:)));
    XCTAssertNotNil(editor.keywordsProblemField);
    XCTAssertEqualObjects([editor.inspectorPanes valueForKey:@"title"], (@[@"Layout", @"Keywords"]));
}

- (void)testDesignStopsTheClockAndRunGoesOn {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    [editor.modeControl setSelectedSegment:1];
    [editor changeMode:editor.modeControl];
    XCTAssertTrue(editor.designing);
    XCTAssertFalse(editor.player.playing, @"the clock stopped");
    XCTAssertEqual(editor.menuView.canvas, editor.canvas);
    XCTAssertEqual((id)editor.canvas.menu, (id)[editor.player.display menuNamed:@"udtest"], @"the open menu designed");
    [self mouse:NSEventTypeLeftMouseDown at:NSMakePoint(480, 330) in:editor.menuView];
    [self mouse:NSEventTypeLeftMouseUp at:NSMakePoint(480, 330) in:editor.menuView];
    XCTAssertEqualObjects([editor.player.display cvarString:@"ud_clicked"], @"", @"a click selects; it runs nothing");
    XCTAssertEqualObjects(editor.canvas.selection, (@[[self item:@"go" of:editor]]));
    XCTAssertNotNil(editor.menuView.overlay, @"the selection drawn over it");
    XCTAssertGreaterThan(editor.menuView.overlay.lineVertexCount, 0u);
    XCTAssertEqualObjects(editor.layoutXField.stringValue, @"400");
    XCTAssertEqualObjects(editor.layoutWField.stringValue, @"160");

    editor.designing = NO;
    XCTAssertTrue(editor.player.playing, @"running again");
    XCTAssertNil(editor.menuView.canvas);
    XCTAssertEqual(editor.canvas.selection.count, 0u);
}

- (void)testADraggedItemsRectIsWrittenAndUndone {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    editor.designing = YES;
    UDMenuView *view = editor.menuView;
    // (half points: whole ones a round trip through the view's may floor to less)
    [self mouse:NSEventTypeLeftMouseDown at:NSMakePoint(480.5f, 330.5f) in:view];
    [self mouse:NSEventTypeLeftMouseDragged at:NSMakePoint(485.5f, 332.5f) in:view];
    [self mouse:NSEventTypeLeftMouseDragged at:NSMakePoint(490.5f, 335.5f) in:view];
    [self mouse:NSEventTypeLeftMouseUp at:NSMakePoint(490.5f, 335.5f) in:view];
    [self finishEvent];

    UDMenuItem *go = [self item:@"go" of:editor];
    XCTAssertEqual(go->rectClient.x, 410.0f);
    XCTAssertEqual(go->rectClient.y, 305.0f);
    NSString *moved = [UDViewerMenuFile stringByReplacingOccurrencesOfString:@"rect 400 300 160 60" withString:@"rect 410 305 160 60"];
    XCTAssertEqualObjects(editor.currentText, moved, @"its rect's tokens alone changed");
    XCTAssertTrue(editor.editorDocument.isDocumentEdited);
    NSUndoManager *undoManager = editor.document.undoManager;
    XCTAssertEqualObjects(undoManager.undoActionName, @"Move");

    [undoManager undo];
    XCTAssertEqualObjects(editor.currentText, UDViewerMenuFile);
    XCTAssertEqual([self item:@"go" of:editor]->rectClient.x, 400.0f, @"back where it was");
    [undoManager redo];
    XCTAssertEqualObjects(editor.currentText, moved);
    XCTAssertEqual([self item:@"go" of:editor]->rectClient.x, 410.0f);

    // a handle: the bottom right one sizes it
    [self mouse:NSEventTypeLeftMouseDown at:NSMakePoint(571.5f, 366.5f) in:view];
    XCTAssertEqual(editor.canvas.dragType, HT_SIZE_BOTTOMRIGHT);
    [self mouse:NSEventTypeLeftMouseDragged at:NSMakePoint(591.5f, 376.5f) in:view];
    [self mouse:NSEventTypeLeftMouseUp at:NSMakePoint(591.5f, 376.5f) in:view];
    [self finishEvent];
    XCTAssertTrue([editor.currentText containsString:@"rect 410 305 180 70\n"], @"%@", editor.currentText);
    XCTAssertEqualObjects(undoManager.undoActionName, @"Size");

    // the source, when shown, is the text as designed: nothing to read again
    editor.showsSource = YES;
    editor.showsSource = NO;
    XCTAssertEqual([self item:@"go" of:editor]->rectClient.w, 180.0f);
}

- (void)testTheKeywordsPaneSetsAValueAndRefusesABadOne {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    editor.designing = YES;
    UDMenuItem *go = [self item:@"go" of:editor];
    [editor.canvas select:@[go]];
    XCTAssertGreaterThanOrEqual([self rowOf:@"backcolor" in:editor], 0);
    XCTAssertEqual([self rowOf:@"itemDef" in:editor], -1);
    NSTableColumn *value = [editor.keywordsTable tableColumnWithIdentifier:@"value"];
    XCTAssertEqualObjects([editor tableView:editor.keywordsTable objectValueForTableColumn:value row:[self rowOf:@"action" in:editor]],
                          @"{ setcvar ud_clicked 1 }");

    [self setValue:@"0 1 0 1" of:@"backcolor" in:editor];
    XCTAssertTrue([editor.currentText containsString:@"\t\t\tbackcolor 0 1 0 1\n\t\t\tvisible 1\n\t\t\taction"]);
    XCTAssertEqual(go->backColor[1], 1.0f);
    XCTAssertEqualObjects(editor.document.undoManager.undoActionName, @"backcolor");

    NSString *before = editor.currentText;
    [self setValue:@"1 2" of:@"rect" in:editor];
    XCTAssertEqualObjects(editor.currentText, before, @"a rect of two numbers does not read");
    XCTAssertGreaterThan(editor.keywordsProblemField.stringValue.length, 0u);
    XCTAssertEqual(go->rectClient.w, 160.0f);

    // Layout: its rect's fields
    editor.layoutXField.stringValue = @"20";
    [editor layoutChanged:editor.layoutXField];
    XCTAssertTrue([editor.currentText containsString:@"rect 20 300 160 60\n"]);
}

- (void)testAKeywordIsAddedAndTakenOut {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    editor.designing = YES;
    [editor.canvas select:@[[self item:@"go" of:editor]]];
    XCTAssertGreaterThan(editor.addKeywordPopUp.numberOfItems, 10, @"its table's keywords");
    [editor.addKeywordPopUp selectItemWithTitle:@"textscale"];
    [editor addKeyword:editor.addKeywordPopUp];
    XCTAssertGreaterThanOrEqual([self rowOf:@"textscale" in:editor], 0, @"a row to type its value in");
    XCTAssertEqualObjects(editor.currentText, UDViewerMenuFile, @"not written without a value");
    [self setValue:@"0.4" of:@"textscale" in:editor];
    [self finishEvent];
    XCTAssertTrue([editor.currentText containsString:@"\t\t\taction { setcvar ud_clicked 1 }\n\t\t\ttextscale 0.4\n\t\t}"],
                  @"%@", editor.currentText);
    XCTAssertEqualWithAccuracy([self item:@"go" of:editor]->textscale, 0.4f, 0.0001f);

    NSInteger row = [self rowOf:@"textscale" in:editor];
    [editor.keywordsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    [editor removeKeyword:editor.removeKeywordButton];
    [self finishEvent];
    XCTAssertEqualObjects(editor.currentText, UDViewerMenuFile, @"its line gone");
    UDMenuItem *go = [self item:@"go" of:editor];
    XCTAssertEqualWithAccuracy(go->textscale, 0.55f, 0.0001f, @"Item_Init's again");
    XCTAssertEqualObjects(editor.canvas.selection, (@[go]), @"the item read again still selected");

    [editor.document.undoManager undo];
    XCTAssertTrue([editor.currentText containsString:@"textscale 0.4\n"]);
    XCTAssertEqualWithAccuracy([self item:@"go" of:editor]->textscale, 0.4f, 0.0001f);
}

#pragma mark - Items

/// The editor of the fixture, designing, its own pasteboard.
- (UDMenuEditorViewController *)designIn:(UQTestWindow *)controller {
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    editor.pasteboard = [NSPasteboard pasteboardWithUniqueName];
    editor.designing = YES;
    return editor;
}

- (NSArray<NSString *> *)itemNamesOf:(UDMenuEditorViewController *)editor {
    NSMutableArray *names = [NSMutableArray array];
    for (UDMenuItem *item in [editor.player.display menuNamed:@"udtest"].items) {
        [names addObject:item->name ?: @""];
    }
    return names;
}

- (void)testTheItemCommandsAreConnected {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    XCTAssertEqual(editor.menuView.designTarget, editor);
    NSMenu *menu = editor.designMenu;
    XCTAssertNotNil(menu);
    XCTAssertEqual(editor.menuView.designMenu, menu);
    NSArray<NSString *> *actions = @[ @"newItem:", @"", @"cutItems:", @"copyItems:", @"pasteItems:", @"deleteItems:" ];
    XCTAssertEqual(menu.numberOfItems, (NSInteger)actions.count);
    for (NSInteger i = 0; i < menu.numberOfItems && i < (NSInteger)actions.count; i++) {
        NSMenuItem *item = [menu itemAtIndex:i];
        if (item.isSeparatorItem) continue;
        XCTAssertTrue(sel_isEqual(item.action, NSSelectorFromString(actions[(NSUInteger)i])), @"%@", item.title);
        XCTAssertEqual(item.target, editor, @"%@", item.title);
    }
    // the view shows it while designing, and nothing it has is done running
    XCTAssertFalse([editor validateDesignAction:@selector(newItem:)], @"not while running");
    editor.designing = YES;
    NSEvent *event = [NSEvent mouseEventWithType:NSEventTypeRightMouseDown location:NSZeroPoint modifierFlags:0 timestamp:0
                                    windowNumber:editor.menuView.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
    XCTAssertEqual([editor.menuView menuForEvent:event], menu);
    XCTAssertTrue([editor validateDesignAction:@selector(newItem:)]);
    XCTAssertFalse([editor validateDesignAction:@selector(copyItems:)], @"nothing selected");
}

- (void)testANewItemIsAddedAndUndone {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self designIn:controller];
    if (editor == nil) return;
    [editor newItem:nil];
    [self finishEvent];
    XCTAssertEqualObjects([self itemNamesOf:editor], (@[@"panel", @"go", @"item3"]));
    UDMenuItem *added = [self item:@"item3" of:editor];
    XCTAssertEqualObjects(editor.canvas.selection, (@[added]), @"the new item selected");
    XCTAssertEqual(added->rectClient.x, 20.0f, @"placed in its menu");
    NSString *expected = [UDViewerMenuFile stringByReplacingOccurrencesOfString:@"\t\t\taction { setcvar ud_clicked 1 }\n\t\t}\n"
        withString:@"\t\t\taction { setcvar ud_clicked 1 }\n\t\t}\n"
                   @"\t\titemDef {\n\t\t\tname item3\n\t\t\trect 20 20 120 30\n\t\t\tstyle 1\n"
                   @"\t\t\tbackcolor .3 .3 .3 1\n\t\t\tvisible 1\n\t\t}\n"];
    XCTAssertEqualObjects(editor.currentText, expected, @"its lines after the last item's, indented as they are");
    XCTAssertEqualObjects(editor.layoutWField.stringValue, @"120");

    // its keyword edited: it reads as an item of the text
    XCTAssertTrue([editor setKeyword:@"backcolor" value:@"1 0 0 1" ofWindow:added named:@"backcolor" problem:NULL]);
    [self finishEvent];
    XCTAssertTrue([editor.currentText containsString:@"\t\t\tbackcolor 1 0 0 1\n\t\t\tvisible 1\n\t\t}\n\t}\n"]);

    NSUndoManager *undoManager = editor.document.undoManager;
    [undoManager undo];
    [self finishEvent];
    XCTAssertEqualObjects(undoManager.undoActionName, @"New Item");
    [undoManager undo];
    [self finishEvent];
    XCTAssertEqualObjects(editor.currentText, UDViewerMenuFile);
    XCTAssertEqualObjects([self itemNamesOf:editor], (@[@"panel", @"go"]));
    [undoManager redo];
    [self finishEvent];
    XCTAssertEqualObjects(editor.currentText, expected);
    XCTAssertEqualObjects([self itemNamesOf:editor], (@[@"panel", @"go", @"item3"]));
}

- (void)testItemsAreCopiedPastedAndDeleted {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self designIn:controller];
    if (editor == nil) return;
    NSUndoManager *undoManager = editor.document.undoManager;
    NSString *goText = @"itemDef {\n\tname go\n\ttype 1\n\tstyle 1\n\trect 400 300 160 60\n\tbackcolor .8 .2 .2 1\n"
                       @"\tvisible 1\n\taction { setcvar ud_clicked 1 }\n}";

    [editor.canvas select:@[[self item:@"go" of:editor]]];
    XCTAssertTrue([editor validateDesignAction:@selector(copyItems:)]);
    [editor copyItems:nil];
    [self finishEvent];
    XCTAssertEqualObjects([editor.pasteboard stringForType:NSPasteboardTypeString], goText, @"its text, not indented");
    XCTAssertTrue([editor validateDesignAction:@selector(pasteItems:)]);
    [editor pasteItems:nil];
    [self finishEvent];
    XCTAssertEqualObjects([self itemNamesOf:editor], (@[@"panel", @"go", @"go"]));
    UDMenuItem *pasted = [editor.player.display menuNamed:@"udtest"].items[2];
    XCTAssertEqualObjects(editor.canvas.selection, (@[pasted]));
    XCTAssertEqual(pasted->rectClient.x, 400.0f);
    XCTAssertEqualObjects(undoManager.undoActionName, @"Paste");
    [undoManager undo];
    [self finishEvent];
    XCTAssertEqualObjects(editor.currentText, UDViewerMenuFile);

    // two deleted, one Undo; the second's lines back in order
    [editor.canvas select:@[[self item:@"go" of:editor], [self item:@"panel" of:editor]]];
    [editor deleteItems:nil];
    [self finishEvent];
    XCTAssertEqualObjects([self itemNamesOf:editor], (@[]));
    XCTAssertEqual(editor.canvas.selection.count, 0u);
    XCTAssertFalse([editor.currentText containsString:@"itemDef"], @"%@", editor.currentText);
    XCTAssertTrue([editor.currentText containsString:@"\t\tonOpen { setcvar ud_opened 1 }\n\t}\n"], @"%@", editor.currentText);
    XCTAssertEqualObjects(undoManager.undoActionName, @"Delete");
    [undoManager undo];
    [self finishEvent];
    XCTAssertEqualObjects(editor.currentText, UDViewerMenuFile);
    XCTAssertEqualObjects([self itemNamesOf:editor], (@[@"panel", @"go"]));
    XCTAssertEqual([self item:@"go" of:editor]->rectClient.x, 400.0f);
    [undoManager redo];
    [self finishEvent];
    XCTAssertEqualObjects([self itemNamesOf:editor], (@[]));
    [undoManager undo];
    [self finishEvent];

    // cut: on the pasteboard, gone; pasted back after the last
    [editor.canvas select:@[[self item:@"panel" of:editor]]];
    [editor cutItems:nil];
    [self finishEvent];
    XCTAssertEqualObjects([self itemNamesOf:editor], (@[@"go"]));
    XCTAssertTrue([[editor.pasteboard stringForType:NSPasteboardTypeString] hasPrefix:@"itemDef {\n\tname panel\n"]);
    XCTAssertEqualObjects(undoManager.undoActionName, @"Cut");
    [editor pasteItems:nil];
    [self finishEvent];
    XCTAssertEqualObjects([self itemNamesOf:editor], (@[@"go", @"panel"]));
    XCTAssertTrue([editor.currentText hasSuffix:@"\t\t\tdecoration\n\t\t}\n\t}\n\tmenuDef {\n\t\tname \"udother\"\n"
                   @"\t\trect 100 100 200 100\n\t\tonOpen { setcvar ud_other 1 }\n\t}\n}\n"], @"%@", editor.currentText);

    // what does not read as items is not pasted
    [editor.pasteboard declareTypes:@[NSPasteboardTypeString] owner:nil];
    [editor.pasteboard setString:@"menuDef { name x }" forType:NSPasteboardTypeString];
    NSString *before = editor.currentText;
    [editor pasteItems:nil];
    [self finishEvent];
    XCTAssertEqualObjects(editor.currentText, before);
}

/// A key event of @a characters (and @a flags) sent to @a view.
- (void)key:(NSString *)characters flags:(NSEventModifierFlags)flags in:(UDMenuView *)view {
    NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:flags timestamp:0
                                  windowNumber:view.window.windowNumber context:nil characters:characters
                   charactersIgnoringModifiers:characters isARepeat:NO keyCode:0];
    [view keyDown:event];
}

- (void)testTabGoesFromItemToItem {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self designIn:controller];
    if (editor == nil) return;
    UDMenuView *view = editor.menuView;
    UDMenuItem *panel = [self item:@"panel" of:editor], *go = [self item:@"go" of:editor];
    [self key:@"\t" flags:0 in:view];
    XCTAssertEqualObjects(editor.canvas.selection, (@[panel]), @"none selected: the first");
    [self key:@"\t" flags:0 in:view];
    XCTAssertEqualObjects(editor.canvas.selection, (@[go]));
    XCTAssertEqualObjects(editor.layoutXField.stringValue, @"400", @"the inspector follows");
    [self key:@"\t" flags:0 in:view];
    XCTAssertEqualObjects(editor.canvas.selection, (@[panel]), @"round again");
    [self key:@"\x19" flags:NSEventModifierFlagShift in:view];
    XCTAssertEqualObjects(editor.canvas.selection, (@[go]), @"Shift-Tab: back");

    // Delete: the selected one out
    [self key:[NSString stringWithFormat:@"%C", (unichar)NSDeleteCharacter] flags:0 in:view];
    XCTAssertEqualObjects([self itemNamesOf:editor], (@[@"panel"]));
}

- (void)testTheGamesCursorIsDrawnWhileTheMenusRun {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    UDMenuPlayer *player = editor.player;
    XCTAssertTrue(player.drawsCursor);
    [player renderFrameAt:player.time];
    NSUInteger withCursor = player.triangles.count;
    player.drawsCursor = NO;
    [player renderFrameAt:player.time];
    XCTAssertEqual(player.triangles.count + 2, withCursor, @"its quad");
    player.drawsCursor = YES;

    editor.designing = YES;
    XCTAssertFalse(player.drawsCursor, @"designing, the system's");
    editor.designing = NO;
    XCTAssertTrue(player.drawsCursor);
}

@end
