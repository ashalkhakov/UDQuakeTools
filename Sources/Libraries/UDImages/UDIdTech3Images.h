/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIdTech3Images.h — images as idTech 3's renderers load them: ioq3's
 * R_FindImageFile and R_LoadImage (renderergl1/tr_image.c), iortcw's, and
 * OpenJK's (rd-vanilla, rd-common/tr_image_load.cpp), their built-in
 * images (R_CreateBuiltinImages) and what Upload32 does to a picture's
 * size. No GL: an image is its 32-bit RGBA bytes.
 */

#import <Foundation/Foundation.h>
#import "UDImageProgram.h"
#import "UDGame.h"

@class idFileSystem;

NS_ASSUME_NONNULL_BEGIN

@interface UDImage (UDIdTech3)

/// The image R_FindImageFile gives @a name in @a game: a built-in one
/// ("*white", "*default", "*identityLight", "*scratch", "*dlight", "*fog"),
/// or R_LoadImage's: the name as given by its extension's loader, then
/// without its extension by the others, in the game's order (ioq3's tga,
/// jpg, jpeg, png, pcx, bmp; RTCW's the same; Jedi Academy's jpg, png,
/// tga), the picture then made a power of two as Upload32 makes it
/// (r_roundImagesDown's; r_picmip 0, the game's full detail). Jedi
/// Academy's refuses a picture whose sides are not powers of two. Nil for
/// none, with @a problem a loader's error when it has one; a .pvr is not
/// decoded.
+ (nullable UDImage *)ud_idTech3ImageNamed:(NSString *)name
                                       game:(UDGameType)game
                                 fileSystem:(nullable idFileSystem *)fileSystem
                                    problem:(NSString * _Nullable * _Nullable)problem;

/// R_CreateBuiltinImages' image @a name (windowed: tr.identityLightByte
/// 255), nil for a name that is not one. "*scratch" is a cinematic's
/// before its first frame.
+ (nullable UDImage *)ud_idTech3BuiltinImageNamed:(NSString *)name game:(UDGameType)game;

@end

NS_ASSUME_NONNULL_END
