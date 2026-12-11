/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuEditingTests.m — a menu file edited a keyword at a time: only the
 * keyword's tokens change in the text, the window reads it again (a macro
 * of the file's #include too), the places recorded after it move; a value
 * that does not read is refused; a keyword added on a line of its own,
 * one taken out leaving the engine's default.
 */

#import <XCTest/XCTest.h>
#import "UDMenuDefs.h"
#import "UDMenuDisplay.h"
#import "UDMenuEditing.h"
#import "UDMenuScripting.h"
#import "UDMenuScriptCommands.h"
#import "UDMenuTestFiles.h"

static NSString *const UDMenuEditDefs =
    @"#define ITEM_TYPE_TEXT 0\n"
    @"#define ITEM_TYPE_BUTTON 1\n";

static NSString *const UDMenuEditFile =
    @"#include \"ui/menudef.h\"\n"
    @"{\n"
    @"  menuDef {\n"
    @"    name \"ud\"   // the menu\n"
    @"    rect 100 50 300 200\n"
    @"    itemDef {\n"
    @"      name a\n"
    @"      type ITEM_TYPE_TEXT\n"
    @"      rect 10 10 100 20   // where it is\n"
    @"      text \"A\"\n"
    @"    }\n"
    @"    itemDef {\n"
    @"      name b\n"
    @"      rect 10 40 100 20\n"
    @"      text \"B\"\n"
    @"    }\n"
    @"  }\n"
    @"}\n";

@interface UDMenuEditingTests : XCTestCase
@end

@implementation UDMenuEditingTests {
    UDMenuDisplay *_display;
    NSData *_text;
}

- (UDMenu *)load {
    UDMenuTestFiles *files = [[UDMenuTestFiles alloc] init];
    files.files = @{ @"ui/menudef.h": UDMenuEditDefs };
    _display = [[UDMenuDisplay alloc] initWithFileSystem:files module:UDMenuModuleUI];
    _text = UDLatin1Data(UDMenuEditFile);
    [_display parseMenuText:_text name:@"ui/ud.menu"];
    XCTAssertEqual(_display.problems.count, 0u, @"%@", _display.problems);
    return [_display menuNamed:@"ud"];
}

- (NSString *)textString {
    return [[NSString alloc] initWithData:_text encoding:NSISOLatin1StringEncoding];
}

/// @a keyword of @a window made @a value: checked, the text edited, the
/// places moved, the window read again.
- (BOOL)set:(NSString *)keyword value:(NSString *)value of:(UDMenuWindow *)window problem:(NSString **)problem {
    UDTextEdit *edit = [window editSettingKeyword:keyword value:value inText:_text];
    NSData *after = [edit applyTo:_text];
    if (![window canReadEdit:edit inText:after display:_display problem:problem]) return NO;
    _text = after;
    [_display followEdit:edit ofFile:@"ui/ud.menu"];
    return [window readEdit:edit inText:after display:_display];
}

- (void)testSettingAKeywordChangesItsTokensAloneAndTheItemReadsIt {
    UDMenu *menu = [self load];
    UDMenuItem *a = menu.items[0], *b = menu.items[1];
    XCTAssertEqual(a->rect.x, 110.0f, @"placed in its menu");

    XCTAssertTrue([self set:@"rect" value:@"20 15 120 24" of:a problem:NULL]);
    NSString *expected = [UDMenuEditFile stringByReplacingOccurrencesOfString:@"rect 10 10 100 20   // where it is"
                                                                   withString:@"rect 20 15 120 24   // where it is"];
    XCTAssertEqualObjects([self textString], expected, @"its comment, its spacing as they were");
    XCTAssertEqual(a->rectClient.x, 20.0f);
    XCTAssertEqual(a->rectClient.h, 24.0f);
    XCTAssertEqual(a->rect.x, 120.0f, @"placed again");

    // what is after it moved: b's keywords read where they now are
    XCTAssertEqualObjects([[b keywordNamed:@"text"] valueInText:_text], @"\"B\"");
    XCTAssertEqualObjects([[a keywordNamed:@"rect"] valueInText:_text], @"20 15 120 24");
    XCTAssertTrue([self set:@"rect" value:@"10 44 100 20" of:b problem:NULL]);
    XCTAssertEqual(b->rectClient.y, 44.0f);
    XCTAssertTrue([[self textString] containsString:@"name b\n      rect 10 44 100 20\n"]);
}

- (void)testAValueReadsTheFilesMacros {
    UDMenu *menu = [self load];
    UDMenuItem *a = menu.items[0];
    XCTAssertTrue([self set:@"type" value:@"ITEM_TYPE_BUTTON" of:a problem:NULL]);
    XCTAssertEqual(a->type, 1);
    XCTAssertTrue([[self textString] containsString:@"type ITEM_TYPE_BUTTON\n"]);
}

- (void)testAValueThatDoesNotReadIsRefusedAndNothingChanges {
    UDMenu *menu = [self load];
    UDMenuItem *a = menu.items[0];
    NSString *problem = nil;
    XCTAssertFalse([self set:@"rect" value:@"10 10" of:a problem:&problem]);
    XCTAssertNotNil(problem);
    XCTAssertFalse([self set:@"rect" value:@"1 2 3 4 5" of:a problem:&problem], @"more than the value");
    XCTAssertTrue([problem containsString:@"5"], @"%@", problem);
    XCTAssertEqualObjects([self textString], UDMenuEditFile);
    XCTAssertEqual(a->rectClient.w, 100.0f);
}

- (void)testAKeywordNotThereIsAddedOnALineOfItsOwn {
    UDMenu *menu = [self load];
    UDMenuItem *b = menu.items[1];
    XCTAssertTrue([self set:@"textscale" value:@"0.3" of:b problem:NULL]);
    XCTAssertTrue([[self textString] containsString:@"      text \"B\"\n      textscale 0.3\n    }\n"], @"%@", [self textString]);
    XCTAssertEqualWithAccuracy(b->textscale, 0.3f, 0.0001f);
    XCTAssertEqualObjects([[b keywordNamed:@"textscale"] valueInText:_text], @"0.3");

    // a menu's goes before its items
    XCTAssertTrue([self set:@"fullscreen" value:@"0" of:menu problem:NULL]);
    XCTAssertTrue([[self textString] containsString:@"    rect 100 50 300 200\n    fullscreen 0\n    itemDef {"], @"%@", [self textString]);
    XCTAssertEqualObjects([[b keywordNamed:@"textscale"] valueInText:_text], @"0.3", @"moved with it");
}

- (void)testAKeywordTakenOutLeavesTheDefault {
    UDMenu *menu = [self load];
    UDMenuItem *b = menu.items[1];
    UDTextEdit *edit = [b editRemovingKeyword:@"rect" inText:_text];
    XCTAssertNotNil(edit);
    _text = [edit applyTo:_text];
    [_display followEdit:edit ofFile:@"ui/ud.menu"];
    XCTAssertTrue([[self textString] containsString:@"      name b\n      text \"B\"\n"], @"the line gone: %@", [self textString]);

    UDMenuItem *reread = (UDMenuItem *)[_display rereadWindow:b fromText:_text];
    XCTAssertNotNil(reread, @"%@ %@", _display.problems, [self textString]);
    XCTAssertEqual(menu.items[1], reread, @"in its place");
    XCTAssertEqual(reread->rectClient.w, 0.0f, @"Item_Init's");
    XCTAssertEqualObjects(reread->text, @"B");
    XCTAssertEqualObjects([[reread keywordNamed:@"text"] valueInText:_text], @"\"B\"");
    XCTAssertNil([reread keywordNamed:@"rect"]);
    XCTAssertEqualObjects([_display pathOfWindow:reread], (@[@0, @1]));
    XCTAssertEqual([_display windowAtPath:(@[@0, @1]) ofFile:@"ui/ud.menu"], reread);
}

- (void)testTheMenusRectMovesItsItems {
    UDMenu *menu = [self load];
    NSString *problem = nil;
    XCTAssertTrue([self set:@"rect" value:@"0 0 300 200" of:menu problem:&problem], @"%@", problem);
    XCTAssertEqual(menu->rect.x, 0.0f);
    XCTAssertEqual(menu.items[0]->rect.x, 10.0f);
    XCTAssertEqual(menu.items[1]->rect.y, 40.0f);
}

- (void)testADragsRectIsNotTheFilesUntilWritten {
    UDMenu *menu = [self load];
    UDMenuItem *a = menu.items[0];
    [a moveToKeywordRect:(UDMenuRect){ 30, 30, 100, 20 }];
    XCTAssertEqual(a->rect.x, 130.0f);
    XCTAssertEqualObjects([[a keywordNamed:@"rect"] valueInText:_text], @"10 10 100 20");
    XCTAssertEqualObjects(UDNumberText(30), @"30");
    XCTAssertEqualObjects(UDNumberText(-2.5f), @"-2.5");
}

- (void)testAKeywordOfNoValueIsWrittenAlone {
    UDMenu *menu = [self load];
    UDMenuItem *b = menu.items[1];
    XCTAssertTrue([self set:@"decoration" value:@"" of:b problem:NULL]);
    XCTAssertTrue([[self textString] containsString:@"      text \"B\"\n      decoration\n    }\n"], @"%@", [self textString]);
    XCTAssertTrue(b->flags & WINDOW_DECORATION);
    XCTAssertEqualObjects([[b keywordNamed:@"decoration"] valueInText:_text], @"");
}

- (void)testItsWindowsNamesTypesAndMenus {
    UDMenu *menu = [self load];
    UDMenuItem *a = menu.items[0];
    XCTAssertEqualObjects(menu.windowName, @"ud");
    XCTAssertEqualObjects(a.windowName, @"a");
    XCTAssertEqual(a.itemType, ITEM_TYPE_TEXT);
    XCTAssertEqual(a.menu, menu);
    XCTAssertEqualObjects(a.itemText, @"A");
}

- (void)testAValuesWordsStringsAndBlocks {
    XCTAssertEqualObjects([UDMenuKeyword wordsOfValue:@"  1 .5\t-2 "], (@[@"1", @".5", @"-2"]));
    XCTAssertEqualObjects([UDMenuKeyword wordsOfValue:@"\"a b\" { x ; { y } } c"], (@[@"\"a b\"", @"{ x ; { y } }", @"c"]));
    XCTAssertEqualObjects([UDMenuKeyword valueOfString:@"Play Now"], @"\"Play Now\"");
    XCTAssertEqualObjects([UDMenuKeyword stringOfValue:@"\"Play Now\""], @"Play Now");
    XCTAssertEqualObjects([UDMenuKeyword stringOfValue:@"play"], @"play", @"a word as it is");
    XCTAssertEqualObjects([UDMenuKeyword valueOfBlock:@" open main ; "], @"{ open main ; }");
    XCTAssertEqualObjects([UDMenuKeyword blockOfValue:@"{ open main ; }"], @"open main ;");
    XCTAssertEqualObjects([UDMenuKeyword blockOfValue:@"open"], @"open");
}

- (void)testANewMenuIsAddedAfterTheLastReadAndTakenOut {
    UDMenu *menu = [self load];
    NSString *menuText = [_display textOfNewMenu];
    XCTAssertTrue([menuText hasPrefix:@"menuDef {\n\tname menu2\n"], @"%@", menuText);
    UDTextEdit *edit = [_display editAddingMenuText:menuText toFile:@"ui/ud.menu" inText:_text];
    NSData *after = [edit applyTo:_text];
    UDMenu *added = [_display menuOfEdit:edit inText:after file:@"ui/ud.menu"];
    XCTAssertNotNil(added);
    _text = after;
    [_display followEdit:edit ofFile:@"ui/ud.menu"];
    [_display insertMenu:added atIndex:1 ofFile:@"ui/ud.menu"];
    XCTAssertTrue([[self textString] hasSuffix:@"    }\n  }\n  menuDef {\n  \tname menu2\n  \trect 120 90 400 300\n"
                   @"  \tstyle 1\n  \tbackcolor 0 0 0 .8\n  \tborder 1\n  \tbordercolor .5 .5 .5 1\n"
                   @"  \tfocuscolor 1 .75 0 1\n  \tvisible 0\n  }\n}\n"], @"%@", [self textString]);
    XCTAssertEqualObjects([_display menuNamed:@"menu2"], added);
    XCTAssertEqualObjects([_display pathOfWindow:added], @[@1]);
    XCTAssertEqualObjects([added textIn:_text], menuText, @"its lines as they were added");

    UDTextEdit *removing = [added editRemovingInText:_text];
    [_display removeMenu:added];
    _text = [removing applyTo:_text];
    [_display followEdit:removing ofFile:@"ui/ud.menu"];
    XCTAssertEqualObjects([self textString], UDMenuEditFile);
    XCTAssertNil([_display menuNamed:@"menu2"]);
    XCTAssertEqualObjects([_display menusOfFile:@"ui/ud.menu"], @[menu]);
}

- (void)testAMenuIsAddedInAFileOfNone {
    [self load];
    UDTextEdit *edit = [_display editAddingMenuText:@"menuDef {\n\tname m\n}" toFile:@"ui/none.menu"
                                             inText:UDLatin1Data(@"{\n}\n")];
    NSData *after = [edit applyTo:UDLatin1Data(@"{\n}\n")];
    XCTAssertEqualObjects([[NSString alloc] initWithData:after encoding:NSISOLatin1StringEncoding],
                          @"{\n\tmenuDef {\n\t\tname m\n\t}\n}\n");
    XCTAssertNotNil([_display menuOfEdit:edit inText:after file:@"ui/none.menu"]);
}

- (void)testANewItemOfATypeReadsAsIt {
    UDMenu *menu = [self load];
    NSString *itemText = [menu textOfNewItemOfType:ITEM_TYPE_LISTBOX word:@"6"];
    XCTAssertTrue([itemText hasPrefix:@"itemDef {\n\tname item3\n\ttype 6\n"], @"%@", itemText);
    UDTextEdit *edit = [menu editAddingItemText:itemText inText:_text];
    NSData *after = [edit applyTo:_text];
    NSArray<UDMenuItem *> *items = [_display itemsOfEdit:edit inText:after menu:menu];
    XCTAssertEqual(items.count, 1u);
    XCTAssertEqual(items.firstObject.itemType, ITEM_TYPE_LISTBOX);
    XCTAssertEqualObjects(items.firstObject.windowName, @"item3");
    NSString *button = [menu textOfNewItemOfType:ITEM_TYPE_BUTTON word:@"ITEM_TYPE_BUTTON"];
    edit = [menu editAddingItemText:button inText:_text];
    items = [_display itemsOfEdit:edit inText:[edit applyTo:_text] menu:menu];
    XCTAssertEqual(items.firstObject.itemType, ITEM_TYPE_BUTTON, @"its type's name, the file's macro");
    XCTAssertEqualObjects(items.firstObject.itemText, @"item3");
}

#pragma mark - What the windows and the display know of their text

- (void)testAWindowsKeywordsValuesAndRect {
    UDMenu *menu = [self load];
    UDMenuItem *a = menu.items[0];
    XCTAssertEqualObjects(a.windowDialect, [UDMenuDialect teamArena]);
    XCTAssertTrue([a takesKeyword:@"RECT"]);
    XCTAssertTrue([a takesKeyword:@"cvarStrList"]);
    XCTAssertFalse([a takesKeyword:@"onOpen"], @"a menu's");
    XCTAssertTrue([menu takesKeyword:@"onOpen"]);
    XCTAssertFalse([a takesKeyword:@""]);
    XCTAssertEqualObjects([a valueOfKeyword:@"text" inText:_text], @"\"A\"");
    XCTAssertNil([a valueOfKeyword:@"forecolor" inText:_text]);
    XCTAssertEqualObjects(a.rectValue, @"10 10 100 20");
    XCTAssertEqualObjects([a lastKeywordOf:(@[@"text", @"name"])], @"text", @"the one it has last");
    XCTAssertNil([a lastKeywordOf:[UDMenuItem conditionKeywords]]);
    XCTAssertEqualObjects(menu.scriptKeywords, [UDMenuDialect teamArena].menuScriptKeywords);
    XCTAssertEqualObjects(a.scriptKeywords, [UDMenuDialect teamArena].itemScriptKeywords);
    XCTAssertEqualObjects(a.typeName, @"text");
}

- (void)testAValuesWordMadeMovedAndColoured {
    UDMenu *menu = [self load];
    UDMenuItem *a = menu.items[0];
    XCTAssertEqualObjects([a valueOfKeyword:@"rect" withWord:@"5" atPart:0 count:4 color:NO inText:_text], @"5 10 100 20");
    XCTAssertEqualObjects([a valueOfKeyword:@"forecolor" withWord:@".5" atPart:1 count:4 color:YES inText:_text],
                          @"0 .5 0 1", @"those it lacks 0, a colour's alpha 1");
    XCTAssertNil([a valueOfKeyword:@"forecolor" withWord:@"" atPart:1 count:4 color:YES inText:_text], @"all empty: out");
    XCTAssertEqualObjects([a valueOfKeyword:@"rect" movingPart:0 by:-15 count:4 color:NO inText:_text], @"-5 10 100 20");
    XCTAssertEqualObjects([a valueOfKeyword:@"rect" movingPart:2 by:-200 count:4 color:NO inText:_text], @"10 10 0 20",
                          @"a size never below 0");
    XCTAssertEqualObjects([a valueOfColorKeyword:@"forecolor" red:1 green:0.25 blue:0.12345 inText:_text], @"1 0.25 0.123 1");
}

- (void)testSeveralWindowsRectsMoveByAsMuchAsTheFirsts {
    UDMenu *menu = [self load];
    UDMenuItem *a = menu.items[0], *b = menu.items[1];
    XCTAssertEqualObjects(([UDMenuWindow valuesOfKeyword:@"rect" withWord:@"15" atPart:1 count:4 color:NO ofWindows:@[ a, b ] inText:_text]),
                          (@[ @"10 15 100 20", @"10 45 100 20" ]), @"their places to one another kept");
    XCTAssertEqualObjects(([UDMenuWindow valuesOfKeyword:@"rect" withWord:@"15" atPart:1 count:4 color:NO ofWindows:@[ b ] inText:_text]),
                          (@[ @"10 15 100 20" ]), @"one: the word");
    XCTAssertEqualObjects(([UDMenuWindow valuesOfKeyword:@"rect" withWord:@"X" atPart:1 count:4 color:NO ofWindows:@[ a, b ] inText:_text]),
                          (@[ @"10 X 100 20", @"10 X 100 20" ]), @"no number: the word");
    XCTAssertEqualObjects(([UDMenuWindow valuesOfKeyword:@"forecolor" withWord:@"" atPart:1 count:4 color:YES ofWindows:@[ a, b ] inText:_text]),
                          (@[ [NSNull null], [NSNull null] ]), @"all empty: out");
}

- (void)testAColoursNumbersAndWhetherAFlagIsOn {
    double red = -1, green = -1, blue = -1;
    [UDMenuKeyword getRed:&red green:&green blue:&blue ofValue:@".5 1 MACRO 0.2"];
    XCTAssertEqual(red, 0.5);
    XCTAssertEqual(green, 1);
    XCTAssertEqual(blue, 0, @"a macro's name: no number");
    [UDMenuKeyword getRed:&red green:&green blue:&blue ofValue:nil];
    XCTAssertEqual(red + green + blue, 0);
    XCTAssertTrue([UDMenuKeyword isFlagOnInValue:@"" presence:YES], @"written");
    XCTAssertFalse([UDMenuKeyword isFlagOnInValue:nil presence:YES]);
    XCTAssertTrue([UDMenuKeyword isFlagOnInValue:@"1" presence:NO]);
    XCTAssertFalse([UDMenuKeyword isFlagOnInValue:@"0" presence:NO]);
    XCTAssertFalse([UDMenuKeyword isFlagOnInValue:@"" presence:NO]);
    XCTAssertFalse([UDMenuKeyword isFlagOnInValue:nil presence:NO]);
}

- (void)testTheDisplaySetsAKeywordAsAWhole {
    UDMenu *menu = [self load];
    UDMenuItem *a = menu.items[0], *b = menu.items[1];
    UDTextEdit *edit = nil;
    UDMenuWindow *replacement = nil;
    NSString *problem = nil;
    XCTAssertTrue([_display setKeyword:@"rect" ofWindow:a toValue:@"20 15 120 24" inText:_text edit:&edit
                           replacement:&replacement problem:&problem], @"%@", problem);
    XCTAssertNotNil(edit);
    XCTAssertNil(replacement);
    _text = [edit applyTo:_text];
    XCTAssertEqual(a->rect.x, 120.0f, @"read into the item");
    XCTAssertEqual(b->rect.y, 90.0f, @"the item after it in its place");
    XCTAssertEqualObjects([b valueOfKeyword:@"text" inText:_text], @"\"B\"", @"its places moved");

    XCTAssertTrue([_display setKeyword:@"rect" ofWindow:a toValue:@"20 15 120 24" inText:_text edit:&edit
                           replacement:&replacement problem:NULL]);
    XCTAssertNil(edit, @"the value as it is: nothing changes");
    XCTAssertTrue([_display setKeyword:@"forecolor" ofWindow:a toValue:nil inText:_text edit:&edit
                           replacement:&replacement problem:NULL]);
    XCTAssertNil(edit, @"taking out one it has none of");

    XCTAssertFalse([_display setKeyword:@"rect" ofWindow:a toValue:@"10 10" inText:_text edit:&edit
                            replacement:&replacement problem:&problem]);
    XCTAssertTrue(problem.length > 0);

    NSData *before = _text;
    XCTAssertTrue([_display setKeyword:@"rect" ofWindow:b toValue:nil inText:_text edit:&edit
                           replacement:&replacement problem:NULL]);
    XCTAssertNotNil(edit);
    XCTAssertNotNil(replacement, @"read again");
    XCTAssertEqual(menu.items[1], replacement);
    XCTAssertFalse([edit applyTo:before].length == before.length);
}

- (void)testAnItemAddedTakenOutAndPutBack {
    UDMenu *menu = [self load];
    NSString *itemText = [menu textOfNewItemOfType:ITEM_TYPE_BUTTON inText:_text display:_display];
    XCTAssertTrue([itemText containsString:@"\ttype ITEM_TYPE_BUTTON\n"], @"the file defines it: %@", itemText);
    NSArray<UDMenuItem *> *items = nil;
    UDTextEdit *edit = [_display addItemText:itemText toMenu:menu inText:_text items:&items];
    XCTAssertNotNil(edit);
    XCTAssertEqual(items.count, 1u);
    XCTAssertEqual(menu.items.lastObject, items.firstObject);
    _text = [edit applyTo:_text];
    XCTAssertNil([_display addItemText:@"itemDef {" toMenu:menu inText:_text items:NULL], @"not an item: nothing");
    XCTAssertEqual(menu.items.count, 3u);

    UDMenuItem *b = menu.items[1];
    NSUInteger offset = b.sourceRange.location;
    edit = [_display removeWindow:b inText:_text];
    XCTAssertNotNil(edit);
    NSString *lines = UDLatin1String(_text, edit.range);
    offset -= edit.range.location;
    _text = [edit applyTo:_text];
    XCTAssertEqual(menu.items.count, 2u);
    XCTAssertFalse([[self textString] containsString:@"name b"]);

    UDMenuItem *back = nil;
    edit = [_display insertItemLines:lines at:edit.range.location keywordOffset:offset intoMenu:menu atIndex:1
                              inText:_text item:&back];
    XCTAssertNotNil(edit);
    _text = [edit applyTo:_text];
    XCTAssertEqual(menu.items[1], back);
    XCTAssertEqualObjects(back.windowName, @"b");
    XCTAssertEqualObjects([back valueOfKeyword:@"text" inText:_text], @"\"B\"");
}

- (void)testAMenuAddedTakenOutAndPutBack {
    UDMenu *menu = [self load];
    UDMenu *added = nil;
    UDTextEdit *edit = [_display addMenuToFile:@"ui/ud.menu" inText:_text menu:&added];
    XCTAssertNotNil(added);
    _text = [edit applyTo:_text];
    XCTAssertEqualObjects([_display menuNamesOfFile:@"ui/ud.menu"], (@[@"ud", @"menu2"]));

    NSUInteger offset = added.sourceRange.location;
    edit = [_display removeWindow:added inText:_text];
    NSString *lines = UDLatin1String(_text, edit.range);
    offset -= edit.range.location;
    _text = [edit applyTo:_text];
    XCTAssertEqualObjects([self textString], UDMenuEditFile);
    XCTAssertEqualObjects([_display menuNamesOfFile:@"ui/ud.menu"], @[@"ud"]);

    UDMenu *back = nil;
    edit = [_display insertMenuLines:lines at:edit.range.location keywordOffset:offset atIndex:1 ofFile:@"ui/ud.menu"
                              inText:_text menu:&back];
    XCTAssertNotNil(back);
    _text = [edit applyTo:_text];
    XCTAssertEqualObjects([_display menusOfFile:@"ui/ud.menu"], (@[menu, back]));
    XCTAssertEqualObjects(back.windowName, @"menu2");
    XCTAssertEqualObjects([_display problemsOfFile:@"ui/ud.menu" from:0], @[]);
}

- (void)testAWordChosenByNameIsWrittenAsTheFileReadsIt {
    UDMenu *menu = [self load];
    XCTAssertEqualObjects([_display wordOfName:@"ITEM_TYPE_BUTTON" number:ITEM_TYPE_BUTTON forKeyword:@"type"
                                     ofWindows:menu.items inText:_text], @"ITEM_TYPE_BUTTON", @"menudef.h defines it");
    XCTAssertEqualObjects([_display wordOfName:@"ITEM_TYPE_LISTBOX" number:ITEM_TYPE_LISTBOX forKeyword:@"type"
                                     ofWindows:menu.items inText:_text], @"6", @"it does not");
}

- (void)testAnItemsNamesGroupsAndLists {
    UDMenu *menu = [self load];
    NSArray<UDMenuItem *> *items = nil;
    [_display addItemText:@"itemDef {\n\tname c\n\tgroup g\n\tcvarStrList { \"Low\" low ; \"High\" \"high\" }\n"
                          @"\tshowCvar { a ; b }\n}" toMenu:menu inText:_text items:&items];
    UDMenuItem *c = items.firstObject;
    XCTAssertNotNil(c);
    NSMutableArray<NSString *> *kinds = [NSMutableArray array];
    XCTAssertEqualObjects([menu namesOfItemsAndGroups:kinds], (@[@"a", @"b", @"c", @"g"]));
    XCTAssertEqualObjects(kinds, (@[@"item", @"item", @"item", @"group"]));
}

- (void)testAListsValueReadAndWritten {
    UDMenuTestFiles *files = [[UDMenuTestFiles alloc] init];
    _display = [[UDMenuDisplay alloc] initWithFileSystem:files module:UDMenuModuleUI];
    _text = UDLatin1Data(@"{ menuDef { name m itemDef { name c\n"
                         @"    cvarStrList {\n      \"Low\" low ;\n      \"High\" \"high\"\n    }\n"
                         @"    showCvar { a ; b } } } }");
    [_display parseMenuText:_text name:@"ui/ud.menu"];
    UDMenuItem *c = [_display menuNamed:@"m"].items.firstObject;
    NSMutableArray *choices = [c listOfKeyword:@"cvarStrList" inText:_text];
    XCTAssertEqualObjects(choices, (@[@[@"Low", @"low"], @[@"High", @"high"]]));
    XCTAssertEqualObjects([c listOfKeyword:@"showCvar" inText:_text], (@[@"a", @"b"]));
    [choices addObject:[@[@"@MENUS_MAX", @"max"] mutableCopy]];
    XCTAssertEqualObjects([c valueOfList:choices forKeyword:@"cvarStrList" inText:_text],
                          @"{\n    \t\"Low\" \"low\"\n    \t\"High\" \"high\"\n    \t@MENUS_MAX \"max\"\n    }",
                          @"a choice a line, its closing brace's indent and a tab; a StringEd key not quoted");
    XCTAssertEqualObjects(([c valueOfList:@[@"a", @"c"] forKeyword:@"showCvar" inText:_text]), @"{ \"a\" \"c\" }");
    XCTAssertEqualObjects([c valueOfList:@[] forKeyword:@"hideCvar" inText:_text], @"{ }");
    XCTAssertEqualObjects(([c valueOfList:@[@[@"One", @"1"]] forKeyword:@"cvarFloatList" inText:_text]),
                          @"{ \"One\" 1 }", @"a float list's values not quoted");
}

@end
