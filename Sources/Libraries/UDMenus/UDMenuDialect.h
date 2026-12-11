/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuDialect.h — which of the games' menu systems a menu file is read
 * and run by. Team Arena's ui_shared.c (ioq3's code/ui) is the one the
 * others grew from: Return to Castle Wolfenstein's single player and
 * multiplayer (iortcw's SP/code/ui and MP/code/ui) and Jedi Academy's
 * multiplayer (OpenJK's codemp/ui) read their files the same way, through
 * botlib's precompiler; Jedi Academy's single player (OpenJK's code/ui)
 * reads them word by word (COM_ParseExt), without #include or #define.
 * Each has the keywords and the script commands of its own table; where
 * they share one, its function is the same in each, but where an engine's
 * function differs (UDMenuItem, UDMenu, UDMenuScripting ask the dialect).
 */

#import <Foundation/Foundation.h>
#import "UDGame.h"

NS_ASSUME_NONNULL_BEGIN

/// The dialects, as bits: what a keyword's or a command's table entry is in.
typedef NS_OPTIONS(uint32_t, UDMenuDialects) {
    UDMenuTA     = 1u << 0,     ///< Team Arena (ioq3's code/ui)
    UDMenuWolfSP = 1u << 1,     ///< RTCW single player (iortcw's SP/code/ui)
    UDMenuWolfMP = 1u << 2,     ///< RTCW multiplayer (iortcw's MP/code/ui)
    UDMenuJAMP   = 1u << 3,     ///< Jedi Academy multiplayer (OpenJK's codemp/ui)
    UDMenuJASP   = 1u << 4,     ///< Jedi Academy single player (OpenJK's code/ui)
    UDMenuWolf   = UDMenuWolfSP | UDMenuWolfMP,
    UDMenuJA     = UDMenuJAMP | UDMenuJASP,
    UDMenuAll    = UDMenuTA | UDMenuWolf | UDMenuJA,
};

/// Who loads the menus: the UI module (ui_main.c's UI_LoadMenus: the menus)
/// or the cgame (cg_main.c's CG_LoadMenus: the HUD).
typedef NS_ENUM(NSInteger, UDMenuModule) {
    UDMenuModuleUI,
    UDMenuModuleCGame
};

/// A list of menu files ("loadMenu { … }"), as a module loads it.
@interface UDMenuList : NSObject
@property (nonatomic, readonly, copy) NSString *path;
@property (nonatomic, readonly) UDMenuModule module;
@end

@interface UDMenuDialect : NSObject

+ (UDMenuDialect *)teamArena;
+ (UDMenuDialect *)wolfSinglePlayer;
+ (UDMenuDialect *)wolfMultiplayer;
+ (UDMenuDialect *)jediAcademyMultiplayer;
+ (UDMenuDialect *)jediAcademySinglePlayer;
/// The dialects of @a game's menus, single player's first (Quake 3's and
/// any other game's: Team Arena's alone).
+ (NSArray<UDMenuDialect *> *)dialectsOfGame:(UDGameType)game;
/// The dialect of @a game that reads @a path where its folder says
/// (RTCW's ui_mp/, Jedi Academy's ui/jamp/: multiplayer's), else the
/// game's first.
+ (UDMenuDialect *)dialectOfGame:(UDGameType)game path:(nullable NSString *)path;
/// The dialect a game profile's menu format names ("quake3.menu": Team
/// Arena's; "rtcw.menu", "rtcw.mpmenu", "jka.menu", "jka.mpmenu"), or nil.
+ (nullable UDMenuDialect *)dialectOfFormat:(NSString *)format;

/// Its bit, and whether it is one of @a dialects.
@property (nonatomic, readonly) UDMenuDialects bit;
- (BOOL)isOneOf:(UDMenuDialects)dialects;
@property (nonatomic, readonly) UDGameType game;
/// "Team Arena", "Return to Castle Wolfenstein single player", …
@property (nonatomic, readonly, copy) NSString *name;

// ---------------------------------------------------------------------------
// How its files are read.
// ---------------------------------------------------------------------------

/// Whether botlib's precompiler reads them (trap_PC_LoadSource: #include,
/// #define, punctuation); NO for Jedi Academy's single player
/// (PC_StartParseSession: COM_ParseExt's words).
@property (nonatomic, readonly) BOOL readsWithPrecompiler;
/// Whether a name may start with '@' (Raven's botlib: a StringEd key,
/// @MENUS_PLAY, is one name); Jedi Academy multiplayer's.
@property (nonatomic, readonly) BOOL readsStringEdKeys;
/// The defines every file has (trap_PC_LoadGlobalDefines: Jedi Academy
/// multiplayer's ui/jamp/menudef.h), nil for none.
@property (nonatomic, readonly, copy, nullable) NSString *globalDefinesFile;
/// PC_Script_Parse's buffer: a script's longest text, its 0 counted.
@property (nonatomic, readonly) int scriptLength;
/// MAX_MENUS, MAX_MENUITEMS, MAX_MULTI_CVARS.
@property (nonatomic, readonly) int maxMenus;
@property (nonatomic, readonly) int maxMenuItems;
@property (nonatomic, readonly) int maxMultiCvars;
/// The cgame's MAX_MENUDEFFILE: the longest HUD list it reads.
@property (nonatomic, readonly) int maxMenuDefFile;

// ---------------------------------------------------------------------------
// Its tables (itemParseKeywords, menuParseKeywords, commandList): a keyword's
// or a command's method (case ignored), NULL where its table has none.
// ---------------------------------------------------------------------------

- (nullable SEL)itemKeywordParser:(const char *)keyword;
- (nullable SEL)menuKeywordParser:(const char *)keyword;
/// A script command's method, -(void)…:(const char **)args display:(UDMenuDisplay *)dc
/// of UDMenuItem's.
- (nullable SEL)scriptCommand:(const char *)command;
/// The keywords and commands, in their tables' order.
@property (nonatomic, readonly, copy) NSArray<NSString *> *itemKeywords;
@property (nonatomic, readonly, copy) NSArray<NSString *> *menuKeywords;
@property (nonatomic, readonly, copy) NSArray<NSString *> *scriptCommands;

// ---------------------------------------------------------------------------
// What it loads.
// ---------------------------------------------------------------------------

/// The lists its modules load, the UI's first (UI_LoadMenus's and
/// CG_LoadMenus's defaults).
@property (nonatomic, readonly, copy) NSArray<UDMenuList *> *menuLists;
/// UI_LoadMenus's list when the one asked for is not there (single
/// player RTCW's the demo's, ui/demomenus.txt, though it says
/// ui/menus.txt); CG_LoadMenus's.
@property (nonatomic, readonly, copy) NSString *defaultMenuList;
@property (nonatomic, readonly, copy) NSString *defaultHUDList;
/// CG_ParseMenu's menu file when the one asked for is not there.
@property (nonatomic, readonly, copy) NSString *testHUDMenu;

// ---------------------------------------------------------------------------
// Its item types (menudef.h's ITEM_TYPE_s, 14 and 15 the games' own).
// ---------------------------------------------------------------------------

/// The type's name (menudef.h's), nil for one it does not have.
- (nullable NSString *)nameOfItemType:(int)type;
/// Item_ValidateTypeData's: the types an edit field's data is made for, and
/// those given MAX_EDITFIELD to paint.
- (BOOL)itemTypeHasEditField:(int)type;
- (BOOL)itemTypePaintsMaxEditField:(int)type;
/// Those a model's data is made for (RTCW's menu models too).
- (BOOL)itemTypeHasModel:(int)type;
/// Jedi Academy's scrolling text (textScrollDef_t).
- (BOOL)itemTypeHasTextScroll:(int)type;

/// Whether it reads @a keyword's value as a name of its own tables' (Jedi
/// Academy single player's type, style, textalign, descAlignment, flag:
/// WINDOW_STYLE_FILLED, not 1), case ignored. Where it does not, a number
/// is read, or (where the precompiler reads the file) a define standing
/// for one.
- (BOOL)readsValueByNameOfKeyword:(NSString *)keyword;

/// Jedi Academy single player's names of the values it reads by name
/// (ui_shared.cpp's types[], styles[], alignment[], itemFlags[]): the
/// name's index (its flag's value for itemFlags), -1 for none.
- (int)itemTypeNamed:(const char *)name;
- (int)windowStyleNamed:(const char *)name;
- (int)alignmentNamed:(const char *)name;
- (int)itemFlagNamed:(const char *)name;

/// Jedi Academy's animations (animtable.h's animTable, by name, case
/// ignored): what model_g2anim makes of @a name, -1 for none. Multiplayer's
/// is the table's index, single player's the animation's number (anims.h);
/// they differ past the four the table lacks (BOTH_GEARS_OPEN …).
- (int)animationNamed:(const char *)name;

@end

NS_ASSUME_NONNULL_END
