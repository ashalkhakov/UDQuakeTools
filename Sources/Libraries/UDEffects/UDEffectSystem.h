/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectSystem.h — Jedi Academy's multiplayer effects system, playing
 * effects (OpenJK's codemp/client: CFxScheduler's PlayEffect,
 * AddScheduledEffects and CreateEffect, FxUtil.cpp's effect list and
 * FX_Add*, SFxHelper's time): an effect's primitives scheduled, made at
 * their time, updated and drawn frame by frame into a scene, as the
 * client does at each cgame frame. Its random numbers are its own
 * sequence, from a seed: a frame played again is the same frame.
 *
 * Single player's system (code/cgame) is its own and differs in places:
 * an effect read as single player reads it (its template) is played here,
 * its particles colliding as single player's do (CParticle::UpdateOrigin).
 */

#import <Foundation/Foundation.h>
#import "UDShaderRenderer.h"

@class UDEffectTemplate, UDEffectDialect, UDShaderParser, UDFxEffect;

NS_ASSUME_NONNULL_BEGIN

/// FX_MAX_TRACE_DIST
#define UDFxMaxTraceDistance 16384

/// trace_t, as far as the effects read it.
typedef struct {
    BOOL allsolid, startsolid;
    float fraction;
    float endpos[3];
    float normal[3];        // plane.normal
} UDFxTrace;

/// What effects are made of: the shaders and the other effects they name
/// (RE_RegisterShader, CFxScheduler::RegisterEffect).
@protocol UDEffectMedia <NSObject>
/// The shader of @a name, as R_FindShader( name, lightmapsNone, ... ) makes
/// it; nil for tr.defaultShader.
- (nullable UDShaderParser *)shaderNamed:(NSString *)name;
/// The effect file at @a path ("effects/env/fire.efx") read as @a dialect
/// reads it; nil when the game does not find it.
- (nullable UDEffectTemplate *)effectAtPath:(NSString *)path dialect:(UDEffectDialect *)dialect;
@end

/// Where effects are drawn and heard: the renderer's scene and the rest
/// of what SFxHelper calls.
@protocol UDEffectScene <NSObject>
/// AddFxToScene: an entity (a sprite, a line, ...; RT_MODEL for an
/// emitter's model, named by @a model).
- (void)addRefEntity:(const UDRefEntity *)entity model:(nullable NSString *)model;
/// AddPolyToScene
- (void)addPoly:(nullable UDShaderParser *)shader verts:(const UDPolyVert *)verts count:(int)count;
/// AddLightToScene: a dynamic light.
- (void)addLightAt:(const float *)origin radius:(float)radius red:(float)red green:(float)green blue:(float)blue;
/// Draw2DEffects: a picture over the view, in the 640 × 480 screen, its
/// vertex colour @a color (RGBA; R_SetColor's).
- (void)add2DPictureX:(float)x y:(float)y w:(float)w h:(float)h color:(const float *)color
                shader:(nullable UDShaderParser *)shader;
/// PlaySound: @a sound played at @a origin.
- (void)playSound:(NSString *)sound at:(const float *)origin volume:(int)volume radius:(int)radius;
/// CameraShake: the view shaken by @a intensity within @a radius for
/// @a time milliseconds.
- (void)shakeCameraAt:(const float *)origin intensity:(float)intensity radius:(int)radius time:(int)time;
@end

/// The world effects play in, what the effects system traces against and
/// the renderer projects decals onto.
@protocol UDEffectWorld <NSObject>
/// CM_BoxTrace from @a start to @a end, a box of @a mins and @a maxs (or a
/// point): the fraction of the way it goes, where it stops, the plane's
/// normal.
- (void)traceFrom:(const float *)start to:(const float *)end mins:(nullable const float *)mins maxs:(nullable const float *)maxs
         fraction:(float *)fraction endpos:(float *)endpos normal:(float *)normal
       startsolid:(BOOL *)startsolid allsolid:(BOOL *)allsolid;
/// CG_PointContents: whether @a point is in the world's solid.
- (BOOL)isSolidAt:(const float *)point;
/// RE_AddDecalToScene: a decal projected onto the world.
- (void)addDecal:(nullable UDShaderParser *)shader origin:(const float *)origin dir:(const float *)dir
     orientation:(float)orientation red:(float)red green:(float)green blue:(float)blue alpha:(float)alpha
       alphaFade:(BOOL)alphaFade radius:(float)radius temporary:(BOOL)temporary;
@end

@interface UDEffectSystem : NSObject

/// The system of @a dialect's game (its effects' paths), its media
/// @a media's (kept weakly).
- (instancetype)initWithDialect:(UDEffectDialect *)dialect media:(nullable id<UDEffectMedia>)media;

@property (nonatomic, readonly) UDEffectDialect *dialect;
@property (nonatomic, weak, nullable) id<UDEffectMedia> media;
/// What the effects trace against and decals go on (nil: nothing).
@property (nonatomic, weak, nullable) id<UDEffectWorld> world;
/// Where they are drawn and heard (nil: nowhere: a frame played again to
/// catch up, its sounds not heard twice). An effect played with no delay
/// is made, and heard, as it is played.
@property (nonatomic, weak, nullable) id<UDEffectScene> scene;

/// The view (theFxHelper.refdef): what culls and what flashes face.
@property (nonatomic) UDRefDef refdef;
/// fx_nearCull (16 at first): closer than its square, a particle is not drawn.
@property (nonatomic) float nearCull;
/// fx_countScale (1 at first).
@property (nonatomic) float countScale;

/// FX_Stop and SFxHelper::ReInit: no effect playing, nothing scheduled,
/// the time 0, the random numbers from @a seed.
- (void)resetWithSeed:(unsigned int)seed;

/// SFxHelper::AdjustTime: the frame at @a msec (no time passes when it is
/// not after the last).
- (void)adjustTime:(int)msec;
@property (nonatomic, readonly) int time;

/// PlayEffect( id, origin, fwd ): @a fx played at @a origin, its axis
/// MakeNormalVectors' of @a forward.
- (void)playEffect:(nullable UDEffectTemplate *)fx origin:(const float *)origin forward:(const float *)forward;
/// PlayEffect( id, origin, axis )
- (void)playEffect:(nullable UDEffectTemplate *)fx origin:(const float *)origin axis:(const float (*_Nonnull)[3])axis;

/// AddScheduledEffects and FX_Add: what is due made, every effect updated
/// and drawn into the scene, then Draw2DEffects.
- (void)addScheduledEffects;

/// activeFx: how many effects are alive.
@property (nonatomic, readonly) NSUInteger activeCount;
/// How many primitives are scheduled and not made yet.
@property (nonatomic, readonly) NSUInteger scheduledCount;
/// What the system printed (theFxHelper.Print), the oldest first.
@property (nonatomic, readonly) NSArray<NSString *> *messages;

/// The effect file at @a name's path, as the game registers it (once).
- (nullable UDEffectTemplate *)effectNamed:(NSString *)name;
/// The shader @a name, registered once.
- (nullable UDShaderParser *)shaderNamed:(NSString *)name;

// For its primitives (UDEffectPrimitives.h): what SFxHelper and
// CFxScheduler do for them.
- (void)addFxToScene:(UDFxEffect *)effect;
- (void)addLightAt:(const float *)origin radius:(float)radius red:(float)red green:(float)green blue:(float)blue;
- (void)add2DEffectX:(float)x y:(float)y w:(float)w h:(float)h color:(const float *)color shader:(nullable UDShaderParser *)shader;
- (void)trace:(UDFxTrace *)trace start:(const float *)start mins:(nullable const float *)mins maxs:(nullable const float *)maxs end:(const float *)end;
- (BOOL)isSolidAt:(const float *)point;

@end

NS_ASSUME_NONNULL_END
