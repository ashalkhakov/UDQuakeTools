/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuDialectTests — the games' menus read and run as each reads and
 * runs them (UDMenuDialect): Return to Castle Wolfenstein's (iortcw's
 * ui_shared.c), Jedi Academy's multiplayer and single player (as
 * docs/specs/jka/menus.md describes them), against Team Arena's.
 */

#import <XCTest/XCTest.h>
#import "UDMenuDisplay.h"
#import "UDMenuScripting.h"
#import "UDMenuTestFiles.h"

@interface UDMenuDialectTests : XCTestCase
@end

@implementation UDMenuDialectTests

- (UDMenuDisplay *)displayOf:(NSDictionary<NSString *, NSString *> *)files module:(UDMenuModule)module
                     dialect:(UDMenuDialect *)dialect {
    UDMenuTestFiles *fileSystem = [[UDMenuTestFiles alloc] init];
    fileSystem.files = files;
    return [[UDMenuDisplay alloc] initWithFileSystem:fileSystem module:module dialect:dialect];
}

- (NSArray<NSString *> *)messagesOf:(UDMenuDisplay *)display {
    return [display.problems valueForKey:@"message"];
}

- (void)testEachGameHasItsDialectsAndAFilesFormatPicksOne {
    XCTAssertEqualObjects([UDMenuDialect dialectsOfGame:UDGameTypeQuake3], @[ [UDMenuDialect teamArena] ]);
    UDGameProfile *rtcw = [UDGameProfile builtInProfileWithIdentifier:@"rtcw"];
    UDGameProfile *jka = [UDGameProfile builtInProfileWithIdentifier:@"jka"];
    XCTAssertEqualObjects([UDMenuDialect dialectsOfFormat:@"rtcw.menu" inProfile:rtcw],
                          (@[ [UDMenuDialect wolfSinglePlayer], [UDMenuDialect wolfMultiplayer] ]));
    XCTAssertEqualObjects([UDMenuDialect dialectsOfFormat:@"rtcw.mpmenu" inProfile:rtcw],
                          (@[ [UDMenuDialect wolfMultiplayer], [UDMenuDialect wolfSinglePlayer] ]), @"its format's first");
    XCTAssertEqual([UDMenuDialect dialectsOfFormat:@"jka.mpmenu" inProfile:jka].firstObject, [UDMenuDialect jediAcademyMultiplayer]);
    XCTAssertEqualObjects([UDMenuDialect dialectsOfFormat:nil inProfile:jka].firstObject, [UDMenuDialect jediAcademyMultiplayer],
                          @"a file no format takes: the profile's menu formats, in its order");
    XCTAssertEqualObjects([UDMenuDialect dialectsOfFormat:nil inProfile:[UDGameProfile builtInProfileWithIdentifier:@"doom3"]], @[],
                          @"no menus in a profile that names none: no guess by the game or the path");
    XCTAssertEqualObjects([[UDMenuDialect jediAcademyMultiplayer].menuLists valueForKey:@"path"],
                          (@[ @"ui/jampmenus.txt", @"ui/jampingame.txt", @"ui/jahud.txt" ]));
}

- (void)testAKeywordIsInTheTablesOfTheGamesThatHaveIt {
    UDMenuDialect *ta = [UDMenuDialect teamArena], *wolfMP = [UDMenuDialect wolfMultiplayer];
    UDMenuDialect *jaMP = [UDMenuDialect jediAcademyMultiplayer], *jaSP = [UDMenuDialect jediAcademySinglePlayer];
    XCTAssertTrue([ta.menuKeywords containsObject:@"fullscreen"]);
    XCTAssertFalse([ta.menuKeywords containsObject:@"modal"]);
    XCTAssertTrue([wolfMP.menuKeywords containsObject:@"modal"]);
    XCTAssertFalse([[UDMenuDialect wolfSinglePlayer].menuKeywords containsObject:@"modal"]);
    XCTAssertEqualObjects(NSStringFromSelector([jaSP menuKeywordParser:"IGNOREESCAPE"]), @"MenuParse_ignoreescape:",
                          @"looked up as KeywordHash_Find does, the case ignored");
    XCTAssertTrue([jaMP menuKeywordParser:"ignoreescape"] == NULL);
    XCTAssertTrue([jaMP.scriptCommands containsObject:@"setitemrectcvar"]);
    XCTAssertFalse([jaMP.scriptCommands containsObject:@"conditionalopen"]);
    XCTAssertEqualObjects([ta nameOfItemType:14], nil);
    XCTAssertEqualObjects([wolfMP nameOfItemType:14], @"ITEM_TYPE_MENUMODEL");
    XCTAssertEqualObjects([jaMP nameOfItemType:14], @"ITEM_TYPE_TEXTSCROLL");
}

- (void)testWolfensteinsMenusTakeKeysAndMultiplayersAreModal {
    NSString *menu = @"menuDef {\n"
                     @"  name \"ud_notes\"\n"
                     @"  modal\n"
                     @"  execKey \"n\" { open ud_next }\n"
                     @"  execKeyInt 13 { close ud_notes }\n"
                     @"  itemDef { type 14 asset_model \"models/ud/box.md3\" model_angle 90 }\n"
                     @"}\n";
    UDMenuDisplay *display = [self displayOf:@{ @"ui_mp/ud_notes.menu": menu } module:UDMenuModuleUI
                                     dialect:[UDMenuDialect wolfMultiplayer]];
    UDMenu *notes = [display parseMenuFile:@"ui_mp/ud_notes.menu"].firstObject;
    XCTAssertEqual(display.problems.count, 0u, @"%@", display.problems);
    XCTAssertTrue(notes->flags & WINDOW_MODAL);
    XCTAssertEqualObjects(notes->onKey['n'], @"\"open\" \"ud_next\" ");
    XCTAssertEqualObjects(notes->onKey[13], @"\"close\" \"ud_notes\" ");
    XCTAssertNotNil(notes.items.firstObject.model, @"14 is RTCW's menu model");

    display = [self displayOf:@{ @"ui/ud_notes.menu": menu } module:UDMenuModuleUI dialect:[UDMenuDialect wolfSinglePlayer]];
    [display parseMenuFile:@"ui/ud_notes.menu"];
    XCTAssertEqualObjects([self messagesOf:display].firstObject, @"unknown menu keyword modal",
                          @"single player's menus are not modal");
}

- (void)testWolfensteinsSinglePlayerHasAHandwritingFont {
    NSString *menu = @"{\n  assetGlobalDef {\n    handwritingFont \"fonts/ud_hand\" 24\n  }\n}\n";
    UDMenuDisplay *display = [self displayOf:@{ @"ui/ud_assets.menu": menu } module:UDMenuModuleUI
                                     dialect:[UDMenuDialect wolfSinglePlayer]];
    [display parseMenuFile:@"ui/ud_assets.menu"];
    XCTAssertEqualObjects(display.assets->fontName[UDMenuFontHandwriting], @"fonts/ud_hand");
    XCTAssertEqual(display.assets->fontPointSize[UDMenuFontHandwriting], 24);
}

- (void)testJediAcademyMultiplayersUIHasItsGlobalDefinesAndStringKeys {
    NSDictionary *files = @{
        @"ui/jamp/menudef.h": @"#define ITEM_TYPE_BUTTON 1\n#define UD_DESC_X 320\n",
        @"ui/jamp/ud_main.menu": @"menuDef {\n"
                                 @"  name \"ud_main\"\n"
                                 @"  descX UD_DESC_X\n"
                                 @"  descColor 1 .5 0 1\n"
                                 @"  forecolor -1\n"
                                 @"  itemDef { type ITEM_TYPE_BUTTON text @MENUS_UD_PLAY descText @MENUS_UD_PLAY_DESC }\n"
                                 @"}\n"
    };
    UDMenuDisplay *display = [self displayOf:files module:UDMenuModuleUI dialect:[UDMenuDialect jediAcademyMultiplayer]];
    UDMenu *main = [display parseMenuFile:@"ui/jamp/ud_main.menu"].firstObject;
    XCTAssertEqual(display.problems.count, 0u, @"%@", display.problems);
    XCTAssertEqual(main->descX, 320, @"ui/jamp/menudef.h's, its defines read before the file's");
    XCTAssertEqualWithAccuracy(main->descColor[1], 0.5f, 1e-6);
    XCTAssertTrue(main->flags & WINDOW_PLAYERCOLOR, @"a negative forecolor is the player's");
    XCTAssertFalse(main->flags & WINDOW_FORECOLORSET);
    UDMenuItem *play = main.items.firstObject;
    XCTAssertEqual(play->type, 1);
    XCTAssertEqualObjects(play->text, @"@MENUS_UD_PLAY", @"a StringEd key, one name");
    XCTAssertEqualObjects(play->descText, @"@MENUS_UD_PLAY_DESC");

    // the cgame loads no global defines
    display = [self displayOf:files module:UDMenuModuleCGame dialect:[UDMenuDialect jediAcademyMultiplayer]];
    [display parseMenuFile:@"ui/jamp/ud_main.menu"];
    XCTAssertGreaterThan(display.problems.count, 0u);
}

- (void)testJediAcademySinglePlayerReadsWordsAndNamesAndWarns {
    NSString *menu = @"{\n"
                     @"  assetGlobalDef {\n"
                     @"    mediumFont \"ud_medium\" 20\n"
                     @"    forceChosenSound \"sound/ud/chosen\"\n"
                     @"  }\n"
                     @"  menuDef {\n"
                     @"    name ud_main\n"
                     @"    style WINDOW_STYLE_FILLED\n"
                     @"    descAlignment ITEM_ALIGN_CENTER\n"
                     @"    ignoreescape 1\n"
                     @"    udunknown\n"
                     @"    itemDef {\n"
                     @"      type ITEM_TYPE_BUTTON\n"
                     @"      textalign ITEM_ALIGN_RIGHT\n"
                     @"      style WINDOW_STYLE_UD\n"
                     @"      text \"Play\"\n"
                     @"    }\n"
                     @"  }\n"
                     @"}\n";
    UDMenuDisplay *display = [self displayOf:@{ @"ui/ud_main.menu": menu } module:UDMenuModuleUI
                                     dialect:[UDMenuDialect jediAcademySinglePlayer]];
    UDMenu *main = [display parseMenuFile:@"ui/ud_main.menu"].firstObject;
    XCTAssertNotNil(main, @"%@", display.problems);
    XCTAssertEqualObjects(main->name, @"ud_main");
    XCTAssertEqual(main->style, WINDOW_STYLE_FILLED, @"a name looked up, not a #define");
    XCTAssertEqual(main->descAlignment, ITEM_ALIGN_CENTER);
    XCTAssertTrue(main->flags & WINDOW_IGNORE_ESCAPE);
    XCTAssertEqualObjects(display.assets->fontName[UDMenuFontMedium], @"ud_medium");
    XCTAssertTrue(display.assets->fontRegistered);
    XCTAssertEqualObjects(display.assets->sounds[@"forceChosenSound"], @"sound/ud/chosen");
    UDMenuItem *play = main.items.firstObject;
    XCTAssertEqual(play->type, ITEM_TYPE_BUTTON);
    XCTAssertEqual(play->textalignment, ITEM_ALIGN_RIGHT);
    XCTAssertEqualObjects(play->text, @"Play");
    // warnings, the parse going on
    XCTAssertEqualObjects([self messagesOf:display], (@[ @"udunknown: no such menu keyword",
                                                         @"WINDOW_STYLE_UD: no such window style" ]));
    XCTAssertFalse(display.problems.firstObject.isError);
}

- (void)testJediAcademysCommandsAndTheirDifferences {
    NSString *menu = @"menuDef {\n"
                     @"  name \"ud_main\"\n"
                     @"  itemDef { name \"title\" text \"Old\" rect 0 0 100 20 }\n"
                     @"  itemDef { name \"button\" rect 0 20 100 20 }\n"
                     @"}\n"
                     @"menuDef { name \"ud_other\" }\n";
    UDMenuDisplay *display = [self displayOf:@{ @"ui/jamp/ud_main.menu": menu } module:UDMenuModuleUI
                                     dialect:[UDMenuDialect jediAcademyMultiplayer]];
    [display parseMenuFile:@"ui/jamp/ud_main.menu"];
    UDMenu *main = [display menuNamed:@"ud_main"];
    [display openMenuNamed:@"ud_main"];
    [display openMenuNamed:@"ud_other"];
    UDMenuItem *button = main.items[1];
    [display setCvar:@"ud_rect" value:@"5 6 70 8"];
    [button runScript:@"setitemtext title \"New\" ; setitemrectcvar title ud_rect ; setcvartocvar ud_copy ud_rect ; close all"
              display:display];
    UDMenuItem *title = main.items[0];
    XCTAssertEqualObjects(title->text, @"New");
    XCTAssertEqualWithAccuracy(title->rect.x, 5.f + main->rect.x, 1e-6, @"the cvar's, in the menu's");
    XCTAssertEqualWithAccuracy(title->rect.w, 70.f, 1e-6);
    XCTAssertEqualObjects([display cvarString:@"ud_copy"], @"5 6 70 8");
    XCTAssertFalse(main->flags & WINDOW_VISIBLE, @"Jedi Academy's close all closes them all");
    XCTAssertFalse([display menuNamed:@"ud_other"]->flags & WINDOW_VISIBLE);

    // Team Arena's has none of them, and "all" is a menu's name
    display = [self displayOf:@{ @"ui/ud_main.menu": menu } module:UDMenuModuleUI dialect:[UDMenuDialect teamArena]];
    [display parseMenuFile:@"ui/ud_main.menu"];
    main = [display menuNamed:@"ud_main"];
    [display openMenuNamed:@"ud_main"];
    [main.items[1] runScript:@"setitemtext title \"New\" ; close all" display:display];
    XCTAssertEqualObjects(main.items[0]->text, @"Old", @"the game's own command, skipped");
    XCTAssertTrue(main->flags & WINDOW_VISIBLE);
}

- (void)testAJediAcademyDeferredScriptRunsLater {
    NSString *menu = @"menuDef { name \"ud_main\" itemDef { name \"button\" } }\nmenuDef { name \"ud_warning\" }\n";
    UDMenuDisplay *display = [self displayOf:@{ @"ui/ud_main.menu": menu } module:UDMenuModuleUI
                                     dialect:[UDMenuDialect jediAcademySinglePlayer]];
    [display parseMenuFile:@"ui/ud_main.menu"];
    UDMenuItem *button = [display menuNamed:@"ud_main"].items.firstObject;
    [display setCvar:@"ui_r_modified" value:@"1"];
    [button runScript:@"defer VideoSetup ud_warning ; setcvar ud_applied 1" display:display];
    XCTAssertTrue([display menuNamed:@"ud_warning"]->flags & WINDOW_VISIBLE, @"its warning menu opened");
    XCTAssertEqualObjects([display cvarString:@"ud_applied"], @"", @"the rest put off");
    [button runScript:@"rundeferred" display:display];
    XCTAssertEqualObjects([display cvarString:@"ud_applied"], @"1");
}

- (void)testJediAcademySinglePlayerAloneReadsSomeValuesByName {
    UDMenuDialect *sp = [UDMenuDialect jediAcademySinglePlayer];
    for (NSString *keyword in @[ @"type", @"STYLE", @"textalign", @"descAlignment", @"flag" ]) {
        XCTAssertTrue([sp readsValueByNameOfKeyword:keyword], @"%@", keyword);
    }
    XCTAssertFalse([sp readsValueByNameOfKeyword:@"textstyle"], @"a number");
    XCTAssertFalse([sp readsValueByNameOfKeyword:@"border"]);
    for (UDMenuDialect *dialect in @[ [UDMenuDialect teamArena], [UDMenuDialect wolfSinglePlayer], [UDMenuDialect jediAcademyMultiplayer] ]) {
        XCTAssertFalse([dialect readsValueByNameOfKeyword:@"style"], @"%@: a number, or a define", dialect.name);
    }
}

- (void)testAnItemTypesShortName {
    XCTAssertEqualObjects([[UDMenuDialect teamArena] shortNameOfItemType:1], @"BUTTON");
    XCTAssertEqualObjects([[UDMenuDialect jediAcademyMultiplayer] shortNameOfItemType:14], @"TEXTSCROLL");
    XCTAssertNil([[UDMenuDialect teamArena] shortNameOfItemType:14]);
}

@end
