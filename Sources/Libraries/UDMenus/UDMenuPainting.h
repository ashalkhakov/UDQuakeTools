/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuPainting.h — how a menu, its windows and its items paint (ioq3's
 * ui_shared.c: Window_Paint, Item_Paint and the type's paint it calls,
 * Menu_Paint), through the display context.
 */

#import <Foundation/Foundation.h>
#import "UDMenuWindow.h"
#import "UDMenuItem.h"
#import "UDMenu.h"
#import "UDQShared.h"

@class UDMenuDisplay;

NS_ASSUME_NONNULL_BEGIN

@interface UDMenuWindow (UDMenuPainting)

/// Fade: its fade (a color's alpha @a f) taken a step every @a offsetTime
/// milliseconds while it fades in or out; with @a bFlags, its flags too.
- (void)fade:(float *)f clamp:(float)clamp offsetTime:(int)offsetTime flags:(BOOL)bFlags
      amount:(float)fadeAmount display:(UDMenuDisplay *)dc;
/// Window_Paint: its style's background and its border.
- (void)paint:(UDMenuDisplay *)dc fadeAmount:(float)fadeAmount fadeClamp:(float)fadeClamp fadeCycle:(float)fadeCycle;
/// ToWindowCoords: a point in it on the screen.
- (void)toWindowCoordsX:(float *)x y:(float *)y;

@end

@interface UDMenuItem (UDMenuPainting)

/// Item_Paint: its effects stepped (orbiting, a transition), then, where it
/// is visible, its window and what its type paints.
- (void)paint:(UDMenuDisplay *)dc;
/// The same, its effects stepped without drawing where @a draw is NO
/// (Jedi Academy's items waiting for their appearance slot): whether it
/// would paint (it is visible).
- (BOOL)paint:(UDMenuDisplay *)dc draw:(BOOL)draw;
/// Item_EnableShowViaCvar: whether its cvarTest's value enables it (or
/// shows it) by its enableCvar list, for the flag @a flag (CVAR_ENABLE,
/// CVAR_SHOW).
- (BOOL)enableShowViaCvar:(int)flag display:(UDMenuDisplay *)dc;
/// Item_Multi_Setting: the name of its cvar's value, "" for none.
- (NSString *)multiSetting:(UDMenuDisplay *)dc;
/// Item_ListBox_MaxScroll, Item_ListBox_ThumbPosition, Item_ListBox_ThumbDrawPosition
- (int)listBoxMaxScroll:(UDMenuDisplay *)dc;
- (int)listBoxThumbPosition:(UDMenuDisplay *)dc;
- (int)listBoxThumbDrawPosition:(UDMenuDisplay *)dc;
/// Item_Slider_ThumbPosition
- (float)sliderThumbPosition:(UDMenuDisplay *)dc;

@end

@interface UDMenu (UDMenuPainting)

/// Menu_Paint: where it is visible (or @a forcePaint), its background, its
/// window and its items.
- (void)paint:(UDMenuDisplay *)dc force:(BOOL)forcePaint;

@end

/// String_Parse: COM_ParseExt( p, qfalse )'s token, nil where it is empty.
NSString *_Nullable UD_String_Parse(const char *_Nullable *_Nonnull p);

NS_ASSUME_NONNULL_END
