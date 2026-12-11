/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuPaintingTests — Team Arena's menus painted, as ported (ui_shared.c's
 * Window_Paint, Item_Paint, Menu_Paint; ui_main.c's Text_Paint and the
 * display context's pictures): the renderer's calls they make, recorded;
 * and the renderer itself drawing them (R_FindShader's 2D shaders,
 * RE_RegisterFont's fonts, RB_StretchPic's quads).
 */

#import <XCTest/XCTest.h>
#import "UDMenuDisplay.h"
#import "UDMenuFontInfo.h"
#import "UDMenuPainting.h"
#import "UDMenuRenderer.h"
#import "UDMenuTestFiles.h"
#import "UDShaderParser.h"
#import "UDSoftwareRenderer.h"
#import "UDImageProgram.h"
#import "UDGameWorkspace.h"
#import "idFileSystem.h"

#pragma mark - A font

/// A fonts/fontImage_N.dat of the test's own: glyph i @c 6 + i % 4 wide
/// (xSkip), its picture 8 × 12, its top 8, its height 10 + i % 3, its
/// shader "fonts/ud_glyphs"; the glyph scale 0.5.
static NSData *UDMenuTestFontData(void) {
    NSMutableData *data = [NSMutableData data];
    void (^putInt)(int32_t) = ^(int32_t v) {
        uint8_t b[4] = { (uint8_t)v, (uint8_t)(v >> 8), (uint8_t)(v >> 16), (uint8_t)(v >> 24) };
        [data appendBytes:b length:4];
    };
    void (^putFloat)(float) = ^(float f) {
        int32_t v;
        memcpy(&v, &f, 4);
        putInt(v);
    };
    for (int i = 0; i < 256; i++) {
        putInt(10 + i % 3);         // height
        putInt(8);                  // top
        putInt(0);                  // bottom
        putInt(0);                  // pitch
        putInt(6 + i % 4);          // xSkip
        putInt(8);                  // imageWidth
        putInt(12);                 // imageHeight
        putFloat((i % 16) / 16.0f); // s
        putFloat((i / 16) / 16.0f); // t
        putFloat((i % 16 + 1) / 16.0f);
        putFloat((i / 16 + 1) / 16.0f);
        putInt(0);                  // glyph
        char shaderName[32] = "fonts/ud_glyphs";
        [data appendBytes:shaderName length:32];
    }
    putFloat(0.5f);
    char name[64] = "fonts/fontImage_16.dat";
    [data appendBytes:name length:64];
    return data;
}

#pragma mark - The renderer, recorded

/// A call to the renderer: a picture (its rect, texture coordinates, shader
/// and the color it is drawn in).
@interface UDMenuTestPicture : NSObject
@property (nonatomic) float x, y, w, h, s1, t1, s2, t2;
@property (nonatomic, copy) NSString *shader;
@property (nonatomic) float r, g, b, a;
@end

@implementation UDMenuTestPicture
- (NSString *)description {
    return [NSString stringWithFormat:@"%@ (%g %g %g %g) st (%g %g %g %g) color (%g %g %g %g)", self.shader,
            self.x, self.y, self.w, self.h, self.s1, self.t1, self.s2, self.t2, self.r, self.g, self.b, self.a];
}
@end

/// A renderer that records the pictures drawn; a shader's handle is its
/// name ("" for 0), its fonts the test's.
@interface UDMenuTestRenderer : NSObject <UDMenuRendering>
@property (nonatomic, strong) NSMutableArray<UDMenuTestPicture *> *pictures;
@property (nonatomic, strong) NSMutableArray<NSString *> *fontsRegistered;
@end

@implementation UDMenuTestRenderer {
    float color[4];
}
- (instancetype)init {
    self = [super init];
    if (self) {
        _pictures = [NSMutableArray array];
        _fontsRegistered = [NSMutableArray array];
        color[0] = color[1] = color[2] = color[3] = 1;
    }
    return self;
}
- (id)registerShaderNoMip:(NSString *)name {
    return name.length ? name : nil;
}
- (UDMenuFontInfo *)registerFont:(NSString *)fontName pointSize:(int)pointSize {
    [self.fontsRegistered addObject:[NSString stringWithFormat:@"%@ %d", fontName, pointSize]];
    UDMenuFontInfo *font = [[UDMenuFontInfo alloc] initWithData:UDMenuTestFontData() name:@"fonts/fontImage_16.dat"];
    for (int i = 0; i < UD_GLYPHS_PER_FONT; i++) [font setShader:[font shaderNameOfGlyph:i] ofGlyph:i];
    return font;
}
- (void)setColor:(const float *)rgba {
    if (rgba) memcpy(color, rgba, sizeof(color));
    else color[0] = color[1] = color[2] = color[3] = 1;
}
- (void)drawStretchPicX:(float)x y:(float)y w:(float)w h:(float)h s1:(float)s1 t1:(float)t1 s2:(float)s2 t2:(float)t2 shader:(id)shader {
    UDMenuTestPicture *picture = [[UDMenuTestPicture alloc] init];
    picture.x = x; picture.y = y; picture.w = w; picture.h = h;
    picture.s1 = s1; picture.t1 = t1; picture.s2 = s2; picture.t2 = t2;
    picture.shader = shader ?: @"";
    picture.r = color[0]; picture.g = color[1]; picture.b = color[2]; picture.a = color[3];
    [self.pictures addObject:picture];
}
@end

#pragma mark - The tests

static NSString *const UDMenuPaintDefs =
    @"#define ITEM_TYPE_TEXT 0\n"
    @"#define ITEM_TYPE_MULTI 12\n"
    @"#define WINDOW_STYLE_FILLED 1\n"
    @"#define WINDOW_BORDER_FULL 1\n"
    @"#define ITEM_TEXTSTYLE_SHADOWED 3\n";

@interface UDMenuPaintingTests : XCTestCase
@end

@implementation UDMenuPaintingTests {
    UDMenuDisplay *_display;
    UDMenuTestRenderer *_renderer;
}

/// The display of a menu file of @a body (the menuDef's keywords and items),
/// its font the test's, the renderer recording.
- (UDMenu *)menuOf:(NSString *)body {
    UDMenuTestFiles *files = [[UDMenuTestFiles alloc] init];
    files.files = @{ @"ui/menudef.h": UDMenuPaintDefs };
    _display = [[UDMenuDisplay alloc] initWithFileSystem:files module:UDMenuModuleUI];
    NSString *text = [NSString stringWithFormat:@"#include \"ui/menudef.h\"\n{\n assetGlobalDef { font \"fonts/ud\" 16 }\n menuDef {\n name \"ud\"\n %@\n }\n}\n", body];
    NSArray<UDMenu *> *menus = [_display parseMenuText:[text dataUsingEncoding:NSUTF8StringEncoding] name:@"ui/ud.menu"];
    XCTAssertEqual(_display.problems.count, 0u, @"%@", _display.problems);
    XCTAssertEqual(menus.count, 1u);
    _renderer = [[UDMenuTestRenderer alloc] init];
    _display.renderer = _renderer;
    return menus.firstObject;
}

- (void)assertPicture:(UDMenuTestPicture *)picture shader:(NSString *)shader x:(float)x y:(float)y w:(float)w h:(float)h
                color:(const float *)color {
    XCTAssertEqualObjects(picture.shader, shader, @"%@", picture);
    XCTAssertEqualWithAccuracy(picture.x, x, 1e-4, @"%@", picture);
    XCTAssertEqualWithAccuracy(picture.y, y, 1e-4, @"%@", picture);
    XCTAssertEqualWithAccuracy(picture.w, w, 1e-4, @"%@", picture);
    XCTAssertEqualWithAccuracy(picture.h, h, 1e-4, @"%@", picture);
    XCTAssertEqualWithAccuracy(picture.r, color[0], 1e-4, @"%@", picture);
    XCTAssertEqualWithAccuracy(picture.g, color[1], 1e-4, @"%@", picture);
    XCTAssertEqualWithAccuracy(picture.b, color[2], 1e-4, @"%@", picture);
    XCTAssertEqualWithAccuracy(picture.a, color[3], 1e-4, @"%@", picture);
}

- (void)testAFilledWindowWithABorderIsItsFillThenItsFourSides {
    UDMenu *menu = [self menuOf:@"rect 0 0 640 480\n itemDef { rect 10 20 100 50 style WINDOW_STYLE_FILLED backcolor .5 .5 .5 1 "
                                 @"border WINDOW_BORDER_FULL bordercolor 1 0 0 1 bordersize 2 visible 1 }"];
    [menu paint:_display force:YES];
    NSArray<UDMenuTestPicture *> *pictures = _renderer.pictures;
    XCTAssertEqual(pictures.count, 5u, @"%@", pictures);
    if (pictures.count != 5) return;
    const float grey[4] = { .5, .5, .5, 1 }, red[4] = { 1, 0, 0, 1 };
    // Item_SetScreenCoords: a bordered item is its border size in (12, 22);
    // the fill inside the border (its size and one more off)
    [self assertPicture:pictures[0] shader:@"white" x:14 y:24 w:97 h:47 color:grey];
    // the border: top and bottom, then the sides
    [self assertPicture:pictures[1] shader:@"white" x:12 y:22 w:100 h:2 color:red];
    [self assertPicture:pictures[2] shader:@"white" x:12 y:70 w:100 h:2 color:red];
    [self assertPicture:pictures[3] shader:@"white" x:12 y:22 w:2 h:50 color:red];
    [self assertPicture:pictures[4] shader:@"white" x:110 y:22 w:2 h:50 color:red];
}

- (void)testTextIsItsGlyphsAtItsBaselineInTheFontItsScalePicks {
    UDMenu *menu = [self menuOf:@"rect 0 0 640 480\n itemDef { type ITEM_TYPE_TEXT text \"AB\" rect 10 20 100 50 textalignx 5 "
                                 @"textaligny 30 textscale .3 forecolor 0 1 0 1 visible 1 }"];
    [menu paint:_display force:YES];
    XCTAssertEqualObjects(_renderer.fontsRegistered, @[ @"fonts/ud 16" ], @"the assets' font, registered once");
    NSArray<UDMenuTestPicture *> *pictures = _renderer.pictures;
    XCTAssertEqual(pictures.count, 2u, @"%@", pictures);
    if (pictures.count != 2) return;
    const float green[4] = { 0, 1, 0, 1 };
    // the text font (.3 is neither small nor big): its glyphs at .3 × 0.5;
    // the text at its alignment in the item (15, 50), each glyph its top above
    float useScale = 0.3f * 0.5f;
    [self assertPicture:pictures[0] shader:@"fonts/ud_glyphs" x:15 y:50 - useScale * 8 w:8 * useScale h:12 * useScale color:green];
    XCTAssertEqualWithAccuracy(pictures[0].s1, 1 / 16.0f, 1e-6, @"'A' (65) of the font's image");
    XCTAssertEqualWithAccuracy(pictures[0].t1, 4 / 16.0f, 1e-6);
    // 'A' is 7 wide (6 + 65 % 4)
    [self assertPicture:pictures[1] shader:@"fonts/ud_glyphs" x:15 + 7 * useScale y:50 - useScale * 8 w:8 * useScale h:12 * useScale color:green];
}

- (void)testAColorCodeRecolorsTheRestAndAShadowIsDrawnFirst {
    UDMenu *menu = [self menuOf:@"rect 0 0 640 480\n itemDef { type ITEM_TYPE_TEXT text \"^1A\" rect 0 0 100 50 textalignx 10 "
                                 @"textaligny 20 textscale .3 forecolor 1 1 1 .5 textstyle ITEM_TEXTSTYLE_SHADOWED visible 1 }"];
    [menu paint:_display force:YES];
    NSArray<UDMenuTestPicture *> *pictures = _renderer.pictures;
    XCTAssertEqual(pictures.count, 2u, @"%@", pictures);
    if (pictures.count != 2) return;
    float useScale = 0.3f * 0.5f;
    const float shadow[4] = { 0, 0, 0, .5 }, red[4] = { 1, 0, 0, .5 };
    [self assertPicture:pictures[0] shader:@"fonts/ud_glyphs" x:11 y:20 - useScale * 8 + 1 w:8 * useScale h:12 * useScale color:shadow];
    [self assertPicture:pictures[1] shader:@"fonts/ud_glyphs" x:10 y:20 - useScale * 8 w:8 * useScale h:12 * useScale color:red];
}

- (void)testAFullScreenMenuDrawsItsBackgroundOverTheScreen {
    UDMenu *menu = [self menuOf:@"fullscreen 1\n background \"ud/bg\""];
    [menu paint:_display force:YES];
    NSArray<UDMenuTestPicture *> *pictures = _renderer.pictures;
    XCTAssertEqual(pictures.count, 1u, @"%@", pictures);
    if (pictures.count != 1) return;
    const float white[4] = { 1, 1, 1, 1 };
    [self assertPicture:pictures[0] shader:@"ud/bg" x:0 y:0 w:640 h:480 color:white];
    XCTAssertEqual(pictures[0].s2, 1);
    XCTAssertEqual(pictures[0].t2, 1);
}

- (void)testAnItemItsCvarDoesNotShowIsNotPainted {
    UDMenu *menu = [self menuOf:@"rect 0 0 640 480\n itemDef { rect 10 20 100 50 style WINDOW_STYLE_FILLED backcolor 1 1 1 1 visible 1 "
                                 @"cvarTest \"ud_mode\" showCvar { \"1\" ; \"2\" } }"];
    [_display setCvar:@"ud_mode" value:@"3"];
    [menu paint:_display force:YES];
    XCTAssertEqual(_renderer.pictures.count, 0u, @"3 is not in its list");
    [_display setCvar:@"UD_Mode" value:@"2"];
    [menu paint:_display force:YES];
    XCTAssertEqual(_renderer.pictures.count, 1u, @"2 is (the cvar's name's case ignored)");
}

- (void)testAMultiShowsItsCvarsSettingAfterItsText {
    UDMenu *menu = [self menuOf:@"rect 0 0 640 480\n itemDef { type ITEM_TYPE_MULTI text \"Q\" cvar \"ud_quality\" "
                                 @"cvarFloatList { \"Low\" 0 \"High\" 1 } rect 0 0 100 50 textalignx 10 textaligny 20 textscale .3 visible 1 }"];
    [_display setCvar:@"ud_quality" value:@"1"];
    UDMenuItem *item = menu.items.firstObject;
    XCTAssertEqualObjects([item multiSetting:_display], @"High");
    [menu paint:_display force:YES];
    NSArray<UDMenuTestPicture *> *pictures = _renderer.pictures;
    // "Q", then "High" 8 after the text's extent
    XCTAssertEqual(pictures.count, 5u, @"%@", pictures);
    if (pictures.count != 5) return;
    float useScale = 0.3f * 0.5f;
    int qWidth = (int)((6 + 'Q' % 4) * useScale);   // Text_Width's int
    XCTAssertEqualWithAccuracy(pictures[1].x, 10 + qWidth + 8, 1e-4, @"%@", pictures[1]);
}

- (void)testAnInvisibleMenuIsNotPaintedUnlessForced {
    UDMenu *menu = [self menuOf:@"rect 0 0 640 480\n visible 0\n style WINDOW_STYLE_FILLED backcolor 1 1 1 1"];
    [_display paintAll];
    XCTAssertEqual(_renderer.pictures.count, 0u);
    [menu paint:_display force:YES];
    XCTAssertEqual(_renderer.pictures.count, 1u);
}

#pragma mark - The renderer

- (void)testAnImageWithoutAShaderIsDrawnIn2DWithItsVertexColor {
    UDShaderParser *shader = [[UDShaderParser alloc] initWithText:nil name:@"*white" lightmapIndex:UDShaderLightmap2D
                                                      mipRawImage:NO game:UDGameTypeQuake3 fileSystem:nil];
    XCTAssertFalse(shader.defaulted);
    XCTAssertEqual(shader.stages.count, 1u);
    UDShaderStageInfo *stage = shader.stages.firstObject;
    XCTAssertEqual(stage.rgbGen, UDShaderColorGenVertex);
    XCTAssertEqual(stage.alphaGen, UDShaderAlphaGenVertex);
    XCTAssertTrue(stage.imageFlags & UDShaderImageFlagClampToEdge, @"no mipmaps: clamped");

    UDMenuRenderer *renderer = [[UDMenuRenderer alloc] initWithDeclManager:nil fileSystem:nil];
    id handle = [renderer registerShaderNoMip:@"*white"];
    XCTAssertNotNil(handle);
    XCTAssertEqual([renderer registerShaderNoMip:@"*WHITE"], handle, @"the same shader for the same name");
    XCTAssertNil([renderer registerShaderNoMip:@""]);
    [renderer beginFrameAt:0];
    const float red[4] = { 1, 0, 0, 1 };
    [renderer setColor:red];
    [renderer drawStretchPicX:10 y:20 w:30 h:40 s1:0 t1:0 s2:1 t2:1 shader:handle];
    UDTriangleList *frame = [renderer endFrame];
    XCTAssertEqual(frame.count, 2u, @"a quad");
    for (NSUInteger i = 0; i < frame.count; i++) {
        for (int k = 0; k < 3; k++) {
            UDScreenVert v = frame.triangles[i].v[k];
            XCTAssertTrue(v.x == 10 || v.x == 40, @"%g", v.x);
            XCTAssertTrue(v.y == 20 || v.y == 60, @"%g", v.y);
            XCTAssertEqualWithAccuracy(v.r, 1, 1e-6);
            XCTAssertEqualWithAccuracy(v.g, 0, 1e-6);
            XCTAssertEqualWithAccuracy(v.a, 1, 1e-6);
        }
    }
}

- (void)testAFontIsReadFromItsDat {
    UDMenuFontInfo *font = [[UDMenuFontInfo alloc] initWithData:UDMenuTestFontData() name:@"fonts/fontImage_16.dat"];
    XCTAssertNotNil(font);
    XCTAssertEqual(font.glyphScale, 0.5f);
    XCTAssertEqual([font glyphAt:'A']->xSkip, 7);
    XCTAssertEqual([font glyphAt:'A']->height, 12);
    XCTAssertEqualObjects([font shaderNameOfGlyph:'A'], @"fonts/ud_glyphs");
    XCTAssertNil([[UDMenuFontInfo alloc] initWithData:[NSData dataWithBytes:"x" length:1] name:@"x"], @"only sizeof( fontInfo_t ) is read");

    UDMenuTestFiles *files = [[UDMenuTestFiles alloc] init];
    // a 1 × 1 uncompressed 32-bit TGA: the glyphs' image
    const uint8_t tga[18 + 4] = { 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 0, 32, 8, 255, 255, 255, 255 };
    files.files = @{ @"fonts/fontImage_16.dat": UDMenuTestFontData(),
                     @"fonts/ud_glyphs.tga": [NSData dataWithBytes:tga length:sizeof(tga)] };
    UDMenuRenderer *renderer = [[UDMenuRenderer alloc] initWithDeclManager:nil fileSystem:files];
    UDMenuFontInfo *registered = [renderer registerFont:@"fonts/ud" pointSize:16];
    XCTAssertNotNil(registered);
    XCTAssertEqual([renderer registerFont:@"fonts/other" pointSize:16], registered, @"by its .dat's name");
    XCTAssertNotNil([registered shaderOfGlyph:'A'], @"its glyphs' shaders registered");
    XCTAssertNil([renderer registerShaderNoMip:@"fonts/ud_none"], @"no image: the default shader, handle 0");
    XCTAssertNil([renderer registerFont:@"fonts/ud" pointSize:20], @"no fontImage_20.dat");
    XCTAssertEqualObjects(renderer.warnings, @[ @"RE_RegisterFont: FreeType code not available" ]);
}

- (void)testTheRetailMainMenuPaints {
    NSDictionary *env = [[NSProcessInfo processInfo] environment];
    NSString *install = env[@"UD_QUAKE3_PATH"] ?: @"/Volumes/ExtraSSD/games/quake-iii-arena";
    if (![[NSFileManager defaultManager] fileExistsAtPath:[install stringByAppendingPathComponent:@"missionpack"]]) {
        NSLog(@"no Team Arena install at %@ (set UD_QUAKE3_PATH); not checked", install);
        return;
    }
    NSString *save = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    UDGameWorkspace *workspace = [[UDGameWorkspace alloc] initWithDictionary:@{
        @"game": @"quake3", @"gamedir": @"baseq3", @"fs_basepath": install, @"fs_savepath": save,
        @"fs_cdpath": @"", @"fs_game": @"missionpack", @"fs_caseSensitiveOS": @NO
    } rootDirectory:install];
    NSError *error = nil;
    XCTAssertTrue([workspace startup:&error], @"%@", error);

    UDMenuDisplay *ui = [[UDMenuDisplay alloc] initWithFileSystem:workspace.fileSystem module:UDMenuModuleUI];
    [ui loadMenus:@"ui/menus.txt" reset:YES];
    UDMenuRenderer *renderer = [[UDMenuRenderer alloc] initWithDeclManager:workspace.declManager fileSystem:workspace.fileSystem];
    ui.renderer = renderer;
    UDMenu *main = [ui menuNamed:@"main"];
    XCTAssertNotNil(main);
    [renderer beginFrameAt:1000];
    [main paint:ui force:YES];
    UDTriangleList *frame = [renderer endFrame];
    NSLog(@"Team Arena's main menu: %lu triangles", (unsigned long)frame.count);
    XCTAssertGreaterThan(frame.count, 100u, @"its background, its buttons' text");
    XCTAssertEqualObjects(renderer.warnings, @[], @"its fonts are the game's .dat");
    XCTAssertGreaterThan([ui font:UDMenuFontText].glyphScale, 0);
    XCTAssertNotNil(ui.whiteShader, @"scripts/ define white");
    // UD_MENU_PICTURE: the frame drawn by the software renderer, raw RGBA
    // 640 × 480 (its top row first), written there to look at
    NSString *picture = env[@"UD_MENU_PICTURE"];
    if (picture.length) {
        UDSoftwareRenderer *software = [[UDSoftwareRenderer alloc] initWithWidth:640 height:480 declManager:nil fileSystem:nil];
        const float black[4] = { 0, 0, 0, 1 };
        [software clearToColor:black];
        [software drawTriangles:frame];
        [software.image.pixels writeToFile:picture atomically:YES];
    }
    [workspace shutdown];
    [[NSFileManager defaultManager] removeItemAtPath:save error:NULL];
}

@end
