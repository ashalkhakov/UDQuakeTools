/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenu.h — Team Arena's menuDef_t, with Menu_Parse and its keyword table
 * (ioq3's code/ui/ui_shared.c): a menu file's "menudef { … }".
 */

#import "UDMenuWindow.h"
#import "UDMenuItem.h"

@class UDMenuAssets;

NS_ASSUME_NONNULL_BEGIN

@interface UDMenu : UDMenuWindow {
@public
    NSString *_Nullable font;           // font
    int fullScreen;                     // covers entire screen
    int fontIndex;
    int cursorItem;                     // which item as the cursor
    int fadeCycle;
    float fadeClamp;
    float fadeAmount;
    NSString *_Nullable onOpen;         // run when the menu is first opened
    NSString *_Nullable onClose;        // run when the menu is closed
    NSString *_Nullable onESC;          // run when the menu is closed
    NSString *_Nullable soundName;      // background loop sound for menu
    float focusColor[4];                // focus color for items
    float disableColor[4];              // focus color for items
}

/// Menu_Init: the display's fades (DC->Assets'), no item at the cursor.
- (instancetype)initWithAssets:(UDMenuAssets *)assets;

/// The display's assets, whose font the first menu's "font" registers.
@property (nonatomic, readonly) UDMenuAssets *assets;

/// items[] (itemCount of them): at most UD_MAX_MENUITEMS.
@property (nonatomic, readonly) NSMutableArray<UDMenuItem *> *items;

/// Menu_Parse: "{ keyword value … }" from @a src.
- (BOOL)parse:(UDMenuSource *)src;
/// Menu_PostParse: a full screen menu is 640×480 at 0, 0; its items placed.
- (void)postParse;
/// Menu_UpdatePosition: its items placed in it.
- (void)updatePosition;

@end

NS_ASSUME_NONNULL_END
