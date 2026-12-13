/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuKeyHandlingTests.m — the keys and clicks the menus take, through
 * the UI's key event: actions, the cursor moved between items, Escape, the
 * items that set their cvars (yes/no, multi, slider, text field), a bind
 * item waiting, a click outside a menu, a slider's thumb dragged.
 */

#import <XCTest/XCTest.h>
#import "UDMenuDefs.h"
#import "UDMenuDisplay.h"
#import "UDMenuKeyCodes.h"
#import "UDMenuKeyHandling.h"
#import "UDMenuScripting.h"
#import "UDMenuTestFiles.h"

static NSString *const UDMenuKeyDefs =
    @"#define ITEM_TYPE_TEXT 0\n"
    @"#define ITEM_TYPE_BUTTON 1\n"
    @"#define ITEM_TYPE_EDITFIELD 4\n"
    @"#define ITEM_TYPE_SLIDER 10\n"
    @"#define ITEM_TYPE_YESNO 11\n"
    @"#define ITEM_TYPE_MULTI 12\n"
    @"#define ITEM_TYPE_BIND 13\n";

@interface UDMenuKeyHandlingTests : XCTestCase
@end

@implementation UDMenuKeyHandlingTests {
    UDMenuDisplay *_display;
}

/// The display of a menu file of @a menus, its menu "ud" open.
- (UDMenu *)open:(NSString *)menus {
    UDMenuTestFiles *files = [[UDMenuTestFiles alloc] init];
    files.files = @{ @"ui/menudef.h": UDMenuKeyDefs };
    _display = [[UDMenuDisplay alloc] initWithFileSystem:files module:UDMenuModuleUI];
    NSString *text = [NSString stringWithFormat:@"#include \"ui/menudef.h\"\n{\n%@\n}\n", menus];
    [_display parseMenuText:[text dataUsingEncoding:NSUTF8StringEncoding] name:@"ui/ud.menu"];
    XCTAssertEqual(_display.problems.count, 0u, @"%@", _display.problems);
    return [_display openMenuNamed:@"ud"];
}

- (void)press:(int)key {
    [_display keyEvent:key down:YES];
    [_display keyEvent:key down:NO];
}

- (void)clickX:(float)x y:(float)y {
    [_display mouseMoveX:x y:y];
    [self press:Q3_K_MOUSE1];
}

- (void)type:(NSString *)text {
    for (NSUInteger i = 0; i < text.length; i++) {
        [_display keyEvent:[text characterAtIndex:i] | Q3_K_CHAR_FLAG down:YES];
    }
}

- (void)testEnterOrAClickRunsTheFocusedItemsAction {
    UDMenu *menu = [self open:@"menuDef { name \"ud\" rect 0 0 640 480\n"
                              @" itemDef { name a type ITEM_TYPE_BUTTON rect 10 10 100 20 visible 1 action { setcvar ud_a pressed } }\n"
                              @"}\n"];
    [_display mouseMoveX:50 y:20];
    XCTAssertEqual(menu.focusedItem, [menu itemNamed:@"a"]);
    [self press:Q3_K_ENTER];
    XCTAssertEqualObjects([_display cvarString:@"ud_a"], @"pressed");

    [_display setCvar:@"ud_a" value:@""];
    [self clickX:60 y:25];
    XCTAssertEqualObjects([_display cvarString:@"ud_a"], @"pressed");

    [_display setCvar:@"ud_a" value:@""];
    [self clickX:300 y:300];
    XCTAssertEqualObjects([_display cvarString:@"ud_a"], @"", @"not on it: no action");
}

- (void)testTabAndTheArrowsMoveTheFocusOverWhatTakesIt {
    UDMenu *menu = [self open:@"menuDef { name \"ud\" rect 0 0 640 480\n"
                              @" itemDef { name a type ITEM_TYPE_BUTTON rect 10 10 100 20 visible 1 }\n"
                              @" itemDef { name deco rect 10 40 100 20 visible 1 decoration }\n"
                              @" itemDef { name hidden type ITEM_TYPE_BUTTON rect 10 70 100 20 }\n"
                              @" itemDef { name b type ITEM_TYPE_BUTTON rect 10 100 100 20 visible 1 }\n"
                              @"}\n"];
    UDMenuItem *a = [menu itemNamed:@"a"], *b = [menu itemNamed:@"b"];
    [_display mouseMoveX:50 y:20];
    XCTAssertEqual(menu.focusedItem, a);
    [self press:Q3_K_TAB];
    XCTAssertEqual(menu.focusedItem, b, @"the decoration and the hidden one passed over");
    XCTAssertEqual(menu->cursorItem, 3);
    [self press:Q3_K_DOWNARROW];
    XCTAssertEqual(menu.focusedItem, a, @"wrapped around");
    [self press:Q3_K_UPARROW];
    XCTAssertEqual(menu.focusedItem, b, @"wrapped back");
}

- (void)testEscapeClosesTheMenusOrRunsAFullScreenOnesOnESC {
    UDMenu *menu = [self open:@"menuDef { name \"ud\" onClose { setcvar ud_closed 1 } }\n"];
    [self press:Q3_K_ESCAPE];
    XCTAssertFalse(menu->flags & WINDOW_VISIBLE);
    XCTAssertEqualObjects([_display cvarString:@"ud_closed"], @"1");

    menu = [self open:@"menuDef { name \"ud\" fullscreen 1 onESC { setcvar ud_esc 1 } }\n"];
    [self press:Q3_K_ESCAPE];
    XCTAssertTrue(menu->flags & WINDOW_VISIBLE, @"a full screen menu stays");
    XCTAssertEqualObjects([_display cvarString:@"ud_esc"], @"1");
}

- (void)testAYesNoTogglesItsCvar {
    [self open:@"menuDef { name \"ud\" rect 0 0 640 480\n"
               @" itemDef { name yn type ITEM_TYPE_YESNO cvar ud_yn rect 10 10 100 20 visible 1 action { setcvar ud_acted 1 } }\n"
               @"}\n"];
    [_display mouseMoveX:50 y:20];
    [self press:Q3_K_ENTER];
    XCTAssertEqualObjects([_display cvarString:@"ud_yn"], @"1");
    XCTAssertEqualObjects([_display cvarString:@"ud_acted"], @"1", @"a key it takes runs its action too");
    [self clickX:50 y:20];
    XCTAssertEqualObjects([_display cvarString:@"ud_yn"], @"0");
}

- (void)testAMultiStepsThroughItsValuesBothWays {
    [self open:@"menuDef { name \"ud\" rect 0 0 640 480\n"
               @" itemDef { name m type ITEM_TYPE_MULTI cvar ud_m cvarFloatList { \"Low\" 1 \"Mid\" 2.5 \"High\" 3 } rect 10 10 100 20 visible 1 }\n"
               @" itemDef { name s type ITEM_TYPE_MULTI cvar ud_s cvarStrList { \"Red\", \"red\", \"Blue\", \"blue\" } rect 10 40 100 20 visible 1 }\n"
               @"}\n"];
    [_display setCvar:@"ud_m" value:@"1"];
    [_display mouseMoveX:50 y:20];
    [self press:Q3_K_RIGHTARROW];
    XCTAssertEqualObjects([_display cvarString:@"ud_m"], @"2.500000");
    [self press:Q3_K_RIGHTARROW];
    XCTAssertEqualObjects([_display cvarString:@"ud_m"], @"3");
    [self press:Q3_K_RIGHTARROW];
    XCTAssertEqualObjects([_display cvarString:@"ud_m"], @"1", @"wrapped");
    [self clickX:50 y:20];
    XCTAssertEqualObjects([_display cvarString:@"ud_m"], @"2.500000");
    [_display mouseMoveX:50 y:20];
    [self press:Q3_K_MOUSE2];
    XCTAssertEqualObjects([_display cvarString:@"ud_m"], @"1", @"the right button goes back");

    // (commas between: the reader joins strings side by side, as the game's)
    [_display mouseMoveX:50 y:50];
    [self press:Q3_K_LEFTARROW];
    XCTAssertEqualObjects([_display cvarString:@"ud_s"], @"blue", @"from none, back to the last");
}

- (void)testASliderStepsByATwentiethAndStopsAtItsEnds {
    [self open:@"menuDef { name \"ud\" rect 0 0 640 480\n"
               @" itemDef { name sl type ITEM_TYPE_SLIDER cvarFloat ud_sl 5 0 10 rect 10 10 200 20 visible 1 }\n"
               @"}\n"];
    [_display setCvar:@"ud_sl" value:@"9.75"];
    [_display mouseMoveX:150 y:20];
    [self press:Q3_K_LEFTARROW];
    XCTAssertEqualWithAccuracy([_display cvarValue:@"ud_sl"], 9.25f, 1e-4);
    [self press:Q3_K_RIGHTARROW];
    [self press:Q3_K_RIGHTARROW];
    XCTAssertEqualWithAccuracy([_display cvarValue:@"ud_sl"], 10.f, 1e-4, @"its maximum");

    // a click on the bar: the value under it (the bar 96 wide from its left)
    [self clickX:10 + 48 y:20];
    XCTAssertEqualWithAccuracy([_display cvarValue:@"ud_sl"], 5.f, 1e-4);
}

- (void)testDraggingASlidersThumbSetsItsValueEachFrame {
    [self open:@"menuDef { name \"ud\" rect 0 0 640 480\n"
               @" itemDef { name sl type ITEM_TYPE_SLIDER cvarFloat ud_sl 0 0 96 rect 10 10 200 20 visible 1 }\n"
               @"}\n"];
    [_display setCvar:@"ud_sl" value:@"0"];
    [_display mouseMoveX:12 y:15];
    [_display keyEvent:Q3_K_MOUSE1 down:YES];
    XCTAssertNotNil(_display.capture, @"pressed on its thumb");
    [_display mouseMoveX:40 y:15];
    [_display paintAll];
    XCTAssertEqualWithAccuracy([_display cvarValue:@"ud_sl"], 30.f, 1e-4);
    [_display mouseMoveX:500 y:15];
    [_display paintAll];
    XCTAssertEqualWithAccuracy([_display cvarValue:@"ud_sl"], 96.f, 1e-4, @"held at its end");
    [_display keyEvent:Q3_K_MOUSE1 down:NO];
    XCTAssertNil(_display.capture, @"let go");
}

- (void)testATextFieldIsEditedUntilEnter {
    UDMenu *menu = [self open:@"menuDef { name \"ud\" rect 0 0 640 480\n"
                              @" itemDef { name f type ITEM_TYPE_EDITFIELD cvar ud_name maxChars 5 rect 10 10 100 20 visible 1 }\n"
                              @"}\n"];
    [self clickX:50 y:20];
    XCTAssertTrue(_display.editingField);
    XCTAssertEqual(_display.editItem, [menu itemNamed:@"f"]);
    [self type:@"Rangerz"];
    XCTAssertEqualObjects([_display cvarString:@"ud_name"], @"Range", @"at most its maxChars");
    [_display keyEvent:Q3_K_LEFTARROW down:YES];
    [_display keyEvent:('h' - 'a' + 1) | Q3_K_CHAR_FLAG down:YES];
    XCTAssertEqualObjects([_display cvarString:@"ud_name"], @"Rane", @"ctrl-h: the character before the cursor");
    [_display keyEvent:Q3_K_HOME down:YES];
    [_display keyEvent:Q3_K_DEL down:YES];
    XCTAssertEqualObjects([_display cvarString:@"ud_name"], @"ane");
    [_display keyEvent:Q3_K_ENTER down:YES];
    XCTAssertFalse(_display.editingField);
    [self type:@"x"];
    XCTAssertEqualObjects([_display cvarString:@"ud_name"], @"ane", @"no longer edited");
}

- (void)testABindItemWaitsForItsKeyAndEscapeStopsIt {
    // full screen, as the controls are: Escape closes no menu (_UI_KeyEvent)
    UDMenu *menu = [self open:@"menuDef { name \"ud\" fullscreen 1 rect 0 0 640 480\n"
                              @" itemDef { name bind type ITEM_TYPE_BIND cvar \"+attack\" rect 10 10 100 20 visible 1 }\n"
                              @" itemDef { name other type ITEM_TYPE_BUTTON rect 10 40 100 20 visible 1 }\n"
                              @"}\n"];
    [_display mouseMoveX:50 y:20];
    [self press:Q3_K_ENTER];
    XCTAssertTrue(_display.waitingForKey);
    XCTAssertEqual(_display.bindItem, [menu itemNamed:@"bind"]);
    [_display mouseMoveX:50 y:50];
    XCTAssertEqual(menu.focusedItem, [menu itemNamed:@"bind"], @"the mouse ignored while it waits");
    [_display keyEvent:Q3_K_ESCAPE down:YES];
    XCTAssertFalse(_display.waitingForKey);
    XCTAssertTrue(menu->flags & WINDOW_VISIBLE, @"Escape went to the bind item, not the menus");
}

- (void)testAClickOutsideAMenuClosesItAndGoesToTheMenuUnderIt {
    [self open:@"menuDef { name \"under\" rect 0 0 640 480 visible 1\n"
               @" itemDef { name b type ITEM_TYPE_BUTTON rect 10 10 50 20 visible 1 action { setcvar ud_under 1 } }\n"
               @"}\n"
               @"menuDef { name \"ud\" rect 200 200 100 100 outOfBoundsClick onClose { setcvar ud_closed 1 } }\n"];
    UDMenu *ud = [_display menuNamed:@"ud"], *under = [_display menuNamed:@"under"];
    XCTAssertEqual(_display.focusedMenu, ud);
    [self clickX:30 y:20];
    XCTAssertFalse(ud->flags & WINDOW_VISIBLE);
    XCTAssertEqualObjects([_display cvarString:@"ud_closed"], @"1");
    XCTAssertEqual(_display.focusedMenu, under);
    XCTAssertEqualObjects([_display cvarString:@"ud_under"], @"1", @"the click passed on");
}

@end
