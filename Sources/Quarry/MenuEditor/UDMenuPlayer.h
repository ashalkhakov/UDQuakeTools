/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuPlayer.h — a menu file of Team Arena's run as the game runs it: the
 * game's configs run as it starts (default.cfg, q3config.cfg: the keys a
 * bind item shows, the cvars), the menus of the list it is in loaded as
 * the UI loads ui/menus.txt or
 * ui/ingame.txt (or the cgame ui/hud.txt), its own menus read from its text
 * as it is being edited, one of them opened (its onOpen run), then frames
 * drawn as time goes on, the mouse and the keys given to the menus.
 */

#import <AppKit/AppKit.h>

@class UDGameWorkspace, UDMenuDisplay, UDMenuRenderer, UDTriangleList;

NS_ASSUME_NONNULL_BEGIN

@interface UDMenuPlayer : NSObject

/// A player of @a workspace's menus, its clock running (a frame each 1/60 s).
- (instancetype)initWithWorkspace:(nullable UDGameWorkspace *)workspace;

@property (nonatomic, strong, readonly, nullable) UDMenuDisplay *display;
@property (nonatomic, strong, readonly) UDMenuRenderer *renderer;

/// @a qpath's menus loaded with the list they are in, from @a text (the
/// file's own for nil); the menu of @a menuName opened (the file's first
/// menu for nil, or one not there), at the time it is at. Whether the text
/// has a menu.
- (BOOL)loadText:(nullable NSString *)text path:(NSString *)qpath menu:(nullable NSString *)menuName;
/// The list the file is in (ui/menus.txt, ui/ingame.txt, ui/hud.txt), nil
/// for none (its menus loaded after menus.txt's then).
@property (nonatomic, copy, readonly, nullable) NSString *listFile;
/// The names of the file's menus, in its order.
@property (nonatomic, copy, readonly) NSArray<NSString *> *menuNames;
/// The menu opened (the UI's), nil for none (the cgame's HUD: all painted).
@property (nonatomic, copy, readonly, nullable) NSString *openMenuName;
/// The menus closed, @a name's opened (Menus_CloseAll, Menus_OpenByName).
- (void)openMenuNamed:(NSString *)name;
/// Loaded again as it was (as edited since), its time 0 again.
- (void)restart;
/// @a text the file's as its menus have been edited to (a keyword at a
/// time, UDMenuEditing): not read again, but what -restart reads; its
/// menus' names as the display has them now.
- (void)keepText:(NSString *)text;

/// What loading the file said: each problem's line (1-based), message and
/// whether it is an error, as dictionaries ("line", "message", "error").
@property (nonatomic, copy, readonly) NSArray<NSDictionary *> *diagnostics;

/// Whether the game's cursor is drawn over the menus (as the UI draws it
/// while they have the keys); YES at first.
@property (nonatomic) BOOL drawsCursor;

/// Whether the clock runs; the time, in milliseconds since it loaded.
@property (nonatomic) BOOL playing;
@property (nonatomic, readonly) int time;
/// A frame at @a time milliseconds drawn now (the clock moved there).
- (void)renderFrameAt:(int)time;

/// The last frame's triangles; its picture, drawn in software, where
/// @a drawsPicture (no GL to draw the triangles with).
@property (nonatomic, strong, readonly, nullable) UDTriangleList *triangles;
@property (nonatomic) BOOL drawsPicture;
@property (nonatomic, strong, readonly, nullable) NSImage *frame;
/// Told after each frame (target-action; the sender is the player).
@property (nonatomic, weak, nullable) id target;
@property (nonatomic, nullable) SEL action;

/// The mouse at @a point, on the 640 × 480 screen (_UI_MouseEvent's
/// clamping, Display_MouseMove).
- (void)moveMouseTo:(NSPoint)point;
/// A key (UDMenuKeyCodes.h's) pressed or let go; a character typed (the
/// key event of the character with Q3_K_CHAR_FLAG, CL_CharEvent's).
- (void)key:(int)key down:(BOOL)down;
- (void)character:(unichar)character;

@end

NS_ASSUME_NONNULL_END
