/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenusRetailTests.m — the games' own menus, read in place (nothing
 * checked without an install): Team Arena's ($UD_QUAKE3_PATH, missionpack),
 * Return to Castle Wolfenstein's ($UD_RTCW_PATH), Jedi Academy's
 * ($UD_JKA_PATH). Each dialect's lists loaded as its modules load them:
 * every list's menus there, and what the loading printed.
 */

#import <XCTest/XCTest.h>
#import "UDMenuDisplay.h"
#import "UDMenuPainting.h"
#import "UDMenuJAFont.h"
#import "UDGameWorkspace.h"
#import "idFileSystem.h"

@interface UDMenusRetailTests : XCTestCase
@end

@implementation UDMenusRetailTests

- (nullable UDGameWorkspace *)workspaceOf:(NSDictionary *)settings install:(NSString *)install {
    NSMutableDictionary *all = [settings mutableCopy];
    all[@"fs_basepath"] = install;
    all[@"fs_savepath"] = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    all[@"fs_cdpath"] = @"";
    all[@"fs_caseSensitiveOS"] = @NO;
    if (!all[@"fs_game"]) all[@"fs_game"] = @"";
    UDGameWorkspace *workspace = [[UDGameWorkspace alloc] initWithDictionary:all rootDirectory:install];
    NSError *error = nil;
    XCTAssertTrue([workspace startup:&error], @"%@", error);
    return workspace;
}

/// Each of @a dialect's lists loaded: some menus, and no error printed
/// (the warnings are the games' own, logged).
- (void)check:(UDMenuDialect *)dialect in:(UDGameWorkspace *)workspace {
    for (UDMenuList *list in dialect.menuLists) {
        UDMenuDisplay *display = [[UDMenuDisplay alloc] initWithFileSystem:workspace.fileSystem module:list.module
                                                                   dialect:dialect];
        NSDate *start = [NSDate date];
        [display loadMenus:list.path reset:YES];
        NSTimeInterval took = -start.timeIntervalSinceNow;
        NSUInteger errors = 0, items = 0;
        for (UDMenuProblem *problem in display.problems) {
            if (problem.isError) errors++;
            NSLog(@"  %@: %@:%ld: %@%@", dialect.name, problem.file, (long)problem.line,
                  problem.isError ? @"error: " : @"", problem.message);
        }
        for (UDMenu *menu in display.menus) items += menu.items.count;
        NSLog(@"%@, %@: %lu menus, %lu items, %lu problems (%lu errors) in %.0f ms", dialect.name, list.path,
              (unsigned long)display.menus.count, (unsigned long)items, (unsigned long)display.problems.count,
              (unsigned long)errors, took * 1000);
        XCTAssertGreaterThan(display.menus.count, 0u, @"%@ %@", dialect.name, list.path);
        XCTAssertEqual(errors, 0u, @"%@ %@", dialect.name, list.path);
    }
}

- (void)testTeamArenasMenusLoad {
    NSString *install = NSProcessInfo.processInfo.environment[@"UD_QUAKE3_PATH"] ?: @"/Volumes/ExtraSSD/games/quake-iii-arena";
    if (![[NSFileManager defaultManager] fileExistsAtPath:[install stringByAppendingPathComponent:@"missionpack"]]) {
        NSLog(@"no Team Arena install at %@ (set UD_QUAKE3_PATH); not checked", install);
        return;
    }
    UDGameWorkspace *workspace = [self workspaceOf:@{ @"game": @"quake3", @"gamedir": @"baseq3", @"fs_game": @"missionpack" }
                                           install:install];
    [self check:[UDMenuDialect teamArena] in:workspace];
    [workspace shutdown];
}

- (void)testWolfensteinsMenusLoad {
    NSString *install = NSProcessInfo.processInfo.environment[@"UD_RTCW_PATH"]
        ?: @"/Volumes/ExtraSSD/games/Return to Castle Wolfenstein";
    // the folder as the install spells it ("Main")
    NSString *gamedir = nil;
    for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:install error:NULL]) {
        if ([name caseInsensitiveCompare:@"main"] == NSOrderedSame) gamedir = name;
    }
    if (gamedir == nil) {
        NSLog(@"no RTCW install at %@ (set UD_RTCW_PATH); not checked", install);
        return;
    }
    UDGameWorkspace *workspace = [self workspaceOf:@{ @"game": @"rtcw", @"gamedir": gamedir } install:install];
    for (UDMenuDialect *dialect in [UDMenuDialect dialectsOfGame:UDGameTypeRTCW]) {
        [self check:dialect in:workspace];
    }
    [workspace shutdown];
}

- (void)testJediAcademysMenusLoad {
    NSString *install = NSProcessInfo.processInfo.environment[@"UD_JKA_PATH"]
        ?: @"/Volumes/ExtraSSD/games/Jedi Academy";
    if (![[NSFileManager defaultManager] fileExistsAtPath:[install stringByAppendingPathComponent:@"base"]]) {
        NSLog(@"no Jedi Academy install at %@ (set UD_JKA_PATH); not checked", install);
        return;
    }
    UDGameWorkspace *workspace = [self workspaceOf:@{ @"game": @"jka", @"gamedir": @"base" } install:install];
    for (UDMenuDialect *dialect in [UDMenuDialect dialectsOfGame:UDGameTypeJediAcademy]) {
        [self check:dialect in:workspace];
    }

    // its strings and fonts, read as the painting reads them
    UDMenuDisplay *display = [[UDMenuDisplay alloc] initWithFileSystem:workspace.fileSystem module:UDMenuModuleUI
                                                               dialect:[UDMenuDialect jediAcademyMultiplayer]];
    XCTAssertGreaterThan([display stringEdString:@"MENUS_YES"].length, 0u);
    XCTAssertEqual(display.problems.count, 0u, @"%@", [display.problems valueForKey:@"message"]);
    for (NSString *name in @[ @"anewhope", @"arialnb", @"aurabesh", @"ergoec", @"ocr_a" ]) {
        void *buffer = NULL;
        int len = [workspace.fileSystem readFile:[UDMenuJAFont fileNameOf:name] buffer:&buffer timestamp:NULL error:NULL];
        XCTAssertEqual(len, UD_JA_FONTDAT_SIZE, @"%@", name);
        if (len <= 0) continue;
        UDMenuJAFont *font = [[UDMenuJAFont alloc] initWithData:[NSData dataWithBytes:buffer length:(NSUInteger)len] name:name];
        [workspace.fileSystem freeFile:buffer error:NULL];
        XCTAssertGreaterThan(font.pointSize, 0, @"%@", name);
        XCTAssertGreaterThan([font widthOf:"Jedi" scale:1], 0, @"%@", name);
    }

    // every menu painted (nothing drawn without a renderer, the text measured)
    for (UDMenuDialect *dialect in [UDMenuDialect dialectsOfGame:UDGameTypeJediAcademy]) {
        for (UDMenuList *list in dialect.menuLists) {
            UDMenuDisplay *painted = [[UDMenuDisplay alloc] initWithFileSystem:workspace.fileSystem module:list.module
                                                                       dialect:dialect];
            [painted loadMenus:list.path reset:YES];
            for (UDMenu *menu in painted.menus) {
                [menu paint:painted force:YES];
            }
        }
    }
    [workspace shutdown];
}

@end
