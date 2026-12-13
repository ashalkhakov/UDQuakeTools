/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuScriptingTests.m — the menus as they run: their scripts, the menus
 * opened and closed, the mouse over their items and the focus it gives;
 * and Team Arena's main menu, its fadebox faded out once it is open.
 */

#import <XCTest/XCTest.h>
#import "UDMenuDefs.h"
#import "UDMenuDisplay.h"
#import "UDMenuPainting.h"
#import "UDMenuScripting.h"
#import "UDMenuRenderer.h"
#import "UDMenuTestFiles.h"
#import "UDGameWorkspace.h"
#import "idFileSystem.h"

static NSString *const UDMenuScriptDefs =
    @"#define ITEM_TYPE_TEXT 0\n"
    @"#define ITEM_TYPE_BUTTON 1\n"
    @"#define WINDOW_STYLE_FILLED 1\n";

@interface UDMenuScriptingTests : XCTestCase
@end

@implementation UDMenuScriptingTests {
    UDMenuDisplay *_display;
}

/// The display of a menu file of @a menus (its menuDefs), parsed into its menus.
- (void)displayOf:(NSString *)menus {
    UDMenuTestFiles *files = [[UDMenuTestFiles alloc] init];
    files.files = @{ @"ui/menudef.h": UDMenuScriptDefs };
    _display = [[UDMenuDisplay alloc] initWithFileSystem:files module:UDMenuModuleUI];
    NSString *text = [NSString stringWithFormat:@"#include \"ui/menudef.h\"\n{\n%@\n}\n", menus];
    [_display parseMenuText:[text dataUsingEncoding:NSUTF8StringEncoding] name:@"ui/ud.menu"];
    XCTAssertEqual(_display.problems.count, 0u, @"%@", _display.problems);
}

- (void)testOpeningAMenuShowsAndFocusesItAndRunsItsOnOpen {
    [self displayOf:@"menuDef { name \"one\" visible 1 }\n"
                    @"menuDef { name \"two\" rect 0 0 640 480\n"
                    @" onOpen { setcvar ud_opened 1 ; hide shown ; show hidden ; setitemcolor colored backcolor .25 .5 .75 1 ; fadeout fading }\n"
                    @" itemDef { name shown visible 1 }\n"
                    @" itemDef { name hidden }\n"
                    @" itemDef { name colored visible 1 }\n"
                    @" itemDef { name fading group fades visible 1 }\n"
                    @"}\n"];
    UDMenu *one = [_display menuNamed:@"one"], *two = [_display menuNamed:@"two"];
    [_display openMenuNamed:@"one"];
    XCTAssertEqual(_display.focusedMenu, one);

    XCTAssertEqual([_display openMenuNamed:@"TWO"], two, @"its name's case ignored");
    XCTAssertEqual(_display.focusedMenu, two);
    XCTAssertTrue(two->flags & WINDOW_VISIBLE);
    XCTAssertTrue(one->flags & WINDOW_VISIBLE, @"still open, no longer focused");
    XCTAssertFalse(one->flags & WINDOW_HASFOCUS);

    XCTAssertEqualObjects([_display cvarString:@"ud_opened"], @"1");
    XCTAssertFalse([two itemNamed:@"shown"]->flags & WINDOW_VISIBLE);
    XCTAssertTrue([two itemNamed:@"hidden"]->flags & WINDOW_VISIBLE);
    UDMenuItem *colored = [two itemNamed:@"colored"];
    XCTAssertEqualWithAccuracy(colored->backColor[0], .25f, 1e-6);
    XCTAssertEqualWithAccuracy(colored->backColor[2], .75f, 1e-6);
    XCTAssertEqual([two itemNamed:@"fading"]->flags & (WINDOW_FADINGOUT | WINDOW_VISIBLE), WINDOW_FADINGOUT | WINDOW_VISIBLE);
    XCTAssertNil([_display openMenuNamed:@"three"]);
    XCTAssertNil(_display.focusedMenu, @"none focused: each lost it to the one not there");
}

- (void)testTheGamesOwnCommandsAreSkippedToTheirSemicolon {
    [self displayOf:@"menuDef { name \"ud\" onOpen { uiScript loadArenas 3 ; play sound/ud.wav ; setcvar ud_after yes } }\n"];
    [_display openMenuNamed:@"ud"];
    XCTAssertEqualObjects([_display cvarString:@"ud_after"], @"yes");
}

- (void)testClosingAMenuRunsItsOnCloseAndHidesIt {
    [self displayOf:@"menuDef { name \"ud\" onClose { setcvar ud_closed 1 } }\n"
                    @"menuDef { name \"other\" onClose { setcvar ud_other 1 } }\n"];
    [_display openMenuNamed:@"ud"];
    [_display closeMenuNamed:@"ud"];
    XCTAssertEqualObjects([_display cvarString:@"ud_closed"], @"1");
    XCTAssertFalse([_display menuNamed:@"ud"]->flags & (WINDOW_VISIBLE | WINDOW_HASFOCUS));
    [_display closeAll];
    XCTAssertEqualObjects([_display cvarString:@"ud_other"], @"", @"not visible: its onClose not run");
}

- (void)testConditionalOpenPicksByTheCvar {
    [self displayOf:@"menuDef { name \"ud\" onOpen { conditionalopen ud_flag yes no } }\n"
                    @"menuDef { name \"yes\" }\nmenuDef { name \"no\" }\n"];
    [_display openMenuNamed:@"ud"];
    XCTAssertTrue([_display menuNamed:@"no"]->flags & WINDOW_VISIBLE);
    [_display setCvar:@"ud_flag" value:@"1"];
    [_display openMenuNamed:@"ud"];
    XCTAssertTrue([_display menuNamed:@"yes"]->flags & WINDOW_VISIBLE);
}

- (void)testTheMouseOverAnItemRunsItsScriptsAndGivesItTheFocus {
    [self displayOf:@"menuDef { name \"ud\" rect 0 0 640 480\n"
                    @" itemDef { name a type ITEM_TYPE_BUTTON rect 10 10 100 20 visible 1\n"
                    @"  mouseEnter { setcvar ud_a in } mouseExit { setcvar ud_a out } onFocus { setcvar ud_focus a } leaveFocus { setcvar ud_left yes } }\n"
                    @" itemDef { name b type ITEM_TYPE_BUTTON rect 10 40 100 20 visible 1 onFocus { setcvar ud_focus b } }\n"
                    @" itemDef { name deco rect 10 70 100 20 visible 1 decoration }\n"
                    @"}\n"];
    UDMenu *menu = [_display openMenuNamed:@"ud"];
    UDMenuItem *a = [menu itemNamed:@"a"], *b = [menu itemNamed:@"b"];

    [_display mouseMoveX:50 y:20];
    XCTAssertEqual(_display.cursorX, 50.f);
    XCTAssertEqualObjects([_display cvarString:@"ud_a"], @"in");
    XCTAssertEqualObjects([_display cvarString:@"ud_focus"], @"a");
    XCTAssertEqual(menu.focusedItem, a);
    XCTAssertTrue(a->flags & WINDOW_MOUSEOVER);
    XCTAssertEqual(menu->cursorItem, 0);

    [_display mouseMoveX:50 y:50];
    XCTAssertEqualObjects([_display cvarString:@"ud_a"], @"out");
    XCTAssertFalse(a->flags & WINDOW_MOUSEOVER);
    XCTAssertEqualObjects([_display cvarString:@"ud_left"], @"yes", @"the focus cleared");
    XCTAssertEqual(menu.focusedItem, b);
    XCTAssertEqual(menu->cursorItem, 1);

    [_display mouseMoveX:50 y:80];
    XCTAssertEqual(menu.focusedItem, b, @"a decoration takes no focus");

    [_display mouseMoveX:50 y:20];
    [_display mouseMoveX:50 y:20];
    XCTAssertEqual(menu.focusedItem, a, @"focused once, still");
}

- (void)testSetFocusMovesTheFocus {
    [self displayOf:@"menuDef { name \"ud\" onOpen { setfocus b }\n"
                    @" itemDef { name a visible 1 }\n"
                    @" itemDef { name b visible 1 onFocus { setcvar ud_focus b } }\n"
                    @"}\n"];
    UDMenu *menu = [_display openMenuNamed:@"ud"];
    XCTAssertEqual(menu.focusedItem, [menu itemNamed:@"b"]);
    XCTAssertEqualObjects([_display cvarString:@"ud_focus"], @"b");
}

- (void)testTheRetailMainMenuFadesItsFadeboxOutOnceOpen {
    NSDictionary *env = [[NSProcessInfo processInfo] environment];
    NSString *install = env[@"UD_QUAKE3_PATH"] ?: @"/Volumes/ExtraSSD/games/quake-iii-arena";
    if (![[NSFileManager defaultManager] fileExistsAtPath:[install stringByAppendingPathComponent:@"missionpack"]]) {
        NSLog(@"no Team Arena install at %@ (set UD_QUAKE3_PATH); not checked", install);
        return;
    }
    NSString *save = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    UDGameWorkspace *workspace = [[UDGameWorkspace alloc] initWithDictionary:@{
        @"game": @"quake3", @"gamedir": @"baseq3", @"fs_basepath": install, @"fs_savepath": save,
        @"fs_cdpath": @"", @"fs_game": @"missionpack", @"fs_caseSensitiveOS": @NO
    } rootDirectory:install];
    NSError *error = nil;
    XCTAssertTrue([workspace startup:&error], @"%@", error);

    UDMenuDisplay *ui = [[UDMenuDisplay alloc] initWithFileSystem:workspace.fileSystem module:UDMenuModuleUI];
    [ui loadMenus:@"ui/menus.txt" reset:YES];
    UDMenuRenderer *renderer = [[UDMenuRenderer alloc] initWithDeclManager:workspace.declManager fileSystem:workspace.fileSystem];
    ui.renderer = renderer;
    ui.realTime = 1000;
    UDMenu *main = [ui openMenuNamed:@"main"];
    XCTAssertNotNil(main);
    UDMenuItem *fadebox = [main itemNamed:@"fadebox"];
    XCTAssertNotNil(fadebox);
    XCTAssertTrue(fadebox->flags & WINDOW_FADINGOUT, @"its onOpen: fadeout fadebox");
    for (int frame = 0; frame < 200 && (fadebox->flags & WINDOW_VISIBLE); frame++) {
        ui.realTime += 50;
        [renderer beginFrameAt:ui.realTime];
        [ui paintAll];
        [renderer endFrame];
    }
    XCTAssertFalse(fadebox->flags & WINDOW_VISIBLE, @"faded out within ten seconds");
    XCTAssertEqual(ui.focusedMenu, main);
    [workspace shutdown];
    [[NSFileManager defaultManager] removeItemAtPath:save error:NULL];
}

@end
