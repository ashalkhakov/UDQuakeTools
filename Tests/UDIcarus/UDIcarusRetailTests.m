/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusRetailTests.m — Jedi Academy's own compiled scripts (at
 * $UD_JKA_PATH, read in place; nothing checked without it): each .IBI read
 * as the game reads it, made source, and that source compiled to the same
 * bytes.
 */

#import <XCTest/XCTest.h>
#import "UDIcarusScript.h"
#import "UDGameWorkspace.h"
#import "idFileSystem.h"

@interface UDIcarusRetailTests : XCTestCase
@end

@implementation UDIcarusRetailTests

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

- (void)testTheGamesScriptsCompileFromTheirSourceToTheSameBytes {
    UDGameWorkspace *workspace = [self workspace];
    if (workspace == nil) return;
    NSUInteger scripts = 0, blocks = 0;
    NSMutableArray<NSString *> *failures = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSString *path in [workspace.fileSystem filesUnder:@[@"scripts"] extensions:@[@".ibi", @".IBI"]]) {
        if ([seen containsObject:path.lowercaseString]) continue;
        [seen addObject:path.lowercaseString];
        NSData *data = [self read:path in:workspace];
        if (data == nil) continue;
        scripts++;
        NSString *problem = nil;
        NSArray<UDIcarusBlock *> *read = [UDIcarusBlockStream blocksOfData:data problem:&problem];
        if (read == nil) {
            [failures addObject:[NSString stringWithFormat:@"%@: %@", path, problem]];
            continue;
        }
        blocks += read.count;
        NSString *source = [UDIcarusScript sourceOfBlocks:read problem:&problem];
        if (source == nil) {
            [failures addObject:[NSString stringWithFormat:@"%@: %@", path, problem]];
            continue;
        }
        UDIcarusCompilation *compilation = [UDIcarusScript compileText:[source dataUsingEncoding:NSISOLatin1StringEncoding]];
        if (compilation.data == nil) {
            NSData *text = [source dataUsingEncoding:NSISOLatin1StringEncoding];
            UDConfigProblem *first = compilation.problems.firstObject;
            [failures addObject:[NSString stringWithFormat:@"%@: its source does not compile: %d: %@", path,
                                 [first lineIn:text], first.message]];
        } else if (![compilation.data isEqualToData:data]) {
            NSUInteger at = 0;
            const unsigned char *a = data.bytes, *b = compilation.data.bytes;
            while (at < data.length && at < compilation.data.length && a[at] == b[at]) at++;
            [failures addObject:[NSString stringWithFormat:@"%@: compiles to other bytes (from %lu of %lu)", path,
                                 (unsigned long)at, (unsigned long)data.length]];
        }
    }
    for (NSString *failure in failures) NSLog(@"  %@", failure);
    NSLog(@"Jedi Academy: %lu compiled scripts, %lu blocks, %lu not the same", (unsigned long)scripts,
          (unsigned long)blocks, (unsigned long)failures.count);
    XCTAssertGreaterThan(scripts, 500u);
    XCTAssertEqual(failures.count, 0u);
    [workspace shutdown];
}

@end
