/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDShaderParserTests — ioq3's ParseShader, as ported (and iortcw's, and
 * Jedi Academy's as docs/specs/jka/renderer.md has it): what it makes of a
 * shader's text, its warnings, and the text it went through.
 */

#import <XCTest/XCTest.h>
#import "UDShaderParser.h"
#import "UDDeclTextChecker.h"
#import "UDGameWorkspace.h"
#import "idFileSystem.h"
#import "idDeclManager.h"

/// A file system of the files it is given (their length is what is asked).
@interface UDShaderTestFiles : NSObject <idFileSystemReading>
@property (nonatomic, copy) NSSet<NSString *> *paths;
@end

@implementation UDShaderTestFiles
- (NSString *)osPathToRelativePath:(NSString *)osPath { return osPath; }
- (int)readFile:(NSString *)relativePath buffer:(void **)buffer timestamp:(unsigned int *)timestamp error:(NSError **)error {
    if (buffer != NULL) *buffer = NULL;
    return [self.paths containsObject:relativePath] ? 1 : -1;
}
- (BOOL)freeFile:(void *)buffer error:(NSError **)error { return YES; }
- (id<idFileReading>)openFileRead:(NSString *)relativePath allowCopyFiles:(BOOL)allowCopyFiles gamedir:(NSString *)gamedir error:(NSError **)error { return nil; }
- (id<idFileReading>)openExplicitFileRead:(NSString *)osPath { return nil; }
- (BOOL)closeFile:(id<idFileReading>)f error:(NSError **)error { return YES; }
@end

@interface UDShaderParserTests : XCTestCase
@end

@implementation UDShaderParserTests

- (UDShaderParser *)parse:(NSString *)text {
    return [self parse:text game:UDGameTypeQuake3 files:nil];
}

- (UDShaderParser *)parse:(NSString *)text game:(UDGameType)game files:(NSArray<NSString *> *)files {
    UDShaderTestFiles *fileSystem = nil;
    if (files != nil) {
        fileSystem = [[UDShaderTestFiles alloc] init];
        fileSystem.paths = [NSSet setWithArray:files];
    }
    return [[UDShaderParser alloc] initWithText:text name:@"textures/ud_test/shader.tga" game:game fileSystem:fileSystem];
}

- (NSArray<NSString *> *)messagesOf:(UDShaderParser *)parser {
    return [parser.problems valueForKey:@"message"];
}

- (void)testABlendedStage {
    UDShaderParser *parser = [self parse:
        @"textures/ud_test/shader\n"
         "{\n"
         "\tqer_editorimage textures/ud_test/editor.tga\n"
         "\tsurfaceparm trans\n"
         "\tsurfaceparm nomarks\n"
         "\tcull none\n"
         "\t{\n"
         "\t\tmap textures/ud_test/glow.tga\n"
         "\t\tblendFunc add\n"
         "\t\ttcMod scroll 0.5 -0.25\n"
         "\t\ttcMod rotate 30\n"
         "\t}\n"
         "}\n"];
    XCTAssertFalse(parser.defaulted);
    XCTAssertTrue(parser.explicitlyDefined);
    XCTAssertEqualObjects(parser.name, @"textures/ud_test/shader", @"R_FindShader strips the extension");
    XCTAssertEqual(parser.problems.count, 0u, @"%@", [self messagesOf:parser]);
    XCTAssertEqual(parser.cullType, UDShaderCullTwoSided);
    XCTAssertEqual(parser.contentFlags, 0x20000000, @"trans");
    XCTAssertEqual(parser.surfaceFlags, 0x20, @"nomarks");
    XCTAssertEqual(parser.stages.count, 1u);

    UDShaderStageInfo *stage = parser.stages[0];
    XCTAssertTrue(stage.active);
    XCTAssertEqualObjects(stage.imageNames, @[@"textures/ud_test/glow.tga"]);
    XCTAssertEqual(stage.imageFlags, UDShaderImageFlagMipmap | UDShaderImageFlagPicmip);
    XCTAssertEqual(stage.stateBits, UDShaderGLSSrcBlendOne | UDShaderGLSDstBlendOne, @"a blend clears the depth mask");
    XCTAssertEqual(stage.rgbGen, UDShaderColorGenIdentityLighting, @"GL_ONE's default");
    XCTAssertEqual(stage.tcGen, UDShaderTexCoordGenTexture, @"FinishShader's default");
    XCTAssertEqual(stage.adjustColorsForFog, UDShaderFogAdjustModulateRGB);
    XCTAssertEqual(stage.numTexMods, 2);
    XCTAssertEqual(stage.texMods[0].type, UDShaderTexModScroll);
    XCTAssertEqualWithAccuracy(stage.texMods[0].scroll[1], -0.25f, 1e-6);
    XCTAssertEqual(stage.texMods[1].type, UDShaderTexModRotate);
    XCTAssertEqualWithAccuracy(stage.texMods[1].rotateSpeed, 30.0f, 1e-6);
    XCTAssertEqual((int)parser.sort, UDShaderSortBlend0, @"a blended first stage without a depth mask");
    XCTAssertEqual(parser.numUnfoggedPasses, 1);
}

- (void)testTheTextItWentThrough {
    UDShaderParser *parser = [self parse:
        @"{\n"
         "\tsurfaceparm nodraw // a comment\n"
         "\t{\n"
         "\t\tmap $lightmap\n"
         "\t\trgbGen wave sin 0 1 0 0.5\n"
         "\t}\n"
         "}\n"];
    NSArray<UDDeclTextNode *> *body = parser.body;
    XCTAssertEqual(body.count, 2u);
    XCTAssertEqualObjects(body[0].keyword, @"surfaceparm");
    XCTAssertEqualObjects(body[0].value, @"nodraw", @"a comment is the whitespace before what follows");
    XCTAssertEqual(body[1].kind, UDDeclTextStage);
    XCTAssertTrue(body[1].closed);
    XCTAssertEqualObjects([body[1].children valueForKey:@"keyword"], (@[@"map", @"rgbGen"]));
    XCTAssertEqualObjects(body[1].children[1].value, @"wave sin 0 1 0 0.5");

    UDShaderStageInfo *stage = parser.stages[0];
    XCTAssertTrue(stage.isLightmap);
    XCTAssertEqualObjects(stage.imageNames, @[@"*white"], @"no lightmap: the white image");
    XCTAssertEqual(stage.tcGen, UDShaderTexCoordGenLightmap);
    XCTAssertEqual(stage.rgbGen, UDShaderColorGenWaveform);
    XCTAssertEqual(stage.rgbWave.func, UDShaderGenFuncSin);
    XCTAssertEqualWithAccuracy(stage.rgbWave.frequency, 0.5f, 1e-6);
    XCTAssertEqual((int)parser.sort, UDShaderSortOpaque);
}

- (void)testAnUnknownKeywordDefaultsTheShader {
    UDShaderParser *parser = [self parse:
        @"{\n"
         "\tnopicmip\n"
         "\tud_nonsense 1 2\n"
         "\t{\n"
         "\t\tmap textures/ud_test/a.tga\n"
         "\t}\n"
         "}\n"];
    XCTAssertTrue(parser.defaulted);
    XCTAssertFalse(parser.explicitlyDefined);
    XCTAssertEqualObjects([self messagesOf:parser],
                          @[@"unknown general shader parameter 'ud_nonsense' in 'textures/ud_test/shader'"]);
    XCTAssertEqual(parser.problems.firstObject.line, 3);
    XCTAssertFalse(parser.problems.firstObject.isError);
    XCTAssertEqual(parser.body.count, 2u);
    XCTAssertEqualObjects(parser.body[0].keyword, @"nopicmip");
    XCTAssertEqual(parser.body[1].kind, UDDeclTextUnparsed, @"the rest, from the keyword it gave up on");
    XCTAssertEqual(parser.stages.count, 0u);
}

- (void)testAnUnknownStageKeywordDefaultsTheShader {
    UDShaderParser *parser = [self parse:
        @"{\n\t{\n\t\tmap textures/ud_test/a.tga\n\t\tud_nonsense\n\t}\n}\n"];
    XCTAssertTrue(parser.defaulted);
    XCTAssertEqualObjects([self messagesOf:parser],
                          @[@"unknown parameter 'ud_nonsense' in shader 'textures/ud_test/shader'"]);
    XCTAssertEqual(parser.problems.firstObject.line, 4);
    XCTAssertEqual(parser.stages.count, 1u, @"the stage it was in");
}

- (void)testAShaderWithoutStagesIsItsDefaultSilently {
    UDShaderParser *parser = [self parse:@"{\n\tsurfaceparm nodraw\n\tsurfaceparm nonsolid\n}\n"];
    XCTAssertTrue(parser.defaulted, @"ParseShader ignores it: no stages, not a sky or fog");
    XCTAssertEqual(parser.problems.count, 0u);
    XCTAssertEqual(parser.surfaceFlags, 0x80 | 0x4000);
    XCTAssertEqual((int)parser.sort, UDShaderSortFog, @"no passes");
    XCTAssertEqual(parser.body.count, 2u, @"read to its close brace");
    XCTAssertNotEqual(parser.body[1].kind, UDDeclTextUnparsed);

    UDShaderParser *fog = [self parse:@"{\n\tsurfaceparm fog\n\tfogparms ( 0.5 0.25 0 ) 128\n}\n"];
    XCTAssertFalse(fog.defaulted);
    XCTAssertEqualWithAccuracy(fog.fogColor[1], 0.25f, 1e-6);
    XCTAssertEqualWithAccuracy(fog.fogDepthForOpaque, 128.0f, 1e-6);
}

- (void)testASky {
    UDShaderParser *parser = [self parse:@"{\n\tskyparms env/ud_test 0 -\n\tsurfaceparm sky\n}\n"
                                    game:UDGameTypeQuake3 files:@[@"env/ud_test_rt.tga", @"env/ud_test_up.jpg"]];
    XCTAssertFalse(parser.defaulted);
    XCTAssertTrue(parser.isSky);
    XCTAssertEqualWithAccuracy(parser.cloudHeight, 512.0f, 1e-6, @"0 is 512");
    XCTAssertEqualObjects(parser.skyOuterbox, (@[@"env/ud_test_rt.tga", @"*default", @"*default", @"*default",
                                                 @"env/ud_test_up.tga", @"*default"]),
                          @"a .tga asked for is found as a .jpg; one not found is the default image");
    XCTAssertNil(parser.skyInnerbox);
    XCTAssertEqual((int)parser.sort, UDShaderSortEnvironment);
}

- (void)testAnImageNotFoundFailsItsStage {
    NSString *text = @"{\n\t{\n\t\tmap textures/ud_test/a.tga\n\t}\n\t{\n\t\tclampmap textures/ud_test/b\n\t\tblendfunc filter\n\t}\n}\n";
    UDShaderParser *found = [self parse:text game:UDGameTypeQuake3
                                  files:@[@"textures/ud_test/a.png", @"textures/ud_test/b.jpg"]];
    XCTAssertFalse(found.defaulted, @"%@", [self messagesOf:found]);
    XCTAssertEqual(found.stages.count, 2u);
    XCTAssertTrue(found.stages[1].imageFlags & UDShaderImageFlagClampToEdge);
    XCTAssertEqual(found.stages[1].rgbGen, UDShaderColorGenIdentity, @"a filter's default");

    UDShaderParser *missing = [self parse:text game:UDGameTypeQuake3 files:@[@"textures/ud_test/a.png"]];
    XCTAssertTrue(missing.defaulted);
    XCTAssertEqualObjects([self messagesOf:missing],
                          (@[@"R_FindImageFile could not find 'textures/ud_test/b' in shader 'textures/ud_test/shader'",
                             @"Shader textures/ud_test/shader has a stage with no image"]),
                          @"the stage it failed is FinishShader's too");
}

- (void)testAStageWithoutAnImageIsTurnedOff {
    UDShaderParser *parser = [self parse:@"{\n\t{\n\t\trgbGen identity\n\t}\n}\n"];
    XCTAssertFalse(parser.defaulted);
    XCTAssertFalse(parser.stages[0].active);
    XCTAssertEqualObjects([self messagesOf:parser], @[@"Shader textures/ud_test/shader has a stage with no image"]);
}

- (void)testAValueEndsAtItsLine {
    // COM_ParseExt( text, qfalse ) stops at a line's end
    UDShaderParser *parser = [self parse:@"{\n\t{\n\t\tmap $whiteimage\n\t\trgbGen wave sin 0 1\n\t\tdepthWrite\n\t}\n}\n"];
    XCTAssertFalse(parser.defaulted);
    XCTAssertEqualObjects([self messagesOf:parser],
                          @[@"missing waveform parm in shader 'textures/ud_test/shader'"]);
    XCTAssertEqual(parser.problems.firstObject.line, 5, @"on the line it found the next token on");
    XCTAssertEqual(parser.stages[0].stateBits & UDShaderGLSDepthMaskTrue, UDShaderGLSDepthMaskTrue);
}

- (void)testAShortSunReadsOnAsTheEngineDoes {
    // q3map_sun reads six values without looking; a line short of them goes
    // on into the next, and SkipRestOfLine then skips the rest of that.
    UDShaderParser *parser = [self parse:
        @"{\n\tq3map_sun 1 1 1 100 45\n\t{ map $whiteimage }\n\tsurfaceparm nodraw\n}\n"];
    XCTAssertTrue(parser.hasSun);
    XCTAssertTrue(parser.defaulted, @"its stage was skipped: no stages");
    XCTAssertEqual(parser.stages.count, 0u);
    XCTAssertEqual(parser.surfaceFlags, 0x80);
}

- (void)testTooManyTcModsDropTheLoad {
    UDShaderParser *parser = [self parse:
        @"{\n\t{\n\t\tmap $whiteimage\n"
         "\t\ttcMod scale 1 1\n\t\ttcMod scale 1 1\n\t\ttcMod scale 1 1\n\t\ttcMod scale 1 1\n\t\ttcMod scale 1 1\n"
         "\t}\n}\n"];
    XCTAssertTrue(parser.defaulted);
    XCTAssertEqualObjects([self messagesOf:parser], @[@"too many tcMod stages in shader 'textures/ud_test/shader'"]);
    XCTAssertTrue(parser.problems.firstObject.isError, @"ri.Error( ERR_DROP ): the engine drops the load");
}

- (void)testDeformsAndTheirLimit {
    UDShaderParser *parser = [self parse:
        @"{\n\tdeformVertexes wave 100 sin 3 2 0 0.5\n\tdeformVertexes autosprite\n"
         "\tdeformVertexes text3\n\tdeformVertexes autosprite2\n\t{\n\t\tmap $whiteimage\n\t}\n}\n"];
    XCTAssertEqual(parser.numDeforms, 3);
    XCTAssertEqual(parser.deforms[0].deformation, UDShaderDeformWave);
    XCTAssertEqualWithAccuracy(parser.deforms[0].deformationSpread, 0.01f, 1e-6);
    XCTAssertEqual(parser.deforms[0].deformationWave.func, UDShaderGenFuncSin);
    XCTAssertEqual(parser.deforms[1].deformation, UDShaderDeformAutosprite);
    XCTAssertEqual(parser.deforms[2].deformation, UDShaderDeformText0 + 3);
    XCTAssertEqualObjects([self messagesOf:parser], @[@"MAX_SHADER_DEFORMS in 'textures/ud_test/shader'"]);
    XCTAssertFalse(parser.defaulted);

    // the fourth returns before its parameters: ParseShader reads on from them
    UDShaderParser *bulge = [self parse:
        @"{\n\tdeformVertexes autosprite\n\tdeformVertexes autosprite\n\tdeformVertexes autosprite\n"
         "\tdeformVertexes bulge 1 2 3\n\t{\n\t\tmap $whiteimage\n\t}\n}\n"];
    XCTAssertTrue(bulge.defaulted);
    XCTAssertEqualObjects([self messagesOf:bulge].lastObject,
                          @"unknown general shader parameter '1' in 'textures/ud_test/shader'");
}

- (void)testJediAcademysCommentsAreItsOwn {
    NSString *text = @"{\n# a comment, to Jedi Academy\n\t{\n\t\tmap $whiteimage\n\t}\n}\n";
    XCTAssertFalse([self parse:text game:UDGameTypeJediAcademy files:nil].defaulted);
    XCTAssertTrue([self parse:text game:UDGameTypeQuake3 files:nil].defaulted, @"to ioq3, an unknown parameter");
}

- (void)testRTCWsKeywords {
    UDShaderParser *parser = [self parse:
        @"{\n"
         "\tpicmip2\n"
         "\tnofog\n"
         "\tsurfaceparm slag\n"
         "\tsurfaceparm woodsteps\n"
         "\tskyfogvars ( 0.5 0.5 1 ) 0.25\n"
         "\twaterfogvars ( 0 0.25 0.5 ) 1024\n"
         "\t{\n"
         "\t\tmap16 textures/ud_test/small.tga\n"
         "\t\tmap32 textures/ud_test/big.tga\n"
         "\t\tmapcomp textures/ud_test/packed.tga\n"
         "\t\tfog on\n"
         "\t\talphaGen normalzfade 0.5\n"
         "\t\ttcGen firerisenv\n"
         "\t\ttcMod swap\n"
         "\t}\n"
         "\t{\n"
         "\t\tanimmapnocomp 4 textures/ud_test/f1.tga textures/ud_test/f2.tga\n"
         "\t\tblendfunc blend\n"
         "\t}\n"
         "}\n" game:UDGameTypeRTCW files:nil];
    XCTAssertFalse(parser.defaulted, @"%@", [self messagesOf:parser]);
    XCTAssertEqual(parser.problems.count, 0u, @"%@", [self messagesOf:parser]);
    XCTAssertTrue(parser.characterMip);
    XCTAssertTrue(parser.noFog);
    XCTAssertEqual(parser.contentFlags, 16, @"slag is RTCW's slime");
    XCTAssertEqual(parser.surfaceFlags, 0x40000, @"woodsteps");
    XCTAssertEqualObjects(parser.skyFog, (@[@0.5, @0.5, @1, @0.25]));
    XCTAssertEqualObjects(parser.waterFogColor, @"0 1024 1.1 0.000000 0.250000 0.500000 200");

    UDShaderStageInfo *stage = parser.stages[0];
    XCTAssertEqualObjects(stage.imageNames, @[@"textures/ud_test/big.tga"],
                          @"24 bits of color, no compression: map32's");
    XCTAssertTrue(stage.isFogged);
    XCTAssertEqual(stage.alphaGen, UDShaderAlphaGenNormalZFade);
    XCTAssertEqual(stage.constantColor[3], 127);
    XCTAssertEqualWithAccuracy(stage.zFadeBounds[0], -1.0f, 1e-6);
    XCTAssertEqual(stage.tcGen, UDShaderTexCoordGenFireRiseEnvMapped);
    XCTAssertEqual(stage.texMods[0].type, UDShaderTexModSwap);
    XCTAssertEqualObjects(parser.stages[1].imageNames, (@[@"textures/ud_test/f1.tga", @"textures/ud_test/f2.tga"]));

    UDShaderParser *quake3 = [self parse:@"{\n\tpicmip2\n\t{\n\t\tmap $whiteimage\n\t}\n}\n"];
    XCTAssertTrue(quake3.defaulted, @"Quake 3 has no picmip2");
}

- (void)testRTCWAnimatesSixteenFrames {
    NSMutableString *frames = [NSMutableString string];
    for (int i = 0; i < 17; i++) [frames appendFormat:@" textures/ud_test/f%d.tga", i];
    NSString *text = [NSString stringWithFormat:@"{\n\t{\n\t\tanimMap 10%@\n\t}\n}\n", frames];
    XCTAssertEqual([self parse:text game:UDGameTypeRTCW files:nil].stages[0].imageNames.count, 16u);
    UDShaderParser *quake3 = [self parse:text];
    XCTAssertEqual(quake3.stages[0].imageNames.count, 8u);
    XCTAssertEqualObjects([self messagesOf:quake3],
                          @[@"ignoring excess images for 'animMap' (found 17, max is 8) in shader 'textures/ud_test/shader'"]);
}

/// Every retail shader parses; the counts are what the port makes of them
/// (a change in them is a change in the port).
- (void)testJediAcademysKeywords {
    UDShaderParser *parser = [self parse:
        @"{\n"
         "\tmaterial solidmetal\n"
         "\tsurfaceparm nonsolid\n"
         "\tsurfaceparm water\n"
         "\tsurfaceparm sky\n"
         "\tsun 1 0 0 100 0 90\n"
         "\tsurfacelight 300\n"
         "\tlightColor ( 1 1 1 )\n"
         "\tdeform autosprite\n"
         "\tnoglfog\n"
         "\tnoTC\n"
         "\tsort inside\n"
         "\t{\n"
         "\t\tmap textures/ud_test/grass.tga\n"
         "\t\tglow\n"
         "\t\tsurfaceSprites vertical 16 24 0.5 256\n"
         "\t\tssVariance 1 2\n"
         "\t\tssWind 0.75\n"
         "\t\tssFaceup\n"
         "\t\talphaFunc GE192\n"
         "\t\tdepthFunc disable\n"
         "\t\talphaGen dot\n"
         "\t\trgbGen lightingDiffuseEntity\n"
         "\t}\n"
         "\t{\n"
         "\t\tclampanimMap 5 textures/ud_test/f1 textures/ud_test/f2\n"
         "\t\tblendFunc GL_ONE GL_ONE\n"
         "\t\trgbGen wave random 0 1 0 1\n"
         "\t}\n"
         "\t{\n"
         "\t\toneshotanimMap 5 textures/ud_test/f1\n"
         "\t\tblendFunc filter\n"
         "\t}\n"
         "}\n" game:UDGameTypeJediAcademy files:nil];
    XCTAssertFalse(parser.defaulted, @"%@", [self messagesOf:parser]);
    XCTAssertEqual(parser.problems.count, 0u, @"%@", [self messagesOf:parser]);
    XCTAssertEqual(parser.surfaceFlags, 0x2000 | 3, @"sky, and solidmetal in the material bits");
    XCTAssertEqual((unsigned)parser.contentFlags, 0x8004u, @"opaque, water: the solid bit cleared");
    XCTAssertTrue(parser.hasSun);
    XCTAssertEqual(parser.sunSurfaceLight, 300);
    XCTAssertEqual(parser.numDeforms, 1);
    XCTAssertEqual(parser.deforms[0].deformation, UDShaderDeformAutosprite);
    XCTAssertTrue(parser.noTC);
    XCTAssertTrue(parser.hasGlow);
    XCTAssertEqual((int)parser.sort, UDShaderSortJKAInside);

    UDShaderStageInfo *grass = parser.stages[0];
    XCTAssertTrue(grass.glow);
    XCTAssertEqual(grass.imageFlags, UDShaderImageFlagMipmap | UDShaderImageFlagPicmip | UDShaderImageFlagNoCompression);
    const UDShaderSurfaceSprite *ss = grass.surfaceSprite;
    XCTAssertTrue(ss != NULL);
    if (ss != NULL) {
        XCTAssertEqual(ss->surfaceSpriteType, UDShaderSurfaceSpriteVertical);
        XCTAssertEqualWithAccuracy(ss->width, 16.0f, 1e-6);
        XCTAssertEqualWithAccuracy(ss->height, 24.0f, 1e-6);
        XCTAssertEqualWithAccuracy(ss->density, 0.5f, 1e-6);
        XCTAssertEqualWithAccuracy(ss->fadeDist, 256.0f, 1e-6);
        XCTAssertEqualWithAccuracy(ss->fadeMax, 256.0f * 1.33f, 1e-3);
        XCTAssertEqualWithAccuracy(ss->variance[1], 2.0f, 1e-6);
        XCTAssertEqualWithAccuracy(ss->wind, 0.75f, 1e-6);
        XCTAssertEqualWithAccuracy(ss->windIdle, 0.75f, 1e-6, @"ssWind sets the idle wind too");
        XCTAssertEqual(ss->facing, UDShaderSurfaceSpriteFacingUp);
        XCTAssertEqualWithAccuracy(ss->fxDuration, 1000.0f, 1e-6);
    }
    XCTAssertEqual(grass.stateBits, UDShaderGLSAtestGEC0 | UDShaderGLSDepthTestDisable | UDShaderGLSDepthMaskTrue);
    XCTAssertEqual(grass.alphaGen, UDShaderAlphaGenDot);
    XCTAssertEqual(grass.rgbGen, UDShaderColorGenLightingDiffuseEntity);
    XCTAssertEqual(grass.glFogColorOverride, UDShaderGLFogOverrideNone);

    UDShaderStageInfo *frames = parser.stages[1];
    XCTAssertEqualObjects(frames.imageNames, (@[@"textures/ud_test/f1", @"textures/ud_test/f2"]));
    XCTAssertEqual(frames.imageFlags, UDShaderImageFlagMipmap | UDShaderImageFlagPicmip | UDShaderImageFlagNoCompression
                                      | UDShaderImageFlagClampToEdge);
    XCTAssertFalse(frames.oneShotAnimMap);
    XCTAssertEqual(frames.rgbWave.func, UDShaderGenFuncRandom);
    XCTAssertEqual(frames.glFogColorOverride, UDShaderGLFogOverrideBlack, @"GL_ONE GL_ONE");
    XCTAssertTrue(parser.stages[2].oneShotAnimMap);
    XCTAssertEqual(parser.stages[2].glFogColorOverride, UDShaderGLFogOverrideBlack, @"a filter");
    XCTAssertTrue(parser.stages[1].surfaceSprite == NULL);

    XCTAssertTrue([self parse:@"{\n\tmaterial solidmetal\n\t{\n\t\tmap $whiteimage\n\t}\n}\n"].defaulted,
                  @"Quake 3 has no material");
}

- (void)testJediAcademysSurfaceSpritesWarn {
    UDShaderParser *parser = [self parse:
        @"{\n"
         "\t{\n"
         "\t\tmap $whiteimage\n"
         "\t\tsurfaceSprites flattened 8 8 1 16\n"
         "\t\tssFXWeather\n"
         "\t\tssBogus 1\n"
         "\t}\n"
         "}\n" game:UDGameTypeJediAcademy files:nil];
    XCTAssertFalse(parser.defaulted);
    XCTAssertEqualObjects([self messagesOf:parser], (@[
        @"surfaceSprites: the fade distance must be at least 32, not 16; this stage gets no sprites (shader 'textures/ud_test/shader')",
        @"ssFXWeather applies only to effect sprites, so it is ignored (shader 'textures/ud_test/shader')",
        @"'ssBogus' is not a surface sprite option, so it is ignored (shader 'textures/ud_test/shader')"]));
    XCTAssertTrue(parser.stages[0].surfaceSprite != NULL, @"an ss keyword makes the sprite, zeroed");

    UDShaderParser *clamped = [self parse:@"{\n\t{\n\t\tclampanimMap\n\t}\n}\n" game:UDGameTypeJediAcademy files:nil];
    XCTAssertTrue(clamped.defaulted);
    XCTAssertEqualObjects([self messagesOf:clamped],
                          (@[@"missing parameter for 'animMap' keyword in shader 'textures/ud_test/shader'",
                             @"Shader textures/ud_test/shader has a stage with no image"]),
                          @"clampanimMap's message names animMap, as the engine's does; the stage it failed is active");
}

- (void)testJediAcademysSky {
    UDShaderParser *parser = [self parse:@"{\n\tskyparms env/ud_test 0\n}\n" game:UDGameTypeJediAcademy
                                   files:@[@"env/ud_test_rt.jpg", @"env/ud_test_bk.png"]];
    XCTAssertFalse(parser.defaulted);
    XCTAssertTrue(parser.isSky);
    XCTAssertEqualObjects(parser.skyOuterbox, (@[@"env/ud_test_rt", @"env/ud_test_rt", @"env/ud_test_bk",
                                                 @"env/ud_test_bk", @"env/ud_test_bk", @"env/ud_test_bk"]),
                          @"rt lf bk ft up dn, a face not found the one before");
    XCTAssertNil(parser.skyInnerbox);
    XCTAssertEqualObjects([self messagesOf:parser],
                          @[@"skyParms: Jedi Academy draws no inner box, so the third value is ignored (shader 'textures/ud_test/shader')"],
                          @"no inner box, even a missing one");
    XCTAssertEqual((int)parser.sort, UDShaderSortJKAEnvironment);
}

- (void)testJediAcademysSurfaceParametersAndMaterials {
    UDShaderParser *parser = [self parse:
        @"{\n"
         "\tsurfaceparm playerclip\n"
         "\tsurfaceparm trans\n"
         "\tsurfaceparm forcefield\n"
         "\tsurfaceparm bogus\n"
         "\tq3map_material Concrete\n"
         "\tmaterial nothing\n"
         "\t{\n\t\tmap $whiteimage\n\t}\n"
         "}\n" game:UDGameTypeJediAcademy files:nil];
    XCTAssertFalse(parser.defaulted, @"%@", [self messagesOf:parser]);
    XCTAssertEqual(parser.problems.count, 0u, @"an unknown name says nothing: %@", [self messagesOf:parser]);
    XCTAssertEqual((unsigned)parser.contentFlags, 0x80000010u, @"playerclip clears solid and opaque; trans");
    XCTAssertEqual(parser.surfaceFlags, 0x10000 | 11, @"forcefield, and concrete's number");
    XCTAssertEqual([UDShaderParser surfaceParmNamesForGame:UDGameTypeJediAcademy].count, 31u);
    XCTAssertEqualObjects([UDShaderParser surfaceParmNamesForGame:UDGameTypeJediAcademy].firstObject, @"nonsolid");

    UDShaderParser *nameless = [self parse:@"{\n\tmaterial\n\t{\n\t\tmap $whiteimage\n\t}\n}\n" game:UDGameTypeJediAcademy files:nil];
    XCTAssertEqualObjects([self messagesOf:nameless], @[@"material needs a material name (shader 'textures/ud_test/shader')"]);
}

- (void)testJediAcademysSortWords {
    NSString *format = @"{\n\tsort %@\n\t{\n\t\tmap $whiteimage\n\t}\n}\n";
    NSDictionary<NSString *, NSNumber *> *sorts = @{ @"mid_inside": @8, @"MIDDLE": @9, @"mid_outside": @10,
                                                     @"outside": @11, @"additive": @15, @"nearest": @21, @"5.5": @5.5 };
    for (NSString *word in sorts) {
        UDShaderParser *parser = [self parse:[NSString stringWithFormat:format, word] game:UDGameTypeJediAcademy files:nil];
        XCTAssertEqualWithAccuracy(parser.sort, sorts[word].floatValue, 1e-6, @"%@", word);
    }
    UDShaderParser *quake3 = [self parse:[NSString stringWithFormat:format, @"middle"]];
    XCTAssertEqual((int)quake3.sort, UDShaderSortOpaque, @"to Quake 3 a number, atof's 0: then opaque");
}

- (void)testJediAcademysSurfaceSpriteValues {
    UDShaderParser *parser = [self parse:
        @"{\n"
         "\t{\n"
         "\t\tmap $whiteimage\n"
         "\t\tssWindidle 3\n"
         "\t\tsurfaceSprites effect 4 8 2 100\n"
         "\t\tssFXDuration 500\n"
         "\t\tssFXGrow 1 2\n"
         "\t\tssFXAlphaRange 0.5 2\n"
         "\t\tssFXWeather\n"
         "\t\tssHangdown\n"
         "\t\tssAnyangle\n"
         "\t\tssFademax 50\n"
         "\t\tssVertskew\n"
         "\t}\n"
         "\t{\n"
         "\t\tmap $whiteimage\n"
         "\t\tsurfaceSprites grass 4 8 2 100\n"
         "\t\tsurfaceSprites vertical 4 0 2 100\n"
         "\t\tsurfaceSprites vertical 4 8\n"
         "\t}\n"
         "}\n" game:UDGameTypeJediAcademy files:nil];
    XCTAssertFalse(parser.defaulted);
    NSString *shader = @" (shader 'textures/ud_test/shader')";
    XCTAssertEqualObjects([self messagesOf:parser], (@[
        [@"ssFXAlphaRange: 2 is not allowed (it must be from 0 to 1), so it is ignored" stringByAppendingString:shader],
        [@"ssAnyangle: the sprites already face another way, so this is ignored" stringByAppendingString:shader],
        [@"ssFademax: 50 is not allowed (it must be above the fade distance 100), so it is ignored" stringByAppendingString:shader],
        [@"ssVertskew is missing a value, so the rest of it is ignored" stringByAppendingString:shader],
        [@"surfaceSprites: 'grass' is not a sprite type (vertical, oriented, effect or flattened); this stage gets no sprites" stringByAppendingString:shader],
        [@"surfaceSprites: the height must be above 0, not 0; this stage gets no sprites" stringByAppendingString:shader],
        [@"surfaceSprites needs a type, a width, a height, a density and a fade distance; this stage gets no sprites" stringByAppendingString:shader]]));

    const UDShaderSurfaceSprite *ss = parser.stages[0].surfaceSprite;
    XCTAssertTrue(ss != NULL);
    if (ss != NULL) {
        XCTAssertEqual(ss->surfaceSpriteType, UDShaderSurfaceSpriteWeatherFX, @"ssFXWeather on effect sprites");
        XCTAssertEqualWithAccuracy(ss->windIdle, 0.0f, 1e-6, @"surfaceSprites sets the defaults over what came before");
        XCTAssertEqualWithAccuracy(ss->fadeMax, 133.0f, 1e-3);
        XCTAssertEqualWithAccuracy(ss->fxDuration, 500.0f, 1e-6);
        XCTAssertEqualWithAccuracy(ss->fxGrow[0], 1.0f, 1e-6);
        XCTAssertEqualWithAccuracy(ss->fxGrow[1], 2.0f, 1e-6);
        XCTAssertEqualWithAccuracy(ss->fxAlphaStart, 0.5f, 1e-6, @"the first value is kept");
        XCTAssertEqualWithAccuracy(ss->fxAlphaEnd, 0.0f, 1e-6);
        XCTAssertEqual(ss->facing, UDShaderSurfaceSpriteFacingDown);
    }
    XCTAssertTrue(parser.stages[1].surfaceSprite == NULL, @"no sprites when surfaceSprites is wrong");
}

- (void)testJediAcademysStagesAsItFinishesThem {
    UDShaderParser *parser = [self parse:
        @"{\n"
         "\t{\n\t\tmap $lightmap\n\t\tblendFunc GL_DST_COLOR GL_ZERO\n\t}\n"
         "\t{\n\t\tmap $whiteimage\n\t}\n"
         "\t{\n\t\tmap $whiteimage\n\t\tblendFunc GL_ONE GL_ONE_MINUS_SRC_COLOR\n\t}\n"
         "\t{\n\t\tmap $whiteimage\n\t\tblendFunc blend\n\t}\n"
         "}\n" game:UDGameTypeJediAcademy files:nil];
    XCTAssertFalse(parser.defaulted);
    XCTAssertEqual(parser.stages[0].glFogColorOverride, UDShaderGLFogOverrideWhite, @"a lightmap that multiplies");
    XCTAssertEqual(parser.stages[1].glFogColorOverride, UDShaderGLFogOverrideWhite, @"no blend after the first");
    XCTAssertEqual(parser.stages[2].glFogColorOverride, UDShaderGLFogOverrideBlack);
    XCTAssertEqual(parser.stages[3].glFogColorOverride, UDShaderGLFogOverrideNone);
    XCTAssertEqual(parser.stages[1].rgbGen, UDShaderColorGenIdentity, @"Jedi Academy: identity when it does not blend");
    XCTAssertEqual(parser.stages[3].rgbGen, UDShaderColorGenIdentityLighting);
    XCTAssertEqual([self parse:@"{\n\t{\n\t\tmap $whiteimage\n\t}\n}\n"].stages[0].rgbGen, UDShaderColorGenIdentityLighting,
                   @"Quake 3: identity lighting");

    UDShaderParser *lit = [[UDShaderParser alloc] initWithText:@"{\n\t{\n\t\tmap $whiteimage\n\t\trgbGen lightingDiffuseEntity\n\t}\n}\n"
                                                          name:@"textures/ud_test/shader" lightmapIndex:0 mipRawImage:YES
                                                          game:UDGameTypeJediAcademy fileSystem:nil];
    XCTAssertFalse(lit.defaulted, @"reading goes on");
    XCTAssertEqual(lit.problems.count, 1u);
    XCTAssertTrue(lit.problems.firstObject.isError);
    XCTAssertEqualObjects(lit.problems.firstObject.message,
                          @"rgbGen lightingDiffuseEntity is for models, and this shader has a lightmap (shader 'textures/ud_test/shader')");
    XCTAssertEqual(lit.stages[0].rgbGen, UDShaderColorGenLightingDiffuseEntity);
}

- (void)testJediAcademysNoTCIsForWhatComesAfter {
    UDShaderParser *parser = [self parse:
        @"{\n"
         "\t{\n\t\tmap textures/ud_test/a\n\t}\n"
         "\tnoTC\n"
         "\t{\n\t\tmap textures/ud_test/b\n\t}\n"
         "}\n" game:UDGameTypeJediAcademy files:nil];
    XCTAssertEqual(parser.stages[0].imageFlags & UDShaderImageFlagNoCompression, 0);
    XCTAssertEqual(parser.stages[1].imageFlags & UDShaderImageFlagNoCompression, UDShaderImageFlagNoCompression);
}

- (void)testJediAcademysSortsAreItsNumbers {
    NSString *additive = @"{\n\t{\n\t\tmap $whiteimage\n\t\tblendFunc add\n\t}\n}\n";
    XCTAssertEqual((int)[self parse:additive game:UDGameTypeJediAcademy files:nil].sort, UDShaderSortJKABlend1,
                   @"GL_ONE GL_ONE comes a bit later");
    XCTAssertEqual((int)[self parse:additive].sort, UDShaderSortBlend0);
    NSString *fog = @"{\n\tsurfaceparm fog\n}\n";
    XCTAssertEqual((int)[self parse:fog game:UDGameTypeJediAcademy files:nil].sort, UDShaderSortJKAFog);
    XCTAssertEqual((int)[self parse:fog].sort, UDShaderSortFog);
    NSString *sorted = @"{\n\tsort underwater\n\t{\n\t\tmap $whiteimage\n\t}\n}\n";
    XCTAssertEqual((int)[self parse:sorted game:UDGameTypeJediAcademy files:nil].sort, UDShaderSortJKAUnderwater);
    XCTAssertEqual((int)[self parse:sorted].sort, UDShaderSortUnderwater);
}

- (void)testJediAcademysImagesAreItsLoaders {
    NSArray *files = @[@"textures/ud_test/b.png", @"video/ud_test.roq"];
    NSString *text = @"{\n\t{\n\t\tmap textures/ud_test/b.bar\n\t}\n\t{\n\t\tmap *WHITE.tga\n\t}\n"
                      "\t{\n\t\tvideoMap ud_test\n\t}\n}\n";
    UDShaderParser *parser = [self parse:text game:UDGameTypeJediAcademy files:files];
    XCTAssertFalse(parser.defaulted, @"%@", [self messagesOf:parser]);
    XCTAssertEqualObjects(parser.stages[0].imageNames, @[@"textures/ud_test/b.bar"], @"found as b.png");
    XCTAssertEqualObjects(parser.stages[1].imageNames, @[@"*WHITE.tga"], @"a built-in image by its mapping name");
    XCTAssertTrue(parser.stages[2].isVideoMap, @"a .roq by default");

    UDShaderParser *quake3 = [self parse:text game:UDGameTypeQuake3 files:files];
    XCTAssertTrue(quake3.defaulted);
    XCTAssertEqualObjects([self messagesOf:quake3],
                          (@[@"R_FindImageFile could not find 'textures/ud_test/b.bar' in shader 'textures/ud_test/shader'",
                             @"Shader textures/ud_test/shader has a stage with no image"]),
                          @"ioq3 looks for b.bar.tga and the like");

    UDShaderParser *noVideo = [self parse:@"{\n\t{\n\t\tvideoMap ud_test\n\t}\n}\n" game:UDGameTypeJediAcademy files:@[]];
    XCTAssertEqualObjects([self messagesOf:noVideo],
                          @[@"Shader textures/ud_test/shader has a stage with no image"],
                          @"a video not found says nothing itself");
}

- (void)testJediAcademyAnimatesThirtyTwoFrames {
    NSMutableString *frames = [NSMutableString string];
    for (int i = 0; i < 33; i++) [frames appendFormat:@" textures/ud_test/f%d.tga", i];
    NSString *text = [NSString stringWithFormat:@"{\n\t{\n\t\tanimMap 10%@\n\t}\n}\n", frames];
    UDShaderParser *parser = [self parse:text game:UDGameTypeJediAcademy files:nil];
    XCTAssertEqual(parser.stages[0].imageNames.count, 32u);
    XCTAssertEqual(parser.problems.count, 0u, @"the frames past 32 go without a word");
}

- (void)testTheRetailShadersParse {
    NSDictionary *env = [[NSProcessInfo processInfo] environment];
    NSArray *cases = @[
        @[@"quake3", @"quake-iii-arena", @"UD_QUAKE3_PATH", @"baseq3", @""],
        @[@"quake3", @"quake-iii-arena", @"UD_QUAKE3_PATH", @"baseq3", @"missionpack"],
        @[@"rtcw", @"Return to Castle Wolfenstein", @"UD_RTCW_PATH", @"main", @""],
        @[@"jka", @"Jedi Academy", @"UD_JKA_PATH", @"base", @""],
    ];
    for (NSArray *c in cases) {
        NSString *install = env[c[2]] ?: [@"/Volumes/ExtraSSD/games" stringByAppendingPathComponent:c[1]];
        NSString *gamedir = nil;
        for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:install error:NULL]) {
            if ([name caseInsensitiveCompare:c[3]] == NSOrderedSame) gamedir = name;
        }
        if (gamedir == nil) {
            NSLog(@"no %@ install at %@ (set %@); not checked", c[0], install, c[2]);
            continue;
        }
        NSString *save = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
        UDGameWorkspace *workspace = [[UDGameWorkspace alloc] initWithDictionary:@{
            @"game": c[0], @"gamedir": gamedir, @"fs_basepath": install, @"fs_savepath": save,
            @"fs_cdpath": @"", @"fs_game": c[4], @"fs_caseSensitiveOS": @NO
        } rootDirectory:install];
        NSError *error = nil;
        XCTAssertTrue([workspace startup:&error], @"%@: %@", c, error);
        NSUInteger count = 0, defaulted = 0, warned = 0, fixed = 0;
        NSCountedSet<NSString *> *messages = [NSCountedSet set];
        for (idDeclBase *decl in [workspace.declManager declsOfType:DECL_SHADER]) {
            NSMutableData *text = [NSMutableData dataWithLength:[decl textLength] + 1];
            [decl text:text];
            UDShaderParser *parser = [[UDShaderParser alloc] initWithText:[NSString stringWithUTF8String:text.bytes]
                                                                     name:[decl name]
                                                                     game:workspace.game
                                                               fileSystem:workspace.fileSystem];
            count++;
            // the two retail shaders the game knows by their text's hash, and fixes
            if (workspace.game == UDGameTypeJediAcademy && [[decl name] isEqualToString:@"gfx/2d/wedge"]) {
                XCTAssertEqual(parser.stages[0].stateBits & (UDShaderGLSSrcBlendBits | UDShaderGLSDstBlendBits),
                               UDShaderGLSSrcBlendSrcAlpha | UDShaderGLSDstBlendOneMinusSrcAlpha, @"the wedge's blend fixed");
                fixed++;
            }
            if (workspace.game == UDGameTypeJediAcademy && [[decl name] isEqualToString:@"gfx/menus/radar/arrow_w"]) {
                XCTAssertEqual(parser.stages[0].rgbGen, UDShaderColorGenVertex, @"the arrow's rgbGen fixed");
                fixed++;
            }
            if (parser.defaulted) defaulted++;
            if (parser.problems.count > 0) warned++;
            for (UDDeclTextProblem *problem in parser.problems) {
                // UD_SHADER_TRACE=1: each message whole
                [messages addObject:getenv("UD_SHADER_TRACE") ? problem.message
                                                              : [problem.message componentsSeparatedByString:@"'"].firstObject];
            }
        }
        NSLog(@"%@ %@: %lu shaders, %lu defaulted, %lu with warnings", c[0], c[4],
              (unsigned long)count, (unsigned long)defaulted, (unsigned long)warned);
        for (NSString *message in messages) {
            NSLog(@"  %lu × %@", (unsigned long)[messages countForObject:message], message);
        }
        XCTAssertGreaterThan(count, 0u);
        if (workspace.game == UDGameTypeJediAcademy) {
            XCTAssertEqual(fixed, 2u, @"the wedge and the arrow are there");
        }
        [workspace shutdown];
        [[NSFileManager defaultManager] removeItemAtPath:save error:NULL];
    }
}

@end
