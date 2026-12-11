/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectsRetailTests.m — Jedi Academy's own effects (at $UD_JKA_PATH,
 * read in place; nothing checked without them): every effects/…/(name).efx,
 * read as single player and multiplayer read it, the effects each names
 * looked for in the game's file system.
 */

#import <XCTest/XCTest.h>
#import "UDEffectFile.h"
#import "UDGameWorkspace.h"
#import "idFileSystem.h"

@interface UDEffectsRetailTests : XCTestCase <UDEffectFiles>
@property (nonatomic, strong) UDGameWorkspace *workspace;
@end

@implementation UDEffectsRetailTests

- (NSData *)read:(NSString *)path {
    void *buffer = NULL;
    int length = [self.workspace.fileSystem readFile:path buffer:&buffer timestamp:NULL error:NULL];
    if (length < 0 || buffer == NULL) return nil;
    NSData *data = [NSData dataWithBytes:buffer length:(NSUInteger)length];
    [self.workspace.fileSystem freeFile:buffer error:NULL];
    return data;
}

- (long)lengthOfEffectFileAtPath:(NSString *)path {
    NSData *data = [self read:path];
    return data ? (long)data.length : -1;
}

- (void)testTheGamesEffectsRead {
    NSString *install = [NSProcessInfo.processInfo.environment[@"UD_JKA_PATH"]
        ?: @"/Volumes/ExtraSSD/games" stringByAppendingPathComponent:@"Jedi Academy"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:[install stringByAppendingPathComponent:@"base"]]) {
        install = NSProcessInfo.processInfo.environment[@"UD_JKA_PATH"] ?: install;
    }
    if (![[NSFileManager defaultManager] fileExistsAtPath:[install stringByAppendingPathComponent:@"base"]]) {
        NSLog(@"no Jedi Academy install at %@ (set UD_JKA_PATH); not checked", install);
        return;
    }
    NSString *save = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    self.workspace = [[UDGameWorkspace alloc] initWithDictionary:@{
        @"game": @"jka", @"gamedir": @"base", @"fs_basepath": install, @"fs_savepath": save,
        @"fs_cdpath": @"", @"fs_game": @"", @"fs_caseSensitiveOS": @NO
    } rootDirectory:install];
    NSError *error = nil;
    XCTAssertTrue([self.workspace startup:&error], @"%@", error);

    NSArray<NSString *> *files = [self.workspace.fileSystem filesUnder:@[@"effects"] extensions:@[@".efx"]];
    NSUInteger read = 0, primitives = 0, problems = 0, incomplete = 0;
    NSCountedSet<NSString *> *kinds = [NSCountedSet set];
    NSTimeInterval slowest = 0;
    for (NSString *path in files) {
        NSData *text = [self read:path];
        if (text == nil) continue;
        NSDate *start = [NSDate date];
        UDEffectFile *file = [UDEffectFile fileOfText:text files:self];
        slowest = MAX(slowest, -start.timeIntervalSinceNow);
        read++;
        primitives += file.singlePlayer.primitives.count;
        if (!file.isComplete) incomplete++;
        XCTAssertEqual(file.singlePlayer.primitives.count, file.multiplayer.primitives.count, @"%@", path);
        for (UDConfigProblem *problem in file.problems) {
            problems++;
            // the message without its file's own words
            NSString *kind = [problem.message componentsSeparatedByString:@":"].firstObject;
            if ([problem.message hasPrefix:@"Single player: "] || [problem.message hasPrefix:@"Multiplayer: "]) {
                NSArray *parts = [problem.message componentsSeparatedByString:@": "];
                kind = parts.count > 2 ? [NSString stringWithFormat:@"%@: %@", parts[0], parts[1]] : problem.message;
            }
            [kinds addObject:kind];
            NSLog(@"  %@:%d: %@", path, [problem lineIn:text], problem.message);
        }
    }
    for (NSString *kind in kinds) NSLog(@"%5lu  %@", (unsigned long)[kinds countForObject:kind], kind);
    NSLog(@"Jedi Academy: %lu effects, %lu primitives, %lu problems, %lu not closed; the slowest read in %.2f ms",
          (unsigned long)read, (unsigned long)primitives, (unsigned long)problems, (unsigned long)incomplete, slowest * 1000);
    XCTAssertGreaterThan(read, 350u);
    XCTAssertGreaterThan(primitives, 1000u);
    [self.workspace shutdown];
    [[NSFileManager defaultManager] removeItemAtPath:save error:NULL];
}

@end
