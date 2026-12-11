/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectTemplate.h — an effect file as one of Jedi Academy's two games
 * reads it (docs/specs/jka/effects.md, section d): its primitives'
 * templates, each with the values the game takes from it (ranges, flags,
 * the media's names), and the problems of the reading, where they are in
 * the text.
 *
 * UDEffectFile reads a file as both games read it.
 */

#import <Foundation/Foundation.h>
#import "UDEffectDialect.h"
#import "UDGenericParser2.h"

NS_ASSUME_NONNULL_BEGIN

/// A value picked between min and max as an effect plays.
typedef struct {
    float min, max;
} UDFxRange;

/// The effects a template's effect names: whether the game finds them.
@protocol UDEffectFiles <NSObject>
/// The length of the file at @a path ("effects/env/fire.efx"), or -1 when
/// there is none.
- (long)lengthOfEffectFileAtPath:(NSString *)path;
@end

/// One primitive of an effect, as the game holds it.
@interface UDPrimitiveTemplate : NSObject

@property (nonatomic, readonly) UDEffectPrimitiveType type;
/// Its group in the text.
@property (nonatomic, readonly) UDGPGroup *group;
/// Its name key's value, or empty.
@property (nonatomic, readonly, copy) NSString *name;

@property (nonatomic, readonly) UDFxRange spawnDelay, spawnCount, life;
/// Squared, as single player keeps it; 0, none.
@property (nonatomic, readonly) int cullRange;
@property (nonatomic, readonly) uint32_t flags, spawnFlags;
@property (nonatomic, readonly) float minX, minY, minZ, maxX, maxY, maxZ;
@property (nonatomic, readonly) UDFxRange origin1X, origin1Y, origin1Z, origin2X, origin2Y, origin2Z;
@property (nonatomic, readonly) UDFxRange radius, height, windModifier, rotation, rotationDelta;
@property (nonatomic, readonly) UDFxRange angle1, angle2, angle3, angle1Delta, angle2Delta, angle3Delta;
@property (nonatomic, readonly) UDFxRange velX, velY, velZ, accelX, accelY, accelZ, gravity, density, variance;
@property (nonatomic, readonly) UDFxRange redStart, greenStart, blueStart, redEnd, greenEnd, blueEnd, rgbParm;
@property (nonatomic, readonly) UDFxRange alphaStart, alphaEnd, alphaParm;
@property (nonatomic, readonly) UDFxRange sizeStart, sizeEnd, sizeParm;
@property (nonatomic, readonly) UDFxRange size2Start, size2End, size2Parm;
@property (nonatomic, readonly) UDFxRange lengthStart, lengthEnd, lengthParm;
@property (nonatomic, readonly) UDFxRange elasticity;
/// Multiplayer's materialImpact (1, shellsound); 0, none.
@property (nonatomic, readonly) int materialImpact;

/// The media's names, as the text has them (the game registers each).
@property (nonatomic, readonly) NSArray<NSString *> *shaders, *models, *sounds;
/// All of them, in the order read (a primitive draws, or
/// plays, one picked from these).
@property (nonatomic, readonly) NSArray<NSString *> *media;
/// The effects' names (impactfx, deathfx, emitfx, playfx) the game found.
@property (nonatomic, readonly) NSArray<NSString *> *impactFx, *deathFx, *emitterFx, *playFx;

@end

/// A file as one game reads it.
@interface UDEffectTemplate : NSObject

/// @a top read as @a dialect reads it; @a files says which effects it names
/// are there (nil: all).
+ (instancetype)templateOfTopLevel:(UDGPGroup *)top dialect:(UDEffectDialect *)dialect
                             files:(nullable id<UDEffectFiles>)files;

@property (nonatomic, readonly) UDEffectDialect *dialect;
/// The first pair's, if it is repeatDelay; 0 otherwise.
@property (nonatomic, readonly) int repeatDelay;
/// The primitives the game makes, at most 24.
@property (nonatomic, readonly) NSArray<UDPrimitiveTemplate *> *primitives;
/// What the reading found wrong (warnings, section g's), in the text's order.
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;

/// The primitive of @a group, or nil (not one the game makes).
- (nullable UDPrimitiveTemplate *)primitiveOfGroup:(UDGPGroup *)group;

/// After an edit of its top level (in place: UDEffectFile's): @a changed,
/// the primitives' groups the edit wrote in, read again, and the others'
/// primitives kept as they were; the groups added and taken out with them.
- (void)updateWithChangedGroups:(NSArray<UDGPGroup *> *)changed;
/// What it printed moved as @a edit moves what follows it.
- (void)followEdit:(UDTextEdit *)edit;

@end

NS_ASSUME_NONNULL_END
