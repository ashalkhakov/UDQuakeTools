/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectPreview.h — a Jedi Academy effect file playing in an image view,
 * as multiplayer's effects system plays it (UDEffectSystem) on a floor
 * (UDEffectFloor), drawn as its renderer draws the scene (UDShaderRenderer):
 * the effect played at the floor's middle, facing up, from its start again
 * at its end. Its random numbers are from a seed, so a time is always the
 * same frame: a time sought is played to from the start, frame by frame
 * (16 ms each), the frames before it not drawn.
 *
 * What the renderer does not draw is shown otherwise: a light is a dot of
 * its colour, a sound is named in the notes, a camera shake shakes the view.
 * Models are not drawn.
 */

#import <AppKit/AppKit.h>
#import "UDTransportController.h"
#import "UDEffectSystem.h"
#import "UDEffectTemplate.h"

@class UDGameWorkspace, UDEffectFile, UDEffectDialect, UDTriangleList;

NS_ASSUME_NONNULL_BEGIN

@interface UDEffectPreview : NSObject <UDTransportPlayable, UDEffectMedia, UDEffectScene, UDEffectFiles>

/// A preview in @a imageView (GL over it, where there is GL), its shaders
/// and the effects it plays from @a workspace's game.
- (instancetype)initWithImageView:(NSImageView *)imageView workspace:(nullable UDGameWorkspace *)workspace;

/// The file played (set again after an edit: the time it is at played again).
@property (nonatomic, strong, nullable) UDEffectFile *effectFile;
/// Its path in the game ("effects/env/fire.efx"): another effect that
/// plays it plays the file as it is here, edited.
@property (nonatomic, copy, nullable) NSString *effectPath;
/// Which game's reading of it plays (multiplayer's at first).
@property (nonatomic, strong) UDEffectDialect *dialect;
/// The random numbers' seed (1 at first): another is another take.
@property (nonatomic) unsigned int seed;

#pragma mark Playing

/// Whether it plays (YES at first); paused, it shows the time it is at.
@property (nonatomic) BOOL playing;
/// The time it is at, in milliseconds since the effect played.
@property (nonatomic, readonly) int time;
/// How long it plays before it starts again: the repeatDelay, else until
/// its last primitive (and what that plays) is over.
@property (nonatomic, readonly) int span;
- (void)restart;
- (void)seekTo:(int)msec;
/// One frame at @a msec, drawn now (the timer's, and a test's).
- (void)renderAtTime:(int)msec;

/// The time controls it keeps up to date at each frame.
@property (nonatomic, weak, nullable) UDTransportController *transport;
/// Told at each frame drawn (target-action; sender the preview).
@property (nonatomic, weak, nullable) id target;
@property (nonatomic, nullable) SEL action;

#pragma mark The view

/// The camera's turn around the effect, its pitch down to it (degrees) and
/// its distance (units).
@property (nonatomic) float yaw, pitch, distance;
/// The camera turned by a drag of @a dx, @a dy points.
- (void)orbitByX:(CGFloat)dx y:(CGFloat)dy;
/// The camera nearer (@a factor below 1) or further.
- (void)zoomBy:(CGFloat)factor;
/// Whether the floor's grid is drawn (YES at first).
@property (nonatomic) BOOL showsFloor;

#pragma mark Its primitives' origins

/// The effect's axes where it plays (forward, right, up): PlayEffect's of
/// the floor's up, MakeNormalVectors'.
@property (nonatomic, readonly) const float (*axis)[3];
/// The primitive whose origin is marked: a cross where it is made (the
/// middle of its origin's range).
@property (nonatomic, strong, nullable) UDPrimitiveTemplate *markedPrimitive;
/// Where @a primitive is made, in the world.
- (void)worldOrigin:(float *)origin ofPrimitive:(UDPrimitiveTemplate *)primitive;
/// What a drag of @a dx right and @a dy down (points, in a view @a height
/// points high) adds to @a primitive's origin as it is written: the move
/// across the view, at the distance of where it is made, in the effect's
/// axes (the world's, for cheapOrgCalc).
- (void)originChange:(float *)change ofPrimitive:(UDPrimitiveTemplate *)primitive
            forDragX:(CGFloat)dx y:(CGFloat)dy inViewOfHeight:(CGFloat)height;

#pragma mark The last frame

@property (nonatomic, strong, readonly, nullable) UDTriangleList *triangles;
/// How many effects were alive in it, lights lit, pictures over it.
@property (nonatomic, readonly) NSUInteger activeCount, lightCount, pictureCount;
/// The sounds heard in the last second up to it, the newest last.
@property (nonatomic, copy, readonly) NSArray<NSString *> *recentSounds;
/// What the system printed (missing effects), and what the view leaves out.
@property (nonatomic, copy, readonly) NSString *notes;
/// The picture as the software renderer draws it (a test's; the view's
/// where there is no GL).
- (NSBitmapImageRep *)softwarePicture;

/// What the shader @a name looks like: its first stage's image (not the
/// lightmap's, not white), as the game loads it; nil where it has none, or
/// the game would draw its default shader.
- (nullable NSImage *)pictureOfShaderNamed:(NSString *)name;

@end

NS_ASSUME_NONNULL_END
