/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectSystem.h — Jedi Academy's effects played frame by frame
 * (docs/specs/jka/effects.md, section e): an effect's primitives scheduled,
 * made at their time, moved, coloured and sized over their lives, and handed
 * to a scene as the value types below, which a renderer draws. Its random
 * numbers are its own sequence, from a seed: a frame played again is the
 * same frame.
 *
 * Either game's reading of an effect plays here; where the games' play
 * differs (collisions, a few flags), the template's dialect decides.
 */

#import <Foundation/Foundation.h>

@class UDEffectTemplate, UDEffectDialect, UDShaderParser;

NS_ASSUME_NONNULL_BEGIN

// ---------------------------------------------------------------------------
// MARK: - What a scene is given
// ---------------------------------------------------------------------------

/// A corner of a polygon (a decal's fragment): in world units, its texture
/// coordinate, its colour as bytes.
typedef struct {
    float position[3];
    float texCoord[2];      ///< s, t: 0…1 across the decal
    uint8_t rgba[4];        ///< red, green, blue, alpha (0…255)
} UDEffectVertex;

/// What a drawn primitive is drawn as.
typedef NS_ENUM(NSInteger, UDEffectEntityKind) {
    /// A square facing the viewer: centre origin, half-width radius,
    /// turned by rotation degrees about the view direction (a particle; a
    /// flash's sprite).
    UDEffectEntitySprite = 0,
    /// A square lying across axis[0]: centre origin, half-width radius,
    /// its sides along axis[1] and axis[2], turned by rotation degrees
    /// about axis[0] (an oriented particle).
    UDEffectEntityOrientedQuad,
    /// A flat strip from origin to end, radius wide, facing the viewer;
    /// texCoord is how often its texture repeats along and across it (a
    /// line; a tail).
    UDEffectEntityLine,
    /// A tube or cone along axis[0] from origin to end: radius (size) at
    /// end, radius2 (size2) at origin (a cylinder).
    UDEffectEntityCylinder,
    /// A jagged bolt from origin to end, radius wide: see the bolt fields
    /// (an electricity).
    UDEffectEntityElectricity,
    /// A model (named alongside it, addRefEntity:model:) at origin, turned
    /// to axis (forward, left, up; each scaled by radius when scaled is
    /// set) (an emitter's model).
    UDEffectEntityModel,
};

/// One primitive drawn in a frame. Fields a kind does not use are 0.
typedef struct {
    UDEffectEntityKind kind;
    float origin[3];
    /// The other end: a line's, a tail's, a bolt's, a cylinder's far end.
    float end[3];
    /// Sprites: unused. Oriented quads: axis[0] the normal, axis[1] and
    /// axis[2] its sides. Cylinders: axis[0] its direction. Models:
    /// forward, left, up.
    float axis[3][3];
    /// A sprite's or quad's half-width, a line's or bolt's width, a
    /// cylinder's radius at its end, a model's scale.
    float radius;
    /// A cylinder's radius at its origin.
    float radius2;
    /// Degrees a sprite or quad is turned by.
    float rotation;
    /// Its colour: with alpha 0 the shader's own blending (the colour is
    /// already darkened by its opacity); otherwise the opacity (useAlpha).
    uint8_t rgba[4];
    /// What a line's texture repeats by along and across it.
    float texCoord[2];
    /// The shader's start time in seconds (setShaderTime; 0 otherwise).
    float shaderTime;
    /// Drawn over what is near it (depthHack).
    BOOL depthHack;
    /// Whether a model's axes are scaled by radius (useModel).
    BOOL scaled;
    /// A bolt's: its shape's seed, how jagged it is, its life and end in
    /// milliseconds, and whether it forks, tapers and grows from origin.
    int boltSeed;
    float boltChaos;
    int boltLife;
    int boltEndTime;
    BOOL boltBranches, boltTapers, boltGrows;
    /// The shader it is drawn with (nil: none found).
    __unsafe_unretained UDShaderParser *_Nullable shader;
} UDEffectEntity;

/// The viewer: what culls primitives and what flashes face.
typedef struct {
    int width, height;          ///< the screen, in pixels (640 × 480)
    float fovX, fovY;           ///< the field of view, in degrees
    float origin[3];            ///< where the viewer is
    float axis[3][3];           ///< forward, left, up
    int time;                   ///< milliseconds
} UDEffectView;

// ---------------------------------------------------------------------------
// MARK: - What the system asks of others
// ---------------------------------------------------------------------------

/// What effects are made of: the shaders and the other effects they name.
@protocol UDEffectMedia <NSObject>
/// The shader of @a name; nil when there is none.
- (nullable UDShaderParser *)shaderNamed:(NSString *)name;
/// The effect file at @a path ("effects/env/fire.efx") read as @a dialect
/// reads it; nil when the game does not find it.
- (nullable UDEffectTemplate *)effectAtPath:(NSString *)path dialect:(UDEffectDialect *)dialect;
@end

/// Where effects are drawn and heard.
@protocol UDEffectScene <NSObject>
/// A primitive drawn this frame (@a model: a model entity's model's name).
- (void)addRefEntity:(const UDEffectEntity *)entity model:(nullable NSString *)model;
/// A polygon (a decal's fragment) of @a count corners, a fan from the first.
- (void)addPoly:(nullable UDShaderParser *)shader verts:(const UDEffectVertex *)verts count:(int)count;
/// A dynamic light this frame.
- (void)addLightAt:(const float *)origin radius:(float)radius red:(float)red green:(float)green blue:(float)blue;
/// A picture over the view, in the 640 × 480 screen, tinted @a color
/// (red, green, blue, alpha; 0…1).
- (void)add2DPictureX:(float)x y:(float)y w:(float)w h:(float)h color:(const float *)color
                shader:(nullable UDShaderParser *)shader;
/// @a sound played at @a origin (volume and radius −1: the sound's own).
- (void)playSound:(NSString *)sound at:(const float *)origin volume:(int)volume radius:(int)radius;
/// The view shaken by @a intensity within @a radius for @a time milliseconds.
- (void)shakeCameraAt:(const float *)origin intensity:(float)intensity radius:(int)radius time:(int)time;
@end

/// The world effects play in: what they collide with and decals go on.
@protocol UDEffectWorld <NSObject>
/// A trace from @a start to @a end of a box of @a mins and @a maxs (or a
/// point): the fraction of the way it goes, where it stops, the normal of
/// what it hit, whether it started or stayed in something solid.
- (void)traceFrom:(const float *)start to:(const float *)end mins:(nullable const float *)mins maxs:(nullable const float *)maxs
         fraction:(float *)fraction endpos:(float *)endpos normal:(float *)normal
       startsolid:(BOOL *)startsolid allsolid:(BOOL *)allsolid;
/// Whether @a point is in something solid.
- (BOOL)isSolidAt:(const float *)point;
/// A decal projected along @a dir onto the world at @a origin, turned by
/// @a orientation degrees, of half-width @a radius (@a temporary: for one
/// frame).
- (void)addDecal:(nullable UDShaderParser *)shader origin:(const float *)origin dir:(const float *)dir
     orientation:(float)orientation red:(float)red green:(float)green blue:(float)blue alpha:(float)alpha
       alphaFade:(BOOL)alphaFade radius:(float)radius temporary:(BOOL)temporary;
@end

// ---------------------------------------------------------------------------
// MARK: - The system
// ---------------------------------------------------------------------------

@interface UDEffectSystem : NSObject

/// The system of @a dialect's game (its effects' paths), its media
/// @a media's (kept weakly).
- (instancetype)initWithDialect:(UDEffectDialect *)dialect media:(nullable id<UDEffectMedia>)media;

@property (nonatomic, readonly) UDEffectDialect *dialect;
@property (nonatomic, weak, nullable) id<UDEffectMedia> media;
/// What the effects collide with and decals go on (nil: nothing).
@property (nonatomic, weak, nullable) id<UDEffectWorld> world;
/// Where they are drawn and heard (nil: nowhere: a frame played again to
/// catch up, its sounds not heard twice). An effect played with no delay
/// is made, and heard, as it is played.
@property (nonatomic, weak, nullable) id<UDEffectScene> scene;

/// The viewer: what culls and what flashes face (640 × 480, at
/// (128, 0, 0) looking down −X at first).
@property (nonatomic) UDEffectView refdef;
/// Closer than its square root to the viewer, a sprite is not drawn (16).
@property (nonatomic) float nearCull;
/// What counts are scaled by, at most 1 (1).
@property (nonatomic) float countScale;

/// Nothing playing or scheduled, no pictures or messages, the time 0, the
/// random numbers from @a seed.
- (void)resetWithSeed:(unsigned int)seed;

/// The frame at @a msec (no time passes when it is not after the last).
- (void)adjustTime:(int)msec;
@property (nonatomic, readonly) int time;

/// @a fx played at @a origin facing @a forward.
- (void)playEffect:(nullable UDEffectTemplate *)fx origin:(const float *)origin forward:(const float *)forward;
/// @a fx played at @a origin with @a axis (forward, right, up).
- (void)playEffect:(nullable UDEffectTemplate *)fx origin:(const float *)origin axis:(const float (*_Nonnull)[3])axis;

/// A frame: what is due made, every primitive alive updated and drawn
/// into the scene, then the frame's pictures.
- (void)addScheduledEffects;

/// How many primitives are alive.
@property (nonatomic, readonly) NSUInteger activeCount;
/// How many primitives are scheduled and not made yet.
@property (nonatomic, readonly) NSUInteger scheduledCount;
/// What the system said, the oldest first (the last 200).
@property (nonatomic, readonly) NSArray<NSString *> *messages;

/// The effect file at @a name's path, asked of the media once.
- (nullable UDEffectTemplate *)effectNamed:(NSString *)name;
/// The shader @a name, asked of the media once.
- (nullable UDShaderParser *)shaderNamed:(NSString *)name;

@end

NS_ASSUME_NONNULL_END
