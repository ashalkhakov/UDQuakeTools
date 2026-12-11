/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuScriptCommandsTests.m — what the scripts may say: each dialect's
 * commands with their arguments (the menu system's, the UI module's), the
 * keywords whose values are scripts, the cvars each game registers; a
 * script read as statements, and changed one statement at a time, the rest
 * of its text (its lines, its comments) as it was.
 */

#import <XCTest/XCTest.h>
#import "UDMenuScriptCommands.h"
#import "UDMenuEditing.h"
#import "UDMenuTestFiles.h"

@interface UDMenuScriptCommandsTests : XCTestCase
@end

@implementation UDMenuScriptCommandsTests

- (UDMenuScript *)script:(NSString *)text {
    return [[UDMenuScript alloc] initWithText:text dialect:[UDMenuDialect teamArena]];
}

- (NSArray *)wordsOf:(UDMenuScript *)script {
    return [script.statements valueForKey:@"words"];
}

#pragma mark - Statements

- (void)testAScriptsStatementsAreItsWordsBetweenItsSemicolons {
    UDMenuScript *script = [self script:@"{ play \"sound/misc/nomenu.wav\" ; open main ; close \"intro menu\" }"];
    XCTAssertEqualObjects([self wordsOf:script], (@[@[@"play", @"\"sound/misc/nomenu.wav\""], @[@"open", @"main"],
                                                    @[@"close", @"\"intro menu\""]]));
    XCTAssertTrue(script.statements[0].ended);
    XCTAssertFalse(script.statements[2].ended);
    XCTAssertEqualObjects([script.text substringWithRange:script.statements[1].range], @"open main");

    // the precompiler's ';' ends a word; comments are skipped
    script = [self script:@"{\n\topen main; // the menu\n\t/* then */ close intro;\n}"];
    XCTAssertEqualObjects([self wordsOf:script], (@[@[@"open", @"main"], @[@"close", @"intro"]]));
    // Jedi Academy single player's words: a ';' of its own alone
    script = [[UDMenuScript alloc] initWithText:@"{ open main; close intro ; }" dialect:[UDMenuDialect jediAcademySinglePlayer]];
    XCTAssertEqualObjects([self wordsOf:script], (@[@[@"open", @"main;", @"close", @"intro"]]));
    XCTAssertEqual([self script:@"{ }"].statements.count, 0u);
    XCTAssertEqual([self script:@"{ ; ; }"].statements.count, 0u);
}

- (void)testAStatementIsChangedAloneTheLinesKept {
    NSString *text = @"{\n\t\tplay \"sound/a.wav\" ;\n\t\topen main // where\n\t}";
    UDMenuScript *script = [self script:text];
    XCTAssertEqualObjects([script textReplacingStatementAtIndex:1 withWords:(@[@"open", @"setup"])],
                          @"{\n\t\tplay \"sound/a.wav\" ;\n\t\topen setup // where\n\t}");
    // added: on a line of its own, as the others
    XCTAssertEqualObjects([script textInsertingWords:(@[@"close", @"intro"]) atIndex:2],
                          @"{\n\t\tplay \"sound/a.wav\" ;\n\t\topen main ;\n\t\tclose intro // where\n\t}");
    XCTAssertEqualObjects([script textInsertingWords:(@[@"close", @"intro"]) atIndex:1],
                          @"{\n\t\tplay \"sound/a.wav\" ;\n\t\tclose intro ;\n\t\topen main // where\n\t}");
    XCTAssertEqualObjects([script textInsertingWords:(@[@"close", @"intro"]) atIndex:0],
                          @"{\n\t\tclose intro ;\n\t\tplay \"sound/a.wav\" ;\n\t\topen main // where\n\t}");
    // taken out: the first with its ';', the last with the line before it
    // and the ';' that ended the one before
    XCTAssertEqualObjects([script textRemovingStatementAtIndex:0], @"{\n\t\topen main // where\n\t}");
    XCTAssertEqualObjects([script textRemovingStatementAtIndex:1], @"{\n\t\tplay \"sound/a.wav\" // where\n\t}");
    XCTAssertEqualObjects([script textMovingStatementAtIndex:1 toIndex:0],
                          @"{\n\t\topen main ;\n\t\tplay \"sound/a.wav\" // where\n\t}");
    XCTAssertEqualObjects([[self script:@"{ open main ; /* x */ close intro }"] textRemovingStatementAtIndex:1], @"{ open main /* x */ }");
}

- (void)testAStatementIsChangedOnALine {
    UDMenuScript *script = [self script:@"{ open main ; close intro ; }"];
    XCTAssertEqualObjects([script textInsertingWords:(@[@"play", @"x"]) atIndex:2], @"{ open main ; close intro ; play x ; }");
    XCTAssertEqualObjects([script textRemovingStatementAtIndex:1], @"{ open main ; }");
    XCTAssertEqualObjects([script textRemovingStatementAtIndex:0], @"{ close intro ; }");
    XCTAssertEqualObjects([script textMovingStatementAtIndex:0 toIndex:1], @"{ close intro ; open main ; }");
    script = [self script:@"{ open main }"];
    XCTAssertEqualObjects([script textInsertingWords:(@[@"close", @"intro"]) atIndex:1], @"{ open main ; close intro }");
    XCTAssertEqualObjects([script textRemovingStatementAtIndex:0], @"{ }");
    XCTAssertEqualObjects([[self script:@"{ }"] textInsertingWords:(@[@"open", @"main"]) atIndex:0], @"{ open main }");
    XCTAssertEqualObjects([[self script:@""] textInsertingWords:(@[@"open", @"main"]) atIndex:0], @"{ open main }");
    XCTAssertEqualObjects([[self script:@"{\n\t}"] textInsertingWords:(@[@"open", @"main"]) atIndex:0], @"{\n\t\topen main\n\t}");
}

- (void)testAWordIsQuotedWhereItMustBe {
    XCTAssertEqualObjects([UDMenuScript wordOfString:@"main" quoted:NO], @"main");
    XCTAssertEqualObjects([UDMenuScript wordOfString:@"main" quoted:YES], @"\"main\"");
    XCTAssertEqualObjects([UDMenuScript wordOfString:@"vid_restart; snd_restart" quoted:NO], @"\"vid_restart; snd_restart\"");
    XCTAssertEqualObjects([UDMenuScript wordOfString:@"" quoted:NO], @"\"\"");
    XCTAssertEqualObjects([UDMenuScript stringOfWord:@"\"sound/a.wav\""], @"sound/a.wav");
    XCTAssertEqualObjects([UDMenuScript stringOfWord:@"main"], @"main");
}

#pragma mark - Commands

- (void)testEachDialectsCommandsHaveTheirArguments {
    for (UDMenuDialect *dialect in @[[UDMenuDialect teamArena], [UDMenuDialect wolfSinglePlayer], [UDMenuDialect wolfMultiplayer],
                                     [UDMenuDialect jediAcademyMultiplayer], [UDMenuDialect jediAcademySinglePlayer]]) {
        XCTAssertEqual(dialect.menuScriptCommands.count, dialect.scriptCommands.count, @"%@", dialect);
        for (UDMenuScriptCommand *command in dialect.menuScriptCommands) {
            XCTAssertTrue(command.summary.length > 0, @"%@: %@ has no signature", dialect, command.name);
            XCTAssertFalse(command.games);
        }
        XCTAssertTrue(dialect.gameScriptCommands.count > 30, @"%@", dialect);
        XCTAssertTrue(dialect.cvars.count > 300, @"%@", dialect);
    }
    UDMenuDialect *ta = [UDMenuDialect teamArena];
    UDMenuScriptCommand *setcvar = [ta menuScriptCommandNamed:@"SETCVAR"];
    XCTAssertEqualObjects(setcvar.syntax, @"setcvar cvar value");
    XCTAssertEqual(setcvar.arguments[0].kind, UDMenuArgumentCvar);
    XCTAssertEqual(setcvar.arguments[1].kind, UDMenuArgumentValue);
    UDMenuScriptCommand *transition = [ta menuScriptCommandNamed:@"transition"];
    XCTAssertEqualObjects([transition.arguments valueForKey:@"wordCount"], (@[@1, @4, @4, @1, @1]));
    XCTAssertNil([ta menuScriptCommandNamed:@"defer"], @"Jedi Academy's");
    XCTAssertTrue([[[UDMenuDialect jediAcademySinglePlayer] menuScriptCommandNamed:@"defer"].arguments[1] isOptional]);
    XCTAssertEqual([[UDMenuDialect jediAcademySinglePlayer] menuScriptCommandNamed:@"transition3"].arguments[1].wordCount, 3u);

    // the UI module's, as its UI_RunMenuScript reads them
    UDMenuScriptCommand *sort = [ta gameScriptCommandNamed:@"serversort"];
    XCTAssertTrue(sort.games);
    XCTAssertEqualObjects(sort.syntax, @"ServerSort sortColumn");
    XCTAssertEqual(sort.arguments[0].kind, UDMenuArgumentNumber);
    XCTAssertNotNil([ta gameScriptCommandNamed:@"StartServer"]);
    XCTAssertNil([ta gameScriptCommandNamed:@"addweaponselection"], @"Jedi Academy single player's");
    UDMenuScriptCommand *weapon = [[UDMenuDialect jediAcademySinglePlayer] gameScriptCommandNamed:@"addweaponselection"];
    XCTAssertEqual(weapon.arguments.count, 7u);
    XCTAssertEqual(weapon.arguments[3].kind, UDMenuArgumentItem);
    XCTAssertEqual(weapon.arguments[6].kind, UDMenuArgumentSound);
}

- (void)testAStatementsCommandIsTheMenusOrTheGames {
    UDMenuDialect *ta = [UDMenuDialect teamArena];
    UDMenuScript *script = [self script:@"{ setcvar ui_x 1 ; uiScript StartServer ; \"open\" main ; somethingElse ; frob a }"];
    NSUInteger start = 0;
    XCTAssertEqualObjects([ta commandOfStatement:script.statements[0] argumentStart:&start].name, @"setcvar");
    XCTAssertEqual(start, 1u);
    XCTAssertEqualObjects([ta commandOfStatement:script.statements[1] argumentStart:&start].name, @"StartServer");
    XCTAssertEqual(start, 2u);
    XCTAssertEqualObjects([ta commandOfStatement:script.statements[2] argumentStart:NULL].name, @"open", @"String_Parse's string");
    XCTAssertNil([ta commandOfStatement:script.statements[3] argumentStart:NULL]);
    XCTAssertNil([ta commandOfStatement:script.statements[4] argumentStart:NULL]);
    XCTAssertEqualObjects(ta.gameScriptWord, @"uiScript");
}

- (void)testTheKeywordsWhoseValuesAreScripts {
    XCTAssertEqualObjects([UDMenuDialect teamArena].menuScriptKeywords, (@[@"onOpen", @"onClose", @"onESC"]));
    XCTAssertEqualObjects([UDMenuDialect wolfSinglePlayer].menuScriptKeywords, (@[@"onOpen", @"onClose", @"onESC", @"onROQDone"]));
    XCTAssertEqualObjects([UDMenuDialect jediAcademyMultiplayer].menuScriptKeywords, (@[@"onOpen", @"onClose", @"onESC", @"onAccept"]));
    NSArray *items = [UDMenuDialect jediAcademySinglePlayer].itemScriptKeywords;
    XCTAssertTrue([items containsObject:@"selectNext"]);
    XCTAssertTrue([items containsObject:@"accept"]);
    XCTAssertFalse([[UDMenuDialect teamArena].itemScriptKeywords containsObject:@"accept"]);
    XCTAssertTrue([[UDMenuDialect teamArena].itemScriptKeywords containsObject:@"doubleclick"]);
}

- (void)testTheCvarsEachGameRegisters {
    UDMenuCvar *fraglimit = [[UDMenuDialect teamArena] cvarNamed:@"UI_FFA_FRAGLIMIT"];
    XCTAssertEqualObjects(fraglimit.name, @"ui_ffa_fraglimit");
    XCTAssertEqualObjects(fraglimit.defaultValue, @"20");
    XCTAssertEqualObjects(fraglimit.module, @"ui");
    XCTAssertEqualObjects([[UDMenuDialect teamArena] cvarNamed:@"cg_drawFPS"].module, @"cgame");
    XCTAssertEqualObjects([[UDMenuDialect teamArena] cvarNamed:@"r_fullscreen"].module, @"engine");
    XCTAssertNil([[UDMenuDialect teamArena] cvarNamed:@"se_language"], @"Jedi Academy's");
    XCTAssertEqualObjects([[UDMenuDialect jediAcademyMultiplayer] cvarNamed:@"se_language"].defaultValue, @"english");
    NSArray<UDMenuCvar *> *cvars = [UDMenuDialect wolfMultiplayer].cvars;
    XCTAssertEqual([cvars[0].name caseInsensitiveCompare:cvars[1].name], NSOrderedAscending, @"by name");
}

- (void)testTheCvarsTheMenusName {
    UDMenuTestFiles *files = [[UDMenuTestFiles alloc] init];
    UDMenuDisplay *display = [[UDMenuDisplay alloc] initWithFileSystem:files module:UDMenuModuleUI];
    [display parseMenuText:UDLatin1Data(@"{ menuDef { name m onOpen { setcvar ud_opened 1 ; uiScript update ud_name }\n"
                                        @"  itemDef { name a cvar \"ud_a\" cvarTest ud_test showCvar { 1 } action { conditionalopen ud_b m m ; open m } } } }")
                      name:@"ui/ud.menu"];
    NSDictionary<NSString *, NSString *> *cvars = [display cvarsNamedInMenus];
    XCTAssertEqualObjects([cvars.allKeys sortedArrayUsingSelector:@selector(compare:)],
                          (@[@"ud_a", @"ud_b", @"ud_name", @"ud_opened", @"ud_test"]));
    XCTAssertEqualObjects(cvars[@"ud_opened"], @"m");
    XCTAssertEqualObjects(cvars[@"ud_b"], @"m, item a");
}

- (void)testWhichArgumentsAreWrittenQuoted {
    UDMenuScriptCommand *setcvar = [[UDMenuDialect teamArena] menuScriptCommandNamed:@"setcvar"];
    XCTAssertFalse(setcvar.arguments[0].writtenQuoted, @"a cvar's name");
    UDMenuScriptCommand *play = [[UDMenuDialect teamArena] menuScriptCommandNamed:@"play"];
    XCTAssertTrue(play.arguments[0].writtenQuoted, @"a sound file");
}

- (void)testAStatementsArgumentsAreReadAndWrittenAsTheyWere {
    UDMenuDialect *ta = [UDMenuDialect teamArena];
    UDMenuScript *script = [self script:@"{ setcvar ud_a \"x y\" ; transition box 0 0 10 10 }"];
    NSUInteger start = 0, end = 0;
    UDMenuScriptCommand *setcvar = [ta commandOfStatement:script.statements[0] argumentStart:&start];
    UDMenuScriptStatement *statement = script.statements[0];
    XCTAssertEqualObjects([statement valuesOfArguments:setcvar.arguments from:start limit:NSUIntegerMax end:&end],
                          (@[@"ud_a", @"x y"]), @"their quotes off");
    XCTAssertEqual(end, 3u);
    XCTAssertEqualObjects([statement valuesOfArguments:setcvar.arguments from:start limit:1 end:&end], @[@"ud_a"]);
    XCTAssertEqual(end, 2u);
    XCTAssertEqualObjects([statement wordsWithArguments:setcvar.arguments from:start values:(@[@"ud_b", @"z"]) more:nil],
                          (@[@"setcvar", @"ud_b", @"\"z\""]), @"quoted where it was");
    XCTAssertEqualObjects([statement wordsWithArguments:setcvar.arguments from:start values:(@[@"", @"1"]) more:nil],
                          (@[@"setcvar", @"\"\"", @"\"1\""]), @"an empty one before one that is not: \"\"");
    XCTAssertEqualObjects([statement wordsWithArguments:setcvar.arguments from:start values:(@[@"ud_b", @""]) more:nil],
                          (@[@"setcvar", @"ud_b"]), @"an empty last one left out");
    XCTAssertEqualObjects([statement wordsWithArguments:setcvar.arguments from:start values:(@[@"ud_b", @""]) more:@"extra"],
                          (@[@"setcvar", @"ud_b", @"\"\"", @"extra"]), @"the words past them kept");

    UDMenuScriptCommand *transition = [ta commandOfStatement:script.statements[1] argumentStart:&start];
    XCTAssertEqualObjects([script.statements[1] valuesOfArguments:transition.arguments from:start limit:2 end:&end],
                          (@[@"box", @"0 0 10 10"]), @"an argument of four words, one value");
    XCTAssertEqualObjects([script.statements[1] wordsWithArguments:transition.arguments from:start
                                                             values:(@[@"box", @"1 2  3 4"]) more:nil],
                          (@[@"transition", @"box", @"1", @"2", @"3", @"4"]));
}

@end
