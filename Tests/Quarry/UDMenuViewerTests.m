/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuViewerTests.m — a Team Arena menu file's tab, opened through the
 * extension in a Quake 3 project of the test's own files: its menus run
 * (the first opened, its onOpen run), drawn, clicked; another chosen; its
 * edited source run when the viewer comes back, its errors in Issues.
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
#import <UDCodeKit/UDDiagnosticStore.h>

// An original menu list, and its menu file: a panel, and a button whose
// action sets a cvar, in a menu whose onOpen sets one; a second menu.
static NSString *const UDViewerMenuList =
    @"{\n"
     "\tloadMenu { \"ui/udtest.menu\" }\n"
     "}\n";

static NSString *const UDViewerMenuFile =
    @"{\n"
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

@end
