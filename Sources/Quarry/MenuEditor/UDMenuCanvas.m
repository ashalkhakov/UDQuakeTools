/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuCanvas.m
 */

#import "UDMenuCanvas.h"
#import "UDMenu.h"
#import "UDMenuEditing.h"
#import "UDOverlay.h"

static BOOL UDRectHolds(UDMenuRect r, float x, float y) {
    return x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h;
}

static BOOL UDBoxHolds(float bx, float by, float bw, float bh, float x, float y) {
    return x >= bx && x < bx + bw && y >= by && y < by + bh;
}

@interface UDMenuCanvas ()
@property (nonatomic, copy, readwrite) NSArray<UDMenuWindow *> *selection;
@property (nonatomic, readwrite) rvGEHitTest dragType;
@property (nonatomic, copy, readwrite) NSArray<UDMenuWindow *> *changedWindows;
@property (nonatomic, readwrite) BOOL changeSized;
@end

@implementation UDMenuCanvas {
    float _dragX, _dragY;               // mDragPoint: where the drag is, on the screen
    BOOL _dragged;                      // whether this drag has changed them
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _selection = @[];
        _changedWindows = @[];
        _scale = 1;
    }
    return self;
}

- (void)setMenu:(UDMenu *)menu {
    _menu = menu;
    [self select:@[]];
}

- (void)select:(NSArray<UDMenuWindow *> *)windows {
    if ([windows isEqualToArray:self.selection]) return;
    self.selection = windows;
    [self _tell:self.selectionAction];
}

- (void)replace:(UDMenuWindow *)old with:(UDMenuWindow *)window {
    NSMutableArray *selection = [self.selection mutableCopy];
    NSUInteger index = [selection indexOfObjectIdenticalTo:old];
    if (index == NSNotFound) return;
    selection[index] = window;
    self.selection = selection;
}

- (void)_tell:(SEL)action {
    id target = self.target;
    if (target && action) {
        ((void (*)(id, SEL, id))[target methodForSelector:action])(target, action, self);
    }
}

#pragma mark - Hit testing

- (NSArray<UDMenuWindow *> *)windowsAtX:(float)x y:(float)y {
    UDMenu *menu = self.menu;
    if (menu == nil) return @[];
    NSMutableArray<UDMenuWindow *> *under = [NSMutableArray array];
    NSMutableArray<UDMenuWindow *> *hidden = [NSMutableArray array];
    for (UDMenuItem *item in menu.items.reverseObjectEnumerator) {
        if (UDRectHolds(item.screenRect, x, y)) {
            [(item->flags & WINDOW_VISIBLE) ? under : hidden addObject:item];
        }
    }
    [under addObjectsFromArray:hidden];
    if (UDRectHolds(menu.screenRect, x, y)) [under addObject:menu];
    return under;
}

- (UDMenuRect)selectionRect {
    UDMenuRect r = { 0, 0, 0, 0 };
    BOOL first = YES;
    for (UDMenuWindow *window in self.selection) {
        UDMenuRect w = window.screenRect;
        if (first) {
            r = w;
            first = NO;
            continue;
        }
        float x1 = MAX(r.x + r.w, w.x + w.w), y1 = MAX(r.y + r.h, w.y + w.h);
        r.x = MIN(r.x, w.x);
        r.y = MIN(r.y, w.y);
        r.w = x1 - r.x;
        r.h = y1 - r.y;
    }
    return r;
}

/// Whether the selection can be moved and sized: none of it a full
/// screen menu (rvGESelectionMgr's IsExpression).
- (BOOL)_fixed {
    for (UDMenuWindow *window in self.selection) {
        if (!window.canMoveAndSize) return YES;
    }
    return NO;
}

- (rvGEHitTest)hitTestX:(float)x y:(float)y {
    if (self.selection.count == 0) return HT_NONE;
    UDMenuRect r = self.selectionRect;
    BOOL fixed = [self _fixed];
    if (UDRectHolds(r, x, y)) return fixed ? HT_SELECT : HT_MOVE;
    if (fixed) return HT_NONE;

    const float g = GUIED_GRABSIZE / self.scale;
    const float hg = (float)(GUIED_GRABSIZE / 2) / self.scale;
    if (UDBoxHolds(r.x - g, r.y - g, g, g, x, y)) return HT_SIZE_TOPLEFT;
    if (UDBoxHolds(r.x - g, r.y + r.h / 2 - hg, g, g, x, y)) return HT_SIZE_LEFT;
    if (UDBoxHolds(r.x - g, r.y + r.h, g, g, x, y)) return HT_SIZE_BOTTOMLEFT;
    if (UDBoxHolds(r.x + r.w / 2 - hg, r.y + r.h, g, g, x, y)) return HT_SIZE_BOTTOM;
    if (UDBoxHolds(r.x + r.w, r.y + r.h, g, g, x, y)) return HT_SIZE_BOTTOMRIGHT;
    if (UDBoxHolds(r.x + r.w, r.y + r.h / 2 - hg, g, g, x, y)) return HT_SIZE_RIGHT;
    if (UDBoxHolds(r.x + r.w, r.y - g, g, g, x, y)) return HT_SIZE_TOPRIGHT;
    if (UDBoxHolds(r.x + r.w / 2 - hg, r.y - g, g, g, x, y)) return HT_SIZE_TOP;
    return HT_NONE;
}

#pragma mark - The mouse

- (void)mouseDownAtX:(float)x y:(float)y shift:(BOOL)shift below:(BOOL)below {
    _dragX = floorf(x);
    _dragY = floorf(y);
    _dragged = NO;
    self.dragType = self.selection.count ? [self hitTestX:x y:y] : HT_NONE;

    NSArray<UDMenuWindow *> *under = [self windowsAtX:x y:y];
    UDMenuWindow *window = under.firstObject;

    // the one below the selected one there (the topmost after the last)
    if (below && under.count) {
        NSUInteger at = NSNotFound;
        for (NSUInteger i = 0; i < under.count && at == NSNotFound; i++) {
            if ([self.selection indexOfObjectIdenticalTo:under[i]] != NSNotFound) at = i;
        }
        [self select:@[under[at == NSNotFound ? 0 : (at + 1) % under.count]]];
        self.dragType = [self _fixed] ? HT_SELECT : HT_MOVE;
        return;
    }

    if (self.dragType == HT_MOVE || self.dragType == HT_NONE) {
        if (window) {
            BOOL selected = [self.selection indexOfObjectIdenticalTo:window] != NSNotFound;
            if (shift) {
                NSMutableArray *selection = [self.selection mutableCopy];
                if (!selected) {
                    [selection addObject:window];
                    self.dragType = HT_MOVE;
                } else {
                    [selection removeObjectIdenticalTo:window];
                }
                [self select:selection];
            } else if (!selected && self.dragType == HT_NONE) {
                [self select:@[window]];
                self.dragType = HT_MOVE;
            }
        } else {
            [self select:@[]];
        }
    }
    if ([self _fixed]) self.dragType = HT_SELECT;
}

- (void)mouseDragToX:(float)x y:(float)y {
    rvGEHitTest type = self.dragType;
    if (type == HT_NONE || type == HT_SELECT) return;
    x = floorf(x);
    y = floorf(y);
    float dx = x - _dragX, dy = y - _dragY;
    if (dx == 0 && dy == 0) return;

    float l = 0, t = 0, r = 0, b = 0;
    switch (type) {
        case HT_MOVE:               l = r = dx; t = b = dy; break;
        case HT_SIZE_TOP:           t = dy; break;
        case HT_SIZE_BOTTOM:        b = dy; break;
        case HT_SIZE_LEFT:          l = dx; break;
        case HT_SIZE_RIGHT:         r = dx; break;
        case HT_SIZE_TOPLEFT:       l = dx; t = dy; break;
        case HT_SIZE_TOPRIGHT:      r = dx; t = dy; break;
        case HT_SIZE_BOTTOMLEFT:    l = dx; b = dy; break;
        case HT_SIZE_BOTTOMRIGHT:   r = dx; b = dy; break;
        default:                    return;
    }
    [self _changeL:l t:t r:r b:b];
    _dragged = YES;
    _dragX = x;
    _dragY = y;
}

/// Each selected window's sides moved (rvGEMoveModifier, rvGESizeModifier:
/// no side past the other).
- (void)_changeL:(float)l t:(float)t r:(float)r b:(float)b {
    for (UDMenuWindow *window in self.selection) {
        UDMenuRect rect = window.keywordRect;
        float x0 = rect.x + l, y0 = rect.y + t, x1 = rect.x + rect.w + r, y1 = rect.y + rect.h + b;
        if (x1 < x0) x1 = x0;
        if (y1 < y0) y1 = y0;
        UDMenuRect moved = { x0, y0, x1 - x0, y1 - y0 };
        [window moveToKeywordRect:moved];
    }
    self.changeSized = !(l == r && t == b);
}

- (void)mouseUp {
    BOOL dragged = _dragged;
    _dragged = NO;
    BOOL sized = self.dragType != HT_MOVE;
    self.dragType = HT_NONE;
    if (dragged) {
        self.changeSized = sized;
        self.changedWindows = self.selection;
        [self _tell:self.action];
    }
}

- (void)selectNextItem:(BOOL)forward {
    NSArray<UDMenuItem *> *items = self.menu.items;
    if (items.count == 0) return;
    NSUInteger at = self.selection.count ? [items indexOfObjectIdenticalTo:(UDMenuItem *)self.selection.firstObject] : NSNotFound;
    NSUInteger next;
    if (at == NSNotFound) {
        next = forward ? 0 : items.count - 1;
    } else {
        next = forward ? (at + 1) % items.count : (at + items.count - 1) % items.count;
    }
    [self select:@[items[next]]];
}

- (void)nudgeX:(float)x y:(float)y size:(BOOL)size {
    if (self.selection.count == 0 || [self _fixed]) return;
    if (size) {
        [self _changeL:0 t:0 r:x b:y];
    } else {
        [self _changeL:x t:y r:x b:y];
    }
    self.changeSized = size;
    self.changedWindows = self.selection;
    [self _tell:self.action];
}

#pragma mark - Drawing

- (void)renderInto:(UDOverlay *)overlay originX:(float)ox y:(float)oy scale:(float)s {
    UDMenu *menu = self.menu;
    if (menu == nil) return;

    // every item, faintly
    idVec4 faint = idVec4_Make(1.0f, 1.0f, 1.0f, 0.18f);
    for (UDMenuItem *item in menu.items) {
        UDMenuRect r = item.screenRect;
        float x0 = ox + r.x * s, y0 = oy + r.y * s, x1 = ox + (r.x + r.w) * s, y1 = oy + (r.y + r.h) * s;
        [overlay addLineLoopX0:x0 y0:y0 x1:x1 y1:y0 x2:x1 y2:y1 x3:x0 y3:y1 color:faint];
    }

    NSArray<UDMenuWindow *> *selection = self.selection;
    if (selection.count == 0) return;

    // rvGESelectionMgr::Render, its options' selection color
    idVec4 opaque = idVec4_Make(0.5f, 0.5f, 1.0f, 1.0f);
    idVec4 faded = idVec4_Make(0.5f, 0.5f, 1.0f, 0.75f);
    UDMenuRect all = self.selectionRect;
    float x = ox + all.x * s, y = oy + all.y * s, w = all.w * s, h = all.h * s;
    [overlay addLineLoopX0:x y0:y x1:x + w y1:y x2:x + w y2:y + h x3:x y3:y + h color:opaque];

    for (NSUInteger i = 0; i < selection.count; i++) {
        UDMenuRect r = selection[i].screenRect;
        float rx = ox + r.x * s, ry = oy + r.y * s, rw = r.w * s, rh = r.h * s;
        if (i == 0) {
            [overlay addTriangleX0:rx y0:ry x1:rx + GUIED_GRABSIZE y1:ry x2:rx y2:ry + GUIED_GRABSIZE color:faded];
        }
        [overlay addLineLoopX0:rx y0:ry x1:rx + rw y1:ry x2:rx + rw y2:ry + rh x3:rx y3:ry + rh color:faded];
        [overlay addQuadX0:rx + (rw - GUIED_CENTERSIZE) / 2 y0:ry + (rh - GUIED_CENTERSIZE) / 2
                        x1:rx + (rw + GUIED_CENTERSIZE) / 2 y1:ry + (rh - GUIED_CENTERSIZE) / 2
                        x2:rx + (rw + GUIED_CENTERSIZE) / 2 y2:ry + (rh + GUIED_CENTERSIZE) / 2
                        x3:rx + (rw - GUIED_CENTERSIZE) / 2 y3:ry + (rh + GUIED_CENTERSIZE) / 2 color:faded];
    }

    if ([self _fixed]) return;

    const float g = GUIED_GRABSIZE;
    const float hg = (float)(GUIED_GRABSIZE / 2);
    [overlay addLineLoopX0:x - g y0:y - g x1:x - 1 y1:y - g x2:x - 1 y2:y - 1 x3:x - g y3:y - 1 color:opaque];
    [overlay addLineLoopX0:x - g y0:y + h / 2 - hg x1:x - 1 y1:y + h / 2 - hg x2:x - 1 y2:y + h / 2 + hg x3:x - g y3:y + h / 2 + hg color:opaque];
    [overlay addLineLoopX0:x - g y0:y + h + 1 x1:x - 1 y1:y + h + 1 x2:x - 1 y2:y + h + g x3:x - g y3:y + h + g color:opaque];
    [overlay addLineLoopX0:x - hg + w / 2 y0:y + h + 1 x1:x + hg + w / 2 y1:y + h + 1 x2:x + hg + w / 2 y2:y + h + g x3:x - hg + w / 2 y3:y + h + g color:opaque];
    [overlay addLineLoopX0:x + w + 1 y0:y + h + 1 x1:x + w + g y1:y + h + 1 x2:x + w + g y2:y + h + g x3:x + w + 1 y3:y + h + g color:opaque];
    [overlay addLineLoopX0:x + w + 1 y0:y + h / 2 - hg x1:x + w + g y1:y + h / 2 - hg x2:x + w + g y2:y + h / 2 + hg x3:x + w + 1 y3:y + h / 2 + hg color:opaque];
    [overlay addLineLoopX0:x + w + 1 y0:y - g x1:x + w + g y1:y - g x2:x + w + g y2:y - 1 x3:x + w + 1 y3:y - 1 color:opaque];
    [overlay addLineLoopX0:x - hg + w / 2 y0:y - g x1:x + hg + w / 2 y1:y - g x2:x + hg + w / 2 y2:y - 1 x3:x - hg + w / 2 y3:y - 1 color:opaque];
}

@end
