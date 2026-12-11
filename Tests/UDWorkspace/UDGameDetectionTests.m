/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDGameDetectionTests.m — Unit tests for UDGame and UDGameDetectionService.
 */

#import <XCTest/XCTest.h>
#import "UDGame.h"
#import "UDGameProfile.h"
#import "UDGameDetectionService.h"
#import "UDArchiveEntry.h"

@interface UDGameDetectionTests : XCTestCase
@end

@implementation UDGameDetectionTests

- (void)testGameDetection {
    UDGameDetectionService *service = [[UDGameDetectionService alloc] init];

    // Test 1: Auto detect by parent directory (Quake 1)
    NSURL *url1 = [NSURL fileURLWithPath:@"/games/quake/id1/pak0.pak"];
    UDGame *game1 = [service detectGameForURL:url1 entries:@[] codecIdentifier:nil];
    XCTAssertEqual(game1.type, UDGameTypeQuake1, @"Should detect Quake 1 for id1 parent folder");

    // Test 2: Auto detect by parent directory (Doom 3)
    NSURL *url2 = [NSURL fileURLWithPath:@"/games/doom3/base/game00.pk4"];
    UDGame *game2 = [service detectGameForURL:url2 entries:@[] codecIdentifier:nil];
    XCTAssertEqual(game2.type, UDGameTypeDoom3, @"Should detect Doom 3 for base parent folder");

    // Test 3: Auto detect by extension (.pk3 -> Quake 3)
    NSURL *url3 = [NSURL fileURLWithPath:@"/temp/somefile.pk3"];
    UDGame *game3 = [service detectGameForURL:url3 entries:@[] codecIdentifier:nil];
    XCTAssertEqual(game3.type, UDGameTypeQuake3, @"Should detect Quake 3 for pk3 extension");

    // Test 4: Auto detect by extension (.pk4 -> Doom 3)
    NSURL *url4 = [NSURL fileURLWithPath:@"/temp/somefile.pk4"];
    UDGame *game4 = [service detectGameForURL:url4 entries:@[] codecIdentifier:nil];
    XCTAssertEqual(game4.type, UDGameTypeDoom3, @"Should detect Doom 3 for pk4 extension");

    // Test 5: Auto detect by entries (.wal file inside -> Quake 2)
    UDArchiveEntry *entryQ2 = [[UDArchiveEntry alloc] initWithPath:@"textures/wall.wal" size:100 contentType:@"image/x-wal" modifiedAt:[NSDate date] source:nil];
    UDGame *game5 = [service detectGameForURL:nil entries:@[entryQ2] codecIdentifier:nil];
    XCTAssertEqual(game5.type, UDGameTypeQuake2, @"Should detect Quake 2 for wal files");

    // Test 6: Auto detect by entries (.mtr file inside -> Doom 3)
    UDArchiveEntry *entryD3 = [[UDArchiveEntry alloc] initWithPath:@"materials/base.mtr" size:100 contentType:@"text/plain" modifiedAt:[NSDate date] source:nil];
    UDGame *game6 = [service detectGameForURL:nil entries:@[entryD3] codecIdentifier:nil];
    XCTAssertEqual(game6.type, UDGameTypeDoom3, @"Should detect Doom 3 for materials/mtr files");

    // Test 7: Auto detect by codec (com.udquake.daikatana-pak -> Daikatana)
    UDGame *game7 = [service detectGameForURL:nil entries:@[] codecIdentifier:@"com.udquake.daikatana-pak"];
    XCTAssertEqual(game7.type, UDGameTypeDaikatana, @"Should detect Daikatana for com.udquake.daikatana-pak codec");
}

- (void)testIdTech3Games {
    UDGameDetectionService *service = [[UDGameDetectionService alloc] init];
    NSDictionary<NSString *, NSNumber *> *paks = @{
        @"/games/quake3/baseq3/pak0.pk3": @(UDGameTypeQuake3),
        @"/games/quake3/missionpack/pak0.pk3": @(UDGameTypeQuake3),
        @"/games/rtcw/main/mp_pak0.pk3": @(UDGameTypeRTCW),
        @"/temp/sp_pak1.pk3": @(UDGameTypeRTCW),
        @"/games/jka/base/assets0.pk3": @(UDGameTypeJediAcademy),
        @"/temp/assets1.pk3": @(UDGameTypeJediAcademy),
        @"/games/doom3/base/pak000.pk4": @(UDGameTypeDoom3),
    };
    for (NSString *path in paks) {
        UDGame *game = [service detectGameForURL:[NSURL fileURLWithPath:path] entries:@[] codecIdentifier:nil];
        XCTAssertEqual(game.type, paks[path].integerValue, @"%@", path);
    }
}

- (void)testTheGamesFactsAreTheirProfiles {
    XCTAssertEqualObjects([UDGame gameWithType:UDGameTypeRTCW].displayName,
                          [UDGameProfile builtInProfileWithIdentifier:@"rtcw"].displayName);
    XCTAssertEqualObjects([UDGame gameWithType:UDGameTypeUnknown].displayName, @"Auto Detect");
    XCTAssertEqual([UDGame gameWithIdentifier:@"jka"].type, UDGameTypeJediAcademy);
    XCTAssertEqual([UDGame gameWithDisplayName:@"Quake 2"].type, UDGameTypeQuake2);
    UDGameProfile *quake2 = [UDGameProfile builtInProfileWithIdentifier:@"quake2"];
    XCTAssertTrue([quake2 hasGameFolderNamed:@"XATRIX"], @"a mission pack's folder, case ignored");
    XCTAssertTrue([quake2 marksPath:@"textures/e1u1/wall.wal"]);
    XCTAssertFalse([[UDGameProfile builtInProfileWithIdentifier:@"doom3"] marksPath:@"maps/escape1.script"],
                   @"Doom 3's scripts are under script/");
    XCTAssertTrue([[UDGameProfile builtInProfileWithIdentifier:@"rtcw"] namesPak:@"MP_PAK0.pk3"]);
}

- (UDArchiveEntry *)entryAt:(NSString *)path {
    return [[UDArchiveEntry alloc] initWithPath:path size:1 contentType:@"text/plain" modifiedAt:[NSDate date] source:nil];
}

- (void)testAPaksFilesAreTheGameWhoseProfileHasThem {
    UDGameDetectionService *service = [[UDGameDetectionService alloc] init];
    NSURL *pak = [NSURL fileURLWithPath:@"/temp/mod.pak"];
    NSArray *mapScripts = @[ [self entryAt:@"maps/escape1.script"], [self entryAt:@"maps/escape1.ai"] ];
    XCTAssertEqual([service detectGameForURL:pak entries:mapScripts codecIdentifier:nil].type, UDGameTypeRTCW,
                   @"a map's scripts are RTCW's, not Doom 3's");
    XCTAssertEqual([service detectGameForURL:pak entries:@[ [self entryAt:@"script/doom_main.script"] ] codecIdentifier:nil].type,
                   UDGameTypeDoom3);
    XCTAssertEqual([service detectGameForURL:pak entries:@[ [self entryAt:@"strange/thing.script"] ] codecIdentifier:nil].type,
                   UDGameTypeQuake1, @"a .script no profile's folder has tells nothing");
    XCTAssertEqual([service detectGameForURL:pak entries:@[ [self entryAt:@"pics/conback.pcx"] ] codecIdentifier:nil].type,
                   UDGameTypeQuake2);
    XCTAssertEqual([service detectGameForURL:[NSURL fileURLWithPath:@"/games/q2/rogue/pak0.pak"] entries:@[] codecIdentifier:nil].type,
                   UDGameTypeQuake2, @"a mission pack's folder");
    XCTAssertEqual([service detectGameForURL:[NSURL fileURLWithPath:@"/games/d3/d3xp/pak000.pk4"] entries:@[] codecIdentifier:nil].type,
                   UDGameTypeDoom3);
}

@end

