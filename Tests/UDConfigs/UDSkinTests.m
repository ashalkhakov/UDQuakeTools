/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDSkinTests.m — a .skin as RE_RegisterSkin reads it: its surfaces'
 * names lower-cased, their shaders, the tags skipped, a shader missing, no
 * surface the default skin, past MAX_SKIN_SURFACES ignored; and its edits:
 * a name's token, a surface's line added, taken out and put back, each as
 * a fresh read of the text after it has it.
 */

#import <XCTest/XCTest.h>
#import "UDSkin.h"

static NSString *const UDSkinText =
    @"// an original model's skin\n"
    @"tag_head,\n"
    @"H_Head,models/players/ud/head.tga\n"
    @"h_visor,\"models/players/ud/visor\"\n"
    @"tag_weapon,\n"
    @"h_back,models/players/ud/back.tga\n";

static NSData *UDData(NSString *text) {
    return [text dataUsingEncoding:NSISOLatin1StringEncoding];
}

@interface UDSkinTests : XCTestCase
@end

@implementation UDSkinTests

- (void)assertSkin:(UDSkin *)skin reads:(NSData *)text {
    UDSkin *fresh = [UDSkin skinOfText:text name:skin.name];
    XCTAssertEqualObjects([skin.surfaces valueForKey:@"description"], [fresh.surfaces valueForKey:@"description"]);
    for (NSUInteger i = 0; i < skin.surfaces.count && i < fresh.surfaces.count; i++) {
        XCTAssertTrue(NSEqualRanges(skin.surfaces[i].surface.range, fresh.surfaces[i].surface.range), @"%@", skin.surfaces[i]);
        XCTAssertTrue(NSEqualRanges(skin.surfaces[i].shader.range, fresh.surfaces[i].shader.range), @"%@", skin.surfaces[i]);
        XCTAssertEqual(skin.surfaces[i].isTag, fresh.surfaces[i].isTag);
    }
    XCTAssertEqual(skin.numSurfaces, fresh.numSurfaces);
}

- (void)testItsSurfaces {
    UDSkin *skin = [UDSkin skinOfText:UDData(UDSkinText) name:@"models/players/ud/head_default.skin"];
    XCTAssertEqual(skin.surfaces.count, 5u);
    XCTAssertEqual(skin.numSurfaces, 3);
    XCTAssertFalse(skin.usesDefaultSkin);
    XCTAssertTrue(skin.surfaces[0].isTag);
    XCTAssertNil(skin.surfaces[0].shader, @"a tag's line: no shader read");
    XCTAssertEqualObjects(skin.surfaces[1].surface.text, @"H_Head");
    XCTAssertEqualObjects(skin.surfaces[1].name, @"h_head", @"lower-cased");
    XCTAssertEqualObjects(skin.surfaces[1].shader.text, @"models/players/ud/head.tga");
    XCTAssertEqualObjects(skin.surfaces[2].shader.text, @"models/players/ud/visor", @"quoted");
    XCTAssertEqual(skin.surfaces[2].shader.range.length, UDData(@"\"models/players/ud/visor\"").length, @"its quotes with it");
    XCTAssertEqual(skin.problems.count, 0u);

    UDSkin *tags = [UDSkin skinOfText:UDData(@"tag_torso,\ntag_head,\n") name:@"t.skin"];
    XCTAssertTrue(tags.usesDefaultSkin);

    UDSkin *cut = [UDSkin skinOfText:UDData(@"h_head,") name:@"c.skin"];
    XCTAssertEqual(cut.numSurfaces, 1);
    XCTAssertNil(cut.surfaces[0].shader, @"the file ends before it");

    NSMutableString *many = [NSMutableString string];
    for (int i = 0; i < UD_MAX_SKIN_SURFACES + 2; i++) [many appendFormat:@"s%d,x\n", i];
    UDSkin *full = [UDSkin skinOfText:UDData(many) name:@"m.skin"];
    XCTAssertEqual(full.numSurfaces, UD_MAX_SKIN_SURFACES);
    XCTAssertTrue(full.surfaces.lastObject.isIgnored);
    XCTAssertEqual(full.problems.count, 1u);
}

- (void)testANameIsItsTokenAlone {
    NSData *text = UDData(UDSkinText);
    UDSkin *skin = [UDSkin skinOfText:text name:@"a.skin"];
    NSString *problem = nil;
    UDTextEdit *edit = [skin setField:UDSkinFieldShader ofSurface:2 to:@"models/players/ud/glass" inText:text problem:&problem];
    XCTAssertNotNil(edit, @"%@", problem);
    text = [edit applyTo:text];
    XCTAssertEqualObjects([[NSString alloc] initWithData:text encoding:NSISOLatin1StringEncoding],
                          [UDSkinText stringByReplacingOccurrencesOfString:@"\"models/players/ud/visor\"" withString:@"models/players/ud/glass"]);
    [self assertSkin:skin reads:text];

    edit = [skin setField:UDSkinFieldSurface ofSurface:1 to:@"h_face" inText:text problem:&problem];
    text = [edit applyTo:text];
    XCTAssertEqualObjects(skin.surfaces[1].name, @"h_face");
    [self assertSkin:skin reads:text];

    XCTAssertNil([skin setField:UDSkinFieldShader ofSurface:1 to:@"a,b" inText:text problem:&problem], @"a comma ends a name");
    XCTAssertNil([skin setField:UDSkinFieldShader ofSurface:0 to:@"x" inText:text problem:&problem], @"a tag has no shader");
}

- (void)testSurfacesAreAddedTakenOutAndPutBack {
    NSData *text = UDData(UDSkinText);
    UDSkin *skin = [UDSkin skinOfText:text name:@"a.skin"];
    UDTextEdit *edit = [skin addSurface:@"h_chin" shader:@"models/players/ud/chin" inText:text problem:NULL];
    NSData *added = [edit applyTo:text];
    XCTAssertEqualObjects([[NSString alloc] initWithData:added encoding:NSISOLatin1StringEncoding],
                          [UDSkinText stringByAppendingString:@"h_chin,models/players/ud/chin\n"]
                          , @"after the last line");
    // (the last line's break stays the file's last)
    [self assertSkin:skin reads:added];
    XCTAssertEqual(skin.numSurfaces, 4);

    edit = [skin removeSurface:1 inText:added];
    NSString *removed = UDLatin1String(added, edit.range);
    NSData *without = [edit applyTo:added];
    XCTAssertFalse([[[NSString alloc] initWithData:without encoding:NSISOLatin1StringEncoding] containsString:@"H_Head"]);
    [self assertSkin:skin reads:without];

    edit = [skin insertSurfaceText:removed at:edit.range.location index:1 inText:without];
    XCTAssertEqualObjects([edit applyTo:without], added);
    [self assertSkin:skin reads:added];

    // a file of none
    NSData *empty = [NSData data];
    UDSkin *none = [UDSkin skinOfText:empty name:@"e.skin"];
    NSData *one = [[none addSurface:@"h_head" shader:@"x" inText:empty problem:NULL] applyTo:empty];
    XCTAssertEqualObjects([[NSString alloc] initWithData:one encoding:NSISOLatin1StringEncoding], @"h_head,x\n");
    XCTAssertEqual(none.numSurfaces, 1);
}

@end
