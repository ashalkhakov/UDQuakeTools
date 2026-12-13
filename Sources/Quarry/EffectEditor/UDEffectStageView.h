/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectStageView.h — where an effect plays (its preview's picture in
 * it): a drag turns the camera around the effect, the scroll wheel (or a
 * pinch) brings it nearer or further; an Option-drag moves the chosen
 * primitive's origin (its target's to write), across the view.
 */

#import <AppKit/AppKit.h>

@class UDEffectPreview;

NS_ASSUME_NONNULL_BEGIN

/// Where an Option-drag is.
typedef NS_ENUM(NSInteger, UDStageDragPhase) {
    UDStageDragBegan,
    UDStageDragMoved,
    UDStageDragEnded
};

@interface UDEffectStageView : NSView
/// The preview whose camera it moves.
@property (nonatomic, weak, nullable) UDEffectPreview *preview;
/// Told of an Option-drag at each step (target-action; sender the view).
@property (nonatomic, weak, nullable) id target;
@property (nonatomic, nullable) SEL dragAction;
/// The drag's phase, and how far it has gone from where it began (points:
/// right, down).
@property (nonatomic, readonly) UDStageDragPhase dragPhase;
@property (nonatomic, readonly) NSSize dragOffset;
@end

NS_ASSUME_NONNULL_END
