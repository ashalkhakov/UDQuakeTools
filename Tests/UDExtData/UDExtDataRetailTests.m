/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtDataRetailTests.m — Jedi Academy's own ext_data (at $UD_JKA_PATH,
 * read in place; nothing checked without it): each file read as each game
 * reads it, and what the game says of it.
 */

#import <XCTest/XCTest.h>
#import "UDExtFile.h"
#import "UDSiegeFile.h"
#import "UDGameWorkspace.h"
#import "idFileSystem.h"

@interface UDExtDataRetailTests : XCTestCase
@end

@implementation UDExtDataRetailTests

- (NSData *)read:(NSString *)path in:(UDGameWorkspace *)workspace {
    void *buffer = NULL;
    int length = [workspace.fileSystem readFile:path buffer:&buffer timestamp:NULL error:NULL];
    if (length < 0 || buffer == NULL) return nil;
    NSData *data = [NSData dataWithBytes:buffer length:(NSUInteger)length];
    [workspace.fileSystem freeFile:buffer error:NULL];
    return data;
}

- (nullable UDGameWorkspace *)workspace {
    NSString *install = NSProcessInfo.processInfo.environment[@"UD_JKA_PATH"]
        ?: [@"/Volumes/ExtraSSD/games" stringByAppendingPathComponent:@"Jedi Academy"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:[install stringByAppendingPathComponent:@"base"]]) {
        NSLog(@"no Jedi Academy install at %@ (set UD_JKA_PATH); not checked", install);
        return nil;
    }
    NSString *save = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    UDGameWorkspace *workspace = [[UDGameWorkspace alloc] initWithDictionary:@{
        @"game": @"jka", @"gamedir": @"base", @"fs_basepath": install, @"fs_savepath": save,
        @"fs_cdpath": @"", @"fs_game": @"", @"fs_caseSensitiveOS": @NO
    } rootDirectory:install];
    NSError *error = nil;
    XCTAssertTrue([workspace startup:&error], @"%@", error);
    return workspace;
}

/// Each of the files under @a folder with @a extension, read in both games:
/// how many, and their problems (path: line: message), each game's.
- (NSUInteger)read:(NSString *)folder extension:(NSString *)extension in:(UDGameWorkspace *)workspace
          problems:(NSMutableArray<NSString *> *)problems blocks:(NSUInteger *)blocks {
    NSUInteger files = 0;
    for (NSString *path in [workspace.fileSystem filesUnder:@[folder] extensions:@[extension]]) {
        UDExtKind kind = [UDExtFile kindOfPath:path];
        if (kind == UDExtKindNone) continue;
        NSData *text = [self read:path in:workspace];
        if (text == nil) continue;
        files++;
        for (NSNumber *game in @[@(UDExtGameSinglePlayer), @(UDExtGameMultiplayer)]) {
            UDExtFile *file = [UDExtFile fileOfText:text kind:kind game:game.unsignedIntegerValue name:path];
            if (game.unsignedIntegerValue == UDExtGameMultiplayer) *blocks += file.blocks.count;
            for (UDConfigProblem *problem in file.problems) {
                [problems addObject:[NSString stringWithFormat:@"%@ (%@):%d: %@", path,
                                     game.unsignedIntegerValue == UDExtGameMultiplayer ? @"MP" : @"SP",
                                     [problem lineIn:text], problem.message]];
            }
        }
    }
    return files;
}

- (void)testTheGamesSabersRead {
    UDGameWorkspace *workspace = [self workspace];
    if (workspace == nil) return;
    NSMutableArray<NSString *> *problems = [NSMutableArray array];
    NSUInteger blocks = 0;
    NSUInteger sabers = [self read:@"ext_data/sabers" extension:@".sab" in:workspace problems:problems blocks:&blocks];
    for (NSString *problem in problems) NSLog(@"  %@", problem);
    NSLog(@"Jedi Academy: %lu saber files, %lu sabers, %lu problems", (unsigned long)sabers, (unsigned long)blocks,
          (unsigned long)problems.count);
    XCTAssertGreaterThan(sabers, 10u);
    XCTAssertGreaterThan(blocks, 25u);
    [workspace shutdown];
}

- (void)testTheGamesVehiclesRead {
    UDGameWorkspace *workspace = [self workspace];
    if (workspace == nil) return;
    NSMutableArray<NSString *> *problems = [NSMutableArray array];
    NSUInteger blocks = 0;
    NSUInteger vehicles = [self read:@"ext_data/vehicles" extension:@".veh" in:workspace problems:problems blocks:&blocks];
    NSUInteger weapons = [self read:@"ext_data/vehicles/weapons" extension:@".vwp" in:workspace problems:problems blocks:&blocks];
    for (NSString *problem in problems) NSLog(@"  %@", problem);
    NSLog(@"Jedi Academy: %lu vehicles, %lu vehicle weapons, %lu blocks, %lu problems",
          (unsigned long)vehicles, (unsigned long)weapons, (unsigned long)blocks, (unsigned long)problems.count);
    // what the games say of their own: keys mistyped (soundShift), or the other
    // game's (armorLowFX), never a block they cannot read
    for (NSString *problem in problems) {
        XCTAssertTrue([problem containsString:@": unknown vehicle key '"], @"%@", problem);
    }
    XCTAssertGreaterThan(vehicles, 15u);
    XCTAssertGreaterThan(weapons, 10u);
    [workspace shutdown];
}

- (void)testTheGamesNPCsRead {
    UDGameWorkspace *workspace = [self workspace];
    if (workspace == nil) return;
    NSMutableArray<NSString *> *problems = [NSMutableArray array];
    NSUInteger blocks = 0;
    NSUInteger files = [self read:@"ext_data/npcs" extension:@".npc" in:workspace problems:problems blocks:&blocks];
    for (NSString *problem in problems) NSLog(@"  %@", problem);
    NSLog(@"Jedi Academy: %lu NPC files, %lu NPCs, %lu problems", (unsigned long)files, (unsigned long)blocks,
          (unsigned long)problems.count);
    // all the games say of their own: multiplayer's note on xyz scaling
    for (NSString *problem in problems) {
        XCTAssertTrue([problem containsString:@": use scale"] && [problem containsString:@"multiplayer ignores scale"],
                      @"%@", problem);
    }
    XCTAssertGreaterThan(files, 50u);
    XCTAssertGreaterThan(blocks, 100u);
    [workspace shutdown];
}

- (void)testTheGamesWeaponsAndItemsRead {
    UDGameWorkspace *workspace = [self workspace];
    if (workspace == nil) return;
    for (NSString *path in @[@"ext_data/weapons.dat", @"ext_data/items.dat"]) {
        NSData *text = [self read:path in:workspace];
        XCTAssertNotNil(text, @"%@", path);
        UDExtFile *file = [UDExtFile fileOfText:text kind:[UDExtFile kindOfPath:path] game:UDExtGameSinglePlayer name:path];
        for (UDConfigProblem *problem in file.problems) NSLog(@"  %@:%d: %@", path, [problem lineIn:text], problem.message);
        NSLog(@"Jedi Academy: %@, %lu blocks, %lu problems", path, (unsigned long)file.blocks.count,
              (unsigned long)file.problems.count);
        XCTAssertGreaterThan(file.blocks.count, 20u, @"%@", path);
    }
    [workspace shutdown];
}

/// The keys the game does not ask for in @a group's, and its groups'.
- (void)note:(UDSiegeGroup *)group in:(NSString *)path unknown:(NSCountedSet<NSString *> *)unknown {
    for (UDSiegePair *pair in group.pairs) {
        if (pair.key == nil) [unknown addObject:[NSString stringWithFormat:@"%@ in %@ (%ld)", pair.keyToken.text,
                                                 group.name.length ? group.name : path.pathExtension, (long)group.role]];
    }
    for (UDSiegeGroup *inner in group.groups) [self note:inner in:path unknown:unknown];
}

- (void)testTheGamesSiegeFilesRead {
    UDGameWorkspace *workspace = [self workspace];
    if (workspace == nil) return;
    NSUInteger files = 0, groups = 0, unread = 0;
    NSCountedSet<NSString *> *unknown = [NSCountedSet set];
    NSMutableArray<NSString *> *problems = [NSMutableArray array];
    NSArray *places = @[@[@"ext_data/Siege/Classes", @".scl"], @[@"ext_data/Siege/Teams", @".team"], @[@"maps", @".siege"]];
    for (NSArray<NSString *> *place in places) {
        for (NSString *path in [workspace.fileSystem filesUnder:@[place[0]] extensions:@[place[1]]]) {
            UDSiegeKind kind = [UDSiegeFile kindOfPath:path];
            XCTAssertNotEqual(kind, UDSiegeKindNone, @"%@", path);
            NSData *text = [self read:path in:workspace];
            if (text == nil) continue;
            UDSiegeFile *file = [UDSiegeFile fileOfText:text kind:kind name:path];
            files++;
            groups += file.file.groups.count;
            [self note:file.file in:path unknown:unknown];
            if (kind == UDSiegeKindMap) {
                NSUInteger teams = 0;
                for (UDSiegeGroup *group in file.file.groups) {
                    if (group.role != UDSiegeRoleMapTeam) continue;
                    teams++;
                    XCTAssertNotNil([group groupNamed:@"Objective1"], @"%@ %@", path, group.name);
                    XCTAssertEqual([group groupNamed:@"Objective1"].role, UDSiegeRoleObjective);
                }
                XCTAssertEqual(teams, 2u, @"%@", path);
            }
            if (!file.isRead) unread++;
            for (UDConfigProblem *problem in file.problems) {
                [problems addObject:[NSString stringWithFormat:@"%@:%d: %@", path, [problem lineIn:text], problem.message]];
            }
        }
    }
    for (NSString *problem in problems) NSLog(@"  %@", problem);
    for (NSString *key in unknown) NSLog(@"  not asked for: %@ (%lu)", key, (unsigned long)[unknown countForObject:key]);
    NSLog(@"Jedi Academy: %lu siege files, %lu groups, %lu not read, %lu problems", (unsigned long)files,
          (unsigned long)groups, (unsigned long)unread, (unsigned long)problems.count);
    // all the game's own read, and nothing said of them
    XCTAssertGreaterThan(files, 30u);
    XCTAssertEqual(unread, 0u);
    // the keys the game does not ask for: forcealignment, TeamColorOn,
    // TeamColorOff; and mercassault.scl's stray quote, a line of its own
    for (NSString *key in unknown) {
        XCTAssertTrue([key hasPrefix:@"forcealignment "] || [key hasPrefix:@"TeamColorO"] || [key hasPrefix:@"\" "],
                      @"%@", key);
    }
    XCTAssertEqual(problems.count, 0u);
    [workspace shutdown];
}

@end
