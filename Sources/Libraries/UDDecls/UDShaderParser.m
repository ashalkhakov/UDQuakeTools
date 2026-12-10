/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDShaderParser.m — ioq3's renderergl1/tr_shader.c, ported: ParseVector,
 * NameToAFunc, NameToSrcBlendMode, NameToDstBlendMode, NameToGenFunc,
 * ParseWaveForm, ParseTexMod, ParseStage, ParseDeform, ParseSkyParms,
 * ParseSort, ParseSurfaceParm, ParseShader, InitShader and FinishShader
 * (what it decides of the shader: not its multitexture collapse, its stage
 * iterator or its vertex lighting, a renderer's optimizations); and
 * tr_image.c's R_LoadImage, for which files R_FindImageFile would find.
 *
 * COM_ParseExt's text is idLexer's (SHADER_LEXER_FLAGS): COM_ParseExt
 * below is it, over a lexer. An image is the name R_FindImageFile is asked
 * for, not loaded; the cvars read keep their defaults (r_greyscale 0,
 * r_detailTextures 1); the shader has no lightmap (LIGHTMAP_NONE).
 *
 * Each game's renderer is its own: iortcw's (SP) adds its keywords, its
 * surfaceparms and its sixteen animMap frames to ioq3's, as the branches
 * marked RTCW do; OpenJK's (codemp/rd-vanilla) its surface sprites, glow,
 * materials, surfaceparms, sorts, sky and image loading, as the branches
 * marked JKA do. The enums are ioq3's with what each adds after them; a
 * sort is the game's number (SORT).
 *
 * As the parse goes, the keywords it reads from the text are noted where
 * they are (UDDeclTextRecorder): the editor's model is the text the engine
 * read, cut where the engine cut it.
 */

#import "UDShaderParser.h"
#import "UDDeclTextChecker.h"
#import "idDeclManager.h"
#import "idLexer.h"
#import "idToken.h"
#import <math.h>
#import <strings.h>
#import <objc/runtime.h>

#define MAX_QPATH               64
#define MAX_SHADER_STAGES       UD_SHADER_MAX_STAGES
#define TR_MAX_TEXMODS          UD_SHADER_MAX_TEXMODS
#define MAX_SHADER_DEFORMS      UD_SHADER_MAX_DEFORMS
#define MAX_IMAGE_ANIMATIONS    maxImageAnimations
#define MAX_IMAGE_ANIMATIONS_STORAGE UD_SHADER_MAX_ANIMATIONS

#define LIGHTMAP_NONE           -1
#define LIGHTMAP_2D             -4
#define LIGHTMAP_BY_VERTEX      -3
#define GLS_DEFAULT             GLS_DEPTHMASK_TRUE

#define Q_stricmp( a, b )       strcasecmp( ( a ), ( b ) )
#define Q_stricmpn( a, b, n )   strncasecmp( ( a ), ( b ), ( n ) )

#define LERP( a, b, w ) ( ( a ) * ( 1.0f - ( w ) ) + ( b ) * ( w ) )
#define LUMA( red, green, blue ) ( 0.2126f * ( red ) + 0.7152f * ( green ) + 0.0722f * ( blue ) )

// the cvars read, at their defaults
// glConfig, as iortcw's sets it up on a GPU of today: 24 bits of color,
// no texture compression (r_ext_compressed_textures 0 turns it off)
typedef enum { TC_NONE, TC_S3TC, TC_S3TC_ARB, TC_EXT_COMP_S3TC } textureCompression_t;
static struct { int colorBits; textureCompression_t textureCompression; } glConfig = { 24, TC_NONE };

typedef struct { int integer; float value; } cvar_t;
static const cvar_t r_greyscale_cvar = { 0, 0.0f }, r_detailTextures_cvar = { 1, 1.0f };
static const cvar_t *r_greyscale = &r_greyscale_cvar;
static const cvar_t *r_detailTextures = &r_detailTextures_cvar;
static cvar_t r_ext_compressed_textures_cvar = { 0, 0.0f };
static const cvar_t *r_ext_compressed_textures = &r_ext_compressed_textures_cvar;

#pragma mark - tr_local.h

typedef enum {
	SS_BAD,
	SS_PORTAL,			// mirrors, portals, viewscreens
	SS_ENVIRONMENT,		// sky box
	SS_OPAQUE,			// opaque

	SS_DECAL,			// scorch marks, etc.
	SS_SEE_THROUGH,		// ladders, grates, grills that may have small blended edges
						// in addition to alpha test
	SS_BANNER,

	SS_FOG,

	SS_UNDERWATER,		// for items that should be drawn in front of the water plane

	SS_BLEND0,			// regular transparency and filters
	SS_BLEND1,			// generally only used for additive type effects
	SS_BLEND2,
	SS_BLEND3,

	SS_BLEND6,
	SS_STENCIL_SHADOW,
	SS_ALMOST_NEAREST,	// gun smoke puffs

	SS_NEAREST			// blood blobs
} shaderSort_t;

// JKA's: five sorts for body parts after the banner
typedef enum {
	JKA_SS_BAD,
	JKA_SS_PORTAL,
	JKA_SS_ENVIRONMENT,
	JKA_SS_OPAQUE,
	JKA_SS_DECAL,
	JKA_SS_SEE_THROUGH,
	JKA_SS_BANNER,
	JKA_SS_INSIDE,			// inside body parts (i.e. heart)
	JKA_SS_MID_INSIDE,
	JKA_SS_MIDDLE,
	JKA_SS_MID_OUTSIDE,
	JKA_SS_OUTSIDE,			// outside body parts (i.e. ribs)
	JKA_SS_FOG,
	JKA_SS_UNDERWATER,
	JKA_SS_BLEND0,
	JKA_SS_BLEND1,
	JKA_SS_BLEND2,
	JKA_SS_BLEND3,
	JKA_SS_BLEND6,
	JKA_SS_STENCIL_SHADOW,
	JKA_SS_ALMOST_NEAREST,
	JKA_SS_NEAREST
} jkaShaderSort_t;

/// A sort, as the game numbers it.
#define SORT( ss ) ( isJKA ? JKA_##ss : ss )

typedef enum {
	GF_NONE,

	GF_SIN,
	GF_SQUARE,
	GF_TRIANGLE,
	GF_SAWTOOTH,
	GF_INVERSE_SAWTOOTH,

	GF_NOISE,
	GF_RAND				// JKA's

} genFunc_t;

typedef enum {
	DEFORM_NONE,
	DEFORM_WAVE,
	DEFORM_NORMALS,
	DEFORM_BULGE,
	DEFORM_MOVE,
	DEFORM_PROJECTION_SHADOW,
	DEFORM_AUTOSPRITE,
	DEFORM_AUTOSPRITE2,
	DEFORM_TEXT0,
	DEFORM_TEXT1,
	DEFORM_TEXT2,
	DEFORM_TEXT3,
	DEFORM_TEXT4,
	DEFORM_TEXT5,
	DEFORM_TEXT6,
	DEFORM_TEXT7
} deform_t;

typedef enum {
	AGEN_IDENTITY,
	AGEN_SKIP,
	AGEN_ENTITY,
	AGEN_ONE_MINUS_ENTITY,
	AGEN_VERTEX,
	AGEN_ONE_MINUS_VERTEX,
	AGEN_LIGHTING_SPECULAR,
	AGEN_WAVEFORM,
	AGEN_PORTAL,
	AGEN_CONST,
	AGEN_NORMALZFADE,	// RTCW's (Ridah), after its AGEN_ONE_MINUS_ENTITY there
	AGEN_BLEND,			// JKA's, AGEN_BLEND before its AGEN_CONST there
	AGEN_DOT,
	AGEN_ONE_MINUS_DOT
} alphaGen_t;

typedef enum {
	CGEN_BAD,
	CGEN_IDENTITY_LIGHTING,	// tr.identityLight
	CGEN_IDENTITY,			// always (1,1,1,1)
	CGEN_ENTITY,			// grabbed from entity's modulate field
	CGEN_ONE_MINUS_ENTITY,	// grabbed from 1 - entity.modulate
	CGEN_EXACT_VERTEX,		// tess.vertexColors
	CGEN_VERTEX,			// tess.vertexColors * tr.identityLight
	CGEN_ONE_MINUS_VERTEX,
	CGEN_WAVEFORM,			// programmatically generated
	CGEN_LIGHTING_DIFFUSE,
	CGEN_FOG,				// standard fog
	CGEN_CONST,				// fixed color
	CGEN_LIGHTING_DIFFUSE_ENTITY,	// JKA's (diffuse lighting * entity), after its CGEN_LIGHTING_DIFFUSE there
	CGEN_LIGHTMAPSTYLE		// JKA's
} colorGen_t;

typedef enum {
	TCGEN_BAD,
	TCGEN_IDENTITY,			// clear to 0,0
	TCGEN_LIGHTMAP,
	TCGEN_TEXTURE,
	TCGEN_ENVIRONMENT_MAPPED,
	TCGEN_FOG,
	TCGEN_VECTOR,			// S and T from world coordinates
	TCGEN_FIRERISEENV_MAPPED,	// RTCW's, after its TCGEN_ENVIRONMENT_MAPPED there
	TCGEN_LIGHTMAP1,		// JKA's, after its TCGEN_LIGHTMAP there
	TCGEN_LIGHTMAP2,
	TCGEN_LIGHTMAP3
} texCoordGen_t;

typedef enum {
	ACFF_NONE,
	ACFF_MODULATE_RGB,
	ACFF_MODULATE_RGBA,
	ACFF_MODULATE_ALPHA
} acff_t;

typedef UDShaderWaveForm waveForm_t;

typedef enum {
	TMOD_NONE,
	TMOD_TRANSFORM,
	TMOD_TURBULENT,
	TMOD_SCROLL,
	TMOD_SCALE,
	TMOD_STRETCH,
	TMOD_ROTATE,
	TMOD_ENTITY_TRANSLATE,
	TMOD_SWAP				// RTCW's
} texMod_t;

typedef UDShaderDeform deformStage_t;
typedef UDShaderTexMod texModInfo_t;

// JKA's
typedef UDShaderSurfaceSprite surfaceSprite_t;

#define SURFSPRITE_NONE			0
#define SURFSPRITE_VERTICAL		1
#define SURFSPRITE_ORIENTED		2
#define SURFSPRITE_EFFECT		3
#define SURFSPRITE_WEATHERFX	4
#define SURFSPRITE_FLATTENED	5

#define SURFSPRITE_FACING_NORMAL	0
#define SURFSPRITE_FACING_UP		1
#define SURFSPRITE_FACING_DOWN		2
#define SURFSPRITE_FACING_ANY		3

typedef enum {
	GLFOGOVERRIDE_NONE = 0,
	GLFOGOVERRIDE_BLACK,
	GLFOGOVERRIDE_WHITE,

	GLFOGOVERRIDE_MAX
} EGLFogOverride;

typedef enum {
	FP_NONE,		// surface is translucent and will just be adjusted properly
	FP_EQUAL,		// surface is opaque but possibly alpha tested
	FP_LE,			// surface is trnaslucent, but still needs a fog pass (fog surface)
	FP_GLFOG
} fogPass_t;

typedef enum {
	IMGFLAG_NONE           = 0x0000,
	IMGFLAG_MIPMAP         = 0x0001,
	IMGFLAG_PICMIP         = 0x0002,
	IMGFLAG_CUBEMAP        = 0x0004,
	IMGFLAG_NO_COMPRESSION = 0x0010,
	IMGFLAG_NOLIGHTSCALE   = 0x0020,
	IMGFLAG_CLAMPTOEDGE    = 0x0040,
	IMGFLAG_GENNORMALMAP   = 0x0080,
} imgFlags_t;

typedef enum {
	IMGTYPE_COLORALPHA, // for color, lightmap, diffuse, and specular
	IMGTYPE_NORMAL,
	IMGTYPE_NORMALHEIGHT,
	IMGTYPE_DELUXE, // normals are swizzled, deluxe are not
} imgType_t;

// An image: the name R_FindImageFile was asked for, and how; none when its
// name is empty (a NULL image_t *).
typedef struct {
	char			name[MAX_QPATH];
	int				flags;
} image_t;

typedef struct {
	image_t			image[MAX_IMAGE_ANIMATIONS_STORAGE];
	int				numImageAnimations;
	float			imageAnimationSpeed;

	texCoordGen_t	tcGen;
	float			tcGenVectors[2][3];

	int				numTexMods;
	texModInfo_t	*texMods;

	int				videoMapHandle;
	char			videoMapName[MAX_QPATH];
	BOOL			isLightmap;
	BOOL			isVideoMap;

	BOOL			oneShotAnimMap;		// JKA's
} textureBundle_t;

#define NUM_TEXTURE_BUNDLES 2

typedef struct {
	BOOL			active;

	textureBundle_t	bundle[NUM_TEXTURE_BUNDLES];

	waveForm_t		rgbWave;
	colorGen_t		rgbGen;

	waveForm_t		alphaWave;
	alphaGen_t		alphaGen;

	unsigned char	constantColor[4];			// for CGEN_CONST and AGEN_CONST

	unsigned		stateBits;					// GLS_xxxx mask

	acff_t			adjustColorsForFog;

	BOOL			isDetail;

	// RTCW's
	float			zFadeBounds[2];
	BOOL			isFogged;				// used only for shaders that have fog disabled, so we can enable it for individual stages

	// JKA's
	EGLFogOverride	mGLFogColorOverride;
	surfaceSprite_t	ss;
	BOOL			hasSS;					// ss allocated (a surfaceSprite_t *)
	BOOL			glow;					// Whether this object emits a glow or not.
} shaderStage_t;

typedef enum {
	CT_FRONT_SIDED,
	CT_BACK_SIDED,
	CT_TWO_SIDED
} cullType_t;

typedef struct {
	float		cloudHeight;
	image_t		outerbox[6], innerbox[6];
	BOOL		hasOuterbox, hasInnerbox;
} skyParms_t;

typedef struct {
	float		color[3];
	float		depthForOpaque;
} fogParms_t;

typedef struct shader_s {
	char		name[MAX_QPATH];		// game path, including extension
	int			lightmapIndex;			// for a shader to match, both name and lightmapIndex must match

	float		sort;					// lower numbered shaders draw before higher numbered

	BOOL		defaultShader;			// we want to return index 0 if the shader failed to
										// load for some reason, but R_FindShader should
										// still keep a name allocated for it, so if
										// something calls RE_RegisterShader again with
										// the same name, we don't try looking for it again

	BOOL		explicitlyDefined;		// found in a .shader file

	int			surfaceFlags;			// if explicitlyDefined, this will have SURF_* flags
	int			contentFlags;

	BOOL		entityMergable;			// merge across entites optimizable (smoke, blood)

	BOOL		isSky;
	skyParms_t	sky;
	fogParms_t	fogParms;

	float		portalRange;			// distance to fog out at

	cullType_t	cullType;				// CT_FRONT_SIDED, CT_BACK_SIDED, or CT_TWO_SIDED
	BOOL		polygonOffset;			// set for decals and other items that must be offset
	BOOL		noMipMaps;				// for console fonts, 2D elements, etc.
	BOOL		noPicMip;				// for images that must always be full resolution

	BOOL		needsNormal;			// not all shaders will need all data to be gathered
	BOOL		needsST1;
	BOOL		needsST2;
	BOOL		needsColor;

	int			numDeforms;
	deformStage_t	deforms[MAX_SHADER_DEFORMS];

	int			numUnfoggedPasses;

	double		clampTime;				// time this shader is clamped to

	// RTCW's
	BOOL		characterMip;			// use r_picmip2 rather than r_picmip
	BOOL		noFog;

	// JKA's (its sky and fogParms pointers: isSky for a sky)
	BOOL		noTC;					// for images that don't want to be texture compressed (eg skies)
	fogPass_t	fogPass;				// draw a blended pass, possibly with depth test equals
	BOOL		hasGlow;				// True if this shader has a stage with glow in it
} shader_t;

#define GLS_SRCBLEND_ZERO						0x00000001
#define GLS_SRCBLEND_ONE						0x00000002
#define GLS_SRCBLEND_DST_COLOR					0x00000003
#define GLS_SRCBLEND_ONE_MINUS_DST_COLOR		0x00000004
#define GLS_SRCBLEND_SRC_ALPHA					0x00000005
#define GLS_SRCBLEND_ONE_MINUS_SRC_ALPHA		0x00000006
#define GLS_SRCBLEND_DST_ALPHA					0x00000007
#define GLS_SRCBLEND_ONE_MINUS_DST_ALPHA		0x00000008
#define GLS_SRCBLEND_ALPHA_SATURATE				0x00000009
#define		GLS_SRCBLEND_BITS					0x0000000f

#define GLS_DSTBLEND_ZERO						0x00000010
#define GLS_DSTBLEND_ONE						0x00000020
#define GLS_DSTBLEND_SRC_COLOR					0x00000030
#define GLS_DSTBLEND_ONE_MINUS_SRC_COLOR		0x00000040
#define GLS_DSTBLEND_SRC_ALPHA					0x00000050
#define GLS_DSTBLEND_ONE_MINUS_SRC_ALPHA		0x00000060
#define GLS_DSTBLEND_DST_ALPHA					0x00000070
#define GLS_DSTBLEND_ONE_MINUS_DST_ALPHA		0x00000080
#define		GLS_DSTBLEND_BITS					0x000000f0

#define GLS_DEPTHMASK_TRUE						0x00000100

#define GLS_POLYMODE_LINE						0x00001000

#define GLS_DEPTHTEST_DISABLE					0x00010000
#define GLS_DEPTHFUNC_EQUAL						0x00020000

#define GLS_ATEST_GT_0							0x10000000
#define GLS_ATEST_LT_80							0x20000000
#define GLS_ATEST_GE_80							0x40000000
#define GLS_ATEST_GE_C0							0x80000000	// JKA's
#define		GLS_ATEST_BITS						0xF0000000

#pragma mark - surfaceflags.h

#define	CONTENTS_LAVA			8
#define	CONTENTS_SLIME			16
#define	CONTENTS_WATER			32
#define	CONTENTS_FOG			64
#define	CONTENTS_AREAPORTAL		0x8000
#define	CONTENTS_PLAYERCLIP		0x10000
#define	CONTENTS_MONSTERCLIP	0x20000
#define CONTENTS_CLUSTERPORTAL	0x100000
#define CONTENTS_DONOTENTER		0x200000
#define	CONTENTS_ORIGIN			0x1000000	// removed before bsping an entity
#define	CONTENTS_DETAIL			0x8000000	// brushes not used for the bsp
#define	CONTENTS_STRUCTURAL		0x10000000	// brushes used for the bsp
#define	CONTENTS_TRANSLUCENT	0x20000000	// don't consume surface fragments inside
#define	CONTENTS_NODROP			0x80000000	// don't leave bodies or items (death fog, lava)

#define	SURF_NODAMAGE			0x1		// never give falling damage
#define	SURF_SLICK				0x2		// effects game physics
#define	SURF_SKY				0x4		// lighting from environment map
#define	SURF_LADDER				0x8
#define	SURF_NOIMPACT			0x10	// don't make missile explosions
#define	SURF_NOMARKS			0x20	// don't leave missile marks
#define	SURF_FLESH				0x40	// make flesh sounds and effects
#define	SURF_NODRAW				0x80	// don't generate a drawsurface at all
#define	SURF_HINT				0x100	// make a primary bsp splitter
#define	SURF_NOLIGHTMAP			0x400	// surface doesn't need a lightmap
#define	SURF_POINTLIGHT			0x800	// generate lighting info at vertexes
#define	SURF_METALSTEPS			0x1000	// clanking footsteps
#define	SURF_NOSTEPS			0x2000	// no footstep sounds
#define	SURF_NONSOLID			0x4000	// don't collide against curves with this set
#define	SURF_LIGHTFILTER		0x8000	// act as a light filter during q3map -light
#define	SURF_ALPHASHADOW		0x10000	// do per-pixel light shadow casting in q3map
#define	SURF_NODLIGHT			0x20000	// don't dlight even if solid (solid lava, skies)
#define SURF_DUST				0x40000 // leave a dust trail when walking on this surface

// JKA's (OpenJK's codemp/game/surfaceflags.h)
#define JKA_CONTENTS_SOLID		0x00000001u
#define JKA_CONTENTS_FOG		0x00000008u
#define JKA_CONTENTS_OPAQUE		0x00008000u

#define MATERIALS	\
	"none",			\
	"solidwood",	\
	"hollowwood",	\
	"solidmetal",	\
	"hollowmetal",	\
	"shortgrass",	\
	"longgrass",	\
	"dirt",	   		\
	"sand",	   		\
	"gravel",		\
	"glass",		\
	"concrete",		\
	"marble",		\
	"water",		\
	"snow",	   		\
	"ice",			\
	"flesh",		\
	"mud",			\
	"bpglass",		\
	"dryleaves",	\
	"greenleaves",	\
	"fabric",		\
	"canvas",		\
	"rock",			\
	"rubber",		\
	"plastic",		\
	"tiles",		\
	"carpet",		\
	"plaster",		\
	"shatterglass",	\
	"armor",		\
	"computer"/* this was missing, see enums above, plus ShaderEd2 pulldown options */

#define MATERIAL_LAST			32			// number of materials

// The public types are the engine's.
_Static_assert( (int)SS_NEAREST == (int)UDShaderSortNearest, "shaderSort_t" );
_Static_assert( (int)JKA_SS_INSIDE == (int)UDShaderSortJKAInside && (int)JKA_SS_NEAREST == (int)UDShaderSortJKANearest, "shaderSort_t (JKA)" );
_Static_assert( (int)GF_RAND == (int)UDShaderGenFuncRandom, "genFunc_t" );
_Static_assert( (int)DEFORM_TEXT0 == (int)UDShaderDeformText0, "deform_t" );
_Static_assert( (int)AGEN_NORMALZFADE == (int)UDShaderAlphaGenNormalZFade && (int)AGEN_ONE_MINUS_DOT == (int)UDShaderAlphaGenOneMinusDot, "alphaGen_t" );
_Static_assert( (int)CGEN_CONST == (int)UDShaderColorGenConst && (int)CGEN_LIGHTMAPSTYLE == (int)UDShaderColorGenLightmapStyle, "colorGen_t" );
_Static_assert( (int)TCGEN_FIRERISEENV_MAPPED == (int)UDShaderTexCoordGenFireRiseEnvMapped && (int)TCGEN_LIGHTMAP3 == (int)UDShaderTexCoordGenLightmap3, "texCoordGen_t" );
_Static_assert( SURFSPRITE_FLATTENED == (int)UDShaderSurfaceSpriteFlattened && SURFSPRITE_FACING_ANY == (int)UDShaderSurfaceSpriteFacingAny, "surfaceSprite_t" );
_Static_assert( (int)GLFOGOVERRIDE_WHITE == (int)UDShaderGLFogOverrideWhite, "EGLFogOverride" );
_Static_assert( (int)ACFF_MODULATE_ALPHA == (int)UDShaderFogAdjustModulateAlpha, "acff_t" );
_Static_assert( (int)TMOD_SWAP == (int)UDShaderTexModSwap, "texMod_t" );
_Static_assert( (int)CT_TWO_SIDED == (int)UDShaderCullTwoSided, "cullType_t" );
_Static_assert( GLS_ATEST_BITS == (unsigned)UDShaderGLSAtestBits && GLS_ATEST_GE_C0 == (unsigned)UDShaderGLSAtestGEC0
				&& GLS_DEPTHFUNC_EQUAL == (int)UDShaderGLSDepthFuncEqual, "GLS_" );
_Static_assert( (int)IMGFLAG_CLAMPTOEDGE == (int)UDShaderImageFlagClampToEdge
				&& (int)IMGFLAG_NO_COMPRESSION == (int)UDShaderImageFlagNoCompression, "imgFlags_t" );

#pragma mark - COM_ParseExt over idLexer

/// COM_ParseExt( data_p, allowLineBreaks ): the next token's text, "" at
/// the end of the text; without line breaks, "" too when a line ends
/// first, the line's end then behind (the next call reads the next line).
static const char *COM_ParseExt( idLexer *src, idToken *token, BOOL allowLineBreaks ) {
	if ( ![src readToken:token error:NULL] ) {
		idToken_Clear( token );
		return token->text;
	}
	if ( !allowLineBreaks && token->linesCrossed ) {
		idToken next;
		idToken_Init( &next );
		idToken_AssignFromToken( &next, token );
		next.linesCrossed = 0;
		[src unreadToken:&next error:NULL];
		idToken_Clear( token );
		return token->text;
	}
	return token->text;
}

/// Q_strcat (q_shared.c): what fits of @a src after @a dest.
static void Q_strcat( char *dest, int size, const char *src ) {
	int l1 = (int)strlen( dest );
	if ( l1 >= size ) {
		return;		// Com_Error( ERR_FATAL, "Q_strcat: already overflowed" ): never, the buffer ends each time
	}
	strncpy( dest + l1, src, size - l1 - 1 );
	dest[size - 1] = 0;
}

/// SkipRestOfLine( data_p ): to the next line.
static void SkipRestOfLine( idLexer *src ) {
	[src skipRestOfLine:NULL];
}

#pragma mark - The stage

@interface UDShaderStageInfo () {
@public
	shaderStage_t		stage;
	texModInfo_t		texMods[TR_MAX_TEXMODS];
	NSInteger			textIndex;
}
@end

@implementation UDShaderStageInfo

- (BOOL)active { return stage.active; }

- (NSArray<NSString *> *)imageNames {
	NSMutableArray<NSString *> *names = [NSMutableArray array];
	int count = MAX( stage.bundle[0].numImageAnimations, 1 );
	for ( int i = 0; i < count && i < MAX_IMAGE_ANIMATIONS_STORAGE; i++ ) {
		if ( stage.bundle[0].image[i].name[0] ) {
			[names addObject:@(stage.bundle[0].image[i].name)];
		}
	}
	return names;
}

- (UDShaderImageFlags)imageFlags { return stage.bundle[0].image[0].flags; }
- (float)imageAnimationSpeed { return stage.bundle[0].imageAnimationSpeed; }
- (BOOL)isLightmap { return stage.bundle[0].isLightmap; }
- (BOOL)isVideoMap { return stage.bundle[0].isVideoMap; }
- (NSString *)videoMapName { return stage.bundle[0].videoMapName[0] ? @(stage.bundle[0].videoMapName) : nil; }
- (UDShaderTexCoordGen)tcGen { return (UDShaderTexCoordGen)stage.bundle[0].tcGen; }
- (const float *)tcGenVectors { return &stage.bundle[0].tcGenVectors[0][0]; }
- (int)numTexMods { return stage.bundle[0].numTexMods; }
- (const UDShaderTexMod *)texMods { return texMods; }
- (UDShaderColorGen)rgbGen { return (UDShaderColorGen)stage.rgbGen; }
- (UDShaderWaveForm)rgbWave { return stage.rgbWave; }
- (UDShaderAlphaGen)alphaGen { return (UDShaderAlphaGen)stage.alphaGen; }
- (UDShaderWaveForm)alphaWave { return stage.alphaWave; }
- (const unsigned char *)constantColor { return stage.constantColor; }
- (UDShaderStateBits)stateBits { return stage.stateBits; }
- (UDShaderFogAdjust)adjustColorsForFog { return (UDShaderFogAdjust)stage.adjustColorsForFog; }
- (BOOL)isDetail { return stage.isDetail; }
- (const float *)zFadeBounds { return stage.zFadeBounds; }
- (BOOL)isFogged { return stage.isFogged; }
- (BOOL)oneShotAnimMap { return stage.bundle[0].oneShotAnimMap; }
- (BOOL)glow { return stage.glow; }
- (const UDShaderSurfaceSprite *)surfaceSprite { return stage.hasSS ? &stage.ss : NULL; }
- (UDShaderGLFogOverride)glFogColorOverride { return (UDShaderGLFogOverride)stage.mGLFogColorOverride; }
- (NSInteger)textIndex { return textIndex; }

@end

#pragma mark - The parser

@interface UDShaderParser () {
	// the shader is parsed into these, as the engine's globals
	shaderStage_t	stages[MAX_SHADER_STAGES];
	shader_t		shader;
	texModInfo_t	texMods[MAX_SHADER_STAGES][TR_MAX_TEXMODS];
	int				numParsedStages;

	// tr's, which q3map_sun sets
	BOOL			hasSun;
	float			sunLight[3];
	float			sunDirection[3];

	// ri.Error( ERR_DROP, … ): the load is dropped
	BOOL			dropped;

	// the game's renderer
	BOOL			isRTCW;
	BOOL			isJKA;
	int				maxImageAnimations;

	// JKA's tr's
	int				sunSurfaceLight;

	// JKA's ParseShader's begin: the text after the shader's name
	const char		*shaderTextBegin;

	// RTCW's tr's
	float			lightGridMulAmbient;
	float			lightGridMulDirected;
	int				allowCompress;
}
@property (nonatomic, copy, nullable) NSString *sunShaderName;
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *skyFog;
@property (nonatomic, copy, nullable) NSString *waterFogColor;
@property (nonatomic, copy, nullable) NSString *mapFogColor;
@property (nonatomic) UDGameType game;
@property (nonatomic, strong, nullable) id<idFileSystemReading> fileSystem;
@property (nonatomic, strong) idLexer *mainSrc;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *diagnostics;
@property (nonatomic, strong, nullable) UDDeclTextRecorder *recorder;
@property (nonatomic, copy, readwrite) NSArray<UDDeclTextNode *> *body;
@end

@implementation UDShaderParser

- (instancetype)initWithText:(NSString *)text name:(NSString *)name game:(UDGameType)game
                  fileSystem:(id<idFileSystemReading>)fileSystem {
	self = [super init];
	if (self) {
		_game = game;
		_fileSystem = fileSystem;
		isRTCW = game == UDGameTypeRTCW;
		isJKA = game == UDGameTypeJediAcademy;
		maxImageAnimations = isJKA ? 32 : isRTCW ? 16 : 8;
		_diagnostics = [NSMutableArray array];
		[self findShader:text name:name lightmapIndex:LIGHTMAP_NONE];
	}
	return self;
}

- (instancetype)initWithText:(NSString *)text name:(NSString *)name lightmapIndex:(int)lightmapIndex
                 mipRawImage:(BOOL)mipRawImage game:(UDGameType)game fileSystem:(id<idFileSystemReading>)fileSystem {
	self = [super init];
	if (self) {
		_game = game;
		_fileSystem = fileSystem;
		isRTCW = game == UDGameTypeRTCW;
		isJKA = game == UDGameTypeJediAcademy;
		maxImageAnimations = isJKA ? 32 : isRTCW ? 16 : 8;
		_diagnostics = [NSMutableArray array];
		if (text) {
			[self findShader:text name:name lightmapIndex:lightmapIndex];
		} else {
			_body = @[];
			[self findImageShader:name lightmapIndex:lightmapIndex mipRawImage:mipRawImage];
		}
	}
	return self;
}

- (NSArray<UDDeclTextProblem *> *)problems {
	NSMutableArray<UDDeclTextProblem *> *problems = [NSMutableArray array];
	for (NSDictionary *diagnostic in self.diagnostics) {
		[problems addObject:[[UDDeclTextProblem alloc] initWithLine:[diagnostic[@"line"] integerValue]
															message:diagnostic[@"message"]
															isError:[diagnostic[@"error"] boolValue]]];
	}
	return problems;
}

- (BOOL)defaulted { return shader.defaultShader; }
- (BOOL)explicitlyDefined { return shader.explicitlyDefined; }
- (NSString *)name { return @(shader.name); }
- (float)sort { return shader.sort; }
- (int)surfaceFlags { return shader.surfaceFlags; }
- (int)contentFlags { return shader.contentFlags; }
- (BOOL)entityMergable { return shader.entityMergable; }
- (BOOL)isSky { return shader.isSky; }
- (float)cloudHeight { return shader.sky.cloudHeight; }
- (const float *)fogColor { return shader.fogParms.color; }
- (float)fogDepthForOpaque { return shader.fogParms.depthForOpaque; }
- (float)portalRange { return shader.portalRange; }
- (UDShaderCull)cullType { return (UDShaderCull)shader.cullType; }
- (BOOL)polygonOffset { return shader.polygonOffset; }
- (BOOL)noMipMaps { return shader.noMipMaps; }
- (BOOL)noPicMip { return shader.noPicMip; }
- (int)numDeforms { return shader.numDeforms; }
- (const UDShaderDeform *)deforms { return shader.deforms; }
- (double)clampTime { return shader.clampTime; }
- (int)numUnfoggedPasses { return shader.numUnfoggedPasses; }
- (BOOL)hasSun { return hasSun; }
- (BOOL)characterMip { return shader.characterMip; }
- (BOOL)noFog { return shader.noFog; }
- (float)lightGridMulAmbient { return lightGridMulAmbient; }
- (float)lightGridMulDirected { return lightGridMulDirected; }
- (int)allowCompress { return allowCompress; }
- (const float *)sunLight { return sunLight; }
- (const float *)sunDirection { return sunDirection; }
- (BOOL)noTC { return shader.noTC; }
- (BOOL)hasGlow { return shader.hasGlow; }
- (int)sunSurfaceLight { return sunSurfaceLight; }

static NSArray<NSString *> *UDSkyBox( const image_t *box ) {
	NSMutableArray<NSString *> *names = [NSMutableArray array];
	for ( int i = 0; i < 6; i++ ) {
		[names addObject:@(box[i].name)];
	}
	return names;
}

- (NSArray<NSString *> *)skyOuterbox { return shader.sky.hasOuterbox ? UDSkyBox( shader.sky.outerbox ) : nil; }
- (NSArray<NSString *> *)skyInnerbox { return shader.sky.hasInnerbox ? UDSkyBox( shader.sky.innerbox ) : nil; }

- (NSArray<UDShaderStageInfo *> *)stages {
	NSMutableArray<UDShaderStageInfo *> *infos = [NSMutableArray array];
	for ( int i = 0; i < numParsedStages; i++ ) {
		UDShaderStageInfo *info = [[UDShaderStageInfo alloc] init];
		info->stage = stages[i];
		memcpy( info->texMods, texMods[i], sizeof( info->texMods ) );
		info->stage.bundle[0].texMods = info->texMods;
		info->stage.bundle[1].texMods = NULL;
		info->textIndex = i;
		[infos addObject:info];
	}
	return infos;
}

#pragma mark - The engine's helpers

/// ri.Printf( PRINT_WARNING, … ): at the line the parse is on.
- (void)printWarning:(NSString *)format, ... NS_FORMAT_FUNCTION(1, 2) {
	va_list ap;
	va_start(ap, format);
	NSString *message = [[NSString alloc] initWithFormat:format arguments:ap];
	va_end(ap);
	[self addDiagnostic:message error:NO];
}

/// ri.Error( ERR_DROP, … ): the load is dropped.
- (void)dropError:(NSString *)format, ... NS_FORMAT_FUNCTION(1, 2) {
	va_list ap;
	va_start(ap, format);
	NSString *message = [[NSString alloc] initWithFormat:format arguments:ap];
	va_end(ap);
	[self addDiagnostic:message error:YES];
	dropped = YES;
}

- (void)addDiagnostic:(NSString *)message error:(BOOL)error {
	NSString *text = [message stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
	for (NSString *prefix in @[@"WARNING: ", @"ERROR: "]) {
		if ( [text hasPrefix:prefix] ) text = [text substringFromIndex:prefix.length];
	}
	[self.diagnostics addObject:@{@"line": @(self.mainSrc != nil ? [self.mainSrc lineNum] : 1),
								  @"message": text, @"error": @(error)}];
}

/// Whether the file system has @a path (any file has, without one).
- (BOOL)fileExists:(NSString *)path {
	if ( self.fileSystem == nil ) {
		return YES;
	}
	return [self.fileSystem readFile:path buffer:NULL timestamp:NULL error:NULL] > 0;
}

/// COM_GetExtension
static const char *COM_GetExtension( const char *name ) {
	const char *dot = strrchr(name, '.'), *slash;
	if (dot && (!(slash = strrchr(name, '/')) || slash < dot))
		return dot + 1;
	else
		return "";
}

/// COM_StripExtension
static void COM_StripExtension( const char *in, char *out, int destsize ) {
	const char *dot = strrchr(in, '.'), *slash;
	if (dot && (!(slash = strrchr(in, '/')) || slash < dot))
		destsize = (int)(destsize < dot-in+1 ? destsize : dot-in+1);
	if ( in == out && destsize > 1 )
		out[destsize-1] = '\0';
	else {
		strncpy(out, in, destsize - 1);
		out[destsize - 1] = 0;
	}
}

/// COM_DefaultExtension
static void COM_DefaultExtension( char *path, int maxSize, const char *extension )
{
	const char *dot = strrchr(path, '.'), *slash;
	if (dot && (!(slash = strrchr(path, '/')) || slash < dot))
		return;
	else
		Q_strcat(path, maxSize, extension);
}

static const char *const imageLoaderExts[] = { "tga", "jpg", "jpeg", "png", "pcx", "bmp", "pvr" };

/// The game's loaders: RTCW has no pvr's.
- (int)numImageLoaders {
	return isRTCW ? 6 : (int)( sizeof( imageLoaderExts ) / sizeof( imageLoaderExts[0] ) );
}

/// R_LoadImage: whether a loader finds a file for @a name, the name as
/// given, or with another loader's extension.
- (BOOL)loadImage:(const char *)name {
	BOOL orgNameFailed = NO;
	int orgLoader = -1;
	int i;
	char localName[ MAX_QPATH ];
	const char *ext;

	strncpy( localName, name, MAX_QPATH - 1 );
	localName[MAX_QPATH - 1] = 0;

	ext = COM_GetExtension( localName );

	if( *ext )
	{
		// Look for the correct loader and use it
		for( i = 0; i < [self numImageLoaders]; i++ )
		{
			if( !Q_stricmp( ext, imageLoaderExts[ i ] ) )
			{
				break;
			}
		}

		// A loader was found
		if( i < [self numImageLoaders] )
		{
			if( ![self fileExists:@(localName)] )
			{
				// Loader failed, most likely because the file isn't there;
				// try again without the extension
				orgNameFailed = YES;
				orgLoader = i;
				COM_StripExtension( name, localName, MAX_QPATH );
			}
			else
			{
				// Something loaded
				return YES;
			}
		}
	}

	// Try and find a suitable match using all
	// the image formats supported
	for( i = 0; i < [self numImageLoaders]; i++ )
	{
		if (i == orgLoader)
			continue;

		if( [self fileExists:[NSString stringWithFormat:@"%s.%s", localName, imageLoaderExts[ i ]]] )
		{
			return YES;
		}
	}
	return NO;
}

// JKA's loaders (R_ImageLoader_Init's), in their order
static const char *const jkaImageLoaderExts[] = { "jpg", "png", "tga" };

/// R_LoadImage (JKA's, rd-common/tr_image_load.cpp): the name as given, by
/// its extension's loader, then without its extension by the others.
- (BOOL)loadJKAImage:(const char *)shortname {
	int numImageLoaders = (int)( sizeof( jkaImageLoaderExts ) / sizeof( jkaImageLoaderExts[0] ) );
	int imageLoader = -1;

	// Try loading the image with the original extension (if possible).
	const char *extension = COM_GetExtension (shortname);
	for ( int i = 0; i < numImageLoaders; i++ ) {
		if ( !Q_stricmp( extension, jkaImageLoaderExts[i] ) ) {
			imageLoader = i;
			break;
		}
	}
	if ( imageLoader != -1 )
	{
		if ( [self fileExists:@(shortname)] )
		{
			return YES;
		}
	}

	// Loop through all the image loaders trying to load this image.
	char extensionlessName[MAX_QPATH];
	COM_StripExtension(shortname, extensionlessName, sizeof( extensionlessName ));
	for ( int i = 0; i < numImageLoaders; i++ )
	{
		if ( i == imageLoader )
		{
			// Already tried this one.
			continue;
		}

		if ( [self fileExists:[NSString stringWithFormat:@"%s.%s", extensionlessName, jkaImageLoaderExts[i]]] )
		{
			return YES;
		}
	}
	return NO;
}

// R_CreateBuiltinImages': loaded before any shader, found by their names
static const char *const builtinImages[] = { "*dlight", "*fog", "*default", "*white", "*identityLight", "*scratch" };

// JKA's, by GenerateImageMappingName's name (and its *scratch0 … *scratch15)
static const char *const jkaBuiltinImages[] = { "*dlight", "*fog", "*default", "*white", "*screen", "*identityLight" };
#define NUM_SCRATCH_IMAGES 16

/// GenerateImageMappingName (JKA's): lower case, without its extension.
static void GenerateImageMappingName( const char *name, char sName[MAX_QPATH] ) {
	int		i=0;
	char	letter;

	while (name[i] != '\0' && i<MAX_QPATH-1)
	{
		letter = tolower((unsigned char)name[i]);
		if (letter =='.') break;				// don't include extension
		if (letter =='\\') letter = '/';		// damn path names
		sName[i++] = letter;
	}
	sName[i]=0;
}

/// Whether @a name is a built-in image, as the game looks its images up.
- (BOOL)isBuiltinImage:(const char *)name {
	if ( isJKA ) {
		char pName[MAX_QPATH];
		GenerateImageMappingName( name, pName );
		for ( size_t i = 0; i < sizeof( jkaBuiltinImages ) / sizeof( jkaBuiltinImages[0] ); i++ ) {
			if ( !strcmp( pName, jkaBuiltinImages[i] ) ) {
				return YES;
			}
		}
		for ( int x = 0; x < NUM_SCRATCH_IMAGES; x++ ) {
			char scratch[16];
			snprintf( scratch, sizeof( scratch ), "*scratch%d", x );
			if ( !strcmp( pName, scratch ) ) {
				return YES;
			}
		}
		return NO;
	}
	for ( size_t i = 0; i < sizeof( builtinImages ) / sizeof( builtinImages[0] ); i++ ) {
		if ( isRTCW ? !Q_stricmp( name, builtinImages[i] ) : !strcmp( name, builtinImages[i] ) ) {
			return YES;
		}
	}
	return NO;
}

/// R_FindImageFile: the image asked for, NO when it is not found. (JKA's
/// refuses a picture whose sides are not powers of two: one not loaded
/// here has none.)
- (BOOL)findImageFile:(const char *)name type:(imgType_t)type flags:(imgFlags_t)flags image:(image_t *)image {
	(void)type;
	BOOL loaded = name && [self isBuiltinImage:name];
	if ( !name || ( !loaded && !( isJKA ? [self loadJKAImage:name] : [self loadImage:name] ) ) ) {
		memset( image, 0, sizeof( *image ) );
		return NO;
	}
	strncpy( image->name, name, MAX_QPATH - 1 );
	image->name[MAX_QPATH - 1] = 0;
	image->flags = flags;
	return YES;
}

static void UDSetImage( image_t *image, const char *name ) {
	strncpy( image->name, name, MAX_QPATH - 1 );
	image->name[MAX_QPATH - 1] = 0;
	image->flags = IMGFLAG_NONE;
}

/// CIN_PlayCinematic: -1 when its file is not there.
- (int)playCinematic:(const char *)arg {
	char name[MAX_QPATH * 2];
	if (strstr(arg, "/") == NULL && strstr(arg, "\\") == NULL) {
		snprintf(name, sizeof(name), "video/%s", arg);
	} else {
		snprintf(name, sizeof(name), "%s", arg);
	}
	if ( isJKA ) {
		COM_DefaultExtension(name,sizeof(name),".roq");
	}
	return [self fileExists:@(name)] ? 0 : -1;
}

static float VectorNormalize( float v[3] ) {
	float length = v[0]*v[0] + v[1]*v[1] + v[2]*v[2];
	if ( length ) {
		length = sqrtf( length );
		float ilength = 1/length;
		v[0] *= ilength;
		v[1] *= ilength;
		v[2] *= ilength;
	}
	return length;
}

#pragma mark - Noting the text

- (UDDeclTextNode *)noteToken:(idToken *)token inLexer:(idLexer *)src kind:(UDDeclTextKind)kind {
	return [self.recorder noteToken:token inLexer:src kind:kind];
}

- (void)noteClose:(idToken *)token inLexer:(idLexer *)src {
	[self.recorder noteClose:token inLexer:src];
}

#pragma mark - tr_shader.c

/*
===============
ParseVector
===============
*/
- (BOOL)parseVector:(idLexer *)text count:(int)count v:(float *)v {
	const char	*token;
	idToken		tok;
	int			i;

	// FIXME: spaces are currently required after parens, should change parseext...
	token = COM_ParseExt( text, &tok, NO );
	if ( strcmp( token, "(" ) ) {
		[self printWarning:@"WARNING: missing parenthesis in shader '%s'\n", shader.name];
		return NO;
	}

	for ( i = 0 ; i < count ; i++ ) {
		token = COM_ParseExt( text, &tok, NO );
		if ( !token[0] ) {
			[self printWarning:@"WARNING: missing vector element in shader '%s'\n", shader.name];
			return NO;
		}
		v[i] = atof( token );
	}

	token = COM_ParseExt( text, &tok, NO );
	if ( strcmp( token, ")" ) ) {
		[self printWarning:@"WARNING: missing parenthesis in shader '%s'\n", shader.name];
		return NO;
	}

	return YES;
}


/*
===============
NameToAFunc
===============
*/
- (unsigned)nameToAFunc:(const char *)funcname
{
	if ( !Q_stricmp( funcname, "GT0" ) )
	{
		return GLS_ATEST_GT_0;
	}
	else if ( !Q_stricmp( funcname, "LT128" ) )
	{
		return GLS_ATEST_LT_80;
	}
	else if ( !Q_stricmp( funcname, "GE128" ) )
	{
		return GLS_ATEST_GE_80;
	}
	else if ( isJKA && !Q_stricmp( funcname, "GE192" ) )
	{
		return GLS_ATEST_GE_C0;
	}

	[self printWarning:@"WARNING: invalid alphaFunc name '%s' in shader '%s'\n", funcname, shader.name];
	return 0;
}


/*
===============
NameToSrcBlendMode
===============
*/
- (int)nameToSrcBlendMode:(const char *)name
{
	if ( !Q_stricmp( name, "GL_ONE" ) )
	{
		return GLS_SRCBLEND_ONE;
	}
	else if ( !Q_stricmp( name, "GL_ZERO" ) )
	{
		return GLS_SRCBLEND_ZERO;
	}
	else if ( !Q_stricmp( name, "GL_DST_COLOR" ) )
	{
		return GLS_SRCBLEND_DST_COLOR;
	}
	else if ( !Q_stricmp( name, "GL_ONE_MINUS_DST_COLOR" ) )
	{
		return GLS_SRCBLEND_ONE_MINUS_DST_COLOR;
	}
	else if ( !Q_stricmp( name, "GL_SRC_ALPHA" ) )
	{
		return GLS_SRCBLEND_SRC_ALPHA;
	}
	else if ( !Q_stricmp( name, "GL_ONE_MINUS_SRC_ALPHA" ) )
	{
		return GLS_SRCBLEND_ONE_MINUS_SRC_ALPHA;
	}
	else if ( !Q_stricmp( name, "GL_DST_ALPHA" ) )
	{
		return GLS_SRCBLEND_DST_ALPHA;
	}
	else if ( !Q_stricmp( name, "GL_ONE_MINUS_DST_ALPHA" ) )
	{
		return GLS_SRCBLEND_ONE_MINUS_DST_ALPHA;
	}
	else if ( !Q_stricmp( name, "GL_SRC_ALPHA_SATURATE" ) )
	{
		return GLS_SRCBLEND_ALPHA_SATURATE;
	}

	[self printWarning:@"WARNING: unknown blend mode '%s' in shader '%s', substituting GL_ONE\n", name, shader.name];
	return GLS_SRCBLEND_ONE;
}

/*
===============
NameToDstBlendMode
===============
*/
- (int)nameToDstBlendMode:(const char *)name
{
	if ( !Q_stricmp( name, "GL_ONE" ) )
	{
		return GLS_DSTBLEND_ONE;
	}
	else if ( !Q_stricmp( name, "GL_ZERO" ) )
	{
		return GLS_DSTBLEND_ZERO;
	}
	else if ( !Q_stricmp( name, "GL_SRC_ALPHA" ) )
	{
		return GLS_DSTBLEND_SRC_ALPHA;
	}
	else if ( !Q_stricmp( name, "GL_ONE_MINUS_SRC_ALPHA" ) )
	{
		return GLS_DSTBLEND_ONE_MINUS_SRC_ALPHA;
	}
	else if ( !Q_stricmp( name, "GL_DST_ALPHA" ) )
	{
		return GLS_DSTBLEND_DST_ALPHA;
	}
	else if ( !Q_stricmp( name, "GL_ONE_MINUS_DST_ALPHA" ) )
	{
		return GLS_DSTBLEND_ONE_MINUS_DST_ALPHA;
	}
	else if ( !Q_stricmp( name, "GL_SRC_COLOR" ) )
	{
		return GLS_DSTBLEND_SRC_COLOR;
	}
	else if ( !Q_stricmp( name, "GL_ONE_MINUS_SRC_COLOR" ) )
	{
		return GLS_DSTBLEND_ONE_MINUS_SRC_COLOR;
	}

	[self printWarning:@"WARNING: unknown blend mode '%s' in shader '%s', substituting GL_ONE\n", name, shader.name];
	return GLS_DSTBLEND_ONE;
}

/*
===============
NameToGenFunc
===============
*/
- (genFunc_t)nameToGenFunc:(const char *)funcname
{
	if ( !Q_stricmp( funcname, "sin" ) )
	{
		return GF_SIN;
	}
	else if ( !Q_stricmp( funcname, "square" ) )
	{
		return GF_SQUARE;
	}
	else if ( !Q_stricmp( funcname, "triangle" ) )
	{
		return GF_TRIANGLE;
	}
	else if ( !Q_stricmp( funcname, "sawtooth" ) )
	{
		return GF_SAWTOOTH;
	}
	else if ( !Q_stricmp( funcname, "inversesawtooth" ) )
	{
		return GF_INVERSE_SAWTOOTH;
	}
	else if ( !Q_stricmp( funcname, "noise" ) )
	{
		return GF_NOISE;
	}
	else if ( isJKA && !Q_stricmp( funcname, "random" ) )
	{
		return GF_RAND;
	}

	[self printWarning:@"WARNING: invalid genfunc name '%s' in shader '%s'\n", funcname, shader.name];
	return GF_SIN;
}


/*
===================
ParseWaveForm
===================
*/
- (void)parseWaveForm:(idLexer *)text wave:(waveForm_t *)wave
{
	const char *token;
	idToken tok;

	token = COM_ParseExt( text, &tok, NO );
	if ( token[0] == 0 )
	{
		[self printWarning:@"WARNING: missing waveform parm in shader '%s'\n", shader.name];
		return;
	}
	wave->func = [self nameToGenFunc:token];

	// BASE, AMP, PHASE, FREQ
	token = COM_ParseExt( text, &tok, NO );
	if ( token[0] == 0 )
	{
		[self printWarning:@"WARNING: missing waveform parm in shader '%s'\n", shader.name];
		return;
	}
	wave->base = atof( token );

	token = COM_ParseExt( text, &tok, NO );
	if ( token[0] == 0 )
	{
		[self printWarning:@"WARNING: missing waveform parm in shader '%s'\n", shader.name];
		return;
	}
	wave->amplitude = atof( token );

	token = COM_ParseExt( text, &tok, NO );
	if ( token[0] == 0 )
	{
		[self printWarning:@"WARNING: missing waveform parm in shader '%s'\n", shader.name];
		return;
	}
	wave->phase = atof( token );

	token = COM_ParseExt( text, &tok, NO );
	if ( token[0] == 0 )
	{
		[self printWarning:@"WARNING: missing waveform parm in shader '%s'\n", shader.name];
		return;
	}
	wave->frequency = atof( token );
}


/*
===================
ParseTexMod
===================
*/
- (void)parseTexMod:(const char *)_text stage:(shaderStage_t *)stage
{
	const char *token;
	idToken tok;
	texModInfo_t *tmi;

	if ( stage->bundle[0].numTexMods == TR_MAX_TEXMODS ) {
		[self dropError:@"ERROR: too many tcMod stages in shader '%s'", shader.name];
		return;
	}

	// the buffer tcMod made of the line's tokens, as COM_ParseExt reads it
	idLexer *text = [self lexerOverBuffer:_text];

	tmi = &stage->bundle[0].texMods[stage->bundle[0].numTexMods];
	stage->bundle[0].numTexMods++;

	token = COM_ParseExt( text, &tok, NO );

	//
	// swap (RTCW)
	//
	if ( isRTCW && !Q_stricmp( token, "swap" ) ) {
		// swap S/T coords (rotate 90d)
		tmi->type = TMOD_SWAP;
	}
	//
	// turb
	//
	else if ( !Q_stricmp( token, "turb" ) )
	{
		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing tcMod turb parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->wave.base = atof( token );
		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing tcMod turb in shader '%s'\n", shader.name];
			return;
		}
		tmi->wave.amplitude = atof( token );
		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing tcMod turb in shader '%s'\n", shader.name];
			return;
		}
		tmi->wave.phase = atof( token );
		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing tcMod turb in shader '%s'\n", shader.name];
			return;
		}
		tmi->wave.frequency = atof( token );

		tmi->type = TMOD_TURBULENT;
	}
	//
	// scale
	//
	else if ( !Q_stricmp( token, "scale" ) )
	{
		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing scale parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->scale[0] = atof( token );

		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing scale parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->scale[1] = atof( token );
		tmi->type = TMOD_SCALE;
	}
	//
	// scroll
	//
	else if ( !Q_stricmp( token, "scroll" ) )
	{
		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing scale scroll parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->scroll[0] = atof( token );
		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing scale scroll parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->scroll[1] = atof( token );
		tmi->type = TMOD_SCROLL;
	}
	//
	// stretch
	//
	else if ( !Q_stricmp( token, "stretch" ) )
	{
		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing stretch parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->wave.func = [self nameToGenFunc:token];

		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing stretch parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->wave.base = atof( token );

		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing stretch parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->wave.amplitude = atof( token );

		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing stretch parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->wave.phase = atof( token );

		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing stretch parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->wave.frequency = atof( token );

		tmi->type = TMOD_STRETCH;
	}
	//
	// transform
	//
	else if ( !Q_stricmp( token, "transform" ) )
	{
		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing transform parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->matrix[0][0] = atof( token );

		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing transform parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->matrix[0][1] = atof( token );

		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing transform parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->matrix[1][0] = atof( token );

		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing transform parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->matrix[1][1] = atof( token );

		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing transform parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->translate[0] = atof( token );

		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing transform parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->translate[1] = atof( token );

		tmi->type = TMOD_TRANSFORM;
	}
	//
	// rotate
	//
	else if ( !Q_stricmp( token, "rotate" ) )
	{
		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing tcMod rotate parms in shader '%s'\n", shader.name];
			return;
		}
		tmi->rotateSpeed = atof( token );
		tmi->type = TMOD_ROTATE;
	}
	//
	// entityTranslate
	//
	else if ( !Q_stricmp( token, "entityTranslate" ) )
	{
		tmi->type = TMOD_ENTITY_TRANSLATE;
	}
	else
	{
		[self printWarning:@"WARNING: unknown tcMod '%s' in shader '%s'\n", token, shader.name];
	}
}

/// An idLexer over a buffer of the parse's own (tcMod's): its tokens are
/// not the text's.
- (idLexer *)lexerOverBuffer:(const char *)buffer {
	NSMutableData *bytes = [NSMutableData dataWithBytes:buffer length:strlen( buffer ) + 1];
	idLexer *src = [[idLexer alloc] initWithFileSystem:nil];
	[src loadMemory:bytes.bytes length:(int)strlen( buffer ) name:@(shader.name) startLine:1 error:NULL];
	objc_setAssociatedObject(src, (__bridge const void *)src, bytes, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	[src setFlags:[self.mainSrc flags] | LEXFL_NOERRORS | LEXFL_NOWARNINGS];
	return src;
}


/*
/////===== Part of the VERTIGON system =====/////
===================
ParseSurfaceSprites (JKA)
===================
*/
// surfaceSprites <type> <width> <height> <density> <fadedist>
//
// NOTE:  This parsing function used to be 12 pages long and very complex.  The new version of surfacesprites
// utilizes optional parameters parsed in ParseSurfaceSpriteOptional.
- (void)parseSurfaceSprites:(const char *)_text stage:(shaderStage_t *)stage
{
	const char *token;
	idToken tok;
	idLexer *text = [self lexerOverBuffer:_text];
	float width, height, density, fadedist;
	int sstype=SURFSPRITE_NONE;

	//
	// spritetype
	//
	token = COM_ParseExt( text, &tok, NO );

	if (token[0]==0)
	{
		[self printWarning:@"WARNING: missing surfaceSprites params in shader '%s'\n", shader.name];
		return;
	}

	if (!Q_stricmp(token, "vertical"))
	{
		sstype = SURFSPRITE_VERTICAL;
	}
	else if (!Q_stricmp(token, "oriented"))
	{
		sstype = SURFSPRITE_ORIENTED;
	}
	else if (!Q_stricmp(token, "effect"))
	{
		sstype = SURFSPRITE_EFFECT;
	}
	else if (!Q_stricmp(token, "flattened"))
	{
		sstype = SURFSPRITE_FLATTENED;
	}
	else
	{
		[self printWarning:@"WARNING: invalid type in shader '%s'\n", shader.name];
		return;
	}

	//
	// width
	//
	token = COM_ParseExt( text, &tok, NO );
	if (token[0]==0)
	{
		[self printWarning:@"WARNING: missing surfaceSprites params in shader '%s'\n", shader.name];
		return;
	}
	width=atof(token);
	if (width <= 0)
	{
		[self printWarning:@"WARNING: invalid width in shader '%s'\n", shader.name];
		return;
	}

	//
	// height
	//
	token = COM_ParseExt( text, &tok, NO );
	if (token[0]==0)
	{
		[self printWarning:@"WARNING: missing surfaceSprites params in shader '%s'\n", shader.name];
		return;
	}
	height=atof(token);
	if (height <= 0)
	{
		[self printWarning:@"WARNING: invalid height in shader '%s'\n", shader.name];
		return;
	}

	//
	// density
	//
	token = COM_ParseExt( text, &tok, NO );
	if (token[0]==0)
	{
		[self printWarning:@"WARNING: missing surfaceSprites params in shader '%s'\n", shader.name];
		return;
	}
	density=atof(token);
	if (density <= 0)
	{
		[self printWarning:@"WARNING: invalid density in shader '%s'\n", shader.name];
		return;
	}

	//
	// fadedist
	//
	token = COM_ParseExt( text, &tok, NO );
	if (token[0]==0)
	{
		[self printWarning:@"WARNING: missing surfaceSprites params in shader '%s'\n", shader.name];
		return;
	}
	fadedist=atof(token);
	if (fadedist < 32)
	{
		[self printWarning:@"WARNING: invalid fadedist (%f < 32) in shader '%s'\n", fadedist, shader.name];
		return;
	}

	if (!stage->hasSS)
	{
		// Hunk_Alloc( sizeof( surfaceSprite_t ), h_low ): zeroed
		memset( &stage->ss, 0, sizeof( stage->ss ) );
		stage->hasSS = YES;
	}

	// These are all set by the command lines.
	stage->ss.surfaceSpriteType = sstype;
	stage->ss.width = width;
	stage->ss.height = height;
	stage->ss.density = density;
	stage->ss.fadeDist = fadedist;

	// These are defaults that can be overwritten.
	stage->ss.fadeMax = fadedist*1.33;
	stage->ss.fadeScale = 0.0;
	stage->ss.wind = 0.0;
	stage->ss.windIdle = 0.0;
	stage->ss.variance[0] = 0.0;
	stage->ss.variance[1] = 0.0;
	stage->ss.facing = SURFSPRITE_FACING_NORMAL;

	// A vertical parameter that needs a default regardless
	stage->ss.vertSkew = 0.0f;

	// These are effect parameters that need defaults nonetheless.
	stage->ss.fxDuration = 1000;		// 1 second
	stage->ss.fxGrow[0] = 0.0;
	stage->ss.fxGrow[1] = 0.0;
	stage->ss.fxAlphaStart = 1.0;
	stage->ss.fxAlphaEnd = 0.0;
}




/*
/////===== Part of the VERTIGON system =====/////
===========================
ParseSurfaceSpritesOptional (JKA)
===========================
*/
//
// ssFademax <fademax>
// ssFadescale <fadescale>
// ssVariance <varwidth> <varheight>
// ssHangdown
// ssAnyangle
// ssFaceup
// ssWind <wind>
// ssWindIdle <windidle>
// ssVertSkew <skew>
// ssFXDuration <duration>
// ssFXGrow <growwidth> <growheight>
// ssFXAlphaRange <alphastart> <startend>
// ssFXWeather
//
// Optional parameters that will override the defaults set in the surfacesprites command above.
//
- (void)parseSurfaceSpritesOptional:(const char *)param text:(const char *)_text stage:(shaderStage_t *)stage
{
	const char *token;
	idToken tok;
	idLexer *text = [self lexerOverBuffer:_text];
	float	value;

	if (!stage->hasSS)
	{
		// Hunk_Alloc( sizeof( surfaceSprite_t ), h_low ): zeroed
		memset( &stage->ss, 0, sizeof( stage->ss ) );
		stage->hasSS = YES;
	}
	//
	// fademax
	//
	if (!Q_stricmp(param, "ssFademax"))
	{
		token = COM_ParseExt( text, &tok, NO );
		if (token[0]==0)
		{
			[self printWarning:@"WARNING: missing surfacesprite fademax in shader '%s'\n", shader.name];
			return;
		}
		value = atof(token);
		if (value <= stage->ss.fadeDist)
		{
			[self printWarning:@"WARNING: invalid surfacesprite fademax (%.2f <= fadeDist(%.2f)) in shader '%s'\n", value, stage->ss.fadeDist, shader.name];
			return;
		}
		stage->ss.fadeMax=value;
		return;
	}

	//
	// fadescale
	//
	if (!Q_stricmp(param, "ssFadescale"))
	{
		token = COM_ParseExt( text, &tok, NO );
		if (token[0]==0)
		{
			[self printWarning:@"WARNING: missing surfacesprite fadescale in shader '%s'\n", shader.name];
			return;
		}
		value = atof(token);
		stage->ss.fadeScale=value;
		return;
	}

	//
	// variance
	//
	if (!Q_stricmp(param, "ssVariance"))
	{
		token = COM_ParseExt( text, &tok, NO );
		if (token[0]==0)
		{
			[self printWarning:@"WARNING: missing surfacesprite variance width in shader '%s'\n", shader.name];
			return;
		}
		value = atof(token);
		if (value < 0)
		{
			[self printWarning:@"WARNING: invalid surfacesprite variance width in shader '%s'\n", shader.name];
			return;
		}
		stage->ss.variance[0]=value;

		token = COM_ParseExt( text, &tok, NO );
		if (token[0]==0)
		{
			[self printWarning:@"WARNING: missing surfacesprite variance height in shader '%s'\n", shader.name];
			return;
		}
		value = atof(token);
		if (value < 0)
		{
			[self printWarning:@"WARNING: invalid surfacesprite variance height in shader '%s'\n", shader.name];
			return;
		}
		stage->ss.variance[1]=value;
		return;
	}

	//
	// hangdown
	//
	if (!Q_stricmp(param, "ssHangdown"))
	{
		if (stage->ss.facing != SURFSPRITE_FACING_NORMAL)
		{
			[self printWarning:@"WARNING: Hangdown facing overrides previous facing in shader '%s'\n", shader.name];
			return;
		}
		stage->ss.facing=SURFSPRITE_FACING_DOWN;
		return;
	}

	//
	// anyangle
	//
	if (!Q_stricmp(param, "ssAnyangle"))
	{
		if (stage->ss.facing != SURFSPRITE_FACING_NORMAL)
		{
			[self printWarning:@"WARNING: Anyangle facing overrides previous facing in shader '%s'\n", shader.name];
			return;
		}
		stage->ss.facing=SURFSPRITE_FACING_ANY;
		return;
	}

	//
	// faceup
	//
	if (!Q_stricmp(param, "ssFaceup"))
	{
		if (stage->ss.facing != SURFSPRITE_FACING_NORMAL)
		{
			[self printWarning:@"WARNING: Faceup facing overrides previous facing in shader '%s'\n", shader.name];
			return;
		}
		stage->ss.facing=SURFSPRITE_FACING_UP;
		return;
	}

	//
	// wind
	//
	if (!Q_stricmp(param, "ssWind"))
	{
		token = COM_ParseExt( text, &tok, NO );
		if (token[0]==0)
		{
			[self printWarning:@"WARNING: missing surfacesprite wind in shader '%s'\n", shader.name];
			return;
		}
		value = atof(token);
		if (value < 0.0)
		{
			[self printWarning:@"WARNING: invalid surfacesprite wind in shader '%s'\n", shader.name];
			return;
		}
		stage->ss.wind=value;
		if (stage->ss.windIdle <= 0)
		{	// Also override the windidle, it usually is the same as wind
			stage->ss.windIdle = value;
		}
		return;
	}

	//
	// windidle
	//
	if (!Q_stricmp(param, "ssWindidle"))
	{
		token = COM_ParseExt( text, &tok, NO );
		if (token[0]==0)
		{
			[self printWarning:@"WARNING: missing surfacesprite windidle in shader '%s'\n", shader.name];
			return;
		}
		value = atof(token);
		if (value < 0.0)
		{
			[self printWarning:@"WARNING: invalid surfacesprite windidle in shader '%s'\n", shader.name];
			return;
		}
		stage->ss.windIdle=value;
		return;
	}

	//
	// vertskew
	//
	if (!Q_stricmp(param, "ssVertskew"))
	{
		token = COM_ParseExt( text, &tok, NO );
		if (token[0]==0)
		{
			[self printWarning:@"WARNING: missing surfacesprite vertskew in shader '%s'\n", shader.name];
			return;
		}
		value = atof(token);
		if (value < 0.0)
		{
			[self printWarning:@"WARNING: invalid surfacesprite vertskew in shader '%s'\n", shader.name];
			return;
		}
		stage->ss.vertSkew=value;
		return;
	}

	//
	// fxduration
	//
	if (!Q_stricmp(param, "ssFXDuration"))
	{
		token = COM_ParseExt( text, &tok, NO );
		if (token[0]==0)
		{
			[self printWarning:@"WARNING: missing surfacesprite duration in shader '%s'\n", shader.name];
			return;
		}
		value = atof(token);
		if (value <= 0)
		{
			[self printWarning:@"WARNING: invalid surfacesprite duration in shader '%s'\n", shader.name];
			return;
		}
		stage->ss.fxDuration=value;
		return;
	}

	//
	// fxgrow
	//
	if (!Q_stricmp(param, "ssFXGrow"))
	{
		token = COM_ParseExt( text, &tok, NO );
		if (token[0]==0)
		{
			[self printWarning:@"WARNING: missing surfacesprite grow width in shader '%s'\n", shader.name];
			return;
		}
		value = atof(token);
		if (value < 0)
		{
			[self printWarning:@"WARNING: invalid surfacesprite grow width in shader '%s'\n", shader.name];
			return;
		}
		stage->ss.fxGrow[0]=value;

		token = COM_ParseExt( text, &tok, NO );
		if (token[0]==0)
		{
			[self printWarning:@"WARNING: missing surfacesprite grow height in shader '%s'\n", shader.name];
			return;
		}
		value = atof(token);
		if (value < 0)
		{
			[self printWarning:@"WARNING: invalid surfacesprite grow height in shader '%s'\n", shader.name];
			return;
		}
		stage->ss.fxGrow[1]=value;
		return;
	}

	//
	// fxalpharange
	//
	if (!Q_stricmp(param, "ssFXAlphaRange"))
	{
		token = COM_ParseExt( text, &tok, NO );
		if (token[0]==0)
		{
			[self printWarning:@"WARNING: missing surfacesprite fxalpha start in shader '%s'\n", shader.name];
			return;
		}
		value = atof(token);
		if (value < 0 || value > 1.0)
		{
			[self printWarning:@"WARNING: invalid surfacesprite fxalpha start in shader '%s'\n", shader.name];
			return;
		}
		stage->ss.fxAlphaStart=value;

		token = COM_ParseExt( text, &tok, NO );
		if (token[0]==0)
		{
			[self printWarning:@"WARNING: missing surfacesprite fxalpha end in shader '%s'\n", shader.name];
			return;
		}
		value = atof(token);
		if (value < 0 || value > 1.0)
		{
			[self printWarning:@"WARNING: invalid surfacesprite fxalpha end in shader '%s'\n", shader.name];
			return;
		}
		stage->ss.fxAlphaEnd=value;
		return;
	}

	//
	// fxweather
	//
	if (!Q_stricmp(param, "ssFXWeather"))
	{
		if (stage->ss.surfaceSpriteType != SURFSPRITE_EFFECT)
		{
			[self printWarning:@"WARNING: weather applied to non-effect surfacesprite in shader '%s'\n", shader.name];
			return;
		}
		stage->ss.surfaceSpriteType = SURFSPRITE_WEATHERFX;
		return;
	}

	//
	// invalid ss command.
	//
	[self printWarning:@"WARNING: invalid optional surfacesprite param '%s' in shader '%s'\n", param, shader.name];
	return;
}


/*
===================
ParseStage
===================
*/
- (BOOL)parseStage:(shaderStage_t *)stage text:(idLexer *)text
{
	const char *R_FindImageFileName = isRTCW ? "R_FindImageFileExt" : "R_FindImageFile";
	const char *token;
	idToken tok;
	int depthMaskBits = GLS_DEPTHMASK_TRUE, blendSrcBits = 0, blendDstBits = 0, atestBits = 0, depthFuncBits = 0;
	BOOL depthMaskExplicit = NO;

	stage->active = YES;

	while ( 1 )
	{
		token = COM_ParseExt( text, &tok, YES );
		if ( !token[0] )
		{
			[self printWarning:@"WARNING: no matching '}' found\n"];
			return NO;
		}

		if ( token[0] == '}' )
		{
			[self noteClose:&tok inLexer:text];
			break;
		}

		[self noteToken:&tok inLexer:text kind:UDDeclTextKeyword];

		// RTCW:
		// check special case for map16/map32/mapcomp/mapnocomp (compression enabled)
		if ( isRTCW ) {
			if ( !Q_stricmp( token, "map16" ) ) {    // only use this texture if 16 bit color depth
				if ( glConfig.colorBits <= 16 ) {
					token = "map";   // use this map
				} else {
					COM_ParseExt( text, &tok, NO );   // ignore the map
					continue;
				}
			} else if ( !Q_stricmp( token, "map32" ) )    { // only use this texture if 16 bit color depth
				if ( glConfig.colorBits > 16 ) {
					token = "map";   // use this map
				} else {
					COM_ParseExt( text, &tok, NO );   // ignore the map
					continue;
				}
			} else if ( !Q_stricmp( token, "mapcomp" ) )    { // only use this texture if compression is enabled
				if ( glConfig.textureCompression && r_ext_compressed_textures->integer ) {
					token = "map";   // use this map
				} else {
					COM_ParseExt( text, &tok, NO );   // ignore the map
					continue;
				}
			} else if ( !Q_stricmp( token, "mapnocomp" ) )    { // only use this texture if compression is not available or disabled
				if ( !glConfig.textureCompression ) {
					token = "map";   // use this map
				} else {
					COM_ParseExt( text, &tok, NO );   // ignore the map
					continue;
				}
			} else if ( !Q_stricmp( token, "animmapcomp" ) )    { // only use this texture if compression is enabled
				if ( glConfig.textureCompression && r_ext_compressed_textures->integer ) {
					token = "animmap";   // use this map
				} else {
					while ( token[0] )
						COM_ParseExt( text, &tok, NO );   // ignore the map
					continue;
				}
			} else if ( !Q_stricmp( token, "animmapnocomp" ) )    { // only use this texture if compression is not available or disabled
				if ( !glConfig.textureCompression ) {
					token = "animmap";   // use this map
				} else {
					while ( token[0] )
						COM_ParseExt( text, &tok, NO );   // ignore the map
					continue;
				}
			}
		}

		//
		// map <name>
		//
		if ( !Q_stricmp( token, "map" ) )
		{
			token = COM_ParseExt( text, &tok, NO );
			if ( !token[0] )
			{
				[self printWarning:@"WARNING: missing parameter for 'map' keyword in shader '%s'\n", shader.name];
				return NO;
			}

			if ( !Q_stricmp( token, "$whiteimage" ) || ( isRTCW && !Q_stricmp( token, "*white" ) ) )
			{
				UDSetImage( &stage->bundle[0].image[0], "*white" );
				continue;
			}
			else if ( isRTCW && !Q_stricmp( token, "$dlight" ) )
			{
				UDSetImage( &stage->bundle[0].image[0], "*dlight" );
				continue;
			}
			else if ( !Q_stricmp( token, "$lightmap" ) )
			{
				stage->bundle[0].isLightmap = YES;
				if ( shader.lightmapIndex < 0 ) {
					UDSetImage( &stage->bundle[0].image[0], "*white" );
				} else {
					UDSetImage( &stage->bundle[0].image[0], "*lightmap" );
				}
				continue;
			}
			else
			{
				imgType_t type = IMGTYPE_COLORALPHA;
				imgFlags_t flags = IMGFLAG_NONE;

				if (!shader.noMipMaps)
					flags |= IMGFLAG_MIPMAP;

				if (!shader.noPicMip)
					flags |= IMGFLAG_PICMIP;

				// JKA: R_FindImageFile( token, !shader.noMipMaps, !shader.noPicMip, !shader.noTC, GL_REPEAT )
				if ( isJKA && shader.noTC )
					flags |= IMGFLAG_NO_COMPRESSION;

				if ( ![self findImageFile:token type:type flags:flags image:&stage->bundle[0].image[0]] )
				{
					[self printWarning:@"WARNING: %s could not find '%s' in shader '%s'\n", R_FindImageFileName, token, shader.name];
					return NO;
				}
			}
		}
		//
		// clampmap <name>
		//
		else if ( !Q_stricmp( token, "clampmap" ) )
		{
			imgType_t type = IMGTYPE_COLORALPHA;
			imgFlags_t flags = IMGFLAG_CLAMPTOEDGE;

			token = COM_ParseExt( text, &tok, NO );
			if ( !token[0] )
			{
				[self printWarning:@"WARNING: missing parameter for 'clampmap' keyword in shader '%s'\n", shader.name];
				return NO;
			}

			if (!shader.noMipMaps)
				flags |= IMGFLAG_MIPMAP;

			if (!shader.noPicMip)
				flags |= IMGFLAG_PICMIP;

			// JKA: R_FindImageFile( token, !shader.noMipMaps, !shader.noPicMip, !shader.noTC, GL_CLAMP )
			if ( isJKA && shader.noTC )
				flags |= IMGFLAG_NO_COMPRESSION;

			if ( ![self findImageFile:token type:type flags:flags image:&stage->bundle[0].image[0]] )
			{
				[self printWarning:@"WARNING: %s could not find '%s' in shader '%s'\n", R_FindImageFileName, token, shader.name];
				return NO;
			}
		}
		//
		// animMap <frequency> <image1> .... <imageN>
		// (JKA: clampanimMap, oneshotanimMap too)
		//
		else if ( !Q_stricmp( token, "animMap" )
				 || ( isJKA && ( !Q_stricmp( token, "clampanimMap" ) || !Q_stricmp( token, "oneshotanimMap" ) ) ) )
		{
			int	totalImages = 0;
			BOOL bClamp = !Q_stricmp( token, "clampanimMap" );
			BOOL oneShot = !Q_stricmp( token, "oneshotanimMap" );

			token = COM_ParseExt( text, &tok, NO );
			if ( !token[0] )
			{
				if ( isJKA ) {
					// (its names swapped, as JKA's has them)
					[self printWarning:@"WARNING: missing parameter for '%s' keyword in shader '%s'\n", (bClamp ? "animMap":"clampanimMap"), shader.name];
				} else {
					[self printWarning:@"WARNING: missing parameter for 'animMap' keyword in shader '%s'\n", shader.name];
				}
				return NO;
			}
			stage->bundle[0].imageAnimationSpeed = atof( token );
			stage->bundle[0].oneShotAnimMap = oneShot;

			// parse up to MAX_IMAGE_ANIMATIONS animations
			while ( 1 ) {
				int		num;

				token = COM_ParseExt( text, &tok, NO );
				if ( !token[0] ) {
					break;
				}
				num = stage->bundle[0].numImageAnimations;
				if ( num < MAX_IMAGE_ANIMATIONS ) {
					imgFlags_t flags = IMGFLAG_NONE;

					if (!shader.noMipMaps)
						flags |= IMGFLAG_MIPMAP;

					if (!shader.noPicMip)
						flags |= IMGFLAG_PICMIP;

					// JKA: R_FindImageFile( token, !shader.noMipMaps, !shader.noPicMip, !shader.noTC, bClamp?GL_CLAMP:GL_REPEAT )
					if ( isJKA && shader.noTC )
						flags |= IMGFLAG_NO_COMPRESSION;
					if ( bClamp )
						flags |= IMGFLAG_CLAMPTOEDGE;

					if ( ![self findImageFile:token type:IMGTYPE_COLORALPHA flags:flags image:&stage->bundle[0].image[num]] )
					{
						[self printWarning:@"WARNING: %s could not find '%s' in shader '%s'\n", R_FindImageFileName, token, shader.name];
						return NO;
					}
					stage->bundle[0].numImageAnimations++;
				}
				totalImages++;
			}

			if ( !isJKA && totalImages > MAX_IMAGE_ANIMATIONS ) {
				[self printWarning:@"WARNING: ignoring excess images for 'animMap' (found %d, max is %d) in shader '%s'\n",
						totalImages, MAX_IMAGE_ANIMATIONS, shader.name];
			}
		}
		else if ( !Q_stricmp( token, "videoMap" ) )
		{
			token = COM_ParseExt( text, &tok, NO );
			if ( !token[0] )
			{
				[self printWarning:@"WARNING: missing parameter for 'videoMap' keyword in shader '%s'\n", shader.name];
				return NO;
			}
			stage->bundle[0].videoMapHandle = [self playCinematic:token];
			if (stage->bundle[0].videoMapHandle != -1) {
				stage->bundle[0].isVideoMap = YES;
				strncpy( stage->bundle[0].videoMapName, token, MAX_QPATH - 1 );
				UDSetImage( &stage->bundle[0].image[0], "*scratch" );
			} else if ( !isJKA ) {
				[self printWarning:@"WARNING: could not load '%s' for 'videoMap' keyword in shader '%s'\n", token, shader.name];
			}
		}
		//
		// alphafunc <func>
		//
		else if ( !Q_stricmp( token, "alphaFunc" ) )
		{
			token = COM_ParseExt( text, &tok, NO );
			if ( !token[0] )
			{
				[self printWarning:@"WARNING: missing parameter for 'alphaFunc' keyword in shader '%s'\n", shader.name];
				return NO;
			}

			atestBits = [self nameToAFunc:token];
		}
		//
		// depthFunc <func>
		//
		else if ( !Q_stricmp( token, "depthfunc" ) )
		{
			token = COM_ParseExt( text, &tok, NO );

			if ( !token[0] )
			{
				[self printWarning:@"WARNING: missing parameter for 'depthfunc' keyword in shader '%s'\n", shader.name];
				return NO;
			}

			if ( !Q_stricmp( token, "lequal" ) )
			{
				depthFuncBits = 0;
			}
			else if ( !Q_stricmp( token, "equal" ) )
			{
				depthFuncBits = GLS_DEPTHFUNC_EQUAL;
			}
			else if ( isJKA && !Q_stricmp( token, "disable" ) )
			{
				depthFuncBits = GLS_DEPTHTEST_DISABLE;
			}
			else
			{
				[self printWarning:@"WARNING: unknown depthfunc '%s' in shader '%s'\n", token, shader.name];
				continue;
			}
		}
		//
		// detail
		//
		else if ( !Q_stricmp( token, "detail" ) )
		{
			stage->isDetail = YES;
		}
		//
		// fog (RTCW)
		//
		else if ( isRTCW && !Q_stricmp( token, "fog" ) ) {
			token = COM_ParseExt( text, &tok, NO );
			if ( token[0] == 0 ) {
				[self printWarning:@"WARNING: missing parm for fog in shader '%s'\n", shader.name];
				continue;
			}
			if ( !Q_stricmp( token, "on" ) ) {
				stage->isFogged = YES;
			} else {
				stage->isFogged = NO;
			}
		}
		//
		// blendfunc <srcFactor> <dstFactor>
		// or blendfunc <add|filter|blend>
		//
		else if ( !Q_stricmp( token, "blendfunc" ) )
		{
			token = COM_ParseExt( text, &tok, NO );
			if ( token[0] == 0 )
			{
				[self printWarning:@"WARNING: missing parm for blendFunc in shader '%s'\n", shader.name];
				continue;
			}
			// check for "simple" blends first
			if ( !Q_stricmp( token, "add" ) ) {
				blendSrcBits = GLS_SRCBLEND_ONE;
				blendDstBits = GLS_DSTBLEND_ONE;
			} else if ( !Q_stricmp( token, "filter" ) ) {
				blendSrcBits = GLS_SRCBLEND_DST_COLOR;
				blendDstBits = GLS_DSTBLEND_ZERO;
			} else if ( !Q_stricmp( token, "blend" ) ) {
				blendSrcBits = GLS_SRCBLEND_SRC_ALPHA;
				blendDstBits = GLS_DSTBLEND_ONE_MINUS_SRC_ALPHA;
			} else {
				// complex double blends
				blendSrcBits = [self nameToSrcBlendMode:token];

				token = COM_ParseExt( text, &tok, NO );
				if ( token[0] == 0 )
				{
					[self printWarning:@"WARNING: missing parm for blendFunc in shader '%s'\n", shader.name];
					continue;
				}
				blendDstBits = [self nameToDstBlendMode:token];
			}

			// clear depth mask for blended surfaces
			if ( !depthMaskExplicit )
			{
				depthMaskBits = 0;
			}
		}
		//
		// rgbGen
		//
		else if ( !Q_stricmp( token, "rgbGen" ) )
		{
			token = COM_ParseExt( text, &tok, NO );
			if ( token[0] == 0 )
			{
				[self printWarning:@"WARNING: missing parameters for rgbGen in shader '%s'\n", shader.name];
				continue;
			}

			if ( !Q_stricmp( token, "wave" ) )
			{
				[self parseWaveForm:text wave:&stage->rgbWave];
				stage->rgbGen = CGEN_WAVEFORM;
			}
			else if ( !Q_stricmp( token, "const" ) )
			{
				float	color[3] = { 0, 0, 0 };

				[self parseVector:text count:3 v:color];
				stage->constantColor[0] = 255 * color[0];
				stage->constantColor[1] = 255 * color[1];
				stage->constantColor[2] = 255 * color[2];

				stage->rgbGen = CGEN_CONST;
			}
			else if ( !Q_stricmp( token, "identity" ) )
			{
				stage->rgbGen = CGEN_IDENTITY;
			}
			else if ( !Q_stricmp( token, "identityLighting" ) )
			{
				stage->rgbGen = CGEN_IDENTITY_LIGHTING;
			}
			else if ( !Q_stricmp( token, "entity" ) )
			{
				stage->rgbGen = CGEN_ENTITY;
			}
			else if ( !Q_stricmp( token, "oneMinusEntity" ) )
			{
				stage->rgbGen = CGEN_ONE_MINUS_ENTITY;
			}
			else if ( !Q_stricmp( token, "vertex" ) )
			{
				stage->rgbGen = CGEN_VERTEX;
				if ( stage->alphaGen == 0 ) {
					stage->alphaGen = AGEN_VERTEX;
				}
			}
			else if ( !Q_stricmp( token, "exactVertex" ) )
			{
				stage->rgbGen = CGEN_EXACT_VERTEX;
			}
			else if ( !Q_stricmp( token, "lightingDiffuse" ) )
			{
				stage->rgbGen = CGEN_LIGHTING_DIFFUSE;
			}
			else if ( isJKA && !Q_stricmp( token, "lightingDiffuseEntity" ) )
			{
				if (shader.lightmapIndex != LIGHTMAP_NONE)
				{
					[self addDiagnostic:[NSString stringWithFormat:@"ERROR: rgbGen lightingDiffuseEntity used on a misc_model! in shader '%s'\n", shader.name] error:YES];
				}
				stage->rgbGen = CGEN_LIGHTING_DIFFUSE_ENTITY;
			}
			else if ( !Q_stricmp( token, "oneMinusVertex" ) )
			{
				stage->rgbGen = CGEN_ONE_MINUS_VERTEX;
			}
			else
			{
				[self printWarning:@"WARNING: unknown rgbGen parameter '%s' in shader '%s'\n", token, shader.name];
				continue;
			}
		}
		//
		// alphaGen
		//
		else if ( !Q_stricmp( token, "alphaGen" ) )
		{
			token = COM_ParseExt( text, &tok, NO );
			if ( token[0] == 0 )
			{
				[self printWarning:@"WARNING: missing parameters for alphaGen in shader '%s'\n", shader.name];
				continue;
			}

			if ( !Q_stricmp( token, "wave" ) )
			{
				[self parseWaveForm:text wave:&stage->alphaWave];
				stage->alphaGen = AGEN_WAVEFORM;
			}
			else if ( !Q_stricmp( token, "const" ) )
			{
				token = COM_ParseExt( text, &tok, NO );
				stage->constantColor[3] = 255 * atof( token );
				stage->alphaGen = AGEN_CONST;
			}
			else if ( !Q_stricmp( token, "identity" ) )
			{
				stage->alphaGen = AGEN_IDENTITY;
			}
			else if ( !Q_stricmp( token, "entity" ) )
			{
				stage->alphaGen = AGEN_ENTITY;
			}
			else if ( !Q_stricmp( token, "oneMinusEntity" ) )
			{
				stage->alphaGen = AGEN_ONE_MINUS_ENTITY;
			}
			// Ridah (RTCW)
			else if ( isRTCW && !Q_stricmp( token, "normalzfade" ) ) {
				stage->alphaGen = AGEN_NORMALZFADE;
				token = COM_ParseExt( text, &tok, NO );
				if ( token[0] ) {
					stage->constantColor[3] = 255 * atof( token );
				} else {
					stage->constantColor[3] = 255;
				}

				token = COM_ParseExt( text, &tok, NO );
				if ( token[0] ) {
					stage->zFadeBounds[0] = atof( token );    // lower range
					token = COM_ParseExt( text, &tok, NO );
					stage->zFadeBounds[1] = atof( token );    // upper range
				} else {
					stage->zFadeBounds[0] = -1.0;   // lower range
					stage->zFadeBounds[1] =  1.0;   // upper range
				}

			}
			else if ( !Q_stricmp( token, "vertex" ) )
			{
				stage->alphaGen = AGEN_VERTEX;
			}
			else if ( !Q_stricmp( token, "lightingSpecular" ) )
			{
				stage->alphaGen = AGEN_LIGHTING_SPECULAR;
			}
			else if ( !Q_stricmp( token, "oneMinusVertex" ) )
			{
				stage->alphaGen = AGEN_ONE_MINUS_VERTEX;
			}
			else if ( isJKA && !Q_stricmp( token, "dot" ) )
			{
				stage->alphaGen = AGEN_DOT;
			}
			else if ( isJKA && !Q_stricmp( token, "oneMinusDot" ) )
			{
				stage->alphaGen = AGEN_ONE_MINUS_DOT;
			}
			else if ( !Q_stricmp( token, "portal" ) )
			{
				stage->alphaGen = AGEN_PORTAL;
				token = COM_ParseExt( text, &tok, NO );
				if ( token[0] == 0 )
				{
					shader.portalRange = 256;
					[self printWarning:@"WARNING: missing range parameter for alphaGen portal in shader '%s', defaulting to 256\n", shader.name];
				}
				else
				{
					shader.portalRange = atof( token );
				}
			}
			else
			{
				[self printWarning:@"WARNING: unknown alphaGen parameter '%s' in shader '%s'\n", token, shader.name];
				continue;
			}
		}
		//
		// tcGen <function>
		//
		else if ( !Q_stricmp(token, "texgen") || !Q_stricmp( token, "tcGen" ) )
		{
			token = COM_ParseExt( text, &tok, NO );
			if ( token[0] == 0 )
			{
				[self printWarning:@"WARNING: missing texgen parm in shader '%s'\n", shader.name];
				continue;
			}

			if ( !Q_stricmp( token, "environment" ) )
			{
				stage->bundle[0].tcGen = TCGEN_ENVIRONMENT_MAPPED;
			}
			else if ( isRTCW && !Q_stricmp( token, "firerisenv" ) )
			{
				stage->bundle[0].tcGen = TCGEN_FIRERISEENV_MAPPED;
			}
			else if ( !Q_stricmp( token, "lightmap" ) )
			{
				stage->bundle[0].tcGen = TCGEN_LIGHTMAP;
			}
			else if ( !Q_stricmp( token, "texture" ) || !Q_stricmp( token, "base" ) )
			{
				stage->bundle[0].tcGen = TCGEN_TEXTURE;
			}
			else if ( !Q_stricmp( token, "vector" ) )
			{
				[self parseVector:text count:3 v:stage->bundle[0].tcGenVectors[0]];
				[self parseVector:text count:3 v:stage->bundle[0].tcGenVectors[1]];

				stage->bundle[0].tcGen = TCGEN_VECTOR;
			}
			else
			{
				[self printWarning:@"WARNING: unknown texgen parm in shader '%s'\n", shader.name];
			}
		}
		//
		// tcMod <type> <...>
		//
		else if ( !Q_stricmp( token, "tcMod" ) )
		{
			char buffer[1024] = "";

			while ( 1 )
			{
				token = COM_ParseExt( text, &tok, NO );
				if ( token[0] == 0 )
					break;
				Q_strcat( buffer, sizeof (buffer), token );
				Q_strcat( buffer, sizeof (buffer), " " );
			}

			[self parseTexMod:buffer stage:stage];
			if ( dropped ) {
				return NO;
			}

			continue;
		}
		//
		// depthmask
		//
		else if ( !Q_stricmp( token, "depthwrite" ) )
		{
			depthMaskBits = GLS_DEPTHMASK_TRUE;
			depthMaskExplicit = YES;

			continue;
		}
		// If this stage has glow...	GLOWXXX (JKA)
		else if ( isJKA && Q_stricmp( token, "glow" ) == 0 )
		{
			stage->glow = YES;

			continue;
		}
		//
		// surfaceSprites <type> ... (JKA)
		//
		else if ( isJKA && !Q_stricmp( token, "surfaceSprites" ) )
		{
			char buffer[1024] = "";

			while ( 1 )
			{
				token = COM_ParseExt( text, &tok, NO );
				if ( token[0] == 0 )
					break;
				Q_strcat( buffer, sizeof( buffer ), token );
				Q_strcat( buffer, sizeof( buffer ), " " );
			}

			[self parseSurfaceSprites:buffer stage:stage];

			continue;
		}
		//
		// ssFademax <fademax>
		// ssFadescale <fadescale>
		// ssVariance <varwidth> <varheight>
		// ssHangdown
		// ssAnyangle
		// ssFaceup
		// ssWind <wind>
		// ssWindIdle <windidle>
		// ssDuration <duration>
		// ssGrow <growwidth> <growheight>
		// ssWeather
		// (JKA)
		//
		else if (isJKA && !Q_stricmpn(token, "ss", 2))	// <--- NOTE ONLY COMPARING FIRST TWO LETTERS
		{
			char buffer[1024] = "";
			char param[128];
			strncpy(param, token, sizeof(param) - 1);
			param[sizeof(param) - 1] = 0;

			while ( 1 )
			{
				token = COM_ParseExt( text, &tok, NO );
				if ( token[0] == 0 )
					break;
				Q_strcat( buffer, sizeof( buffer ), token );
				Q_strcat( buffer, sizeof( buffer ), " " );
			}

			[self parseSurfaceSpritesOptional:param text:buffer stage:stage];

			continue;
		}
		else
		{
			[self printWarning:@"WARNING: unknown parameter '%s' in shader '%s'\n", token, shader.name];
			return NO;
		}
	}

	//
	// if cgen isn't explicitly specified, use either identity or identitylighting
	// (JKA's: not for blendSrcBits 0)
	//
	if ( stage->rgbGen == CGEN_BAD ) {
		if ( ( !isJKA && blendSrcBits == 0 ) ||
			blendSrcBits == GLS_SRCBLEND_ONE ||
			blendSrcBits == GLS_SRCBLEND_SRC_ALPHA ) {
			stage->rgbGen = CGEN_IDENTITY_LIGHTING;
		} else {
			stage->rgbGen = CGEN_IDENTITY;
		}
	}


	//
	// implicitly assume that a GL_ONE GL_ZERO blend mask disables blending
	//
	if ( ( blendSrcBits == GLS_SRCBLEND_ONE ) &&
		 ( blendDstBits == GLS_DSTBLEND_ZERO ) )
	{
		blendDstBits = blendSrcBits = 0;
		depthMaskBits = GLS_DEPTHMASK_TRUE;
	}

	// decide which agens we can skip
	if ( stage->alphaGen == AGEN_IDENTITY ) {
		if ( stage->rgbGen == CGEN_IDENTITY
			|| stage->rgbGen == CGEN_LIGHTING_DIFFUSE ) {
			stage->alphaGen = AGEN_SKIP;
		}
	}

	//
	// compute state bits
	//
	stage->stateBits = depthMaskBits |
		               blendSrcBits | blendDstBits |
					   atestBits |
					   depthFuncBits;

	return YES;
}

/*
===============
ParseDeform

deformVertexes wave <spread> <waveform> <base> <amplitude> <phase> <frequency>
deformVertexes normal <frequency> <amplitude>
deformVertexes move <vector> <waveform> <base> <amplitude> <phase> <frequency>
deformVertexes bulge <bulgeWidth> <bulgeHeight> <bulgeSpeed>
deformVertexes projectionShadow
deformVertexes autoSprite
deformVertexes autoSprite2
deformVertexes text[0-7]
===============
*/
- (void)parseDeform:(idLexer *)text {
	const char	*token;
	idToken		tok;
	deformStage_t	*ds;

	token = COM_ParseExt( text, &tok, NO );
	if ( token[0] == 0 )
	{
		[self printWarning:@"WARNING: missing deform parm in shader '%s'\n", shader.name];
		return;
	}

	if ( shader.numDeforms == MAX_SHADER_DEFORMS ) {
		[self printWarning:@"WARNING: MAX_SHADER_DEFORMS in '%s'\n", shader.name];
		return;
	}

	ds = &shader.deforms[ shader.numDeforms ];
	shader.numDeforms++;

	if ( !Q_stricmp( token, "projectionShadow" ) ) {
		ds->deformation = DEFORM_PROJECTION_SHADOW;
		return;
	}

	if ( !Q_stricmp( token, "autosprite" ) ) {
		ds->deformation = DEFORM_AUTOSPRITE;
		return;
	}

	if ( !Q_stricmp( token, "autosprite2" ) ) {
		ds->deformation = DEFORM_AUTOSPRITE2;
		return;
	}

	if ( !Q_stricmpn( token, "text", 4 ) ) {
		int		n;

		n = token[4] - '0';
		if ( n < 0 || n > 7 ) {
			n = 0;
		}
		ds->deformation = DEFORM_TEXT0 + n;
		return;
	}

	if ( !Q_stricmp( token, "bulge" ) )	{
		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing deformVertexes bulge parm in shader '%s'\n", shader.name];
			return;
		}
		ds->bulgeWidth = atof( token );

		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing deformVertexes bulge parm in shader '%s'\n", shader.name];
			return;
		}
		ds->bulgeHeight = atof( token );

		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing deformVertexes bulge parm in shader '%s'\n", shader.name];
			return;
		}
		ds->bulgeSpeed = atof( token );

		ds->deformation = DEFORM_BULGE;
		return;
	}

	if ( !Q_stricmp( token, "wave" ) )
	{
		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing deformVertexes parm in shader '%s'\n", shader.name];
			return;
		}

		if ( atof( token ) != 0 )
		{
			ds->deformationSpread = 1.0f / atof( token );
		}
		else
		{
			ds->deformationSpread = 100.0f;
			[self printWarning:@"WARNING: illegal div value of 0 in deformVertexes command for shader '%s'\n", shader.name];
		}

		[self parseWaveForm:text wave:&ds->deformationWave];
		ds->deformation = DEFORM_WAVE;
		return;
	}

	if ( !Q_stricmp( token, "normal" ) )
	{
		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing deformVertexes parm in shader '%s'\n", shader.name];
			return;
		}
		ds->deformationWave.amplitude = atof( token );

		token = COM_ParseExt( text, &tok, NO );
		if ( token[0] == 0 )
		{
			[self printWarning:@"WARNING: missing deformVertexes parm in shader '%s'\n", shader.name];
			return;
		}
		ds->deformationWave.frequency = atof( token );

		ds->deformation = DEFORM_NORMALS;
		return;
	}

	if ( !Q_stricmp( token, "move" ) ) {
		int		i;

		for ( i = 0 ; i < 3 ; i++ ) {
			token = COM_ParseExt( text, &tok, NO );
			if ( token[0] == 0 ) {
				[self printWarning:@"WARNING: missing deformVertexes parm in shader '%s'\n", shader.name];
				return;
			}
			ds->moveVector[i] = atof( token );
		}

		[self parseWaveForm:text wave:&ds->deformationWave];
		ds->deformation = DEFORM_MOVE;
		return;
	}

	[self printWarning:@"WARNING: unknown deformVertexes subtype '%s' found in shader '%s'\n", token, shader.name];
}


/*
===============
ParseSkyParms

skyParms <outerbox> <cloudheight> <innerbox>
===============
*/
- (void)parseSkyParms:(idLexer *)text {
	const char	*token;
	idToken		tok;
	static const char	*suf[6] = {"rt", "bk", "lf", "ft", "up", "dn"};
	char		pathname[MAX_QPATH];
	int			i;
	imgFlags_t imgFlags = IMGFLAG_MIPMAP | IMGFLAG_PICMIP;

	// outerbox
	token = COM_ParseExt( text, &tok, NO );
	if ( token[0] == 0 ) {
		[self printWarning:@"WARNING: 'skyParms' missing parameter in shader '%s'\n", shader.name];
		return;
	}
	if ( strcmp( token, "-" ) ) {
		for (i=0 ; i<6 ; i++) {
			snprintf( pathname, sizeof(pathname), "%s_%s.tga"
				, token, suf[i] );
			if ( ![self findImageFile:pathname type:IMGTYPE_COLORALPHA flags:imgFlags | IMGFLAG_CLAMPTOEDGE
								image:&shader.sky.outerbox[i]] ) {
				UDSetImage( &shader.sky.outerbox[i], "*default" );
			}
		}
		shader.sky.hasOuterbox = YES;
	}

	// cloudheight
	token = COM_ParseExt( text, &tok, NO );
	if ( token[0] == 0 ) {
		[self printWarning:@"WARNING: 'skyParms' missing parameter in shader '%s'\n", shader.name];
		return;
	}
	shader.sky.cloudHeight = atof( token );
	if ( !shader.sky.cloudHeight ) {
		shader.sky.cloudHeight = 512;
	}
	// (R_InitSkyTexCoords( shader.sky.cloudHeight ): the renderer's)


	// innerbox
	token = COM_ParseExt( text, &tok, NO );
	if ( token[0] == 0 ) {
		[self printWarning:@"WARNING: 'skyParms' missing parameter in shader '%s'\n", shader.name];
		return;
	}
	if ( strcmp( token, "-" ) ) {
		for (i=0 ; i<6 ; i++) {
			snprintf( pathname, sizeof(pathname), "%s_%s.tga"
				, token, suf[i] );
			if ( ![self findImageFile:pathname type:IMGTYPE_COLORALPHA flags:imgFlags image:&shader.sky.innerbox[i]] ) {
				UDSetImage( &shader.sky.innerbox[i], "*default" );
			}
		}
		shader.sky.hasInnerbox = YES;
	}

	shader.isSky = YES;
}

/*
===============
ParseSkyParms (JKA's)

skyParms <outerbox> <cloudheight> <innerbox>
===============
*/
- (void)parseJKASkyParms:(idLexer *)text {
	const char	*token;
	idToken		tok;
	static const char	*suf[6] = {"rt", "lf", "bk", "ft", "up", "dn"};
	char		pathname[MAX_QPATH];
	int			i;
	imgFlags_t	imgFlags = IMGFLAG_MIPMAP | IMGFLAG_PICMIP | IMGFLAG_CLAMPTOEDGE | ( shader.noTC ? IMGFLAG_NO_COMPRESSION : 0 );

	// shader.sky = Hunk_Alloc( … )
	shader.isSky = YES;

	// outerbox
	token = COM_ParseExt( text, &tok, NO );
	if ( token[0] == 0 ) {
		[self printWarning:@"WARNING: 'skyParms' missing parameter in shader '%s'\n", shader.name];
		return;
	}
	if ( strcmp( token, "-" ) ) {
		for (i=0 ; i<6 ; i++) {
			snprintf( pathname, sizeof(pathname), "%s_%s", token, suf[i] );
			if ( ![self findImageFile:pathname type:IMGTYPE_COLORALPHA flags:imgFlags image:&shader.sky.outerbox[i]] ) {
				if (i) {
					shader.sky.outerbox[i] = shader.sky.outerbox[i-1];//not found, so let's use the previous image
				} else {
					UDSetImage( &shader.sky.outerbox[i], "*default" );
				}
			}
		}
		shader.sky.hasOuterbox = YES;
	}

	// cloudheight
	token = COM_ParseExt( text, &tok, NO );
	if ( token[0] == 0 ) {
		[self printWarning:@"WARNING: 'skyParms' missing cloudheight in shader '%s'\n", shader.name];
		return;
	}
	shader.sky.cloudHeight = atof( token );
	if ( !shader.sky.cloudHeight ) {
		shader.sky.cloudHeight = 512;
	}
	// (R_InitSkyTexCoords( shader.sky->cloudHeight ): the renderer's)

	// innerbox
	token = COM_ParseExt( text, &tok, NO );
	if ( strcmp( token, "-" ) ) {
		[self printWarning:@"WARNING: in shader '%s' 'skyParms', innerbox is not supported!", shader.name];
	}
}


/*
=================
ParseSort
=================
*/
- (void)parseSort:(idLexer *)text {
	const char	*token;
	idToken		tok;

	token = COM_ParseExt( text, &tok, NO );
	if ( token[0] == 0 ) {
		[self printWarning:@"WARNING: missing sort parameter in shader '%s'\n", shader.name];
		return;
	}

	if ( !Q_stricmp( token, "portal" ) ) {
		shader.sort = SS_PORTAL;
	} else if ( !Q_stricmp( token, "sky" ) ) {
		shader.sort = SS_ENVIRONMENT;
	} else if ( !Q_stricmp( token, "opaque" ) ) {
		shader.sort = SS_OPAQUE;
	}else if ( !Q_stricmp( token, "decal" ) ) {
		shader.sort = SS_DECAL;
	} else if ( !Q_stricmp( token, "seeThrough" ) ) {
		shader.sort = SS_SEE_THROUGH;
	} else if ( !Q_stricmp( token, "banner" ) ) {
		shader.sort = SS_BANNER;
	} else if ( !Q_stricmp( token, "additive" ) ) {
		shader.sort = SORT( SS_BLEND1 );
	} else if ( !Q_stricmp( token, "nearest" ) ) {
		shader.sort = SORT( SS_NEAREST );
	} else if ( !Q_stricmp( token, "underwater" ) ) {
		shader.sort = SORT( SS_UNDERWATER );
	} else if ( isJKA && !Q_stricmp( token, "inside" ) ) {
		shader.sort = JKA_SS_INSIDE;
	} else if ( isJKA && !Q_stricmp( token, "mid_inside" ) ) {
		shader.sort = JKA_SS_MID_INSIDE;
	} else if ( isJKA && !Q_stricmp( token, "middle" ) ) {
		shader.sort = JKA_SS_MIDDLE;
	} else if ( isJKA && !Q_stricmp( token, "mid_outside" ) ) {
		shader.sort = JKA_SS_MID_OUTSIDE;
	} else if ( isJKA && !Q_stricmp( token, "outside" ) ) {
		shader.sort = JKA_SS_OUTSIDE;
	} else {
		shader.sort = atof( token );
	}
}



// this table is also present in q3map

typedef struct {
	char	*name;
	int		clearSolid, surfaceFlags, contents;
} infoParm_t;

static const infoParm_t	ioq3InfoParms[] = {
	// server relevant contents
	{"water",		1,	0,	CONTENTS_WATER },
	{"slime",		1,	0,	CONTENTS_SLIME },		// mildly damaging
	{"lava",		1,	0,	CONTENTS_LAVA },		// very damaging
	{"playerclip",	1,	0,	CONTENTS_PLAYERCLIP },
	{"monsterclip",	1,	0,	CONTENTS_MONSTERCLIP },
	{"nodrop",		1,	0,	(int)CONTENTS_NODROP },		// don't drop items or leave bodies (death fog, lava, etc)
	{"nonsolid",	1,	SURF_NONSOLID,	0},						// clears the solid flag

	// utility relevant attributes
	{"origin",		1,	0,	CONTENTS_ORIGIN },		// center of rotating brushes
	{"trans",		0,	0,	CONTENTS_TRANSLUCENT },	// don't eat contained surfaces
	{"detail",		0,	0,	CONTENTS_DETAIL },		// don't include in structural bsp
	{"structural",	0,	0,	CONTENTS_STRUCTURAL },	// force into structural bsp even if trnas
	{"areaportal",	1,	0,	CONTENTS_AREAPORTAL },	// divides areas
	{"clusterportal", 1,0,  CONTENTS_CLUSTERPORTAL },	// for bots
	{"donotenter",  1,  0,  CONTENTS_DONOTENTER },		// for bots

	{"fog",			1,	0,	CONTENTS_FOG},			// carves surfaces entering
	{"sky",			0,	SURF_SKY,		0 },		// emit light from an environment map
	{"lightfilter",	0,	SURF_LIGHTFILTER, 0 },		// filter light going through it
	{"alphashadow",	0,	SURF_ALPHASHADOW, 0 },		// test light on a per-pixel basis
	{"hint",		0,	SURF_HINT,		0 },		// use as a primary splitter

	// server attributes
	{"slick",		0,	SURF_SLICK,		0 },
	{"noimpact",	0,	SURF_NOIMPACT,	0 },		// don't make impact explosions or marks
	{"nomarks",		0,	SURF_NOMARKS,	0 },		// don't make impact marks, but still explode
	{"ladder",		0,	SURF_LADDER,	0 },
	{"nodamage",	0,	SURF_NODAMAGE,	0 },
	{"metalsteps",	0,	SURF_METALSTEPS,0 },
	{"flesh",		0,	SURF_FLESH,		0 },
	{"nosteps",		0,	SURF_NOSTEPS,	0 },

	// drawsurf attributes
	{"nodraw",		0,	SURF_NODRAW,	0 },	// don't generate a drawsurface (or a lightmap)
	{"pointlight",	0,	SURF_POINTLIGHT, 0 },	// sample lighting at vertexes
	{"nolightmap",	0,	SURF_NOLIGHTMAP,0 },	// don't generate a lightmap
	{"nodlight",	0,	SURF_NODLIGHT, 0 },		// don't ever add dynamic lights
	{"dust",		0,	SURF_DUST, 0}			// leave a dust trail when walking on this surface
};


// RTCW's (its surfaceflags.h's values)
static const infoParm_t	rtcwInfoParms[] = {
	// Ridah, server relevant contents
	{"clipmissile",  1,  0,  128 },          // CONTENTS_MISSILECLIP, impact only specific weapons (rl, gl)
	// Ridah
	{"ai_nosight",   1,  0,  0x1000 },       // CONTENTS_AI_NOSIGHT
	// Ridah
	{"clipshot", 1,  0,  0x2000 },           // CONTENTS_CLIPSHOT, stops bullets

	// server relevant contents
	{"water",        1,  0,  32 },           // CONTENTS_WATER
	{"slag",     1,  0,  16 },               // CONTENTS_SLIME: uses the CONTENTS_SLIME flag, but the shader reference is changed to 'slag'
	{"lava",     1,  0,  8 },                // CONTENTS_LAVA
	{"playerclip",   1,  0,  0x10000 },
	{"monsterclip",  1,  0,  0x20000 },
	{"nodrop",       1,  0,  (int)0x80000000 },
	{"nonsolid", 1,  0x4000,  0},            // SURF_NONSOLID

	// utility relevant attributes
	{"origin",       1,  0,  0x1000000 },
	{"trans",        0,  0,  0x20000000 },
	{"detail",       0,  0,  0x8000000 },
	{"structural",   0,  0,  0x10000000 },
	{"areaportal",   1,  0,  0x8000 },
	{"clusterportal", 1,0,  0x100000 },
	{"donotenter",  1,  0,  0x200000 },

	// Rafael - nopass
	{"donotenterlarge", 1, 0,    0x400000 },  // CONTENTS_DONOTENTER_LARGE

	{"fog",          1,  0,  64},            // CONTENTS_FOG
	{"sky",          0,  0x4,       0 },     // SURF_SKY
	{"lightfilter",  0,  0x8000, 0 },
	{"alphashadow",  0,  0x10000, 0 },
	{"hint",     0,  0x100,      0 },

	// server attributes
	{"slick",            0,  0x2,     0 },
	{"noimpact",     0,  0x10,  0 },
	{"nomarks",          0,  0x20,   0 },
	{"ladder",           0,  0x8,    0 },
	{"nodamage",     0,  0x1,  0 },

	{"monsterslick", 0,  0x4000000,  0},     // SURF_MONSTERSLICK, surf only slick for monsters

	{"glass",        0,  0x200000,     0 },  // SURF_GLASS
	{"ceramic",      0,  0x40,   0 },        // SURF_CERAMIC

	// steps
	{"metal",        0,  0x1000,     0 },    // SURF_METAL
	{"metalsteps",   0,  0x1000,     0 },    // retain bw compatibility with Q3A metal shaders... (SA)
	{"nosteps",      0,  0x2000,   0 },
	{"woodsteps",    0,  0x40000,      0 },  // SURF_WOOD
	{"grasssteps",   0,  0x80000,     0 },   // SURF_GRASS
	{"gravelsteps",  0,  0x100000,    0 },   // SURF_GRAVEL
	{"carpetsteps",  0,  0x2000000,    0 },  // SURF_CARPET
	{"snowsteps",    0,  0x400000,      0 }, // SURF_SNOW
	{"roofsteps",    0,  0x800000,      0 }, // SURF_ROOF, tile roof

	{"rubble", 0, 0x1000000, 0 },            // SURF_RUBBLE

	// drawsurf attributes
	{"nodraw",       0,  0x80,    0 },
	{"pointlight",   0,  0x800, 0 },
	{"nolightmap",   0,  0x400,0 },
	{"nodlight", 0,  0x20000, 0 },

	{"monsterslicknorth",    0, 0x10000000,0},  // SURF_MONSLICK_N
	{"monsterslickeast", 0, 0x20000000,0},      // SURF_MONSLICK_E
	{"monsterslicksouth",    0, 0x40000000,0},  // SURF_MONSLICK_S
	{"monsterslickwest", 0, 0x8000000,0}        // SURF_MONSLICK_W

};

// JKA's: clearSolid a mask the contents are and'ed with (its surfaceflags.h's values)
typedef struct {
	const char	*name;
	uint32_t	clearSolid, surfaceFlags, contents;
} jkaInfoParm_t;

static const jkaInfoParm_t	jkaInfoParms[] = {
	// Game content Flags
	{ "nonsolid",		~0x00000001u,				0,			0 },					// special hack to clear solid flag (CONTENTS_SOLID)
	{ "nonopaque",		~0x00008000u,				0,			0 },					// special hack to clear opaque flag (CONTENTS_OPAQUE)
	{ "lava",			~0x00000001u,				0,			0x00000002u },			// very damaging (CONTENTS_LAVA)
	{ "slime",			~0x00000001u,				0,			0x00020000u },			// mildly damaging (CONTENTS_SLIME)
	{ "water",			~0x00000001u,				0,			0x00000004u },			// CONTENTS_WATER
	{ "fog",			~0x00000001u,				0,			0x00000008u },			// carves surfaces entering (CONTENTS_FOG)
	{ "shotclip",		~0x00000001u,				0,			0x00000080u },			// block shots, but not people (CONTENTS_SHOTCLIP)
	{ "playerclip",		~(0x00000001u|0x00008000u),	0,			0x00000010u },			// block only the player (CONTENTS_PLAYERCLIP)
	{ "monsterclip",	~(0x00000001u|0x00008000u),	0,			0x00000020u },			// CONTENTS_MONSTERCLIP
	{ "botclip",		~(0x00000001u|0x00008000u),	0,			0x00000040u },			// for bots (CONTENTS_BOTCLIP)
	{ "trigger",		~(0x00000001u|0x00008000u),	0,			0x00000400u },			// CONTENTS_TRIGGER
	{ "nodrop",			~(0x00000001u|0x00008000u),	0,			0x00000800u },			// don't drop items or leave bodies (death fog, lava, etc) (CONTENTS_NODROP)
	{ "terrain",		~(0x00000001u|0x00008000u),	0,			0x00001000u },			// use special terrain collsion (CONTENTS_TERRAIN)
	{ "ladder",			~(0x00000001u|0x00008000u),	0,			0x00002000u },			// climb up in it like water (CONTENTS_LADDER)
	{ "abseil",			~(0x00000001u|0x00008000u),	0,			0x00004000u },			// can abseil down this brush (CONTENTS_ABSEIL)
	{ "outside",		~(0x00000001u|0x00008000u),	0,			0x00010000u },			// volume is considered to be in the outside (i.e. not indoors) (CONTENTS_OUTSIDE)
	{ "inside",			~(0x00000001u|0x00008000u),	0,			0x10000000u },			// volume is considered to be inside (i.e. indoors) (CONTENTS_INSIDE)

	{ "detail",			0xFFFFFFFFu,				0,			0x08000000u },			// don't include in structural bsp (CONTENTS_DETAIL)
	{ "trans",			0xFFFFFFFFu,				0,			0x80000000u },			// surface has an alpha component (CONTENTS_TRANSLUCENT)

	/* Game surface flags */
	{ "sky",			0xFFFFFFFFu,				0x00002000u,	0 },				// emit light from an environment map (SURF_SKY)
	{ "slick",			0xFFFFFFFFu,				0x00004000u,	0 },				// SURF_SLICK

	{ "nodamage",		0xFFFFFFFFu,				0x00040000u,	0 },				// SURF_NODAMAGE
	{ "noimpact",		0xFFFFFFFFu,				0x00080000u,	0 },				// don't make impact explosions or marks (SURF_NOIMPACT)
	{ "nomarks",		0xFFFFFFFFu,				0x00100000u,	0 },				// don't make impact marks, but still explode (SURF_NOMARKS)
	{ "nodraw",			0xFFFFFFFFu,				0x00200000u,	0 },				// don't generate a drawsurface (or a lightmap) (SURF_NODRAW)
	{ "nosteps",		0xFFFFFFFFu,				0x00400000u,	0 },				// SURF_NOSTEPS
	{ "nodlight",		0xFFFFFFFFu,				0x00800000u,	0 },				// don't ever add dynamic lights (SURF_NODLIGHT)
	{ "metalsteps",		0xFFFFFFFFu,				0x00008000u,	0 },				// SURF_METALSTEPS
	{ "nomiscents",		0xFFFFFFFFu,				0x01000000u,	0 },				// No misc ents on this surface (SURF_NOMISCENTS)
	{ "forcefield",		0xFFFFFFFFu,				0x00010000u,	0 },				// SURF_FORCEFIELD
	{ "forcesight",		0xFFFFFFFFu,				0x02000000u,	0 },				// only visible with force sight (SURF_FORCESIGHT)
};

/*
=================
ParseMaterial (JKA)
=================
*/
static const char *materialNames[MATERIAL_LAST] =
{
	MATERIALS
};

- (void)parseMaterial:(idLexer *)text
{
	const char	*token;
	idToken		tok;
	int		i;

	token = COM_ParseExt( text, &tok, NO );
	if ( token[0] == 0 )
	{
		[self printWarning:@"WARNING: missing material in shader '%s'\n", shader.name];
		return;
	}
	for(i = 0; i < MATERIAL_LAST; i++)
	{
		if ( !Q_stricmp( token, materialNames[i] ) )
		{
			shader.surfaceFlags |= i;
			break;
		}
	}
}

/*
===============
ParseSurfaceParm

surfaceparm <name>
===============
*/
- (void)parseSurfaceParm:(idLexer *)text {
	const char	*token;
	idToken		tok;
	const infoParm_t *infoParms = isRTCW ? rtcwInfoParms : ioq3InfoParms;
	int		numInfoParms = isRTCW ? sizeof( rtcwInfoParms ) / sizeof( rtcwInfoParms[0] )
								  : sizeof( ioq3InfoParms ) / sizeof( ioq3InfoParms[0] );
	int		i;

	token = COM_ParseExt( text, &tok, NO );
	if ( isJKA ) {
		for ( i = 0 ; i < (int)( sizeof( jkaInfoParms ) / sizeof( jkaInfoParms[0] ) ) ; i++ ) {
			if ( !Q_stricmp( token, jkaInfoParms[i].name ) ) {
				shader.surfaceFlags |= jkaInfoParms[i].surfaceFlags;
				shader.contentFlags |= jkaInfoParms[i].contents;
				shader.contentFlags &= jkaInfoParms[i].clearSolid;
				break;
			}
		}
		return;
	}
	for ( i = 0 ; i < numInfoParms ; i++ ) {
		if ( !Q_stricmp( token, infoParms[i].name ) ) {
			shader.surfaceFlags |= infoParms[i].surfaceFlags;
			shader.contentFlags |= infoParms[i].contents;
			break;
		}
	}
}

/*
=================
ParseShader's keywords of RTCW's (iortcw SP), from skyfogvars to
nocompress: NO for none of them; @a failed when ParseShader fails.
=================
*/
- (BOOL)parseRTCWShaderKeyword:(const char *)token text:(idLexer *)text failed:(BOOL *)failed {
	idToken tok;
	*failed = NO;

	// ydnar: skyfogvars <(r,g,b)> <dist>
	if ( !Q_stricmp( token, "skyfogvars" ) ) {
		float fogColor[3];

		if ( ![self parseVector:text count:3 v:fogColor] ) {
			*failed = YES;
			return YES;
		}
		token = COM_ParseExt( text, &tok, NO );

		if ( !token[0] ) {
			[self printWarning:@"WARNING: missing density value for sky fog\n"];
			return YES;
		}

		if ( atof( token ) > 1 ) {
			[self printWarning:@"WARNING: last value for skyfogvars is 'density' which needs to be 0.0-1.0\n"];
			return YES;
		}

		// R_SetFog( FOG_SKY, 0, 5, fogColor[0], fogColor[1], fogColor[2], atof( token ) );
		self.skyFog = @[@(fogColor[0]), @(fogColor[1]), @(fogColor[2]), @(atof( token ))];
		return YES;
	}
	else if ( !Q_stricmp( token, "sunshader" ) ) {
		token = COM_ParseExt( text, &tok, NO );
		if ( !token[0] ) {
			[self printWarning:@"WARNING: missing shader name for 'sunshader'\n"];
			return YES;
		}
		self.sunShaderName = @"sun";
	}
	else if ( !Q_stricmp( token, "lightgridmulamb" ) ) { // ambient multiplier for lightgrid
		token = COM_ParseExt( text, &tok, NO );
		if ( !token[0] ) {
			[self printWarning:@"WARNING: missing value for 'lightgrid ambient multiplier'\n"];
			return YES;
		}
		if ( atof( token ) > 0 ) {
			lightGridMulAmbient = atof( token );
		}
	}
	else if ( !Q_stricmp( token, "lightgridmuldir" ) ) { // directional multiplier for lightgrid
		token = COM_ParseExt( text, &tok, NO );
		if ( !token[0] ) {
			[self printWarning:@"WARNING: missing value for 'lightgrid directional multiplier'\n"];
			return YES;
		}
		if ( atof( token ) > 0 ) {
			lightGridMulDirected = atof( token );
		}
	}
	else if ( !Q_stricmp( token, "waterfogvars" ) ) {
		float watercolor[3];
		float fogvar;
		char fogString[64];

		if ( ![self parseVector:text count:3 v:watercolor] ) {
			*failed = YES;
			return YES;
		}
		token = COM_ParseExt( text, &tok, NO );

		if ( !token[0] ) {
			[self printWarning:@"WARNING: missing density/distance value for water fog\n"];
			return YES;
		}

		fogvar = atof( token );

		//----(SA)	right now allow one water color per map.  I'm sure this will need
		//			to change at some point, but I'm not sure how to track fog parameters
		//			on a "per-water volume" basis yet.

		if ( fogvar == 0 ) {       // '0' specifies "use the map values for everything except the fog color
			// TODO
		} else if ( fogvar > 1 )      { // distance "linear" fog
			snprintf( fogString, sizeof( fogString ), "0 %d 1.1 %f %f %f 200", (int)fogvar, watercolor[0], watercolor[1], watercolor[2] );
//			R_SetFog(FOG_WATER, 0, fogvar, watercolor[0], watercolor[1], watercolor[2], 1.1);
		} else {                      // density "exp" fog
			snprintf( fogString, sizeof( fogString ), "0 5 %f %f %f %f 200", fogvar, watercolor[0], watercolor[1], watercolor[2] );
//			R_SetFog(FOG_WATER, 0, 5, watercolor[0], watercolor[1], watercolor[2], fogvar);
		}

//		near
//		far
//		density
//		r,g,b
//		time to complete
		// ri.Cvar_Set( "r_waterFogColor", fogString ) (with a 0, fogString as
		// the stack left it: nothing here)
		if ( fogvar != 0 ) {
			self.waterFogColor = @(fogString);
		}

		return YES;
	}
	// ydnar: fogvars <(r,g,b)> <dist>
	else if ( !Q_stricmp( token, "fogvars" ) ) {
		float fogColor[3];
		float fogDensity;
		int fogFar;

		if ( ![self parseVector:text count:3 v:fogColor] ) {
			*failed = YES;
			return YES;
		}

		token = COM_ParseExt( text, &tok, NO );
		if ( !token[0] ) {
			[self printWarning:@"WARNING: missing density value for the fog\n"];
			return YES;
		}


		//----(SA)	NOTE:	fogFar > 1 means the shader is setting the farclip, < 1 means setting
		//					density (so old maps or maps that just need softening fog don't have to care about farclip)

		fogDensity = atof( token );
		if ( fogDensity >= 1 ) { // linear
			fogFar = fogDensity;
		} else {
			fogFar = 5;
		}

//		R_SetFog(FOG_MAP, 0, fogFar, fogColor[0], fogColor[1], fogColor[2], fogDensity);
		// ri.Cvar_Set( "r_mapFogColor", … )
		self.mapFogColor = [NSString stringWithFormat:@"0 %d %f %f %f %f 0", fogFar, fogDensity, fogColor[0], fogColor[1], fogColor[2]];

//		R_SetFog(FOG_CMD_SWITCHFOG, FOG_MAP, 50, 0, 0, 0, 0);

		return YES;
	}
	// done.
	// Ridah
	else if ( !Q_stricmp( token, "nofog" ) ) {
		shader.noFog = YES;
		return YES;
	}
	// RF, allow each shader to permit compression if available
	else if ( !Q_stricmp( token, "allowcompress" ) ) {
		allowCompress = 1;
		return YES;
	} else if ( !Q_stricmp( token, "nocompress" ) )   {
		allowCompress = -1;
		return YES;
	}
	else {
		return NO;
	}
	return YES;
}

/*
=================
ParseShader

The current text pointer is at the explicit text definition of the
shader.  Parse it into the global shader variable.  Later functions
will optimize it.
=================
*/
- (BOOL)parseShader:(idLexer *)text
{
	const char *token;
	idToken tok;
	int s;
	BOOL failed = NO;

	s = 0;

	token = COM_ParseExt( text, &tok, YES );
	if ( token[0] != '{' )
	{
		[self printWarning:@"WARNING: expecting '{', found '%s' instead in shader '%s'\n", token, shader.name];
		return NO;
	}

	while ( 1 )
	{
		token = COM_ParseExt( text, &tok, YES );
		if ( !token[0] )
		{
			[self printWarning:@"WARNING: no concluding '}' in shader %s\n", shader.name];
			return NO;
		}

		// end of shader definition
		if ( token[0] == '}' )
		{
			[self noteClose:&tok inLexer:text];
			break;
		}

		[self noteToken:&tok inLexer:text kind:token[0] == '{' ? UDDeclTextStage : UDDeclTextKeyword];

		// stage definition
		if ( token[0] == '{' )
		{
			if ( s >= MAX_SHADER_STAGES ) {
				[self printWarning:@"WARNING: too many stages in shader %s (max is %i)\n", shader.name, MAX_SHADER_STAGES];
				return NO;
			}

			numParsedStages = s + 1;
			if ( ![self parseStage:&stages[s] text:text] )
			{
				return NO;
			}
			stages[s].active = YES;
			if ( stages[s].glow )
			{
				shader.hasGlow = YES;
			}
			s++;

			continue;
		}
		// skip stuff that only the QuakeEdRadient needs
		else if ( !Q_stricmpn( token, "qer", 3 ) ) {
			SkipRestOfLine( text );
			continue;
		}
		// material deprecated as of 11 Jan 01
		// material undeprecated as of 7 May 01 - q3map_material deprecated
		// (JKA)
		else if ( isJKA && ( !Q_stricmp( token, "material" ) || !Q_stricmp( token, "q3map_material" ) ) )
		{
			[self parseMaterial:text];
		}
		// sun parms (JKA: sun too)
		else if ( ( isJKA && !Q_stricmp( token, "sun" ) ) || !Q_stricmp( token, "q3map_sun" ) || !Q_stricmp( token, "q3map_sunExt" ) ) {
			float	a, b;

			token = COM_ParseExt( text, &tok, NO );
			sunLight[0] = atof( token );
			token = COM_ParseExt( text, &tok, NO );
			sunLight[1] = atof( token );
			token = COM_ParseExt( text, &tok, NO );
			sunLight[2] = atof( token );

			VectorNormalize( sunLight );

			token = COM_ParseExt( text, &tok, NO );
			a = atof( token );
			sunLight[0] *= a;
			sunLight[1] *= a;
			sunLight[2] *= a;

			token = COM_ParseExt( text, &tok, NO );
			a = atof( token );
			a = a / 180 * M_PI;

			token = COM_ParseExt( text, &tok, NO );
			b = atof( token );
			b = b / 180 * M_PI;

			sunDirection[0] = cos( a ) * cos( b );
			sunDirection[1] = sin( a ) * cos( b );
			sunDirection[2] = sin( b );
			hasSun = YES;

			SkipRestOfLine( text );
			continue;
		}
		// q3map_surfacelight deprecated as of 16 Jul 01 (JKA)
		else if ( isJKA && ( !Q_stricmp( token, "surfacelight" ) || !Q_stricmp( token, "q3map_surfacelight" ) ) )
		{
			token = COM_ParseExt( text, &tok, NO );
			sunSurfaceLight = atoi( token );
		}
		else if ( isJKA && !Q_stricmp( token, "lightColor" ) )
		{
			/*
			if ( !ParseVector( text, 3, tr.sunAmbient ) )
			{
				return qfalse;
			}
			*/
			//SP skips this so I'm skipping it here too.
			SkipRestOfLine( text );
			continue;
		}
		else if ( !Q_stricmp( token, "deformVertexes" ) || ( isJKA && !Q_stricmp( token, "deform" ) ) ) {
			[self parseDeform:text];
			continue;
		}
		else if ( !Q_stricmp( token, "tesssize" ) ) {
			SkipRestOfLine( text );
			continue;
		}
		else if ( !Q_stricmp( token, "clampTime" ) ) {
			token = COM_ParseExt( text, &tok, NO );
			if (token[0]) {
				shader.clampTime = atof(token);
			}
		}
		// skip stuff that only the q3map needs
		else if ( !Q_stricmpn( token, "q3map", 5 ) ) {
			SkipRestOfLine( text );
			continue;
		}
		// skip stuff that only q3map or the server needs
		else if ( !Q_stricmp( token, "surfaceParm" ) ) {
			[self parseSurfaceParm:text];
			continue;
		}
		// no mip maps
		else if ( !Q_stricmp( token, "nomipmaps" ) )
		{
			shader.noMipMaps = YES;
			shader.noPicMip = YES;
			continue;
		}
		// no picmip adjustment
		else if ( !Q_stricmp( token, "nopicmip" ) )
		{
			shader.noPicMip = YES;
			continue;
		}
		else if ( isJKA && !Q_stricmp( token, "noglfog" ) )
		{
			shader.fogPass = FP_NONE;
			continue;
		}
		// character picmip adjustment (RTCW)
		else if ( isRTCW && !Q_stricmp( token, "picmip2" ) ) {
			shader.characterMip = YES;
			continue;
		}
		// polygonOffset
		else if ( !Q_stricmp( token, "polygonOffset" ) )
		{
			shader.polygonOffset = YES;
			continue;
		}
		else if ( isJKA && !Q_stricmp( token, "noTC" ) )
		{
			shader.noTC = YES;
			continue;
		}
		// entityMergable, allowing sprite surfaces from multiple entities
		// to be merged into one batch.  This is a savings for smoke
		// puffs and blood, but can't be used for anything where the
		// shader calcs (not the surface function) reference the entity color or scroll
		else if ( !Q_stricmp( token, "entityMergable" ) )
		{
			shader.entityMergable = YES;
			continue;
		}
		// fogParms
		else if ( !Q_stricmp( token, "fogParms" ) )
		{
			if ( ![self parseVector:text count:3 v:shader.fogParms.color] ) {
				return NO;
			}

			if ( r_greyscale->integer )
			{
				float luminance;

				luminance = LUMA( shader.fogParms.color[0], shader.fogParms.color[1], shader.fogParms.color[2] );
				shader.fogParms.color[0] = shader.fogParms.color[1] = shader.fogParms.color[2] = luminance;
			}
			else if ( r_greyscale->value )
			{
				float luminance;

				luminance = LUMA( shader.fogParms.color[0], shader.fogParms.color[1], shader.fogParms.color[2] );
				shader.fogParms.color[0] = LERP( shader.fogParms.color[0], luminance, r_greyscale->value );
				shader.fogParms.color[1] = LERP( shader.fogParms.color[1], luminance, r_greyscale->value );
				shader.fogParms.color[2] = LERP( shader.fogParms.color[2], luminance, r_greyscale->value );
			}

			token = COM_ParseExt( text, &tok, NO );
			if ( !token[0] )
			{
				[self printWarning:@"WARNING: missing parm for 'fogParms' keyword in shader '%s'\n", shader.name];
				continue;
			}
			shader.fogParms.depthForOpaque = atof( token );

			// skip any old gradient directions
			SkipRestOfLine( text );
			continue;
		}
		// portal
		else if ( !Q_stricmp(token, "portal") )
		{
			shader.sort = SS_PORTAL;
			continue;
		}
		// skyparms <cloudheight> <outerbox> <innerbox>
		else if ( !Q_stricmp( token, "skyparms" ) )
		{
			if ( isJKA ) {
				[self parseJKASkyParms:text];
			} else {
				[self parseSkyParms:text];
			}
			continue;
		}
		// RTCW's
		else if ( isRTCW && [self parseRTCWShaderKeyword:token text:text failed:&failed] ) {
			if ( failed ) {
				return NO;
			}
			continue;
		}
		// light <value> determines flaring in q3map, not needed here
		else if ( !Q_stricmp(token, "light") )
		{
			(void)COM_ParseExt( text, &tok, NO );
			continue;
		}
		// cull <face>
		else if ( !Q_stricmp( token, "cull") )
		{
			token = COM_ParseExt( text, &tok, NO );
			if ( token[0] == 0 )
			{
				[self printWarning:@"WARNING: missing cull parms in shader '%s'\n", shader.name];
				continue;
			}

			if ( !Q_stricmp( token, "none" ) || !Q_stricmp( token, "twosided" ) || !Q_stricmp( token, "disable" ) )
			{
				shader.cullType = CT_TWO_SIDED;
			}
			else if ( !Q_stricmp( token, "back" ) || !Q_stricmp( token, "backside" ) || !Q_stricmp( token, "backsided" ) )
			{
				shader.cullType = CT_BACK_SIDED;
			}
			else
			{
				[self printWarning:@"WARNING: invalid cull parm '%s' in shader '%s'\n", token, shader.name];
			}
			continue;
		}
		// sort
		else if ( !Q_stricmp( token, "sort" ) )
		{
			[self parseSort:text];
			continue;
		}
		else
		{
			[self printWarning:@"WARNING: unknown general shader parameter '%s' in '%s'\n", token, shader.name];
			return NO;
		}
	}

	//
	// ignore shaders that don't have any stages, unless it is a sky or fog
	//
	if ( s == 0 && !shader.isSky && !(shader.contentFlags & ( isJKA ? JKA_CONTENTS_FOG : CONTENTS_FOG ) ) ) {
		return NO;
	}

	shader.explicitlyDefined = YES;

	if ( isJKA ) {
		[self fixRetailShader:text];
	}

	return YES;
}

// JKA's hashes of the retail shaders it fixes
#define RETAIL_ROCKET_WEDGE_SHADER_HASH (1217042)
#define RETAIL_ARROW_W_SHADER_HASH (1650186)

/// generateHashValueForText (JKA's)
static uint32_t generateHashValueForText( const char *string, size_t length )
{
	int i = 0;
	uint32_t hash = 0;

	while ( length-- )
	{
		hash += string[i] * (i + 119);
		i++;
	}

	return (hash ^ (hash >> 10) ^ (hash >> 20));
}

/// COM_CompressShader (JKA's): the text as ScanAndLoadShaderFiles keeps
/// it, its comments out and its white space one character.
static int COM_CompressShader( char *data_p )
{
	char *in, *out;
	int c;
	BOOL newline = NO, whitespace = NO;

	in = out = data_p;
	if ( in )
	{
		while ( (c = *in) != 0 )
		{
			// skip double slash comments
			if ( c == '/' && in[1] == '/' )
			{
				while ( *in && *in != '\n' )
				{
					in++;
				}
			}
			// skip number sign comments
			else if ( c == '#' )
			{
				while ( *in && *in != '\n' )
				{
					in++;
				}
			}
			// skip /* */ comments
			else if ( c == '/' && in[1] == '*' )
			{
				while ( *in && (*in != '*' || in[1] != '/') )
					in++;
				if ( *in )
					in += 2;
			}
			// record when we hit a newline
			else if ( c == '\n' || c == '\r' )
			{
				newline = YES;
				in++;
			}
			// record when we hit whitespace
			else if ( c == ' ' || c == '\t' )
			{
				whitespace = YES;
				in++;
				// an actual token
			}
			else
			{
				// if we have a pending newline, emit it (and it counts as whitespace)
				if ( newline )
				{
					*out++ = '\n';
					newline = NO;
					whitespace = NO;
				} if ( whitespace )
				{
					*out++ = ' ';
					whitespace = NO;
				}

				// copy quoted strings unmolested
				if ( c == '"' )
				{
					*out++ = c;
					in++;
					while ( 1 )
					{
						c = *in;
						if ( c && c != '"' )
						{
							*out++ = c;
							in++;
						}
						else
						{
							break;
						}
					}
					if ( c == '"' )
					{
						*out++ = c;
						in++;
					}
				}
				else
				{
					*out = c;
					out++;
					in++;
				}
			}
		}

		*out = 0;
	}
	return (int)(out - data_p);
}

/// generateHashValueForText of the compressed text from @a begin to
/// @a end, after @a separator.
static uint32_t UDHashShaderText( const char *separator, const char *begin, const char *end ) {
	size_t separatorLength = strlen( separator );
	NSMutableData *compressed = [NSMutableData dataWithLength:separatorLength + (NSUInteger)( end - begin ) + 1];
	memcpy( compressed.mutableBytes, separator, separatorLength );
	memcpy( (char *)compressed.mutableBytes + separatorLength, begin, (size_t)( end - begin ) );
	int length = COM_CompressShader( compressed.mutableBytes );
	return generateHashValueForText( compressed.bytes, length );
}

/*
=================
The end of JKA's ParseShader: two retail shaders it fixes, known by the
hash of their (compressed) text from after their name to their close. A
text without its name (a decl's, from its brace) lacks what was between
the two, which the compressed text has as one line's end or one space:
either is taken.
=================
*/
- (void)fixRetailShader:(idLexer *)text {
	if ( !shaderTextBegin ) {
		return;
	}
	const char *end = [text scriptPointer];
	BOOL named = shaderTextBegin != [text buffer];
	uint32_t hashes[2] = { UDHashShaderText( named ? "" : "\n", shaderTextBegin, end ),
						   UDHashShaderText( named ? "" : " ", shaderTextBegin, end ) };
	for ( int h = 0; h < 2; h++ ) {
		[self fixRetailShaderWithHash:hashes[h]];
		if ( named ) {
			break;
		}
	}
}

- (void)fixRetailShaderWithHash:(uint32_t)shaderHash {

	// The basejka rocket lock wedge shader uses the incorrect blending mode.
	// It only worked because the shader state was not being set, and relied
	// on previous state to be multiplied by alpha. Since fixing RB_RotatePic,
	// the shader needs to be fixed here to render correctly.
	//
	// We match against the retail version of gfx/2d/wedge by calculating the
	// hash value of the shader text, and comparing it against a precalculated
	// value.
	if ( shaderHash == RETAIL_ROCKET_WEDGE_SHADER_HASH &&
		Q_stricmp( shader.name, "gfx/2d/wedge" ) == 0 )
	{
		stages[0].stateBits &= ~(GLS_SRCBLEND_BITS | GLS_DSTBLEND_BITS);
		stages[0].stateBits |= GLS_SRCBLEND_SRC_ALPHA | GLS_DSTBLEND_ONE_MINUS_SRC_ALPHA;
	}

	// The basejka radar arrow contains an incorrect rgbGen of identity
	// It only worked because the original code didn't check shaders at all,
	// thus setcolor worked fine but with fixing RB_RotatePic it no longer
	// functioned because rgbGen identity doesn't work with setcolor.
	//
	// We match against retail version of gfx/menus/radar/arrow_w by calculating
	// the hash value of the shader text, and comparing it against a
	// precalculated value.
	if ( shaderHash == RETAIL_ARROW_W_SHADER_HASH &&
		Q_stricmp( shader.name, "gfx/menus/radar/arrow_w" ) == 0 )
	{
		stages[0].rgbGen = CGEN_VERTEX;
		stages[0].alphaGen = AGEN_VERTEX;
	}
}

/*
===============
InitShader
===============
*/
- (void)initShader:(const char *)name lightmapIndex:(int)lightmapIndex {
	int i;

	// clear the global shader
	memset( &shader, 0, sizeof( shader ) );
	memset( &stages, 0, sizeof( stages ) );
	memset( &texMods, 0, sizeof( texMods ) );

	strncpy( shader.name, name, sizeof( shader.name ) - 1 );
	shader.lightmapIndex = lightmapIndex;

	for ( i = 0 ; i < MAX_SHADER_STAGES ; i++ ) {
		stages[i].bundle[0].texMods = texMods[i];
	}
}

/*
=========================
FinishShader

What it decides of the working shader: its sort, its stages' texture
coordinates and fog adjustment, the stages it turns off.
=========================
*/
- (void)finishShader {
	int stage;
	BOOL		hasLightmapStage;

	hasLightmapStage = NO;

	//
	// set sky stuff appropriate
	//
	if ( shader.isSky ) {
		shader.sort = SS_ENVIRONMENT;
	}

	//
	// set polygon offset
	//
	if ( shader.polygonOffset && !shader.sort ) {
		shader.sort = SS_DECAL;
	}

	//
	// set appropriate stage information
	//
	for ( stage = 0; stage < MAX_SHADER_STAGES; ) {
		shaderStage_t *pStage = &stages[stage];

		if ( !pStage->active ) {
			break;
		}

		// check for a missing texture
		if ( !pStage->bundle[0].image[0].name[0] ) {
			[self printWarning:@"Shader %s has a stage with no image\n", shader.name];
			pStage->active = NO;
			stage++;
			continue;
		}

		//
		// ditch this stage if it's detail and detail textures are disabled
		//
		if ( pStage->isDetail && !r_detailTextures->integer )
		{
			// (r_detailTextures is 1)
		}

		//
		// default texture coordinate generation
		//
		if ( pStage->bundle[0].isLightmap ) {
			if ( pStage->bundle[0].tcGen == TCGEN_BAD ) {
				pStage->bundle[0].tcGen = TCGEN_LIGHTMAP;
			}
			hasLightmapStage = YES;
		} else {
			if ( pStage->bundle[0].tcGen == TCGEN_BAD ) {
				pStage->bundle[0].tcGen = TCGEN_TEXTURE;
			}
		}

		//
		// determine sort order and fog color adjustment
		//
		if ( ( pStage->stateBits & ( GLS_SRCBLEND_BITS | GLS_DSTBLEND_BITS ) ) &&
			 ( stages[0].stateBits & ( GLS_SRCBLEND_BITS | GLS_DSTBLEND_BITS ) ) ) {
			int blendSrcBits = pStage->stateBits & GLS_SRCBLEND_BITS;
			int blendDstBits = pStage->stateBits & GLS_DSTBLEND_BITS;

			// fog color adjustment only works for blend modes that have a contribution
			// that aproaches 0 as the modulate values aproach 0 --
			// GL_ONE, GL_ONE
			// GL_ZERO, GL_ONE_MINUS_SRC_COLOR
			// GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA

			// modulate, additive
			if ( ( ( blendSrcBits == GLS_SRCBLEND_ONE ) && ( blendDstBits == GLS_DSTBLEND_ONE ) ) ||
				( ( blendSrcBits == GLS_SRCBLEND_ZERO ) && ( blendDstBits == GLS_DSTBLEND_ONE_MINUS_SRC_COLOR ) ) ) {
				pStage->adjustColorsForFog = ACFF_MODULATE_RGB;
			}
			// strict blend
			else if ( ( blendSrcBits == GLS_SRCBLEND_SRC_ALPHA ) && ( blendDstBits == GLS_DSTBLEND_ONE_MINUS_SRC_ALPHA ) )
			{
				pStage->adjustColorsForFog = ACFF_MODULATE_ALPHA;
			}
			// premultiplied alpha
			else if ( ( blendSrcBits == GLS_SRCBLEND_ONE ) && ( blendDstBits == GLS_DSTBLEND_ONE_MINUS_SRC_ALPHA ) )
			{
				pStage->adjustColorsForFog = ACFF_MODULATE_RGBA;
			} else {
				// we can't adjust this one correctly, so it won't be exactly correct in fog
			}

			// don't screw with sort order if this is a portal or environment
			if ( !shader.sort ) {
				// see through item, like a grill or grate
				if ( pStage->stateBits & GLS_DEPTHMASK_TRUE ) {
					shader.sort = SS_SEE_THROUGH;
				} else if ( isJKA && ( blendSrcBits == GLS_SRCBLEND_ONE ) && ( blendDstBits == GLS_DSTBLEND_ONE ) ) {
					// GL_ONE GL_ONE needs to come a bit later (JKA)
					shader.sort = JKA_SS_BLEND1;
				} else {
					shader.sort = SORT( SS_BLEND0 );
				}
			}
		}

		if ( isJKA ) {
			[self setGLFogColorOverride:stage];
		}

		stage++;
	}

	// there are times when you will need to manually apply a sort to
	// opaque alpha tested shaders that have later blend passes
	if ( !shader.sort ) {
		shader.sort = SS_OPAQUE;
	}

	if ( shader.lightmapIndex >= 0 && !hasLightmapStage ) {
		shader.lightmapIndex = LIGHTMAP_NONE;
	}

	//
	// compute number of passes
	//
	shader.numUnfoggedPasses = stage;

	// fogonly shaders don't have any normal passes
	if (stage == 0 && !shader.isSky)
		shader.sort = SORT( SS_FOG );
}

/// JKA's FinishShader: the hardware fog's color for a stage
/// (rww - begin hw fog).
- (void)setGLFogColorOverride:(int)stage {
	shaderStage_t *pStage = &stages[stage];

	if ((pStage->stateBits & (GLS_SRCBLEND_BITS|GLS_DSTBLEND_BITS)) == (GLS_SRCBLEND_ONE|GLS_DSTBLEND_ONE))
	{
		pStage->mGLFogColorOverride = GLFOGOVERRIDE_BLACK;
	}
	else if ((pStage->stateBits & (GLS_SRCBLEND_BITS|GLS_DSTBLEND_BITS)) == (GLS_SRCBLEND_SRC_ALPHA|GLS_DSTBLEND_ONE) &&
		pStage->alphaGen == AGEN_LIGHTING_SPECULAR && stage)
	{
		pStage->mGLFogColorOverride = GLFOGOVERRIDE_BLACK;
	}
	else if ((pStage->stateBits & (GLS_SRCBLEND_BITS|GLS_DSTBLEND_BITS)) == (GLS_SRCBLEND_ZERO|GLS_DSTBLEND_ZERO))
	{
		pStage->mGLFogColorOverride = GLFOGOVERRIDE_WHITE;
	}
	else if ((pStage->stateBits & (GLS_SRCBLEND_BITS|GLS_DSTBLEND_BITS)) == (GLS_SRCBLEND_ONE|GLS_DSTBLEND_ZERO))
	{
		pStage->mGLFogColorOverride = GLFOGOVERRIDE_WHITE;
	}
	else if ((pStage->stateBits & (GLS_SRCBLEND_BITS|GLS_DSTBLEND_BITS)) == 0 && stage)
	{	//
		pStage->mGLFogColorOverride = GLFOGOVERRIDE_WHITE;
	}
	else if ((pStage->stateBits & (GLS_SRCBLEND_BITS|GLS_DSTBLEND_BITS)) == 0 && pStage->bundle[0].isLightmap && stage < MAX_SHADER_STAGES-1 &&
		stages[stage+1].bundle[0].isLightmap)
	{	// multiple light map blending
		pStage->mGLFogColorOverride = GLFOGOVERRIDE_WHITE;
	}
	else if ((pStage->stateBits & (GLS_SRCBLEND_BITS|GLS_DSTBLEND_BITS)) == (GLS_SRCBLEND_DST_COLOR|GLS_DSTBLEND_ZERO) && pStage->bundle[0].isLightmap)
	{ //I don't know, it works. -rww
		pStage->mGLFogColorOverride = GLFOGOVERRIDE_WHITE;
	}
	else if ((pStage->stateBits & (GLS_SRCBLEND_BITS|GLS_DSTBLEND_BITS)) == (GLS_SRCBLEND_DST_COLOR|GLS_DSTBLEND_ZERO))
	{ //I don't know, it works. -rww
		pStage->mGLFogColorOverride = GLFOGOVERRIDE_BLACK;
	}
	else if ((pStage->stateBits & (GLS_SRCBLEND_BITS|GLS_DSTBLEND_BITS)) == (GLS_SRCBLEND_ONE|GLS_DSTBLEND_ONE_MINUS_SRC_COLOR))
	{ //I don't know, it works. -rww
		pStage->mGLFogColorOverride = GLFOGOVERRIDE_BLACK;
	}
	else
	{
		pStage->mGLFogColorOverride = GLFOGOVERRIDE_NONE;
	}
	//rww - end hw fog
}

/*
===============
R_FindShader

What it does with a shader the text defines: InitShader, ParseShader (a
failed one is its default), FinishShader.
===============
*/
- (void)findShader:(NSString *)text name:(NSString *)name lightmapIndex:(int)lightmapIndex {
	NSData *textData = [text dataUsingEncoding:NSUTF8StringEncoding] ?: [NSData data];
	NSMutableData *buffer = [textData mutableCopy];
	[buffer appendBytes:"" length:1];

	idLexer *src = [[idLexer alloc] initWithFileSystem:nil];
	src.diagnostics = self.diagnostics;
	[src loadMemory:buffer.bytes length:(int)textData.length name:name startLine:1 error:NULL];
	objc_setAssociatedObject(src, (__bridge const void *)src, buffer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	[src setFlags:[idDeclManager shaderLexerFlagsForGame:self.game]];
	self.mainSrc = src;

	// R_FindShader's name: COM_StripExtension'd
	char strippedName[MAX_QPATH];
	COM_StripExtension( name.UTF8String ?: "", strippedName, sizeof( strippedName ) );
	[self initShader:strippedName lightmapIndex:lightmapIndex];
	if ( isJKA ) {
		// ClearGlobalShader's
		shader.contentFlags = JKA_CONTENTS_SOLID | JKA_CONTENTS_OPAQUE;
	}

	// FindShaderInShaderText: the text after the name, when it has one
	idToken tok;
	idToken_Init( &tok );
	shaderTextBegin = [src buffer];
	if ( [src readToken:&tok error:NULL] ) {
		if ( tok.text[0] == '{' ) {
			[src unreadToken:&tok error:NULL];
		} else {
			shaderTextBegin = [src scriptPointer];
		}
	}
	self.recorder = [[UDDeclTextRecorder alloc] initWithText:textData lexer:src];

	// FIXME: set these "need" values appropriately
	shader.needsNormal = YES;
	shader.needsST1 = YES;
	shader.needsST2 = YES;
	shader.needsColor = YES;

	BOOL gaveUp = NO;
	if ( ![self parseShader:src] ) {
		// had errors, so use default shader
		shader.defaultShader = YES;
		// what the parse did not get through (a shader it read to its
		// close brace has no stages)
		if ( !self.recorder.bodyClosed ) {
			[self.recorder noteUnparsedRest];
			gaveUp = YES;
		}
	}
	[self finishShader];
	shaderTextBegin = NULL;

	// the text it went through
	self.body = [self.recorder bodyGivingUp:gaveUp];
	self.recorder = nil;
}

/*
===============
R_FindShader

What it does with a name no shader text defines: the image of that name,
shaded as lightmapIndex says; the default shader when there is none.
===============
*/
- (void)findImageShader:(NSString *)name lightmapIndex:(int)lightmapIndex mipRawImage:(BOOL)mipRawImage {
	char strippedName[MAX_QPATH];
	image_t image;

	if ( name.length == 0 ) {
		// tr.defaultShader
		[self initShader:"<default>" lightmapIndex:LIGHTMAP_NONE];
		shader.defaultShader = YES;
		[self finishShader];
		return;
	}

	COM_StripExtension( name.UTF8String ?: "", strippedName, sizeof( strippedName ) );
	[self initShader:strippedName lightmapIndex:lightmapIndex];

	// FIXME: set these "need" values appropriately
	shader.needsNormal = YES;
	shader.needsST1 = YES;
	shader.needsST2 = YES;
	shader.needsColor = YES;

	//
	// if not defined in the in-memory shader descriptions,
	// look for a single supported image file
	//
	{
		imgFlags_t flags;

		flags = IMGFLAG_NONE;

		if (mipRawImage)
		{
			flags |= IMGFLAG_MIPMAP | IMGFLAG_PICMIP;
		}
		else
		{
			flags |= IMGFLAG_CLAMPTOEDGE;
		}

		if ( ![self findImageFile:name.UTF8String type:IMGTYPE_COLORALPHA flags:flags image:&image] ) {
			// ri.Printf( PRINT_DEVELOPER, "Couldn't find image file for shader %s\n", name );
			shader.defaultShader = YES;
			[self finishShader];
			return;
		}
	}

	//
	// create the default shading commands
	//
	if ( shader.lightmapIndex == LIGHTMAP_NONE ) {
		// dynamic colors at vertexes
		stages[0].bundle[0].image[0] = image;
		stages[0].active = YES;
		stages[0].rgbGen = CGEN_LIGHTING_DIFFUSE;
		stages[0].stateBits = GLS_DEFAULT;
	} else if ( shader.lightmapIndex == LIGHTMAP_BY_VERTEX ) {
		// explicit colors at vertexes
		stages[0].bundle[0].image[0] = image;
		stages[0].active = YES;
		stages[0].rgbGen = CGEN_EXACT_VERTEX;
		stages[0].alphaGen = AGEN_SKIP;
		stages[0].stateBits = GLS_DEFAULT;
	} else {
		// LIGHTMAP_2D: GUI elements (a map's lightmaps are not here)
		stages[0].bundle[0].image[0] = image;
		stages[0].active = YES;
		stages[0].rgbGen = CGEN_VERTEX;
		stages[0].alphaGen = AGEN_VERTEX;
		stages[0].stateBits = GLS_DEPTHTEST_DISABLE |
			  GLS_SRCBLEND_SRC_ALPHA |
			  GLS_DSTBLEND_ONE_MINUS_SRC_ALPHA;
	}
	// the stage made, as a parse would have
	numParsedStages = 1;

	[self finishShader];
}

#pragma mark - What the game knows

+ (NSArray<NSString *> *)surfaceParmNamesForGame:(UDGameType)game {
	NSMutableArray<NSString *> *names = [NSMutableArray array];
	if ( game == UDGameTypeJediAcademy ) {
		for ( size_t i = 0; i < sizeof( jkaInfoParms ) / sizeof( jkaInfoParms[0] ); i++ ) [names addObject:@(jkaInfoParms[i].name)];
	} else if ( game == UDGameTypeRTCW ) {
		for ( size_t i = 0; i < sizeof( rtcwInfoParms ) / sizeof( rtcwInfoParms[0] ); i++ ) [names addObject:@(rtcwInfoParms[i].name)];
	} else {
		for ( size_t i = 0; i < sizeof( ioq3InfoParms ) / sizeof( ioq3InfoParms[0] ); i++ ) [names addObject:@(ioq3InfoParms[i].name)];
	}
	return names;
}

@end
