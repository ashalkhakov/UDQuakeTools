/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectTimelineView.h — an effect's primitives over its time, a lane
 * each: its bar from when it may be made (its delay's min) to when it may
 * be over (its delay's max and its life's), solid while it surely lives;
 * how many it makes, if more than one; the time played, a line. A click
 * or a drag in it chooses the lane's primitive and the time there.
 */

#import <AppKit/AppKit.h>

@class UDPrimitiveTemplate;

NS_ASSUME_NONNULL_BEGIN

@interface UDEffectTimelineView : NSView

/// A lane each: a primitive, or NSNull for a group the game does not read
/// as one (named @a names' name).
@property (nonatomic, copy, nullable) NSArray *primitives;
@property (nonatomic, copy, nullable) NSArray<NSString *> *names;
/// The lane chosen (-1: none).
@property (nonatomic) NSInteger selectedIndex;
/// In milliseconds: the time played, and how long the effect plays.
@property (nonatomic) int time;
@property (nonatomic) int span;

/// A click or a drag: the lane under it (-1: none) and the time there,
/// sent to its target.
@property (nonatomic, weak, nullable) id target;
@property (nonatomic, nullable) SEL action;
@property (nonatomic, readonly) NSInteger clickedIndex;
@property (nonatomic, readonly) int scrubTime;

/// The lane at @a point (the view's coordinates), -1 for none; the time
/// at its X.
- (NSInteger)laneAtPoint:(NSPoint)point;
- (int)timeAtX:(CGFloat)x;

@end

NS_ASSUME_NONNULL_END
