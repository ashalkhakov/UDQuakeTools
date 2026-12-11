// Generated from Sources/Libraries/UDRenderer/Data/renderer.json by
// Scripts/gen-renderer-tables.py: Jedi Academy's shader words and numbers.
// Do not edit; regenerate.

// Jedi Academy's sorts (UDShaderSortJKA's numbers).
#define JKA_SS_BAD 0
#define JKA_SS_PORTAL 1
#define JKA_SS_ENVIRONMENT 2
#define JKA_SS_OPAQUE 3
#define JKA_SS_DECAL 4
#define JKA_SS_SEE_THROUGH 5
#define JKA_SS_BANNER 6
#define JKA_SS_INSIDE 7
#define JKA_SS_MID_INSIDE 8
#define JKA_SS_MIDDLE 9
#define JKA_SS_MID_OUTSIDE 10
#define JKA_SS_OUTSIDE 11
#define JKA_SS_FOG 12
#define JKA_SS_UNDERWATER 13
#define JKA_SS_BLEND0 14
#define JKA_SS_BLEND1 15
#define JKA_SS_BLEND2 16
#define JKA_SS_BLEND3 17
#define JKA_SS_BLEND6 18
#define JKA_SS_STENCIL_SHADOW 19
#define JKA_SS_ALMOST_NEAREST 20
#define JKA_SS_NEAREST 21

/// sort KEYWORD: the words Jedi Academy knows, and their numbers.
static const struct { const char *keyword; int sort; } jkaSortKeywords[] = {
    { "portal", 1 },
    { "sky", 2 },
    { "opaque", 3 },
    { "decal", 4 },
    { "seeThrough", 5 },
    { "banner", 6 },
    { "inside", 7 },
    { "mid_inside", 8 },
    { "middle", 9 },
    { "mid_outside", 10 },
    { "outside", 11 },
    { "underwater", 13 },
    { "additive", 15 },
    { "nearest", 21 },
};

// Jedi Academy's content bits.
#define JKA_CONTENTS_SOLID 0x00000001u
#define JKA_CONTENTS_LAVA 0x00000002u
#define JKA_CONTENTS_WATER 0x00000004u
#define JKA_CONTENTS_FOG 0x00000008u
#define JKA_CONTENTS_PLAYERCLIP 0x00000010u
#define JKA_CONTENTS_MONSTERCLIP 0x00000020u
#define JKA_CONTENTS_BOTCLIP 0x00000040u
#define JKA_CONTENTS_SHOTCLIP 0x00000080u
#define JKA_CONTENTS_TRIGGER 0x00000400u
#define JKA_CONTENTS_NODROP 0x00000800u
#define JKA_CONTENTS_TERRAIN 0x00001000u
#define JKA_CONTENTS_LADDER 0x00002000u
#define JKA_CONTENTS_ABSEIL 0x00004000u
#define JKA_CONTENTS_OPAQUE 0x00008000u
#define JKA_CONTENTS_OUTSIDE 0x00010000u
#define JKA_CONTENTS_SLIME 0x00020000u
#define JKA_CONTENTS_DETAIL 0x08000000u
#define JKA_CONTENTS_INSIDE 0x10000000u
#define JKA_CONTENTS_TRANSLUCENT 0x80000000u
/// A text shader's first contents.
#define JKA_CONTENTS_INITIAL ( JKA_CONTENTS_SOLID | JKA_CONTENTS_OPAQUE )

// Jedi Academy's surface bits; the low ones hold the material.
#define JKA_SURF_SKY 0x00002000u
#define JKA_SURF_SLICK 0x00004000u
#define JKA_SURF_METALSTEPS 0x00008000u
#define JKA_SURF_FORCEFIELD 0x00010000u
#define JKA_SURF_NODAMAGE 0x00040000u
#define JKA_SURF_NOIMPACT 0x00080000u
#define JKA_SURF_NOMARKS 0x00100000u
#define JKA_SURF_NODRAW 0x00200000u
#define JKA_SURF_NOSTEPS 0x00400000u
#define JKA_SURF_NODLIGHT 0x00800000u
#define JKA_SURF_NOMISCENTS 0x01000000u
#define JKA_SURF_FORCESIGHT 0x02000000u
#define JKA_MATERIAL_MASK 31

/// surfaceparm NAME: the flags and contents it adds, the contents it clears.
typedef struct {
    const char *name;
    int surfaceFlags, contents, clears;
} UDJKAInfoParm;

static const UDJKAInfoParm jkaInfoParms[] = {
    { "nonsolid", 0, 0, (int)( JKA_CONTENTS_SOLID ) },
    { "nonopaque", 0, 0, (int)( JKA_CONTENTS_OPAQUE ) },
    { "lava", 0, (int)( JKA_CONTENTS_LAVA ), (int)( JKA_CONTENTS_SOLID ) },
    { "slime", 0, (int)( JKA_CONTENTS_SLIME ), (int)( JKA_CONTENTS_SOLID ) },
    { "water", 0, (int)( JKA_CONTENTS_WATER ), (int)( JKA_CONTENTS_SOLID ) },
    { "fog", 0, (int)( JKA_CONTENTS_FOG ), (int)( JKA_CONTENTS_SOLID ) },
    { "shotclip", 0, (int)( JKA_CONTENTS_SHOTCLIP ), (int)( JKA_CONTENTS_SOLID ) },
    { "playerclip", 0, (int)( JKA_CONTENTS_PLAYERCLIP ), (int)( JKA_CONTENTS_SOLID | JKA_CONTENTS_OPAQUE ) },
    { "monsterclip", 0, (int)( JKA_CONTENTS_MONSTERCLIP ), (int)( JKA_CONTENTS_SOLID | JKA_CONTENTS_OPAQUE ) },
    { "botclip", 0, (int)( JKA_CONTENTS_BOTCLIP ), (int)( JKA_CONTENTS_SOLID | JKA_CONTENTS_OPAQUE ) },
    { "trigger", 0, (int)( JKA_CONTENTS_TRIGGER ), (int)( JKA_CONTENTS_SOLID | JKA_CONTENTS_OPAQUE ) },
    { "nodrop", 0, (int)( JKA_CONTENTS_NODROP ), (int)( JKA_CONTENTS_SOLID | JKA_CONTENTS_OPAQUE ) },
    { "terrain", 0, (int)( JKA_CONTENTS_TERRAIN ), (int)( JKA_CONTENTS_SOLID | JKA_CONTENTS_OPAQUE ) },
    { "ladder", 0, (int)( JKA_CONTENTS_LADDER ), (int)( JKA_CONTENTS_SOLID | JKA_CONTENTS_OPAQUE ) },
    { "abseil", 0, (int)( JKA_CONTENTS_ABSEIL ), (int)( JKA_CONTENTS_SOLID | JKA_CONTENTS_OPAQUE ) },
    { "outside", 0, (int)( JKA_CONTENTS_OUTSIDE ), (int)( JKA_CONTENTS_SOLID | JKA_CONTENTS_OPAQUE ) },
    { "inside", 0, (int)( JKA_CONTENTS_INSIDE ), (int)( JKA_CONTENTS_SOLID | JKA_CONTENTS_OPAQUE ) },
    { "detail", 0, (int)( JKA_CONTENTS_DETAIL ), 0 },
    { "trans", 0, (int)( JKA_CONTENTS_TRANSLUCENT ), 0 },
    { "sky", (int)( JKA_SURF_SKY ), 0, 0 },
    { "slick", (int)( JKA_SURF_SLICK ), 0, 0 },
    { "nodamage", (int)( JKA_SURF_NODAMAGE ), 0, 0 },
    { "noimpact", (int)( JKA_SURF_NOIMPACT ), 0, 0 },
    { "nomarks", (int)( JKA_SURF_NOMARKS ), 0, 0 },
    { "nodraw", (int)( JKA_SURF_NODRAW ), 0, 0 },
    { "nosteps", (int)( JKA_SURF_NOSTEPS ), 0, 0 },
    { "nodlight", (int)( JKA_SURF_NODLIGHT ), 0, 0 },
    { "metalsteps", (int)( JKA_SURF_METALSTEPS ), 0, 0 },
    { "nomiscents", (int)( JKA_SURF_NOMISCENTS ), 0, 0 },
    { "forcefield", (int)( JKA_SURF_FORCEFIELD ), 0, 0 },
    { "forcesight", (int)( JKA_SURF_FORCESIGHT ), 0, 0 },
};

/// material NAME: the index is the number.
static const char *const jkaMaterials[] = {
    "none", "solidwood", "hollowwood", "solidmetal", "hollowmetal", "shortgrass", "longgrass", "dirt",
    "sand", "gravel", "glass", "concrete", "marble", "water", "snow", "ice",
    "flesh", "mud", "bpglass", "dryleaves", "greenleaves", "fabric", "canvas", "rock",
    "rubber", "plastic", "tiles", "carpet", "plaster", "shatterglass", "armor", "computer",
};

// Surface sprites' types and facings (UDShaderSurfaceSprite's numbers).
#define SURFSPRITE_NONE 0
#define SURFSPRITE_VERTICAL 1
#define SURFSPRITE_ORIENTED 2
#define SURFSPRITE_EFFECT 3
#define SURFSPRITE_WEATHERFX 4
#define SURFSPRITE_FLATTENED 5
#define SURFSPRITE_FACING_NORMAL 0
#define SURFSPRITE_FACING_UP 1
#define SURFSPRITE_FACING_DOWN 2
#define SURFSPRITE_FACING_ANY 3

/// surfaceSprites TYPE: the words and their types.
static const struct { const char *keyword; int type; } jkaSpriteTypes[] = {
    { "vertical", 1 },
    { "oriented", 2 },
    { "effect", 3 },
    { "flattened", 5 },
};

#define JKA_SPRITE_MIN_FADE_DIST 32.0f
#define JKA_SPRITE_FADE_MAX_FACTOR 1.33f
#define JKA_SPRITE_DEFAULT_FADE_SCALE 0.0f
#define JKA_SPRITE_DEFAULT_WIND 0.0f
#define JKA_SPRITE_DEFAULT_WIND_IDLE 0.0f
#define JKA_SPRITE_DEFAULT_VERT_SKEW 0.0f
#define JKA_SPRITE_DEFAULT_FX_DURATION 1000.0f
#define JKA_SPRITE_DEFAULT_FX_ALPHA_START 1.0f
#define JKA_SPRITE_DEFAULT_FX_ALPHA_END 0.0f
#define JKA_SPRITE_DEFAULT_VARIANCE_0 0.0f
#define JKA_SPRITE_DEFAULT_VARIANCE_1 0.0f
#define JKA_SPRITE_DEFAULT_FX_GROW_0 0.0f
#define JKA_SPRITE_DEFAULT_FX_GROW_1 0.0f
#define JKA_SPRITE_DEFAULT_FACING SURFSPRITE_FACING_NORMAL

/// The ss options, in the data's order (UDJKASpriteOption's).
typedef enum {
    UDJKASpriteOptionFademax,
    UDJKASpriteOptionFadescale,
    UDJKASpriteOptionVariance,
    UDJKASpriteOptionHangdown,
    UDJKASpriteOptionAnyangle,
    UDJKASpriteOptionFaceup,
    UDJKASpriteOptionWind,
    UDJKASpriteOptionWindidle,
    UDJKASpriteOptionVertskew,
    UDJKASpriteOptionFXDuration,
    UDJKASpriteOptionFXGrow,
    UDJKASpriteOptionFXAlphaRange,
    UDJKASpriteOptionFXWeather,
    UDJKASpriteOptionCount
} UDJKASpriteOption;
static const char *const jkaSpriteOptions[] = {
    "ssFademax",
    "ssFadescale",
    "ssVariance",
    "ssHangdown",
    "ssAnyangle",
    "ssFaceup",
    "ssWind",
    "ssWindidle",
    "ssVertskew",
    "ssFXDuration",
    "ssFXGrow",
    "ssFXAlphaRange",
    "ssFXWeather",
};

// A stage's hardware-fog colour.
#define GLFOGOVERRIDE_NONE 0
#define GLFOGOVERRIDE_BLACK 1
#define GLFOGOVERRIDE_WHITE 2

// How Jedi Academy finds an image.
static const char *const jkaImageLoaderExts[] = { "jpg", "png", "tga" };
static const char *const jkaBuiltinImages[] = { "*dlight", "*fog", "*default", "*white", "*screen", "*identitylight" };
#define JKA_SCRATCH_PREFIX "*scratch"
#define JKA_SCRATCH_COUNT 16
#define JKA_MAX_IMAGE_ANIMATIONS 32
#define JKA_VIDEO_FOLDER "video/"
#define JKA_VIDEO_EXTENSION ".roq"
static const char *const jkaSkySuffixes[6] = { "rt", "lf", "bk", "ft", "up", "dn" };

// The two retail shaders the game corrects, and its text hash.
#define JKA_HASH_OFFSET 119
#define JKA_HASH_SHIFT1 10
#define JKA_HASH_SHIFT2 20
#define JKA_FIX_WEDGE_NAME "gfx/2d/wedge"
#define JKA_FIX_WEDGE_HASH 1217042u
#define JKA_FIX_ARROW_NAME "gfx/menus/radar/arrow_w"
#define JKA_FIX_ARROW_HASH 1650186u

