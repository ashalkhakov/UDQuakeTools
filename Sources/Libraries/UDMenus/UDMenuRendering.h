/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuRendering.h — the renderer as Team Arena's menus call it: the
 * trap_R_* calls of ui_shared.c's display context (ioq3's ui_main.c,
 * cg_main.c fill it with them), a shader's qhandle_t an object (nil for 0).
 * UDMenuRenderer draws with the game's shaders; a test records the calls.
 */

#import <Foundation/Foundation.h>

@class UDMenuFontInfo, UDMenuJAFont;

NS_ASSUME_NONNULL_BEGIN

@protocol UDMenuRendering <NSObject>

/// trap_R_RegisterShaderNoMip: R_FindShader( name, LIGHTMAP_2D, qfalse )'s
/// shader, the same one for the same name; nil (0) for an empty name, or one
/// that defaulted.
- (nullable id)registerShaderNoMip:(NSString *)name;

/// trap_R_RegisterFont( fontName, pointSize, &font ): the font of the
/// fonts/fontImage_<pointSize>.dat file (12 for a point size of 0 or less),
/// its glyphs' shaders registered; nil where it is not there (the font then
/// left as it was).
- (nullable UDMenuFontInfo *)registerFont:(NSString *)fontName pointSize:(int)pointSize;

@optional
/// A Jedi Academy font: the one of fonts/<name's last component>.fontdat,
/// its shader fonts/<that name> registered; the same one for the same name.
/// A font whose every number is 0 where the file is not there.
- (UDMenuJAFont *)registerJAFont:(NSString *)fontName;

@required
/// trap_R_SetColor: the color of the pictures drawn from now on; nil white.
- (void)setColor:(nullable const float *)rgba;

/// trap_R_DrawStretchPic: @a shader (nil: the default shader) over the
/// screen's rect, its texture from @a s1 @a t1 to @a s2 @a t2.
- (void)drawStretchPicX:(float)x y:(float)y w:(float)w h:(float)h
                     s1:(float)s1 t1:(float)t1 s2:(float)s2 t2:(float)t2 shader:(nullable id)shader;

@end

NS_ASSUME_NONNULL_END
