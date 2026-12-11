/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDInspectorViews.m
 */

#import "UDInspectorViews.h"

@implementation NSView (UDInspectorViews)

- (NSArray *)ud_viewsOfClass:(Class)viewClass {
    NSMutableArray *found = [NSMutableArray array];
    if ([self isKindOfClass:viewClass]) [found addObject:self];
    for (NSView *subview in self.subviews) [found addObjectsFromArray:[subview ud_viewsOfClass:viewClass]];
    return found;
}

@end

/// The nearest view holding @a view of @a viewClass.
static id UDInspectorEnclosing(NSView *view, Class viewClass) {
    for (NSView *up = view.superview; up != nil; up = up.superview) {
        if ([up isKindOfClass:viewClass]) return up;
    }
    return nil;
}

@implementation UDInspectorColumnView

- (BOOL)isFlipped {
    return YES;
}

- (void)tile {
    CGFloat y = 0;
    for (NSView *view in self.subviews) {
        if ([view isKindOfClass:[UDInspectorColumnView class]]) [(UDInspectorColumnView *)view tile];
        if (view.isHidden) continue;
        [view setFrameOrigin:NSMakePoint(NSMinX(view.frame), y)];
        y += NSHeight(view.frame);
    }
    if (NSHeight(self.frame) != y) [self setFrameSize:NSMakeSize(NSWidth(self.frame), y)];
}

@end

@implementation UDInspectorGroupView

- (NSArray *)rows {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSView *view in self.subviews) {
        if ([view isKindOfClass:[UDInspectorRowView class]] && [(UDInspectorRowView *)view keyName].length > 0) [rows addObject:view];
    }
    return rows;
}

- (void)tile {
    [super tile];
    [self setFrameSize:NSMakeSize(NSWidth(self.frame), NSHeight(self.frame) + 4)];
}

- (BOOL)isShownFor:(NSString *)name {
    if (self.shownFor.length == 0) return YES;
    if (name.length == 0) return NO;
    for (NSString *one in [self.shownFor componentsSeparatedByString:@","]) {
        NSString *trimmed = [one stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([trimmed caseInsensitiveCompare:name] == NSOrderedSame) return YES;
    }
    return NO;
}

@end

@implementation UDInspectorRowView

- (BOOL)isFlipped {
    return YES;
}

- (UDInspectorGroupView *)group {
    return UDInspectorEnclosing(self, [UDInspectorGroupView class]);
}

+ (UDInspectorRowView *)rowOfView:(NSView *)view {
    return [view isKindOfClass:[UDInspectorRowView class]] ? (UDInspectorRowView *)view : UDInspectorEnclosing(view, [UDInspectorRowView class]);
}

@end

@implementation UDInspectorListView
@end

@implementation UDInspectorValueField {
    NSString *_basePlaceholder;
    NSString *_baseToolTip;
}

- (NSString *)basePlaceholder {
    if (_basePlaceholder == nil) _basePlaceholder = [[(NSTextFieldCell *)self.cell placeholderString] copy] ?: @"";
    return _basePlaceholder;
}

- (NSString *)baseToolTip {
    if (_baseToolTip == nil) _baseToolTip = [self.toolTip copy] ?: @"";
    return _baseToolTip;
}

- (NSInteger)part {
    return self.tag;
}

- (UDInspectorRowView *)row {
    return UDInspectorEnclosing(self, [UDInspectorRowView class]);
}

@end

@implementation UDInspectorColorWell

- (NSInteger)part {
    return self.tag;
}

- (UDInspectorRowView *)row {
    return UDInspectorEnclosing(self, [UDInspectorRowView class]);
}

@end

@implementation UDInspectorPopUpButton

- (NSString *)wordOfItem:(NSMenuItem *)item {
    return [(self.wordPrefix ?: @"") stringByAppendingString:item.title];
}

- (UDInspectorRowView *)row {
    return UDInspectorEnclosing(self, [UDInspectorRowView class]);
}

@end

@implementation UDInspectorFlagButton

- (UDInspectorRowView *)row {
    return UDInspectorEnclosing(self, [UDInspectorRowView class]);
}

@end
