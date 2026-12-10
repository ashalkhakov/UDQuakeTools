/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfScriptsRetailTests.m — Return to Castle Wolfenstein's own scripts
 * (at $UD_RTCW_PATH, read in place; nothing checked without them): every
 * map's .ai and .script, single player's and multiplayer's, read as the
 * game reads them, each block with its events.
 */

#import <XCTest/XCTest.h>
#import "UDWolfScript.h"
#import "UDGameWorkspace.h"
#import "idFileSystem.h"

@interface UDWolfScriptsRetailTests : XCTestCase
@end

@implementation UDWolfScriptsRetailTests

- (NSData *)read:(NSString *)path in:(UDGameWorkspace *)workspace {
    void *buffer = NULL;
    int length = [workspace.fileSystem readFile:path buffer:&buffer timestamp:NULL error:NULL];
    if (length < 0 || buffer == NULL) return nil;
    NSData *data = [NSData dataWithBytes:buffer length:(NSUInteger)length];
    [workspace.fileSystem freeFile:buffer error:NULL];
    return data;
}

- (void)testTheGamesScriptsRead {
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
    NSString *save = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    UDGameWorkspace *workspace = [[UDGameWorkspace alloc] initWithDictionary:@{
        @"game": @"rtcw", @"gamedir": gamedir, @"fs_basepath": install, @"fs_savepath": save,
        @"fs_cdpath": @"", @"fs_game": @"", @"fs_caseSensitiveOS": @NO
    } rootDirectory:install];
    NSError *error = nil;
    XCTAssertTrue([workspace startup:&error], @"%@", error);
    NSArray<NSString *> *files = [workspace.fileSystem filesUnder:@[@"maps"] extensions:@[@".ai", @".script"]];
    NSUInteger ai = 0, single = 0, multi = 0, blocks = 0, events = 0, errors = 0;
    NSTimeInterval slowest = 0;
    for (NSString *path in files) {
        UDWolfScriptLanguage *language = [UDWolfScriptLanguage languageOfPath:path];
        if (language == nil) continue;
        NSData *text = [self read:path in:workspace];
        if (text == nil) continue;
        NSDate *start = [NSDate date];
        UDWolfScript *script = [UDWolfScript scriptOfText:text language:language name:path];
        slowest = MAX(slowest, -start.timeIntervalSinceNow);
        if (language.kind == UDWolfScriptKindAI) ai++;
        else if (language.isMultiplayer) multi++;
        else single++;
        blocks += script.blocks.count;
        for (UDWolfScriptBlock *block in script.blocks) events += block.events.count;
        for (UDConfigProblem *problem in script.problems) {
            NSLog(@"  %@:%d: %@", path, [problem lineIn:text], problem.message);
            if (problem.isError) errors++;
        }
    }
    NSLog(@"RTCW: %lu .ai, %lu single player .script, %lu multiplayer; %lu blocks, %lu events; %lu errors; the slowest read in %.2f ms",
          (unsigned long)ai, (unsigned long)single, (unsigned long)multi, (unsigned long)blocks, (unsigned long)events,
          (unsigned long)errors, slowest * 1000);
    XCTAssertEqual(errors, 0u, @"the game runs them all");
    XCTAssertGreaterThan(ai, 30u);
    XCTAssertGreaterThan(single, 30u);
    XCTAssertGreaterThan(multi, 15u);
    [workspace shutdown];
    [[NSFileManager defaultManager] removeItemAtPath:save error:NULL];
}

@end
