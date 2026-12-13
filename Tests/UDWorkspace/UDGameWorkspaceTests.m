/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDGameWorkspaceTests.m — a project's workspace made, found and checked by
 * its class: its settings file in a folder, a mod's profile relative to it,
 * what its settings must have to start, its game folders.
 */

#import <XCTest/XCTest.h>
#import "UDGameWorkspace.h"
#import "UDGameProfile.h"

@interface UDGameWorkspaceTests : XCTestCase
@property (nonatomic, copy) NSString *folder;
@end

@implementation UDGameWorkspaceTests

- (void)setUp {
    self.folder = [NSTemporaryDirectory() stringByAppendingPathComponent:
                   [@"ud-workspace-" stringByAppendingString:[[NSUUID UUID] UUIDString]]];
    [[NSFileManager defaultManager] createDirectoryAtPath:self.folder withIntermediateDirectories:YES attributes:nil error:NULL];
}

- (void)tearDown {
    [[NSFileManager defaultManager] removeItemAtPath:self.folder error:NULL];
}

- (void)write:(NSString *)text to:(NSString *)name {
    NSString *path = [self.folder stringByAppendingPathComponent:name];
    [[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    [text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
}

- (void)testAProjectsWorkspaceIsMadeFromTheSettingsInItsFolder {
    NSError *error = nil;
    XCTAssertNil([UDGameWorkspace workspaceInFolder:self.folder error:&error], @"no .qworkspace");
    XCTAssertTrue([error.localizedDescription containsString:@".qworkspace"], @"%@", error);

    // a mod's profile file, relative to the folder the .qworkspace is in
    [self write:@"{ \"extends\": \"quake3\", \"name\": \"My Mod\" }" to:@"profiles/mymod.json"];
    NSDictionary *settings = @{ @"game": @"profiles/mymod.json", @"fs_basepath": @"/games/quake3", @"fs_game": @"mymod" };
    XCTAssertTrue([UDGameWorkspace writeNewSettings:settings inFolder:self.folder error:&error], @"%@", error);
    NSString *written = [UDGameWorkspace settingsPathInFolder:self.folder];
    XCTAssertEqualObjects(written.lastPathComponent, [self.folder.lastPathComponent stringByAppendingPathExtension:@"qworkspace"],
                          @"named after its folder");
    XCTAssertFalse([UDGameWorkspace writeNewSettings:settings inFolder:self.folder error:&error], @"one only");
    XCTAssertEqualObjects([UDGameWorkspace settingsInFolder:self.folder error:NULL], settings);

    UDGameWorkspace *workspace = [UDGameWorkspace workspaceInFolder:self.folder error:&error];
    XCTAssertNotNil(workspace, @"%@", error);
    XCTAssertNil(workspace.profileError, @"its profile file found: %@", workspace.profileError);
    XCTAssertEqualObjects(workspace.profile.displayName, @"My Mod");
    XCTAssertEqualObjects(workspace.profileFolder, self.folder);
    XCTAssertEqualObjects(workspace.rootDirectory, @"/games/quake3", @"its base path");
    XCTAssertEqualObjects(workspace.gamedir, @"baseq3", @"what it leaves out, its profile's");

    // a tool it starts is given the folder too, and makes the same workspace
    NSDictionary *forTools = workspace.dictionaryRepresentationForTools;
    XCTAssertEqualObjects(forTools[@"profileFolder"], self.folder);
    XCTAssertNil(workspace.dictionaryRepresentation[@"profileFolder"], @"the project's, not saved");
    UDGameWorkspace *tools = [UDGameWorkspace workspaceWithSettings:forTools inFolder:nil];
    XCTAssertEqualObjects(tools.profile.displayName, @"My Mod");

    [self write:@"[ 1 ]" to:written.lastPathComponent];
    XCTAssertNil([UDGameWorkspace workspaceInFolder:self.folder error:&error], @"no settings' object");
    XCTAssertNotNil(error);
}

- (void)testTheWorkspaceSaysWhetherItsSettingsCanStart {
    NSError *error = nil;
    UDGameWorkspace *workspace = [UDGameWorkspace workspaceWithSettings:@{ @"game": @"rtcw" } inFolder:self.folder];
    XCTAssertFalse([workspace validateSettings:&error]);
    XCTAssertEqualObjects(error.localizedDescription, @"Game folder required");
    XCTAssertNotNil(error.localizedRecoverySuggestion, @"what to do");

    workspace.fs_basepath = self.folder;
    XCTAssertFalse([workspace validateSettings:&error]);
    XCTAssertEqualObjects(error.localizedDescription, @"Mod folder required");
    XCTAssertTrue([error.localizedRecoverySuggestion containsString:@"main"], @"its game's folder: %@", error.localizedRecoverySuggestion);

    workspace.fs_game = @"main";
    XCTAssertFalse([workspace validateSettings:&error]);
    XCTAssertTrue([error.localizedDescription containsString:@"'main'"], @"RTCW's game folder, not Doom 3's: %@", error);
    [self write:@"" to:@"main/pak0.pk3"];
    XCTAssertTrue([workspace validateSettings:&error], @"%@", error);

    workspace.fs_game = @"mymod";
    XCTAssertFalse([workspace validateSettings:&error], @"no mod folder");
    [self write:@"" to:@"mymod/zz.pk3"];
    XCTAssertTrue([workspace validateSettings:&error], @"%@", error);

    workspace.gamedir = @"";
    XCTAssertTrue([workspace validateSettings:&error], @"an empty game folder is the profile's: %@", error);

    workspace.profileName = @"nomod.json";
    XCTAssertFalse([workspace validateSettings:&error]);
    XCTAssertEqualObjects(error.localizedDescription, @"The game profile does not load.");
}

- (void)testItsGameFoldersEndWithItsGamesOwn {
    UDGameWorkspace *quake3 = [UDGameWorkspace workspaceWithSettings:@{ @"game": @"quake3", @"fs_basepath": @"/games/q3",
                                                                        @"fs_game": @"mymod" } inFolder:nil];
    XCTAssertEqualObjects(quake3.gameFolders, (@[ @"/games/q3/mymod", @"/games/q3/baseq3" ]), @"Quake 3's baseq3, not base");
    UDGameWorkspace *doom3 = [UDGameWorkspace workspaceWithSettings:@{ @"fs_basepath": @"/games/d3", @"fs_game": @"base" } inFolder:nil];
    XCTAssertEqualObjects(doom3.gameFolders, (@[ @"/games/d3/base" ]));
}

@end
