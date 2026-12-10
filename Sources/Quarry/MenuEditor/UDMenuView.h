/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuView.h — Team Arena's menus running on screen: the player's frame,
 * the 640 × 480 screen fitted to the view (its aspect kept, black around
 * it), drawn with GL (a UDGuiGLView over it) or, where there is no GL, the
 * player's software picture; the view's mouse and keys sent to the player
 * as ioq3 sends them (its SDL input: a key event, and the character it
 * types as a character event; Backspace both K_BACKSPACE and Ctrl-H).
 */

#import <AppKit/AppKit.h>

@class UDMenuPlayer, UDMenuCanvas, UDOverlay;

NS_ASSUME_NONNULL_BEGIN

@interface UDMenuView : NSView

@property (nonatomic, weak, nullable) UDMenuPlayer *player;

/// Whether the frames are drawn with GL; the GL view, when they are.
@property (nonatomic, readonly) BOOL drawsWithGL;
@property (nonatomic, strong, readonly, nullable) NSView *glView;

/// The player's last frame shown (and, designing, the canvas over it).
- (void)showFrame;

/// Designing: the canvas the mouse and the arrows edit instead of the
/// menus being run, drawn over them. Nil, and they run.
@property (nonatomic, weak, nullable) UDMenuCanvas *canvas;
/// What was last drawn over the menus (the canvas's selection), in the
/// view's points; nil when not designing.
@property (nonatomic, strong, readonly, nullable) UDOverlay *overlay;

/// The screen in the view (its points, y down), and its scale.
@property (nonatomic, readonly) NSRect screenRect;
@property (nonatomic, readonly) CGFloat scale;
/// A point of the view on the screen (y down).
- (NSPoint)screenPointFromView:(NSPoint)point;

@end

/// The key (UDMenuKeyCodes.h's) for a key event's key; 0 when it has none.
int UDMenuKeyForEvent(NSEvent *event);

NS_ASSUME_NONNULL_END
