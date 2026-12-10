/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectInspectorViews.m
 */

#import "UDEffectInspectorViews.h"

NSArray *UDEffectViewsOfClass(NSView *view, Class viewClass) {
    NSMutableArray *found = [NSMutableArray array];
    if ([view isKindOfClass:viewClass]) [found addObject:view];
    for (NSView *subview in view.subviews) [found addObjectsFromArray:UDEffectViewsOfClass(subview, viewClass)];
    return found;
}

/// The nearest view holding @a view of @a viewClass.
static id UDEffectEnclosing(NSView *view, Class viewClass) {
    for (NSView *up = view.superview; up != nil; up = up.superview) {
        if ([up isKindOfClass:viewClass]) return up;
    }
    return nil;
}

@implementation UDEffectColumnView

- (BOOL)isFlipped {
    return YES;
}

- (void)tile {
    CGFloat y = 0;
    for (NSView *view in self.subviews) {
        if ([view isKindOfClass:[UDEffectColumnView class]]) [(UDEffectColumnView *)view tile];
        if (view.isHidden) continue;
        [view setFrameOrigin:NSMakePoint(NSMinX(view.frame), y)];
        y += NSHeight(view.frame);
    }
    if (NSHeight(self.frame) != y) [self setFrameSize:NSMakeSize(NSWidth(self.frame), y)];
}

@end

@implementation UDEffectGroupView

- (NSArray *)rows {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSView *view in self.subviews) {
        if ([view isKindOfClass:[UDEffectRowView class]] && [(UDEffectRowView *)view keyName].length > 0) [rows addObject:view];
    }
    return rows;
}

- (void)tile {
    [super tile];
    [self setFrameSize:NSMakeSize(NSWidth(self.frame), NSHeight(self.frame) + 4)];
}

@end

@implementation UDEffectRowView

- (BOOL)isFlipped {
    return YES;
}

- (UDEffectGroupView *)group {
    return UDEffectEnclosing(self, [UDEffectGroupView class]);
}

+ (UDEffectRowView *)rowOfView:(NSView *)view {
    return [view isKindOfClass:[UDEffectRowView class]] ? (UDEffectRowView *)view : UDEffectEnclosing(view, [UDEffectRowView class]);
}

@end

@implementation UDEffectListView
@end

@implementation UDEffectValueField {
    NSString *_basePlaceholder;
}

- (NSString *)basePlaceholder {
    if (_basePlaceholder == nil) _basePlaceholder = [[(NSTextFieldCell *)self.cell placeholderString] copy] ?: @"";
    return _basePlaceholder;
}

- (NSInteger)part {
    return self.tag;
}

- (UDEffectRowView *)row {
    return UDEffectEnclosing(self, [UDEffectRowView class]);
}

@end

@implementation UDEffectColorWell

- (NSInteger)part {
    return self.tag;
}

- (UDEffectRowView *)row {
    return UDEffectEnclosing(self, [UDEffectRowView class]);
}

@end

@implementation UDEffectFlagButton

- (UDEffectRowView *)row {
    return UDEffectEnclosing(self, [UDEffectRowView class]);
}

@end
