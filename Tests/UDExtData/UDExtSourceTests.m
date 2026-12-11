/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtSourceTests.m — an ext_data or siege file as the games that read it
 * read it: their problems as one list, and what is at a place in it. The
 * files are written here.
 */

#import <XCTest/XCTest.h>
#import "UDExtSource.h"

@interface UDExtSourceTests : XCTestCase <UDExtBlocks>
@end

@implementation UDExtSourceTests

static NSString *const UDTestNPC =
    @"ud_guard\n"
    @"{\n"
    @"\tplayerModel\tud_guard\n"
    @"\tsaber\tud_staff\n"
    @"\thealth\t-5\n"
    @"\tscaleX\t110 // tall\n"
    @"\t\n"
    @"}\n";

- (UDExtSource *)source:(NSString *)text path:(NSString *)path {
    return [UDExtSource sourceOfText:[text dataUsingEncoding:NSISOLatin1StringEncoding] path:path];
}

/// The byte where @a marker is in @a text, plus @a offset.
- (NSUInteger)at:(NSString *)marker in:(NSString *)text offset:(NSInteger)offset {
    NSRange found = [text rangeOfString:marker];
    XCTAssertNotEqual(found.location, NSNotFound, @"%@", marker);
    return (NSUInteger)((NSInteger)found.location + offset);
}

- (void)testOnlyTheGamesFilesAreSources {
    XCTAssertTrue([UDExtSource isSourcePath:@"ext_data/npcs/ud.npc"]);
    XCTAssertTrue([UDExtSource isSourcePath:@"ext_data/weapons.dat"]);
    XCTAssertTrue([UDExtSource isSourcePath:@"ext_data/Siege/Teams/ud.team"]);
    XCTAssertFalse([UDExtSource isSourcePath:@"ext_data/ud.dat"]);
    XCTAssertNil([self source:@"" path:@"scripts/ud.cfg"]);
}

- (void)testBothGamesProblemsAreOneList {
    UDExtSource *source = [self source:UDTestNPC path:@"ext_data/npcs/ud.npc"];
    XCTAssertEqual(source.games, UDExtGameBoth);
    XCTAssertNotNil(source.singlePlayer);
    XCTAssertNotNil(source.multiplayer);
    NSArray<NSString *> *messages = [source.problems valueForKey:@"message"];
    // only multiplayer says it of xyz scaling; both of the health, as one
    XCTAssertTrue([messages containsObject:@"Multiplayer: multiplayer ignores scaleX: use scale"], @"%@", messages);
    NSUInteger health = 0;
    for (NSString *message in messages) {
        if ([message containsString:@"health is -5"]) health++;
    }
    XCTAssertGreaterThan(health, 0u, @"%@", messages);
    XCTAssertTrue([messages containsObject:@"health is -5, but must be 0 or more"], @"%@", messages);
    XCTAssertEqualObjects(source.blockNames, @[ @"ud_guard" ]);
    XCTAssertEqual([source rangeOfBlockNamed:@"UD_GUARD"].location, 0u);
}

- (void)testASinglePlayerKindsProblemsAreNotMarked {
    NSString *text = @"{\n\tweapontype\tWP_SABER\n\tud_nothing\t1\n}\n";
    UDExtSource *source = [self source:text path:@"ext_data/weapons.dat"];
    XCTAssertEqual(source.games, UDExtGameSinglePlayer);
    XCTAssertNil(source.multiplayer);
    // the game reads on after a bad key: its value is a bad key too
    XCTAssertEqual(source.problems.count, 2u, @"%@", source.problems);
    XCTAssertFalse([source.problems[0].message hasPrefix:@"Single player: "], @"%@", source.problems);
    XCTAssertEqualObjects(source.blockNames, @[ @"WP_SABER" ]);
}

- (void)testThePlacesOfAnNPC {
    NSString *text = UDTestNPC;
    UDExtSource *source = [self source:text path:@"ext_data/npcs/ud.npc"];

    UDExtPlace *place = [source placeAt:2];
    XCTAssertEqual(place.kind, UDExtPlaceBlockName);
    XCTAssertEqualObjects(place.text, @"ud_guard");

    place = [source placeAt:[self at:@"saber\t" in:text offset:2]];
    XCTAssertEqual(place.kind, UDExtPlaceKey);
    XCTAssertEqualObjects(place.text, @"saber");
    XCTAssertEqualObjects(place.key.name, @"saber");
    XCTAssertEqualObjects(place.blockName, @"ud_guard");
    XCTAssertTrue([[place.keys valueForKey:@"name"] containsObject:@"playerTeam"]);

    place = [source placeAt:[self at:@"ud_staff" in:text offset:3]];
    XCTAssertEqual(place.kind, UDExtPlaceValue);
    XCTAssertEqualObjects(place.key.name, @"saber");
    XCTAssertEqual(place.valueKind, UDExtValueSaber);
    XCTAssertEqualObjects(place.text, @"ud_staff");
    XCTAssertEqual(place.range.location, [self at:@"ud_staff" in:text offset:0]);

    // after a key, on its line, where its value is to be written
    place = [source placeAt:[self at:@"saber\t" in:text offset:6]];
    XCTAssertEqual(place.kind, UDExtPlaceValue);
    XCTAssertEqualObjects(place.key.name, @"saber");

    // a blank line in the block: a key is written there
    place = [source placeAt:[self at:@"\t\n}" in:text offset:1]];
    XCTAssertEqual(place.kind, UDExtPlaceKey);
    XCTAssertEqualObjects(place.text, @"");
    XCTAssertNil(place.key);

    place = [source placeAt:[self at:@"tall" in:text offset:1]];
    XCTAssertEqual(place.kind, UDExtPlaceComment);
    place = [source placeAt:text.length];
    XCTAssertEqual(place.kind, UDExtPlaceNone);
}

- (void)testThePlacesOfASiegeFile {
    NSString *text =
        @"ClassInfo\n"
        @"{\n"
        @"\tname\t\"UD Scout\"\n"
        @"\tsaber1\tud_staff\n"
        @"\t\n"
        @"}\n";
    UDExtSource *source = [self source:text path:@"ext_data/Siege/Classes/ud_scout.scl"];
    XCTAssertEqual(source.siegeKind, UDSiegeKindClass);
    XCTAssertEqualObjects(source.blockNames, @[ @"UD Scout" ]);
    XCTAssertEqual([source rangeOfBlockNamed:@"ud scout"].location, [self at:@"\"UD Scout\"" in:text offset:0]);

    UDExtPlace *place = [source placeAt:3];
    XCTAssertEqual(place.kind, UDExtPlaceBlockName);
    XCTAssertEqualObjects(place.text, @"ClassInfo");

    place = [source placeAt:[self at:@"ud_staff" in:text offset:1]];
    XCTAssertEqual(place.kind, UDExtPlaceValue);
    XCTAssertEqual(place.valueKind, UDExtValueSaber);
    XCTAssertEqualObjects(place.blockName, @"ClassInfo");

    place = [source placeAt:[self at:@"Scout\"" in:text offset:0]];
    XCTAssertEqual(place.kind, UDExtPlaceValue);
    XCTAssertEqualObjects(place.text, @"UD Scout");

    place = [source placeAt:[self at:@"\t\n}" in:text offset:1]];
    XCTAssertEqual(place.kind, UDExtPlaceKey);
    XCTAssertTrue([[place.keys valueForKey:@"name"] containsObject:@"weapons"]);
}

/// UDExtBlocks: the other files hold ud_laser (a vehicle weapon) and
/// "UD Scout" (a siege class).
- (BOOL)hasBlockNamed:(NSString *)name namedBy:(UDExtValueKind)valueKind {
    if (valueKind == UDExtValueVehicleWeapon) return [name caseInsensitiveCompare:@"ud_laser"] == NSOrderedSame;
    if (valueKind == UDExtValueSiegeClass) return [name caseInsensitiveCompare:@"ud scout"] == NSOrderedSame;
    return NO;
}

- (void)testWhatAVehicleAndATeamNameIsLookedFor {
    NSString *vehicle = @"ud_speeder\n{\n\tname\tud_speeder\n\tweap1\tud_laser\n\tweap2\tud_nothing\n}\n";
    UDExtSource *source = [UDExtSource sourceOfText:[vehicle dataUsingEncoding:NSISOLatin1StringEncoding]
                                               path:@"ext_data/vehicles/ud_speeder.veh" blocks:self];
    NSArray<UDConfigProblem *> *problems = [source.problems filteredArrayUsingPredicate:
        [NSPredicate predicateWithFormat:@"message CONTAINS 'vehicle weapon'"]];
    // both games look, and print the same
    XCTAssertEqual(problems.count, 1u, @"%@", source.problems);
    XCTAssertEqualObjects(problems.firstObject.message, @"there is no vehicle weapon named 'ud_nothing' in ext_data/vehicles/weapons");
    XCTAssertTrue(problems.firstObject.isError);
    XCTAssertEqual(problems.firstObject.location, [self at:@"ud_nothing" in:vehicle offset:0]);

    NSString *team = @"name\t\"UD Rebels\"\nClasses\n{\n\tclass1\t\"UD Scout\"\n\tclass2\t\"UD Nobody\"\n}\n";
    source = [UDExtSource sourceOfText:[team dataUsingEncoding:NSISOLatin1StringEncoding]
                                  path:@"ext_data/Siege/Teams/ud_rebels.team" blocks:self];
    XCTAssertEqualObjects([source.problems valueForKey:@"message"], @[ @"there is no siege class named 'UD Nobody' in ext_data/Siege/Classes" ]);
    XCTAssertEqual(source.problems.firstObject.location, [self at:@"\"UD Nobody" in:team offset:0]);
}

- (void)testANewRowsValuesAreOfItsKeysKind {
    UDExtSource *source = [self source:UDTestNPC path:@"ext_data/npcs/ud.npc"];
    UDExtKey *health = [UDExtFile keyNamed:@"health" ofKind:UDExtKindNPC game:UDExtGameSinglePlayer];
    XCTAssertEqualObjects([source defaultValuesOfKey:health], @[ @"0" ], @"a number");
    UDExtKey *rank = [UDExtFile keyNamed:@"rank" ofKind:UDExtKindNPC game:UDExtGameSinglePlayer];
    NSArray<NSString *> *names = [source namesOfPart:0 ofKey:rank];
    XCTAssertTrue(names.count > 0);
    XCTAssertEqualObjects([source defaultValuesOfKey:rank], @[ names.firstObject ], @"its first name");
}

- (void)testWhereTheNamedBlocksAre {
    NSString *folder = nil, *extension = nil;
    XCTAssertTrue([UDExtSource folder:&folder extension:&extension ofBlocksNamedBy:UDExtValueSaber]);
    XCTAssertEqualObjects(folder, @"ext_data/sabers");
    XCTAssertEqualObjects(extension, @".sab");
    XCTAssertTrue([UDExtSource folder:&folder extension:&extension ofBlocksNamedBy:UDExtValueSiegeTeam]);
    XCTAssertEqualObjects(extension, @".team");
    XCTAssertFalse([UDExtSource folder:NULL extension:NULL ofBlocksNamedBy:UDExtValueInt]);
}

- (NSString *)textOf:(UDExtSource *)source {
    return [[NSString alloc] initWithData:source.text encoding:NSISOLatin1StringEncoding];
}

- (void)testAValueEditReadsItsBlockAgainAlone {
    NSString *text = [UDTestNPC stringByAppendingString:@"ud_other\n{\n\thealth\t50\n}\n"];
    UDExtSource *source = [self source:text path:@"ext_data/npcs/ud.npc"];
    XCTAssertEqual(source.sections.count, 2u);
    UDExtBlock *other = source.singlePlayer.blocks[1];
    UDExtBlock *otherMP = source.multiplayer.blocks[1];
    NSUInteger health = [[source.sections[0].rows valueForKeyPath:@"keyToken.text"] indexOfObject:@"health"];

    NSString *problem = nil;
    UDTextEdit *edit = [source setValue:@"80" part:0 ofRow:health inSection:0 problem:&problem];
    XCTAssertNotNil(edit, @"%@", problem);
    XCTAssertTrue([[self textOf:source] containsString:@"\thealth\t80\n"]);
    for (UDConfigProblem *each in source.problems) XCTAssertFalse([each.message containsString:@"health is"], @"%@", each);
    // the other block: as it was read, moved
    XCTAssertEqual(source.singlePlayer.blocks[1], other);
    XCTAssertEqual(source.multiplayer.blocks[1], otherMP);
    XCTAssertEqual(other.nameToken.range.location, [[self textOf:source] rangeOfString:@"ud_other"].location);
    XCTAssertEqualObjects(other.entries[0].valueTokens[0].text, @"50");

    // a name with a blank quoted; a quote refused
    NSUInteger model = [[source.sections[0].rows valueForKeyPath:@"keyToken.text"] indexOfObject:@"playerModel"];
    XCTAssertNotNil([source setValue:@"ud guard" part:0 ofRow:model inSection:0 problem:NULL]);
    XCTAssertTrue([[self textOf:source] containsString:@"\tplayerModel\t\"ud guard\"\n"]);
    XCTAssertNil([source setValue:@"a\"b" part:0 ofRow:model inSection:0 problem:&problem]);
    XCTAssertNotNil(problem);
}

- (void)testARowsValueIsCheckedAndReadAsTheGameReadsIt {
    UDExtSource *source = [self source:UDTestNPC path:@"ext_data/npcs/ud.npc"];
    UDExtSection *section = source.sections[0];
    NSUInteger health = [[section.rows valueForKeyPath:@"keyToken.text"] indexOfObject:@"health"];
    NSString *problem = nil;
    XCTAssertNil([source setValue:@"lots" part:0 ofRow:health inSection:0 problem:&problem], @"health is a whole number");
    XCTAssertNotNil(problem);
    XCTAssertTrue([source takesValuePart:0 ofRow:health inSection:0]);
    XCTAssertFalse([source takesValuePart:1 ofRow:health inSection:0], @"health has one value");
    XCTAssertFalse([source takesValuePart:0 ofRow:section.rows.count inSection:0]);

    NSUInteger model = [[section.rows valueForKeyPath:@"keyToken.text"] indexOfObject:@"playerModel"];
    XCTAssertNotNil([source setValue:@"ud guard" part:0 ofRow:model inSection:0 problem:NULL]);
    UDExtEntry *row = source.sections[0].rows[model];
    XCTAssertEqualObjects([row valueOfPart:0], @"ud guard", @"its quotes off");
    XCTAssertEqualObjects([row valueOfPart:1], @"");

    XCTAssertEqualObjects([source.sections[0] keyNamed:@"HEALTH"].name, @"health");
    XCTAssertNil([source.sections[0] keyNamed:@"wings"]);
    XCTAssertTrue([source.sections[0] hasRowOfKeyNamed:@"Health"]);
    XCTAssertFalse([source.sections[0] hasRowOfKeyNamed:@"rank"]);
}

- (void)testRowsAreAddedTakenOutAndPutBack {
    UDExtSource *source = [self source:UDTestNPC path:@"ext_data/npcs/ud.npc"];
    NSString *before = [self textOf:source];
    NSUInteger rows = source.sections[0].rows.count;
    XCTAssertNotNil([source addRow:@"rank" values:@[ @"captain" ] toSection:0 problem:NULL]);
    XCTAssertEqual(source.sections[0].rows.count, rows + 1);
    XCTAssertEqualObjects(source.sections[0].rows.lastObject.keyToken.text, @"rank");
    XCTAssertEqualObjects(source.sections[0].rows.lastObject.key.name, @"rank");
    XCTAssertTrue([[self textOf:source] containsString:@"\tscaleX\t110 // tall\n\trank\tcaptain\n"], @"%@", [self textOf:source]);

    NSData *withRank = source.text;
    UDTextEdit *removed = [source removeRow:rows ofSection:0];
    XCTAssertNotNil(removed);
    XCTAssertEqualObjects([self textOf:source], before);
    NSString *taken = [[NSString alloc] initWithData:[withRank subdataWithRange:removed.range] encoding:NSISOLatin1StringEncoding];
    XCTAssertNotNil([source replaceText:taken inRange:NSMakeRange(removed.range.location, 0)]);
    XCTAssertEqualObjects(source.text, withRank);
    XCTAssertEqual(source.sections[0].rows.count, rows + 1);

    UDTextEdit *renamed = [source setKey:@"rank" ofRow:0 inSection:0 problem:NULL];
    XCTAssertEqualObjects(source.sections[0].rows[0].keyToken.text, @"rank");
    // its Undo: what it wrote back to what was there
    XCTAssertNotNil([source replaceText:@"playerModel" inRange:NSMakeRange(renamed.range.location, renamed.replacementLength)]);
    XCTAssertEqualObjects(source.text, withRank);
    XCTAssertEqualObjects(source.sections[0].rows[0].key.name, @"playerModel");
}

- (void)testBlocksAreAddedTakenOutAndPutBack {
    UDExtSource *source = [self source:UDTestNPC path:@"ext_data/npcs/ud.npc"];
    NSString *before = [self textOf:source];
    XCTAssertNotNil([source addBlockNamed:@"ud_new" problem:NULL]);
    XCTAssertEqualObjects([source.sections valueForKey:@"name"], (@[ @"ud_guard", @"ud_new" ]));
    XCTAssertEqualObjects([self textOf:source], [before stringByAppendingString:@"ud_new\n{\n}\n"]);
    XCTAssertNotNil([source addRow:@"health" values:@[ @"10" ] toSection:1 problem:NULL]);
    XCTAssertTrue([[self textOf:source] hasSuffix:@"ud_new\n{\n\thealth\t10\n}\n"], @"%@", [self textOf:source]);

    NSData *withNew = source.text;
    UDTextEdit *removed = [source removeBlock:0];
    XCTAssertEqualObjects([source.sections valueForKey:@"name"], @[ @"ud_new" ]);
    NSString *taken = [[NSString alloc] initWithData:[withNew subdataWithRange:removed.range] encoding:NSISOLatin1StringEncoding];
    XCTAssertNotNil([source insertBlockText:taken at:removed.range.location section:0]);
    XCTAssertEqualObjects(source.text, withNew);
    XCTAssertEqualObjects([source.sections valueForKey:@"name"], (@[ @"ud_guard", @"ud_new" ]));
    XCTAssertEqual(source.sections[0].rows.count, 4u);

    UDExtSource *weapons = [self source:@"{\n\tweapontype\tWP_SABER\n}\n" path:@"ext_data/weapons.dat"];
    XCTAssertNotNil([weapons addBlockNamed:@"" problem:NULL]);
    XCTAssertNotNil([weapons addRow:@"weapontype" values:@[ @"WP_BLASTER" ] toSection:1 problem:NULL]);
    XCTAssertEqualObjects([weapons.sections valueForKey:@"name"], (@[ @"WP_SABER", @"WP_BLASTER" ]));
}

- (void)testASiegeFilesSectionsAreItsGroups {
    NSString *text = @"description \"A scout\"\nClassInfo\n{\n\tname\t\"UD Scout\"\n\tweapons\tWP_BLASTER\n}\n";
    UDExtSource *source = [self source:text path:@"ext_data/Siege/Classes/ud_scout.scl"];
    XCTAssertEqualObjects([source.sections valueForKey:@"name"], (@[ @"", @"ClassInfo" ]));
    XCTAssertEqualObjects(source.sections[1].rows[0].valueTokens[0].text, @"\"UD Scout\"");
    XCTAssertTrue([[source.sections[1].keys valueForKey:@"name"] containsObject:@"uishader"]);
    XCTAssertNotNil([source setValue:@"UD Ranger" part:0 ofRow:0 inSection:1 problem:NULL]);
    XCTAssertEqualObjects(source.blockNames, @[ @"UD Ranger" ]);
    XCTAssertNotNil([source addRow:@"uishader" values:@[ @"gfx/ud" ] toSection:1 problem:NULL]);
    NSArray *messages = [source.problems valueForKey:@"message"];
    for (NSString *absent in @[ @"a siege class needs a name", @"a siege class needs weapons", @"a siege class needs a uishader" ]) {
        XCTAssertFalse([messages containsObject:absent], @"%@", messages);
    }
}

@end
