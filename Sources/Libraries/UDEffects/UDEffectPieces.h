/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectPieces.h — not public: the primitives an effect system has
 * alive (docs/specs/jka/effects.md, section e), and what the system does
 * for them. A piece is made from a primitive's template where and when an
 * effect plays it, lives its life frame by frame, and draws itself into the
 * system's scene.
 */

#import <Foundation/Foundation.h>
#import "UDEffectSystem.h"
#import "UDEffectTemplate.h"
#import "UDEffectMath.h"

NS_ASSUME_NONNULL_BEGIN

/// What a piece asks of the system playing it.
@interface UDEffectSystem (UDEffectPieces)
/// Milliseconds since the last frame (0: paused).
@property (nonatomic, readonly) int frameTime;
/// The next random number of the system's sequence: rand(a, b), irand(a, b).
- (float)randomFrom:(float)a to:(float)b;
- (int)randomIntegerFrom:(int)a to:(int)b;
/// A range's min when it is a single value, else a random number in it.
- (float)pick:(UDFxRange)range;
/// One of @a names at random; nil (and no random number) for none.
- (nullable NSString *)pickName:(NSArray<NSString *> *)names;
/// A point trace through the world (all the way without one).
- (void)traceFrom:(UDFxVec)start to:(UDFxVec)end mins:(nullable const float *)mins maxs:(nullable const float *)maxs
         fraction:(float *)fraction endpos:(UDFxVec *)endpos normal:(UDFxVec *)normal
       startsolid:(BOOL *)startsolid allsolid:(BOOL *)allsolid;
- (BOOL)worldIsSolidAt:(UDFxVec)point;
/// The effect named @a name played at @a origin (nil name: nothing).
- (void)playEffectNamed:(nullable NSString *)name origin:(UDFxVec)origin forward:(UDFxVec)forward;
- (void)playEffectNamed:(nullable NSString *)name origin:(UDFxVec)origin axes:(const UDFxVec *)axes;
/// Into the scene, if there is one.
- (void)drawEntity:(const UDEffectEntity *)entity model:(nullable NSString *)model;
- (void)drawLightAt:(UDFxVec)origin radius:(float)radius red:(float)red green:(float)green blue:(float)blue;
/// A picture of this frame, scaled and centred on @a x, @a y (at most 64 a frame).
- (void)addPictureX:(float)x y:(float)y w:(float)w h:(float)h color:(const float *)color shader:(nullable UDShaderParser *)shader;
@end

/// A primitive alive.
@interface UDEffectPiece : NSObject

/// @a primitive made by @a system at @a origin with @a axes (forward,
/// right, up), @a late milliseconds after it was due, as @a multiplayer's
/// game or single player's plays it. Nil when it is done as it is made (a
/// sound, a decal, a runner, a shake) or not made (paused, a flash with no
/// shader).
+ (nullable UDEffectPiece *)pieceOfPrimitive:(UDPrimitiveTemplate *)primitive system:(UDEffectSystem *)system
                                      origin:(UDFxVec)origin axes:(const UDFxVec *)axes late:(int)late
                                 multiplayer:(BOOL)multiplayer;

/// When its life is over (milliseconds).
@property (nonatomic, readonly) int endTime;
/// A frame of its life: moved, drawn. NO when it dies.
- (BOOL)update;
/// Its death: its death effect, if it plays one. @a lifeOver: it died of
/// age (its impactKills put aside).
- (void)dieOfAge:(BOOL)lifeOver;

@end

NS_ASSUME_NONNULL_END
