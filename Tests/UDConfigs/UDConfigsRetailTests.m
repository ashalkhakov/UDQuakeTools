/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDConfigsRetailTests.m — Quake 3's and Team Arena's own configs (at
 * $UD_QUAKE3_PATH, read in place; nothing checked without them): every
 * animation.cfg, .skin and arena file read as the game reads it, and each
 * token where the reader says it is (a value written as itself changes no
 * byte of the file).
 */

#import <XCTest/XCTest.h>
#import "UDAnimationConfig.h"
#import "UDSkin.h"
#import "UDInfoFile.h"
#import "UDGameWorkspace.h"
#import "idFileSystem.h"

@interface UDConfigsRetailTests : XCTestCase
@end

@implementation UDConfigsRetailTests

- (NSData *)read:(NSString *)path in:(UDGameWorkspace *)workspace {
    void *buffer = NULL;
    int length = [workspace.fileSystem readFile:path buffer:&buffer timestamp:NULL error:NULL];
    if (length < 0 || buffer == NULL) return nil;
    NSData *data = [NSData dataWithBytes:buffer length:(NSUInteger)length];
    [workspace.fileSystem freeFile:buffer error:NULL];
    return data;
}

- (void)checkGame:(NSString *)game install:(NSString *)install {
    NSString *save = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    UDGameWorkspace *workspace = [[UDGameWorkspace alloc] initWithDictionary:@{
        @"game": @"quake3", @"gamedir": @"baseq3", @"fs_basepath": install, @"fs_savepath": save,
        @"fs_cdpath": @"", @"fs_game": game, @"fs_caseSensitiveOS": @NO
    } rootDirectory:install];
    NSError *error = nil;
    XCTAssertTrue([workspace startup:&error], @"%@", error);
    NSArray<NSString *> *files = [workspace.fileSystem filesUnder:@[@"models", @"scripts"]
                                                       extensions:@[@".cfg", @".skin", @".arena", @".txt"]];
    NSUInteger animations = 0, skins = 0, arenas = 0, tokens = 0;
    NSTimeInterval slowest = 0;
    for (NSString *path in files) {
        NSString *name = path.lastPathComponent.lowercaseString;
        BOOL animation = [name isEqualToString:@"animation.cfg"];
        BOOL skin = [path.pathExtension caseInsensitiveCompare:@"skin"] == NSOrderedSame;
        BOOL arena = [path.lowercaseString isEqualToString:@"scripts/arenas.txt"]
                  || [path.pathExtension caseInsensitiveCompare:@"arena"] == NSOrderedSame;
        if (!animation && !skin && !arena) continue;
        NSData *text = [self read:path in:workspace];
        if (text == nil) continue;
        NSDate *start = [NSDate date];
        if (animation) {
            UDAnimationConfig *config = [UDAnimationConfig configOfText:text name:path];
            slowest = MAX(slowest, -start.timeIntervalSinceNow);
            animations++;
            XCTAssertTrue(config.isValid, @"%@: %@", path, config.problems);
            for (UDConfigProblem *problem in config.problems) NSLog(@"  %@:%d: %@", path, [problem lineIn:text], problem.message);
            for (UDAnimationEntry *entry in config.entries) {
                for (NSUInteger f = 0; f < entry.tokens.count; f++) {
                    NSString *same = UDLatin1String(text, entry.tokens[f].range);
                    UDTextEdit *edit = [config setField:(UDAnimationField)f ofAnimation:entry.anim to:same inText:text problem:NULL];
                    XCTAssertEqualObjects([edit applyTo:text], text, @"%@ %@", path, entry.tokens[f]);
                    tokens++;
                }
            }
        } else if (skin) {
            UDSkin *skin = [UDSkin skinOfText:text name:path];
            skins++;
            XCTAssertEqual(skin.problems.count, 0u, @"%@: %@", path, skin.problems);
            for (NSUInteger i = 0; i < skin.surfaces.count; i++) {
                UDSkinSurface *surface = skin.surfaces[i];
                XCTAssertEqualObjects(UDLatin1String(text, surface.surface.range), surface.surface.text, @"%@", path);
                if (surface.shader) {
                    NSString *written = UDLatin1String(text, surface.shader.range);
                    if (UDConfigIsWord(written)) {
                        UDTextEdit *edit = [skin setField:UDSkinFieldShader ofSurface:i to:written inText:text problem:NULL];
                        XCTAssertEqualObjects([edit applyTo:text], text, @"%@ %@", path, surface);
                    }
                }
                tokens++;
            }
        } else {
            UDInfoFile *file = [UDInfoFile infoFileOfText:text name:path];
            arenas++;
            XCTAssertEqual(file.problems.count, 0u, @"%@: %@", path, file.problems);
            XCTAssertGreaterThan(file.infos.count, 0u, @"%@", path);
            for (UDInfo *info in file.infos) {
                XCTAssertNotEqualObjects([info infoValueForKey:@"map"], @"", @"%@: %@", path, info);
                for (UDInfoPair *pair in info.pairs) {
                    XCTAssertEqualObjects(UDLatin1String(text, pair.key.range), pair.key.text, @"%@", path);
                    tokens++;
                }
            }
        }
    }
    NSLog(@"%@: %lu animation.cfg, %lu skins, %lu arena files; %lu tokens; the slowest animation.cfg read in %.2f ms",
          game.length ? game : @"baseq3", (unsigned long)animations, (unsigned long)skins, (unsigned long)arenas,
          (unsigned long)tokens, slowest * 1000);
    XCTAssertGreaterThan(animations, 0u);
    XCTAssertGreaterThan(skins, 0u);
    XCTAssertGreaterThan(arenas, 0u);
    [workspace shutdown];
    [[NSFileManager defaultManager] removeItemAtPath:save error:NULL];
}

- (void)testTheGamesConfigsRead {
    NSDictionary *env = [[NSProcessInfo processInfo] environment];
    NSString *install = env[@"UD_QUAKE3_PATH"] ?: @"/Volumes/ExtraSSD/games/quake-iii-arena";
    if (![[NSFileManager defaultManager] fileExistsAtPath:[install stringByAppendingPathComponent:@"baseq3"]]) {
        NSLog(@"no Quake 3 install at %@ (set UD_QUAKE3_PATH); not checked", install);
        return;
    }
    [self checkGame:@"" install:install];
    if ([[NSFileManager defaultManager] fileExistsAtPath:[install stringByAppendingPathComponent:@"missionpack"]]) {
        [self checkGame:@"missionpack" install:install];
    }
}

@end
