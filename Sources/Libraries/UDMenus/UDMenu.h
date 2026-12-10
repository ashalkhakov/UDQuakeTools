/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenu.h — the games' menuDef_t, with Menu_Parse and its keywords'
 * functions (ioq3's code/ui/ui_shared.c; what iortcw's and OpenJK's add,
 * and where theirs differ, UDMenuDialect's): a menu file's "menudef { … }".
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
    // RTCW's
    NSString *_Nullable onKey[UD_MAX_MENU_KEYS];    // execs commands when a key is pressed
    NSString *_Nullable onROQDone;      // callback for roqs played from menus (single player's)
    // Jedi Academy's
    NSString *_Nullable onAccept;       // run when menu is closed with acceptance
    int descX;                          // X position of description
    int descY;                          // Y position of description
    float descColor[4];                 // description text color for items
    int descAlignment;                  // description's alignment
    float descScale;                    // description's scale
    int descTextStyle;                  // single player's
    float appearanceIncrement;
    int appearanceTime;                 // when the next appearance_slot's items show
    int appearanceCnt;                  // how many slots show
}

/// Menu_Init: the display's fades (DC->Assets'), no item at the cursor;
/// read and run as @a dialect's.
- (instancetype)initWithAssets:(UDMenuAssets *)assets dialect:(UDMenuDialect *)dialect;
/// Team Arena's.
- (instancetype)initWithAssets:(UDMenuAssets *)assets;

@property (nonatomic, readonly) UDMenuDialect *dialect;
/// Whether its dialect is one of @a dialects.
- (BOOL)is:(UDMenuDialects)dialects;

/// The display's assets, whose font the first menu's "font" registers.
@property (nonatomic, readonly) UDMenuAssets *assets;

/// items[] (itemCount of them): at most its dialect's MAX_MENUITEMS.
@property (nonatomic, readonly) NSMutableArray<UDMenuItem *> *items;

/// Menu_Parse: "{ keyword value … }" from @a src.
- (BOOL)parse:(UDMenuSource *)src;
/// Menu_PostParse: a full screen menu is 640×480 at 0, 0; its items placed.
- (void)postParse;
/// Menu_UpdatePosition: its items placed in it.
- (void)updatePosition;

@end

NS_ASSUME_NONNULL_END
