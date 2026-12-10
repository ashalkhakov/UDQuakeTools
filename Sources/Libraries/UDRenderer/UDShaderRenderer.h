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

/// refEntityType_t (Jedi Academy's tr_types.h): what an entity is drawn as.
typedef NS_ENUM(int, UDRefEntityType) {
    UDRefEntityModel,
    UDRefEntityPoly,
    UDRefEntitySprite,
    UDRefEntityOrientedQuad,
    UDRefEntityBeam,
    UDRefEntitySaberGlow,
    UDRefEntityElectricity,
    UDRefEntityPortalSurface,
    UDRefEntityLine,
    UDRefEntityOrientedLine,
    UDRefEntityCylinder,
    UDRefEntityEntChain
};

/// renderfx bits the generated surfaces read.
enum {
    UDRenderFxDepthHack = 0x00008,  // RF_DEPTHHACK
    UDRenderFxForked = 0x04000,     // RF_FORKED: lightning forks
    UDRenderFxTapered = 0x08000,    // RF_TAPERED: lightning tapers
    UDRenderFxGrow = 0x10000        // RF_GROW: lightning grows over its life
};

/// miniRefEntity_t: an entity of a scene.
typedef struct {
    UDRefEntityType reType;
    int renderfx;
    /// RT_ORIENTED_QUAD's and RT_CYLINDER's axis; RT_ELECTRICITY's
    /// axis[0] is its chaos, its duration and its end time.
    float axis[3][3];
    float origin[3];
    /// RT_LINE's, RT_CYLINDER's and RT_ELECTRICITY's other end.
    float oldorigin[3];
    /// The shader (nil: tr.defaultShader).
    __unsafe_unretained UDShaderParser *_Nullable customShader;
    unsigned char shaderRGBA[4];
    float shaderTexCoord[2];
    float radius;
    /// Degrees; RT_CYLINDER's second size.
    float rotation;
    /// Seconds taken off the scene's time for its shader.
    float shaderTime;
    /// RT_ELECTRICITY's random seed.
    int frame;
} UDRefEntity;

/// polyVert_t
typedef struct {
    float xyz[3];
    float st[2];
    unsigned char modulate[4];
} UDPolyVert;

/// refdef_t: the view a scene is drawn from.
typedef struct {
    int width, height;
    float fovX, fovY;
    float vieworg[3];
    /// Forward, left, up.
    float viewaxis[3][3];
    /// Milliseconds.
    int time;
} UDRefDef;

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

#pragma mark - A scene (tr_scene.cpp, tr_surface.cpp's generated surfaces)

/// A 3D scene, as Jedi Academy's multiplayer renderer draws one (OpenJK's
/// codemp/rd-vanilla): RE_ClearScene, then the entities and polys of a
/// frame (RE_AddRefEntityToScene, RE_AddPolyToScene), then RE_RenderScene
/// from a view. Their surfaces are sorted as R_SortDrawSurfs sorts them
/// (by their shaders' sort, then the order the shaders came in, then the
/// entity's, polys last), each made as tr_surface.cpp makes it (a sprite,
/// an oriented quad, a line, a cylinder, a bolt of electricity, a poly)
/// and drawn with its shader as RB_RenderDrawSurfList draws it: the
/// entity's shaderRGBA its rgbGen entity's, its shaderTime taken off the
/// time. Models are not drawn. There is no depth buffer: what is drawn
/// later is over what came before.
- (void)clearScene;
/// RE_AddRefEntityToScene: a copy of @a entity (its shader kept while the
/// scene is).
- (void)addRefEntityToScene:(const UDRefEntity *)entity;
/// RE_AddPolyToScene: a polygon of @a count vertices (a fan) drawn with
/// @a shader (nil: tr.defaultShader).
- (void)addPolyToScene:(nullable UDShaderParser *)shader verts:(const UDPolyVert *)verts count:(int)count;
/// RE_RenderScene: the scene seen from @a refdef, into @a list (in a
/// picture of the refdef's width and height), at its time.
- (void)renderScene:(const UDRefDef *)refdef into:(UDTriangleList *)list;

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
