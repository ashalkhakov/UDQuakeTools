/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtFileTests.m — Jedi Academy's ext_data read as each game reads it:
 * the blocks found as the game finds them, each key's tokens, what the
 * game prints. The files are written here.
 */

#import <XCTest/XCTest.h>
#import "UDExtFile.h"
#import "UDExtTokenizer.h"

@interface UDExtFileTests : XCTestCase
@end

@implementation UDExtFileTests

- (UDExtFile *)read:(NSString *)text kind:(UDExtKind)kind game:(UDExtGame)game {
    return [UDExtFile fileOfText:[text dataUsingEncoding:NSISOLatin1StringEncoding] kind:kind game:game name:@"test"];
}

- (NSArray<NSString *> *)messagesOf:(UDExtFile *)file {
    return [file.problems valueForKey:@"message"];
}

- (void)testTheKindIsWhereTheGameLooks {
    XCTAssertEqual([UDExtFile kindOfPath:@"ext_data/npcs/reborn.npc"], UDExtKindNPC);
    XCTAssertEqual([UDExtFile kindOfPath:@"ext_data/sabers/kyle.SAB"], UDExtKindSaber);
    XCTAssertEqual([UDExtFile kindOfPath:@"ext_data/vehicles/swoop.veh"], UDExtKindVehicle);
    XCTAssertEqual([UDExtFile kindOfPath:@"ext_data/vehicles/weapons/blaster.vwp"], UDExtKindVehicleWeapon);
    XCTAssertEqual([UDExtFile kindOfPath:@"maps/t1.bsp"], UDExtKindNone);
}

- (void)testTheTokenizerKeepsEachTokensBytes {
    NSData *text = [@"a \"b c\" // d\n 12" dataUsingEncoding:NSISOLatin1StringEncoding];
    UDExtTokenizer *tokens = [[UDExtTokenizer alloc] initWithText:text];
    XCTAssertEqualObjects([tokens tokenWithLineBreaks].text, @"a");
    UDConfigToken *quoted = [tokens tokenOnLine];
    XCTAssertEqualObjects(quoted.text, @"b c");
    XCTAssertEqualObjects(NSStringFromRange(quoted.range), NSStringFromRange(NSMakeRange(2, 5)), @"its quotes with it");
    // the line ends (after its comment) first: no token, and the next read
    // is on the next line
    XCTAssertNil([tokens tokenOnLine]);
    XCTAssertEqual(tokens.position, 14u);
    XCTAssertEqualObjects([tokens tokenOnLine].text, @"12");
    XCTAssertNil([tokens tokenWithLineBreaks], @"the end of the text");
}

- (void)testTheTokenizersWordsCommentsAndEnd {
    NSMutableData *text = [[@"/* a\n b */ x\"y{}//z\r\n\"\"\n" dataUsingEncoding:NSISOLatin1StringEncoding] mutableCopy];
    [text appendBytes:"\0hidden" length:7];
    UDExtTokenizer *tokens = [[UDExtTokenizer alloc] initWithText:text];
    XCTAssertEqual(tokens.length, 24u, @"a 0 byte ends the text");
    // a word goes on over quotes, braces and slashes in it
    XCTAssertEqualObjects([tokens tokenWithLineBreaks].text, @"x\"y{}//z");
    UDConfigToken *empty = [tokens tokenWithLineBreaks];
    XCTAssertNotNil(empty);
    XCTAssertFalse(UDExtIsToken(empty), @"the quoted \"\" is no token");
    XCTAssertNil([tokens tokenWithLineBreaks]);
    // a skipped line: past its line break
    tokens.position = 0;
    [tokens skipLine];
    XCTAssertEqual(tokens.position, 5u);
    // a long token keeps 1023 bytes, and is read whole
    NSString *longWord = [@"" stringByPaddingToLength:1100 withString:@"w" startingAtIndex:0];
    tokens = [[UDExtTokenizer alloc] initWithText:[[longWord stringByAppendingString:@" next"] dataUsingEncoding:NSISOLatin1StringEncoding]];
    UDConfigToken *token = [tokens tokenWithLineBreaks];
    XCTAssertEqual(token.text.length, 1023u);
    XCTAssertEqual(token.range.length, 1100u);
    XCTAssertEqualObjects([tokens tokenWithLineBreaks].text, @"next");
}

- (void)testANumberMissingAtTheEndIsSaid {
    UDExtFile *file = [self read:@"udsaber\n{\nnumBlades" kind:UDExtKindSaber game:UDExtGameSinglePlayer];
    XCTAssertEqualObjects([self messagesOf:file], (@[
        @"numBlades: expected a whole number on its line",
        @"saber 'udsaber': the file ends before its closing '}'",
    ]));
    XCTAssertFalse(file.problems[0].isError);
    XCTAssertEqual(file.problems[0].location, 10u, @"at the key");
    XCTAssertEqual([file.blocks.firstObject entryNamed:@"numBlades"].valueTokens.count, 0u);
}

- (void)testAVehiclesKeysAreReadAsTheGameReadsThem {
    NSString *text =
        @"// a speeder of ours\n"
        @"udspeeder\n"
        @"{\n"
        @"\tname\t\tudspeeder\n"
        @"\ttype\t\tVH_SPEEDER\n"
        @"\tspeedMax\t900\t// as fast as a swoop\n"
        @"\tcenterOfGravity\t\"0 0\"\n"
        @"\triderAnim\tBOTH_VS_IDLE\n"
        @"\tweap1\t\tudblaster\n"
        @"\tbogus\t\t1\n"
        @"}\n"
        @"udwalker { name skipped\n"
        @"\tarmor 10 and the rest of the line\n"
        @"}\n";
    UDExtFile *file = [self read:text kind:UDExtKindVehicle game:UDExtGameMultiplayer];
    XCTAssertEqualObjects([file.blocks valueForKey:@"name"], (@[@"udspeeder", @"udwalker"]));
    UDExtBlock *speeder = file.blocks[0];
    XCTAssertTrue(speeder.isValid);
    XCTAssertEqualObjects([speeder.entries valueForKeyPath:@"keyToken.text"],
                          (@[@"name", @"type", @"speedMax", @"centerOfGravity", @"riderAnim", @"weap1", @"bogus"]));
    UDExtEntry *type = [speeder entryNamed:@"TYPE"];
    XCTAssertEqualObjects(type.value, @"VH_SPEEDER");
    XCTAssertEqual(type.key.valueKind, UDExtValueVehicleType);
    XCTAssertTrue([type.key.names containsObject:@"VH_WALKER"]);
    XCTAssertEqualObjects(type.key.summary, @"Which family of vehicle it is, which decides how it moves and is driven.");
    XCTAssertEqual([speeder entryNamed:@"riderAnim"].key.valueKind, UDExtValueAnim);
    XCTAssertEqual([speeder entryNamed:@"weap1"].key.valueKind, UDExtValueVehicleWeapon);
    XCTAssertNil([speeder entryNamed:@"bogus"].key, @"not one of the game's");
    UDConfigToken *gravity = [speeder entryNamed:@"centerOfGravity"].valueTokens.firstObject;
    XCTAssertEqualObjects(gravity.text, @"0 0");
    XCTAssertEqualObjects([text substringWithRange:gravity.range], @"\"0 0\"");
    XCTAssertEqualObjects(speeder.closeToken.text, @"}");
    XCTAssertEqualObjects([text substringWithRange:speeder.range], [text substringWithRange:NSMakeRange(21, [text rangeOfString:@"}\n"].location + 1 - 21)]);
    // the game skips the rest of a line: after the '{', after a value
    UDExtBlock *walker = file.blocks[1];
    XCTAssertEqualObjects([walker.entries valueForKeyPath:@"keyToken.text"], (@[@"armor"]));
    XCTAssertEqualObjects([walker entryNamed:@"armor"].value, @"10");
    XCTAssertEqualObjects([self messagesOf:file], (@[
        @"centerOfGravity: expected three numbers (\"x y z\"), found '0 0'",
        @"unknown vehicle key 'bogus' (with the value '1')",
    ]));
    XCTAssertFalse(file.problems[0].isError);
    XCTAssertTrue(file.problems[1].isError);
    XCTAssertEqual([file.problems[1] lineIn:file.text], 10);
}

- (void)testAKeyWithoutAValueTakesTheNextTokenAndTheEndIsAnError {
    UDExtFile *file = [self read:@"udspeeder\n{\n\tsoundOn\n}\n" kind:UDExtKindVehicle game:UDExtGameSinglePlayer];
    // soundOn's value is the '}': the block goes on to the end of the file
    XCTAssertEqualObjects([file.blocks.firstObject entryNamed:@"soundOn"].value, @"}");
    XCTAssertFalse(file.blocks.firstObject.isValid);
    XCTAssertEqualObjects([self messagesOf:file], (@[@"vehicle 'udspeeder': the file ends before its closing '}'"]));
    XCTAssertTrue(file.problems.firstObject.isError);
}

- (void)testEachGameHasItsOwnKeys {
    XCTAssertNotNil([UDExtFile keyNamed:@"armorLowFX" ofKind:UDExtKindVehicle game:UDExtGameSinglePlayer]);
    XCTAssertNil([UDExtFile keyNamed:@"armorLowFX" ofKind:UDExtKindVehicle game:UDExtGameMultiplayer]);
    NSString *text = @"udship\n{\n\tarmorLowFX\tships/smoke\n}\n";
    XCTAssertEqual([self read:text kind:UDExtKindVehicle game:UDExtGameSinglePlayer].problems.count, 0u);
    XCTAssertEqualObjects([self messagesOf:[self read:text kind:UDExtKindVehicle game:UDExtGameMultiplayer]],
                          (@[@"unknown vehicle key 'armorLowFX' (with the value 'ships/smoke')"]));
    XCTAssertGreaterThan([UDExtFile keysOfKind:UDExtKindVehicle game:UDExtGameSinglePlayer].count,
                         [UDExtFile keysOfKind:UDExtKindVehicle game:UDExtGameMultiplayer].count);
    XCTAssertTrue([[UDExtFile namesOfValueKind:UDExtValueAnim game:UDExtGameMultiplayer] containsObject:@"BOTH_VS_IDLE"]);
}

- (void)testAVehicleWeaponsKeys {
    NSString *text = @"udblaster\n{\n\tname\tudblaster\n\tspeed\t3000\n\tshotFX\tships/blaster\n\tsplash\t2\n}\n";
    UDExtFile *file = [self read:text kind:UDExtKindVehicleWeapon game:UDExtGameMultiplayer];
    UDExtBlock *block = file.blocks.firstObject;
    XCTAssertEqual([block entryNamed:@"shotFX"].key.valueKind, UDExtValueEffect);
    XCTAssertEqual([block entryNamed:@"speed"].key.valueKind, UDExtValueFloat);
    XCTAssertEqualObjects([self messagesOf:file], (@[@"unknown vehicle weapon key 'splash' (with the value '2')"]));
}

- (void)testASabersKeywordsAreReadAsEachGameReadsThem {
    NSString *text =
        @"udsaber\n"
        @"{\n"
        @"name\t\t\"Our Saber\"\n"
        @"saberType\tSABER_STAFF\n"
        @"saberModel\tmodels/weapons2/saber_ud/saber_ud.glm\n"
        @"numBlades\t2\n"
        @"saberColor\tgreen\n"
        @"saberLength\t32 extra\n"
        @"onInWater\t1\n"
        @"fallSound1\tsound/weapons/saber/ud_fall.wav\n"
        @"glow\t1\n"
        @"twoHanded\n"
        @"}\n";
    UDExtFile *mp = [self read:text kind:UDExtKindSaber game:UDExtGameMultiplayer];
    UDExtBlock *saber = mp.blocks.firstObject;
    XCTAssertEqualObjects([saber entryNamed:@"name"].value, @"Our Saber");
    XCTAssertEqual([saber entryNamed:@"saberType"].key.valueKind, UDExtValueSaberType);
    XCTAssertTrue([[saber entryNamed:@"saberType"].key.names containsObject:@"SABER_STAFF"]);
    XCTAssertEqual([saber entryNamed:@"saberColor"].key.valueKind, UDExtValueSaberColor);
    XCTAssertTrue([[saber entryNamed:@"saberColor"].key.names containsObject:@"purple"]);
    XCTAssertEqual([saber entryNamed:@"saberModel"].key.valueKind, UDExtValueModel);
    // the line is not skipped after a value: "extra" is read as a keyword
    XCTAssertEqualObjects([saber.entries valueForKeyPath:@"keyToken.text"],
                          (@[@"name", @"saberType", @"saberModel", @"numBlades", @"saberColor", @"saberLength", @"extra",
                             @"onInWater", @"fallSound1", @"glow", @"twoHanded"]));
    // onInWater: multiplayer skips its line; fallSound1 is single player's
    XCTAssertEqual([saber entryNamed:@"onInWater"].valueTokens.count, 0u);
    XCTAssertEqual([saber entryNamed:@"onInWater"].key.valueKind, UDExtValueIgnored);
    // twoHanded has no number on its line: the read has gone on to the next
    // line when it says so, and skipping the line skips the '}' there
    XCTAssertEqualObjects([self messagesOf:mp], (@[
        @"unknown saber key 'extra'",
        @"unknown saber key 'fallSound1'",
        @"unknown saber key 'glow'",
        @"twoHanded: expected a whole number on its line",
        @"saber 'udsaber': the file ends before its closing '}'",
    ]));
    XCTAssertFalse(saber.isValid);
    UDExtFile *sp = [self read:text kind:UDExtKindSaber game:UDExtGameSinglePlayer];
    UDExtBlock *spSaber = sp.blocks.firstObject;
    XCTAssertEqualObjects([spSaber entryNamed:@"onInWater"].value, @"1");
    XCTAssertEqual([spSaber entryNamed:@"onInWater"].key.valueKind, UDExtValueBool);
    XCTAssertEqual([spSaber entryNamed:@"fallSound1"].key.valueKind, UDExtValueSound);
    XCTAssertEqualObjects([self messagesOf:sp], (@[
        @"unknown saber key 'extra'",
        @"unknown saber key 'glow'",
        @"twoHanded: expected a whole number on its line",
        @"saber 'udsaber': the file ends before its closing '}'",
    ]));
}

- (void)testTooManyBladesStopTheGame {
    UDExtFile *file = [self read:@"udsaber\n{\nnumBlades 9\n}\n" kind:UDExtKindSaber game:UDExtGameMultiplayer];
    XCTAssertEqualObjects([self messagesOf:file], (@[@"numBlades must be 1 to 8, not 9: the game stops here"]));
    XCTAssertTrue(file.problems.firstObject.isError);
}

- (void)testABlockWithoutItsBraceIsNotRead {
    UDExtFile *file = [self read:@"udsaber name x\n" kind:UDExtKindSaber game:UDExtGameMultiplayer];
    XCTAssertFalse(file.blocks.firstObject.isValid);
    XCTAssertEqualObjects([self messagesOf:file].firstObject, @"udsaber: expected '{' after the name, found 'name'");
}

- (void)testAnNPCsKeysAreReadAsEachGameReadsThem {
    NSString *text =
        @"udtrooper\n"
        @"{\n"
        @"\tfullName\t\"Our Trooper\"\n"
        @"\tplayerTeam\tTEAM_ENEMY\n"
        @"\tscale\t110\n"
        @"\tscaleX\t50\n"
        @"\thealth\t-5\n"
        @"\taim\t9\n"
        @"\tFP_PUSH\t3\n"
        @"\tsaberColor3\tblue\n"
        @"\tsaberColor9\tred\n"
        @"\tcustomRGBA\tjedi_hm\n"
        @"\tcustomRGBA\t10 20 30 255\n"
        @"\tfrobnicate\t1\n"
        @"}\n";
    UDExtFile *mp = [self read:text kind:UDExtKindNPC game:UDExtGameMultiplayer];
    UDExtBlock *npc = mp.blocks.firstObject;
    XCTAssertTrue(npc.isValid);
    XCTAssertEqualObjects([npc entryNamed:@"fullName"].value, @"Our Trooper");
    XCTAssertEqual([npc entryNamed:@"playerTeam"].key.valueKind, UDExtValueTeam);
    XCTAssertTrue([[npc entryNamed:@"playerTeam"].key.names containsObject:@"NPCTEAM_ENEMY"]);
    XCTAssertEqual([npc entryNamed:@"FP_PUSH"].key.valueKind, UDExtValueInt);
    XCTAssertEqual([npc entryNamed:@"saberColor3"].key.valueKind, UDExtValueSaberColor);
    XCTAssertEqual([npc.entries[10] valueTokens].count, 4u, @"a colour of four numbers");
    XCTAssertEqual([npc.entries[9] valueTokens].count, 1u, @"a random colour's name");
    XCTAssertEqualObjects([self messagesOf:mp], (@[
        @"multiplayer ignores scaleX: use scale",
        @"health is -5, but must be 0 or more",
        @"aim is 9, but must be from 1 to 5",
        @"unknown NPC key 'saberColor9'",
        @"unknown NPC key 'frobnicate'",
    ]));
    // single player reads saberColor by its prefix: the ninth blade is not
    // there, and its colour is read as a key
    UDExtFile *sp = [self read:text kind:UDExtKindNPC game:UDExtGameSinglePlayer];
    XCTAssertEqual([sp.blocks.firstObject entryNamed:@"saberColor3"].key.valueKind, UDExtValueSaberColor);
    XCTAssertEqualObjects([self messagesOf:sp], (@[
        @"health is -5, but must be 0 or more",
        @"aim is 9, but must be from 1 to 5",
        @"saberColor9: a blade number after saberColor must be 2 to 8, or none",
        @"unknown NPC key 'red'",
        @"unknown NPC key 'frobnicate'",
    ]));
}

- (void)testAnNPCWithoutItsEndIsAnError {
    UDExtFile *file = [self read:@"udtrooper\n{\nhealth 10\n" kind:UDExtKindNPC game:UDExtGameMultiplayer];
    XCTAssertFalse(file.blocks.firstObject.isValid);
    XCTAssertEqualObjects([self messagesOf:file].lastObject, @"NPC 'udtrooper': the file ends before its closing '}'");
}

- (void)testWeaponsDatIsReadAsSinglePlayerReadsIt {
    NSString *text =
        @"// our weapons\n"
        @"{\n"
        @"\tweapontype\tWP_BLASTER\n"
        @"\tweaponmodel\tmodels/weapons2/ud_blaster/ud_blaster.md3\n"
        @"\tfireTime\t20000\n"
        @"\tmissileLightColor\t1 2 0.5\n"
        @"\tmissileFuncName\tud_func\n"
        @"\tbarrelcount\t1 // one\n"
        @"\tfiringforce\tsomething else\n"
        @"\tsparkle\t3\n"
        @"}\n"
        @"stray\n"
        @"{\n"
        @"\tammo\tAMMO_BLASTER\n"
        @"\tammomax\t300\n"
        @"}\n";
    XCTAssertEqual([UDExtFile kindOfPath:@"ext_data/weapons.dat"], UDExtKindWeapons);
    XCTAssertEqual([UDExtFile gamesOfKind:UDExtKindWeapons], UDExtGameSinglePlayer);
    UDExtFile *file = [self read:text kind:UDExtKindWeapons game:UDExtGameMultiplayer];
    XCTAssertEqual(file.game, UDExtGameSinglePlayer, @"read as the game that reads it");
    XCTAssertEqualObjects([file.blocks valueForKey:@"name"], (@[@"WP_BLASTER", @"AMMO_BLASTER"]));
    UDExtBlock *blaster = file.blocks.firstObject;
    XCTAssertTrue(blaster.isValid);
    XCTAssertEqualObjects(blaster.openToken.text, @"{");
    XCTAssertEqualObjects(blaster.closeToken.text, @"}");
    XCTAssertEqual([blaster entryNamed:@"weaponmodel"].key.valueKind, UDExtValueModel);
    XCTAssertEqual([blaster entryNamed:@"missileFuncName"].key.valueKind, UDExtValueName);
    XCTAssertTrue([[blaster entryNamed:@"missileFuncName"].key.names containsObject:@"blaster_func"]);
    XCTAssertEqual([blaster entryNamed:@"missileLightColor"].valueTokens.count, 3u);
    // an unknown key's value is read as a key: weapons.dat skips no line
    XCTAssertEqualObjects([self messagesOf:file], (@[
        @"fireTime is 20000, but must be from 0 to 10000",
        @"missileLightColor is 2, but must be from 0 to 1",
        @"missileFuncName: 'ud_func' is not one of its names",
        @"unknown weapons.dat key 'sparkle'",
        @"unknown weapons.dat key '3'",
    ]));
}

- (void)testItemsDatIsReadAsSinglePlayerReadsIt {
    NSString *text =
        @"{\n"
        @"itemname\tITM_UD_PICKUP\n"
        @"type\tIT_WEAPON\n"
        @"tag\tWP_BLASTER\n"
        @"min\t-8 -8 0\n"
        @"count\t5000\n"
        @"glow\t1 2 3\n"
        @"worldmodel\tmodels/items/ud.md3\n"
        @"}\n"
        @"{\n"
        @"itemname\tITM_MEDPAK_PICKUP\n";
    XCTAssertEqual([UDExtFile kindOfPath:@"ext_data/items.dat"], UDExtKindItems);
    UDExtFile *file = [self read:text kind:UDExtKindItems game:UDExtGameSinglePlayer];
    XCTAssertEqualObjects([file.blocks valueForKey:@"name"], (@[@"ITM_UD_PICKUP", @"ITM_MEDPAK_PICKUP"]));
    XCTAssertEqual([file.blocks.firstObject entryNamed:@"min"].valueTokens.count, 3u);
    XCTAssertEqual([file.blocks.firstObject entryNamed:@"min"].key.valueKind, UDExtValueTriple);
    XCTAssertTrue(file.blocks.firstObject.isValid);
    // items.dat skips the line of a key it does not know; a block the file
    // ends in is read for ever: said once here
    XCTAssertEqualObjects([self messagesOf:file], (@[
        @"itemname: 'ITM_UD_PICKUP' is not one of its names",
        @"count is 5000, but must be from 0 to 1000",
        @"unknown items.dat key 'glow'",
        @"items.dat: the file ends before the block's closing '}'",
    ]));
    XCTAssertFalse(file.blocks.lastObject.isValid);
}

- (void)testAVehicleKeyWithoutAValueIsAnError {
    UDExtFile *file = [self read:@"udspeeder\n{\n\tname\t\"\"\n}\n" kind:UDExtKindVehicle game:UDExtGameMultiplayer];
    XCTAssertEqualObjects([self messagesOf:file], (@[@"name has no value"]));
    XCTAssertTrue(file.problems.firstObject.isError);
    XCTAssertEqual([file.blocks.firstObject entryNamed:@"name"].valueTokens.count, 0u, @"no empty token kept");
    XCTAssertTrue(file.blocks.firstObject.isValid);
}

- (void)testAnNPCsScaleAndItsBrace {
    UDExtFile *file = [self read:@"udgiant\n{\n\tscale\t2000\n}\nudnothing\n" kind:UDExtKindNPC game:UDExtGameMultiplayer];
    XCTAssertEqualObjects([self messagesOf:file], (@[
        @"multiplayer cannot scale an NPC to 1024% or more",
        @"udnothing: expected '{' after the name, found the end of the file",
    ]));
    XCTAssertEqual(file.problems[0].location, 17u, @"at the value");
    XCTAssertEqual([self read:@"udgiant\n{\n\tscale\t2000\n}\n" kind:UDExtKindNPC game:UDExtGameSinglePlayer].problems.count, 0u);
}

- (void)testAWeaponsDatValueTooLong {
    NSString *path = [@"models/" stringByPaddingToLength:70 withString:@"m" startingAtIndex:0];
    NSString *text = [NSString stringWithFormat:@"{\n\tweapontype\tWP_BLASTER\n\tweaponmodel\t%@\n}\n", path];
    UDExtFile *file = [self read:text kind:UDExtKindWeapons game:UDExtGameSinglePlayer];
    XCTAssertEqualObjects([self messagesOf:file],
                          (@[[NSString stringWithFormat:@"weaponmodel: '%@' is longer than 63 characters", path]]));
}

- (void)testSinglePlayersWalkCountsANameThatIsABrace {
    // single player passes over "{ a }" as one section; multiplayer's walk
    // takes each brace for a name, the token after it passed over, and a
    // '}' passed over never brings the count back
    NSString *text = @"{ a }\nudsaber\n{\n}\n";
    XCTAssertEqualObjects([[self read:text kind:UDExtKindSaber game:UDExtGameSinglePlayer].blocks valueForKey:@"name"],
                          (@[@"{", @"udsaber"]));
    XCTAssertEqualObjects([[self read:text kind:UDExtKindSaber game:UDExtGameMultiplayer].blocks valueForKey:@"name"],
                          (@[@"{", @"}", @"{"]));
}

- (void)testWhatAKeyTakesAndWhichGameAloneReadsIt {
    UDExtKey *tint = [UDExtFile keyNamed:@"customRGBA" ofKind:UDExtKindNPC game:UDExtGameSinglePlayer];
    NSString *problem = nil;
    XCTAssertTrue([tint takesValue:@"255" part:1 problem:&problem]);
    XCTAssertFalse([tint takesValue:@"red" part:1 problem:&problem]);
    XCTAssertEqualObjects(problem, @"The game reads a whole number here.");
    XCTAssertTrue([tint takesValue:@"random" part:0 problem:NULL], @"its first a name of random tints too");
    XCTAssertNil([tint gameNoteAmong:UDExtGameBoth]);

    UDExtKey *armor = [UDExtFile keyNamed:@"armorLowFX" ofKind:UDExtKindVehicle game:UDExtGameSinglePlayer];
    if (armor.games == UDExtGameSinglePlayer) XCTAssertEqualObjects([armor gameNoteAmong:UDExtGameSinglePlayer], @"Single player only.");
    XCTAssertTrue([UDExtKey valueKindIsList:UDExtValueSkins]);
    XCTAssertFalse([UDExtKey valueKindIsList:UDExtValueNPC]);
}

@end
