/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuJAFont.h — Jedi Academy's CFontInfo (OpenJK's rd-common/tr_font.cpp),
 * as RE_RegisterFont reads it from fonts/<name>.fontdat (dfontdat_t,
 * qcommon/qfiles.h): 256 glyphs in one picture, the shader fonts/<name>,
 * and the font's point size, height, ascender and descender. Its measures
 * are RE_Font_StrLenPixels's and RE_Font_HeightPixels's; the display draws
 * it as RE_Font_DrawString does. Western text alone: no Asian glyph pages,
 * no SBCS override (the game's English).
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#define UD_JA_GLYPH_COUNT 256

/// glyphInfo_t (Jedi Academy's)
typedef struct {
    short width;            // number of pixels wide
    short height;           // number of scan lines
    short horizAdvance;     // number of pixels to advance to the next char
    short horizOffset;      // x offset into space to render glyph
    int baseline;           // y offset
    float s;                // x start tex coord
    float t;                // y start tex coord
    float s2;               // x end tex coord
    float t2;               // y end tex coord
} UDMenuJAGlyph;

@interface UDMenuJAFont : NSObject

/// CFontInfo( name ): @a data the file fonts/<name>.fontdat's (nil where
/// there is none), read where it is sizeof( dfontdat_t ) long; else a font
/// of no height (it draws nothing that shows).
- (instancetype)initWithData:(nullable NSData *)data name:(NSString *)name;

/// m_sFontName: "fonts/<name>", the name of its shader.
@property (nonatomic, copy, readonly) NSString *fontName;
@property (nonatomic, readonly) int pointSize;
@property (nonatomic, readonly) int height;
@property (nonatomic, readonly) int ascender;
@property (nonatomic, readonly) int descender;
/// m_bIsFakeAlienLanguage: aurabesh's.
@property (nonatomic, readonly) BOOL isFakeAlienLanguage;
/// mShader: the renderer's handle of its shader, nil for 0.
@property (nonatomic, strong, nullable) id shader;

/// GetLetter: the glyph of @a letter (its low byte).
- (const UDMenuJAGlyph *)glyphOf:(unsigned int)letter;
/// GetLetterHorizAdvance: its advance, '.''s where it has none.
- (int)horizAdvanceOf:(unsigned int)letter;

/// RE_Font_StrLenPixels: the widest line of @a text (^ digit colour codes
/// not counted), at @a scale, rounded up.
- (int)strLenPixels:(const char *)text scale:(float)scale;
/// RE_Font_HeightPixels
- (int)heightPixelsAtScale:(float)scale;

@end

NS_ASSUME_NONNULL_END
