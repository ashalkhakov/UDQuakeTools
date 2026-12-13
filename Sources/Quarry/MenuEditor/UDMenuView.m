/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuView.m
 */

#import "UDMenuView.h"
#import "UDMenuPlayer.h"
#import "UDMenuRenderer.h"
#import "UDMenuKeyCodes.h"
#import "UDGuiGLView.h"
#import "UDMenuCanvas.h"
#import "UDOverlay.h"
#import <objc/runtime.h>

#ifdef __APPLE__
#define UDCompositeCopy NSCompositingOperationCopy
#else
#define UDCompositeCopy NSCompositeCopy
#endif

/// The screen the menus are laid out on (SCREEN_WIDTH, SCREEN_HEIGHT).
static const CGFloat UDMenuScreenWidth = 640, UDMenuScreenHeight = 480;

int UDMenuKeyForEvent(NSEvent *event) {
    NSString *characters = event.charactersIgnoringModifiers;
    if (characters.length == 0) return 0;
    unichar c = [characters characterAtIndex:0];
    switch (c) {
        case NSUpArrowFunctionKey:      return Q3_K_UPARROW;
        case NSDownArrowFunctionKey:    return Q3_K_DOWNARROW;
        case NSLeftArrowFunctionKey:    return Q3_K_LEFTARROW;
        case NSRightArrowFunctionKey:   return Q3_K_RIGHTARROW;
        case NSInsertFunctionKey:       return Q3_K_INS;
        case NSDeleteFunctionKey:       return Q3_K_DEL;
        case NSHomeFunctionKey:         return Q3_K_HOME;
        case NSEndFunctionKey:          return Q3_K_END;
        case NSPageUpFunctionKey:       return Q3_K_PGUP;
        case NSPageDownFunctionKey:     return Q3_K_PGDN;
        case NSPauseFunctionKey:        return Q3_K_PAUSE;
        case '\r':                      return Q3_K_ENTER;
        case 3:                         return Q3_K_KP_ENTER;
        case '\t': case 25:             return Q3_K_TAB;        // Tab, Shift-Tab
        case 27:                        return Q3_K_ESCAPE;
        case 8: case 127:               return Q3_K_BACKSPACE;
        default:
            break;
    }
    if (c >= NSF1FunctionKey && c <= NSF15FunctionKey) {
        return Q3_K_F1 + (c - NSF1FunctionKey);
    }
    // the rest as IN_TranslateSDLToQ3Key leaves them: the character, lower case
    if (c >= 'A' && c <= 'Z') return c - 'A' + 'a';
    if (c >= 32 && c < 127) return c;
    return 0;
}

@implementation UDMenuView {
    NSTrackingRectTag _trackingTag;
    NSEventModifierFlags _modifiers;
    UDGuiGLView *_glView;
    NSImage *_picture;
    UDOverlay *_overlay;
}

- (UDOverlay *)overlay {
    return _overlay;
}

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        [self _setUpGL];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    self = [super initWithCoder:coder];
    if (self) {
        [self _setUpGL];
    }
    return self;
}

/// The GL view over the whole view, if there is GL.
- (void)_setUpGL {
    _glView = [UDGuiGLView viewWithFrame:self.bounds];
    if (_glView == nil) return;
    _glView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self addSubview:_glView];
}

- (BOOL)drawsWithGL {
    return _glView != nil;
}

- (NSView *)glView {
    return _glView;
}

- (void)setPlayer:(UDMenuPlayer *)player {
    _player = player;
    // with GL, its triangles are enough
    player.drawsPicture = _glView == nil;
}

- (void)showFrame {
    UDMenuPlayer *player = self.player;
    [self _renderOverlay];
    if (_glView == nil) {
        _picture = player.frame;
        self.needsDisplay = YES;
        return;
    }
    _glView.pictureSize = player.renderer.screenSize;
    _glView.guiRect = self.screenRect;
    _glView.overlay = _overlay;
    _glView.triangles = player.triangles;
}

- (void)setCanvas:(UDMenuCanvas *)canvas {
    _canvas = canvas;
    [self showFrame];
    [self.window invalidateCursorRectsForView:self];
}

#pragma mark - The cursor

/// The game draws its own cursor over the running menus: the system's
/// hidden there. Designing, the arrow.
- (void)resetCursorRects {
    if (self.canvas != nil) return;
    static NSCursor *none;
    if (none == nil) {
        NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(16, 16)];
        none = [[NSCursor alloc] initWithImage:image hotSpot:NSZeroPoint];
    }
    [self addCursorRect:self.screenRect cursor:none];
}

#pragma mark - Edit, designing

/// @a action, the design target's, sent to it.
- (void)_sendDesign:(SEL)action {
    id target = self.designTarget;
    if (self.canvas == nil || target == nil) return;
    [NSApp sendAction:action to:target from:self];
}

- (IBAction)cut:(id)sender      { [self _sendDesign:@selector(cutItems:)]; }
- (IBAction)copy:(id)sender     { [self _sendDesign:@selector(copyItems:)]; }
- (IBAction)paste:(id)sender    { [self _sendDesign:@selector(pasteItems:)]; }
- (IBAction)delete:(id)sender   { [self _sendDesign:@selector(deleteItems:)]; }

- (BOOL)validateMenuItem:(NSMenuItem *)item {
    static const struct { const char *edit, *design; } pairs[] = {
        { "cut:", "cutItems:" }, { "copy:", "copyItems:" }, { "paste:", "pasteItems:" }, { "delete:", "deleteItems:" },
    };
    for (size_t i = 0; i < sizeof(pairs) / sizeof(pairs[0]); i++) {
        if (sel_isEqual(item.action, sel_registerName(pairs[i].edit))) {
            id target = self.designTarget;
            if (self.canvas == nil || target == nil) return NO;
            SEL design = sel_registerName(pairs[i].design);
            if ([target respondsToSelector:@selector(validateDesignAction:)]) {
                return ((BOOL (*)(id, SEL, SEL))[target methodForSelector:@selector(validateDesignAction:)])(target, @selector(validateDesignAction:), design);
            }
            return YES;
        }
    }
    return YES;
}

- (NSMenu *)menuForEvent:(NSEvent *)event {
    return self.canvas ? self.designMenu : [super menuForEvent:event];
}

/// The canvas drawn into the overlay where the screen now is.
- (void)_renderOverlay {
    UDMenuCanvas *canvas = self.canvas;
    if (canvas == nil) {
        _overlay = nil;
        return;
    }
    if (_overlay == nil) _overlay = [[UDOverlay alloc] init];
    [_overlay clear];
    NSRect rect = self.screenRect;
    canvas.scale = (float)self.scale;
    [canvas renderInto:_overlay originX:(float)NSMinX(rect) y:(float)NSMinY(rect) scale:(float)self.scale];
}

- (BOOL)isFlipped {
    return YES;
}

- (BOOL)isOpaque {
    return YES;
}

- (BOOL)acceptsFirstResponder {
    return YES;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    return YES;
}

#pragma mark - Geometry

- (CGFloat)scale {
    NSRect bounds = self.bounds;
    CGFloat scale = MIN(NSWidth(bounds) / UDMenuScreenWidth, NSHeight(bounds) / UDMenuScreenHeight);
    return scale > 0 ? scale : 1;
}

- (NSRect)screenRect {
    NSRect bounds = self.bounds;
    CGFloat scale = self.scale;
    NSSize size = NSMakeSize(UDMenuScreenWidth * scale, UDMenuScreenHeight * scale);
    return NSMakeRect(floor(NSMidX(bounds) - size.width / 2), floor(NSMidY(bounds) - size.height / 2), size.width, size.height);
}

- (NSPoint)screenPointFromView:(NSPoint)point {
    NSRect rect = self.screenRect;
    CGFloat scale = self.scale;
    return NSMakePoint((point.x - NSMinX(rect)) / scale, (point.y - NSMinY(rect)) / scale);
}

- (void)setFrameSize:(NSSize)size {
    [super setFrameSize:size];
    [self _resetTracking];
    _glView.guiRect = self.screenRect;
    if (self.canvas) [self showFrame];      // the overlay where the screen is
}

#pragma mark - Drawing

- (void)drawRect:(NSRect)dirtyRect {
    [[NSColor blackColor] setFill];
    NSRectFill(NSIntersectionRect(dirtyRect, self.bounds));
    if (_picture != nil) {
        [_picture drawInRect:self.screenRect fromRect:NSZeroRect operation:UDCompositeCopy fraction:1 respectFlipped:YES hints:nil];
    }
    [self _drawOverlay];
}

/// The overlay in software (UDGuiView's): its triangles filled, its lines
/// a point wide.
- (void)_drawOverlay {
    UDOverlay *overlay = _glView == nil ? _overlay : nil;
    if (overlay == nil) return;
    const UDOverlayVertex *t = overlay.triangleVertices;
    for (NSUInteger i = 0; i + 2 < overlay.triangleVertexCount; i += 3) {
        [[NSColor colorWithDeviceRed:t[i].r green:t[i].g blue:t[i].b alpha:t[i].a] setFill];
        NSBezierPath *path = [NSBezierPath bezierPath];
        [path moveToPoint:NSMakePoint(t[i].x, t[i].y)];
        [path lineToPoint:NSMakePoint(t[i + 1].x, t[i + 1].y)];
        [path lineToPoint:NSMakePoint(t[i + 2].x, t[i + 2].y)];
        [path closePath];
        [path fill];
    }
    const UDOverlayVertex *l = overlay.lineVertices;
    for (NSUInteger i = 0; i + 1 < overlay.lineVertexCount; i += 2) {
        [[NSColor colorWithDeviceRed:l[i].r green:l[i].g blue:l[i].b alpha:l[i].a] setStroke];
        NSBezierPath *path = [NSBezierPath bezierPath];
        path.lineWidth = 1;
        [path moveToPoint:NSMakePoint(l[i].x + 0.5, l[i].y + 0.5)];
        [path lineToPoint:NSMakePoint(l[i + 1].x + 0.5, l[i + 1].y + 0.5)];
        [path stroke];
    }
}

#pragma mark - The mouse

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self.window setAcceptsMouseMovedEvents:YES];
    [self _resetTracking];
}

- (void)_resetTracking {
    if (_trackingTag) {
        [self removeTrackingRect:_trackingTag];
        _trackingTag = 0;
    }
    if (self.window != nil) {
        _trackingTag = [self addTrackingRect:self.bounds owner:self userData:NULL assumeInside:NO];
    }
}

- (void)_moveMouse:(NSEvent *)event {
    if (self.canvas) return;
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    [self.player moveMouseTo:[self screenPointFromView:point]];
}

- (NSPoint)_screenPointOf:(NSEvent *)event {
    return [self screenPointFromView:[self convertPoint:event.locationInWindow fromView:nil]];
}

- (void)mouseMoved:(NSEvent *)event         { [self _moveMouse:event]; }

- (void)mouseDragged:(NSEvent *)event {
    UDMenuCanvas *canvas = self.canvas;
    if (canvas == nil) {
        [self _moveMouse:event];
        return;
    }
    NSPoint point = [self _screenPointOf:event];
    [canvas mouseDragToX:(float)point.x y:(float)point.y];
    [self showFrame];
}
- (void)rightMouseDragged:(NSEvent *)event  { [self _moveMouse:event]; }
- (void)otherMouseDragged:(NSEvent *)event  { [self _moveMouse:event]; }

- (void)_button:(int)key event:(NSEvent *)event down:(BOOL)down {
    if (self.canvas) return;            // designing: the left button's alone
    if (down) {
        [self.window makeFirstResponder:self];
    }
    [self _moveMouse:event];
    [self.player key:key down:down];
}

- (void)mouseDown:(NSEvent *)event {
    UDMenuCanvas *canvas = self.canvas;
    if (canvas == nil) {
        [self _button:Q3_K_MOUSE1 event:event down:YES];
        return;
    }
    [self.window makeFirstResponder:self];
    NSPoint point = [self _screenPointOf:event];
    NSEventModifierFlags flags = event.modifierFlags;
    [canvas mouseDownAtX:(float)point.x y:(float)point.y shift:(flags & NSEventModifierFlagShift) != 0
                   below:(flags & NSEventModifierFlagOption) != 0];
    [self showFrame];
}

- (void)mouseUp:(NSEvent *)event {
    UDMenuCanvas *canvas = self.canvas;
    if (canvas == nil) {
        [self _button:Q3_K_MOUSE1 event:event down:NO];
        return;
    }
    [canvas mouseUp];
    [self showFrame];
}
- (void)rightMouseDown:(NSEvent *)event {
    UDMenuCanvas *canvas = self.canvas;
    if (canvas == nil) {
        [self _button:Q3_K_MOUSE2 event:event down:YES];
        return;
    }
    // the window under it selected, unless it is (rvGEWorkspace's HandleRButtonDown)
    NSPoint point = [self _screenPointOf:event];
    UDMenuWindow *under = [canvas windowsAtX:(float)point.x y:(float)point.y].firstObject;
    if (under && [canvas.selection indexOfObjectIdenticalTo:under] == NSNotFound) {
        [canvas select:@[under]];
        [self showFrame];
    }
    [super rightMouseDown:event];
}
- (void)rightMouseUp:(NSEvent *)event    { [self _button:Q3_K_MOUSE2 event:event down:NO]; }
- (void)otherMouseDown:(NSEvent *)event  { [self _button:Q3_K_MOUSE3 event:event down:YES]; }
- (void)otherMouseUp:(NSEvent *)event    { [self _button:Q3_K_MOUSE3 event:event down:NO]; }

- (void)scrollWheel:(NSEvent *)event {
    if (self.canvas) return;
    CGFloat delta = event.deltaY;
    if (delta == 0) return;
    // a wheel notch is a key pressed and let go (IN_ProcessEvents')
    int key = delta > 0 ? Q3_K_MWHEELUP : Q3_K_MWHEELDOWN;
    [self.player key:key down:YES];
    [self.player key:key down:NO];
}

#pragma mark - Keys

- (void)keyDown:(NSEvent *)event {
    if (event.modifierFlags & NSEventModifierFlagCommand) {
        [super keyDown:event];      // the menus'
        return;
    }
    if (self.canvas) {
        [self _designKey:event];
        return;
    }
    int key = UDMenuKeyForEvent(event);
    if (key != 0) {
        [self.player key:key down:YES];
    }
    // ioq3 types Backspace as Ctrl-H; the text a key types, its characters
    if (key == Q3_K_BACKSPACE) {
        [self.player character:'h' - 'a' + 1];
        return;
    }
    NSString *text = event.characters ?: @"";
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if (c >= 32 && c != 127 && c <= 0xFF) {
            [self.player character:c];
        }
    }
}

/// rvGEWorkspace::HandleKeyDown's: the arrows nudge the selection a point
/// (shift sizes it).
- (void)_designKey:(NSEvent *)event {
    NSString *characters = event.charactersIgnoringModifiers;
    unichar c = characters.length ? [characters characterAtIndex:0] : 0;
    float x = 0, y = 0;
    switch (c) {
        case NSLeftArrowFunctionKey:    x = -1; break;
        case NSRightArrowFunctionKey:   x = 1; break;
        case NSUpArrowFunctionKey:      y = -1; break;
        case NSDownArrowFunctionKey:    y = 1; break;
        case '\t': case 25:            // Tab, Shift-Tab (backtab)
            [self.canvas selectNextItem:c == '\t' && !(event.modifierFlags & NSEventModifierFlagShift)];
            [self showFrame];
            return;
        case 8: case 127: case NSDeleteFunctionKey:
            [self delete:self];
            return;
        default:
            [super keyDown:event];
            return;
    }
    [self.canvas nudgeX:x y:y size:(event.modifierFlags & NSEventModifierFlagShift) != 0];
    [self showFrame];
}

- (void)keyUp:(NSEvent *)event {
    if (self.canvas) return;
    int key = UDMenuKeyForEvent(event);
    if (key != 0) {
        [self.player key:key down:NO];
    }
}

- (void)flagsChanged:(NSEvent *)event {
    NSEventModifierFlags flags = event.modifierFlags;
    if (self.canvas) {
        _modifiers = flags;
        return;
    }
    static const struct { NSEventModifierFlags flag; int key; } keys[] = {
        { NSEventModifierFlagShift, Q3_K_SHIFT },
        { NSEventModifierFlagControl, Q3_K_CTRL },
        { NSEventModifierFlagOption, Q3_K_ALT },
    };
    for (size_t i = 0; i < sizeof(keys) / sizeof(keys[0]); i++) {
        BOOL was = (_modifiers & keys[i].flag) != 0, is = (flags & keys[i].flag) != 0;
        if (was != is) {
            [self.player key:keys[i].key down:is];
        }
    }
    _modifiers = flags;
}

@end
