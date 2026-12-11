/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuDisplay.h — what the games' menus are loaded into: ui_shared.c's
 * Menus[] (ioq3's code/ui/ui_shared.c, iortcw's; Jedi Academy's as
 * docs/specs/jka/menus.md describes them) and the display
 * context's assets (cachedAssets_t), filled as the UI module (ui_main.c:
 * UI_LoadMenus, Load_Menu, UI_ParseMenu, Asset_Parse) or the cgame
 * (cg_main.c: CG_LoadMenus, CG_Load_Menu, CG_ParseMenu, CG_Asset_Parse)
 * of its dialect's game fills them: menus.txt's menus, or hud.txt's.
 */

#import <Foundation/Foundation.h>
#import "UDMenu.h"
#import "UDMenuRendering.h"
#import "idFileAccess.h"

@class UDMenuFontInfo, UDMenuCapture, UDMenuKeyBindings, UDMenuControls;

NS_ASSUME_NONNULL_BEGIN

/// The assets' fonts: Team Arena's textFont, smallFont, bigFont; RTCW's
/// handwritingFont; Jedi Academy's medium font (the text font), small,
/// second small and big fonts.
typedef NS_ENUM(NSInteger, UDMenuFont) {
    UDMenuFontText, UDMenuFontSmall, UDMenuFontBig, UDMenuFontSmall2, UDMenuFontHandwriting,
    UDMenuFontCount,
    UDMenuFontMedium = UDMenuFontText
};

/// cachedAssets_t, what the files say of it: a font, a shader, a sound is
/// its name (and a font its point size), registered where drawn.
@interface UDMenuAssets : NSObject {
@public
    NSString *_Nullable fontName[UDMenuFontCount];
    int fontPointSize[UDMenuFontCount];
    BOOL fontRegistered;
    NSString *_Nullable cursorStr;
    NSString *_Nullable gradientBar;
    NSString *_Nullable menuEnterSound;
    NSString *_Nullable menuExitSound;
    NSString *_Nullable menuBuzzSound;
    NSString *_Nullable itemFocusSound;
    float fadeClamp;
    int fadeCycle;
    float fadeAmount;
    float shadowX;
    float shadowY;
    float shadowColor[4];
    float shadowFadeClamp;
    /// Jedi Academy single player's font list: the fonts the assets and
    /// the menus name, in the order read, each once; an item's font n is
    /// the n-th.
    NSMutableArray<NSString *> *_Nullable listedFonts;
    /// The games' other sounds (Jedi Academy's moveRollSound,
    /// datapadmoveSaberSound1, forceChosenSound…), by keyword.
    NSMutableDictionary<NSString *, NSString *> *_Nullable sounds;
}
/// trap_R_RegisterFont( name, pointSize, &font )
- (void)registerFont:(NSString *)name pointSize:(int)pointSize as:(UDMenuFont)font;
/// Jedi Academy single player's: @a name added to listedFonts, where it
/// is not there (case ignored).
- (void)listFont:(NSString *)name;
@end

@interface UDMenuDisplay : NSObject

/// @a module's of @a dialect's game.
- (instancetype)initWithFileSystem:(id<idFileSystemReading>)fileSystem module:(UDMenuModule)module
                           dialect:(UDMenuDialect *)dialect;
/// Team Arena's.
- (instancetype)initWithFileSystem:(id<idFileSystemReading>)fileSystem module:(UDMenuModule)module;

@property (nonatomic, readonly) UDMenuModule module;
@property (nonatomic, readonly) UDMenuDialect *dialect;
/// Whether its dialect is one of @a dialects.
- (BOOL)is:(UDMenuDialects)dialects;
/// Where its files are read from (and their #includes).
@property (nonatomic, readonly, nullable) id<idFileSystemReading> fileSystem;
@property (nonatomic, readonly) UDMenuAssets *assets;
/// Menus[] (menuCount of them): at most its dialect's MAX_MENUS.
@property (nonatomic, readonly) NSMutableArray<UDMenu *> *menus;
/// What loading printed: errors and warnings, each with its file and line.
@property (nonatomic, readonly) NSMutableArray<UDMenuProblem *> *problems;

/// UI_LoadMenus( menuFile, reset ) or CG_LoadMenus( menuFile ) (which
/// always resets): every menu file @a menuFile's loadMenu sections name.
- (void)loadMenus:(NSString *)menuFile reset:(BOOL)reset;
/// UI_ParseMenu( menuFile ) or CG_ParseMenu: the file's assetGlobalDef and
/// menudefs, added. The menus it added.
- (NSArray<UDMenu *> *)parseMenuFile:(NSString *)menuFile;
/// The same, of @a text: a menu file as it is being edited.
- (NSArray<UDMenu *> *)parseMenuText:(NSData *)text name:(NSString *)menuFile;
/// The menus read from @a menuFile (its name's case ignored), in Menus[]'s
/// order.
- (NSArray<UDMenu *> *)menusOfFile:(NSString *)menuFile;
/// @a menuFile's menus as @a text has them (the file being edited): those
/// read before dropped, the text's parsed in their place in Menus[] (the
/// order they are painted in), after the others where it had none. The
/// menus the text has.
- (NSArray<UDMenu *> *)replaceMenusOfFile:(NSString *)menuFile withText:(NSData *)text;
/// Menu_Reset: no menus.
- (void)reset;
/// Menus_FindByName: the menu of @a name (case ignored), nil for none.
- (nullable UDMenu *)menuNamed:(NSString *)name;

// ---------------------------------------------------------------------------
// The display context (displayContextDef_t): what the menus paint with, as
// the UI module (ui_main.c, ui_atoms.c) or the cgame (cg_main.c, cg_draw.c)
// fills it. The screen is 640 × 480 (xscale, yscale 1, no bias).
// ---------------------------------------------------------------------------

/// The renderer the menus draw with (trap_R_*); nil draws nothing.
@property (nonatomic, strong, nullable) id<UDMenuRendering> renderer;
/// DC->realTime: the time, in milliseconds.
@property (nonatomic) int realTime;
/// DC->cursorx, cursory: the mouse, on the screen.
@property (nonatomic) float cursorX;
@property (nonatomic) float cursorY;

/// trap_Cvar_VariableStringBuffer: the cvar's value, "" for none (its name's
/// case ignored). At first only ui_smallFont's and ui_bigFont's (their
/// cvarTable defaults, 0.25 and 0.4) are set.
- (NSString *)cvarString:(NSString *)name;
/// trap_Cvar_VariableValue: its value, atof's.
- (float)cvarValue:(NSString *)name;
/// trap_Cvar_Set
- (void)setCvar:(NSString *)name value:(NSString *)value;
/// Cvar_FindVar's: whether the cvar has been set.
- (BOOL)hasCvar:(NSString *)name;

/// Com_Printf's: a line of the load's or of a script's, a problem of
/// @a file's (no line).
- (void)print:(NSString *)message file:(NSString *)file isError:(BOOL)isError;

/// Jedi Academy's defer: the rest of a script put off, and the item it
/// runs on (rundeferred runs it).
@property (nonatomic, copy, nullable) NSString *deferredScript;
@property (nonatomic, weak, nullable) UDMenuItem *deferredScriptItem;

/// The client's keys' bindings (cl_keys.c: what the configs bind,
/// UDMenuConsole), and the UI's commands a bind item can be (g_bindings:
/// their keys read from the client's as the UI starts, Controls_GetConfig).
@property (nonatomic, readonly) UDMenuKeyBindings *keyBindings;
@property (nonatomic, readonly) UDMenuControls *controls;

/// DC->registerShaderNoMip: the renderer's handle of @a name (nil for 0),
/// registered once.
- (nullable id)shaderNamed:(nullable NSString *)name;
/// The font of the assets' @a font: registered once (RE_RegisterFont), the
/// font no file gave where the assets name none, or the renderer has none.
- (UDMenuFontInfo *)font:(UDMenuFont)font;

/// DC->setColor (trap_R_SetColor)
- (void)setColor:(nullable const float *)rgba;
/// DC->drawHandlePic (UI_DrawHandlePic): a negative w or h flips the picture.
- (void)drawHandlePicX:(float)x y:(float)y w:(float)w h:(float)h shader:(nullable id)shader;
/// DC->fillRect (UI_FillRect): the white shader in @a color.
- (void)fillRectX:(float)x y:(float)y w:(float)w h:(float)h color:(const float *)color;
/// DC->drawRect (_UI_DrawRect): a border @a size wide in @a color.
- (void)drawRectX:(float)x y:(float)y w:(float)w h:(float)h size:(float)size color:(const float *)color;
/// DC->drawSides, DC->drawTopBottom: in the color set.
- (void)drawSidesX:(float)x y:(float)y w:(float)w h:(float)h size:(float)size;
- (void)drawTopBottomX:(float)x y:(float)y w:(float)w h:(float)h size:(float)size;

/// DC->textWidth, DC->textHeight (Text_Width, Text_Height): @a text in the
/// font its scale picks (RTCW single player's: its @a font, UI_FONT_*; Jedi
/// Academy's: the font its @a font number names, its height the font's
/// point size scaled), its first @a limit characters (0 all; Jedi Academy
/// measures the whole text).
- (int)textWidth:(nullable NSString *)text font:(int)font scale:(float)scale limit:(int)limit;
- (int)textHeight:(nullable NSString *)text font:(int)font scale:(float)scale limit:(int)limit;
/// DC->drawText (Text_Paint, CG_Text_Paint): @a text's baseline at @a x
/// @a y, ^ color codes and @a style's shadow drawn. Jedi Academy's: its top
/// at @a x @a y, @a limit the most pixels (0 none), @a style blinking or
/// dropping a shadow.
- (void)drawTextX:(float)x y:(float)y font:(int)font scale:(float)scale color:(const float *)color text:(nullable NSString *)text
           adjust:(float)adjust limit:(int)limit style:(int)style;
/// DC->drawTextWithCursor (Text_PaintWithCursor; the cgame's draws the text alone)
- (void)drawTextWithCursorX:(float)x y:(float)y font:(int)font scale:(float)scale color:(const float *)color text:(nullable NSString *)text
                  cursorPos:(int)cursorPos cursor:(char)cursor limit:(int)limit style:(int)style;

/// Jedi Academy's: the string of a StringEd reference ("MENUS_PLAY"), the
/// game's English (strings/english/*.str), read when first asked; "" for
/// none.
- (NSString *)stringEdString:(NSString *)reference;
/// @a text as Jedi Academy shows it: an "@" reference its string; as it is
/// otherwise (and in the other games).
- (NSString *)resolvedText:(NSString *)text;

/// The assets' shaders (AssetCache's; DC->whiteShader).
@property (nonatomic, readonly, nullable) id whiteShader;
@property (nonatomic, readonly, nullable) id gradientBar;
@property (nonatomic, readonly, nullable) id scrollBar;
@property (nonatomic, readonly, nullable) id scrollBarArrowUp;
@property (nonatomic, readonly, nullable) id scrollBarArrowDown;
@property (nonatomic, readonly, nullable) id scrollBarArrowLeft;
@property (nonatomic, readonly, nullable) id scrollBarArrowRight;
@property (nonatomic, readonly, nullable) id scrollBarThumb;
@property (nonatomic, readonly, nullable) id sliderBar;
@property (nonatomic, readonly, nullable) id sliderThumb;

/// What of the context is the game's (ui_main.c's state: its game types,
/// servers, players, key bindings), which a menu file alone does not have:
/// every ownerdraw item visible (DC->ownerDrawVisible), drawing nothing of
/// its own (DC->ownerDrawItem) and 0 wide (DC->ownerDrawWidth), its value 0
/// (DC->getValue); every feeder empty (DC->feederCount); the team color
/// not set (UI_GetTeamColor sets none); no cinematic played; no key bound.
- (BOOL)ownerDrawVisible:(int)flags;
- (int)ownerDrawWidth:(int)ownerDraw scale:(float)scale;
- (float)ownerDrawValue:(int)ownerDraw;
- (int)feederCount:(float)feederID;
/// DC->feederItemImage, DC->feederItemText (its optional image a handle, or
/// nil for none: the engine's -1)
- (nullable id)feederItemImage:(float)feederID index:(int)index;
- (nullable NSString *)feederItemText:(float)feederID index:(int)index column:(int)column optionalImage:(id _Nullable *_Nonnull)handle;
- (void)ownerDrawItemX:(float)x y:(float)y w:(float)w h:(float)h textX:(float)textX textY:(float)textY
             ownerDraw:(int)ownerDraw flags:(int)ownerDrawFlags align:(int)align special:(float)special
                 scale:(float)scale color:(const float *)color shader:(nullable id)shader style:(int)textStyle;
- (void)getTeamColor:(float *)color;
/// DC->feederSelection: the game's (the list's selection kept, nothing more)
- (void)feederSelection:(float)feederID index:(int)index;
/// DC->ownerDrawHandleKey: NO (the game's ownerdraws take no key)
- (BOOL)ownerDrawHandleKey:(int)ownerDraw flags:(int)flags special:(float *)special key:(int)key;
/// DC->getOverstrikeMode, setOverstrikeMode: the engine's key state (Insert)
@property (nonatomic) BOOL overstrikeMode;
/// BindingFromName: the names of the keys bound to @a command ("???" for
/// none).
- (NSString *)nameOfBinding:(NSString *)command;

/// ui_shared.c's state: the item capturing the mouse (itemCapture) and what
/// it does each frame (captureFunc, captureData); an edit field being edited
/// (g_editingField, g_editItem); a bind item waiting for its key
/// (g_waitingForKey, g_bindItem); when a list box's next click is a double
/// click (lastListBoxClickTime); a click outside the menu being handled
/// (Menu_HandleKey's inHandleKey).
@property (nonatomic, weak, nullable) UDMenuItem *captureItem;
@property (nonatomic, strong, nullable) UDMenuCapture *capture;
@property (nonatomic) BOOL editingField;
@property (nonatomic, weak, nullable) UDMenuItem *editItem;
@property (nonatomic) BOOL waitingForKey;
@property (nonatomic, weak, nullable) UDMenuItem *bindItem;
@property (nonatomic) int lastListBoxClickTime;
@property (nonatomic) BOOL handlingOutOfBoundsClick;

/// Menu_PaintAll: the capture run (the mouse held on a scroll bar or a
/// slider), then every visible menu painted.
- (void)paintAll;
/// _UI_Refresh's cursor (ui_main.c): the assets' cursor, 32 × 32, centred
/// on the mouse, over the menus; the UI's alone (the cgame draws none).
- (void)paintCursor;

@end

NS_ASSUME_NONNULL_END
