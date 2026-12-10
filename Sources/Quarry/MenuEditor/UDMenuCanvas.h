/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuCanvas.h — a Team Arena menu designed: its items (and the menu)
 * selected, moved and sized with the mouse, as the GUI editor's workspace
 * does it to a GUI's windows (rvGEWorkspace's HandleLButtonDown,
 * HandleMouseMove, HandleLButtonUp; rvGESelectionMgr's hit test and
 * drawing, its eight handles): a click selects the topmost item there
 * (shift adds or takes it off, Option the one below), the selection or a
 * handle dragged moves or sizes it. A drag changes the windows' rects as
 * it goes (Item_UpdatePosition, the menu painting them so); let go, the
 * target is told which it changed, their "rect" for it to write.
 *
 * Its points are the screen's (640 × 480, y down); a handle is
 * GUIED_GRABSIZE of the view's points, which the scale given makes the
 * screen's.
 */

#import <Foundation/Foundation.h>
#import "UDMenuDefs.h"
#import "rvGESelectionMgr.h"

@class UDMenu, UDMenuWindow, UDOverlay;

NS_ASSUME_NONNULL_BEGIN

@interface UDMenuCanvas : NSObject

/// The menu designed (the open one); set, the selection cleared.
@property (nonatomic, weak, nullable) UDMenu *menu;

/// The windows selected, the first the one the inspector shows.
@property (nonatomic, copy, readonly) NSArray<UDMenuWindow *> *selection;
- (void)select:(NSArray<UDMenuWindow *> *)windows;
/// @a window taken for @a old where it is selected (a window read again).
- (void)replace:(UDMenuWindow *)old with:(UDMenuWindow *)window;

/// The view's points to the screen's: what a handle's size is divided by.
@property (nonatomic) float scale;

/// The menu's windows under ( @a x, @a y ), the topmost first (the items
/// in the reverse of the order they are painted, the hidden ones too), the
/// menu last.
- (NSArray<UDMenuWindow *> *)windowsAtX:(float)x y:(float)y;
/// rvGESelectionMgr::HitTest: what ( @a x, @a y ) is over of the selection.
- (rvGEHitTest)hitTestX:(float)x y:(float)y;
/// The rect around the selection, on the screen.
- (UDMenuRect)selectionRect;

/// HandleLButtonDown: a selection made or a drag begun; @a below, the
/// window under the one selected there chosen.
- (void)mouseDownAtX:(float)x y:(float)y shift:(BOOL)shift below:(BOOL)below;
/// HandleMouseMove: the drag on (to whole points).
- (void)mouseDragToX:(float)x y:(float)y;
/// HandleLButtonUp: the drag over; the target told if it changed a window.
- (void)mouseUp;
/// What a drag is doing (HT_NONE for none).
@property (nonatomic, readonly) rvGEHitTest dragType;

/// Tab, Shift-Tab: the item after (before) the first selected selected,
/// the first (last) after the last (first), or where none is.
- (void)selectNextItem:(BOOL)forward;

/// The arrows' nudge (rvGEWorkspace's AddModifierMoveNudge and, @a size,
/// AddModifierSizeNudge): the selection moved or sized by ( @a x, @a y );
/// the target told.
- (void)nudgeX:(float)x y:(float)y size:(BOOL)size;

/// The windows the last drag or nudge changed (their rects set already),
/// and whether it moved them ("Move") or sized them ("Size").
@property (nonatomic, copy, readonly) NSArray<UDMenuWindow *> *changedWindows;
@property (nonatomic, readonly) BOOL changeSized;
/// Told after a drag or a nudge changed windows, and after the selection
/// changed (target-action; the sender is the canvas).
@property (nonatomic, weak, nullable) id target;
@property (nonatomic, nullable) SEL action;
@property (nonatomic, nullable) SEL selectionAction;

/// rvGESelectionMgr::Render, and every item's outline faintly (a menu's
/// items are often not drawn): into @a overlay, a point of the screen at
/// @a origin + point × @a scale (the view's points).
- (void)renderInto:(UDOverlay *)overlay originX:(float)originX y:(float)originY scale:(float)scale;

@end

NS_ASSUME_NONNULL_END
