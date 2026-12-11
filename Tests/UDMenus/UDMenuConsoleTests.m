/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuConsoleTests.m — the client's keys and the configs: keys' names
 * both ways, bind and unbind, the configs executed (exec, set, a cvar's
 * name as a command) and the controls' keys read from them; a bind item
 * given a key, and Backspace taking its keys away.
 */

#import <XCTest/XCTest.h>
#import "UDMenuDefs.h"
#import "UDMenuDisplay.h"
#import "UDMenuConsole.h"
#import "UDMenuKeyBindings.h"
#import "UDMenuKeyCodes.h"
#import "UDMenuKeyHandling.h"
#import "UDMenuScripting.h"
#import "UDMenuTestFiles.h"

@interface UDMenuConsoleTests : XCTestCase
@end

@implementation UDMenuConsoleTests

- (UDMenuDisplay *)displayOf:(NSDictionary<NSString *, id> *)files {
    UDMenuTestFiles *fs = [[UDMenuTestFiles alloc] init];
    fs.files = files;
    return [[UDMenuDisplay alloc] initWithFileSystem:fs module:UDMenuModuleUI];
}

- (void)testKeysNamesBothWays {
    XCTAssertEqual([UDMenuKeyBindings keynumForString:@"UPARROW"], Q3_K_UPARROW);
    XCTAssertEqual([UDMenuKeyBindings keynumForString:@"uparrow"], Q3_K_UPARROW, @"case ignored");
    XCTAssertEqual([UDMenuKeyBindings keynumForString:@"W"], 'w', @"one character: its lower case");
    XCTAssertEqual([UDMenuKeyBindings keynumForString:@"0x41"], 0x41);
    XCTAssertEqual([UDMenuKeyBindings keynumForString:@"MOUSE1"], Q3_K_MOUSE1);
    XCTAssertEqual([UDMenuKeyBindings keynumForString:@"NOSUCHKEY"], -1);
    XCTAssertEqualObjects([UDMenuKeyBindings stringForKeynum:'w'], @"w");
    XCTAssertEqualObjects([UDMenuKeyBindings stringForKeynum:Q3_K_UPARROW], @"UPARROW");
    XCTAssertEqualObjects([UDMenuKeyBindings stringForKeynum:Q3_K_BACKSPACE], @"BACKSPACE");
}

- (void)testBindAndUnbind {
    UDMenuKeyBindings *keys = [[UDMenuKeyBindings alloc] init];
    [keys bind:@[@"bind", @"w", @"+forward"]];
    [keys bind:@[@"bind", @"MOUSE1", @"+attack", @";", @"say", @"hi"]];
    XCTAssertEqualObjects([keys bindingOfKey:'w'], @"+forward");
    XCTAssertEqualObjects([keys bindingOfKey:Q3_K_MOUSE1], @"+attack ; say hi", @"the rest of the line, joined");
    [keys unbind:@[@"unbind", @"w"]];
    XCTAssertEqualObjects([keys bindingOfKey:'w'], @"");
    [keys unbindAll];
    XCTAssertEqualObjects([keys bindingOfKey:Q3_K_MOUSE1], @"");
    XCTAssertEqualObjects([keys bindingOfKey:-1], @"", @"a key out of range");
}

- (void)testTheConfigsRunAndTheControlsHaveTheirKeys {
    UDMenuDisplay *display = [self displayOf:@{
        @"default.cfg": @"unbindall\n"
                        @"bind UPARROW \"+forward\"\n"
                        @"bind w +forward; bind CTRL +attack\n"
                        @"// a comment\n"
                        @"set ud_name \"a b\"\n"
                        @"exec ud.cfg\n"
                        @"set ud_after 1\n",
        @"ud.cfg": @"seta ud_exec 1\n",
        @"autoexec.cfg": @"ud_name c\n",
    }];
    XCTAssertEqualObjects([display nameOfBinding:@"+forward"], @"???", @"no keys before the configs");
    [display executeConfigs];
    XCTAssertEqualObjects([display.keyBindings bindingOfKey:Q3_K_UPARROW], @"+forward");
    XCTAssertEqualObjects([display.keyBindings bindingOfKey:Q3_K_CTRL], @"+attack", @"after a ;");
    XCTAssertEqualObjects([display cvarString:@"ud_exec"], @"1", @"an exec run");
    XCTAssertEqualObjects([display cvarString:@"ud_after"], @"1", @"and what follows it");
    XCTAssertEqualObjects([display cvarString:@"ud_name"], @"c", @"a cvar's name sets it (autoexec.cfg, last)");
    XCTAssertEqualObjects([display nameOfBinding:@"+forward"], @"W or UPARROW", @"in the keys' order (Controls_GetKeyAssignment)");
    XCTAssertEqualObjects([display nameOfBinding:@"+attack"], @"CTRL");
    XCTAssertEqualObjects([display nameOfBinding:@"+zoom"], @"???");
    XCTAssertEqual([display.controls idOfCommand:@"+forward"], [display.controls idOfCommand:@"+FORWARD"]);
    XCTAssertEqual([display.controls idOfCommand:@"nosuchcommand"], -1);
}

- (void)testABindItemTakesAKeyAndBackspaceTakesItsKeys {
    UDMenuDisplay *display = [self displayOf:@{
        @"ui/menudef.h": @"#define ITEM_TYPE_BIND 13\n",
        @"default.cfg": @"bind k +forward\nbind CTRL +attack\n",
    }];
    [display executeConfigs];
    NSString *text = @"#include \"ui/menudef.h\"\n{\nmenuDef { name \"ud\" fullscreen 1 rect 0 0 640 480\n"
                     @" itemDef { name bind type ITEM_TYPE_BIND cvar \"+attack\" rect 10 10 100 20 visible 1 }\n}\n}\n";
    [display parseMenuText:[text dataUsingEncoding:NSUTF8StringEncoding] name:@"ui/ud.menu"];
    XCTAssertEqual(display.problems.count, 0u, @"%@", display.problems);
    [display openMenuNamed:@"ud"];
    [display mouseMoveX:50 y:20];

    // Enter, then a key: k taken from +forward, +attack's second
    [display keyEvent:Q3_K_ENTER down:YES];
    XCTAssertTrue(display.waitingForKey);
    [display keyEvent:'k' down:YES];
    XCTAssertFalse(display.waitingForKey);
    XCTAssertEqualObjects([display nameOfBinding:@"+attack"], @"CTRL or K");
    XCTAssertEqualObjects([display nameOfBinding:@"+forward"], @"???");
    XCTAssertEqualObjects([display.keyBindings bindingOfKey:'k'], @"+attack", @"bound in the client's");

    // Enter, then Backspace: its keys gone
    [display keyEvent:Q3_K_ENTER down:YES];
    XCTAssertTrue(display.waitingForKey);
    [display keyEvent:Q3_K_BACKSPACE down:YES];
    XCTAssertFalse(display.waitingForKey);
    XCTAssertEqualObjects([display nameOfBinding:@"+attack"], @"???");
    XCTAssertEqualObjects([display.keyBindings bindingOfKey:Q3_K_CTRL], @"");
}

@end
