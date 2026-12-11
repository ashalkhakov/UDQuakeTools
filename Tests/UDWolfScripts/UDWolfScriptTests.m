/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfScriptTests.m — RTCW's scripts read as AICast_ScriptParse and
 * G_Script_ScriptParse read them (scripts of the test's own): the blocks,
 * their events and actions, an AI's attributes; where the game stops, with
 * its message; the event a trigger runs; single player's tables and
 * multiplayer's.
 */

#import <XCTest/XCTest.h>
#import "UDWolfScript.h"

static NSData *UDData(NSString *text) {
    return [text dataUsingEncoding:NSISOLatin1StringEncoding];
}

static NSString *const UDTestAIScript =
    @"// udtest's characters\n"
     "player\n"
     "{\n"
     "\tspawn\n"
     "\t{\n"
     "\t\taccum 0 set 1\n"
     "\t\tmu_start sound/music/udtheme\n"
     "\t}\n"
     "\n"
     "\ttrigger opendoor\n"
     "\t{\n"
     "\t\ttrigger udguard alarm\n"
     "\t\twait 500\n"
     "\t}\n"
     "}\n"
     "\n"
     "udguard\n"
     "{\n"
     "\tattributes\n"
     "\t{\n"
     "\t\taim_accuracy 0.6\n"
     "\t\tfov 120\n"
     "\t}\n"
     "\n"
     "\tspawn\n"
     "\t{\n"
     "\t\tstatetype alert\n"
     "\t}\n"
     "\n"
     "\ttrigger alarm\n"
     "\t{\n"
     "\t\tplaysound \"Ud Alarm Sound\"\n"
     "\t\tgotomarker udmarker1\n"
     "\t}\n"
     "\n"
     "\ttrigger\n"
     "\t{\n"
     "\t\tprint \"any trigger\"\n"
     "\t}\n"
     "\n"
     "\tstatechange relaxed alert\n"
     "\t{\n"
     "\t\twait 100\n"
     "\t}\n"
     "}\n";

@interface UDWolfScriptTests : XCTestCase
@end

@implementation UDWolfScriptTests

- (UDWolfScript *)AIScript:(NSString *)text {
    return [UDWolfScript scriptOfText:UDData(text) language:[UDWolfScriptLanguage AIScripts] name:@"maps/udtest.ai"];
}

- (NSArray<NSString *> *)messagesOf:(UDWolfScript *)script {
    return [script.problems valueForKey:@"message"];
}

- (void)testItsBlocksEventsAndActions {
    UDWolfScript *script = [self AIScript:UDTestAIScript];
    XCTAssertEqual(script.problems.count, 0u, @"%@", script.problems);
    XCTAssertEqualObjects([script.blocks valueForKeyPath:@"name.text"], (@[ @"player", @"udguard" ]));

    UDWolfScriptBlock *player = script.blocks[0];
    XCTAssertTrue(player.isRead);
    XCTAssertEqualObjects([player.events valueForKeyPath:@"name.text"], (@[ @"spawn", @"trigger" ]));
    UDWolfScriptEvent *opendoor = player.events[1];
    XCTAssertEqualObjects(opendoor.paramsText, @"opendoor");
    XCTAssertEqualObjects([opendoor.actions valueForKeyPath:@"name.text"], (@[ @"trigger", @"wait" ]));
    XCTAssertEqualObjects([opendoor.actions[0].params valueForKey:@"text"], (@[ @"udguard", @"alarm" ]));
    XCTAssertEqualObjects(opendoor.actions[1].word.name, @"wait");

    UDWolfScriptBlock *guard = [script blockNamed:@"UDGUARD"];
    XCTAssertEqual(guard, script.blocks[1], @"a name, case ignored");
    XCTAssertEqualObjects([guard.attributes valueForKey:@"text"], (@[ @"aim_accuracy", @"0.6", @"fov", @"120" ]));
    XCTAssertEqualObjects([guard.events valueForKeyPath:@"name.text"], (@[ @"spawn", @"trigger", @"trigger", @"statechange" ]));
    UDWolfScriptAction *sound = guard.events[1].actions[0];
    XCTAssertEqualObjects([sound.params valueForKey:@"text"], (@[ @"Ud Alarm Sound" ]), @"a quoted param, one token");
    XCTAssertEqualObjects(guard.events[3].paramsText, @"relaxed alert");
}

- (void)testTheEventATriggerRuns {
    UDWolfScript *script = [self AIScript:UDTestAIScript];
    UDWolfScriptBlock *guard = [script blockNamed:@"udguard"];
    XCTAssertEqual([script eventOfBlock:guard named:@"trigger" params:@"ALARM"], guard.events[1], @"its params, case ignored");
    XCTAssertEqual([script eventOfBlock:guard named:@"trigger" params:@"other"], guard.events[2], @"one with none takes any");
    XCTAssertNil([script eventOfBlock:script.blocks[0] named:@"trigger" params:@"alarm"]);
}

- (void)testWhatIsWhere {
    UDWolfScript *script = [self AIScript:UDTestAIScript];
    NSUInteger wait = [UDTestAIScript rangeOfString:@"wait 500"].location + 2;
    XCTAssertEqualObjects([script blockAt:wait].name.text, @"player");
    XCTAssertEqualObjects([script eventAt:wait].paramsText, @"opendoor");
    XCTAssertEqualObjects([script actionAt:wait].name.text, @"wait");
    XCTAssertNil([script actionAt:[UDTestAIScript rangeOfString:@"// udtest"].location]);
}

- (void)testWhereTheGameStops {
    NSDictionary<NSString *, NSString *> *cases = @{
        @"udbad\n{\n\tspawn\n\t{\n\t\tfrobnicate 1\n\t}\n}\n": @"AICast_ScriptParse(), Error (line 5): unknown action: frobnicate.",
        @"udbad\n{\n\tdance\n\t{\n\t}\n}\n": @"AICast_ScriptParse(), Error (line 3): unknown event: dance.",
        @"udbad\n{\n\tstatechange calm alert\n\t{\n\t}\n}\n": @"AICast_ScriptParse(), Error (line 3): unknown state type 'calm'.",
        @"}\n": @"AICast_ScriptParse(), Error (line 1): '}' found, but not expected.",
        @"{\n}\n": @"AICast_ScriptParse(), Error (line 1): '{' found, NAME expected.",
        @"udbad\n{\n\tspawn\n\t{\n\t\twait 5\n": @"AICast_ScriptParse(), Error (line 6): '}' expected, end of script found.",
    };
    for (NSString *text in cases) {
        UDWolfScript *script = [self AIScript:text];
        XCTAssertEqualObjects([self messagesOf:script], @[ cases[text] ], @"%@", text);
        XCTAssertTrue(script.problems.firstObject.isError);
    }

    // where: at the token it stops at
    NSString *text = @"udbad\n{\n\tspawn\n\t{\n\t\tfrobnicate 1\n\t}\n}\n";
    UDWolfScript *script = [self AIScript:text];
    XCTAssertEqual(script.problems[0].location, [text rangeOfString:@"frobnicate"].location);
    XCTAssertEqual([script.problems[0] lineIn:UDData(text)], 5);
    XCTAssertEqual(script.blocks[0].events.count, 1u, @"its events as far as it went");

    // a one-letter state is taken ("if ( strlen( token ) > 1 )")
    XCTAssertEqual([self AIScript:@"udok\n{\n\tstatechange x alert\n\t{\n\t}\n}\n"].problems.count, 0u);
}

- (void)testABlockOfANameAgainIsNeverRead {
    UDWolfScript *script = [self AIScript:@"udone\n{\n}\nUDONE\n{\n\tspawn\n\t{\n\t}\n}\n"];
    XCTAssertEqual(script.blocks.count, 2u);
    XCTAssertTrue(script.blocks[0].isRead);
    XCTAssertFalse(script.blocks[1].isRead);
    XCTAssertEqual(script.blocks[1].events.count, 0u);
    XCTAssertEqual(script.problems.count, 1u);
    XCTAssertFalse(script.problems[0].isError, @"a warning: the game says nothing");
    XCTAssertEqual([script.problems[0] lineIn:UDData(@"udone\n{\n}\nUDONE\n")], 4);
}

- (void)testAnEventHasAtMost64Actions {
    NSMutableString *text = [NSMutableString stringWithString:@"udbusy\n{\n\tspawn\n\t{\n"];
    for (int i = 0; i < 64; i++) [text appendString:@"\t\twait 1\n"];
    // the line reached past the 64th: the params' parse skipped its line break
    [text appendString:@"\t}\n}\n"];
    UDWolfScript *script = [self AIScript:text];
    XCTAssertEqualObjects([self messagesOf:script], @[ @"AICast_ScriptParse(): script exceeded MAX_SCRIPT_ITEMS (64), line 69" ]);
}

- (void)testSinglePlayersEntityScriptsAndMultiplayers {
    NSString *text = @"udent\n{\n\tspawn\n\t{\n\t\tmu_start sound/music/udtheme\n\t\twm_objective_image 1 gfx/ud\n\t}\n}\n";
    UDWolfScriptLanguage *sp = [UDWolfScriptLanguage entityScriptsOfMultiplayer:NO];
    UDWolfScriptLanguage *mp = [UDWolfScriptLanguage entityScriptsOfMultiplayer:YES];
    UDWolfScript *single = [UDWolfScript scriptOfText:UDData(text) language:sp name:@"maps/udtest.script"];
    XCTAssertEqualObjects([self messagesOf:single], @[ @"G_Script_ScriptParse(), Error (line 6): unknown action: wm_objective_image." ]);
    UDWolfScript *multi = [UDWolfScript scriptOfText:UDData(text) language:mp name:@"maps/mp_udtest.script"];
    XCTAssertEqualObjects([self messagesOf:multi], @[ @"G_Script_ScriptParse(), Error (line 5): unknown action: mu_start." ]);

    // an entity has no attributes
    UDWolfScript *attributes = [UDWolfScript scriptOfText:UDData(@"udent\n{\n\tattributes\n\t{\n\t}\n}\n") language:sp name:@"t.script"];
    XCTAssertEqualObjects([self messagesOf:attributes], @[ @"G_Script_ScriptParse(), Error (line 3): unknown event: attributes." ]);

    // which parser reads a file
    XCTAssertEqual([UDWolfScriptLanguage languageOfPath:@"maps/escape1.ai"], [UDWolfScriptLanguage AIScripts]);
    XCTAssertEqual([UDWolfScriptLanguage languageOfPath:@"maps/escape1.script"], sp);
    XCTAssertEqual([UDWolfScriptLanguage languageOfPath:@"maps/MP_Beach.script"], mp);
    XCTAssertNil([UDWolfScriptLanguage languageOfPath:@"models/players/multi/wolfanim.script"], @"the animation scripts are not these");
    XCTAssertNil([UDWolfScriptLanguage languageOfPath:@"script/doom_main.script"]);
}

- (void)testTheWordsAreTheEnginesWithTheirSyntax {
    UDWolfScriptLanguage *ai = [UDWolfScriptLanguage AIScripts];
    XCTAssertEqual(ai.events.count, 25u);
    XCTAssertEqualObjects([ai eventNamed:@"STATECHANGE"].name, @"statechange");
    XCTAssertEqual([ai eventNamed:@"statechange"].index, ai.stateChangeEvent);
    XCTAssertTrue([[ai actionNamed:@"Wait"].syntax hasPrefix:@"wait <duration/FOREVER>"], @"%@", [ai actionNamed:@"wait"].syntax);
    XCTAssertEqualObjects(ai.states, (@[ @"RELAXED", @"QUERY", @"ALERT", @"COMBAT" ]));
    XCTAssertTrue([ai.attributes containsObject:@"AIM_ACCURACY"]);
    UDWolfScriptLanguage *mp = [UDWolfScriptLanguage entityScriptsOfMultiplayer:YES];
    XCTAssertNotNil([mp actionNamed:@"wm_objective_image"]);
    XCTAssertNil([mp actionNamed:@"mu_start"]);
    XCTAssertEqualObjects([mp.events valueForKey:@"name"], (@[ @"spawn", @"trigger", @"pain", @"death", @"activate", @"stopcam" ]));
}

#pragma mark - A place in the text

/// The place at the "|" of @a text (taken out).
static UDWolfScriptPlace *UDPlaceAtBar(NSString *text, BOOL ofWord) {
    NSUInteger at = [text rangeOfString:@"|"].location;
    NSData *data = UDData([text stringByReplacingOccurrencesOfString:@"|" withString:@""]);
    return ofWord ? [UDWolfScriptPlace placeOfWordAt:at inText:data] : [UDWolfScriptPlace placeAt:at inText:data];
}

- (void)testAPlaceIsWhatTheParsersTokensBeforeItSay {
    UDWolfScriptPlace *place = UDPlaceAtBar(@"guard\n{\n\tspawn\n\t{\n\t\tgotomarker spot |\n\t}\n}\n", NO);
    XCTAssertEqual(place.depth, 2);
    XCTAssertEqualObjects(place.opener, @"spawn");
    XCTAssertEqualObjects(place.lineWords, (@[ @"gotomarker", @"spot" ]));
    XCTAssertEqualObjects(place.paramTokens, @[ @"spot" ]);
    XCTAssertEqualObjects([place actionIn:[UDWolfScriptLanguage AIScripts]].name, @"gotomarker");
    XCTAssertNil(place.word);

    place = UDPlaceAtBar(@"guard\n{\n\tspawn\n\t{\n\t\tgotomarker spot\n\t\t|\n\t}\n}\n", NO);
    XCTAssertEqualObjects(place.lineWords, @[], @"a line break: the params end");
    place = UDPlaceAtBar(@"guard\n{\n\tspawn\n\t{\n\t\tgotomarker /* a\nnote */ spot |\n\t}\n}\n", NO);
    XCTAssertEqualObjects(place.lineWords, (@[ @"gotomarker", @"spot" ]), @"a comment's line break is no line's");
    place = UDPlaceAtBar(@"guard\n{\n\tspawn\n\t{\n\t\tgotomar|ker spot\n\t}\n}\n", NO);
    XCTAssertEqualObjects(place.lineWords, @[], @"the word it is in is not before it");
    XCTAssertEqualObjects(place.word, @"gotomarker");
    XCTAssertEqual(place.wordRange.location, 20u);
}

- (void)testAPlaceInAStringOrACommentOffersNothing {
    XCTAssertTrue(UDPlaceAtBar(@"guard\n{\n\t// a no|te\n}\n", NO).inStringOrComment);
    XCTAssertTrue(UDPlaceAtBar(@"guard\n{\n\t/* a\nno|te */\n}\n", NO).inStringOrComment);
    XCTAssertTrue(UDPlaceAtBar(@"guard\n{\n\tspawn\n\t{\n\t\tprint \"a |b\"\n\t}\n}\n", NO).inStringOrComment);
    XCTAssertFalse(UDPlaceAtBar(@"guard\n{\n\t/* a note */ |\n}\n", NO).inStringOrComment);
    UDWolfScriptPlace *place = UDPlaceAtBar(@"guard\n{\n\tspawn\n\t{\n\t\tprint \"a |b\"\n\t}\n}\n", YES);
    XCTAssertFalse(place.inStringOrComment, @"a word's place is its start's");
    XCTAssertEqualObjects(place.word, @"a b", @"a quoted word as the parser reads it");
    XCTAssertEqualObjects(place.lineWords, @[ @"print" ]);
}

- (void)testAPlaceInAnAIsAttributes {
    UDWolfScriptPlace *place = UDPlaceAtBar(@"guard\n{\n\tattributes\n\t{\n\t\taim_skill 0.5 |\n\t}\n}\n", NO);
    XCTAssertTrue(place.isInAttributes);
    XCTAssertTrue(place.isAtAttributeName);
    XCTAssertNil([place actionIn:[UDWolfScriptLanguage AIScripts]]);
}

#pragma mark - What a param names

- (void)testWhatEachParamKindNames {
    UDWolfScriptLanguage *ai = [UDWolfScriptLanguage AIScripts];
    UDWolfScriptParam *marker = [ai actionNamed:@"gotomarker"].params[0];
    XCTAssertFalse(marker.namesCharacter);
    XCTAssertEqualObjects(marker.entityFields, @[ @"targetname" ]);
    XCTAssertFalse(marker.namesBlock);
    UDWolfScriptParam *fireTarget = [ai actionNamed:@"gotomarker"].params[1];
    XCTAssertTrue(fireTarget.namesCharacter);
    XCTAssertTrue(fireTarget.namesBlock);

    UDWolfScriptParam *aiScript = [ai actionNamed:@"aiscriptname"].params[0];
    XCTAssertEqualObjects([aiScript pathsOfValue:@"castle"], @[ @"maps/castle.ai" ]);
    XCTAssertEqualObjects(aiScript.filesFolder, @"maps");
    XCTAssertEqualObjects(aiScript.filesExtensions, @[ @".ai" ]);
    XCTAssertEqualObjects([aiScript valueOfFile:@"maps/castle.ai"], @"castle");
    UDWolfScriptParam *entityScript = [ai actionNamed:@"entityscriptname"].params[0];
    XCTAssertEqualObjects([entityScript pathsOfValue:@"castle"], @[ @"maps/castle.script" ]);

    UDWolfScriptParam *camera = [ai actionNamed:@"startcam"].params[0];
    XCTAssertEqualObjects([camera pathsOfValue:@"intro.camera"], @[ @"cameras/intro.camera" ]);
    UDWolfScriptParam *music = [ai actionNamed:@"mu_start"].params[0];
    XCTAssertEqualObjects([music pathsOfValue:@"sound/music/x"], (@[ @"sound/music/x.wav", @"sound/music/x.ogg" ]));
    XCTAssertEqualObjects([music valueOfFile:@"sound/music/x.wav"], @"sound/music/x.wav");
}

- (void)testTheScriptsATriggerReaches {
    XCTAssertEqualObjects([UDWolfScriptLanguage triggeredScriptPathsOfPath:@"maps/keep.ai"], (@[ @"maps/keep.ai", @"maps/keep.script" ]));
    XCTAssertEqualObjects([UDWolfScriptLanguage triggeredScriptPathsOfPath:@"maps/keep.script"], (@[ @"maps/keep.script", @"maps/keep.ai" ]));
}

@end
