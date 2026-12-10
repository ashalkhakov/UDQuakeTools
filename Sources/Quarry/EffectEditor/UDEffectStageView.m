/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectStageView.m
 */

#import "UDEffectStageView.h"
#import "UDEffectPreview.h"

@interface UDEffectStageView ()
@property (nonatomic, readwrite) UDStageDragPhase dragPhase;
@property (nonatomic, readwrite) NSSize dragOffset;
/// Whether the drag going on moves an origin (it began with Option).
@property (nonatomic) BOOL movingOrigin;
@property (nonatomic) NSPoint dragStart;
@end

@implementation UDEffectStageView

- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    return YES;
}

- (void)_sendDrag:(UDStageDragPhase)phase event:(NSEvent *)event {
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    self.dragPhase = phase;
    // right and down, whichever way the view's Y goes
    CGFloat down = self.isFlipped ? point.y - self.dragStart.y : self.dragStart.y - point.y;
    self.dragOffset = NSMakeSize(point.x - self.dragStart.x, down);
    if (self.target != nil && self.dragAction != NULL) [NSApp sendAction:self.dragAction to:self.target from:self];
}

- (void)mouseDown:(NSEvent *)event {
    self.movingOrigin = (event.modifierFlags & NSEventModifierFlagOption) != 0;
    if (!self.movingOrigin) return;     // the drag that follows turns the camera
    self.dragStart = [self convertPoint:event.locationInWindow fromView:nil];
    [self _sendDrag:UDStageDragBegan event:event];
}

- (void)mouseDragged:(NSEvent *)event {
    if (self.movingOrigin) {
        [self _sendDrag:UDStageDragMoved event:event];
    } else {
        [self.preview orbitByX:event.deltaX y:event.deltaY];
    }
}

- (void)mouseUp:(NSEvent *)event {
    if (!self.movingOrigin) return;
    self.movingOrigin = NO;
    [self _sendDrag:UDStageDragEnded event:event];
}

- (void)scrollWheel:(NSEvent *)event {
    CGFloat delta = event.deltaY;
    if (delta == 0) return;
    [self.preview zoomBy:pow(0.9, delta)];
}

#ifndef GNUSTEP
- (void)magnifyWithEvent:(NSEvent *)event {
    [self.preview zoomBy:1 / MAX(1 + event.magnification, 0.1)];
}
#endif

@end
