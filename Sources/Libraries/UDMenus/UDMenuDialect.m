/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuDialect.m — the games' menu systems: their tables (ui_shared.c's
 * itemParseKeywords, menuParseKeywords and commandList, Team Arena's and
 * RTCW's as one table of which entry is whose; Jedi Academy's which-game
 * bits and names from its data file, UDMenuJATables.inc), their limits
 * (ui_shared.h's), their lists (ui_main.c's and cg_main.c's).
 */

#import "UDMenuDialect.h"
#import "UDMenuDefs.h"

/// A table's entry: the keyword (or command), its method, whose it is.
typedef struct {
    const char *name;
    const char *method;
    UDMenuDialects dialects;
} UDMenuTableEntry;

/// UDMenuJATables.inc's rows: a name and the Jedi Academy games having it,
/// or a name and its value.
typedef struct {
    const char *name;
    UDMenuDialects dialects;
} UDMenuJAEntry;

typedef struct {
    const char *name;
    int value;
} UDMenuJAValue;

#include "UDMenuJATables.inc"

/// A method only Jedi Academy's tables name: which of its games has it is
/// the data's (UDMenuJATables.inc).
#define UDMenuJAData 0

// The keyword tables: each keyword's method, and the games of Team Arena's
// language that have it. Every Team Arena keyword is in each game's table;
// what Jedi Academy adds is its data's, its methods named ItemParse_<keyword>:
// and MenuParse_<keyword>:.
static const UDMenuTableEntry itemTable[] = {
    { "name", "ItemParse_name:", UDMenuAll },
    { "text", "ItemParse_text:", UDMenuAll },
    { "group", "ItemParse_group:", UDMenuAll },
    { "asset_model", "ItemParse_asset_model:", UDMenuAll },
    { "asset_shader", "ItemParse_asset_shader:", UDMenuAll },
    { "model_origin", "ItemParse_model_origin:", UDMenuAll },
    { "model_fovx", "ItemParse_model_fovx:", UDMenuAll },
    { "model_fovy", "ItemParse_model_fovy:", UDMenuAll },
    { "model_rotation", "ItemParse_model_rotation:", UDMenuAll },
    { "model_angle", "ItemParse_model_angle:", UDMenuAll },
    { "rect", "ItemParse_rect:", UDMenuAll },
    { "style", "ItemParse_style:", UDMenuAll },
    { "decoration", "ItemParse_decoration:", UDMenuAll },
    { "notselectable", "ItemParse_notselectable:", UDMenuAll },
    { "wrapped", "ItemParse_wrapped:", UDMenuAll },
    { "autowrapped", "ItemParse_autowrapped:", UDMenuAll },
    { "horizontalscroll", "ItemParse_horizontalscroll:", UDMenuAll },
    { "type", "ItemParse_type:", UDMenuAll },
    { "elementwidth", "ItemParse_elementwidth:", UDMenuAll },
    { "elementheight", "ItemParse_elementheight:", UDMenuAll },
    { "feeder", "ItemParse_feeder:", UDMenuAll },
    { "elementtype", "ItemParse_elementtype:", UDMenuAll },
    { "columns", "ItemParse_columns:", UDMenuAll },
    { "border", "ItemParse_border:", UDMenuAll },
    { "bordersize", "ItemParse_bordersize:", UDMenuAll },
    { "visible", "ItemParse_visible:", UDMenuAll },
    { "ownerdraw", "ItemParse_ownerdraw:", UDMenuAll },
    { "align", "ItemParse_align:", UDMenuAll },
    { "textalign", "ItemParse_textalign:", UDMenuAll },
    { "textalignx", "ItemParse_textalignx:", UDMenuAll },
    { "textaligny", "ItemParse_textaligny:", UDMenuAll },
    { "textscale", "ItemParse_textscale:", UDMenuAll },
    { "textstyle", "ItemParse_textstyle:", UDMenuAll },
    { "backcolor", "ItemParse_backcolor:", UDMenuAll },
    { "forecolor", "ItemParse_forecolor:", UDMenuAll },
    { "bordercolor", "ItemParse_bordercolor:", UDMenuAll },
    { "outlinecolor", "ItemParse_outlinecolor:", UDMenuAll },
    { "background", "ItemParse_background:", UDMenuAll },
    { "onFocus", "ItemParse_onFocus:", UDMenuAll },
    { "leaveFocus", "ItemParse_leaveFocus:", UDMenuAll },
    { "mouseEnter", "ItemParse_mouseEnter:", UDMenuAll },
    { "mouseExit", "ItemParse_mouseExit:", UDMenuAll },
    { "mouseEnterText", "ItemParse_mouseEnterText:", UDMenuAll },
    { "mouseExitText", "ItemParse_mouseExitText:", UDMenuAll },
    { "action", "ItemParse_action:", UDMenuAll },
    { "special", "ItemParse_special:", UDMenuAll },
    { "cvar", "ItemParse_cvar:", UDMenuAll },
    { "maxChars", "ItemParse_maxChars:", UDMenuAll },
    { "maxPaintChars", "ItemParse_maxPaintChars:", UDMenuAll },
    { "focusSound", "ItemParse_focusSound:", UDMenuAll },
    { "cvarFloat", "ItemParse_cvarFloat:", UDMenuAll },
    { "cvarStrList", "ItemParse_cvarStrList:", UDMenuAll },
    { "cvarFloatList", "ItemParse_cvarFloatList:", UDMenuAll },
    { "addColorRange", "ItemParse_addColorRange:", UDMenuAll },
    { "ownerdrawFlag", "ItemParse_ownerdrawFlag:", UDMenuAll },
    { "enableCvar", "ItemParse_enableCvar:", UDMenuAll },
    { "cvarTest", "ItemParse_cvarTest:", UDMenuAll },
    { "disableCvar", "ItemParse_disableCvar:", UDMenuAll },
    { "showCvar", "ItemParse_showCvar:", UDMenuAll },
    { "hideCvar", "ItemParse_hideCvar:", UDMenuAll },
    { "cinematic", "ItemParse_cinematic:", UDMenuAll },
    { "doubleclick", "ItemParse_doubleClick:", UDMenuAll },
    { "textfile", "ItemParse_textfile:", UDMenuWolf },
    { "textsavegame", "ItemParse_textsavegame:", UDMenuWolfSP },
    { "model_animplay", "ItemParse_model_animplay:", UDMenuWolf },
    { "textfont", "ItemParse_textfont:", UDMenuWolf },
    { "accept", "ItemParse_accept:", UDMenuWolf },
    { "addColorRangeRel", "ItemParse_addColorRangeRel:", UDMenuWolf },
    { "origin", "ItemParse_origin:", UDMenuWolfMP },
    { "noToggle", "ItemParse_noToggle:", UDMenuWolfMP },
    { NULL, NULL, 0 }
};

static const UDMenuTableEntry menuTable[] = {
    { "font", "MenuParse_font:", UDMenuAll },
    { "name", "MenuParse_name:", UDMenuAll },
    { "fullscreen", "MenuParse_fullscreen:", UDMenuAll },
    { "rect", "MenuParse_rect:", UDMenuAll },
    { "style", "MenuParse_style:", UDMenuAll },
    { "visible", "MenuParse_visible:", UDMenuAll },
    { "onOpen", "MenuParse_onOpen:", UDMenuAll },
    { "onClose", "MenuParse_onClose:", UDMenuAll },
    { "onESC", "MenuParse_onESC:", UDMenuAll },
    { "border", "MenuParse_border:", UDMenuAll },
    { "borderSize", "MenuParse_borderSize:", UDMenuAll },
    { "backcolor", "MenuParse_backcolor:", UDMenuAll },
    { "forecolor", "MenuParse_forecolor:", UDMenuAll },
    { "bordercolor", "MenuParse_bordercolor:", UDMenuAll },
    { "focuscolor", "MenuParse_focuscolor:", UDMenuAll },
    { "disablecolor", "MenuParse_disablecolor:", UDMenuAll },
    { "outlinecolor", "MenuParse_outlinecolor:", UDMenuAll },
    { "background", "MenuParse_background:", UDMenuAll },
    { "ownerdraw", "MenuParse_ownerdraw:", UDMenuAll },
    { "ownerdrawFlag", "MenuParse_ownerdrawFlag:", UDMenuAll },
    { "outOfBoundsClick", "MenuParse_outOfBounds:", UDMenuAll },
    { "soundLoop", "MenuParse_soundLoop:", UDMenuAll },
    { "itemDef", "MenuParse_itemDef:", UDMenuAll },
    { "cinematic", "MenuParse_cinematic:", UDMenuAll },
    { "popup", "MenuParse_popup:", UDMenuAll },
    { "fadeClamp", "MenuParse_fadeClamp:", UDMenuAll },
    { "fadeCycle", "MenuParse_fadeCycle:", UDMenuAll },
    { "fadeAmount", "MenuParse_fadeAmount:", UDMenuAll },
    { "onROQDone", "MenuParse_onROQDone:", UDMenuWolfSP },
    { "execKey", "MenuParse_execKey:", UDMenuWolf },
    { "execKeyInt", "MenuParse_execKeyInt:", UDMenuWolf },
    { "modal", "MenuParse_modal:", UDMenuWolfMP },
    { NULL, NULL, 0 }
};

static const UDMenuTableEntry commandTable[] = {
    { "fadein", "Script_FadeIn:display:", UDMenuTA | UDMenuWolf },
    { "fadeout", "Script_FadeOut:display:", UDMenuTA | UDMenuWolf },
    { "show", "Script_Show:display:", UDMenuTA | UDMenuWolf },
    { "hide", "Script_Hide:display:", UDMenuTA | UDMenuWolf },
    { "setcolor", "Script_SetColor:display:", UDMenuTA | UDMenuWolf },
    { "open", "Script_Open:display:", UDMenuTA | UDMenuWolf },
    { "conditionalopen", "Script_ConditionalOpen:display:", UDMenuTA | UDMenuWolfMP },
    { "close", "Script_Close:display:", UDMenuTA | UDMenuWolf },
    { "setasset", "Script_SetAsset:display:", UDMenuTA | UDMenuWolf },
    { "setbackground", "Script_SetBackground:display:", UDMenuTA | UDMenuWolf },
    { "setitemcolor", "Script_SetItemColor:display:", UDMenuTA | UDMenuWolf },
    { "setteamcolor", "Script_SetTeamColor:display:", UDMenuTA | UDMenuWolf },
    { "setfocus", "Script_SetFocus:display:", UDMenuTA | UDMenuWolf },
    { "setplayermodel", "Script_SetPlayerModel:display:", UDMenuTA | UDMenuWolf },
    { "setplayerhead", "Script_SetPlayerHead:display:", UDMenuTA | UDMenuWolf },
    { "transition", "Script_Transition:display:", UDMenuTA | UDMenuWolf },
    { "setcvar", "Script_SetCvar:display:", UDMenuTA | UDMenuWolf },
    { "exec", "Script_Exec:display:", UDMenuTA | UDMenuWolf },
    { "play", "Script_Play:display:", UDMenuTA | UDMenuWolf },
    { "playlooped", "Script_playLooped:display:", UDMenuTA | UDMenuWolf },
    { "orbit", "Script_Orbit:display:", UDMenuTA | UDMenuWolf },
    { "clipboard", "Script_Clipboard:display:", UDMenuWolf },
    { "showpage", "Script_NotebookShowpage:display:", UDMenuWolf },
    { "addlistitem", "Script_AddListItem:display:", UDMenuWolf },
    { "clearcvar", "Script_ClearCvar:display:", UDMenuWolfMP },
    { "checkautoupdate", "Script_CheckAutoUpdate:display:", UDMenuWolfMP },
    { "getautoupdate", "Script_GetAutoUpdate:display:", UDMenuWolfMP },
    // Jedi Academy's own: which of its games has each is its data's
    { "setitemrectcvar", "Script_SetItemRectCvar:display:", UDMenuJAData },
    { "setitembackground", "Script_SetItemBackground:display:", UDMenuJAData },
    { "setitemtext", "Script_SetItemText:display:", UDMenuJAData },
    { "setitemcolorcvar", "Script_SetItemColorCvar:display:", UDMenuJAData },
    { "setitemrect", "Script_SetItemRect:display:", UDMenuJAData },
    { "setcvartocvar", "Script_SetCvarToCvar:display:", UDMenuJAData },
    { "scale", "Script_Scale:display:", UDMenuJAData },
    { "disable", "Script_Disable:display:", UDMenuJAData },
    { "defer", "Script_Defer:display:", UDMenuJAData },
    { "rundeferred", "Script_RunDeferred:display:", UDMenuJAData },
    { "transition2", "Script_Transition2:display:", UDMenuJAData },
    { "activate", "Script_Activate:display:", UDMenuJAData },
    { "openGoToMenu", "Script_OpenGoToMenu:display:", UDMenuJAData },
    { "playVoice", "Script_PlayVoice:display:", UDMenuJAData },
    { "stopVoice", "Script_StopVoice:display:", UDMenuJAData },
    { "setitemflag", "Script_SetItemFlag:display:", UDMenuJAData },
    { "showMenu", "Script_ShowMenu:display:", UDMenuJAData },
    { "delay", "Script_Delay:display:", UDMenuJAData },
    { "transition3", "Script_Transition3:display:", UDMenuJAData },
    { "incrementfeeder", "Script_IncrementFeeder:display:", UDMenuJAData },
    { "decrementfeeder", "Script_DecrementFeeder:display:", UDMenuJAData },
    { NULL, NULL, 0 }
};

/// menudef.h's item types 0 to 13 (ioquake3's), each game's alike.
static const char *const UDMenuTypeNames[] = {
    "ITEM_TYPE_TEXT", "ITEM_TYPE_BUTTON", "ITEM_TYPE_RADIOBUTTON", "ITEM_TYPE_CHECKBOX",
    "ITEM_TYPE_EDITFIELD", "ITEM_TYPE_COMBO", "ITEM_TYPE_LISTBOX", "ITEM_TYPE_MODEL",
    "ITEM_TYPE_OWNERDRAW", "ITEM_TYPE_NUMERICFIELD", "ITEM_TYPE_SLIDER", "ITEM_TYPE_YESNO",
    "ITEM_TYPE_MULTI", "ITEM_TYPE_BIND", NULL
};

static int UDIndexOfName(const char *const *names, const char *name) {
    for (int i = 0; names[i]; i++) {
        if (strcasecmp(name, names[i]) == 0) return i;
    }
    return -1;
}

@implementation UDMenuList
- (instancetype)initWithPath:(NSString *)path module:(UDMenuModule)module {
    self = [super init];
    if (self) {
        _path = [path copy];
        _module = module;
    }
    return self;
}
- (NSString *)description {
    return [NSString stringWithFormat:@"%@ (%@)", self.path, self.module == UDMenuModuleUI ? @"ui" : @"cgame"];
}
@end

@interface UDMenuDialect ()
@property (nonatomic, readwrite) UDMenuDialects bit;
@property (nonatomic, readwrite) UDGameType game;
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite) BOOL readsWithPrecompiler;
@property (nonatomic, readwrite) BOOL readsStringEdKeys;
@property (nonatomic, readwrite) BOOL warnsInsteadOfErrors;
@property (nonatomic, readwrite, copy, nullable) NSString *globalDefinesFile;
@property (nonatomic, readwrite) int scriptLength;
@property (nonatomic, readwrite) int maxMenus;
@property (nonatomic, readwrite) int maxMenuItems;
@property (nonatomic, readwrite) int maxMultiCvars;
@property (nonatomic, readwrite) int maxMenuDefFile;
@property (nonatomic, readwrite, copy) NSArray<UDMenuList *> *menuLists;
@property (nonatomic, readwrite, copy) NSString *defaultMenuList;
@property (nonatomic, readwrite, copy) NSString *defaultHUDList;
@property (nonatomic, readwrite, copy) NSString *testHUDMenu;
@end

@implementation UDMenuDialect {
    NSDictionary<NSString *, NSString *> *_itemTable, *_menuTable, *_commandTable;  // lower-cased name: method
}

@synthesize itemKeywords = _itemKeywords, menuKeywords = _menuKeywords, scriptCommands = _scriptCommands;

/// @a table's entry named @a name (case ignored), NULL for none.
static const UDMenuTableEntry *UDEntryNamed(const UDMenuTableEntry *table, const char *name) {
    for (int i = 0; table[i].name; i++) {
        if (strcasecmp(table[i].name, name) == 0) return &table[i];
    }
    return NULL;
}

/// @a table's entries of @a bit, then @a added's (Jedi Academy's, their
/// method @a table's of the name, else @a prefix and the name): their names
/// in order, and by lower-cased name.
static NSArray<NSString *> *UDTableOf(const UDMenuTableEntry *table, const UDMenuJAEntry *added, NSString *prefix,
                                      UDMenuDialects bit, NSDictionary **lookup) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSMutableDictionary *byName = [NSMutableDictionary dictionary];
    for (int i = 0; table[i].name; i++) {
        if (!(table[i].dialects & bit)) continue;
        NSString *name = @(table[i].name);
        [names addObject:name];
        byName[name.lowercaseString] = @(table[i].method);
    }
    for (int i = 0; added && added[i].name; i++) {
        if (!(added[i].dialects & bit)) continue;
        NSString *name = @(added[i].name);
        if (byName[name.lowercaseString]) continue;
        const UDMenuTableEntry *entry = UDEntryNamed(table, added[i].name);
        NSString *method = entry ? @(entry->method) : [NSString stringWithFormat:@"%@%@:", prefix, name];
        [names addObject:name];
        byName[name.lowercaseString] = method;
    }
    *lookup = byName;
    return names;
}

static NSArray<UDMenuList *> *UDLists(NSString *ui, NSString *ingame, NSString *hud) {
    return @[ [[UDMenuList alloc] initWithPath:ui module:UDMenuModuleUI],
              [[UDMenuList alloc] initWithPath:ingame module:UDMenuModuleUI],
              [[UDMenuList alloc] initWithPath:hud module:UDMenuModuleCGame] ];
}

- (instancetype)initWithBit:(UDMenuDialects)bit {
    self = [super init];
    if (self) {
        _bit = bit;
        _readsWithPrecompiler = YES;
        _scriptLength = 1024;
        _maxMenus = 64;
        _maxMultiCvars = 32;
        _maxMenuDefFile = 4096;
        _testHUDMenu = @"ui/testhud.menu";
        NSDictionary *lookup;
        BOOL ja = (bit & UDMenuJA) != 0;
        _itemKeywords = UDTableOf(itemTable, ja ? UDMenuJAItemKeywords : NULL, @"ItemParse_", bit, &lookup);
        _itemTable = lookup;
        _menuKeywords = UDTableOf(menuTable, ja ? UDMenuJAMenuKeywords : NULL, @"MenuParse_", bit, &lookup);
        _menuTable = lookup;
        _scriptCommands = UDTableOf(commandTable, ja ? UDMenuJACommands : NULL, @"Script_", bit, &lookup);
        _commandTable = lookup;
    }
    return self;
}

+ (UDMenuDialect *)teamArena {
    static UDMenuDialect *dialect;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dialect = [[self alloc] initWithBit:UDMenuTA];
        dialect.game = UDGameTypeQuake3;
        dialect.name = @"Team Arena";
        dialect.maxMenuItems = 96;
        dialect.menuLists = UDLists(@"ui/menus.txt", @"ui/ingame.txt", @"ui/hud.txt");
        dialect.defaultMenuList = @"ui/menus.txt";
        dialect.defaultHUDList = @"ui/hud.txt";
    });
    return dialect;
}

+ (UDMenuDialect *)wolfSinglePlayer {
    static UDMenuDialect *dialect;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dialect = [[self alloc] initWithBit:UDMenuWolfSP];
        dialect.game = UDGameTypeRTCW;
        dialect.name = @"Return to Castle Wolfenstein single player";
        dialect.maxMenuItems = 256;
        dialect.menuLists = UDLists(@"ui/menus.txt", @"ui/ingame.txt", @"ui/hud.txt");
        dialect.defaultMenuList = @"ui/demomenus.txt";     // WOLF_SP_DEMO's ui/menus.txt
        dialect.defaultHUDList = @"ui/hud.txt";
    });
    return dialect;
}

+ (UDMenuDialect *)wolfMultiplayer {
    static UDMenuDialect *dialect;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dialect = [[self alloc] initWithBit:UDMenuWolfMP];
        dialect.game = UDGameTypeRTCW;
        dialect.name = @"Return to Castle Wolfenstein multiplayer";
        dialect.maxMenuItems = 128;
        dialect.menuLists = UDLists(@"ui_mp/menus.txt", @"ui_mp/ingame.txt", @"ui_mp/hud.txt");
        dialect.defaultMenuList = @"ui_mp/menus.txt";
        dialect.defaultHUDList = @"ui_mp/hud.txt";
        dialect.testHUDMenu = @"ui_mp/testhud.menu";
    });
    return dialect;
}

+ (UDMenuDialect *)jediAcademyMultiplayer {
    static UDMenuDialect *dialect;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dialect = [[self alloc] initWithBit:UDMenuJAMP];
        dialect.game = UDGameTypeJediAcademy;
        dialect.name = @"Jedi Academy multiplayer";
        dialect.globalDefinesFile = @"ui/jamp/menudef.h";
        dialect.readsStringEdKeys = YES;
        dialect.scriptLength = 2048;
        dialect.maxMenus = 128;
        dialect.maxMenuItems = 512;
        dialect.maxMultiCvars = 64;
        dialect.maxMenuDefFile = 8192;
        dialect.menuLists = UDLists(@"ui/jampmenus.txt", @"ui/jampingame.txt", @"ui/jahud.txt");
        dialect.defaultMenuList = @"ui/jampmenus.txt";
        dialect.defaultHUDList = @"ui/jahud.txt";
    });
    return dialect;
}

+ (UDMenuDialect *)jediAcademySinglePlayer {
    static UDMenuDialect *dialect;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dialect = [[self alloc] initWithBit:UDMenuJASP];
        dialect.game = UDGameTypeJediAcademy;
        dialect.name = @"Jedi Academy single player";
        dialect.readsWithPrecompiler = NO;
        dialect.readsStringEdKeys = YES;
        dialect.warnsInsteadOfErrors = YES;
        dialect.scriptLength = 4096;
        dialect.maxMenuItems = 150;
        dialect.maxMultiCvars = 64;
        dialect.menuLists = UDLists(@"ui/menus.txt", @"ui/ingame.txt", @"ui/jahud.txt");
        dialect.defaultMenuList = @"ui/menus.txt";
        dialect.defaultHUDList = @"ui/jahud.txt";
    });
    return dialect;
}

+ (NSArray<UDMenuDialect *> *)dialectsOfGame:(UDGameType)game {
    switch (game) {
        case UDGameTypeRTCW: return @[ [self wolfSinglePlayer], [self wolfMultiplayer] ];
        case UDGameTypeJediAcademy: return @[ [self jediAcademySinglePlayer], [self jediAcademyMultiplayer] ];
        default: return @[ [self teamArena] ];
    }
}

+ (nullable UDMenuDialect *)dialectOfFormat:(NSString *)format {
    if ([format isEqualToString:@"quake3.menu"]) return [self teamArena];
    if ([format isEqualToString:@"rtcw.menu"]) return [self wolfSinglePlayer];
    if ([format isEqualToString:@"rtcw.mpmenu"]) return [self wolfMultiplayer];
    if ([format isEqualToString:@"jka.menu"]) return [self jediAcademySinglePlayer];
    if ([format isEqualToString:@"jka.mpmenu"]) return [self jediAcademyMultiplayer];
    return nil;
}

+ (NSArray<UDMenuDialect *> *)dialectsOfFormat:(nullable NSString *)format inProfile:(nullable UDGameProfile *)profile {
    NSMutableArray<UDMenuDialect *> *dialects = [NSMutableArray array];
    UDMenuDialect *first = format ? [self dialectOfFormat:format] : nil;
    if (first) [dialects addObject:first];
    for (NSString *other in profile.fileFormats) {
        UDMenuDialect *dialect = [self dialectOfFormat:other];
        if (dialect != nil && ![dialects containsObject:dialect]) [dialects addObject:dialect];
    }
    return dialects;
}

- (BOOL)isOneOf:(UDMenuDialects)dialects {
    return (self.bit & dialects) != 0;
}

- (NSString *)description {
    return self.name;
}

static SEL UDLookUp(NSDictionary<NSString *, NSString *> *table, const char *name) {
    NSString *key = [[NSString alloc] initWithBytes:name length:strlen(name) encoding:NSISOLatin1StringEncoding];
    NSString *method = table[key.lowercaseString];
    return method ? NSSelectorFromString(method) : NULL;
}

- (SEL)itemKeywordParser:(const char *)keyword { return UDLookUp(_itemTable, keyword); }
- (SEL)menuKeywordParser:(const char *)keyword { return UDLookUp(_menuTable, keyword); }
- (SEL)scriptCommand:(const char *)command { return UDLookUp(_commandTable, command); }

#pragma mark - Item types

- (BOOL)readsValueByNameOfKeyword:(NSString *)keyword {
    if (![self isOneOf:UDMenuJASP]) return NO;
    for (NSString *named in @[ @"type", @"style", @"textalign", @"descAlignment", @"flag" ]) {
        if ([named caseInsensitiveCompare:keyword] == NSOrderedSame) return YES;
    }
    return NO;
}

- (NSString *)nameOfItemType:(int)type {
    if (type >= 0 && type <= ITEM_TYPE_BIND) {
        return @(UDMenuTypeNames[type]);
    }
    if ([self isOneOf:UDMenuWolf] && type == ITEM_TYPE_MENUMODEL) return @"ITEM_TYPE_MENUMODEL";
    if ([self isOneOf:UDMenuWolfSP] && type == ITEM_TYPE_VALIDFILEFIELD) return @"ITEM_TYPE_VALIDFILEFIELD";
    if ([self isOneOf:UDMenuJA] && type == ITEM_TYPE_TEXTSCROLL) return @"ITEM_TYPE_TEXTSCROLL";
    if ([self isOneOf:UDMenuJAMP] && type == ITEM_TYPE_INTSLIDER) return @"ITEM_TYPE_INTSLIDER";
    return nil;
}

- (NSString *)shortNameOfItemType:(int)type {
    NSString *name = [self nameOfItemType:type];
    return [name hasPrefix:@"ITEM_TYPE_"] ? [name substringFromIndex:@"ITEM_TYPE_".length] : name;
}

- (BOOL)itemTypeHasEditField:(int)type {
    switch (type) {
        case ITEM_TYPE_EDITFIELD: case ITEM_TYPE_NUMERICFIELD: case ITEM_TYPE_YESNO:
        case ITEM_TYPE_BIND: case ITEM_TYPE_SLIDER: case ITEM_TYPE_TEXT:
            return YES;
        case ITEM_TYPE_VALIDFILEFIELD:
            return [self isOneOf:UDMenuWolfSP];
        default:
            return NO;
    }
}

- (BOOL)itemTypePaintsMaxEditField:(int)type {
    if (type == ITEM_TYPE_EDITFIELD) return YES;
    if (type == ITEM_TYPE_VALIDFILEFIELD) return [self isOneOf:UDMenuWolfSP];
    if (type == ITEM_TYPE_NUMERICFIELD) return [self isOneOf:UDMenuJAMP];
    return NO;
}

- (BOOL)itemTypeHasModel:(int)type {
    return type == ITEM_TYPE_MODEL || (type == ITEM_TYPE_MENUMODEL && [self isOneOf:UDMenuWolf]);
}

- (BOOL)itemTypeHasTextScroll:(int)type {
    return type == ITEM_TYPE_TEXTSCROLL && [self isOneOf:UDMenuJA];
}

#pragma mark - Names

- (int)itemTypeNamed:(const char *)name { return UDIndexOfName(UDMenuJAItemTypeNames, name); }
- (int)windowStyleNamed:(const char *)name { return UDIndexOfName(UDMenuJAWindowStyleNames, name); }
- (int)alignmentNamed:(const char *)name { return UDIndexOfName(UDMenuJAAlignmentNames, name); }

- (int)animationNamed:(const char *)name {
    return UDIndexOfName([self isOneOf:UDMenuJASP] ? UDMenuJAAnimationsSP : UDMenuJAAnimationsMP, name);
}

- (int)itemFlagNamed:(const char *)name {
    for (int i = 0; UDMenuJAItemFlags[i].name; i++) {
        if (strcasecmp(name, UDMenuJAItemFlags[i].name) == 0) return UDMenuJAItemFlags[i].value;
    }
    return -1;
}

- (BOOL)gameFillsFeeder:(int)feeder {
    if (![self isOneOf:UDMenuJA]) return NO;
    const int *feeders = [self isOneOf:UDMenuJASP] ? UDMenuJAGameFilledFeedersSP : UDMenuJAGameFilledFeedersMP;
    for (int i = 0; feeders[i] >= 0; i++) {
        if (feeders[i] == feeder) return YES;
    }
    return NO;
}

- (int)deferReasonNamed:(const char *)name {
    for (int i = 0; UDMenuJADeferReasons[i].name; i++) {
        if (strcasecmp(name, UDMenuJADeferReasons[i].name) == 0) return UDMenuJADeferReasons[i].value;
    }
    return -1;
}

- (NSString *)cvarOfDeferReason:(int)reason {
    return @(UDMenuJADeferCvars[reason]);
}

- (BOOL)deferReasonTakesMenu:(int)reason {
    return UDMenuJADeferTakesMenu[reason];
}

@end
