/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfScriptWorldTests.m — what RTCW's script actions find when they run
 * and what the game says running them (fixtures of the test's own): a
 * map's entities (its lump, its .bsp), the sound scripts, a model's
 * wolfanim.cfg, each action's params as the parser's buffer keeps them,
 * and the warnings of each kind of param.
 */

#import <XCTest/XCTest.h>
#import "UDWolfScriptWorld.h"

static NSData *UDData(NSString *text) {
    return [text dataUsingEncoding:NSISOLatin1StringEncoding];
}

/// Game files in a dictionary, names as the file system finds them (case ignored).
@interface UDTestWolfFiles : NSObject <UDWolfGameFiles>
@property (nonatomic) NSDictionary<NSString *, NSString *> *contents;
@end

@implementation UDTestWolfFiles
- (NSData *)wolfContentsOfFile:(NSString *)path {
    for (NSString *name in self.contents) {
        if ([name caseInsensitiveCompare:path] == NSOrderedSame) return UDData(self.contents[name]);
    }
    return nil;
}
@end

static NSString *const UDTestEntities =
    @"{\n\"classname\" \"worldspawn\"\n}\n"
     "{\n\"classname\" \"ai_soldier\"\n\"ainame\" \"udguard\"\n\"origin\" \"0 0 0\"\n}\n"
     "{\n\"classname\" \"ai_american\"\n\"ainame\" \"udfriend\"\n\"skin\" \"udhero/blue\"\n}\n"
     "{\n\"classname\" \"ai_marker\"\n\"targetname\" \"udmarker1\"\n}\n"
     "{\n\"classname\" \"info_notnull\"\n\"targetname\" \"udspot\"\n}\n"
     "{\n\"classname\" \"func_door\"\n\"scriptname\" \"uddoor\"\n\"targetname\" \"uddoor1\"\n\"targetname\" \"uddoor2\"\n}\n";

static NSDictionary<NSString *, NSString *> *UDTestFiles(void) {
    return @{
        @"sound/scripts/filelist.txt": @"udtest.sounds\n",
        @"sound/scripts/udtest.sounds":
            @"UdAlarm\n{\n\tchannel voice\n\tsound sound/ud/alarm.wav\n}\n"
             "UdSteps\n{\n\tlooping\n\tsound sound/ud/step1.wav\n\tsound sound/ud/step2.wav\n}\n",
        @"sound/ud/bell.wav": @"RIFF",
        @"sound/music/udtheme.wav": @"RIFF",
        @"models/players/infantryss/wolfanim.cfg":
            @"// udtest's model\nVERSION 2\nSKELETAL\nSTARTANIMS\n"
             "udwave 0 10 0 20 0\n"
             "UdSalute 10 5 0 15 0 100\n"
             "ENDANIMS\n",
        @"cameras/udintro.camera": @"camera",
        @"maps/udnext.bsp": @"IBSP",
        @"maps/udnext.ai": @"",
    };
}

@interface UDWolfScriptWorldTests : XCTestCase
@property (nonatomic) UDWolfScriptWorld *world;
@end

@implementation UDWolfScriptWorldTests

- (void)setUp {
    UDTestWolfFiles *files = [[UDTestWolfFiles alloc] init];
    files.contents = UDTestFiles();
    self.world = [[UDWolfScriptWorld alloc] initWithFiles:files
                                                      map:[UDWolfMap mapOfEntityText:UDData(UDTestEntities)]
                                             soundScripts:[UDWolfSoundScripts soundScriptsOfGameFiles:files]
                                                 aiScript:nil];
}

/// What the game says running @a actions in an AI script's block of @a name.
- (NSArray<NSString *> *)said:(NSString *)actions by:(NSString *)name {
    NSString *text = [NSString stringWithFormat:@"%@\n{\n\tspawn\n\t{\n%@\n\t}\n\ttrigger alarm\n\t{\n\t}\n}\n", name, actions];
    UDWolfScript *script = [UDWolfScript scriptOfText:UDData(text) language:[UDWolfScriptLanguage AIScripts] name:@"maps/udtest.ai"];
    XCTAssertEqual(script.problems.count, 0u, @"%@", script.problems);
    return [[script problemsInWorld:self.world] valueForKey:@"message"];
}

- (NSArray<NSString *> *)said:(NSString *)actions {
    return [self said:actions by:@"udguard"];
}

#pragma mark - The map

- (void)testTheMapsEntitiesAsTheGameSpawnsThem {
    UDWolfMap *map = [UDWolfMap mapOfEntityText:UDData(UDTestEntities)];
    XCTAssertNil(map.problem);
    XCTAssertEqual(map.entities.count, 6u);
    UDWolfMapEntity *door = map.entities.lastObject;
    XCTAssertEqualObjects(door.classname, @"func_door");
    XCTAssertEqualObjects([door valueOfField:@"TargetName"], @"uddoor2", @"the last pair is the field's");
    XCTAssertEqualObjects([map namesOfField:@"ainame"], (@[ @"udguard", @"udfriend" ]));
    XCTAssertEqual([map entitiesWithField:@"targetname" named:@"UDMARKER1"].count, 1u, @"G_Find ignores case");

    XCTAssertEqualObjects([UDWolfMap mapOfEntityText:UDData(@"{ \"classname\" \"worldspawn\" ")].problem,
                          @"G_ParseSpawnVars: EOF without closing brace");
    XCTAssertEqualObjects([UDWolfMap mapOfEntityText:UDData(@"classname")].problem,
                          @"G_ParseSpawnVars: found classname when expecting {");
    XCTAssertEqualObjects([UDWolfMap mapOfEntityText:UDData(@"{ \"classname\" }")].problem,
                          @"G_ParseSpawnVars: closing brace without data");
}

- (void)testABSPsEntityLump {
    NSData *lump = UDData(UDTestEntities);
    // ident, version, 17 lumps (offset, length): the entities first
    NSMutableData *bsp = [NSMutableData dataWithBytes:"IBSP" length:4];
    int32_t header[1 + 17 * 2] = { 47 };
    header[1] = (int32_t)(4 + sizeof header);
    header[2] = (int32_t)lump.length;
    [bsp appendBytes:header length:sizeof header];
    [bsp appendData:lump];
    NSString *problem = nil;
    UDWolfMap *map = [UDWolfMap mapOfData:bsp problem:&problem];
    XCTAssertNil(problem);
    XCTAssertEqual(map.entities.count, 6u);

    header[0] = 46;
    [bsp replaceBytesInRange:NSMakeRange(4, sizeof header) withBytes:header];
    XCTAssertNil([UDWolfMap mapOfData:bsp problem:&problem]);
    XCTAssertNotNil(problem);
    XCTAssertNil([UDWolfMap mapOfData:UDData(@"not a map") problem:&problem]);

    XCTAssertEqualObjects([UDWolfMap mapPathOfScriptPath:@"maps/udtest.ai"], @"maps/udtest.bsp");
    XCTAssertEqualObjects([UDWolfMap mapPathOfScriptPath:@"maps/udtest.script"], @"maps/udtest.bsp");
    XCTAssertEqualObjects([UDWolfMap mapPathOfScriptPath:@"maps/mp_udtest_cp.script"], @"maps/mp_udtest.bsp");
    XCTAssertNil([UDWolfMap mapPathOfScriptPath:@"scripts/udtest.script"]);
}

#pragma mark - The sounds, the animations

- (void)testTheSoundScripts {
    UDWolfSoundScripts *sounds = self.world.soundScripts;
    XCTAssertEqual(sounds.problems.count, 0u, @"%@", sounds.problems);
    XCTAssertEqualObjects([sounds.sounds valueForKey:@"name"], (@[ @"UdAlarm", @"UdSteps" ]));
    UDWolfSoundScript *steps = [sounds soundNamed:@"udsteps"];
    XCTAssertEqualObjects(steps.files, (@[ @"sound/ud/step1.wav", @"sound/ud/step2.wav" ]));
    XCTAssertEqualObjects(steps.toggles, @[ @"looping" ]);
    XCTAssertEqualObjects([sounds soundNamed:@"UdAlarm"].channel, @"voice");
    XCTAssertTrue([UDWolfSoundScripts nameIsFile:@"sound/ud/bell.wav"]);
    XCTAssertFalse([UDWolfSoundScripts nameIsFile:@"UdAlarm"]);

    UDTestWolfFiles *none = [[UDTestWolfFiles alloc] init];
    none.contents = @{};
    XCTAssertEqualObjects([UDWolfSoundScripts soundScriptsOfGameFiles:none].problems,
                          @[ @"WARNING: no sound files found (filelist.txt not found in sound/scripts)" ]);
}

- (void)testAModelsAnimations {
    UDWolfAnimationConfig *config = [UDWolfAnimationConfig configOfText:UDData(UDTestFiles()[@"models/players/infantryss/wolfanim.cfg"])];
    XCTAssertNil(config.problem);
    XCTAssertEqual(config.version, 2);
    XCTAssertEqualObjects(config.names, (@[ @"udwave", @"udsalute" ]));
    XCTAssertEqualObjects([UDWolfAnimationConfig configOfText:UDData(@"VERSION 2\nSTARTANIMS\nudwave 0 10\n")].problem,
                          @"end of file without ENDANIMS: line 5");
    XCTAssertEqualObjects([UDWolfAnimationConfig configOfText:UDData(@"udsize 2\n")].problem, @"unknown token 'udsize'");

    XCTAssertEqualObjects([self.world modelOfCast:@"UDGUARD" language:[UDWolfScriptLanguage AIScripts]], @"infantryss",
                          @"ai_soldier's default skin, infantryss/default");
    XCTAssertEqualObjects([self.world modelOfCast:@"udfriend" language:[UDWolfScriptLanguage AIScripts]], @"udhero");
    XCTAssertNil([self.world modelOfCast:@"nobody" language:[UDWolfScriptLanguage AIScripts]]);
}

#pragma mark - The params as the action reads them

- (void)testTheParamsAsTheParsersBufferKeepsThem {
    NSString *text = @"udguard\n{\n\tspawn\n\t{\n"
                      "\t\tprint \"two words\" and more\n"
                      "\t\tprint aaaaaaaaaa bbbbbbbbbb cccccccccc dddddddddd eeeeeeeeee ffffffffff gggggggggg\n"
                      "\t}\n}\n";
    UDWolfScriptLanguage *language = [UDWolfScriptLanguage AIScripts];
    UDWolfScript *script = [UDWolfScript scriptOfText:UDData(text) language:language name:@"maps/udtest.ai"];
    NSArray<UDWolfScriptAction *> *actions = script.blocks[0].events[0].actions;
    BOOL cut = YES;
    XCTAssertEqualObjects([actions[0] paramsTextIn:language cut:&cut], @"\"two words\" and more");
    XCTAssertFalse(cut);
    XCTAssertEqualObjects([actions[0] paramsReadIn:language], (@[ @"two words", @"and", @"more" ]));
    NSString *kept = [actions[1] paramsTextIn:language cut:&cut];
    XCTAssertTrue(cut);
    XCTAssertEqual(kept.length, 63u, @"params[MAX_QPATH]");
    XCTAssertEqualObjects([actions[1] paramsReadIn:language].lastObject, @"ffffffff");
    [actions[1] paramsTextIn:[UDWolfScriptLanguage entityScriptsOfMultiplayer:NO] cut:&cut];
    XCTAssertFalse(cut, @"an entity script's params[MAX_INFO_STRING]");

    XCTAssertEqualObjects([self said:@"\t\tprint aaaaaaaaaa bbbbbbbbbb cccccccccc dddddddddd eeeeeeeeee ffffffffff gggggggggg"],
                          @[ @"The game keeps only the first 63 characters of an action's params, and reads "
                             "\"aaaaaaaaaa bbbbbbbbbb cccccccccc dddddddddd eeeeeeeeee ffffffff\"." ]);
}

- (void)testTheParamsTheNextTokenCanBe {
    UDWolfScriptWord *gotomarker = [[UDWolfScriptLanguage AIScripts] actionNamed:@"gotomarker"];
    XCTAssertEqualObjects([[gotomarker paramsAfterTokens:@[]] valueForKey:@"name"], @[ @"targetname" ]);
    XCTAssertEqualObjects([[gotomarker paramsAfterTokens:@[ @"udmarker1" ]] valueForKey:@"name"],
                          (@[ @"firetarget", @"noattack", @"nostop" ]), @"optional ones in order, then one found anywhere");
    NSArray<NSString *> *withNostop = @[ @"udmarker1", @"nostop" ];
    XCTAssertEqualObjects([[gotomarker paramsAfterTokens:withNostop] valueForKey:@"name"],
                          (@[ @"firetarget", @"noattack" ]));
    UDWolfScriptWord *playanim = [[UDWolfScriptLanguage AIScripts] actionNamed:@"playanim"];
    XCTAssertEqualObjects([[playanim paramsAfterTokens:@[ @"udwave" ]] valueForKey:@"name"], @[ @"bodypart" ]);
    UDWolfScriptWord *waitAction = [[UDWolfScriptLanguage AIScripts] actionNamed:@"wait"];
    NSArray<NSString *> *tooMany = @[ @"5", @"6", @"udspot", @"more" ];
    XCTAssertEqualObjects([waitAction paramsAfterTokens:tooMany], @[], @"past them all");
}

#pragma mark - What the game says

- (void)testNothingWhereAllIsFound {
    XCTAssertEqualObjects([self said:@"\t\tgotomarker udmarker1 udfriend noattack nostop\n"
                                      "\t\twait 500 32 udspot\n"
                                      "\t\twait forever\n"
                                      "\t\tplaysound UdAlarm\n"
                                      "\t\tplaysound sound/ud/bell.wav\n"
                                      "\t\tplayanim UDWAVE both holdframe forever\n"
                                      "\t\ttrigger udguard alarm\n"
                                      "\t\ttrigger player anything\n"
                                      "\t\talertentity uddoor2\n"
                                      "\t\tgiveweapon weapon_mp40\n"
                                      "\t\tsetammo ammo_9mm 30\n"
                                      "\t\taccum 7 set 1\n"
                                      "\t\tattrib fov 120\n"
                                      "\t\tanim_condition weapons mp40\n"
                                      "\t\tmu_start sound/music/udtheme.wav 500\n"
                                      "\t\tstartcam udintro.camera\n"
                                      "\t\tchangelevel udnext\n"
                                      "\t\taiscriptname udnext"], @[]);
}

- (void)testAMissingParam {
    XCTAssertEqualObjects([self said:@"\t\tgotomarker"],
                          @[ @"When this runs, the game stops: AI Scripting: gotomarker must have an targetname" ]);
    XCTAssertEqualObjects([self said:@"\t\taccum 0 inc"],
                          @[ @"When this runs, the game stops: AI Scripting: accum inc requires a parameter" ]);
    XCTAssertEqualObjects([self said:@"\t\tplayanim udwave"],
                          @[ @"When this runs, the game stops: AI Scripting: syntax error playanim <animation> <legs/torso/both>" ]);
}

- (void)testANameThatFindsNothing {
    XCTAssertEqualObjects([self said:@"\t\tgotomarker udspot"],
                          @[ @"When this runs, the game stops: AI Scripting: gotomarker can't find ai_marker with \"targetname\" = \"udspot\"" ],
                          @"an ai_marker's targetname, no other entity's");
    XCTAssertEqualObjects([self said:@"\t\tgotomarker udmarker1 nowhere"],
                          @[ @"When this runs, the game stops: AI Scripting: gotomarker cannot find targetname \"nowhere\"" ]);
    XCTAssertEqualObjects([self said:@"\t\tgotocast UDFRIEND"],
                          @[ @"When this runs, the game stops: AI Scripting: gotocast can't find AI cast with \"ainame\" = \"UDFRIEND\"" ],
                          @"a character's name: case counts");
    XCTAssertEqualObjects([self said:@"\t\ttrigger nobody alarm"],
                          @[ @"When this runs, the game prints: AI Scripting: trigger can't find AI cast with \"ainame\" = \"nobody alarm\"" ],
                          @"it prints the whole params");
    XCTAssertEqualObjects([self said:@"\t\ttrigger udguard nosuch"],
                          @[ @"udguard has no event \"trigger nosuch\": nothing happens." ]);
    XCTAssertEqualObjects([self said:@"\t\tselectweapon weapon_udgun"],
                          @[ @"When this runs, the game stops: AI Scripting: selectweapon: unknown weapon \"weapon_udgun\"" ]);
    XCTAssertEqualObjects([self said:@"\t\tgiveweapon weapon_udgun"],
                          (@[ @"When the script is read, the game stops: RegisterItem: NULL",
                              @"When this runs, the game stops: AI Scripting: giveweapon weapon_udgun, unknown weapon" ]));
    XCTAssertEqualObjects([self said:@"\t\tsetammo ammo_udgun 5"],
                          @[ @"The game waits here for good: no item has this name." ]);
}

- (void)testSoundsAnimationsAndFiles {
    XCTAssertEqualObjects([self said:@"\t\tplaysound UdNoise"],
                          @[ @"No sound script has a sound named \"UdNoise\": nothing plays." ]);
    XCTAssertEqualObjects([self said:@"\t\tplaysound sound/ud/none.wav"],
                          @[ @"The game has no file \"sound/ud/none.wav\": nothing plays." ]);
    XCTAssertEqualObjects([self said:@"\t\tplayanim udbow both"],
                          @[ @"When this runs, the game stops: BG_AnimationIndexForString: unknown index 'udbow' for model 'infantryss'" ]);
    XCTAssertEqualObjects([self said:@"\t\tplayanim udbow both" by:@"udfriend"], @[],
                          @"a model whose animations are not known: nothing said");
    XCTAssertEqualObjects([self said:@"\t\tplayanim udwave sideways"],
                          @[ @"When this runs, the game stops: BG_IndexForString: unknown token 'sideways'" ]);
    XCTAssertEqualObjects([self said:@"\t\tstartcam udoutro"],
                          @[ @"When this runs, the game prints: Unable to load camera udoutro.camera" ]);
    XCTAssertEqualObjects([self said:@"\t\tchangelevel udnowhere"],
                          @[ @"The game has no map maps/udnowhere.bsp." ]);
    XCTAssertEqualObjects([self said:@"\t\tentityscriptname udnext"],
                          @[ @"The game has no maps/udnext.script." ]);
}

- (void)testWordsNumbersAndRanges {
    XCTAssertEqualObjects([self said:@"\t\taccum 8 set 1"],
                          @[ @"When this runs, the game stops: AI Scripting: accum buffer is outside range (0 - 7)" ]);
    XCTAssertEqualObjects([self said:@"\t\taccum 0 add 1"],
                          @[ @"When this runs, the game stops: AI Scripting: accum add: unknown command" ]);
    XCTAssertEqualObjects([self said:@"\t\twait soon"],
                          @[ @"\"soon\" is no number: the game reads duration as 0." ]);
    XCTAssertEqualObjects([self said:@"\t\tattrib udskill 1"],
                          @[ @"The game ignores \"udskill\": no attribute has this name." ]);
    XCTAssertEqualObjects([self said:@"\t\tanim_condition weapons udgun"],
                          @[ @"When this runs, the game stops: BG_IndexForString: unknown token 'udgun'" ]);
}

- (void)testWhatTheWorldDoesNotKnowIsNotChecked {
    UDWolfScriptWorld *unknown = [[UDWolfScriptWorld alloc] initWithFiles:nil map:nil soundScripts:nil aiScript:nil];
    self.world = unknown;
    XCTAssertNil(unknown.castNames);
    XCTAssertEqualObjects([self said:@"\t\tgotomarker anywhere\n\t\tplaysound UdNoise\n\t\tplayanim udbow both\n\t\tgotocast anyone"], @[]);
    XCTAssertEqualObjects([self said:@"\t\tgotomarker"],
                          @[ @"When this runs, the game stops: AI Scripting: gotomarker must have an targetname" ]);

    UDWolfScript *ai = [UDWolfScript scriptOfText:UDData(@"udguard { spawn { } }\nplayer { spawn { } }\n")
                                         language:[UDWolfScriptLanguage AIScripts] name:@"maps/udtest.ai"];
    self.world = [[UDWolfScriptWorld alloc] initWithFiles:nil map:nil soundScripts:nil aiScript:ai];
    XCTAssertEqualObjects(self.world.castNames, (@[ @"udguard", @"player" ]), @"without a map, the AI script's blocks");
}

- (void)testAFieldIsItsLastPairs {
    XCTAssertEqualObjects([self said:@"\t\talertentity uddoor1"],
                          @[ @"When this runs, the game stops: AI Scripting: alertentity cannot find targetname \"uddoor1\"" ]);
}

- (void)testAnActionTheGameAlwaysStopsAt {
    XCTAssertEqual([self said:@"\t\tspawncast udguard udmarker1"].count, 1u);
    XCTAssertTrue([[self said:@"\t\tspawncast udguard udmarker1"].firstObject hasPrefix:@"When this runs, the game stops: "]);
}

- (void)testAnAnimationsPlaceInItsConfig {
    NSData *text = [@"version 2\nSTARTANIMS\n  Salute 0 10 0 20 0\nkneel 10 5 0 15 0\nENDANIMS\n" dataUsingEncoding:NSUTF8StringEncoding];
    UDWolfAnimationConfig *config = [UDWolfAnimationConfig configOfText:text];
    XCTAssertEqual([config locationOfAnimationNamed:@"salute"], 23u);
    XCTAssertEqual([config locationOfAnimationNamed:@"KNEEL"], 42u);
    XCTAssertEqual([config locationOfAnimationNamed:@"none"], (NSUInteger)NSNotFound);
    XCTAssertEqualObjects([UDWolfAnimationConfig pathOfModel:@"infantryss"], @"models/players/infantryss/wolfanim.cfg");
}

@end
