/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDSiegeFileTests.m — the siege files as Jedi Academy's multiplayer finds
 * what is in them: groups and pairs as its scans pass over them, what its
 * lookups say. The files are written here.
 */

#import <XCTest/XCTest.h>
#import "UDSiegeFile.h"

@interface UDSiegeFileTests : XCTestCase
@end

@implementation UDSiegeFileTests

- (UDSiegeFile *)read:(NSString *)text kind:(UDSiegeKind)kind {
    return [UDSiegeFile fileOfText:[text dataUsingEncoding:NSISOLatin1StringEncoding] kind:kind name:@"test"];
}

- (NSArray<NSString *> *)messagesOf:(UDSiegeFile *)file {
    return [file.problems valueForKey:@"message"];
}

- (void)testTheKindIsWhereTheGameLooks {
    XCTAssertEqual([UDSiegeFile kindOfPath:@"ext_data/Siege/Classes/ud_scout.scl"], UDSiegeKindClass);
    XCTAssertEqual([UDSiegeFile kindOfPath:@"ext_data/Siege/Teams/ud_rebels.team"], UDSiegeKindTeam);
    XCTAssertEqual([UDSiegeFile kindOfPath:@"maps/ud_outpost.siege"], UDSiegeKindMap);
    XCTAssertEqual([UDSiegeFile kindOfPath:@"maps/mp/ud_outpost.siege"], UDSiegeKindMap);
    XCTAssertEqual([UDSiegeFile kindOfPath:@"ext_data/ud_outpost.siege"], UDSiegeKindNone);
}

- (void)testAClassIsFoundAsTheGameAsksForIt {
    NSString *text =
        @"description \"A scout of ours\"\n"
        @"ClassInfo\n"
        @"{\n"
        @"\tname\t\t\"UD Scout\"\n"
        @"\tweapons\t\tWP_BLASTER|WP_THERMAL\n"
        @"\tforcepowers\tFP_LEVITATION,2|FP_SPEED,1\n"
        @"\tholdables\tHI_BINOCULARS\n"
        @"\tspeed\t1.2 // quick\n"
        @"\tsparkle\t3\n"
        @"\tuishader\tmodels/players/ud/icon_scout\n"
        @"}\n";
    UDSiegeFile *file = [self read:text kind:UDSiegeKindClass];
    XCTAssertTrue(file.isRead);
    XCTAssertEqualObjects([file.file pairNamed:@"description"].value, @"A scout of ours");
    XCTAssertEqualObjects([file.file pairNamed:@"description"].valueToken.text, @"\"A scout of ours\"");
    UDSiegeGroup *info = [file.file groupNamed:@"ClassInfo"];
    XCTAssertEqual(info.role, UDSiegeRoleClassInfo);
    XCTAssertEqualObjects(info.openToken.text, @"{");
    XCTAssertEqualObjects(info.closeToken.text, @"}");
    XCTAssertEqualObjects([info.pairs valueForKeyPath:@"keyToken.text"],
                          (@[@"name", @"weapons", @"forcepowers", @"holdables", @"speed", @"sparkle", @"uishader"]));
    XCTAssertEqualObjects([info pairNamed:@"name"].value, @"UD Scout");
    XCTAssertEqualObjects([info pairNamed:@"speed"].value, @"1.2");
    XCTAssertEqual([info pairNamed:@"weapons"].key.valueKind, UDExtValueNameList);
    XCTAssertTrue([[info pairNamed:@"weapons"].key.names containsObject:@"WP_THERMAL"]);
    XCTAssertEqual([info pairNamed:@"forcepowers"].key.valueKind, UDExtValueForcePowerLevels);
    XCTAssertTrue([[info pairNamed:@"holdables"].key.names containsObject:@"HI_BINOCULARS"]);
    XCTAssertNil([info pairNamed:@"sparkle"].key, @"not one the game asks for");
    // the game says nothing of what it does not ask for; a class without a
    // class_shader is said
    XCTAssertEqualObjects([self messagesOf:file], (@[@"siege class 'UD Scout' has no class_shader"]));
}

- (void)testAValueOnTheNextLineIsTheKeys {
    UDSiegeFile *file = [self read:@"description\t\r\n\"Our scout,\r\nquick\"\r\nClassInfo\r\n{\r\n}\r\n" kind:UDSiegeKindClass];
    XCTAssertEqualObjects([file.file.pairs valueForKeyPath:@"keyToken.text"], (@[@"description"]));
    XCTAssertEqualObjects([file.file pairNamed:@"description"].value, @"Our scout,\r\nquick");
}

- (void)testAClassWithoutWhatTheGameNeedsStopsIt {
    UDSiegeFile *file = [self read:@"ClassInfo\n{\n\tname\tud\n}\n" kind:UDSiegeKindClass];
    XCTAssertEqualObjects([self messagesOf:file], (@[@"a siege class needs weapons"]));
    XCTAssertTrue(file.problems.firstObject.isError);
}

- (void)testAValueTheFileEndsInStopsTheGame {
    // no line's end after the last value: the scan for it runs off the end
    UDSiegeFile *file = [self read:@"name ud\nClasses\n{\nclass1 \"UD Scout" kind:UDSiegeKindTeam];
    XCTAssertEqualObjects([self messagesOf:file],
                          (@[@"group 'Classes' has no closing '}'"]));
    file = [self read:@"name ud\nClasses\n{\nclass1 \"UD Scout\"\n}\nFriendlyShader x\n" kind:UDSiegeKindTeam];
    XCTAssertEqualObjects([self messagesOf:file], (@[]));
    XCTAssertEqual([[file.file groupNamed:@"Classes"] pairNamed:@"class1"].key.valueKind, UDExtValueSiegeClass);
    file = [self read:@"Classes\n{\nclass1 ud\n}\nname ud" kind:UDSiegeKindTeam];
    XCTAssertEqualObjects([self messagesOf:file],
                          (@[@"the value of 'name' runs to the end of the file: end its line"]));
}

- (void)testAMapsTeamsAndObjectives {
    NSString *text =
        @"missionname \"UD Outpost\"\n"
        @"Teams\n"
        @"{\n"
        @"\tteam1\tAttack\n"
        @"\tteam2\tDefend\n"
        @"}\n"
        @"Attack\n"
        @"{\n"
        @"\tUseTeam\tud_rebels\n"
        @"\tTimed\t300\n"
        @"\tObjective1\n"
        @"\t{\n"
        @"\t\tgoalname\t\"Open the gate\"\n"
        @"\t\tfinal\t0\n"
        @"\t}\n"
        @"}\n"
        @"Defend\n"
        @"{\n"
        @"\tUseTeam\tud_imperials\n"
        @"\tTimed\t300\n"
        @"}\n";
    UDSiegeFile *file = [self read:text kind:UDSiegeKindMap];
    XCTAssertEqual([file.file groupNamed:@"Teams"].role, UDSiegeRoleMapTeams);
    UDSiegeGroup *attack = [file.file groupNamed:@"Attack"];
    XCTAssertEqual(attack.role, UDSiegeRoleMapTeam);
    XCTAssertEqual([attack pairNamed:@"UseTeam"].key.valueKind, UDExtValueSiegeTeam);
    UDSiegeGroup *objective = [attack groupNamed:@"Objective1"];
    XCTAssertEqual(objective.role, UDSiegeRoleObjective);
    XCTAssertEqualObjects([objective pairNamed:@"goalname"].value, @"Open the gate");
    XCTAssertNotNil([objective pairNamed:@"final"].key);
    // the second team is read first: the first's Timed is the one said
    XCTAssertEqualObjects([self messagesOf:file], (@[@"only one team may be Timed: 'Defend' already is"]));
    XCTAssertEqual([file.problems.firstObject lineIn:file.text], 7);
}

- (void)testAMapWithoutTeamsStopsTheGame {
    UDSiegeFile *file = [self read:@"missionname ud\n" kind:UDSiegeKindMap];
    XCTAssertEqualObjects([self messagesOf:file], (@[@"a siege map needs a Teams group"]));
}

- (void)testATooLongClassIsNotRead {
    NSMutableString *text = [NSMutableString stringWithString:@"ClassInfo\n{\n"];
    while (text.length < 4100) [text appendString:@"// a long comment of ours, to make the class long\n"];
    [text appendString:@"}\n"];
    UDSiegeFile *file = [self read:text kind:UDSiegeKindClass];
    XCTAssertFalse(file.isRead);
    XCTAssertEqual(file.problems.count, 0u);
}

- (void)testWhatATeamNeeds {
    UDSiegeFile *file = [self read:@"FriendlyShader x\nClasses\n{\nclass1 ud\n}\n" kind:UDSiegeKindTeam];
    XCTAssertEqualObjects([self messagesOf:file], (@[@"a siege team needs a name"]));
    XCTAssertEqual(file.problems.firstObject.location, 0u);
    file = [self read:@"name ud\nClasses\n{\n}\n" kind:UDSiegeKindTeam];
    XCTAssertEqualObjects([self messagesOf:file], (@[@"a siege team needs a class: class1 in its Classes group"]));
}

- (void)testTheFirstScanFailureStopsTheGame {
    // a comment straight after the key: the game stops, and asks nothing more
    UDSiegeFile *file = [self read:@"name// ud\n" kind:UDSiegeKindTeam];
    XCTAssertEqualObjects([self messagesOf:file], (@[@"a comment where a value should be (looking for 'name')"]));
    XCTAssertEqual(file.problems.firstObject.location, 4u);
    file = [self read:@"name \"ud\n" kind:UDSiegeKindTeam];
    XCTAssertEqualObjects([self messagesOf:file], (@[@"the value of 'name' has no closing quote"]));
    XCTAssertEqual(file.problems.firstObject.location, 5u);
    file = [self read:@"name \t\n" kind:UDSiegeKindTeam];
    XCTAssertEqualObjects([self messagesOf:file], (@[@"the file ends before the value of 'name'"]));
}

- (void)testAClassWithoutNameOrPicture {
    UDSiegeFile *file = [self read:@"ClassInfo\n{\n\tweapons\tWP_BLASTER\n}\n" kind:UDSiegeKindClass];
    XCTAssertEqualObjects([self messagesOf:file], (@[@"a siege class needs a name"]));
    XCTAssertEqual(file.problems.firstObject.location, 11u, @"the class text's start");
    file = [self read:@"ClassInfo\n{\n\tname\tud\n\tweapons\tWP_BLASTER\n}\n" kind:UDSiegeKindClass];
    XCTAssertEqualObjects([self messagesOf:file], (@[@"a siege class needs a uishader"]));
}

@end
