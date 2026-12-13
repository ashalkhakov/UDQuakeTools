/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuDialect.h — which of the games' menu systems a menu file is read
 * and run by. Team Arena's ui_shared.c (ioq3's code/ui) is the one the
 * others grew from: Return to Castle Wolfenstein's single player and
 * multiplayer (iortcw's SP/code/ui and MP/code/ui) and Jedi Academy's
 * multiplayer read their files the same way, through botlib's
 * precompiler; Jedi Academy's single player reads them a word at a time,
 * without #include or #define (docs/specs/jka/menus.md). Each has the
 * keywords and the script commands of its own table; where they share
 * one, its method is the same in each, and where a game's behaviour
 * differs, the method asks the dialect (UDMenuItem, UDMenu,
 * UDMenuScripting).
 */

#import <Foundation/Foundation.h>
#import "UDGame.h"
#import "UDGameProfile.h"

NS_ASSUME_NONNULL_BEGIN

/// The dialects, as bits: what a keyword's or a command's table entry is in.
typedef NS_OPTIONS(uint32_t, UDMenuDialects) {
    UDMenuTA     = 1u << 0,     ///< Team Arena (ioq3's code/ui)
    UDMenuWolfSP = 1u << 1,     ///< RTCW single player (iortcw's SP/code/ui)
    UDMenuWolfMP = 1u << 2,     ///< RTCW multiplayer (iortcw's MP/code/ui)
    UDMenuJAMP   = 1u << 3,     ///< Jedi Academy multiplayer (jamp)
    UDMenuJASP   = 1u << 4,     ///< Jedi Academy single player (jasp)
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
/// The dialect a game profile's menu format names ("quake3.menu": Team
/// Arena's; "rtcw.menu", "rtcw.mpmenu", "jka.menu", "jka.mpmenu"), or nil.
+ (nullable UDMenuDialect *)dialectOfFormat:(NSString *)format;
/// The dialects a menu file in @a format (its profile's for it: RTCW's
/// ui_mp, Jedi Academy's ui/jamp are multiplayer's) may be read in: that
/// format's first, then those of @a profile's other menu formats, each
/// once. Empty when neither names a menu format: the profile is the only
/// source.
+ (NSArray<UDMenuDialect *> *)dialectsOfFormat:(nullable NSString *)format inProfile:(nullable UDGameProfile *)profile;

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
/// #define, punctuation); NO for Jedi Academy's single player, which reads
/// a word at a time (UD_COM_ParseExt's words).
@property (nonatomic, readonly) BOOL readsWithPrecompiler;
/// Whether a text starting '@' is a StringEd reference (@MENUS_PLAY), the
/// precompiler reading it as one name: Jedi Academy's.
@property (nonatomic, readonly) BOOL readsStringEdKeys;
/// Whether its reading's messages are all warnings: Jedi Academy single
/// player's.
@property (nonatomic, readonly) BOOL warnsInsteadOfErrors;
/// The defines every file the UI reads has, read first (Jedi Academy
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
/// Its short name, without "ITEM_TYPE_" ("BUTTON"), nil for one it does not have.
- (nullable NSString *)shortNameOfItemType:(int)type;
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

/// Jedi Academy single player's names of the values it reads by name (the
/// data file's itemTypes, windowStyles, alignments, itemFlags; case
/// ignored): the name's number (its flag's value for an item flag), -1 for
/// none.
- (int)itemTypeNamed:(const char *)name;
- (int)windowStyleNamed:(const char *)name;
- (int)alignmentNamed:(const char *)name;
- (int)itemFlagNamed:(const char *)name;

/// Jedi Academy's animations (its game's list, UDExtData's data file's,
/// case ignored): what model_g2anim makes of @a name, its place in the
/// list, -1 for none.
- (int)animationNamed:(const char *)name;

/// Whether the game fills a cvarStrList's list given as "feeder" on an item
/// of @a feeder (Jedi Academy's), so that the list is left empty.
- (BOOL)gameFillsFeeder:(int)feeder;
/// defer's reason of @a name (case ignored; Jedi Academy's), -1 for none;
/// the cvar it waits on, and whether a warning menu follows it.
- (int)deferReasonNamed:(const char *)name;
- (NSString *)cvarOfDeferReason:(int)reason;
- (BOOL)deferReasonTakesMenu:(int)reason;

@end

NS_ASSUME_NONNULL_END
