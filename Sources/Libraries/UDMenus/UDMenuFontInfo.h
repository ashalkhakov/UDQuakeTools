/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuFontInfo.h — idTech 3's fontInfo_t (ioq3's qcommon/q_shared.h), as
 * RE_RegisterFont (renderercommon/tr_font.c) reads it from the game's
 * fonts/fontImage_<point size>.dat: 256 glyphs, each a piece of a font
 * image (its shader), and the scale they are drawn at.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#define UD_GLYPHS_PER_FONT 256      // GLYPH_START 0 to GLYPH_END 255

/// glyphInfo_t, its shader apart.
typedef struct {
    int height;         // number of scan lines
    int top;            // top of glyph in buffer
    int bottom;         // bottom of glyph in buffer
    int pitch;          // width for copying
    int xSkip;          // x adjustment
    int imageWidth;     // width of actual image
    int imageHeight;    // height of actual image
    float s;            // x offset in image where glyph starts
    float t;            // y offset in image where glyph starts
    float s2;
    float t2;
} UDMenuGlyphInfo;

@interface UDMenuFontInfo : NSObject

/// The font no file gave: every glyph 0 (the UI's Assets before a font is
/// registered, or when RE_RegisterFont fails).
- (instancetype)init;

/// RE_RegisterFont's read of @a data, the .dat file @a name: nil unless it
/// is sizeof( fontInfo_t ) long, as the engine reads no other.
- (nullable instancetype)initWithData:(NSData *)data name:(NSString *)name;

/// The file's name ("fonts/fontImage_12.dat"), as RE_RegisterFont sets it.
@property (nonatomic, copy, readonly) NSString *name;
@property (nonatomic, readonly) float glyphScale;

/// The glyph of character @a index (0–255).
- (const UDMenuGlyphInfo *)glyphAt:(int)index;
/// Its shaderName: the shader RE_RegisterFont registers for it.
- (NSString *)shaderNameOfGlyph:(int)index;
/// Its glyph handle: the shader registered, nil for 0.
- (nullable id)shaderOfGlyph:(int)index;
- (void)setShader:(nullable id)shader ofGlyph:(int)index;

@end

NS_ASSUME_NONNULL_END
