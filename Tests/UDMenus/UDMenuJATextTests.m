/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuJATextTests — Jedi Academy's fonts (.fontdat read, text measured
 * and drawn), its StringEd strings, and a few of its keywords and script
 * commands, with files of our own built here.
 */

#import <XCTest/XCTest.h>
#import "UDMenuDisplay.h"
#import "UDMenuScripting.h"
#import "UDMenuPainting.h"
#import "UDMenuJAFont.h"
#import "UDStringEdPackage.h"
#import "UDMenuTestFiles.h"

/// What a test renderer drew: a picture's place and size.
@interface UDMenuJATestPicture : NSObject
@property (nonatomic) float x, y, w, h;
@property (nonatomic) float alpha;
@end

@implementation UDMenuJATestPicture
@end

/// A renderer recording what is drawn (no fonts of its own: the display
/// reads them).
@interface UDMenuJATestRenderer : NSObject <UDMenuRendering>
@property (nonatomic, readonly) NSMutableArray<UDMenuJATestPicture *> *pictures;
@end

@implementation UDMenuJATestRenderer {
    float _alpha;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _pictures = [NSMutableArray array];
        _alpha = 1;
    }
    return self;
}

- (id)registerShaderNoMip:(NSString *)name {
    return name.length ? name : nil;
}

- (UDMenuFontInfo *)registerFont:(NSString *)fontName pointSize:(int)pointSize {
    return nil;
}

- (void)setColor:(const float *)rgba {
    _alpha = rgba ? rgba[3] : 1;
}

- (void)drawStretchPicX:(float)x y:(float)y w:(float)w h:(float)h
                     s1:(float)s1 t1:(float)t1 s2:(float)s2 t2:(float)t2 shader:(id)shader {
    UDMenuJATestPicture *picture = [[UDMenuJATestPicture alloc] init];
    picture.x = x;
    picture.y = y;
    picture.w = w;
    picture.h = h;
    picture.alpha = _alpha;
    [self.pictures addObject:picture];
}

@end

@interface UDMenuJATextTests : XCTestCase
@end

@implementation UDMenuJATextTests

static void UDPutInt16(NSMutableData *data, NSUInteger offset, int16_t value) {
    uint8_t bytes[2] = { (uint8_t)(value & 0xff), (uint8_t)((value >> 8) & 0xff) };
    [data replaceBytesInRange:NSMakeRange(offset, 2) withBytes:bytes];
}

static void UDPutInt32(NSMutableData *data, NSUInteger offset, int32_t value) {
    uint32_t v = (uint32_t)value;
    uint8_t bytes[4] = { (uint8_t)(v & 0xff), (uint8_t)((v >> 8) & 0xff), (uint8_t)((v >> 16) & 0xff), (uint8_t)(v >> 24) };
    [data replaceBytesInRange:NSMakeRange(offset, 4) withBytes:bytes];
}

static void UDPutFloat32(NSMutableData *data, NSUInteger offset, float value) {
    uint32_t bits;
    memcpy(&bits, &value, sizeof(bits));
    UDPutInt32(data, offset, (int32_t)bits);
}

/// A glyph of ours: its sizes and corners in the picture.
static void UDPutGlyph(NSMutableData *data, unsigned char byte, int width, int height, int advance, int xOffset, int baseline) {
    NSUInteger at = (NSUInteger)byte * 28;
    UDPutInt16(data, at, (int16_t)width);
    UDPutInt16(data, at + 2, (int16_t)height);
    UDPutInt16(data, at + 4, (int16_t)advance);
    UDPutInt16(data, at + 6, (int16_t)xOffset);
    UDPutInt32(data, at + 8, baseline);
    UDPutFloat32(data, at + 12, 0.25f);
    UDPutFloat32(data, at + 16, 0.5f);
    UDPutFloat32(data, at + 20, 0.75f);
    UDPutFloat32(data, at + 24, 1.0f);
}

/// A .fontdat of three glyphs ('A', 'W' with no advance, the full stop),
/// its point size 20, its header's height @a height.
static NSData *UDTestFontdat(int height) {
    NSMutableData *data = [NSMutableData dataWithLength:UD_JA_FONTDAT_SIZE];
    UDPutGlyph(data, 'A', 10, 12, 11, 1, 9);
    UDPutGlyph(data, 'W', 14, 12, 0, 0, 9);
    UDPutGlyph(data, '.', 3, 3, 4, 0, 2);
    UDPutInt16(data, 7168, 20);
    UDPutInt16(data, 7170, (int16_t)height);
    if (height) {
        UDPutInt16(data, 7172, 18);
        UDPutInt16(data, 7174, 4);
    }
    return data;
}

- (void)testAFontdatIsReadAndMeasured {
    UDMenuJAFont *font = [[UDMenuJAFont alloc] initWithData:UDTestFontdat(0) name:@"fonts/ud_test"];
    XCTAssertEqualObjects(font.shaderName, @"fonts/ud_test");
    XCTAssertEqualObjects([UDMenuJAFont fileNameOf:@"ud_test"], @"fonts/ud_test.fontdat");
    XCTAssertEqual(font.pointSize, 20);
    XCTAssertEqual(font.height, 20, @"no height: the point size");
    XCTAssertEqual(font.ascender, 16, @"20 less 20/10 + 2");
    XCTAssertEqual(font.descender, 4);
    XCTAssertFalse(font.isAlienAlphabet);
    const UDMenuJAGlyph *a = [font glyphOf:'A'];
    XCTAssertEqual(a->width, 10);
    XCTAssertEqual(a->baseline, 9);
    XCTAssertEqualWithAccuracy(a->t2, 1.0f, 1e-6);

    XCTAssertEqual([font advanceOf:'W'], 4, @"no advance: the full stop's");
    XCTAssertEqual([font widthOf:"AA" scale:1], 22);
    XCTAssertEqual([font widthOf:"A^1A" scale:1], 22, @"a colour code is nothing");
    XCTAssertEqual([font widthOf:"AW\nAAA" scale:1], 33, @"the widest line");
    XCTAssertEqual([font widthOf:"A" scale:0.5f], 6, @"5.5 rounded up");
    XCTAssertEqual([font heightAtScale:0.5f], 10);
    XCTAssertEqual([font heightAtScale:0.33f], 6, @"6.6 truncated");

    UDMenuJAFont *full = [[UDMenuJAFont alloc] initWithData:UDTestFontdat(22) name:@"ud_test"];
    XCTAssertEqual(full.height, 22);
    XCTAssertEqual(full.ascender, 18);
    XCTAssertEqual(full.descender, 4);

    UDMenuJAFont *cut = [[UDMenuJAFont alloc] initWithData:[UDTestFontdat(0) subdataWithRange:NSMakeRange(0, 7000)] name:@"ud_cut"];
    XCTAssertEqual(cut.pointSize, 0, @"a file of another size is no font");
    XCTAssertEqual([cut widthOf:"AA" scale:1], 0);
    XCTAssertTrue([[UDMenuJAFont alloc] initWithData:nil name:@"fonts/aurabesh"].isAlienAlphabet);
}

- (UDMenuDisplay *)displayWithFont:(UDMenuDialect *)dialect renderer:(UDMenuJATestRenderer *)renderer {
    UDMenuTestFiles *files = [[UDMenuTestFiles alloc] init];
    files.files = @{ @"fonts/ud_test.fontdat": UDTestFontdat(0) };
    UDMenuDisplay *display = [[UDMenuDisplay alloc] initWithFileSystem:files module:UDMenuModuleUI dialect:dialect];
    [display.assets registerFont:@"ud_test" pointSize:0 as:UDMenuFontMedium];
    display.renderer = renderer;
    return display;
}

- (void)testJediAcademyTextIsMeasuredAndDrawnFromItsTop {
    UDMenuJATestRenderer *renderer = [[UDMenuJATestRenderer alloc] init];
    UDMenuDisplay *display = [self displayWithFont:[UDMenuDialect jediAcademyMultiplayer] renderer:renderer];
    const float white[4] = { 1, 1, 1, 1 };

    XCTAssertEqual([display textWidth:@"AA" font:2 scale:1 limit:0], 22);
    XCTAssertEqual([display textWidth:@"AA" font:9 scale:1 limit:1], 22, @"any other number the medium font; no limit");
    XCTAssertEqual([display textHeight:@"AA" font:2 scale:1 limit:0], 20);

    [display drawTextX:10.7f y:20 font:2 scale:1 color:white text:@"A" adjust:0 limit:0 style:0];
    XCTAssertEqual(renderer.pictures.count, 1u);
    UDMenuJATestPicture *glyph = renderer.pictures.firstObject;
    XCTAssertEqualWithAccuracy(glyph.x, 11, 1e-4, @"x truncated, then the glyph's offset");
    XCTAssertEqualWithAccuracy(glyph.y, 29, 1e-4, @"the top, plus height less half the descender, less the baseline");
    XCTAssertEqualWithAccuracy(glyph.w, 10, 1e-4);
    XCTAssertEqualWithAccuracy(glyph.h, 12, 1e-4);

    [renderer.pictures removeAllObjects];
    [display drawTextX:0 y:0 font:2 scale:1 color:white text:@"AAA" adjust:0 limit:15 style:0];
    XCTAssertEqual(renderer.pictures.count, 1u, @"the limit in pixels");

    [renderer.pictures removeAllObjects];
    [display drawTextX:0 y:0 font:2 scale:1 color:white text:@"A\nA" adjust:0 limit:0 style:0];
    XCTAssertEqual(renderer.pictures.count, 2u);
    XCTAssertEqualWithAccuracy(renderer.pictures[1].y - renderer.pictures[0].y, 20, 1e-4, @"a line feed: down by the point size");
    XCTAssertEqualWithAccuracy(renderer.pictures[1].x, renderer.pictures[0].x, 1e-4);

    [renderer.pictures removeAllObjects];
    [display drawTextX:0 y:0 font:2 scale:1 color:white text:@"A" adjust:0 limit:0 style:ITEM_TEXTSTYLE_SHADOWED];
    XCTAssertEqual(renderer.pictures.count, 2u, @"the shadow, then the text");
    XCTAssertEqualWithAccuracy(renderer.pictures[0].x - renderer.pictures[1].x, 2, 1e-4, @"20 × 0.075 rounded");

    [renderer.pictures removeAllObjects];
    display.realTime = 128;
    [display drawTextX:0 y:0 font:2 scale:1 color:white text:@"A" adjust:0 limit:0 style:ITEM_TEXTSTYLE_BLINK];
    XCTAssertEqual(renderer.pictures.count, 0u, @"blinking: nothing while time / 128 is odd");
    display.realTime = 256;
    [display drawTextX:0 y:0 font:2 scale:1 color:white text:@"A" adjust:0 limit:0 style:ITEM_TEXTSTYLE_BLINK];
    XCTAssertEqual(renderer.pictures.count, 1u);

    // single player's style 1 does not blink
    UDMenuJATestRenderer *spRenderer = [[UDMenuJATestRenderer alloc] init];
    UDMenuDisplay *sp = [self displayWithFont:[UDMenuDialect jediAcademySinglePlayer] renderer:spRenderer];
    sp.realTime = 128;
    [sp drawTextX:0 y:0 font:0 scale:1 color:white text:@"A" adjust:0 limit:0 style:ITEM_TEXTSTYLE_BLINK];
    XCTAssertEqual(spRenderer.pictures.count, 1u);
}

- (void)testSinglePlayersFontNumbersAreItsListedFonts {
    NSString *menu = @"{\n"
                     @"  assetGlobalDef {\n"
                     @"    mediumFont \"ud_test\"\n"
                     @"    smallFont \"ud_small\" 10\n"
                     @"  }\n"
                     @"}\n";
    UDMenuTestFiles *files = [[UDMenuTestFiles alloc] init];
    files.files = @{ @"ui/ud_fonts.menu": menu, @"fonts/ud_test.fontdat": UDTestFontdat(0) };
    UDMenuDisplay *display = [[UDMenuDisplay alloc] initWithFileSystem:files module:UDMenuModuleUI
                                                               dialect:[UDMenuDialect jediAcademySinglePlayer]];
    [display parseMenuFile:@"ui/ud_fonts.menu"];
    XCTAssertEqual(display.problems.count, 0u, @"%@", display.problems);
    XCTAssertEqualObjects(display.assets->listedFonts, (@[ @"ud_test", @"ud_small" ]));
    XCTAssertEqual([display textWidth:@"A" font:1 scale:1 limit:0], 11, @"the first listed");
    XCTAssertEqual([display textWidth:@"A" font:2 scale:1 limit:0], 0, @"the second: no such file");
    XCTAssertEqual([display textWidth:@"A" font:3 scale:1 limit:0], 11, @"past the list: the medium font");
}

- (void)testStringEdTextIsReadAndLookedUp {
    UDStringEdPackage *strings = [[UDStringEdPackage alloc] initWithFileSystem:nil language:@"english"];
    NSMutableData *text = [[@"VERSION \"1\"\r\n"
                             @"CONFIG \"ud.cfg\"\n"
                             @"FILENOTES \"ours, for the tests\"\n"
                             @"\n"
                             @"REFERENCE UD_PLAY\n"
                             @"LANG_ENGLISH \"Play\\nnow\"   // a comment\n"
                             @"REFERENCE UD_QUOTE\n"
                             @"NOTES \"a note\"\n"
                             @"LANG_ENGLISH \"It" dataUsingEncoding:NSASCIIStringEncoding] mutableCopy];
    const char *rest = "\x92s here?.\"\nENDMARKER\n";
    [text appendBytes:rest length:strlen(rest)];
    XCTAssertNil([strings loadText:text fileName:@"strings/English/udmenus.str"]);
    XCTAssertEqual(strings.count, 2u);
    XCTAssertEqualObjects([strings stringOf:@"udmenus_ud_play"], @"Play\nnow", @"case ignored; \\n a line feed");
    XCTAssertEqualObjects([strings stringOf:@"UDMENUS_UD_QUOTE"], @"It's here? ", @"plain punctuation");
    XCTAssertEqualObjects([strings stringOf:@"UDMENUS_UD_NONE"], @"");

    NSData *cut = [@"VERSION \"1\"\nREFERENCE UD_CUT\nLANG_ENGLISH \"Cut\"\n" dataUsingEncoding:NSASCIIStringEncoding];
    XCTAssertEqualObjects([strings loadText:cut fileName:@"strings/English/udcut.str"],
                          @"strings/English/udcut.str: no ENDMARKER (the file may be cut short)");
    XCTAssertEqualObjects([strings stringOf:@"UDCUT_UD_CUT"], @"Cut", @"what was read before stays");

    NSData *flags = [@"VERSION \"1\"\nFLAGS FLAG_CAPTION\nENDMARKER\n" dataUsingEncoding:NSASCIIStringEncoding];
    XCTAssertEqualObjects([strings loadText:flags fileName:@"strings/English/udflags.str"],
                          @"strings/English/udflags.str: FLAGS before any REFERENCE");
    NSData *version = [@"VERSION \"2\"\nENDMARKER\n" dataUsingEncoding:NSASCIIStringEncoding];
    XCTAssertEqualObjects([strings loadText:version fileName:@"strings/English/udversion.str"],
                          @"strings/English/udversion.str: version 2, not 1");
    NSData *other = [@"VERSION \"1\"\nUDWORD here\nENDMARKER\n" dataUsingEncoding:NSASCIIStringEncoding];
    XCTAssertEqualObjects([strings loadText:other fileName:@"strings/English/udother.str"],
                          @"strings/English/udother.str: UDWORD: not a StringEd line");
    XCTAssertEqual(strings.problems.count, 4u);

    // another language's file: its English kept for #same; a third language an error
    UDStringEdPackage *german = [[UDStringEdPackage alloc] initWithFileSystem:nil language:@"german"];
    NSData *both = [@"VERSION \"1\"\nREFERENCE UD_OK\nLANG_ENGLISH \"OK\"\nLANG_GERMAN \"#same\"\n"
                    @"REFERENCE UD_NO\nLANG_ENGLISH \"No\"\nLANG_GERMAN \"Nein\"\nLANG_FRENCH \"Non\"\nENDMARKER\n"
                    dataUsingEncoding:NSASCIIStringEncoding];
    XCTAssertEqualObjects([german loadText:both fileName:@"strings/German/udboth.str"],
                          @"strings/German/udboth.str: a text in FRENCH in a file of german");
    XCTAssertEqualObjects([german stringOf:@"UDBOTH_UD_OK"], @"OK");
    XCTAssertEqualObjects([german stringOf:@"UDBOTH_UD_NO"], @"Nein");
}

- (UDMenuDisplay *)displayOf:(NSDictionary<NSString *, NSString *> *)files dialect:(UDMenuDialect *)dialect {
    UDMenuTestFiles *fileSystem = [[UDMenuTestFiles alloc] init];
    fileSystem.files = files;
    return [[UDMenuDisplay alloc] initWithFileSystem:fileSystem module:UDMenuModuleUI dialect:dialect];
}

- (void)testSomeOfJediAcademysKeywordsAndCommands {
    NSString *menu = @"{\n"
                     @"  menuDef {\n"
                     @"    name ud_main\n"
                     @"    appearanceIncrement 100\n"
                     @"    itemDef {\n"
                     @"      name button\n"
                     @"      appearance_slot 2\n"
                     @"      flag WINDOW_INACTIVE\n"
                     @"      flag WINDOW_UD\n"
                     @"      isCharacter 1\n"
                     @"      xoffset 4\n"
                     @"      text2 \"Two\"\n"
                     @"      text2alignx 12\n"
                     @"      desctext @MENUS_UD_DESC\n"
                     @"      selectNext { setcvar ud_next 1 }\n"
                     @"    }\n"
                     @"  }\n"
                     @"  menuDef { name ud_other itemDef { name other } }\n"
                     @"}\n";
    UDMenuDisplay *display = [self displayOf:@{ @"ui/ud_main.menu": menu } dialect:[UDMenuDialect jediAcademySinglePlayer]];
    [display parseMenuFile:@"ui/ud_main.menu"];
    XCTAssertEqualObjects([display.problems valueForKey:@"message"], (@[ @"WINDOW_UD: no such item flag" ]));
    UDMenu *main = [display menuNamed:@"ud_main"];
    UDMenuItem *button = main.items.firstObject;
    XCTAssertEqual(button->appearanceSlot, 2);
    XCTAssertTrue(button->flags & WINDOW_INACTIVE);
    XCTAssertTrue(button->itemFlags & ITF_ISCHARACTER);
    XCTAssertEqual(button->xoffset, 4);
    XCTAssertEqualObjects(button->text2, @"Two");
    XCTAssertEqualWithAccuracy(button->text2alignx, 12, 1e-6);
    XCTAssertEqualObjects(button->descText, @"@MENUS_UD_DESC", @"kept as written");
    XCTAssertNotNil(button->selectionNext);
    XCTAssertEqualWithAccuracy(main->appearanceIncrement, 100, 1e-6);

    [button runScript:@"activate ud_main button ; setitemflag button 4 ; showMenu ud_other" display:display];
    XCTAssertFalse(button->flags & WINDOW_INACTIVE);
    XCTAssertTrue(button->flags & 4);
    UDMenu *other = [display menuNamed:@"ud_other"];
    XCTAssertTrue(other->flags & WINDOW_VISIBLE);
    XCTAssertEqual(other.items.firstObject->cvarFlags, CVAR_SHOW);

    [button runScript:@"showMenu ud_none" display:display];
    XCTAssertEqualObjects([display.problems.lastObject message], @"showMenu ud_none: no such menu");

    // delay: the rest run once the time has passed, as the item is painted
    display.realTime = 1000;
    [button runScript:@"delay 100 ; setcvar ud_after 1" display:display];
    XCTAssertTrue(button->flags & WINDOW_SCRIPTWAITING);
    XCTAssertEqualObjects([display cvarString:@"ud_after"], @"");
    display.realTime = 1050;
    [main paint:display force:YES];
    XCTAssertEqualObjects([display cvarString:@"ud_after"], @"", @"not yet");
    display.realTime = 1200;
    [main paint:display force:YES];
    XCTAssertEqualObjects([display cvarString:@"ud_after"], @"1");
    XCTAssertFalse(button->flags & WINDOW_SCRIPTWAITING);
}

- (void)testMultiplayersAnimationsAndDisable {
    NSString *menu = @"menuDef {\n"
                     @"  name ud_main\n"
                     @"  itemDef { name model type 7 model_g2anim BOTH_UD_NONE model_g2mins -1 -2 -3 }\n"
                     @"  itemDef { name button rect 0 0 10 10 }\n"
                     @"}\n";
    UDMenuDisplay *display = [self displayOf:@{ @"ui/jamp/ud_main.menu": menu } dialect:[UDMenuDialect jediAcademyMultiplayer]];
    [display parseMenuFile:@"ui/jamp/ud_main.menu"];
    XCTAssertEqualObjects([display.problems valueForKey:@"message"], (@[ @"BOTH_UD_NONE: no such animation" ]));
    UDMenu *main = [display menuNamed:@"ud_main"];
    UDMenuModel *model = main.items.firstObject.model;
    XCTAssertNotNil(model);
    XCTAssertEqualWithAccuracy(model->g2mins[2], -3, 1e-6);

    [display openMenuNamed:@"ud_main"];
    UDMenuItem *button = main.items[1];
    [display setCvar:@"ud_which" value:@"button"];
    [button runScript:@"disable *ud_which 1" display:display];
    XCTAssertTrue(button->disabled, @"multiplayer's *cvar names the items");
    [button runScript:@"disable button 0" display:display];
    XCTAssertFalse(button->disabled);
}

- (void)testSinglePlayersCvarSubString {
    NSString *menu = @"{\n"
                     @"  menuDef {\n"
                     @"    name ud_main\n"
                     @"    itemDef { name listed cvarTest ud_list showCvar { ud_b } cvarSubString }\n"
                     @"    itemDef { name whole cvarTest ud_list showCvar { ud_b } }\n"
                     @"  }\n"
                     @"}\n";
    UDMenuDisplay *display = [self displayOf:@{ @"ui/ud_main.menu": menu } dialect:[UDMenuDialect jediAcademySinglePlayer]];
    [display parseMenuFile:@"ui/ud_main.menu"];
    XCTAssertEqual(display.problems.count, 0u, @"%@", display.problems);
    UDMenu *main = [display menuNamed:@"ud_main"];
    UDMenuItem *listed = main.items[0], *whole = main.items[1];
    XCTAssertTrue(listed->cvarFlags & CVAR_SUBSTRING);

    [display setCvar:@"ud_list" value:@"ud_a ud_B ud_c"];
    XCTAssertTrue([listed enableShowViaCvar:CVAR_SHOW display:display], @"its word among the cvar's");
    XCTAssertFalse([whole enableShowViaCvar:CVAR_SHOW display:display], @"the whole value compared");
    [display setCvar:@"ud_list" value:@"ud_a ud_c"];
    XCTAssertFalse([listed enableShowViaCvar:CVAR_SHOW display:display]);
}

@end
