/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuViewerTests.m — a Team Arena menu file's tab, opened through the
 * extension in a Quake 3 project of the test's own files: its menus run
 * (the first opened, its onOpen run), drawn, clicked; another chosen; its
 * edited source run when the viewer comes back, its errors in Issues. In
 * Design: an item dragged, its rect written in the text and nothing else,
 * one Undo; its keywords in the inspector's typed rows, those of its
 * game and type shown, each kind of value written, a bad one refused,
 * the chosen items edited together; the outline's menus and items, any
 * of them chosen there; items added (New Item, Paste), copied, cut and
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
#import "UDInspectorViews.h"
#import "UDReferencePicker.h"
#import "UDMenuScriptsController.h"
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

/// The row of @a keyword in @a column, nil for none.
- (UDInspectorRowView *)row:(NSString *)keyword in:(UDInspectorColumnView *)column {
    for (UDInspectorRowView *row in [column ud_viewsOfClass:[UDInspectorRowView class]]) {
        if (row.keyName.length && [row.keyName caseInsensitiveCompare:keyword] == NSOrderedSame) return row;
    }
    return nil;
}

/// The row's field of @a part.
- (UDInspectorValueField *)field:(NSInteger)part of:(UDInspectorRowView *)row {
    for (UDInspectorValueField *field in [row ud_viewsOfClass:[UDInspectorValueField class]]) {
        if (field.part == part) return field;
    }
    return nil;
}

/// The row's field of @a part typed as @a value, ended.
- (void)type:(NSString *)value part:(NSInteger)part of:(NSString *)keyword in:(UDInspectorColumnView *)column
      editor:(UDMenuEditorViewController *)editor {
    UDInspectorRowView *row = [self row:keyword in:column];
    XCTAssertNotNil(row, @"a row for %@", keyword);
    UDInspectorValueField *field = [self field:part of:row];
    field.stringValue = value;
    [editor changeValue:field];
}

/// Whether @a row is shown: it and its group.
- (BOOL)shows:(UDInspectorRowView *)row {
    return row != nil && !row.isHidden && !row.group.isHidden;
}

- (void)testTheDesignsViewsAreConnected {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    XCTAssertNotNil(editor.modeControl);
    XCTAssertEqual(editor.modeControl.segmentCount, 2);
    XCTAssertTrue(sel_isEqual(editor.modeControl.action, @selector(changeMode:)));
    XCTAssertEqualObjects([editor.inspectorPanes valueForKey:@"title"], (@[@"Menu", @"Item", @"Scripts"]));
    XCTAssertEqualObjects([editor.navigatorPanes valueForKey:@"title"], (@[@"Menus"]));
    XCTAssertEqual(editor.menusOutline.dataSource, (id)editor);
    XCTAssertEqual(editor.menusOutline.delegate, (id)editor);
    XCTAssertNotNil([editor.menusOutline tableColumnWithIdentifier:@"name"]);
    XCTAssertNotNil([editor.menusOutline tableColumnWithIdentifier:@"type"]);
    for (id outlet in @[ editor.menuScroll, editor.menuColumn, editor.menuTitleField, editor.menuSummaryField, editor.noMenuField,
                         editor.menuProblemField, editor.itemScroll, editor.itemColumn, editor.itemTitleField, editor.itemSummaryField,
                         editor.noItemField, editor.itemProblemField, editor.itemTypePopUp ]) {
        XCTAssertNotNil(outlet);
    }

    // each row a keyword of the games' tables, its controls sending to the editor
    NSMutableSet<NSString *> *known = [NSMutableSet set];
    for (UDMenuDialect *dialect in @[ [UDMenuDialect teamArena], [UDMenuDialect wolfSinglePlayer], [UDMenuDialect wolfMultiplayer],
                                      [UDMenuDialect jediAcademyMultiplayer], [UDMenuDialect jediAcademySinglePlayer] ]) {
        for (NSString *keyword in dialect.itemKeywords) [known addObject:keyword.lowercaseString];
        for (NSString *keyword in dialect.menuKeywords) [known addObject:keyword.lowercaseString];
    }
    NSSet *kinds = [NSSet setWithArray:@[ @"text", @"raw", @"numbers", @"color", @"presence", @"bool", @"choice", @"condition", @"choices" ]];
    NSUInteger rows = 0;
    for (UDInspectorColumnView *column in @[ editor.menuColumn, editor.itemColumn ]) {
        for (UDInspectorRowView *row in [column ud_viewsOfClass:[UDInspectorRowView class]]) {
            if (row.keyName.length == 0) continue;
            rows++;
            XCTAssertTrue([known containsObject:row.keyName.lowercaseString], @"%@ is a keyword", row.keyName);
            XCTAssertTrue([kinds containsObject:row.valueKind], @"%@: %@", row.keyName, row.valueKind);
        }
        for (UDInspectorValueField *field in [column ud_viewsOfClass:[UDInspectorValueField class]]) {
            XCTAssertTrue(sel_isEqual(field.action, @selector(changeValue:)));
            XCTAssertEqual(field.target, editor);
        }
        for (UDInspectorColorWell *well in [column ud_viewsOfClass:[UDInspectorColorWell class]]) {
            XCTAssertTrue(sel_isEqual(well.action, @selector(setColorOfWell:)));
            XCTAssertEqual(well.target, editor);
        }
        for (UDInspectorFlagButton *button in [column ud_viewsOfClass:[UDInspectorFlagButton class]]) {
            XCTAssertTrue(sel_isEqual(button.action, @selector(changeFlag:)));
            XCTAssertEqual(button.target, editor);
        }
        for (UDInspectorPopUpButton *popUp in [column ud_viewsOfClass:[UDInspectorPopUpButton class]]) {
            XCTAssertTrue(sel_isEqual(popUp.action, @selector(chooseValue:)));
            XCTAssertEqual(popUp.target, editor);
        }
    }
    XCTAssertGreaterThan(rows, 100u, @"the menus' and the items' keywords");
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
    UDInspectorRowView *rect = [self row:@"rect" in:editor.itemColumn];
    XCTAssertEqualObjects([self field:0 of:rect].stringValue, @"400");
    XCTAssertEqualObjects([self field:2 of:rect].stringValue, @"160");
    XCTAssertEqual([editor.menusOutline itemAtRow:editor.menusOutline.selectedRow], [self item:@"go" of:editor],
                   @"its row chosen in the outline");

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

- (void)testTheItemPaneShowsItsTypesKeywords {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    editor.designing = YES;
    XCTAssertFalse(editor.noItemField.isHidden, @"no item chosen");
    [editor.canvas select:@[[self item:@"go" of:editor]]];
    [editor canvasSelectionDidChange:editor.canvas];
    XCTAssertTrue(editor.noItemField.isHidden);
    XCTAssertEqualObjects(editor.itemTitleField.stringValue, @"Button “go”");
    UDInspectorColumnView *column = editor.itemColumn;
    XCTAssertEqualObjects([self field:0 of:[self row:@"name" in:column]].stringValue, @"go", @"its quotes, where it had any, off");
    XCTAssertNil([self row:@"action" in:column], @"its scripts in the Scripts pane");
    XCTAssertEqual(editor.itemTypePopUp.selectedItem.tag, ITEM_TYPE_BUTTON);
    XCTAssertEqualObjects(editor.itemTypePopUp.selectedItem.title, @"BUTTON");
    UDInspectorPopUpButton *style = [([self row:@"style" in:column]) ud_viewsOfClass:[UDInspectorPopUpButton class]].firstObject;
    XCTAssertEqualObjects([style wordOfItem:style.selectedItem], @"WINDOW_STYLE_FILLED", @"1, its number");
    XCTAssertEqualObjects(style.selectedItem.title, @"FILLED", @"what they all start with left out");
    UDInspectorFlagButton *visible = [([self row:@"visible" in:column]) ud_viewsOfClass:[UDInspectorFlagButton class]].firstObject;
    XCTAssertEqual(visible.state, NSControlStateValueOn);
    UDInspectorColorWell *back = [([self row:@"backcolor" in:column]) ud_viewsOfClass:[UDInspectorColorWell class]].firstObject;
    XCTAssertEqualWithAccuracy(back.color.redComponent, 0.8, 0.001);

    // Team Arena's keywords; a button's groups, not a list's nor a model's
    XCTAssertTrue([self shows:[self row:@"textscale" in:column]]);
    XCTAssertFalse([self shows:[self row:@"text2" in:column]], @"Jedi Academy's");
    XCTAssertFalse([self shows:[self row:@"textfont" in:column]], @"RTCW's");
    XCTAssertFalse([self shows:[self row:@"elementheight" in:column]], @"a list's");
    XCTAssertFalse([self shows:[self row:@"asset_model" in:column]], @"a model's");

    // the menu's
    XCTAssertEqualObjects(editor.menuTitleField.stringValue, @"Menu “udtest”");
    UDInspectorFlagButton *fullscreen = [([self row:@"fullscreen" in:editor.menuColumn]) ud_viewsOfClass:[UDInspectorFlagButton class]].firstObject;
    XCTAssertEqual(fullscreen.state, NSControlStateValueOn);
    XCTAssertTrue([self shows:[self row:@"focuscolor" in:editor.menuColumn]]);
    XCTAssertFalse([self shows:[self row:@"descX" in:editor.menuColumn]], @"Jedi Academy's");
}

- (void)testTheItemPaneWritesEachKindOfValue {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    editor.designing = YES;
    UDMenuItem *go = [self item:@"go" of:editor];
    [editor.canvas select:@[go]];
    [editor canvasSelectionDidChange:editor.canvas];
    UDInspectorColumnView *column = editor.itemColumn;
    NSUndoManager *undoManager = editor.document.undoManager;

    // a number of the rect's
    [self type:@"20" part:0 of:@"rect" in:column editor:editor];
    XCTAssertTrue([editor.currentText containsString:@"rect 20 300 160 60\n"], @"%@", editor.currentText);
    XCTAssertEqualObjects(undoManager.undoActionName, @"rect");

    // a colour
    UDInspectorColorWell *back = [([self row:@"backcolor" in:column]) ud_viewsOfClass:[UDInspectorColorWell class]].firstObject;
    back.color = [NSColor colorWithCalibratedRed:0 green:1 blue:0 alpha:1];
    [editor setColorOfWell:back];
    XCTAssertTrue([editor.currentText containsString:@"\t\t\tbackcolor 0 1 0 1\n\t\t\tvisible 1\n"], @"%@", editor.currentText);
    XCTAssertEqual([self item:@"go" of:editor]->backColor[1], 1.0f);

    // a string, quoted
    [self type:@"Go On" part:0 of:@"text" in:column editor:editor];
    XCTAssertTrue([editor.currentText containsString:@"\t\t\ttext \"Go On\"\n\t\t}"], @"%@", editor.currentText);
    XCTAssertEqualObjects([self item:@"go" of:editor]->text, @"Go On");

    // a keyword of no value, put in and taken out
    UDInspectorFlagButton *decoration = [([self row:@"decoration" in:column]) ud_viewsOfClass:[UDInspectorFlagButton class]].firstObject;
    decoration.state = NSControlStateValueOn;
    [editor changeFlag:decoration];
    XCTAssertTrue([editor.currentText containsString:@"\t\t\ttext \"Go On\"\n\t\t\tdecoration\n\t\t}"], @"%@", editor.currentText);
    XCTAssertTrue([self item:@"go" of:editor]->flags & WINDOW_DECORATION);
    decoration.state = NSControlStateValueOff;
    [editor changeFlag:decoration];
    XCTAssertFalse([editor.currentText containsString:@"\t\t\ttext \"Go On\"\n\t\t\tdecoration"]);
    XCTAssertFalse([self item:@"go" of:editor]->flags & WINDOW_DECORATION);

    // a pop-up's word: its number, where the file defines no name for it
    UDInspectorPopUpButton *align = [([self row:@"textalign" in:column]) ud_viewsOfClass:[UDInspectorPopUpButton class]].firstObject;
    [align selectItemWithTitle:@"CENTER"];
    [editor chooseValue:align];
    XCTAssertTrue([editor.currentText containsString:@"\t\t\ttextalign 1\n"], @"%@", editor.currentText);
    XCTAssertEqual([self item:@"go" of:editor]->textalignment, ITEM_ALIGN_CENTER);

    // one that does not read: refused, why said
    NSString *before = editor.currentText;
    [self type:@"big" part:0 of:@"textscale" in:column editor:editor];
    XCTAssertEqualObjects(editor.currentText, before);
    XCTAssertGreaterThan(editor.itemProblemField.stringValue.length, 0u);

    // each one Undo
    [undoManager undo];     // the alignment
    [undoManager undo];     // decoration out
    [undoManager undo];     // decoration in
    [undoManager undo];     // the text
    [undoManager undo];     // the colour
    [undoManager undo];     // the rect
    XCTAssertEqualObjects(editor.currentText, UDViewerMenuFile);
}

- (void)testTheMenuPaneWritesTheOpenMenusKeywords {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    editor.designing = YES;
    UDInspectorFlagButton *fullscreen = [([self row:@"fullscreen" in:editor.menuColumn]) ud_viewsOfClass:[UDInspectorFlagButton class]].firstObject;
    fullscreen.state = NSControlStateValueOff;
    [editor changeFlag:fullscreen];
    XCTAssertTrue([editor.currentText containsString:@"\t\tfullscreen 0\n"], @"%@", editor.currentText);
    XCTAssertEqual([editor.player.display menuNamed:@"udtest"]->fullScreen, 0);
}

- (void)testChosenItemsAreEditedTogether {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    editor.designing = YES;
    UDMenuItem *panel = [self item:@"panel" of:editor], *go = [self item:@"go" of:editor];
    [editor.canvas select:@[panel, go]];
    [editor canvasSelectionDidChange:editor.canvas];
    XCTAssertTrue([editor.itemSummaryField.stringValue hasPrefix:@"2 items"]);
    // a rect's x: each moved by as much as the first
    [self type:@"50" part:0 of:@"rect" in:editor.itemColumn editor:editor];
    XCTAssertTrue([editor.currentText containsString:@"rect 50 40 300 200\n"], @"%@", editor.currentText);
    XCTAssertTrue([editor.currentText containsString:@"rect 410 300 160 60\n"], @"%@", editor.currentText);
    // another keyword: the same value for each
    [self type:@"0.4" part:0 of:@"textscale" in:editor.itemColumn editor:editor];
    XCTAssertEqualWithAccuracy([self item:@"panel" of:editor]->textscale, 0.4f, 0.0001f);
    XCTAssertEqualWithAccuracy([self item:@"go" of:editor]->textscale, 0.4f, 0.0001f);
    [editor.document.undoManager undo];
    [editor.document.undoManager undo];
    XCTAssertEqualObjects(editor.currentText, UDViewerMenuFile, @"each edit one Undo");
}

- (void)testTheOutlineListsTheMenusAndChoosesAnyWindow {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    NSOutlineView *outline = editor.menusOutline;
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSInteger row = 0; row < outline.numberOfRows; row++) {
        [names addObject:[editor outlineView:outline objectValueForTableColumn:[outline tableColumnWithIdentifier:@"name"]
                                      byItem:[outline itemAtRow:row]]];
    }
    XCTAssertEqualObjects(names, (@[@"udtest", @"panel", @"go", @"udother"]), @"its menus, their items in the order drawn");
    XCTAssertEqualObjects([editor outlineView:outline objectValueForTableColumn:[outline tableColumnWithIdentifier:@"type"]
                                       byItem:[outline itemAtRow:2]], @"button");

    // a row chosen in Run: Design, its window chosen
    UDMenuItem *panel = [self item:@"panel" of:editor];
    [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)[outline rowForItem:panel]] byExtendingSelection:NO];
    XCTAssertTrue(editor.designing);
    XCTAssertEqualObjects(editor.canvas.selection, (@[panel]), @"a decoration, never chosen with a click, chosen here");
    XCTAssertEqualObjects(editor.itemTitleField.stringValue, @"Text “panel”");

    // another menu's row: that menu opened
    UDMenu *other = [editor.player.display menuNamed:@"udother"];
    [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)[outline rowForItem:other]] byExtendingSelection:NO];
    XCTAssertEqualObjects(editor.player.openMenuName, @"udother");
    XCTAssertEqual((id)editor.canvas.menu, (id)other);
    XCTAssertEqualObjects(editor.canvas.selection, (@[other]));
    XCTAssertEqualObjects(editor.menuPopUp.titleOfSelectedItem, @"udother");

    // a row's name as its keyword makes it
    UDMenuItem *go = [self item:@"go" of:editor];
    [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)[outline rowForItem:go]] byExtendingSelection:NO];
    XCTAssertEqualObjects(editor.player.openMenuName, @"udtest");
    [self type:@"start" part:0 of:@"name" in:editor.itemColumn editor:editor];
    NSInteger row = outline.selectedRow;
    XCTAssertEqualObjects([editor outlineView:outline objectValueForTableColumn:[outline tableColumnWithIdentifier:@"name"]
                                       byItem:[outline itemAtRow:row]], @"start", @"still chosen, named anew");
}

- (NSArray<NSString *> *)menuNamesOf:(UDMenuEditorViewController *)editor {
    NSMutableArray *names = [NSMutableArray array];
    for (UDMenu *menu in [editor.player.display menusOfFile:@"ui/udtest.menu"]) [names addObject:menu.windowName ?: @""];
    return names;
}

- (void)testTheOutlinesButtonsAreConnected {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    NSPopUpButton *add = editor.addWindowPopUp;
    XCTAssertNotNil(add);
    XCTAssertTrue(add.pullsDown);
    XCTAssertTrue(sel_isEqual(add.action, @selector(addWindow:)));
    XCTAssertEqual(add.target, editor);
    XCTAssertEqualObjects([add itemAtIndex:1].title, @"Menu");
    XCTAssertEqual([add itemAtIndex:1].tag, -1);
    XCTAssertTrue([add itemAtIndex:2].isSeparatorItem);
    NSMutableArray<NSString *> *types = [NSMutableArray array];
    for (NSInteger i = 3; i < add.numberOfItems; i++) [types addObject:[add itemAtIndex:i].title];
    XCTAssertTrue([types containsObject:@"Button Item"], @"%@", types);
    XCTAssertTrue([types containsObject:@"Listbox Item"], @"%@", types);
    XCTAssertEqual([add itemWithTitle:@"Listbox Item"].tag, ITEM_TYPE_LISTBOX);
    XCTAssertTrue(sel_isEqual(editor.removeWindowButton.action, @selector(removeWindows:)));
    XCTAssertEqual(editor.removeWindowButton.target, editor);
    XCTAssertEqual(editor.removeWindowButton.superview, editor.menusOutline.enclosingScrollView.superview,
                   @"under the outline, in its pane");
    XCTAssertFalse([editor.removeWindowButton isEnabled], @"nothing chosen");
}

- (void)testAMenuIsAddedRemovedAndUndone {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    NSUndoManager *undoManager = editor.document.undoManager;
    [editor addWindow:[editor.addWindowPopUp itemAtIndex:1]];
    [self finishEvent];
    XCTAssertEqualObjects([self menuNamesOf:editor], (@[@"udtest", @"udother", @"menu3"]));
    UDMenu *added = [editor.player.display menuNamed:@"menu3"];
    XCTAssertTrue(editor.designing);
    XCTAssertEqual((id)editor.canvas.menu, (id)added, @"opened");
    XCTAssertEqualObjects(editor.player.openMenuName, @"menu3");
    XCTAssertEqualObjects(editor.menuPopUp.titleOfSelectedItem, @"menu3");
    XCTAssertEqualObjects(editor.canvas.selection, (@[added]));
    XCTAssertTrue([editor.currentText hasSuffix:@"\t\tonOpen { setcvar ud_other 1 }\n\t}\n\tmenuDef {\n\t\tname menu3\n"
                   @"\t\trect 120 90 400 300\n\t\tstyle 1\n\t\tbackcolor 0 0 0 .8\n\t\tborder 1\n"
                   @"\t\tbordercolor .5 .5 .5 1\n\t\tfocuscolor 1 .75 0 1\n\t\tvisible 0\n\t}\n}\n"], @"%@", editor.currentText);
    XCTAssertEqualObjects(undoManager.undoActionName, @"New Menu");
    XCTAssertEqual(editor.menusOutline.selectedRow, [editor.menusOutline rowForItem:added]);
    XCTAssertTrue([editor.removeWindowButton isEnabled]);

    // an item of a type in it: its number, where the file defines no name
    [editor addWindow:[editor.addWindowPopUp itemWithTitle:@"Listbox Item"]];
    [self finishEvent];
    XCTAssertEqual(added.items.count, 1u);
    XCTAssertEqual(added.items.firstObject.itemType, ITEM_TYPE_LISTBOX);
    XCTAssertTrue([editor.currentText containsString:@"\t\t\tname item1\n\t\t\ttype 6\n"], @"%@", editor.currentText);
    XCTAssertEqualObjects(editor.canvas.selection, (@[added.items.firstObject]));
    [undoManager undo];
    [self finishEvent];
    XCTAssertEqual(added.items.count, 0u);

    // the menu chosen in the outline, taken out: another open
    NSOutlineView *outline = editor.menusOutline;
    [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)[outline rowForItem:added]] byExtendingSelection:NO];
    [editor removeWindows:nil];
    [self finishEvent];
    XCTAssertEqualObjects([self menuNamesOf:editor], (@[@"udtest", @"udother"]));
    XCTAssertEqualObjects(editor.currentText, UDViewerMenuFile);
    XCTAssertEqualObjects(editor.menuPopUp.itemTitles, (@[@"udtest", @"udother"]));
    XCTAssertNotNil(editor.canvas.menu);
    XCTAssertEqualObjects(undoManager.undoActionName, @"Delete Menu");
    [undoManager undo];
    [self finishEvent];
    XCTAssertEqualObjects([self menuNamesOf:editor], (@[@"udtest", @"udother", @"menu3"]));
    XCTAssertEqualObjects(editor.player.openMenuName, @"menu3", @"back, opened");
    [undoManager undo];     // its removal's undone; now its adding
    [self finishEvent];
    XCTAssertEqualObjects(editor.currentText, UDViewerMenuFile);
    XCTAssertEqualObjects([self menuNamesOf:editor], (@[@"udtest", @"udother"]));
    [undoManager redo];
    [self finishEvent];
    XCTAssertEqualObjects([self menuNamesOf:editor], (@[@"udtest", @"udother", @"menu3"]));
}

- (void)testAMenuTakenOutTakesItsItemsAndAnItemAloneGoesAlone {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    NSUndoManager *undoManager = editor.document.undoManager;
    NSOutlineView *outline = editor.menusOutline;
    UDMenuItem *go = [self item:@"go" of:editor];
    [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)[outline rowForItem:go]] byExtendingSelection:NO];
    [editor removeWindows:nil];
    [self finishEvent];
    XCTAssertEqualObjects([self itemNamesOf:editor], (@[@"panel"]));
    XCTAssertEqualObjects(undoManager.undoActionName, @"Delete");
    [undoManager undo];
    [self finishEvent];
    XCTAssertEqualObjects(editor.currentText, UDViewerMenuFile);

    // the open menu and one of its items: the menu, its items with it
    UDMenu *udtest = [editor.player.display menuNamed:@"udtest"];
    go = [self item:@"go" of:editor];
    NSMutableIndexSet *rows = [NSMutableIndexSet indexSetWithIndex:(NSUInteger)[outline rowForItem:udtest]];
    [rows addIndex:(NSUInteger)[outline rowForItem:go]];
    [outline selectRowIndexes:rows byExtendingSelection:NO];
    [editor removeWindows:nil];
    [self finishEvent];
    XCTAssertEqualObjects([self menuNamesOf:editor], (@[@"udother"]));
    XCTAssertFalse([editor.currentText containsString:@"itemDef"], @"%@", editor.currentText);
    XCTAssertEqualObjects(editor.player.openMenuName, @"udother", @"another opened");
    [undoManager undo];
    [self finishEvent];
    XCTAssertEqualObjects(editor.currentText, UDViewerMenuFile);
    XCTAssertEqualObjects([self menuNamesOf:editor], (@[@"udtest", @"udother"]));
    XCTAssertEqualObjects([self itemNamesOf:editor], (@[@"panel", @"go"]));
}

#pragma mark - Scripts

/// The editor designing, @a itemName chosen (nil: none, the menu's scripts
/// shown), its Scripts pane.
- (UDMenuScriptsController *)scriptsOf:(UDMenuEditorViewController *)editor choosing:(nullable NSString *)itemName {
    editor.designing = YES;
    [editor.canvas select:itemName ? @[[self item:itemName of:editor]] : @[]];
    [editor canvasSelectionDidChange:editor.canvas];
    return editor.scriptsController;
}

/// @a menu's item (its submenus' too) whose words are @a words.
- (nullable NSMenuItem *)itemOf:(NSMenu *)menu words:(NSArray *)words {
    for (NSMenuItem *item in menu.itemArray) {
        if ([item.representedObject isEqual:words]) return item;
        NSMenuItem *found = item.submenu ? [self itemOf:item.submenu words:words] : nil;
        if (found) return found;
    }
    return nil;
}

- (void)chooseRow:(NSInteger)row in:(NSTableView *)table {
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
}

- (void)testTheScriptsPaneIsConnected {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    UDMenuScriptsController *scripts = editor.scriptsController;
    XCTAssertNotNil(scripts);
    XCTAssertEqual((id)scripts.editor, (id)editor);
    XCTAssertTrue([scripts.titleField isDescendantOf:editor.scriptsInspectorView]);
    for (id outlet in @[ scripts.noneField, scripts.problemField, scripts.eventsTable, scripts.addEventPopUp, scripts.removeEventButton,
                         scripts.statementsTable, scripts.addStatementPopUp, scripts.removeStatementButton, scripts.helpField,
                         scripts.argumentsView ]) {
        XCTAssertNotNil(outlet);
    }
    for (NSTableView *table in @[ scripts.eventsTable, scripts.statementsTable ]) {
        XCTAssertEqual(table.dataSource, (id)scripts);
        XCTAssertEqual(table.delegate, (id)scripts);
    }
    XCTAssertTrue(sel_isEqual(scripts.addEventPopUp.action, @selector(addEvent:)));
    XCTAssertTrue(sel_isEqual(scripts.removeEventButton.action, @selector(removeEvent:)));
    XCTAssertTrue(sel_isEqual(scripts.addStatementPopUp.action, @selector(addStatement:)));
    XCTAssertTrue(sel_isEqual(scripts.removeStatementButton.action, @selector(removeStatement:)));
    for (id control in @[ scripts.addEventPopUp, scripts.removeEventButton, scripts.addStatementPopUp, scripts.removeStatementButton ]) {
        XCTAssertEqual([control target], (id)scripts);
    }
    for (NSInteger n = 1; n <= 7; n++) {
        XCTAssertNotNil([scripts argumentLabel:n]);
        XCTAssertTrue(sel_isEqual([scripts argumentField:n].action, @selector(argumentEdited:)), @"%ld", (long)n);
        XCTAssertEqual([scripts argumentField:n].target, (id)scripts);
        XCTAssertTrue(sel_isEqual([scripts argumentPick:n].action, @selector(pickArgument:)), @"%ld", (long)n);
        XCTAssertEqual([scripts argumentPick:n].target, (id)scripts);
    }

    // nothing chosen: the open menu's scripts; the events it has none for to add
    [self scriptsOf:editor choosing:nil];
    XCTAssertEqualObjects(scripts.titleField.stringValue, @"Scripts of Menu “udtest”");
    XCTAssertEqualObjects(scripts.eventKeyword, @"onOpen");
    XCTAssertEqual(scripts.eventsTable.numberOfRows, 1);
    XCTAssertEqualObjects([scripts tableView:scripts.eventsTable objectValueForTableColumn:[scripts.eventsTable tableColumnWithIdentifier:@"script"] row:0],
                          @"setcvar ud_opened 1");
    NSMutableArray *events = [NSMutableArray array];
    for (NSMenuItem *item in scripts.addEventPopUp.itemArray) if (item.representedObject) [events addObject:item.representedObject];
    XCTAssertEqualObjects(events, (@[@"onClose", @"onESC"]), @"Team Arena's");

    // an item's: its statement's arguments, a field each, named as its command reads them
    [self scriptsOf:editor choosing:@"go"];
    XCTAssertEqualObjects(scripts.titleField.stringValue, @"Scripts of Item “go”");
    XCTAssertEqualObjects(scripts.eventKeyword, @"action");
    XCTAssertEqual(scripts.statementsTable.numberOfRows, 1);
    NSTableView *statements = scripts.statementsTable;
    XCTAssertEqualObjects([scripts tableView:statements objectValueForTableColumn:[statements tableColumnWithIdentifier:@"command"] row:0], @"setcvar");
    XCTAssertEqualObjects([scripts tableView:statements objectValueForTableColumn:[statements tableColumnWithIdentifier:@"arguments"] row:0], @"ud_clicked 1");
    [self chooseRow:0 in:statements];
    XCTAssertEqualObjects([scripts argumentLabel:1].stringValue, @"cvar:");
    XCTAssertEqualObjects([scripts argumentField:1].stringValue, @"ud_clicked");
    XCTAssertEqualObjects([scripts argumentLabel:2].stringValue, @"value:");
    XCTAssertEqualObjects([scripts argumentField:2].stringValue, @"1");
    XCTAssertFalse([scripts argumentPick:1].isHidden, @"a cvar is picked");
    XCTAssertTrue([scripts argumentPick:2].isHidden);
    XCTAssertTrue([scripts argumentField:3].isHidden);
    XCTAssertTrue([scripts.helpField.stringValue hasPrefix:@"setcvar cvar value"], @"%@", scripts.helpField.stringValue);
    // the commands to add: the menu system's, and the game's after uiScript
    XCTAssertNotNil([self itemOf:scripts.addStatementPopUp.menu words:@[@"open"]]);
    XCTAssertNil([self itemOf:scripts.addStatementPopUp.menu words:@[@"defer"]], @"Jedi Academy's");
    NSMenuItem *startServer = [self itemOf:scripts.addStatementPopUp.menu words:(@[@"uiScript", @"StartServer"])];
    XCTAssertNotNil(startServer);
    XCTAssertEqualObjects(startServer.title, @"StartServer");
    XCTAssertEqual(startServer.target, (id)scripts, @"the XIB's command item, copied");
    XCTAssertTrue(sel_isEqual(startServer.action, @selector(addStatement:)));
    XCTAssertEqualObjects(startServer.menu.title, @"The Game’s");
    XCTAssertNotNil(scripts.gameCommandsMenu);
    XCTAssertTrue([scripts.gameCommandsMenu.itemArray.firstObject isSeparatorItem]);
    XCTAssertEqual(scripts.gameCommandsMenu.numberOfItems, 2, @"the template is left as it was");
    XCTAssertEqual([scripts.gameCommandsMenu.itemArray.lastObject submenu].numberOfItems, 1);
}

- (void)testAStatementIsEditedAddedMovedAndTakenOut {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    UDMenuScriptsController *scripts = [self scriptsOf:editor choosing:@"go"];
    NSUndoManager *undoManager = editor.document.undoManager;
    [self chooseRow:0 in:scripts.statementsTable];

    // an argument typed: the statement's words, the rest as it was
    [scripts argumentField:2].stringValue = @"2";
    [scripts argumentEdited:[scripts argumentField:2]];
    XCTAssertTrue([editor.currentText containsString:@"\t\t\taction { setcvar ud_clicked 2 }\n"], @"%@", editor.currentText);
    XCTAssertEqualObjects(undoManager.undoActionName, @"Edit Statement");
    XCTAssertEqual(scripts.statementsTable.selectedRow, 0, @"still chosen");

    // a command added after the chosen one, its argument picked
    [scripts addStatement:[self itemOf:scripts.addStatementPopUp.menu words:@[@"open"]]];
    XCTAssertTrue([editor.currentText containsString:@"action { setcvar ud_clicked 2 ; open }\n"], @"%@", editor.currentText);
    XCTAssertEqual(scripts.statementsTable.selectedRow, 1);
    XCTAssertEqualObjects([scripts argumentLabel:1].stringValue, @"menu:");
    [controller showInspectorPaneTitled:@"Scripts"];
    [self pick:201 action:@selector(pickArgument:) under:scripts.argumentsView sheetOver:editor.view.window
          with:^(UDReferencePicker *picker) {
              XCTAssertTrue([picker.shownNames containsObject:@"udtest"]);
              [self choose:@"udother" in:picker];
          } picker:^UDReferencePicker *{ return scripts.referencePicker; }];
    XCTAssertTrue([editor.currentText containsString:@"action { setcvar ud_clicked 2 ; open udother }\n"], @"%@", editor.currentText);

    // moved first; the game's own added after it; taken out
    XCTAssertTrue([scripts moveStatementAtIndex:1 toIndex:0]);
    XCTAssertTrue([editor.currentText containsString:@"action { open udother ; setcvar ud_clicked 2 }\n"], @"%@", editor.currentText);
    XCTAssertEqual(scripts.statementsTable.selectedRow, 0);
    [scripts addStatement:[self itemOf:scripts.addStatementPopUp.menu words:(@[@"uiScript", @"StartServer"])]];
    XCTAssertTrue([editor.currentText containsString:@"action { open udother ; uiScript StartServer ; setcvar ud_clicked 2 }\n"], @"%@", editor.currentText);
    XCTAssertTrue([scripts.helpField.stringValue hasPrefix:@"uiScript StartServer"], @"%@", scripts.helpField.stringValue);
    [scripts removeStatement:nil];
    XCTAssertTrue([editor.currentText containsString:@"action { open udother ; setcvar ud_clicked 2 }\n"], @"%@", editor.currentText);
    XCTAssertEqualObjects(undoManager.undoActionName, @"Delete Statement");

    for (int i = 0; i < 6; i++) [undoManager undo];
    XCTAssertEqualObjects(editor.currentText, UDViewerMenuFile);
}

- (void)testAnEventIsAddedAndTakenOut {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    UDMenuScriptsController *scripts = [self scriptsOf:editor choosing:nil];
    NSUndoManager *undoManager = editor.document.undoManager;
    NSMenuItem *onClose = nil;
    for (NSMenuItem *item in scripts.addEventPopUp.itemArray) if ([item.representedObject isEqual:@"onClose"]) onClose = item;
    [scripts addEvent:onClose];
    XCTAssertTrue([editor.currentText containsString:@"onClose { }"], @"%@", editor.currentText);
    XCTAssertEqualObjects(scripts.eventKeyword, @"onClose");
    XCTAssertEqual(scripts.statementsTable.numberOfRows, 0);
    [scripts addStatement:[self itemOf:scripts.addStatementPopUp.menu words:@[@"close"]]];
    XCTAssertTrue([editor.currentText containsString:@"onClose { close }"], @"%@", editor.currentText);
    [scripts argumentField:1].stringValue = @"udtest";
    [scripts argumentEdited:[scripts argumentField:1]];
    XCTAssertTrue([editor.currentText containsString:@"onClose { close udtest }"], @"%@", editor.currentText);
    XCTAssertEqualObjects([editor.player.display menuNamed:@"udtest"]->onClose.length ? @"read" : @"", @"read");

    // onOpen taken out: onClose's shown
    [self chooseRow:0 in:scripts.eventsTable];
    XCTAssertEqualObjects(scripts.eventKeyword, @"onOpen");
    [scripts removeEvent:nil];
    XCTAssertFalse([editor.currentText containsString:@"onOpen { setcvar ud_opened 1 }"], @"%@", editor.currentText);
    XCTAssertEqualObjects(scripts.eventKeyword, @"onClose");
    for (int i = 0; i < 4; i++) [undoManager undo];
    XCTAssertEqualObjects(editor.currentText, UDViewerMenuFile);
}

#pragma mark - Cvars

/// The first button of @a action under @a view.
- (nullable NSButton *)button:(SEL)action under:(NSView *)view {
    for (NSButton *button in [view ud_viewsOfClass:[NSButton class]]) {
        if (sel_isEqual(button.action, action)) return button;
    }
    return nil;
}

- (void)testAnItemsCvarIsPickedAndItsTestIsStructured {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    [self scriptsOf:editor choosing:@"go"];
    UDInspectorColumnView *column = editor.itemColumn;
    NSUndoManager *undoManager = editor.document.undoManager;

    // the picker: the cvars the game registers, those the menus name
    UDInspectorRowView *cvarRow = [self row:@"cvar" in:column];
    XCTAssertTrue(sel_isEqual([self button:@selector(pickCvar:) under:cvarRow].action, @selector(pickCvar:)));
    [self pick:0 action:@selector(pickCvar:) under:cvarRow sheetOver:editor.view.window
          with:^(UDReferencePicker *picker) {
              XCTAssertTrue([picker.shownNames containsObject:@"ui_ffa_fraglimit"], @"the UI's");
              XCTAssertTrue([picker.shownNames containsObject:@"ud_clicked"], @"named by the menus");
              [self choose:@"cg_drawFPS" in:picker];
          } picker:^UDReferencePicker *{ return editor.cvarPicker; }];
    XCTAssertTrue([editor.currentText containsString:@"\t\t\tcvar \"cg_drawFPS\"\n"], @"%@", editor.currentText);
    XCTAssertTrue([[self field:0 of:cvarRow].toolTip containsString:@"registered by the cgame, default “0”"], @"%@", [self field:0 of:cvarRow].toolTip);

    // what cvarTest's value does: one keyword of four, its values a list
    [self type:@"ud_mode" part:0 of:@"cvarTest" in:column editor:editor];
    UDInspectorListView *condition = (UDInspectorListView *)[self row:@"enableCvar" in:column];
    XCTAssertTrue([condition isKindOfClass:[UDInspectorListView class]]);
    XCTAssertEqual(condition.table.dataSource, (id)editor);
    NSPopUpButton *when = [condition ud_viewsOfClass:[NSPopUpButton class]].firstObject;
    XCTAssertEqual(when.selectedItem.tag, 0, @"always");
    [when selectItemWithTag:3];
    [editor chooseCondition:when];
    XCTAssertTrue([editor.currentText containsString:@"\t\t\tshowCvar { \"1\" }\n"], @"%@", editor.currentText);
    XCTAssertEqual([self item:@"go" of:editor]->cvarFlags, CVAR_SHOW);
    condition = (UDInspectorListView *)[self row:@"enableCvar" in:column];
    [editor addListValue:[self button:@selector(addListValue:) under:condition]];
    XCTAssertTrue([editor.currentText containsString:@"showCvar { \"1\" \"2\" }"], @"%@", editor.currentText);
    [condition.table abortEditing];
    [editor tableView:condition.table setObjectValue:@"three" forTableColumn:condition.table.tableColumns[0] row:1];
    XCTAssertTrue([editor.currentText containsString:@"showCvar { \"1\" \"three\" }"], @"%@", editor.currentText);
    XCTAssertEqual(condition.table.numberOfRows, 2);
    // another of the four: the one before taken out
    [when selectItemWithTag:4];
    [editor chooseCondition:when];
    XCTAssertFalse([editor.currentText containsString:@"showCvar"], @"%@", editor.currentText);
    XCTAssertTrue([editor.currentText containsString:@"hideCvar { \"1\" \"three\" }"], @"%@", editor.currentText);
    XCTAssertEqual([self item:@"go" of:editor]->cvarFlags, CVAR_HIDE);
    [self chooseRow:0 in:condition.table];
    [editor removeListValue:[self button:@selector(removeListValue:) under:condition]];
    XCTAssertTrue([editor.currentText containsString:@"hideCvar { \"three\" }"], @"%@", editor.currentText);
    [when selectItemWithTag:0];
    [editor chooseCondition:when];
    XCTAssertFalse([editor.currentText containsString:@"hideCvar"], @"%@", editor.currentText);

    for (int i = 0; i < 8; i++) [undoManager undo];
    XCTAssertEqualObjects(editor.currentText, UDViewerMenuFile);
}

- (void)testAMultisChoicesAreATableAndASlidersRangeFields {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDMenuEditorViewController *editor = [self openMenuIn:controller];
    if (editor == nil) return;
    editor.designing = YES;
    [editor addWindow:[editor.addWindowPopUp itemAtIndex:[editor.addWindowPopUp indexOfItemWithTag:ITEM_TYPE_MULTI]]];
    UDInspectorColumnView *column = editor.itemColumn;
    UDInspectorListView *choices = (UDInspectorListView *)[self row:@"cvarStrList" in:column];
    XCTAssertTrue([self shows:choices], @"a Multi's");
    XCTAssertEqual(choices.table.numberOfRows, 0);
    [editor addListValue:[self button:@selector(addListValue:) under:choices]];
    XCTAssertTrue([editor.currentText containsString:@"\t\t\tcvarStrList { \"Choice 1\" \"0\" }\n"], @"%@", editor.currentText);
    choices = (UDInspectorListView *)[self row:@"cvarStrList" in:column];
    [choices.table abortEditing];
    [editor tableView:choices.table setObjectValue:@"Low" forTableColumn:[choices.table tableColumnWithIdentifier:@"name"] row:0];
    [editor addListValue:[self button:@selector(addListValue:) under:choices]];
    [choices.table abortEditing];
    XCTAssertTrue([editor.currentText containsString:@"cvarStrList { \"Low\" \"0\" \"Choice 2\" \"1\" }"], @"%@", editor.currentText);
    NSPopUpButton *kind = [choices ud_viewsOfClass:[NSPopUpButton class]].firstObject;
    [kind selectItemWithTag:1];
    [editor chooseChoicesKind:kind];
    XCTAssertFalse([editor.currentText containsString:@"cvarStrList"], @"%@", editor.currentText);
    XCTAssertTrue([editor.currentText containsString:@"cvarFloatList { \"Low\" 0 \"Choice 2\" 1 }"], @"%@", editor.currentText);
    UDMenuItem *multi = editor.canvas.selection.firstObject;
    XCTAssertEqual(((UDMenuMulti *)multi->typeData)->count, 2);

    // a slider's cvarFloat: its cvar and its range, fields of their own
    [editor addWindow:[editor.addWindowPopUp itemAtIndex:[editor.addWindowPopUp indexOfItemWithTag:ITEM_TYPE_SLIDER]]];
    [self type:@"ud_volume" part:0 of:@"cvarFloat" in:column editor:editor];
    [self type:@"0.5" part:1 of:@"cvarFloat" in:column editor:editor];
    [self type:@"1" part:3 of:@"cvarFloat" in:column editor:editor];
    XCTAssertTrue([editor.currentText containsString:@"\t\t\tcvarFloat ud_volume 0.5 0 1\n"], @"%@", editor.currentText);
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
    XCTAssertEqualObjects([self field:2 of:[self row:@"rect" in:editor.itemColumn]].stringValue, @"120");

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
    XCTAssertEqualObjects([self field:0 of:[self row:@"rect" in:editor.itemColumn]].stringValue, @"400", @"the inspector follows");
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
