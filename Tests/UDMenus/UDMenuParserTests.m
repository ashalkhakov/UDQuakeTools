/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuParserTests — Team Arena's menu parsing, as ported (ui_shared.c's
 * Menu_Parse and Item_Parse, ui_main.c's and cg_main.c's loaders): what it
 * makes of a menu file, its errors, and where its keywords are.
 */

#import <XCTest/XCTest.h>
#import "UDMenuDisplay.h"
#import "UDGameWorkspace.h"
#import "idFileSystem.h"
#import "UDMenuTestFiles.h"

static NSString *const UDMenuTestDefs =
    @"#define ITEM_TYPE_BUTTON 1\n"
    @"#define ITEM_TYPE_LISTBOX 6\n"
    @"#define ITEM_TYPE_EDITFIELD 4\n"
    @"#define ITEM_TYPE_MULTI 12\n"
    @"#define ITEM_ALIGN_CENTER 1\n"
    @"#define WINDOW_STYLE_FILLED 1\n"
    @"#define FEEDER_UD_TEST 0x10\n";

static NSString *const UDMenuTestMenu =
    @"#include \"ui/menudef.h\"\n"
    @"\n"
    @"{\n"
    @"  assetGlobalDef {\n"
    @"    font \"fonts/ud_font\" 16\n"
    @"    smallFont \"fonts/ud_small\" 12\n"
    @"    fadeClamp 1.0\n"
    @"    fadeCycle 1\n"
    @"    fadeAmount 0.075\n"
    @"    shadowColor 0.1 0.1 0.1 0.25\n"
    @"  }\n"
    @"\n"
    @"  menuDef {\n"
    @"    name \"ud_test\"\n"
    @"    visible 0\n"
    @"    fullscreen 1\n"
    @"    rect 0 0 640 480\n"
    @"    style WINDOW_STYLE_FILLED\n"
    @"    backcolor 0 0 0 1\n"
    @"    focusColor 1 .75 0 1\n"
    @"    onOpen { setitemcolor fadebox backcolor 0 0 0 1 ; fadeout fadebox }\n"
    @"    // a button\n"
    @"    itemDef {\n"
    @"      name \"start\"\n"
    @"      text \"Start\"\n"
    @"      type ITEM_TYPE_BUTTON\n"
    @"      rect 10 20 100 -30\n"
    @"      textalign ITEM_ALIGN_CENTER\n"
    @"      textscale .3\n"
    @"      forecolor 1 1 1 1\n"
    @"      visible 1\n"
    @"      action { play \"sound/ud/click.wav\" ; open ud_other }\n"
    @"    }\n"
    @"    itemDef {\n"
    @"      name \"list\"\n"
    @"      type ITEM_TYPE_LISTBOX\n"
    @"      feeder FEEDER_UD_TEST\n"
    @"      elementheight 16\n"
    @"      columns 2 2 40 20 60 100 30\n"
    @"      notselectable\n"
    @"      doubleclick { uiScript ud_test }\n"
    @"    }\n"
    @"    itemDef {\n"
    @"      type ITEM_TYPE_MULTI\n"
    @"      cvar \"ud_quality\"\n"
    @"      cvarFloatList { \"Low\" 0 \"High\" 1 }\n"
    @"    }\n"
    @"    itemDef {\n"
    @"      type ITEM_TYPE_EDITFIELD\n"
    @"      cvar \"ud_name\"\n"
    @"      maxchars 20\n"
    @"    }\n"
    @"  }\n"
    @"}\n";

@interface UDMenuParserTests : XCTestCase
@end

@implementation UDMenuParserTests

- (UDMenuDisplay *)displayOf:(NSDictionary<NSString *, NSString *> *)files module:(UDMenuModule)module {
    UDMenuTestFiles *fileSystem = [[UDMenuTestFiles alloc] init];
    NSMutableDictionary *all = [@{ @"ui/menudef.h": UDMenuTestDefs } mutableCopy];
    [all addEntriesFromDictionary:files];
    fileSystem.files = all;
    return [[UDMenuDisplay alloc] initWithFileSystem:fileSystem module:module];
}

- (NSArray<NSString *> *)messagesOf:(UDMenuDisplay *)display {
    return [display.problems valueForKey:@"message"];
}

/// The text of @a range of @a text (bytes).
- (NSString *)text:(NSString *)text range:(NSRange)range {
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    return [[NSString alloc] initWithData:[data subdataWithRange:range] encoding:NSUTF8StringEncoding];
}

- (void)testAMenuAndItsItems {
    UDMenuDisplay *display = [self displayOf:@{ @"ui/ud_test.menu": UDMenuTestMenu } module:UDMenuModuleUI];
    NSArray<UDMenu *> *menus = [display parseMenuFile:@"ui/ud_test.menu"];
    XCTAssertEqual(menus.count, 1u, @"%@", display.problems);
    XCTAssertEqual(display.problems.count, 0u, @"%@", display.problems);
    UDMenu *menu = menus.firstObject;
    XCTAssertEqualObjects(menu->name, @"ud_test");
    XCTAssertEqual(menu->fullScreen, 1);
    XCTAssertEqual(menu->style, 1, @"a #define's value");
    XCTAssertFalse(menu->flags & WINDOW_VISIBLE);
    XCTAssertEqualWithAccuracy(menu->focusColor[1], 0.75f, 1e-6);
    XCTAssertEqualWithAccuracy(menu->fadeAmount, 0.075f, 1e-6, @"the assets' fades, read before it");
    XCTAssertEqual(menu->fadeCycle, 1);
    XCTAssertEqualObjects(menu->onOpen, @"\"setitemcolor\" \"fadebox\" \"backcolor\" 0 0 0 1 ; \"fadeout\" \"fadebox\" ",
                          @"a script as PC_Script_Parse keeps it");
    XCTAssertEqual(menu.items.count, 4u);

    UDMenuItem *button = menu.items[0];
    XCTAssertEqualObjects(button->name, @"start");
    XCTAssertEqualObjects(button->text, @"Start");
    XCTAssertEqual(button->type, 1);
    XCTAssertEqual(button->textalignment, 1);
    XCTAssertEqualWithAccuracy(button->textscale, 0.3f, 1e-6);
    XCTAssertEqualWithAccuracy(button->rectClient.h, -30.f, 1e-6, @"a sign before a number");
    XCTAssertTrue(button->flags & WINDOW_VISIBLE);
    XCTAssertTrue(button->flags & WINDOW_FORECOLORSET);
    XCTAssertEqualObjects(button->action, @"\"play\" \"sound/ud/click.wav\" ; \"open\" \"ud_other\" ");
    XCTAssertTrue(button->parent == menu);
    XCTAssertNil(button->typeData, @"a button has no type data");

    UDMenuItem *list = menu.items[1];
    UDMenuListBox *listBox = list.listBox;
    XCTAssertNotNil(listBox);
    XCTAssertEqualWithAccuracy(list->special, 16.f, 1e-6, @"the feeder");
    XCTAssertEqualWithAccuracy(listBox->elementHeight, 16.f, 1e-6);
    XCTAssertEqual(listBox->numColumns, 2);
    XCTAssertEqual(listBox->columnInfo[1].pos, 60);
    XCTAssertEqual(listBox->columnInfo[1].maxChars, 30);
    XCTAssertTrue(listBox->notselectable);
    XCTAssertEqualObjects(listBox->doubleClick, @"\"uiScript\" \"ud_test\" ");

    UDMenuMulti *multi = menu.items[2].multi;
    XCTAssertEqual(multi->count, 2);
    XCTAssertFalse(multi->strDef);
    XCTAssertEqualObjects(multi->cvarList[1], @"High");
    XCTAssertEqualWithAccuracy(multi->cvarValue[1], 1.f, 1e-6);

    UDMenuEditField *field = menu.items[3].editField;
    XCTAssertEqual(field->maxChars, 20);
    XCTAssertEqual(field->maxPaintChars, UD_MAX_EDITFIELD, @"an edit field's default");
    XCTAssertEqualWithAccuracy(field->minVal, -1.f, 1e-6, @"cvar's");

    UDMenuAssets *assets = display.assets;
    XCTAssertEqualObjects(assets->fontName[UDMenuFontText], @"fonts/ud_font");
    XCTAssertEqual(assets->fontPointSize[UDMenuFontSmall], 12);
    XCTAssertTrue(assets->fontRegistered, @"the UI's text font is registered by its assets");
    XCTAssertEqualWithAccuracy(assets->shadowFadeClamp, 0.25f, 1e-6);
}

- (void)testAFullScreenMenuPlacesItsItems {
    NSString *text = @"menuDef { fullscreen 1 rect 50 60 100 100 border 1 borderSize 2\n"
                     @"  itemDef { rect 10 20 30 40 }\n"
                     @"}\n"
                     @"menuDef { rect 50 60 100 100\n"
                     @"  itemDef { rect 10 20 30 40 border 1 }\n"
                     @"}\n";
    UDMenuDisplay *display = [self displayOf:@{ @"ui/ud_test.menu": text } module:UDMenuModuleUI];
    NSArray<UDMenu *> *menus = [display parseMenuFile:@"ui/ud_test.menu"];
    XCTAssertEqual(menus.count, 2u);
    UDMenu *full = menus[0];
    XCTAssertEqualWithAccuracy(full->rect.w, 640.f, 1e-6, @"Menu_PostParse");
    XCTAssertEqualWithAccuracy(full.items[0]->rect.x, 12.f, 1e-6, @"at the menu's 0, past its border");
    XCTAssertEqualWithAccuracy(full.items[0]->rect.y, 22.f, 1e-6);
    XCTAssertEqualWithAccuracy(menus[1].items[0]->rect.x, 61.f, 1e-6, @"past the item's own border of 1");
}

- (void)testAnUnknownKeywordIsAnErrorAndSkipped {
    NSString *text = @"menuDef {\n  name \"one\"\n  itemDef {\n    udbogus\n    text \"kept\"\n  }\n  udbogus2\n}\n";
    UDMenuDisplay *display = [self displayOf:@{ @"ui/ud_test.menu": text } module:UDMenuModuleUI];
    NSArray<UDMenu *> *menus = [display parseMenuFile:@"ui/ud_test.menu"];
    XCTAssertEqual(menus.count, 1u);
    XCTAssertEqualObjects(menus[0].items[0]->text, @"kept");
    XCTAssertEqualObjects([self messagesOf:display], (@[ @"unknown menu item keyword udbogus", @"unknown menu keyword udbogus2" ]));
    XCTAssertEqual(display.problems[0].line, 4);
    XCTAssertEqualObjects(display.problems[0].file, @"ui/ud_test.menu");
    XCTAssertTrue(display.problems[0].isError);
}

- (void)testAValueThatDoesNotParseDropsTheMenuAndTheRest {
    NSString *text = @"menuDef {\n  name \"bad\"\n  rect 0 0 wide 10\n}\n"
                     @"menuDef {\n  name \"good\"\n}\n";
    UDMenuDisplay *display = [self displayOf:@{ @"ui/ud_test.menu": text } module:UDMenuModuleUI];
    NSArray<UDMenu *> *menus = [display parseMenuFile:@"ui/ud_test.menu"];
    XCTAssertEqualObjects([self messagesOf:display], (@[ @"expected float but found wide", @"couldn't parse menu keyword rect" ]));
    XCTAssertEqual(menus.count, 0u, @"UI_ParseMenu reads on from \"10\", and stops at the bad menu's \"}\"");
}

- (void)testTooManyItemsAreReadAsTheMenusKeywords {
    NSMutableString *text = [NSMutableString stringWithString:@"menuDef {\n"];
    for (int i = 0; i < [UDMenuDialect teamArena].maxMenuItems + 1; i++) [text appendString:@"  itemDef { text \"x\" }\n"];
    [text appendString:@"}\n"];
    UDMenuDisplay *display = [self displayOf:@{ @"ui/ud_test.menu": text } module:UDMenuModuleUI];
    NSArray<UDMenu *> *menus = [display parseMenuFile:@"ui/ud_test.menu"];
    XCTAssertEqual(menus[0].items.count, (NSUInteger)[UDMenuDialect teamArena].maxMenuItems);
    XCTAssertEqualObjects([self messagesOf:display].firstObject, @"unknown menu keyword {", @"%@", display.problems);
}

- (void)testKeywordsKnowWhereTheyAre {
    UDMenuDisplay *display = [self displayOf:@{ @"ui/ud_test.menu": UDMenuTestMenu } module:UDMenuModuleUI];
    UDMenu *menu = [display parseMenuFile:@"ui/ud_test.menu"].firstObject;
    UDMenuKeyword *rect = nil, *style = nil;
    for (UDMenuKeyword *k in menu.keywords) {
        if ([k.keyword isEqualToString:@"rect"]) rect = k;
        if ([k.keyword isEqualToString:@"style"]) style = k;
    }
    XCTAssertEqualObjects([self text:UDMenuTestMenu range:rect.range], @"rect 0 0 640 480");
    XCTAssertEqual(rect.line, 17);
    XCTAssertEqualObjects([self text:UDMenuTestMenu range:style.range], @"style WINDOW_STYLE_FILLED", @"a define's name, as written");
    UDMenuItem *button = menu.items[0];
    XCTAssertTrue([[self text:UDMenuTestMenu range:button.sourceRange] hasPrefix:@"itemDef {\n      name \"start\""]);
    XCTAssertTrue([[self text:UDMenuTestMenu range:button.sourceRange] hasSuffix:@"open ud_other }\n    }"]);
    XCTAssertEqualObjects([button.keywords valueForKey:@"keyword"],
                          (@[ @"name", @"text", @"type", @"rect", @"textalign", @"textscale", @"forecolor", @"visible", @"action" ]));
    XCTAssertEqualObjects([self text:UDMenuTestMenu range:button.keywords[8].range],
                          @"action { play \"sound/ud/click.wav\" ; open ud_other }");
    XCTAssertTrue([[self text:UDMenuTestMenu range:menu.sourceRange] hasPrefix:@"menuDef {"]);
    XCTAssertTrue([[self text:UDMenuTestMenu range:menu.sourceRange] hasSuffix:@"maxchars 20\n    }\n  }"]);
}

- (void)testTheTextBeingEditedParsesAsItsFile {
    UDMenuDisplay *display = [self displayOf:@{} module:UDMenuModuleUI];
    NSString *text = [UDMenuTestMenu stringByReplacingOccurrencesOfString:@"\"Start\"" withString:@"\"Go\""];
    UDMenu *menu = [display parseMenuText:[text dataUsingEncoding:NSUTF8StringEncoding] name:@"ui/ud_test.menu"].firstObject;
    XCTAssertEqualObjects(menu.items[0]->text, @"Go", @"%@", display.problems);
    XCTAssertEqualObjects(menu.fileName, @"ui/ud_test.menu");
}

- (void)testMenusTxtLoadsItsMenus {
    NSDictionary *files = @{
        @"ui/menus.txt": @"// the menus\n{\n  loadMenu { \"ui/one.menu\" }\n  loadMenu { \"ui/two.menu\" }\n"
                         @"  loadMenu { \"ui/two\" \".menu\" }\n}\n",      // two strings are one: the precompiler's
        @"ui/one.menu": @"{ assetGlobalDef { fadeCycle 3 } menuDef { name \"one\" } }\n",
        @"ui/two.menu": @"{ menuDef { name \"two\" } menuDef { name \"three\" } }\n",
    };
    UDMenuDisplay *display = [self displayOf:files module:UDMenuModuleUI];
    [display loadMenus:@"ui/ud_missing.txt" reset:YES];
    XCTAssertEqualObjects([self messagesOf:display], @[ @"menu file not found: ui/ud_missing.txt, using default" ]);
    XCTAssertEqual(display.menus.count, 5u, @"two.menu's twice");
    XCTAssertEqual([display menuNamed:@"TWO"]->fadeCycle, 3, @"found by name, case ignored; with the assets' fade");
    XCTAssertNil([display menuNamed:@"four"]);
}

- (void)testHudTxtLoadsAsTheCGameDoes {
    NSDictionary *files = @{
        @"ui/hud.txt": @"// hud menu defs\n{\n  loadMenu { \"ui/ud_hud.menu\" ui/ud_missing.menu }\n}\n",
        @"ui/ud_hud.menu": @"{ assetGlobalDef { font \"fonts/ud_font\" 16 } menuDef { name \"hud\" font \"fonts/ud_menu\" } }\n",
        @"ui/testhud.menu": @"{ menuDef { name \"testhud\" } }\n",
    };
    UDMenuDisplay *display = [self displayOf:files module:UDMenuModuleCGame];
    [display loadMenus:@"ui/hud.txt" reset:NO];
    XCTAssertEqual(display.menus.count, 2u, @"%@", display.problems);
    XCTAssertEqualObjects(display.menus[0]->name, @"hud");
    XCTAssertEqualObjects(display.menus[1]->name, @"testhud", @"a missing file's fallback");
    XCTAssertEqualObjects(display.assets->fontName[UDMenuFontText], @"fonts/ud_menu",
                          @"the cgame's assets do not register the font: the menu's does");
}

- (void)testTheRetailMenusParse {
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
    NSUInteger main = ui.menus.count;
    [ui loadMenus:@"ui/ingame.txt" reset:NO];
    UDMenuDisplay *hud = [[UDMenuDisplay alloc] initWithFileSystem:workspace.fileSystem module:UDMenuModuleCGame];
    [hud loadMenus:@"ui/hud.txt" reset:YES];
    NSUInteger items = 0;
    for (UDMenu *menu in [ui.menus arrayByAddingObjectsFromArray:hud.menus]) items += menu.items.count;
    NSLog(@"Team Arena: %lu menus (%lu main, %lu in game), %lu HUD menus, %lu items", (unsigned long)ui.menus.count,
          (unsigned long)main, (unsigned long)(ui.menus.count - main), (unsigned long)hud.menus.count, (unsigned long)items);
    for (UDMenuProblem *problem in [ui.problems arrayByAddingObjectsFromArray:hud.problems]) NSLog(@"  %@", problem);
    XCTAssertGreaterThan(main, 0u);
    XCTAssertGreaterThan(ui.menus.count, main);
    XCTAssertGreaterThan(hud.menus.count, 0u);
    XCTAssertNotNil([ui menuNamed:@"main"]);
    XCTAssertEqual(ui.problems.count + hud.problems.count, 0u, @"the game's menus parse as the game reads them");
    [workspace shutdown];
    [[NSFileManager defaultManager] removeItemAtPath:save error:NULL];
}

@end
