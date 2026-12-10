/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDShaderParser.h — ioq3's ParseShader (renderergl1/tr_shader.c), ported
 * over idLexer, with the shader_t it fills; and, as the parse goes, where
 * in the text each keyword it reads is. iortcw's (SP) and OpenJK's
 * (rd-vanilla) are ioq3's with what each adds or does differently.
 */

#import <Foundation/Foundation.h>
#import "UDDeclKeywordDecl.h"
#import "UDGame.h"
#import "idFileAccess.h"

@class UDDeclTextProblem;

NS_ASSUME_NONNULL_BEGIN

// tr_local.h's enums, as ioq3 has them; another game's additions after them.
// A shader's sort is a number, not one of these: ioq3's and RTCW's numbers
// are UDShaderSort's, Jedi Academy's UDShaderSortJKA's.
typedef NS_ENUM(int, UDShaderSort) {
    UDShaderSortBad, UDShaderSortPortal, UDShaderSortEnvironment, UDShaderSortOpaque, UDShaderSortDecal,
    UDShaderSortSeeThrough, UDShaderSortBanner, UDShaderSortFog, UDShaderSortUnderwater, UDShaderSortBlend0,
    UDShaderSortBlend1, UDShaderSortBlend2, UDShaderSortBlend3, UDShaderSortBlend6, UDShaderSortStencilShadow,
    UDShaderSortAlmostNearest, UDShaderSortNearest
};
// OpenJK's shaderSort_t: five body part sorts after the banner.
typedef NS_ENUM(int, UDShaderSortJKA) {
    UDShaderSortJKABad, UDShaderSortJKAPortal, UDShaderSortJKAEnvironment, UDShaderSortJKAOpaque,
    UDShaderSortJKADecal, UDShaderSortJKASeeThrough, UDShaderSortJKABanner, UDShaderSortJKAInside,
    UDShaderSortJKAMidInside, UDShaderSortJKAMiddle, UDShaderSortJKAMidOutside, UDShaderSortJKAOutside,
    UDShaderSortJKAFog, UDShaderSortJKAUnderwater, UDShaderSortJKABlend0, UDShaderSortJKABlend1,
    UDShaderSortJKABlend2, UDShaderSortJKABlend3, UDShaderSortJKABlend6, UDShaderSortJKAStencilShadow,
    UDShaderSortJKAAlmostNearest, UDShaderSortJKANearest
};
typedef NS_ENUM(int, UDShaderGenFunc) {
    UDShaderGenFuncNone, UDShaderGenFuncSin, UDShaderGenFuncSquare, UDShaderGenFuncTriangle,
    UDShaderGenFuncSawtooth, UDShaderGenFuncInverseSawtooth, UDShaderGenFuncNoise,
    UDShaderGenFuncRandom               // Jedi Academy
};
typedef NS_ENUM(int, UDShaderDeformation) {
    UDShaderDeformNone, UDShaderDeformWave, UDShaderDeformNormals, UDShaderDeformBulge, UDShaderDeformMove,
    UDShaderDeformProjectionShadow, UDShaderDeformAutosprite, UDShaderDeformAutosprite2, UDShaderDeformText0
    // … UDShaderDeformText0 + 7
};
typedef NS_ENUM(int, UDShaderAlphaGen) {
    UDShaderAlphaGenIdentity, UDShaderAlphaGenSkip, UDShaderAlphaGenEntity, UDShaderAlphaGenOneMinusEntity,
    UDShaderAlphaGenVertex, UDShaderAlphaGenOneMinusVertex, UDShaderAlphaGenLightingSpecular,
    UDShaderAlphaGenWaveform, UDShaderAlphaGenPortal, UDShaderAlphaGenConst,
    UDShaderAlphaGenNormalZFade,        // RTCW
    UDShaderAlphaGenBlend, UDShaderAlphaGenDot, UDShaderAlphaGenOneMinusDot     // Jedi Academy
};
typedef NS_ENUM(int, UDShaderColorGen) {
    UDShaderColorGenBad, UDShaderColorGenIdentityLighting, UDShaderColorGenIdentity, UDShaderColorGenEntity,
    UDShaderColorGenOneMinusEntity, UDShaderColorGenExactVertex, UDShaderColorGenVertex,
    UDShaderColorGenOneMinusVertex, UDShaderColorGenWaveform, UDShaderColorGenLightingDiffuse,
    UDShaderColorGenFog, UDShaderColorGenConst,
    UDShaderColorGenLightingDiffuseEntity, UDShaderColorGenLightmapStyle       // Jedi Academy
};
typedef NS_ENUM(int, UDShaderTexCoordGen) {
    UDShaderTexCoordGenBad, UDShaderTexCoordGenIdentity, UDShaderTexCoordGenLightmap, UDShaderTexCoordGenTexture,
    UDShaderTexCoordGenEnvironmentMapped, UDShaderTexCoordGenFog, UDShaderTexCoordGenVector,
    UDShaderTexCoordGenFireRiseEnvMapped,   // RTCW
    UDShaderTexCoordGenLightmap1, UDShaderTexCoordGenLightmap2, UDShaderTexCoordGenLightmap3    // Jedi Academy
};
typedef NS_ENUM(int, UDShaderFogAdjust) {
    UDShaderFogAdjustNone, UDShaderFogAdjustModulateRGB, UDShaderFogAdjustModulateRGBA, UDShaderFogAdjustModulateAlpha
};
typedef NS_ENUM(int, UDShaderTexModType) {
    UDShaderTexModNone, UDShaderTexModTransform, UDShaderTexModTurbulent, UDShaderTexModScroll,
    UDShaderTexModScale, UDShaderTexModStretch, UDShaderTexModRotate, UDShaderTexModEntityTranslate,
    UDShaderTexModSwap                  // RTCW
};
typedef NS_ENUM(int, UDShaderCull) { UDShaderCullFrontSided, UDShaderCullBackSided, UDShaderCullTwoSided };

// tr_local.h's GLS_ bits a stage's stateBits are made of (idTech 3's; not Doom 3's).
typedef NS_OPTIONS(unsigned, UDShaderStateBits) {
    UDShaderGLSSrcBlendZero             = 0x00000001,
    UDShaderGLSSrcBlendOne              = 0x00000002,
    UDShaderGLSSrcBlendDstColor         = 0x00000003,
    UDShaderGLSSrcBlendOneMinusDstColor = 0x00000004,
    UDShaderGLSSrcBlendSrcAlpha         = 0x00000005,
    UDShaderGLSSrcBlendOneMinusSrcAlpha = 0x00000006,
    UDShaderGLSSrcBlendDstAlpha         = 0x00000007,
    UDShaderGLSSrcBlendOneMinusDstAlpha = 0x00000008,
    UDShaderGLSSrcBlendAlphaSaturate    = 0x00000009,
    UDShaderGLSSrcBlendBits             = 0x0000000f,
    UDShaderGLSDstBlendZero             = 0x00000010,
    UDShaderGLSDstBlendOne              = 0x00000020,
    UDShaderGLSDstBlendSrcColor         = 0x00000030,
    UDShaderGLSDstBlendOneMinusSrcColor = 0x00000040,
    UDShaderGLSDstBlendSrcAlpha         = 0x00000050,
    UDShaderGLSDstBlendOneMinusSrcAlpha = 0x00000060,
    UDShaderGLSDstBlendDstAlpha         = 0x00000070,
    UDShaderGLSDstBlendOneMinusDstAlpha = 0x00000080,
    UDShaderGLSDstBlendBits             = 0x000000f0,
    UDShaderGLSDepthMaskTrue            = 0x00000100,
    UDShaderGLSPolyModeLine             = 0x00001000,
    UDShaderGLSDepthTestDisable         = 0x00010000,
    UDShaderGLSDepthFuncEqual           = 0x00020000,
    UDShaderGLSAtestGT0                 = 0x10000000,
    UDShaderGLSAtestLT80                = 0x20000000,
    UDShaderGLSAtestGE80                = 0x40000000,
    UDShaderGLSAtestGEC0                = 0x80000000,   // Jedi Academy's GE192
    UDShaderGLSAtestBits                = 0xF0000000,
};

// imgFlags_t: how an image is asked for.
typedef NS_OPTIONS(int, UDShaderImageFlags) {
    UDShaderImageFlagMipmap      = 0x0001,
    UDShaderImageFlagPicmip      = 0x0002,
    UDShaderImageFlagNoCompression = 0x0010,        // Jedi Academy's noTC
    UDShaderImageFlagClampToEdge = 0x0040,
};

// Jedi Academy's surfaceSprite_t (surfaceSprites and its ss keywords).
typedef NS_ENUM(int, UDShaderSurfaceSpriteType) {
    UDShaderSurfaceSpriteNone, UDShaderSurfaceSpriteVertical, UDShaderSurfaceSpriteOriented,
    UDShaderSurfaceSpriteEffect, UDShaderSurfaceSpriteWeatherFX, UDShaderSurfaceSpriteFlattened
};
typedef NS_ENUM(int, UDShaderSurfaceSpriteFacing) {
    UDShaderSurfaceSpriteFacingNormal, UDShaderSurfaceSpriteFacingUp, UDShaderSurfaceSpriteFacingDown,
    UDShaderSurfaceSpriteFacingAny
};
typedef struct {
    int     surfaceSpriteType;  // UDShaderSurfaceSpriteType
    float   width, height, density, wind, windIdle, fadeDist, fadeMax, fadeScale;
    float   fxAlphaStart, fxAlphaEnd, fxDuration, vertSkew;
    float   variance[2], fxGrow[2];
    int     facing;             // UDShaderSurfaceSpriteFacing
} UDShaderSurfaceSprite;

// Jedi Academy's EGLFogOverride: the color a stage's hardware fog takes.
typedef NS_ENUM(int, UDShaderGLFogOverride) {
    UDShaderGLFogOverrideNone, UDShaderGLFogOverrideBlack, UDShaderGLFogOverrideWhite
};

// waveForm_t, texModInfo_t, deformStage_t, as the engine has them.
typedef struct {
    int     func;               // UDShaderGenFunc
    float   base;
    float   amplitude;
    float   phase;
    float   frequency;
} UDShaderWaveForm;

typedef struct {
    int                 type;   // UDShaderTexModType
    UDShaderWaveForm    wave;           // turb, stretch
    float               matrix[2][2];   // transform
    float               translate[2];
    float               scale[2];       // scale
    float               scroll[2];      // scroll
    float               rotateSpeed;    // rotate
    // (Jedi Academy's has scale, scroll and rotateSpeed in translate: here
    // they are where ioq3's are.)
} UDShaderTexMod;

typedef struct {
    int                 deformation;    // UDShaderDeformation
    float               moveVector[3];
    UDShaderWaveForm    deformationWave;
    float               deformationSpread;
    float               bulgeWidth;
    float               bulgeHeight;
    float               bulgeSpeed;
} UDShaderDeform;

#define UD_SHADER_MAX_STAGES        8
#define UD_SHADER_MAX_TEXMODS       4
#define UD_SHADER_MAX_DEFORMS       3
#define UD_SHADER_MAX_ANIMATIONS    32      // Jedi Academy's; RTCW's 16, ioq3's 8

/// A stage as the parse leaves it (shaderStage_t, its first bundle): its
/// images the names R_FindImageFile would be asked for, not loaded.
@interface UDShaderStageInfo : NSObject
/// NO for one FinishShader turned off (no image).
@property (nonatomic, readonly) BOOL active;
/// Its images: one, or an animMap's frames; "*white" for $whiteimage (and
/// $lightmap, the shader having no lightmap).
@property (nonatomic, copy, readonly) NSArray<NSString *> *imageNames;
@property (nonatomic, readonly) UDShaderImageFlags imageFlags;
@property (nonatomic, readonly) float imageAnimationSpeed;
@property (nonatomic, readonly) BOOL isLightmap;
@property (nonatomic, readonly) BOOL isVideoMap;
@property (nonatomic, copy, readonly, nullable) NSString *videoMapName;
@property (nonatomic, readonly) UDShaderTexCoordGen tcGen;
@property (nonatomic, readonly) const float *tcGenVectors;      // [2][3]
@property (nonatomic, readonly) int numTexMods;
@property (nonatomic, readonly) const UDShaderTexMod *texMods;
@property (nonatomic, readonly) UDShaderColorGen rgbGen;
@property (nonatomic, readonly) UDShaderWaveForm rgbWave;
@property (nonatomic, readonly) UDShaderAlphaGen alphaGen;
@property (nonatomic, readonly) UDShaderWaveForm alphaWave;
@property (nonatomic, readonly) const unsigned char *constantColor;  // 4
@property (nonatomic, readonly) UDShaderStateBits stateBits;
@property (nonatomic, readonly) UDShaderFogAdjust adjustColorsForFog;
@property (nonatomic, readonly) BOOL isDetail;
/// RTCW's: alphaGen normalzfade's bounds; "fog on" (in a nofog shader).
@property (nonatomic, readonly) const float *zFadeBounds;         // 2
@property (nonatomic, readonly) BOOL isFogged;
/// Jedi Academy's: oneshotanimMap, glow, the surface sprites (NULL for
/// none), the hardware fog's color.
@property (nonatomic, readonly) BOOL oneShotAnimMap;
@property (nonatomic, readonly) BOOL glow;
@property (nonatomic, readonly, nullable) const UDShaderSurfaceSprite *surfaceSprite;
@property (nonatomic, readonly) UDShaderGLFogOverride glFogColorOverride;
/// Its place among the text's stages.
@property (nonatomic, readonly) NSInteger textIndex;
@end

/// tr_local.h's lightmapIndex values that are not a map's lightmaps.
enum {
    UDShaderLightmapNone = -1,      // LIGHTMAP_NONE: a model's skin, lit
    UDShaderLightmap2D = -4,        // LIGHTMAP_2D: drawn in 2D
    UDShaderLightmapByVertex = -3   // LIGHTMAP_BY_VERTEX: vertex colors
};

@interface UDShaderParser : NSObject

/// R_FindShader's parse of the shader @a text (with or without its name
/// before its brace), as @a game reads it: InitShader, ParseShader and
/// FinishShader, what it does with an image the name it asks for. With a
/// @a fileSystem, an image or video R_FindImageFile or CIN_PlayCinematic
/// would not find fails the stage as the engine's does; without one, every
/// file is there.
- (instancetype)initWithText:(NSString *)text
                        name:(NSString *)name
                        game:(UDGameType)game
                  fileSystem:(nullable id<idFileSystemReading>)fileSystem;

/// R_FindShader( @a name, @a lightmapIndex, @a mipRawImage ): @a text,
/// the shader the shader files define of that name, parsed as above; or,
/// for nil (none defines it), the shader it makes of the image of that
/// name: its default shader when there is none. RE_RegisterShaderNoMip's is
/// UDShaderLightmap2D without mipmaps (a menu's pictures, a font's glyphs).
- (instancetype)initWithText:(nullable NSString *)text
                        name:(NSString *)name
               lightmapIndex:(int)lightmapIndex
                 mipRawImage:(BOOL)mipRawImage
                        game:(UDGameType)game
                  fileSystem:(nullable id<idFileSystemReading>)fileSystem;

/// The surfaceparm names @a game's ParseSurfaceParm knows (its infoParms'),
/// in its table's order.
+ (NSArray<NSString *> *)surfaceParmNamesForGame:(UDGameType)game;

/// Its warnings (ri.Printf's PRINT_WARNING), by line from the text's first.
@property (nonatomic, copy, readonly) NSArray<UDDeclTextProblem *> *problems;
/// shader.defaultShader: ParseShader failed (an error, or no stages in a
/// shader that is not a sky or fog); RE_RegisterShader gives the default
/// shader for it, a map's surface draws what it parsed.
@property (nonatomic, readonly) BOOL defaulted;
@property (nonatomic, readonly) BOOL explicitlyDefined;

// shader_t's.
@property (nonatomic, copy, readonly) NSString *name;
@property (nonatomic, readonly) float sort;
@property (nonatomic, readonly) int surfaceFlags;
@property (nonatomic, readonly) int contentFlags;
@property (nonatomic, readonly) BOOL entityMergable;
@property (nonatomic, readonly) BOOL isSky;
/// skyParms' boxes: the six images each (rt bk lf ft up dn; Jedi Academy's
/// rt lf bk ft up dn, the face before for one not found, and no inner box),
/// "*default" for one not found; nil for none ("-").
@property (nonatomic, copy, readonly, nullable) NSArray<NSString *> *skyOuterbox;
@property (nonatomic, copy, readonly, nullable) NSArray<NSString *> *skyInnerbox;
@property (nonatomic, readonly) float cloudHeight;
@property (nonatomic, readonly) const float *fogColor;             // 3
@property (nonatomic, readonly) float fogDepthForOpaque;
@property (nonatomic, readonly) float portalRange;
@property (nonatomic, readonly) UDShaderCull cullType;
@property (nonatomic, readonly) BOOL polygonOffset;
@property (nonatomic, readonly) BOOL noMipMaps;
@property (nonatomic, readonly) BOOL noPicMip;
@property (nonatomic, readonly) int numDeforms;
@property (nonatomic, readonly) const UDShaderDeform *deforms;
@property (nonatomic, readonly) double clampTime;
@property (nonatomic, readonly) int numUnfoggedPasses;
/// q3map_sun's (tr.sunLight, tr.sunDirection), when it has one (Jedi
/// Academy's sun too).
@property (nonatomic, readonly) BOOL hasSun;
@property (nonatomic, readonly) const float *sunLight;             // 3
@property (nonatomic, readonly) const float *sunDirection;         // 3
/// RTCW's: picmip2 (r_picmip2's), nofog; and what its keywords set
/// beyond the shader (tr's, R_SetFog's, the cvars they set).
@property (nonatomic, readonly) BOOL characterMip;
@property (nonatomic, readonly) BOOL noFog;
@property (nonatomic, copy, readonly, nullable) NSString *sunShaderName;
@property (nonatomic, readonly) float lightGridMulAmbient;          // 0: not set
@property (nonatomic, readonly) float lightGridMulDirected;
/// tr.allowCompress: 1 allowcompress, -1 nocompress, 0 neither.
@property (nonatomic, readonly) int allowCompress;
/// skyfogvars' R_SetFog( FOG_SKY, 0, 5, r, g, b, density ): nil without one.
@property (nonatomic, copy, readonly, nullable) NSArray<NSNumber *> *skyFog;     // r g b density
/// waterfogvars' r_waterFogColor and fogvars' r_mapFogColor, as set.
@property (nonatomic, copy, readonly, nullable) NSString *waterFogColor;
@property (nonatomic, copy, readonly, nullable) NSString *mapFogColor;
/// Jedi Academy's: noTC, a stage with glow, tr.sunSurfaceLight (surfacelight's).
/// Its material is surfaceFlags' low bits (MATERIAL_MASK).
@property (nonatomic, readonly) BOOL noTC;
@property (nonatomic, readonly) BOOL hasGlow;
@property (nonatomic, readonly) int sunSurfaceLight;
/// The stages ParseShader read, in the text's order.
@property (nonatomic, copy, readonly) NSArray<UDShaderStageInfo *> *stages;

/// The text the parse went through: the body's keywords and stages.
@property (nonatomic, copy, readonly) NSArray<UDDeclTextNode *> *body;

@end

NS_ASSUME_NONNULL_END
