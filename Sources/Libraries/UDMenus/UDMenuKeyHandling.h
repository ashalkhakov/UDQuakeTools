/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuKeyHandling.h — the keys and clicks Team Arena's menus take (ioq3's
 * ui_shared.c): the menu with the focus given the key (Menu_HandleKey), its
 * item given it first (Item_HandleKey: a list box scrolled, a yes/no or a
 * multi or a slider set, a text field edited, a bind item waiting for its
 * key), else the cursor moved, the item's action run, the menu's onESC.
 * Keys are UDMenuKeyCodes.h's.
 */

#import <Foundation/Foundation.h>
#import "UDMenuItem.h"
#import "UDMenu.h"
#import "UDMenuDisplay.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDMenuItem (UDMenuKeyHandling)

/// Item_HandleKey: the mouse captured where a button is pressed on a
/// scroll bar or a slider (and released on the next key), then the key
/// taken by its type; NO where it did not take it.
- (BOOL)handleKey:(int)key down:(BOOL)down display:(UDMenuDisplay *)dc;
/// Item_Action: its action script run.
- (void)runAction:(UDMenuDisplay *)dc;
/// Item_ListBox_HandleKey: the list scrolled or its cursor moved (where the
/// mouse is on it and it has the focus, or @a force).
- (BOOL)listBoxHandleKey:(int)key down:(BOOL)down force:(BOOL)force display:(UDMenuDisplay *)dc;
/// Item_TextField_HandleKey: its cvar's text edited; NO where the editing
/// ends (Enter, Escape, a character a numeric field does not take).
- (BOOL)textFieldHandleKey:(int)key display:(UDMenuDisplay *)dc;
/// Item_Slider_OverSlider: WINDOW_LB_THUMB where the point is on its thumb.
- (int)sliderOverX:(float)x y:(float)y display:(UDMenuDisplay *)dc;

@end

@interface UDMenu (UDMenuKeyHandling)

/// Menu_HandleKey
- (void)handleKey:(int)key down:(BOOL)down display:(UDMenuDisplay *)dc;
/// Menu_SetPrevCursorItem, Menu_SetNextCursorItem: the focus moved to the
/// item before (after) the cursor's that takes it; that item, nil for none.
- (nullable UDMenuItem *)setPrevCursorItem:(UDMenuDisplay *)dc;
- (nullable UDMenuItem *)setNextCursorItem:(UDMenuDisplay *)dc;
/// Menus_HandleOOBClick: a click outside it (where it closes on one, it
/// closes; a menu with an item under the mouse is opened and given it).
- (void)handleOutOfBoundsClick:(int)key down:(BOOL)down display:(UDMenuDisplay *)dc;
/// Menu_OverActiveItem: whether the point is on an item of it that takes
/// the mouse.
- (BOOL)overActiveItemX:(float)x y:(float)y display:(UDMenuDisplay *)dc;

@end

@interface UDMenuDisplay (UDMenuKeyHandling)

/// A key pressed or released, as the module takes it: the UI's
/// (_UI_KeyEvent: Escape closes every menu where none is full screen, else
/// the focused menu handles it), the cgame's (CG_KeyEvent's
/// Display_HandleKey: the menu under the mouse, else the focused one).
- (void)keyEvent:(int)key down:(BOOL)down;
/// Display_HandleKey
- (void)handleKey:(int)key down:(BOOL)down x:(float)x y:(float)y;
/// Display_CaptureItem: the first menu the point is in.
- (nullable UDMenu *)menuAtX:(float)x y:(float)y;
/// Menus_AnyFullScreenVisible
@property (nonatomic, readonly) BOOL anyFullScreenVisible;
/// Display_VisibleMenuCount
@property (nonatomic, readonly) int visibleMenuCount;

@end

NS_ASSUME_NONNULL_END
