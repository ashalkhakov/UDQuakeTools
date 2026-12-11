/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDDeclShaderTests.m — idTech 3's shaders as Core Data objects: kept as
 * their tokens, their values by key, an edit written back to the file with
 * the rest of it as it was.
 */

#import <XCTest/XCTest.h>
#ifdef GNUSTEP
#import <AppKit/AppKit.h>
#endif
#import <CoreData/CoreData.h>

#import "UDGameWorkspace.h"
#import "idDeclManager.h"
#import "idFileSystem.h"
#import "UDEngineSettings.h"
#import "UDDeclManagedObjects.h"
#import "UDDeclIncrementalStore.h"
#import "UDDeclTextChecker.h"
#import "UDSourceTokens.h"

static NSString *const UDShaderFixture =
    @"// shaders of a test\n"
     "textures/ud_test/wall\n"
     "{\n"
     "\t// a wall\n"
     "\tqer_editorimage textures/ud_test/wall_ed.tga\n"
     "\tsurfaceparm nomarks\n"
     "\tsurfaceparm trans\n"
     "\tcull none\n"
     "\t{\n"
     "\t\tmap textures/ud_test/wall.tga\n"
     "\t\trgbGen identity\n"
     "\t}\n"
     "\t{\n"
     "\t\tmap $lightmap\n"
     "\t\tblendFunc filter\n"
     "\t\ttcMod scroll 0.5 0\n"
     "\t\ttcMod scale 2 2\n"
     "\t}\n"
     "}\n"
     "\n"
     "textures/ud_test/after\n"
     "{\n"
     "\tsurfaceparm nodraw\n"
     "}\n";

@interface UDDeclShaderTests : XCTestCase
@property (nonatomic, strong) NSMutableArray<NSString *> *roots;
@property (nonatomic, strong) NSMutableArray<UDGameWorkspace *> *workspaces;
@end

@implementation UDDeclShaderTests

- (void)setUp {
    [super setUp];
    self.roots = [NSMutableArray array];
    self.workspaces = [NSMutableArray array];
}

- (void)tearDown {
    for (UDGameWorkspace *workspace in self.workspaces) [workspace shutdown];
    for (NSString *root in self.roots) [[NSFileManager defaultManager] removeItemAtPath:root error:NULL];
    [super tearDown];
}

#pragma mark - Helpers

/// A started workspace of @a game over a fresh folder of @a files (path
/// under the root → text).
- (UDGameWorkspace *)workspaceOfGame:(NSString *)game files:(NSDictionary<NSString *, NSString *> *)files {
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
                      [@"ud-declshader-" stringByAppendingString:[[NSUUID UUID] UUIDString]]];
    [self.roots addObject:root];
    for (NSString *path in files) {
        NSString *full = [root stringByAppendingPathComponent:path];
        [[NSFileManager defaultManager] createDirectoryAtPath:[full stringByDeletingLastPathComponent]
                                  withIntermediateDirectories:YES attributes:nil error:NULL];
        XCTAssertTrue([files[path] writeToFile:full atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    }
    UDGameWorkspace *workspace = [[UDGameWorkspace alloc] initWithDictionary:@{
        @"game": game, @"fs_basepath": root, @"fs_savepath": root, @"fs_cdpath": @"",
        @"fs_game": @"", @"fs_caseSensitiveOS": @YES
    } rootDirectory:root];
    NSError *error = nil;
    XCTAssertTrue([workspace startup:&error], @"%@", error);
    [self.workspaces addObject:workspace];
    return workspace;
}

- (UDGameWorkspace *)quake3 {
    return [self workspaceOfGame:@"quake3" files:@{
        @"baseq3/scripts/ud_test.shader": UDShaderFixture,
        @"baseq3/textures/ud_test/wall.tga": @"(an image)"}];
}

- (NSManagedObjectContext *)contextOf:(UDGameWorkspace *)workspace {
    NSError *error = nil;
    NSManagedObjectContext *context = [workspace newDeclEditingContextWithError:&error];
    XCTAssertNotNil(context, @"%@", error);
    return context;
}

- (UDDeclShader *)shader:(NSString *)name in:(NSManagedObjectContext *)context {
    NSError *error = nil;
    UDDeclShader *shader = [UDDeclBase ud_declWithTypeName:@"shader" name:name inContext:context error:&error];
    XCTAssertNil(error);
    XCTAssertTrue([shader isKindOfClass:[UDDeclShader class]], @"%@", shader);
    return shader;
}

- (NSString *)contentsOf:(UDGameWorkspace *)workspace file:(NSString *)path {
    NSString *full = [workspace.fileSystem.settings.fs_basepath stringByAppendingPathComponent:path];
    return [NSString stringWithContentsOfFile:full encoding:NSUTF8StringEncoding error:NULL] ?: @"";
}

- (void)save:(NSManagedObjectContext *)context {
    NSError *error = nil;
    XCTAssertTrue([context save:&error], @"%@", error);
}

#pragma mark - Tests

- (void)testAShaderIsKeptAsItsTokens {
    UDDeclShader *wall = [self shader:@"textures/ud_test/wall" in:[self contextOf:[self quake3]]];
    NSString *body = [UDShaderFixture substringFromIndex:[UDShaderFixture rangeOfString:@"{"].location];
    body = [body substringToIndex:[body rangeOfString:@"\n}\n"].location + 2];
    XCTAssertEqualObjects(wall.tokens.text, body, @"every token with what is before it");
    XCTAssertEqualObjects(wall.tokens.tokens[1].leading, @"\n\t// a wall\n\t", @"comments and all");
    XCTAssertEqual(wall.stages.count, 2u);

    XCTAssertEqualObjects([wall valueForKey:@"qerEditorImage"], @"textures/ud_test/wall_ed.tga");
    XCTAssertEqualObjects([wall valueForKey:@"cull"], @"none");
    XCTAssertEqualObjects([wall valueForKey:@"surfaceparmTrans"], @YES);
    XCTAssertEqualObjects([wall valueForKey:@"surfaceparmNomarks"], @YES);
    XCTAssertEqualObjects([wall valueForKey:@"surfaceparmNodraw"], @NO, @"another shader's");
    XCTAssertEqualObjects([wall valueForKey:@"noPicMip"], @NO);
    XCTAssertTrue([wall.ud_surfaceParmNames containsObject:@"nodraw"]);
    XCTAssertFalse([wall.ud_surfaceParmNames containsObject:@"woodsteps"], @"RTCW's, not Quake 3's");

    UDShaderStage *base = wall.stages[0], *lightmap = wall.stages[1];
    XCTAssertEqualObjects([base valueForKey:@"map"], @"textures/ud_test/wall.tga");
    XCTAssertEqualObjects([base valueForKey:@"rgbGen"], @"identity");
    XCTAssertEqualObjects([base valueForKey:@"blendMode"], @"none", @"no blendFunc");
    XCTAssertEqualObjects([base valueForKey:@"blendSource"], @"GL_ONE");
    XCTAssertEqualObjects([base valueForKey:@"blendDestination"], @"GL_ZERO");
    XCTAssertEqualObjects([lightmap valueForKey:@"blendMode"], @"filter");
    XCTAssertEqualObjects([lightmap valueForKey:@"blendSource"], @"GL_DST_COLOR");
    XCTAssertEqualObjects([lightmap valueForKey:@"tcMod"], @"scroll 0.5 0", @"its first");

    NSData *written = [UDDeclShader ud_textByUnparsingName:wall.name values:@{@"tokens": wall.tokens} error:NULL];
    XCTAssertEqualObjects([[NSString alloc] initWithData:written encoding:NSUTF8StringEncoding], body,
                          @"written as it was read");
}

- (void)testEditingAShaderEditsItsLines {
    UDGameWorkspace *workspace = [self quake3];
    NSManagedObjectContext *context = [self contextOf:workspace];
    UDDeclShader *wall = [self shader:@"textures/ud_test/wall" in:context];
    [wall setValue:@NO forKey:@"surfaceparmNomarks"];
    [wall setValue:@YES forKey:@"surfaceparmNodraw"];
    [wall setValue:@YES forKey:@"surfaceparmTrans"];
    [wall setValue:@"back" forKey:@"cull"];
    [wall setValue:@YES forKey:@"noPicMip"];
    [wall.stages[0] setValue:@"textures/ud_test/wall2.tga" forKey:@"map"];
    [wall.stages[0] setValue:@"blend" forKey:@"blendMode"];
    [wall.stages[1] setValue:@"custom" forKey:@"blendMode"];
    [wall.stages[1] setValue:@"GL_ONE" forKey:@"blendDestination"];
    [wall.stages[1] setValue:@"rotate 10" forKey:@"tcMod"];
    [self save:context];

    NSString *onDisk = [self contentsOf:workspace file:@"baseq3/scripts/ud_test.shader"];
    XCTAssertEqualObjects(onDisk,
        @"// shaders of a test\n"
         "textures/ud_test/wall\n"
         "{\n"
         "\t// a wall\n"
         "\tqer_editorimage textures/ud_test/wall_ed.tga\n"
         "\tsurfaceparm trans\n"
         "\tcull\tback\n"
         "\tsurfaceparm\tnodraw\n"
         "\tnopicmip\n"
         "\t{\n"
         "\t\tmap\ttextures/ud_test/wall2.tga\n"
         "\t\trgbGen identity\n"
         "\t\tblendFunc\tblend\n"
         "\t}\n"
         "\t{\n"
         "\t\tmap $lightmap\n"
         "\t\tblendFunc\tGL_DST_COLOR GL_ONE\n"
         "\t\ttcMod\trotate 10\n"
         "\t\ttcMod scale 2 2\n"
         "\t}\n"
         "}\n"
         "\n"
         "textures/ud_test/after\n"
         "{\n"
         "\tsurfaceparm nodraw\n"
         "}\n", @"the edits where they are, the rest as it was");
}

- (void)testATestSaysWhatTheGameSays {
    UDGameWorkspace *workspace = [self quake3];
    NSString *text = @"{\n\t{\n\t\tmap textures/ud_test/missing.tga\n\t}\n\t{\n\t\tmap textures/ud_test/wall.tga\n\t}\n}";
    NSArray *messages = [[UDDeclShader ud_problemsParsingText:text name:@"textures/ud_test/x"
                                                  declManager:workspace.declManager] valueForKey:@"message"];
    XCTAssertEqualObjects(messages, (@[@"R_FindImageFile could not find 'textures/ud_test/missing.tga' in shader 'textures/ud_test/x'",
                                       @"Shader textures/ud_test/x has a stage with no image"]),
                          @"the workspace's files are the ones looked for");

    // The stages are the ones the text has, an image missing or not.
    NSManagedObjectContext *context = [self contextOf:workspace];
    UDDeclShader *wall = [self shader:@"textures/ud_test/wall" in:context];
    [wall.stages[0] setValue:@"textures/ud_test/missing.tga" forKey:@"map"];
    XCTAssertEqual(wall.stages.count, 2u);
    XCTAssertEqualObjects([wall.stages[1] valueForKey:@"blendMode"], @"filter");
}

- (void)testJediAcademysShadersAreReadAsItReadsThem {
    UDGameWorkspace *workspace = [self workspaceOfGame:@"jka" files:@{
        @"base/shaders/ud_test.shader":
            @"textures/ud_test/grass\n"
             "{\n"
             "# a comment, to Jedi Academy\n"
             "\tsurfaceparm forcefield\n"
             "\t{\n"
             "\t\tmap textures/ud_test/grass\n"
             "\t\tglow\n"
             "\t\tssWind 0.5\n"
             "\t}\n"
             "}\n"}];
    UDDeclShader *grass = [self shader:@"textures/ud_test/grass" in:[self contextOf:workspace]];
    XCTAssertEqual(grass.ud_game, UDGameTypeJediAcademy);
    XCTAssertEqualObjects(grass.tokens.tokens[1].leading, @"\n# a comment, to Jedi Academy\n\t", @"a comment, not a keyword");
    XCTAssertEqualObjects([grass valueForKey:@"surfaceparmForcefield"], @YES);
    XCTAssertEqual(grass.stages.count, 1u);
    XCTAssertEqualObjects([grass.stages[0] valueForKey:@"glow"], @YES);
    XCTAssertEqualObjects([grass.stages[0] valueForKey:@"ssWind"], @"0.5");
    XCTAssertTrue([grass.ud_surfaceParmNames containsObject:@"forcesight"]);
}

- (void)testANewShaderIsTheDefaultShader {
    NSData *text = [UDDeclShader ud_textByUnparsingName:@"textures/ud_test/new" values:@{} error:NULL];
    XCTAssertEqualObjects([[NSString alloc] initWithData:text encoding:NSUTF8StringEncoding],
                          @"{\n\t{\n\t\tmap\t*default\n\t}\n}", @"CreateInternalShaders' <default>");
}

@end
