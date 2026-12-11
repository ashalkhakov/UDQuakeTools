/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuJAFont.h — a Jedi Academy font: a .fontdat file's glyphs (256 of
 * them, one per byte) and its sizes, measured as the menus measure text.
 * The renderer reads one per name and registers its shader.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// The size of a .fontdat file; a file of another size is no font.
#define UD_JA_FONTDAT_SIZE 7180
#define UD_JA_GLYPH_COUNT 256

/// A glyph as the .fontdat file has it.
typedef struct {
    int width;          // its picture's size, in pixels
    int height;
    int advance;        // how far the next glyph starts
    int xOffset;        // how far right of the pen it is drawn
    int baseline;       // how far above the line its top is
    float s1, t1, s2, t2;   // its corners in the picture, 0 to 1
} UDMenuJAGlyph;

@interface UDMenuJAFont : NSObject

/// The font of @a data (a .fontdat file's bytes; nil, or a file of another
/// size, a font whose every number is 0), named @a name ("fonts/ergoec",
/// "ergoec": its last path component is the font's).
- (instancetype)initWithData:(nullable NSData *)data name:(NSString *)name;

/// The name it was asked by.
@property (nonatomic, readonly, copy) NSString *name;
/// fonts/<the name's last component>: its picture's shader, and the
/// .fontdat's path less the extension.
@property (nonatomic, readonly, copy) NSString *shaderName;
+ (NSString *)shaderNameOf:(NSString *)name;
+ (NSString *)fileNameOf:(NSString *)name;

@property (nonatomic, readonly) int pointSize;
@property (nonatomic, readonly) int height;
@property (nonatomic, readonly) int ascender;
@property (nonatomic, readonly) int descender;
/// Whether it is the alien alphabet (aurabesh).
@property (nonatomic, readonly) BOOL isAlienAlphabet;
/// Its picture's shader, as the renderer registered it (nil for none).
@property (nonatomic, strong, nullable) id shader;

/// The glyph of @a byte.
- (const UDMenuJAGlyph *)glyphOf:(unsigned char)byte;
/// How far @a byte moves the pen: its advance, or the full stop's where
/// it has none.
- (int)advanceOf:(unsigned char)byte;
/// The width of @a text (bytes, NUL-ended) at @a scale: its widest line's
/// advances, a ^ and a digit counted as nothing, rounded up.
- (int)widthOf:(nullable const char *)text scale:(float)scale;
/// The height of a line at @a scale: the point size scaled, truncated.
- (int)heightAtScale:(float)scale;

@end

NS_ASSUME_NONNULL_END
