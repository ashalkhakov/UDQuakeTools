/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectFloor.h — the world an effect plays in when it is previewed: a
 * floor, a square facing up (docs/specs/jka/effects.md, "The floor").
 * Effects trace against it, and decals land on it, kept until markCount
 * newer ones push them out, fading a second as they go.
 */

#import <Foundation/Foundation.h>
#import "UDEffectSystem.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDEffectFloor : NSObject <UDEffectWorld>

/// A floor at @a height, @a extent units from its middle (the origin's
/// X and Y) to each edge.
- (instancetype)initWithHeight:(float)height extent:(float)extent;

@property (nonatomic) float height;
@property (nonatomic) float extent;
/// How many decals are kept at most (100 at first; at most 500). Changing
/// it clears them.
@property (nonatomic) int markCount;
/// The time (milliseconds) decals are made at and fade by.
@property (nonatomic) int time;

/// No decals.
- (void)clearDecals;
/// The decals, as polys, into @a scene.
- (void)addDecalsTo:(id<UDEffectScene>)scene;
/// How many decal polys there are (faded ones too).
@property (nonatomic, readonly) int decalCount;

@end

NS_ASSUME_NONNULL_END
