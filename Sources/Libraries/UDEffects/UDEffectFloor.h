/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectFloor.h — the world an effect plays in when it is previewed: a
 * floor, a square face facing up. Effects trace against it (CM_BoxTrace
 * through its plane), and decals land on it as Jedi Academy's renderer
 * puts them on a map's faces (OpenJK's codemp/rd-vanilla tr_decals.cpp:
 * RE_AddDecalToScene, kept until r_markcount newer ones push them out,
 * fading a second as they go; tr_marks.cpp's R_MarkFragments, its face
 * the floor's).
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
/// r_markcount (100 at first): how many decals there are at most.
@property (nonatomic) int markCount;
/// tr.refdef.time: the time decals are made at and fade by.
@property (nonatomic) int time;

/// RE_ClearDecals
- (void)clearDecals;
/// R_AddDecals: the decals, as polys, into @a scene.
- (void)addDecalsTo:(id<UDEffectScene>)scene;
/// How many decal polys there are (faded ones too).
@property (nonatomic, readonly) int decalCount;

@end

NS_ASSUME_NONNULL_END
