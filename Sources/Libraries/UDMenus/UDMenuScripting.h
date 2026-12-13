/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuScripting.h — what Team Arena's menus do as they run (ioq3's
 * ui_shared.c): their scripts (Item_RunScript and commandList's commands),
 * the mouse over their items (Menu_HandleMouseMove: mouse enter and exit
 * scripts, the focus), and the menus opened and closed (Menus_OpenByName,
 * Menus_CloseByName).
 */

#import <Foundation/Foundation.h>
#import "UDMenuItem.h"
#import "UDMenu.h"
#import "UDMenuDisplay.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDMenuItem (UDMenuScripting)

/// Item_RunScript: @a script's commands, run on it, in order ("; " between
/// them); a command commandList lacks is the game's (DC->runScript).
- (void)runScript:(nullable NSString *)script display:(UDMenuDisplay *)dc;
/// Item_SetFocus: the focus taken (where it may take it), its onFocus run;
/// NO where it did not.
- (BOOL)setFocusX:(float)x y:(float)y display:(UDMenuDisplay *)dc;
/// Item_MouseEnter, Item_MouseLeave: its mouse scripts.
- (void)mouseEnterX:(float)x y:(float)y display:(UDMenuDisplay *)dc;
- (void)mouseLeave:(UDMenuDisplay *)dc;
/// Item_ListBox_OverLB: the part of its scroll bar the point is on
/// (WINDOW_LB_LEFTARROW, …), 0 for none.
- (int)listBoxOverX:(float)x y:(float)y display:(UDMenuDisplay *)dc;

@end

@interface UDMenu (UDMenuScripting)

/// Menu_FindItemByName: its item of @a name (case ignored).
- (nullable UDMenuItem *)itemNamed:(NSString *)name;
/// Menu_ItemsMatchingGroup's: its items of @a name, by name or group.
- (NSArray<UDMenuItem *> *)itemsMatchingGroup:(NSString *)name;
/// Menu_GetFocusedItem
@property (nonatomic, readonly, nullable) UDMenuItem *focusedItem;
/// Menu_ClearFocus: no item has the focus (each one's leaveFocus run); the
/// one that had it.
- (nullable UDMenuItem *)clearFocus:(UDMenuDisplay *)dc;
/// Menu_HandleMouseMove: the mouse at @a x @a y over its items.
- (void)handleMouseMoveX:(float)x y:(float)y display:(UDMenuDisplay *)dc;
/// Menu_RunCloseScript: its onClose, where it is visible.
- (void)runCloseScript:(UDMenuDisplay *)dc;

@end

@interface UDMenuDisplay (UDMenuScripting)

/// Menus_Activate: @a menu visible, focused, its onOpen run.
- (void)activateMenu:(UDMenu *)menu;
/// Menus_OpenByName (Menus_ActivateByName): the menu of @a name visible,
/// focused, its onOpen run; the others not focused. The menu, nil for none.
- (nullable UDMenu *)openMenuNamed:(NSString *)name;
/// Menus_CloseByName: its onClose run, not visible.
- (void)closeMenuNamed:(NSString *)name;
/// Menus_CloseAll
- (void)closeAll;
/// Menu_GetFocused: the visible menu with the focus.
@property (nonatomic, readonly, nullable) UDMenu *focusedMenu;
/// Display_MouseMove( NULL, x, y ): the mouse moved (DC->cursorx, cursory
/// set): over a popup menu with the focus, else over every menu.
- (void)mouseMoveX:(float)x y:(float)y;

@end

NS_ASSUME_NONNULL_END
