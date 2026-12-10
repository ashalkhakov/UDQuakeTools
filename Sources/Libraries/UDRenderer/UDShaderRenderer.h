/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDShaderRenderer.h — an idTech 3 shader drawn as its renderer's
 * RB_StageIteratorGeneric draws a surface with it (tr_shade.c,
 * tr_shade_calc.c: ioq3's renderergl1, iortcw's, OpenJK's rd-vanilla),
 * ported: the deforms, each stage's colors and texture coordinates, its
 * image (an animMap's frame) and its GL state. What it draws is a list of
 * triangles (UDTriangleList): GL draws it (UDGuiGLView), or the software
 * renderer (UDSoftwareRenderer's -drawTriangles:).
 */

#import <Foundation/Foundation.h>
#import "UDGame.h"

@class idFileSystem, UDImage, UDShaderParser, UDTriangleList;

NS_ASSUME_NONNULL_BEGIN

/**
 * The surface is a 128-unit square facing the view, made of 8 × 8 quads
 * as RB_AddQuadStampExt makes a sprite's (its texture once over it, its
 * vertex colors white), on a model entity at the origin: the scene the
 * game's menus draw a model in (RDF_NOWORLDMODEL), so its light is
 * R_SetupEntityLighting's without a world (ambient and directed 150, the
 * minimum 32 added, from tr.sunDirection: the shader's q3map_sun, else
 * the one RE_LoadWorldMap sets). The view looks down −X at it from 80
 * units, fov 90. Windowed, as an editor is: no overbright bits
 * (tr.identityLight 1). No fog, no dynamic lights.
 */
@interface UDShaderRenderer : NSObject

- (instancetype)initWithGame:(UDGameType)game fileSystem:(nullable idFileSystem *)fileSystem;

@property (nonatomic, readonly) UDGameType game;
/// The picture's side, in pixels (256 at first): the triangles are in it.
@property (nonatomic) int size;
/// The entity's shaderRGBA (rgbGen entity's, alphaGen entity's): white,
/// opaque at first.
@property (nonatomic, readonly) unsigned char *entityColor;     // 4

/// The triangles @a shader is drawn with at @a time seconds (the
/// refdef's floatTime; the shader's clampTime clamps it), in the order
/// its stages draw them: its stages to the first FinishShader turned off,
/// or, for one that defaulted, tr.defaultShader's (RE_RegisterShader
/// gives a model that). Empty when the game would stop on an error (see
/// problem).
- (UDTriangleList *)trianglesOfShader:(UDShaderParser *)shader time:(double)time;

/// RB_SetGL2D: what is drawn from now on to -end2D is 2D, into @a list,
/// in the picture's own coordinates (x right, y down: the UI's 640 × 480
/// when it is that size), at @a time seconds (backEnd.refdef.floatTime),
/// on backEnd.entity2D (nothing set on it: no light, its color 0). The
/// color white.
- (void)begin2DInto:(UDTriangleList *)list time:(double)time;
/// RE_SetColor: the vertex color of the pictures from now on (nil white).
- (void)setColor2D:(nullable const float *)rgba;
/// RE_StretchPic, as RB_StretchPic adds it to the surface: a quad of
/// @a shader (R_FindShader's), its texture @a s1 @a t1 to @a s2 @a t2 over it.
/// A surface is drawn when the shader changes, or it is full.
- (void)stretchPicX:(float)x y:(float)y w:(float)w h:(float)h
                 s1:(float)s1 t1:(float)t1 s2:(float)s2 t2:(float)t2 shader:(UDShaderParser *)shader;
/// The last surface drawn; 2D no more.
- (void)end2D;

/// The ri.Error the last list met (TableForFunc's), the game dropping
/// to its console on it; nil for none.
@property (nonatomic, copy, readonly, nullable) NSString *problem;

/// What of @a shader is not drawn here, one sentence each: a sky's box
/// and clouds, a cinematic's frames, a projection shadow's ground, Jedi
/// Academy's surface sprites and glow.
- (NSArray<NSString *> *)notesOnShader:(UDShaderParser *)shader;

/// The image @a name as R_FindImageFile loads it for the game, loaded
/// once; nil for none.
- (nullable UDImage *)imageNamed:(NSString *)name;

@end

NS_ASSUME_NONNULL_END
