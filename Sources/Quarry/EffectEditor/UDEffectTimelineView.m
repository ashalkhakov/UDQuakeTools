/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectTimelineView.m
 */

#import "UDEffectTimelineView.h"
#import "UDEffectTemplate.h"
#import "UDGenericParser2.h"
#import "UDConfigText.h"

static const CGFloat UDLaneLabelWidth = 110, UDRulerHeight = 16, UDLaneHeight = 20;

@interface UDEffectTimelineView ()
@property (nonatomic, readwrite) NSInteger clickedIndex;
@property (nonatomic, readwrite) int scrubTime;
@end

@implementation UDEffectTimelineView

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) [self _setUp];
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    self = [super initWithCoder:coder];
    if (self) [self _setUp];
    return self;
}

- (void)_setUp {
    _selectedIndex = -1;
    _clickedIndex = -1;
    _span = 1000;
}

- (BOOL)isFlipped {
    return YES;
}

- (void)setPrimitives:(NSArray *)primitives {
    _primitives = [primitives copy];
    [self setNeedsDisplay:YES];
}

- (void)setSelectedIndex:(NSInteger)selectedIndex {
    _selectedIndex = selectedIndex;
    [self setNeedsDisplay:YES];
}

- (void)setTime:(int)time {
    _time = time;
    [self setNeedsDisplay:YES];
}

- (void)setSpan:(int)span {
    _span = MAX(span, 1);
    [self setNeedsDisplay:YES];
}

#pragma mark - Where things are

- (CGFloat)_left {
    return UDLaneLabelWidth + 4;
}

- (CGFloat)_width {
    return MAX(NSWidth(self.bounds) - [self _left] - 6, 1);
}

- (CGFloat)_xOfTime:(float)msec {
    return [self _left] + [self _width] * MIN(MAX(msec, 0), self.span) / self.span;
}

- (int)timeAtX:(CGFloat)x {
    CGFloat fraction = MIN(MAX((x - [self _left]) / [self _width], 0), 1);
    return (int)(fraction * self.span);
}

- (CGFloat)_laneHeight {
    NSUInteger count = MAX(self.primitives.count, 1u);
    return MIN(UDLaneHeight, MAX((NSHeight(self.bounds) - UDRulerHeight) / count, 8));
}

- (NSInteger)laneAtPoint:(NSPoint)point {
    if (point.y < UDRulerHeight) return -1;
    NSInteger lane = (NSInteger)((point.y - UDRulerHeight) / [self _laneHeight]);
    return lane < (NSInteger)self.primitives.count ? lane : -1;
}

#pragma mark - Events

- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    return YES;
}

- (void)_trackEvent:(NSEvent *)event choosing:(BOOL)choosing {
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    if (choosing) self.clickedIndex = [self laneAtPoint:point];
    self.scrubTime = [self timeAtX:point.x];
    if (self.target != nil && self.action != NULL) [NSApp sendAction:self.action to:self.target from:self];
}

- (void)mouseDown:(NSEvent *)event {
    [self _trackEvent:event choosing:YES];
}

- (void)mouseDragged:(NSEvent *)event {
    // a drag scrubs; the lane is the click's
    [self _trackEvent:event choosing:NO];
}

#pragma mark - Drawing

/// A primitive's colour, by its type.
+ (NSColor *)colorOfType:(UDEffectPrimitiveType)type {
    CGFloat hue = fmod(0.08 + 0.137 * (CGFloat)type, 1.0);
    return [NSColor colorWithCalibratedHue:hue saturation:0.55 brightness:0.85 alpha:1];
}

/// What the lane is called: its name, else its type.
+ (NSString *)labelOfPrimitive:(UDPrimitiveTemplate *)primitive {
    if (primitive.name.length > 0) return primitive.name;
    return primitive.group.name.text ?: @"?";
}

- (void)drawRect:(NSRect)dirtyRect {
    [[NSColor controlBackgroundColor] setFill];
    NSRectFill(self.bounds);
    NSDictionary *small = @{NSFontAttributeName: [NSFont systemFontOfSize:9],
                            NSForegroundColorAttributeName: [NSColor secondaryLabelColor]};
    NSDictionary *label = @{NSFontAttributeName: [NSFont systemFontOfSize:10],
                            NSForegroundColorAttributeName: [NSColor textColor]};

    // the ruler: a tick every 100 ms, a number every second (or less, when short)
    int labelStep = self.span <= 1000 ? 200 : (self.span <= 4000 ? 500 : 1000);
    [[NSColor gridColor] setFill];
    for (int t = 0; t <= self.span; t += 100) {
        CGFloat x = floor([self _xOfTime:t]);
        BOOL labelled = t % labelStep == 0;
        NSRectFill(NSMakeRect(x, labelled ? 2 : UDRulerHeight - 5, 1, labelled ? UDRulerHeight - 2 : 5));
        if (labelled) {
            NSString *text = t % 1000 == 0 ? [NSString stringWithFormat:@"%ds", t / 1000] : [NSString stringWithFormat:@"%.1f", t / 1000.0];
            [text drawAtPoint:NSMakePoint(x + 2, 1) withAttributes:small];
        }
    }

    NSArray *primitives = self.primitives;
    CGFloat laneHeight = [self _laneHeight];
    for (NSUInteger i = 0; i < primitives.count; i++) {
        UDPrimitiveTemplate *primitive = primitives[i];
        CGFloat y = UDRulerHeight + i * laneHeight;
        BOOL read = [primitive isKindOfClass:[UDPrimitiveTemplate class]];
        if ((NSInteger)i == self.selectedIndex) {
            [[NSColor selectedTextBackgroundColor] setFill];
            NSRectFill(NSMakeRect(0, y, NSWidth(self.bounds), laneHeight));
        } else if (i % 2 == 1) {
            [[[NSColor gridColor] colorWithAlphaComponent:0.25] setFill];
            NSRectFill(NSMakeRect(0, y, NSWidth(self.bounds), laneHeight));
        }
        NSString *name = read ? [UDEffectTimelineView labelOfPrimitive:primitive]
                              : (i < self.names.count ? self.names[i] : @"?");
        [name drawInRect:NSMakeRect(4, y + 2, UDLaneLabelWidth - 4, laneHeight - 2) withAttributes:read ? label : small];
        if (!read) continue;    // not a primitive the game knows

        UDFxRange delay = primitive.spawnDelay, life = primitive.life;
        float earliest = MIN(delay.min, delay.max), latest = MAX(delay.min, delay.max);
        float shortest = MIN(life.min, life.max), longest = MAX(life.min, life.max);
        NSColor *color = [UDEffectTimelineView colorOfType:primitive.type];
        CGFloat x0 = [self _xOfTime:earliest], x3 = [self _xOfTime:latest + longest];
        CGFloat x1 = [self _xOfTime:latest], x2 = [self _xOfTime:latest + shortest];
        // when it may live, lighter; when it surely does, solid; at least a mark
        [[color colorWithAlphaComponent:0.35] setFill];
        NSRectFill(NSMakeRect(x0, y + 4, MAX(x3 - x0, 2), laneHeight - 8));
        [color setFill];
        NSRectFill(NSMakeRect(x1, y + 4, MAX(x2 - x1, 2), laneHeight - 8));

        UDFxRange count = primitive.spawnCount;
        int most = (int)MAX(count.min, count.max);
        if (most > 1) {
            NSString *times = count.min == count.max ? [NSString stringWithFormat:@"×%d", most]
                                                     : [NSString stringWithFormat:@"×%d–%d", (int)MIN(count.min, count.max), most];
            [times drawAtPoint:NSMakePoint(x3 + 3, y + 3) withAttributes:small];
        }
    }

    // the time played
    [[NSColor systemRedColor] setFill];
    NSRectFill(NSMakeRect(floor([self _xOfTime:self.time]), 0, 1, NSHeight(self.bounds)));
}

@end
