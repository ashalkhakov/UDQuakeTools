/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuView.m
 */

#import "UDMenuView.h"
#import "UDMenuPlayer.h"
#import "UDMenuRenderer.h"
#import "UDMenuKeyCodes.h"
#import "UDGuiGLView.h"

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
    if (_glView == nil) {
        _picture = player.frame;
        self.needsDisplay = YES;
        return;
    }
    _glView.pictureSize = player.renderer.screenSize;
    _glView.guiRect = self.screenRect;
    _glView.triangles = player.triangles;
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
}

#pragma mark - Drawing

- (void)drawRect:(NSRect)dirtyRect {
    [[NSColor blackColor] setFill];
    NSRectFill(NSIntersectionRect(dirtyRect, self.bounds));
    if (_picture == nil) return;
    [_picture drawInRect:self.screenRect fromRect:NSZeroRect operation:UDCompositeCopy fraction:1 respectFlipped:YES hints:nil];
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
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    [self.player moveMouseTo:[self screenPointFromView:point]];
}

- (void)mouseMoved:(NSEvent *)event         { [self _moveMouse:event]; }
- (void)mouseDragged:(NSEvent *)event       { [self _moveMouse:event]; }
- (void)rightMouseDragged:(NSEvent *)event  { [self _moveMouse:event]; }
- (void)otherMouseDragged:(NSEvent *)event  { [self _moveMouse:event]; }

- (void)_button:(int)key event:(NSEvent *)event down:(BOOL)down {
    if (down) {
        [self.window makeFirstResponder:self];
    }
    [self _moveMouse:event];
    [self.player key:key down:down];
}

- (void)mouseDown:(NSEvent *)event       { [self _button:Q3_K_MOUSE1 event:event down:YES]; }
- (void)mouseUp:(NSEvent *)event         { [self _button:Q3_K_MOUSE1 event:event down:NO]; }
- (void)rightMouseDown:(NSEvent *)event  { [self _button:Q3_K_MOUSE2 event:event down:YES]; }
- (void)rightMouseUp:(NSEvent *)event    { [self _button:Q3_K_MOUSE2 event:event down:NO]; }
- (void)otherMouseDown:(NSEvent *)event  { [self _button:Q3_K_MOUSE3 event:event down:YES]; }
- (void)otherMouseUp:(NSEvent *)event    { [self _button:Q3_K_MOUSE3 event:event down:NO]; }

- (void)scrollWheel:(NSEvent *)event {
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

- (void)keyUp:(NSEvent *)event {
    int key = UDMenuKeyForEvent(event);
    if (key != 0) {
        [self.player key:key down:NO];
    }
}

- (void)flagsChanged:(NSEvent *)event {
    NSEventModifierFlags flags = event.modifierFlags;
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
