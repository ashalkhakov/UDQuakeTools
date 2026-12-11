/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtFileTests.m — Jedi Academy's ext_data read as each game reads it:
 * the blocks found as the game finds them, each key's tokens, what the
 * game prints. The files are written here.
 */

#import <XCTest/XCTest.h>
#import "UDExtFile.h"
#import "UDExtReader.h"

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

- (void)testTheReaderKeepsTokensAndWhatTheGamePrints {
    NSData *text = [@"a \"b c\" // d\n 12" dataUsingEncoding:NSISOLatin1StringEncoding];
    UDExtReader *reader = [[UDExtReader alloc] initWithText:text parseName:@"test"];
    const char *p = reader.start;
    XCTAssertEqual(strcmp(UDX_COM_ParseExt(reader, &p, YES), "a"), 0);
    const char *s = NULL;
    XCTAssertFalse(UDX_COM_ParseString(reader, &p, &s));
    XCTAssertEqual(strcmp(s, "b c"), 0);
    XCTAssertEqualObjects(NSStringFromRange(reader.lastToken.range), NSStringFromRange(NSMakeRange(2, 5)), @"its quotes with it");
    // COM_ParseString never fails: "" at the line's end
    XCTAssertFalse(UDX_COM_ParseString(reader, &p, &s));
    XCTAssertEqual(strcmp(s, ""), 0);
    XCTAssertEqual(reader.problems.count, 0u);
    // having stopped at the line's end, the next read is on the next line
    int n = 0;
    XCTAssertFalse(UDX_COM_ParseInt(reader, &p, &n));
    XCTAssertEqual(n, 12);
    // COM_ParseInt fails at the end, with the game's warning
    XCTAssertTrue(UDX_COM_ParseInt(reader, &p, &n));
    XCTAssertEqualObjects(reader.problems.firstObject.message, @"WARNING: test, line 2: COM_ParseInt: unexpected EOF");
    XCTAssertEqual(reader.tokens.count, 3u);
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
    XCTAssertEqualObjects(type.key.summary, @"what kind of vehicle");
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
        @"BG_ParseVehicleParm: VEC3 sscanf() failed to read 3 floats ('angle' key bug?)",
        @"ERROR: Unknown Vehicle key/value pair 'bogus', '1'!",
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
    XCTAssertEqualObjects([self messagesOf:file], (@[@"ERROR: unexpected EOF while parsing Vehicle 'udspeeder'"]));
    XCTAssertTrue(file.problems.firstObject.isError);
}

- (void)testEachGameHasItsOwnKeys {
    XCTAssertNotNil([UDExtFile keyNamed:@"armorLowFX" ofKind:UDExtKindVehicle game:UDExtGameSinglePlayer]);
    XCTAssertNil([UDExtFile keyNamed:@"armorLowFX" ofKind:UDExtKindVehicle game:UDExtGameMultiplayer]);
    NSString *text = @"udship\n{\n\tarmorLowFX\tships/smoke\n}\n";
    XCTAssertEqual([self read:text kind:UDExtKindVehicle game:UDExtGameSinglePlayer].problems.count, 0u);
    XCTAssertEqualObjects([self messagesOf:[self read:text kind:UDExtKindVehicle game:UDExtGameMultiplayer]],
                          (@[@"ERROR: Unknown Vehicle key/value pair 'armorLowFX', 'ships/smoke'!"]));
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
    XCTAssertEqualObjects([self messagesOf:file], (@[@"ERROR: Unknown Vehicle Weapon key/value pair 'splash','2'!"]));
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
    // twoHanded has no number on its line: COM_ParseInt has gone on to the
    // next line when it says so, and SkipRestOfLine skips the '}' there
    XCTAssertEqualObjects([self messagesOf:mp], (@[
        @"WARNING: unknown keyword 'extra' while parsing saber 'udsaber'",
        @"WARNING: unknown keyword 'fallSound1' while parsing saber 'udsaber'",
        @"WARNING: unknown keyword 'glow' while parsing saber 'udsaber'",
        @"WARNING: saberinfo, line 13: COM_ParseInt: unexpected EOF",
        @"ERROR: unexpected EOF while parsing 'udsaber' (WP_SaberParseParms)",
    ]));
    XCTAssertFalse(saber.isValid);
    UDExtFile *sp = [self read:text kind:UDExtKindSaber game:UDExtGameSinglePlayer];
    UDExtBlock *spSaber = sp.blocks.firstObject;
    XCTAssertEqualObjects([spSaber entryNamed:@"onInWater"].value, @"1");
    XCTAssertEqual([spSaber entryNamed:@"onInWater"].key.valueKind, UDExtValueBool);
    XCTAssertEqual([spSaber entryNamed:@"fallSound1"].key.valueKind, UDExtValueSound);
    XCTAssertEqualObjects([self messagesOf:sp], (@[
        @"WARNING: unknown keyword 'extra' while parsing 'udsaber'",
        @"WARNING: unknown keyword 'glow' while parsing 'udsaber'",
        @"unexpected EOF in COM_ParseInt",
        @"ERROR: unexpected EOF while parsing 'udsaber' (WP_SaberParseParms)",
    ]));
}

- (void)testTooManyBladesStopTheGame {
    UDExtFile *file = [self read:@"udsaber\n{\nnumBlades 9\n}\n" kind:UDExtKindSaber game:UDExtGameMultiplayer];
    XCTAssertEqualObjects([self messagesOf:file], (@[@"WP_SaberParseParms: saber udsaber has illegal number of blades (9) max: 8"]));
    XCTAssertTrue(file.problems.firstObject.isError);
}

- (void)testABlockWithoutItsBraceIsNotRead {
    UDExtFile *file = [self read:@"udsaber name x\n" kind:UDExtKindSaber game:UDExtGameMultiplayer];
    XCTAssertFalse(file.blocks.firstObject.isValid);
    XCTAssertEqualObjects([self messagesOf:file].firstObject, @"required string '{' missing");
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
    // the games print the value as the key's name: token is com_token, which
    // COM_ParseInt has read the value into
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
        @"MP doesn't support xyz scaling, use 'scale'.",
        @"WARNING: bad -5 in NPC 'udtrooper'",
        @"bad 9 in NPC 'udtrooper'",
        @"WARNING: unknown keyword 'saberColor9' while parsing 'udtrooper'",
        @"WARNING: unknown keyword 'frobnicate' while parsing 'udtrooper'",
    ]));
    // single player reads saberColor by its prefix: the ninth blade is not
    // there, and its colour is read as a key
    UDExtFile *sp = [self read:text kind:UDExtKindNPC game:UDExtGameSinglePlayer];
    XCTAssertEqual([sp.blocks.firstObject entryNamed:@"saberColor3"].key.valueKind, UDExtValueSaberColor);
    XCTAssertEqualObjects([self messagesOf:sp], (@[
        @"WARNING: bad -5 in NPC 'udtrooper'",
        @"bad 9 in NPC 'udtrooper'",
        @"WARNING: bad saberColor 'saberColor9' in udtrooper",
        @"WARNING: unknown keyword 'red' while parsing 'udtrooper'",
        @"WARNING: unknown keyword 'frobnicate' while parsing 'udtrooper'",
    ]));
}

- (void)testAnNPCWithoutItsEndIsAnError {
    UDExtFile *file = [self read:@"udtrooper\n{\nhealth 10\n" kind:UDExtKindNPC game:UDExtGameMultiplayer];
    XCTAssertFalse(file.blocks.firstObject.isValid);
    XCTAssertEqualObjects([self messagesOf:file].lastObject, @"ERROR: unexpected EOF while parsing 'udtrooper'");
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
        @"WARNING: bad Firetime in external weapon data '20000'",
        @"WARNING: bad missilelightcolor in external weapon data '2.000000'",
        @"WARNING: FuncName 'ud_func' in external WEAPONS.DAT does not exist",
        @"WARNING: bad parameter in external weapon data 'sparkle'",
        @"WARNING: bad parameter in external weapon data '3'",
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
        @"WARNING: bad itemname in external item data 'ITM_UD_PICKUP'",
        @"WARNING: bad Count in external item data '5000'",
        @"WARNING: bad parameter in external item data 'glow'",
        @"WARNING: bad parameter in external item data ''",
    ]));
    XCTAssertFalse(file.blocks.lastObject.isValid);
}

@end
