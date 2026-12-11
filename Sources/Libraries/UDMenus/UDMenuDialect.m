/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuDialect.m — the games' menu systems: their tables (ui_shared.c's
 * itemParseKeywords, menuParseKeywords and commandList, each game's, as
 * one table of which entry is whose), their limits (ui_shared.h's), their
 * lists (ui_main.c's and cg_main.c's), and Jedi Academy single player's
 * names (ui_shared.cpp's).
 */

#import "UDMenuDialect.h"
#import "UDMenuDefs.h"

/// A table's entry: the keyword (or command), its method, whose it is.
typedef struct {
    const char *name;
    const char *method;
    UDMenuDialects dialects;
} UDMenuTableEntry;

// The tables, in order: Team Arena's, then what each game adds in its
// table's order. A keyword's function has the same name in each game that
// has it. (Jedi Academy multiplayer's "xoffset\t\t" is its table's, tabs
// and all: no token matches it.)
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
    { "accept", "ItemParse_accept:", UDMenuWolf | UDMenuJASP },
    { "addColorRangeRel", "ItemParse_addColorRangeRel:", UDMenuWolf },
    { "origin", "ItemParse_origin:", UDMenuWolfMP },
    { "noToggle", "ItemParse_noToggle:", UDMenuWolfMP },
    { "appearance_slot", "ItemParse_Appearance_slot:", UDMenuJA },
    { "desctext", "ItemParse_descText:", UDMenuJA },
    { "flag", "ItemParse_flag:", UDMenuJA },
    { "font", "ItemParse_font:", UDMenuJA },
    { "isCharacter", "ItemParse_isCharacter:", UDMenuJA },
    { "isSaber", "ItemParse_isSaber:", UDMenuJA },
    { "isSaber2", "ItemParse_isSaber2:", UDMenuJA },
    { "model_g2mins", "ItemParse_model_g2mins:", UDMenuJA },
    { "model_g2maxs", "ItemParse_model_g2maxs:", UDMenuJA },
    { "model_g2scale", "ItemParse_model_g2scale:", UDMenuJAMP },
    { "model_g2skin", "ItemParse_model_g2skin:", UDMenuJA },
    { "model_g2anim", "ItemParse_model_g2anim:", UDMenuJA },
    { "rectcvar", "ItemParse_rectcvar:", UDMenuJAMP },
    { "text2", "ItemParse_text2:", UDMenuJA },
    { "text2alignx", "ItemParse_text2alignx:", UDMenuJA },
    { "text2aligny", "ItemParse_text2aligny:", UDMenuJA },
    { "maxLineChars", "ItemParse_maxLineChars:", UDMenuJAMP },
    { "lineHeight", "ItemParse_lineHeight:", UDMenuJA },
    { "invertyesno", "ItemParse_invertyesno:", UDMenuJA },
    { "scrollhidden", "ItemParse_scrollhidden:", UDMenuJA },
    { "xoffset\t\t", "ItemParse_xoffset:", UDMenuJAMP },
    { "selectNext", "ItemParse_selectionNext:", UDMenuJASP },
    { "selectPrev", "ItemParse_selectionPrev:", UDMenuJASP },
    { "cvarSubString", "ItemParse_cvarsubstring:", UDMenuJASP },
    { "xoffset", "ItemParse_xoffset:", UDMenuJASP },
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
    { "appearanceIncrement", "MenuParse_appearanceIncrement:", UDMenuJA },
    { "descAlignment", "MenuParse_descAlignment:", UDMenuJA },
    { "desccolor", "MenuParse_descColor:", UDMenuJA },
    { "descX", "MenuParse_descX:", UDMenuJA },
    { "descY", "MenuParse_descY:", UDMenuJA },
    { "descScale", "MenuParse_descScale:", UDMenuJA },
    { "onAccept", "MenuParse_onAccept:", UDMenuJA },
    { "descTextStyle", "MenuParse_descTextStyle:", UDMenuJASP },
    { "ignoreescape", "MenuParse_ignoreescape:", UDMenuJASP },
    { NULL, NULL, 0 }
};

static const UDMenuTableEntry commandTable[] = {
    { "fadein", "Script_FadeIn:display:", UDMenuAll },
    { "fadeout", "Script_FadeOut:display:", UDMenuAll },
    { "show", "Script_Show:display:", UDMenuAll },
    { "hide", "Script_Hide:display:", UDMenuAll },
    { "setcolor", "Script_SetColor:display:", UDMenuAll },
    { "open", "Script_Open:display:", UDMenuAll },
    { "conditionalopen", "Script_ConditionalOpen:display:", UDMenuTA | UDMenuWolfMP },
    { "close", "Script_Close:display:", UDMenuAll },
    { "setasset", "Script_SetAsset:display:", UDMenuAll },
    { "setbackground", "Script_SetBackground:display:", UDMenuAll },
    { "setitemcolor", "Script_SetItemColor:display:", UDMenuAll },
    { "setteamcolor", "Script_SetTeamColor:display:", UDMenuWolf | UDMenuTA | UDMenuJAMP },
    { "setfocus", "Script_SetFocus:display:", UDMenuAll },
    { "setplayermodel", "Script_SetPlayerModel:display:", UDMenuWolf | UDMenuTA | UDMenuJAMP },
    { "setplayerhead", "Script_SetPlayerHead:display:", UDMenuWolf | UDMenuTA },
    { "transition", "Script_Transition:display:", UDMenuAll },
    { "setcvar", "Script_SetCvar:display:", UDMenuAll },
    { "exec", "Script_Exec:display:", UDMenuAll },
    { "play", "Script_Play:display:", UDMenuAll },
    { "playlooped", "Script_playLooped:display:", UDMenuWolf | UDMenuTA | UDMenuJAMP },
    { "orbit", "Script_Orbit:display:", UDMenuAll },
    { "clipboard", "Script_Clipboard:display:", UDMenuWolf },
    { "showpage", "Script_NotebookShowpage:display:", UDMenuWolf },
    { "addlistitem", "Script_AddListItem:display:", UDMenuWolf },
    { "clearcvar", "Script_ClearCvar:display:", UDMenuWolfMP },
    { "checkautoupdate", "Script_CheckAutoUpdate:display:", UDMenuWolfMP },
    { "getautoupdate", "Script_GetAutoUpdate:display:", UDMenuWolfMP },
    { "setitemrectcvar", "Script_SetItemRectCvar:display:", UDMenuJAMP },
    { "setitembackground", "Script_SetItemBackground:display:", UDMenuJA },
    { "setitemtext", "Script_SetItemText:display:", UDMenuJA },
    { "setitemcolorcvar", "Script_SetItemColorCvar:display:", UDMenuJAMP },
    { "setitemrect", "Script_SetItemRect:display:", UDMenuJA },
    { "setcvartocvar", "Script_SetCvarToCvar:display:", UDMenuJAMP },
    { "scale", "Script_Scale:display:", UDMenuJAMP },
    { "disable", "Script_Disable:display:", UDMenuJAMP },
    { "defer", "Script_Defer:display:", UDMenuJA },
    { "rundeferred", "Script_RunDeferred:display:", UDMenuJA },
    { "transition2", "Script_Transition2:display:", UDMenuJA },
    { "activate", "Script_Activate:display:", UDMenuJASP },
    { "openGoToMenu", "Script_OpenGoToMenu:display:", UDMenuJASP },
    { "playVoice", "Script_PlayVoice:display:", UDMenuJASP },
    { "stopVoice", "Script_StopVoice:display:", UDMenuJASP },
    { "setitemflag", "Script_SetItemFlag:display:", UDMenuJASP },
    { "showMenu", "Script_ShowMenu:display:", UDMenuJASP },
    { "delay", "Script_Delay:display:", UDMenuJASP },
    { "transition3", "Script_Transition3:display:", UDMenuJASP },
    { "incrementfeeder", "Script_IncrementFeeder:display:", UDMenuJASP },
    { "decrementfeeder", "Script_DecrementFeeder:display:", UDMenuJASP },
    { NULL, NULL, 0 }
};

// Jedi Academy single player's names (ui_shared.cpp)
static const char *const styles[] = {
    "WINDOW_STYLE_EMPTY", "WINDOW_STYLE_FILLED", "WINDOW_STYLE_GRADIENT", "WINDOW_STYLE_SHADER",
    "WINDOW_STYLE_TEAMCOLOR", "WINDOW_STYLE_CINEMATIC", NULL
};
static const char *const types[] = {
    "ITEM_TYPE_TEXT", "ITEM_TYPE_BUTTON", "ITEM_TYPE_RADIOBUTTON", "ITEM_TYPE_CHECKBOX", "ITEM_TYPE_EDITFIELD",
    "ITEM_TYPE_COMBO", "ITEM_TYPE_LISTBOX", "ITEM_TYPE_MODEL", "ITEM_TYPE_OWNERDRAW", "ITEM_TYPE_NUMERICFIELD",
    "ITEM_TYPE_SLIDER", "ITEM_TYPE_YESNO", "ITEM_TYPE_MULTI", "ITEM_TYPE_BIND", "ITEM_TYPE_TEXTSCROLL", NULL
};
static const char *const alignment[] = {
    "ITEM_ALIGN_LEFT", "ITEM_ALIGN_CENTER", "ITEM_ALIGN_RIGHT", NULL
};
static const struct { const char *string; int value; } itemFlags[] = {
    { "WINDOW_INACTIVE", WINDOW_INACTIVE },
    { NULL, 0 }
};

// Jedi Academy's animTable (codemp/cgame/animtable.h, its single player's
// the same but for OpenJK's own BOTH_KNEELATTACK): each name and its number
// in anims.h's animNumber_t.
static const struct { const char *name; int id; } animTable[] = {
    {"FACE_TALK0", 0}, {"FACE_TALK1", 1}, {"FACE_TALK2", 2}, {"FACE_TALK3", 3}, {"FACE_TALK4", 4}, {"FACE_ALERT", 5},
    {"FACE_SMILE", 6}, {"FACE_FROWN", 7}, {"FACE_DEAD", 8}, {"BOTH_DEATH1", 9}, {"BOTH_DEATH2", 10}, {"BOTH_DEATH3", 11},
    {"BOTH_DEATH4", 12}, {"BOTH_DEATH5", 13}, {"BOTH_DEATH6", 14}, {"BOTH_DEATH7", 15}, {"BOTH_DEATH8", 16},
    {"BOTH_DEATH9", 17}, {"BOTH_DEATH10", 18}, {"BOTH_DEATH11", 19}, {"BOTH_DEATH12", 20}, {"BOTH_DEATH13", 21},
    {"BOTH_DEATH14", 22}, {"BOTH_DEATH15", 23}, {"BOTH_DEATH16", 24}, {"BOTH_DEATH17", 25}, {"BOTH_DEATH18", 26},
    {"BOTH_DEATH19", 27}, {"BOTH_DEATH20", 28}, {"BOTH_DEATH21", 29}, {"BOTH_DEATH22", 30}, {"BOTH_DEATH23", 31},
    {"BOTH_DEATH24", 32}, {"BOTH_DEATH25", 33}, {"BOTH_DEATHFORWARD1", 34}, {"BOTH_DEATHFORWARD2", 35},
    {"BOTH_DEATHFORWARD3", 36}, {"BOTH_DEATHBACKWARD1", 37}, {"BOTH_DEATHBACKWARD2", 38}, {"BOTH_DEATH1IDLE", 39},
    {"BOTH_LYINGDEATH1", 40}, {"BOTH_STUMBLEDEATH1", 41}, {"BOTH_FALLDEATH1", 42}, {"BOTH_FALLDEATH1INAIR", 43},
    {"BOTH_FALLDEATH1LAND", 44}, {"BOTH_DEATH_ROLL", 45}, {"BOTH_DEATH_FLIP", 46}, {"BOTH_DEATH_SPIN_90_R", 47},
    {"BOTH_DEATH_SPIN_90_L", 48}, {"BOTH_DEATH_SPIN_180", 49}, {"BOTH_DEATH_LYING_UP", 50}, {"BOTH_DEATH_LYING_DN", 51},
    {"BOTH_DEATH_FALLING_DN", 52}, {"BOTH_DEATH_FALLING_UP", 53}, {"BOTH_DEATH_CROUCHED", 54}, {"BOTH_DEAD1", 55},
    {"BOTH_DEAD2", 56}, {"BOTH_DEAD3", 57}, {"BOTH_DEAD4", 58}, {"BOTH_DEAD5", 59}, {"BOTH_DEAD6", 60},
    {"BOTH_DEAD7", 61}, {"BOTH_DEAD8", 62}, {"BOTH_DEAD9", 63}, {"BOTH_DEAD10", 64}, {"BOTH_DEAD11", 65},
    {"BOTH_DEAD12", 66}, {"BOTH_DEAD13", 67}, {"BOTH_DEAD14", 68}, {"BOTH_DEAD15", 69}, {"BOTH_DEAD16", 70},
    {"BOTH_DEAD17", 71}, {"BOTH_DEAD18", 72}, {"BOTH_DEAD19", 73}, {"BOTH_DEAD20", 74}, {"BOTH_DEAD21", 75},
    {"BOTH_DEAD22", 76}, {"BOTH_DEAD23", 77}, {"BOTH_DEAD24", 78}, {"BOTH_DEAD25", 79}, {"BOTH_DEADFORWARD1", 80},
    {"BOTH_DEADFORWARD2", 81}, {"BOTH_DEADBACKWARD1", 82}, {"BOTH_DEADBACKWARD2", 83}, {"BOTH_LYINGDEAD1", 84},
    {"BOTH_STUMBLEDEAD1", 85}, {"BOTH_FALLDEAD1LAND", 86}, {"BOTH_DEADFLOP1", 87}, {"BOTH_DEADFLOP2", 88},
    {"BOTH_DISMEMBER_HEAD1", 89}, {"BOTH_DISMEMBER_TORSO1", 90}, {"BOTH_DISMEMBER_LLEG", 91}, {"BOTH_DISMEMBER_RLEG", 92},
    {"BOTH_DISMEMBER_RARM", 93}, {"BOTH_DISMEMBER_LARM", 94}, {"BOTH_PAIN1", 95}, {"BOTH_PAIN2", 96}, {"BOTH_PAIN3", 97},
    {"BOTH_PAIN4", 98}, {"BOTH_PAIN5", 99}, {"BOTH_PAIN6", 100}, {"BOTH_PAIN7", 101}, {"BOTH_PAIN8", 102},
    {"BOTH_PAIN9", 103}, {"BOTH_PAIN10", 104}, {"BOTH_PAIN11", 105}, {"BOTH_PAIN12", 106}, {"BOTH_PAIN13", 107},
    {"BOTH_PAIN14", 108}, {"BOTH_PAIN15", 109}, {"BOTH_PAIN16", 110}, {"BOTH_PAIN17", 111}, {"BOTH_PAIN18", 112},
    {"BOTH_ATTACK1", 113}, {"BOTH_ATTACK2", 114}, {"BOTH_ATTACK3", 115}, {"BOTH_ATTACK4", 116}, {"BOTH_ATTACK5", 117},
    {"BOTH_ATTACK6", 118}, {"BOTH_ATTACK7", 119}, {"BOTH_ATTACK10", 120}, {"BOTH_ATTACK11", 121}, {"BOTH_MELEE1", 122},
    {"BOTH_MELEE2", 123}, {"BOTH_THERMAL_READY", 124}, {"BOTH_THERMAL_THROW", 125}, {"BOTH_A1_T__B_", 126},
    {"BOTH_A1__L__R", 127}, {"BOTH_A1__R__L", 128}, {"BOTH_A1_TL_BR", 129}, {"BOTH_A1_BR_TL", 130}, {"BOTH_A1_BL_TR", 131},
    {"BOTH_A1_TR_BL", 132}, {"BOTH_T1_BR__R", 133}, {"BOTH_T1_BR_TL", 134}, {"BOTH_T1_BR__L", 135}, {"BOTH_T1_BR_BL", 136},
    {"BOTH_T1__R_TR", 137}, {"BOTH_T1__R_TL", 138}, {"BOTH_T1__R__L", 139}, {"BOTH_T1__R_BL", 140}, {"BOTH_T1_TR_BR", 141},
    {"BOTH_T1_TR_TL", 142}, {"BOTH_T1_TR__L", 143}, {"BOTH_T1_TR_BL", 144}, {"BOTH_T1_T__BR", 145}, {"BOTH_T1_T___R", 146},
    {"BOTH_T1_T__TR", 147}, {"BOTH_T1_T__TL", 148}, {"BOTH_T1_T___L", 149}, {"BOTH_T1_T__BL", 150}, {"BOTH_T1_TL_BR", 151},
    {"BOTH_T1_TL_BL", 152}, {"BOTH_T1__L_BR", 153}, {"BOTH_T1__L__R", 154}, {"BOTH_T1__L_TL", 155}, {"BOTH_T1_BL_BR", 156},
    {"BOTH_T1_BL__R", 157}, {"BOTH_T1_BL_TR", 158}, {"BOTH_T1_BL__L", 159}, {"BOTH_T1_BR_TR", 160}, {"BOTH_T1_BR_T_", 161},
    {"BOTH_T1__R_BR", 162}, {"BOTH_T1__R_T_", 163}, {"BOTH_T1_TR__R", 164}, {"BOTH_T1_TR_T_", 165}, {"BOTH_T1_TL__R", 166},
    {"BOTH_T1_TL_TR", 167}, {"BOTH_T1_TL_T_", 168}, {"BOTH_T1_TL__L", 169}, {"BOTH_T1__L_TR", 170}, {"BOTH_T1__L_T_", 171},
    {"BOTH_T1__L_BL", 172}, {"BOTH_T1_BL_T_", 173}, {"BOTH_T1_BL_TL", 174}, {"BOTH_S1_S1_T_", 175}, {"BOTH_S1_S1__L", 176},
    {"BOTH_S1_S1__R", 177}, {"BOTH_S1_S1_TL", 178}, {"BOTH_S1_S1_BR", 179}, {"BOTH_S1_S1_BL", 180}, {"BOTH_S1_S1_TR", 181},
    {"BOTH_R1_B__S1", 182}, {"BOTH_R1__L_S1", 183}, {"BOTH_R1__R_S1", 184}, {"BOTH_R1_TL_S1", 185}, {"BOTH_R1_BR_S1", 186},
    {"BOTH_R1_BL_S1", 187}, {"BOTH_R1_TR_S1", 188}, {"BOTH_B1_BR___", 189}, {"BOTH_B1__R___", 190}, {"BOTH_B1_TR___", 191},
    {"BOTH_B1_T____", 192}, {"BOTH_B1_TL___", 193}, {"BOTH_B1__L___", 194}, {"BOTH_B1_BL___", 195}, {"BOTH_D1_BR___", 196},
    {"BOTH_D1__R___", 197}, {"BOTH_D1_TR___", 198}, {"BOTH_D1_TL___", 199}, {"BOTH_D1__L___", 200}, {"BOTH_D1_BL___", 201},
    {"BOTH_D1_B____", 202}, {"BOTH_A2_T__B_", 203}, {"BOTH_A2__L__R", 204}, {"BOTH_A2__R__L", 205}, {"BOTH_A2_TL_BR", 206},
    {"BOTH_A2_BR_TL", 207}, {"BOTH_A2_BL_TR", 208}, {"BOTH_A2_TR_BL", 209}, {"BOTH_T2_BR__R", 210}, {"BOTH_T2_BR_TL", 211},
    {"BOTH_T2_BR__L", 212}, {"BOTH_T2_BR_BL", 213}, {"BOTH_T2__R_TR", 214}, {"BOTH_T2__R_TL", 215}, {"BOTH_T2__R__L", 216},
    {"BOTH_T2__R_BL", 217}, {"BOTH_T2_TR_BR", 218}, {"BOTH_T2_TR_TL", 219}, {"BOTH_T2_TR__L", 220}, {"BOTH_T2_TR_BL", 221},
    {"BOTH_T2_T__BR", 222}, {"BOTH_T2_T___R", 223}, {"BOTH_T2_T__TR", 224}, {"BOTH_T2_T__TL", 225}, {"BOTH_T2_T___L", 226},
    {"BOTH_T2_T__BL", 227}, {"BOTH_T2_TL_BR", 228}, {"BOTH_T2_TL_BL", 229}, {"BOTH_T2__L_BR", 230}, {"BOTH_T2__L__R", 231},
    {"BOTH_T2__L_TL", 232}, {"BOTH_T2_BL_BR", 233}, {"BOTH_T2_BL__R", 234}, {"BOTH_T2_BL_TR", 235}, {"BOTH_T2_BL__L", 236},
    {"BOTH_T2_BR_TR", 237}, {"BOTH_T2_BR_T_", 238}, {"BOTH_T2__R_BR", 239}, {"BOTH_T2__R_T_", 240}, {"BOTH_T2_TR__R", 241},
    {"BOTH_T2_TR_T_", 242}, {"BOTH_T2_TL__R", 243}, {"BOTH_T2_TL_TR", 244}, {"BOTH_T2_TL_T_", 245}, {"BOTH_T2_TL__L", 246},
    {"BOTH_T2__L_TR", 247}, {"BOTH_T2__L_T_", 248}, {"BOTH_T2__L_BL", 249}, {"BOTH_T2_BL_T_", 250}, {"BOTH_T2_BL_TL", 251},
    {"BOTH_S2_S1_T_", 252}, {"BOTH_S2_S1__L", 253}, {"BOTH_S2_S1__R", 254}, {"BOTH_S2_S1_TL", 255}, {"BOTH_S2_S1_BR", 256},
    {"BOTH_S2_S1_BL", 257}, {"BOTH_S2_S1_TR", 258}, {"BOTH_R2_B__S1", 259}, {"BOTH_R2__L_S1", 260}, {"BOTH_R2__R_S1", 261},
    {"BOTH_R2_TL_S1", 262}, {"BOTH_R2_BR_S1", 263}, {"BOTH_R2_BL_S1", 264}, {"BOTH_R2_TR_S1", 265}, {"BOTH_B2_BR___", 266},
    {"BOTH_B2__R___", 267}, {"BOTH_B2_TR___", 268}, {"BOTH_B2_T____", 269}, {"BOTH_B2_TL___", 270}, {"BOTH_B2__L___", 271},
    {"BOTH_B2_BL___", 272}, {"BOTH_D2_BR___", 273}, {"BOTH_D2__R___", 274}, {"BOTH_D2_TR___", 275}, {"BOTH_D2_TL___", 276},
    {"BOTH_D2__L___", 277}, {"BOTH_D2_BL___", 278}, {"BOTH_D2_B____", 279}, {"BOTH_A3_T__B_", 280}, {"BOTH_A3__L__R", 281},
    {"BOTH_A3__R__L", 282}, {"BOTH_A3_TL_BR", 283}, {"BOTH_A3_BR_TL", 284}, {"BOTH_A3_BL_TR", 285}, {"BOTH_A3_TR_BL", 286},
    {"BOTH_T3_BR__R", 287}, {"BOTH_T3_BR_TL", 288}, {"BOTH_T3_BR__L", 289}, {"BOTH_T3_BR_BL", 290}, {"BOTH_T3__R_TR", 291},
    {"BOTH_T3__R_TL", 292}, {"BOTH_T3__R__L", 293}, {"BOTH_T3__R_BL", 294}, {"BOTH_T3_TR_BR", 295}, {"BOTH_T3_TR_TL", 296},
    {"BOTH_T3_TR__L", 297}, {"BOTH_T3_TR_BL", 298}, {"BOTH_T3_T__BR", 299}, {"BOTH_T3_T___R", 300}, {"BOTH_T3_T__TR", 301},
    {"BOTH_T3_T__TL", 302}, {"BOTH_T3_T___L", 303}, {"BOTH_T3_T__BL", 304}, {"BOTH_T3_TL_BR", 305}, {"BOTH_T3_TL_BL", 306},
    {"BOTH_T3__L_BR", 307}, {"BOTH_T3__L__R", 308}, {"BOTH_T3__L_TL", 309}, {"BOTH_T3_BL_BR", 310}, {"BOTH_T3_BL__R", 311},
    {"BOTH_T3_BL_TR", 312}, {"BOTH_T3_BL__L", 313}, {"BOTH_T3_BR_TR", 314}, {"BOTH_T3_BR_T_", 315}, {"BOTH_T3__R_BR", 316},
    {"BOTH_T3__R_T_", 317}, {"BOTH_T3_TR__R", 318}, {"BOTH_T3_TR_T_", 319}, {"BOTH_T3_TL__R", 320}, {"BOTH_T3_TL_TR", 321},
    {"BOTH_T3_TL_T_", 322}, {"BOTH_T3_TL__L", 323}, {"BOTH_T3__L_TR", 324}, {"BOTH_T3__L_T_", 325}, {"BOTH_T3__L_BL", 326},
    {"BOTH_T3_BL_T_", 327}, {"BOTH_T3_BL_TL", 328}, {"BOTH_S3_S1_T_", 329}, {"BOTH_S3_S1__L", 330}, {"BOTH_S3_S1__R", 331},
    {"BOTH_S3_S1_TL", 332}, {"BOTH_S3_S1_BR", 333}, {"BOTH_S3_S1_BL", 334}, {"BOTH_S3_S1_TR", 335}, {"BOTH_R3_B__S1", 336},
    {"BOTH_R3__L_S1", 337}, {"BOTH_R3__R_S1", 338}, {"BOTH_R3_TL_S1", 339}, {"BOTH_R3_BR_S1", 340}, {"BOTH_R3_BL_S1", 341},
    {"BOTH_R3_TR_S1", 342}, {"BOTH_B3_BR___", 343}, {"BOTH_B3__R___", 344}, {"BOTH_B3_TR___", 345}, {"BOTH_B3_T____", 346},
    {"BOTH_B3_TL___", 347}, {"BOTH_B3__L___", 348}, {"BOTH_B3_BL___", 349}, {"BOTH_D3_BR___", 350}, {"BOTH_D3__R___", 351},
    {"BOTH_D3_TR___", 352}, {"BOTH_D3_TL___", 353}, {"BOTH_D3__L___", 354}, {"BOTH_D3_BL___", 355}, {"BOTH_D3_B____", 356},
    {"BOTH_A4_T__B_", 357}, {"BOTH_A4__L__R", 358}, {"BOTH_A4__R__L", 359}, {"BOTH_A4_TL_BR", 360}, {"BOTH_A4_BR_TL", 361},
    {"BOTH_A4_BL_TR", 362}, {"BOTH_A4_TR_BL", 363}, {"BOTH_T4_BR__R", 364}, {"BOTH_T4_BR_TL", 365}, {"BOTH_T4_BR__L", 366},
    {"BOTH_T4_BR_BL", 367}, {"BOTH_T4__R_TR", 368}, {"BOTH_T4__R_TL", 369}, {"BOTH_T4__R__L", 370}, {"BOTH_T4__R_BL", 371},
    {"BOTH_T4_TR_BR", 372}, {"BOTH_T4_TR_TL", 373}, {"BOTH_T4_TR__L", 374}, {"BOTH_T4_TR_BL", 375}, {"BOTH_T4_T__BR", 376},
    {"BOTH_T4_T___R", 377}, {"BOTH_T4_T__TR", 378}, {"BOTH_T4_T__TL", 379}, {"BOTH_T4_T___L", 380}, {"BOTH_T4_T__BL", 381},
    {"BOTH_T4_TL_BR", 382}, {"BOTH_T4_TL_BL", 383}, {"BOTH_T4__L_BR", 384}, {"BOTH_T4__L__R", 385}, {"BOTH_T4__L_TL", 386},
    {"BOTH_T4_BL_BR", 387}, {"BOTH_T4_BL__R", 388}, {"BOTH_T4_BL_TR", 389}, {"BOTH_T4_BL__L", 390}, {"BOTH_T4_BR_TR", 391},
    {"BOTH_T4_BR_T_", 392}, {"BOTH_T4__R_BR", 393}, {"BOTH_T4__R_T_", 394}, {"BOTH_T4_TR__R", 395}, {"BOTH_T4_TR_T_", 396},
    {"BOTH_T4_TL__R", 397}, {"BOTH_T4_TL_TR", 398}, {"BOTH_T4_TL_T_", 399}, {"BOTH_T4_TL__L", 400}, {"BOTH_T4__L_TR", 401},
    {"BOTH_T4__L_T_", 402}, {"BOTH_T4__L_BL", 403}, {"BOTH_T4_BL_T_", 404}, {"BOTH_T4_BL_TL", 405}, {"BOTH_S4_S1_T_", 406},
    {"BOTH_S4_S1__L", 407}, {"BOTH_S4_S1__R", 408}, {"BOTH_S4_S1_TL", 409}, {"BOTH_S4_S1_BR", 410}, {"BOTH_S4_S1_BL", 411},
    {"BOTH_S4_S1_TR", 412}, {"BOTH_R4_B__S1", 413}, {"BOTH_R4__L_S1", 414}, {"BOTH_R4__R_S1", 415}, {"BOTH_R4_TL_S1", 416},
    {"BOTH_R4_BR_S1", 417}, {"BOTH_R4_BL_S1", 418}, {"BOTH_R4_TR_S1", 419}, {"BOTH_B4_BR___", 420}, {"BOTH_B4__R___", 421},
    {"BOTH_B4_TR___", 422}, {"BOTH_B4_T____", 423}, {"BOTH_B4_TL___", 424}, {"BOTH_B4__L___", 425}, {"BOTH_B4_BL___", 426},
    {"BOTH_D4_BR___", 427}, {"BOTH_D4__R___", 428}, {"BOTH_D4_TR___", 429}, {"BOTH_D4_TL___", 430}, {"BOTH_D4__L___", 431},
    {"BOTH_D4_BL___", 432}, {"BOTH_D4_B____", 433}, {"BOTH_A5_T__B_", 434}, {"BOTH_A5__L__R", 435}, {"BOTH_A5__R__L", 436},
    {"BOTH_A5_TL_BR", 437}, {"BOTH_A5_BR_TL", 438}, {"BOTH_A5_BL_TR", 439}, {"BOTH_A5_TR_BL", 440}, {"BOTH_T5_BR__R", 441},
    {"BOTH_T5_BR_TL", 442}, {"BOTH_T5_BR__L", 443}, {"BOTH_T5_BR_BL", 444}, {"BOTH_T5__R_TR", 445}, {"BOTH_T5__R_TL", 446},
    {"BOTH_T5__R__L", 447}, {"BOTH_T5__R_BL", 448}, {"BOTH_T5_TR_BR", 449}, {"BOTH_T5_TR_TL", 450}, {"BOTH_T5_TR__L", 451},
    {"BOTH_T5_TR_BL", 452}, {"BOTH_T5_T__BR", 453}, {"BOTH_T5_T___R", 454}, {"BOTH_T5_T__TR", 455}, {"BOTH_T5_T__TL", 456},
    {"BOTH_T5_T___L", 457}, {"BOTH_T5_T__BL", 458}, {"BOTH_T5_TL_BR", 459}, {"BOTH_T5_TL_BL", 460}, {"BOTH_T5__L_BR", 461},
    {"BOTH_T5__L__R", 462}, {"BOTH_T5__L_TL", 463}, {"BOTH_T5_BL_BR", 464}, {"BOTH_T5_BL__R", 465}, {"BOTH_T5_BL_TR", 466},
    {"BOTH_T5_BL__L", 467}, {"BOTH_T5_BR_TR", 468}, {"BOTH_T5_BR_T_", 469}, {"BOTH_T5__R_BR", 470}, {"BOTH_T5__R_T_", 471},
    {"BOTH_T5_TR__R", 472}, {"BOTH_T5_TR_T_", 473}, {"BOTH_T5_TL__R", 474}, {"BOTH_T5_TL_TR", 475}, {"BOTH_T5_TL_T_", 476},
    {"BOTH_T5_TL__L", 477}, {"BOTH_T5__L_TR", 478}, {"BOTH_T5__L_T_", 479}, {"BOTH_T5__L_BL", 480}, {"BOTH_T5_BL_T_", 481},
    {"BOTH_T5_BL_TL", 482}, {"BOTH_S5_S1_T_", 483}, {"BOTH_S5_S1__L", 484}, {"BOTH_S5_S1__R", 485}, {"BOTH_S5_S1_TL", 486},
    {"BOTH_S5_S1_BR", 487}, {"BOTH_S5_S1_BL", 488}, {"BOTH_S5_S1_TR", 489}, {"BOTH_R5_B__S1", 490}, {"BOTH_R5__L_S1", 491},
    {"BOTH_R5__R_S1", 492}, {"BOTH_R5_TL_S1", 493}, {"BOTH_R5_BR_S1", 494}, {"BOTH_R5_BL_S1", 495}, {"BOTH_R5_TR_S1", 496},
    {"BOTH_B5_BR___", 497}, {"BOTH_B5__R___", 498}, {"BOTH_B5_TR___", 499}, {"BOTH_B5_T____", 500}, {"BOTH_B5_TL___", 501},
    {"BOTH_B5__L___", 502}, {"BOTH_B5_BL___", 503}, {"BOTH_D5_BR___", 504}, {"BOTH_D5__R___", 505}, {"BOTH_D5_TR___", 506},
    {"BOTH_D5_TL___", 507}, {"BOTH_D5__L___", 508}, {"BOTH_D5_BL___", 509}, {"BOTH_D5_B____", 510}, {"BOTH_A6_T__B_", 511},
    {"BOTH_A6__L__R", 512}, {"BOTH_A6__R__L", 513}, {"BOTH_A6_TL_BR", 514}, {"BOTH_A6_BR_TL", 515}, {"BOTH_A6_BL_TR", 516},
    {"BOTH_A6_TR_BL", 517}, {"BOTH_T6_BR__R", 518}, {"BOTH_T6_BR_TL", 519}, {"BOTH_T6_BR__L", 520}, {"BOTH_T6_BR_BL", 521},
    {"BOTH_T6__R_TR", 522}, {"BOTH_T6__R_TL", 523}, {"BOTH_T6__R__L", 524}, {"BOTH_T6__R_BL", 525}, {"BOTH_T6_TR_BR", 526},
    {"BOTH_T6_TR_TL", 527}, {"BOTH_T6_TR__L", 528}, {"BOTH_T6_TR_BL", 529}, {"BOTH_T6_T__BR", 530}, {"BOTH_T6_T___R", 531},
    {"BOTH_T6_T__TR", 532}, {"BOTH_T6_T__TL", 533}, {"BOTH_T6_T___L", 534}, {"BOTH_T6_T__BL", 535}, {"BOTH_T6_TL_BR", 536},
    {"BOTH_T6_TL_BL", 537}, {"BOTH_T6__L_BR", 538}, {"BOTH_T6__L__R", 539}, {"BOTH_T6__L_TL", 540}, {"BOTH_T6_BL_BR", 541},
    {"BOTH_T6_BL__R", 542}, {"BOTH_T6_BL_TR", 543}, {"BOTH_T6_BL__L", 544}, {"BOTH_T6_BR_TR", 545}, {"BOTH_T6_BR_T_", 546},
    {"BOTH_T6__R_BR", 547}, {"BOTH_T6__R_T_", 548}, {"BOTH_T6_TR__R", 549}, {"BOTH_T6_TR_T_", 550}, {"BOTH_T6_TL__R", 551},
    {"BOTH_T6_TL_TR", 552}, {"BOTH_T6_TL_T_", 553}, {"BOTH_T6_TL__L", 554}, {"BOTH_T6__L_TR", 555}, {"BOTH_T6__L_T_", 556},
    {"BOTH_T6__L_BL", 557}, {"BOTH_T6_BL_T_", 558}, {"BOTH_T6_BL_TL", 559}, {"BOTH_S6_S6_T_", 560}, {"BOTH_S6_S6__L", 561},
    {"BOTH_S6_S6__R", 562}, {"BOTH_S6_S6_TL", 563}, {"BOTH_S6_S6_BR", 564}, {"BOTH_S6_S6_BL", 565}, {"BOTH_S6_S6_TR", 566},
    {"BOTH_R6_B__S6", 567}, {"BOTH_R6__L_S6", 568}, {"BOTH_R6__R_S6", 569}, {"BOTH_R6_TL_S6", 570}, {"BOTH_R6_BR_S6", 571},
    {"BOTH_R6_BL_S6", 572}, {"BOTH_R6_TR_S6", 573}, {"BOTH_B6_BR___", 574}, {"BOTH_B6__R___", 575}, {"BOTH_B6_TR___", 576},
    {"BOTH_B6_T____", 577}, {"BOTH_B6_TL___", 578}, {"BOTH_B6__L___", 579}, {"BOTH_B6_BL___", 580}, {"BOTH_D6_BR___", 581},
    {"BOTH_D6__R___", 582}, {"BOTH_D6_TR___", 583}, {"BOTH_D6_TL___", 584}, {"BOTH_D6__L___", 585}, {"BOTH_D6_BL___", 586},
    {"BOTH_D6_B____", 587}, {"BOTH_A7_T__B_", 588}, {"BOTH_A7__L__R", 589}, {"BOTH_A7__R__L", 590}, {"BOTH_A7_TL_BR", 591},
    {"BOTH_A7_BR_TL", 592}, {"BOTH_A7_BL_TR", 593}, {"BOTH_A7_TR_BL", 594}, {"BOTH_T7_BR__R", 595}, {"BOTH_T7_BR_TL", 596},
    {"BOTH_T7_BR__L", 597}, {"BOTH_T7_BR_BL", 598}, {"BOTH_T7__R_TR", 599}, {"BOTH_T7__R_TL", 600}, {"BOTH_T7__R__L", 601},
    {"BOTH_T7__R_BL", 602}, {"BOTH_T7_TR_BR", 603}, {"BOTH_T7_TR_TL", 604}, {"BOTH_T7_TR__L", 605}, {"BOTH_T7_TR_BL", 606},
    {"BOTH_T7_T__BR", 607}, {"BOTH_T7_T___R", 608}, {"BOTH_T7_T__TR", 609}, {"BOTH_T7_T__TL", 610}, {"BOTH_T7_T___L", 611},
    {"BOTH_T7_T__BL", 612}, {"BOTH_T7_TL_BR", 613}, {"BOTH_T7_TL_BL", 614}, {"BOTH_T7__L_BR", 615}, {"BOTH_T7__L__R", 616},
    {"BOTH_T7__L_TL", 617}, {"BOTH_T7_BL_BR", 618}, {"BOTH_T7_BL__R", 619}, {"BOTH_T7_BL_TR", 620}, {"BOTH_T7_BL__L", 621},
    {"BOTH_T7_BR_TR", 622}, {"BOTH_T7_BR_T_", 623}, {"BOTH_T7__R_BR", 624}, {"BOTH_T7__R_T_", 625}, {"BOTH_T7_TR__R", 626},
    {"BOTH_T7_TR_T_", 627}, {"BOTH_T7_TL__R", 628}, {"BOTH_T7_TL_TR", 629}, {"BOTH_T7_TL_T_", 630}, {"BOTH_T7_TL__L", 631},
    {"BOTH_T7__L_TR", 632}, {"BOTH_T7__L_T_", 633}, {"BOTH_T7__L_BL", 634}, {"BOTH_T7_BL_T_", 635}, {"BOTH_T7_BL_TL", 636},
    {"BOTH_S7_S7_T_", 637}, {"BOTH_S7_S7__L", 638}, {"BOTH_S7_S7__R", 639}, {"BOTH_S7_S7_TL", 640}, {"BOTH_S7_S7_BR", 641},
    {"BOTH_S7_S7_BL", 642}, {"BOTH_S7_S7_TR", 643}, {"BOTH_R7_B__S7", 644}, {"BOTH_R7__L_S7", 645}, {"BOTH_R7__R_S7", 646},
    {"BOTH_R7_TL_S7", 647}, {"BOTH_R7_BR_S7", 648}, {"BOTH_R7_BL_S7", 649}, {"BOTH_R7_TR_S7", 650}, {"BOTH_B7_BR___", 651},
    {"BOTH_B7__R___", 652}, {"BOTH_B7_TR___", 653}, {"BOTH_B7_T____", 654}, {"BOTH_B7_TL___", 655}, {"BOTH_B7__L___", 656},
    {"BOTH_B7_BL___", 657}, {"BOTH_D7_BR___", 658}, {"BOTH_D7__R___", 659}, {"BOTH_D7_TR___", 660}, {"BOTH_D7_TL___", 661},
    {"BOTH_D7__L___", 662}, {"BOTH_D7_BL___", 663}, {"BOTH_D7_B____", 664}, {"BOTH_P1_S1_T_", 665}, {"BOTH_P1_S1_TR", 666},
    {"BOTH_P1_S1_TL", 667}, {"BOTH_P1_S1_BL", 668}, {"BOTH_P1_S1_BR", 669}, {"BOTH_K1_S1_T_", 670}, {"BOTH_K1_S1_TR", 671},
    {"BOTH_K1_S1_TL", 672}, {"BOTH_K1_S1_BL", 673}, {"BOTH_K1_S1_B_", 674}, {"BOTH_K1_S1_BR", 675}, {"BOTH_V1_BR_S1", 676},
    {"BOTH_V1__R_S1", 677}, {"BOTH_V1_TR_S1", 678}, {"BOTH_V1_T__S1", 679}, {"BOTH_V1_TL_S1", 680}, {"BOTH_V1__L_S1", 681},
    {"BOTH_V1_BL_S1", 682}, {"BOTH_V1_B__S1", 683}, {"BOTH_H1_S1_T_", 684}, {"BOTH_H1_S1_TR", 685}, {"BOTH_H1_S1_TL", 686},
    {"BOTH_H1_S1_BL", 687}, {"BOTH_H1_S1_B_", 688}, {"BOTH_H1_S1_BR", 689}, {"BOTH_P6_S6_T_", 690}, {"BOTH_P6_S6_TR", 691},
    {"BOTH_P6_S6_TL", 692}, {"BOTH_P6_S6_BL", 693}, {"BOTH_P6_S6_BR", 694}, {"BOTH_K6_S6_T_", 695}, {"BOTH_K6_S6_TR", 696},
    {"BOTH_K6_S6_TL", 697}, {"BOTH_K6_S6_BL", 698}, {"BOTH_K6_S6_B_", 699}, {"BOTH_K6_S6_BR", 700}, {"BOTH_V6_BR_S6", 701},
    {"BOTH_V6__R_S6", 702}, {"BOTH_V6_TR_S6", 703}, {"BOTH_V6_T__S6", 704}, {"BOTH_V6_TL_S6", 705}, {"BOTH_V6__L_S6", 706},
    {"BOTH_V6_BL_S6", 707}, {"BOTH_V6_B__S6", 708}, {"BOTH_H6_S6_T_", 709}, {"BOTH_H6_S6_TR", 710}, {"BOTH_H6_S6_TL", 711},
    {"BOTH_H6_S6_BL", 712}, {"BOTH_H6_S6_B_", 713}, {"BOTH_H6_S6_BR", 714}, {"BOTH_P7_S7_T_", 715}, {"BOTH_P7_S7_TR", 716},
    {"BOTH_P7_S7_TL", 717}, {"BOTH_P7_S7_BL", 718}, {"BOTH_P7_S7_BR", 719}, {"BOTH_K7_S7_T_", 720}, {"BOTH_K7_S7_TR", 721},
    {"BOTH_K7_S7_TL", 722}, {"BOTH_K7_S7_BL", 723}, {"BOTH_K7_S7_B_", 724}, {"BOTH_K7_S7_BR", 725}, {"BOTH_V7_BR_S7", 726},
    {"BOTH_V7__R_S7", 727}, {"BOTH_V7_TR_S7", 728}, {"BOTH_V7_T__S7", 729}, {"BOTH_V7_TL_S7", 730}, {"BOTH_V7__L_S7", 731},
    {"BOTH_V7_BL_S7", 732}, {"BOTH_V7_B__S7", 733}, {"BOTH_H7_S7_T_", 734}, {"BOTH_H7_S7_TR", 735}, {"BOTH_H7_S7_TL", 736},
    {"BOTH_H7_S7_BL", 737}, {"BOTH_H7_S7_B_", 738}, {"BOTH_H7_S7_BR", 739}, {"BOTH_LK_S_DL_S_B_1_L", 740},
    {"BOTH_LK_S_DL_S_B_1_W", 741}, {"BOTH_LK_S_DL_S_L_1", 742}, {"BOTH_LK_S_DL_S_SB_1_L", 743}, {"BOTH_LK_S_DL_S_SB_1_W", 744},
    {"BOTH_LK_S_DL_T_B_1_L", 745}, {"BOTH_LK_S_DL_T_B_1_W", 746}, {"BOTH_LK_S_DL_T_L_1", 747}, {"BOTH_LK_S_DL_T_SB_1_L", 748},
    {"BOTH_LK_S_DL_T_SB_1_W", 749}, {"BOTH_LK_S_ST_S_B_1_L", 750}, {"BOTH_LK_S_ST_S_B_1_W", 751}, {"BOTH_LK_S_ST_S_L_1", 752},
    {"BOTH_LK_S_ST_S_SB_1_L", 753}, {"BOTH_LK_S_ST_S_SB_1_W", 754}, {"BOTH_LK_S_ST_T_B_1_L", 755}, {"BOTH_LK_S_ST_T_B_1_W", 756},
    {"BOTH_LK_S_ST_T_L_1", 757}, {"BOTH_LK_S_ST_T_SB_1_L", 758}, {"BOTH_LK_S_ST_T_SB_1_W", 759}, {"BOTH_LK_S_S_S_B_1_L", 760},
    {"BOTH_LK_S_S_S_B_1_W", 761}, {"BOTH_LK_S_S_S_L_1", 762}, {"BOTH_LK_S_S_S_SB_1_L", 763}, {"BOTH_LK_S_S_S_SB_1_W", 764},
    {"BOTH_LK_S_S_T_B_1_L", 765}, {"BOTH_LK_S_S_T_B_1_W", 766}, {"BOTH_LK_S_S_T_L_1", 767}, {"BOTH_LK_S_S_T_SB_1_L", 768},
    {"BOTH_LK_S_S_T_SB_1_W", 769}, {"BOTH_LK_DL_DL_S_B_1_L", 770}, {"BOTH_LK_DL_DL_S_B_1_W", 771}, {"BOTH_LK_DL_DL_S_L_1", 772},
    {"BOTH_LK_DL_DL_S_SB_1_L", 773}, {"BOTH_LK_DL_DL_S_SB_1_W", 774}, {"BOTH_LK_DL_DL_T_B_1_L", 775}, {"BOTH_LK_DL_DL_T_B_1_W", 776},
    {"BOTH_LK_DL_DL_T_L_1", 777}, {"BOTH_LK_DL_DL_T_SB_1_L", 778}, {"BOTH_LK_DL_DL_T_SB_1_W", 779}, {"BOTH_LK_DL_ST_S_B_1_L", 780},
    {"BOTH_LK_DL_ST_S_B_1_W", 781}, {"BOTH_LK_DL_ST_S_L_1", 782}, {"BOTH_LK_DL_ST_S_SB_1_L", 783}, {"BOTH_LK_DL_ST_S_SB_1_W", 784},
    {"BOTH_LK_DL_ST_T_B_1_L", 785}, {"BOTH_LK_DL_ST_T_B_1_W", 786}, {"BOTH_LK_DL_ST_T_L_1", 787}, {"BOTH_LK_DL_ST_T_SB_1_L", 788},
    {"BOTH_LK_DL_ST_T_SB_1_W", 789}, {"BOTH_LK_DL_S_S_B_1_L", 790}, {"BOTH_LK_DL_S_S_B_1_W", 791}, {"BOTH_LK_DL_S_S_L_1", 792},
    {"BOTH_LK_DL_S_S_SB_1_L", 793}, {"BOTH_LK_DL_S_S_SB_1_W", 794}, {"BOTH_LK_DL_S_T_B_1_L", 795}, {"BOTH_LK_DL_S_T_B_1_W", 796},
    {"BOTH_LK_DL_S_T_L_1", 797}, {"BOTH_LK_DL_S_T_SB_1_L", 798}, {"BOTH_LK_DL_S_T_SB_1_W", 799}, {"BOTH_LK_ST_DL_S_B_1_L", 800},
    {"BOTH_LK_ST_DL_S_B_1_W", 801}, {"BOTH_LK_ST_DL_S_L_1", 802}, {"BOTH_LK_ST_DL_S_SB_1_L", 803}, {"BOTH_LK_ST_DL_S_SB_1_W", 804},
    {"BOTH_LK_ST_DL_T_B_1_L", 805}, {"BOTH_LK_ST_DL_T_B_1_W", 806}, {"BOTH_LK_ST_DL_T_L_1", 807}, {"BOTH_LK_ST_DL_T_SB_1_L", 808},
    {"BOTH_LK_ST_DL_T_SB_1_W", 809}, {"BOTH_LK_ST_ST_S_B_1_L", 810}, {"BOTH_LK_ST_ST_S_B_1_W", 811}, {"BOTH_LK_ST_ST_S_L_1", 812},
    {"BOTH_LK_ST_ST_S_SB_1_L", 813}, {"BOTH_LK_ST_ST_S_SB_1_W", 814}, {"BOTH_LK_ST_ST_T_B_1_L", 815}, {"BOTH_LK_ST_ST_T_B_1_W", 816},
    {"BOTH_LK_ST_ST_T_L_1", 817}, {"BOTH_LK_ST_ST_T_SB_1_L", 818}, {"BOTH_LK_ST_ST_T_SB_1_W", 819}, {"BOTH_LK_ST_S_S_B_1_L", 820},
    {"BOTH_LK_ST_S_S_B_1_W", 821}, {"BOTH_LK_ST_S_S_L_1", 822}, {"BOTH_LK_ST_S_S_SB_1_L", 823}, {"BOTH_LK_ST_S_S_SB_1_W", 824},
    {"BOTH_LK_ST_S_T_B_1_L", 825}, {"BOTH_LK_ST_S_T_B_1_W", 826}, {"BOTH_LK_ST_S_T_L_1", 827}, {"BOTH_LK_ST_S_T_SB_1_L", 828},
    {"BOTH_LK_ST_S_T_SB_1_W", 829}, {"BOTH_LK_S_S_S_L_2", 830}, {"BOTH_LK_S_S_T_L_2", 831}, {"BOTH_LK_DL_DL_S_L_2", 832},
    {"BOTH_LK_DL_DL_T_L_2", 833}, {"BOTH_LK_ST_ST_S_L_2", 834}, {"BOTH_LK_ST_ST_T_L_2", 835}, {"BOTH_BF2RETURN", 836},
    {"BOTH_BF2BREAK", 837}, {"BOTH_BF2LOCK", 838}, {"BOTH_BF1RETURN", 839}, {"BOTH_BF1BREAK", 840}, {"BOTH_BF1LOCK", 841},
    {"BOTH_CWCIRCLE_R2__R_S1", 842}, {"BOTH_CCWCIRCLE_R2__L_S1", 843}, {"BOTH_CWCIRCLE_A2__L__R", 844},
    {"BOTH_CCWCIRCLE_A2__R__L", 845}, {"BOTH_CWCIRCLEBREAK", 846}, {"BOTH_CCWCIRCLEBREAK", 847}, {"BOTH_CWCIRCLELOCK", 848},
    {"BOTH_CCWCIRCLELOCK", 849}, {"BOTH_SABERFAST_STANCE", 850}, {"BOTH_SABERSLOW_STANCE", 851}, {"BOTH_SABERDUAL_STANCE", 852},
    {"BOTH_SABERSTAFF_STANCE", 853}, {"BOTH_A2_STABBACK1", 854}, {"BOTH_ATTACK_BACK", 855}, {"BOTH_JUMPFLIPSLASHDOWN1", 856},
    {"BOTH_JUMPFLIPSTABDOWN", 857}, {"BOTH_FORCELEAP2_T__B_", 858}, {"BOTH_LUNGE2_B__T_", 859}, {"BOTH_CROUCHATTACKBACK1", 860},
    {"BOTH_JUMPATTACK6", 861}, {"BOTH_JUMPATTACK7", 862}, {"BOTH_SPINATTACK6", 863}, {"BOTH_SPINATTACK7", 864},
    {"BOTH_S1_S6", 865}, {"BOTH_S6_S1", 866}, {"BOTH_S1_S7", 867}, {"BOTH_S7_S1", 868}, {"BOTH_FORCELONGLEAP_START", 869},
    {"BOTH_FORCELONGLEAP_ATTACK", 870}, {"BOTH_FORCELONGLEAP_LAND", 871}, {"BOTH_FORCEWALLRUNFLIP_START", 872},
    {"BOTH_FORCEWALLRUNFLIP_END", 873}, {"BOTH_FORCEWALLRUNFLIP_ALT", 874}, {"BOTH_FORCEWALLREBOUND_FORWARD", 875},
    {"BOTH_FORCEWALLREBOUND_LEFT", 876}, {"BOTH_FORCEWALLREBOUND_BACK", 877}, {"BOTH_FORCEWALLREBOUND_RIGHT", 878},
    {"BOTH_FORCEWALLHOLD_FORWARD", 879}, {"BOTH_FORCEWALLHOLD_LEFT", 880}, {"BOTH_FORCEWALLHOLD_BACK", 881},
    {"BOTH_FORCEWALLHOLD_RIGHT", 882}, {"BOTH_FORCEWALLRELEASE_FORWARD", 883}, {"BOTH_FORCEWALLRELEASE_LEFT", 884},
    {"BOTH_FORCEWALLRELEASE_BACK", 885}, {"BOTH_FORCEWALLRELEASE_RIGHT", 886}, {"BOTH_A7_KICK_F", 887},
    {"BOTH_A7_KICK_B", 888}, {"BOTH_A7_KICK_R", 889}, {"BOTH_A7_KICK_L", 890}, {"BOTH_A7_KICK_S", 891},
    {"BOTH_A7_KICK_BF", 892}, {"BOTH_A7_KICK_BF_STOP", 893}, {"BOTH_A7_KICK_RL", 894}, {"BOTH_A7_KICK_F_AIR", 895},
    {"BOTH_A7_KICK_B_AIR", 896}, {"BOTH_A7_KICK_R_AIR", 897}, {"BOTH_A7_KICK_L_AIR", 898}, {"BOTH_FLIP_ATTACK7", 899},
    {"BOTH_FLIP_HOLD7", 900}, {"BOTH_FLIP_LAND", 901}, {"BOTH_PULL_IMPALE_STAB", 902}, {"BOTH_PULL_IMPALE_SWING", 903},
    {"BOTH_PULLED_INAIR_B", 904}, {"BOTH_PULLED_INAIR_F", 905}, {"BOTH_STABDOWN", 906}, {"BOTH_STABDOWN_STAFF", 907},
    {"BOTH_STABDOWN_DUAL", 908}, {"BOTH_A6_SABERPROTECT", 909}, {"BOTH_A7_SOULCAL", 910}, {"BOTH_A1_SPECIAL", 911},
    {"BOTH_A2_SPECIAL", 912}, {"BOTH_A3_SPECIAL", 913}, {"BOTH_ROLL_STAB", 914}, {"BOTH_STAND1", 915},
    {"BOTH_STAND1IDLE1", 916}, {"BOTH_STAND2", 917}, {"BOTH_STAND2IDLE1", 918}, {"BOTH_STAND2IDLE2", 919},
    {"BOTH_STAND3", 920}, {"BOTH_STAND3IDLE1", 921}, {"BOTH_STAND4", 922}, {"BOTH_STAND5", 923}, {"BOTH_STAND5IDLE1", 924},
    {"BOTH_STAND6", 925}, {"BOTH_STAND8", 926}, {"BOTH_STAND1TO2", 927}, {"BOTH_STAND2TO1", 928}, {"BOTH_STAND2TO4", 929},
    {"BOTH_STAND4TO2", 930}, {"BOTH_STAND4TOATTACK2", 931}, {"BOTH_STANDUP2", 932}, {"BOTH_STAND5TOSIT3", 933},
    {"BOTH_STAND1TOSTAND5", 934}, {"BOTH_STAND5TOSTAND1", 935}, {"BOTH_STAND5TOAIM", 936}, {"BOTH_STAND5STARTLEDLOOKLEFT", 937},
    {"BOTH_STARTLEDLOOKLEFTTOSTAND5", 938}, {"BOTH_STAND5TOSTAND8", 939}, {"BOTH_STAND7TOSTAND8", 940},
    {"BOTH_STAND8TOSTAND5", 941}, {"BOTH_STAND9", 942}, {"BOTH_STAND9IDLE1", 943}, {"BOTH_STAND5SHIFTWEIGHT", 944},
    {"BOTH_STAND5SHIFTWEIGHTSTART", 945}, {"BOTH_STAND5SHIFTWEIGHTSTOP", 946}, {"BOTH_STAND5TURNLEFTSTART", 947},
    {"BOTH_STAND5TURNLEFTSTOP", 948}, {"BOTH_STAND5TURNRIGHTSTART", 949}, {"BOTH_STAND5TURNRIGHTSTOP", 950},
    {"BOTH_STAND5LOOK180LEFTSTART", 951}, {"BOTH_STAND5LOOK180LEFTSTOP", 952}, {"BOTH_CONSOLE1START", 953},
    {"BOTH_CONSOLE1", 954}, {"BOTH_CONSOLE1STOP", 955}, {"BOTH_CONSOLE2START", 956}, {"BOTH_CONSOLE2", 957},
    {"BOTH_CONSOLE2STOP", 958}, {"BOTH_CONSOLE2HOLDCOMSTART", 959}, {"BOTH_CONSOLE2HOLDCOMSTOP", 960},
    {"BOTH_GUARD_LOOKAROUND1", 961}, {"BOTH_GUARD_IDLE1", 962}, {"BOTH_GESTURE1", 963}, {"BOTH_GESTURE2", 964},
    {"BOTH_WALK1TALKCOMM1", 965}, {"BOTH_TALK1", 966}, {"BOTH_TALK2", 967}, {"BOTH_TALKCOMM1START", 968},
    {"BOTH_TALKCOMM1", 969}, {"BOTH_TALKCOMM1STOP", 970}, {"BOTH_TALKGESTURE1", 971}, {"BOTH_HEADTILTLSTART", 972},
    {"BOTH_HEADTILTLSTOP", 973}, {"BOTH_HEADTILTRSTART", 974}, {"BOTH_HEADTILTRSTOP", 975}, {"BOTH_HEADNOD", 976},
    {"BOTH_HEADSHAKE", 977}, {"BOTH_SIT2HEADTILTLSTART", 978}, {"BOTH_SIT2HEADTILTLSTOP", 979}, {"BOTH_REACH1START", 980},
    {"BOTH_REACH1STOP", 981}, {"BOTH_COME_ON1", 982}, {"BOTH_STEADYSELF1", 983}, {"BOTH_STEADYSELF1END", 984},
    {"BOTH_SILENCEGESTURE1", 985}, {"BOTH_REACHFORSABER1", 986}, {"BOTH_SABERKILLER1", 987}, {"BOTH_SABERKILLEE1", 988},
    {"BOTH_HUGGER1", 989}, {"BOTH_HUGGERSTOP1", 990}, {"BOTH_HUGGEE1", 991}, {"BOTH_HUGGEESTOP1", 992},
    {"BOTH_SABERTHROW1START", 993}, {"BOTH_SABERTHROW1STOP", 994}, {"BOTH_SABERTHROW2START", 995}, {"BOTH_SABERTHROW2STOP", 996},
    {"BOTH_SIT1", 997}, {"BOTH_SIT2", 998}, {"BOTH_SIT3", 999}, {"BOTH_SIT2TOSTAND5", 1000}, {"BOTH_STAND5TOSIT2", 1001},
    {"BOTH_SIT2TOSIT4", 1002}, {"BOTH_SIT3TOSTAND5", 1003}, {"BOTH_CROUCH1", 1004}, {"BOTH_CROUCH1IDLE", 1005},
    {"BOTH_CROUCH1WALK", 1006}, {"BOTH_CROUCH1WALKBACK", 1007}, {"BOTH_UNCROUCH1", 1008}, {"BOTH_CROUCH2TOSTAND1", 1009},
    {"BOTH_CROUCH3", 1010}, {"BOTH_UNCROUCH3", 1011}, {"BOTH_CROUCH4", 1012}, {"BOTH_UNCROUCH4", 1013},
    {"BOTH_GUNSIT1", 1014}, {"BOTH_VS_MOUNT_L", 1015}, {"BOTH_VS_DISMOUNT_L", 1016}, {"BOTH_VS_MOUNT_R", 1017},
    {"BOTH_VS_DISMOUNT_R", 1018}, {"BOTH_VS_MOUNTJUMP_L", 1019}, {"BOTH_VS_MOUNTTHROW", 1020}, {"BOTH_VS_MOUNTTHROW_L", 1021},
    {"BOTH_VS_MOUNTTHROW_R", 1022}, {"BOTH_VS_MOUNTTHROWEE", 1023}, {"BOTH_VS_LOOKLEFT", 1024}, {"BOTH_VS_LOOKRIGHT", 1025},
    {"BOTH_VS_TURBO", 1026}, {"BOTH_VS_REV", 1027}, {"BOTH_VS_AIR", 1028}, {"BOTH_VS_AIR_G", 1029}, {"BOTH_VS_AIR_SL", 1030},
    {"BOTH_VS_AIR_SR", 1031}, {"BOTH_VS_LAND", 1032}, {"BOTH_VS_LAND_G", 1033}, {"BOTH_VS_LAND_SL", 1034},
    {"BOTH_VS_LAND_SR", 1035}, {"BOTH_VS_IDLE", 1036}, {"BOTH_VS_IDLE_G", 1037}, {"BOTH_VS_IDLE_SL", 1038},
    {"BOTH_VS_IDLE_SR", 1039}, {"BOTH_VS_LEANL", 1040}, {"BOTH_VS_LEANL_G", 1041}, {"BOTH_VS_LEANL_SL", 1042},
    {"BOTH_VS_LEANL_SR", 1043}, {"BOTH_VS_LEANR", 1044}, {"BOTH_VS_LEANR_G", 1045}, {"BOTH_VS_LEANR_SL", 1046},
    {"BOTH_VS_LEANR_SR", 1047}, {"BOTH_VS_ATL_S", 1048}, {"BOTH_VS_ATR_S", 1049}, {"BOTH_VS_ATR_TO_L_S", 1050},
    {"BOTH_VS_ATL_TO_R_S", 1051}, {"BOTH_VS_ATR_G", 1052}, {"BOTH_VS_ATL_G", 1053}, {"BOTH_VS_ATF_G", 1054},
    {"BOTH_VS_PAIN1", 1055}, {"BOTH_VT_MOUNT_L", 1056}, {"BOTH_VT_MOUNT_R", 1057}, {"BOTH_VT_MOUNT_B", 1058},
    {"BOTH_VT_DISMOUNT", 1059}, {"BOTH_VT_DISMOUNT_L", 1060}, {"BOTH_VT_DISMOUNT_R", 1061}, {"BOTH_VT_WALK_FWD", 1062},
    {"BOTH_VT_WALK_REV", 1063}, {"BOTH_VT_WALK_FWD_L", 1064}, {"BOTH_VT_WALK_FWD_R", 1065}, {"BOTH_VT_RUN_FWD", 1066},
    {"BOTH_VT_RUN_REV", 1067}, {"BOTH_VT_RUN_FWD_L", 1068}, {"BOTH_VT_RUN_FWD_R", 1069}, {"BOTH_VT_SLIDEF", 1070},
    {"BOTH_VT_AIR", 1071}, {"BOTH_VT_ATB", 1072}, {"BOTH_VT_PAIN1", 1073}, {"BOTH_VT_DEATH1", 1074}, {"BOTH_VT_STAND", 1075},
    {"BOTH_VT_BUCK", 1076}, {"BOTH_VT_LAND", 1077}, {"BOTH_VT_TURBO", 1078}, {"BOTH_VT_IDLE_SL", 1079},
    {"BOTH_VT_IDLE_SR", 1080}, {"BOTH_VT_IDLE", 1081}, {"BOTH_VT_IDLE1", 1082}, {"BOTH_VT_IDLE_S", 1083},
    {"BOTH_VT_IDLE_G", 1084}, {"BOTH_VT_IDLE_T", 1085}, {"BOTH_VT_ATL_S", 1086}, {"BOTH_VT_ATR_S", 1087},
    {"BOTH_VT_ATR_TO_L_S", 1088}, {"BOTH_VT_ATL_TO_R_S", 1089}, {"BOTH_VT_ATR_G", 1090}, {"BOTH_VT_ATL_G", 1091},
    {"BOTH_VT_ATF_G", 1092}, {"BOTH_DEATH14_UNGRIP", 1097}, {"BOTH_DEATH14_SITUP", 1098}, {"BOTH_KNEES1", 1099},
    {"BOTH_KNEES2", 1100}, {"BOTH_KNEES2TO1", 1101}, {"BOTH_WALK1", 1102}, {"BOTH_WALK2", 1103}, {"BOTH_WALK_STAFF", 1104},
    {"BOTH_WALKBACK_STAFF", 1105}, {"BOTH_WALK_DUAL", 1106}, {"BOTH_WALKBACK_DUAL", 1107}, {"BOTH_WALK5", 1108},
    {"BOTH_WALK6", 1109}, {"BOTH_WALK7", 1110}, {"BOTH_RUN1", 1111}, {"BOTH_RUN1START", 1112}, {"BOTH_RUN1STOP", 1113},
    {"BOTH_RUN2", 1114}, {"BOTH_RUN1TORUN2", 1115}, {"BOTH_RUN2TORUN1", 1116}, {"BOTH_RUN4", 1117}, {"BOTH_RUN_STAFF", 1118},
    {"BOTH_RUNBACK_STAFF", 1119}, {"BOTH_RUN_DUAL", 1120}, {"BOTH_RUNBACK_DUAL", 1121}, {"BOTH_STRAFE_LEFT1", 1122},
    {"BOTH_STRAFE_RIGHT1", 1123}, {"BOTH_RUNSTRAFE_LEFT1", 1124}, {"BOTH_RUNSTRAFE_RIGHT1", 1125}, {"BOTH_TURN_LEFT1", 1126},
    {"BOTH_TURN_RIGHT1", 1127}, {"BOTH_TURNSTAND1", 1128}, {"BOTH_TURNSTAND2", 1129}, {"BOTH_TURNSTAND3", 1130},
    {"BOTH_TURNSTAND4", 1131}, {"BOTH_TURNSTAND5", 1132}, {"BOTH_TURNCROUCH1", 1133}, {"BOTH_WALKBACK1", 1134},
    {"BOTH_WALKBACK2", 1135}, {"BOTH_RUNBACK1", 1136}, {"BOTH_RUNBACK2", 1137}, {"BOTH_JUMP1", 1138}, {"BOTH_INAIR1", 1139},
    {"BOTH_LAND1", 1140}, {"BOTH_LAND2", 1141}, {"BOTH_JUMPBACK1", 1142}, {"BOTH_INAIRBACK1", 1143}, {"BOTH_LANDBACK1", 1144},
    {"BOTH_JUMPLEFT1", 1145}, {"BOTH_INAIRLEFT1", 1146}, {"BOTH_LANDLEFT1", 1147}, {"BOTH_JUMPRIGHT1", 1148},
    {"BOTH_INAIRRIGHT1", 1149}, {"BOTH_LANDRIGHT1", 1150}, {"BOTH_FORCEJUMP1", 1151}, {"BOTH_FORCEINAIR1", 1152},
    {"BOTH_FORCELAND1", 1153}, {"BOTH_FORCEJUMPBACK1", 1154}, {"BOTH_FORCEINAIRBACK1", 1155}, {"BOTH_FORCELANDBACK1", 1156},
    {"BOTH_FORCEJUMPLEFT1", 1157}, {"BOTH_FORCEINAIRLEFT1", 1158}, {"BOTH_FORCELANDLEFT1", 1159}, {"BOTH_FORCEJUMPRIGHT1", 1160},
    {"BOTH_FORCEINAIRRIGHT1", 1161}, {"BOTH_FORCELANDRIGHT1", 1162}, {"BOTH_FLIP_F", 1163}, {"BOTH_FLIP_B", 1164},
    {"BOTH_FLIP_L", 1165}, {"BOTH_FLIP_R", 1166}, {"BOTH_ROLL_F", 1167}, {"BOTH_ROLL_B", 1168}, {"BOTH_ROLL_L", 1169},
    {"BOTH_ROLL_R", 1170}, {"BOTH_HOP_F", 1171}, {"BOTH_HOP_B", 1172}, {"BOTH_HOP_L", 1173}, {"BOTH_HOP_R", 1174},
    {"BOTH_DODGE_FL", 1175}, {"BOTH_DODGE_FR", 1176}, {"BOTH_DODGE_BL", 1177}, {"BOTH_DODGE_BR", 1178},
    {"BOTH_DODGE_L", 1179}, {"BOTH_DODGE_R", 1180}, {"BOTH_DODGE_HOLD_FL", 1181}, {"BOTH_DODGE_HOLD_FR", 1182},
    {"BOTH_DODGE_HOLD_BL", 1183}, {"BOTH_DODGE_HOLD_BR", 1184}, {"BOTH_DODGE_HOLD_L", 1185}, {"BOTH_DODGE_HOLD_R", 1186},
    {"BOTH_ENGAGETAUNT", 1187}, {"BOTH_BOW", 1188}, {"BOTH_MEDITATE", 1189}, {"BOTH_MEDITATE_END", 1190},
    {"BOTH_SHOWOFF_FAST", 1191}, {"BOTH_SHOWOFF_MEDIUM", 1192}, {"BOTH_SHOWOFF_STRONG", 1193}, {"BOTH_SHOWOFF_DUAL", 1194},
    {"BOTH_SHOWOFF_STAFF", 1195}, {"BOTH_VICTORY_FAST", 1196}, {"BOTH_VICTORY_MEDIUM", 1197}, {"BOTH_VICTORY_STRONG", 1198},
    {"BOTH_VICTORY_DUAL", 1199}, {"BOTH_VICTORY_STAFF", 1200}, {"BOTH_ARIAL_LEFT", 1201}, {"BOTH_ARIAL_RIGHT", 1202},
    {"BOTH_CARTWHEEL_LEFT", 1203}, {"BOTH_CARTWHEEL_RIGHT", 1204}, {"BOTH_FLIP_LEFT", 1205}, {"BOTH_FLIP_BACK1", 1206},
    {"BOTH_FLIP_BACK2", 1207}, {"BOTH_FLIP_BACK3", 1208}, {"BOTH_BUTTERFLY_LEFT", 1209}, {"BOTH_BUTTERFLY_RIGHT", 1210},
    {"BOTH_WALL_RUN_RIGHT", 1211}, {"BOTH_WALL_RUN_RIGHT_FLIP", 1212}, {"BOTH_WALL_RUN_RIGHT_STOP", 1213},
    {"BOTH_WALL_RUN_LEFT", 1214}, {"BOTH_WALL_RUN_LEFT_FLIP", 1215}, {"BOTH_WALL_RUN_LEFT_STOP", 1216},
    {"BOTH_WALL_FLIP_RIGHT", 1217}, {"BOTH_WALL_FLIP_LEFT", 1218}, {"BOTH_KNOCKDOWN1", 1219}, {"BOTH_KNOCKDOWN2", 1220},
    {"BOTH_KNOCKDOWN3", 1221}, {"BOTH_KNOCKDOWN4", 1222}, {"BOTH_KNOCKDOWN5", 1223}, {"BOTH_GETUP1", 1224},
    {"BOTH_GETUP2", 1225}, {"BOTH_GETUP3", 1226}, {"BOTH_GETUP4", 1227}, {"BOTH_GETUP5", 1228}, {"BOTH_GETUP_CROUCH_F1", 1229},
    {"BOTH_GETUP_CROUCH_B1", 1230}, {"BOTH_FORCE_GETUP_F1", 1231}, {"BOTH_FORCE_GETUP_F2", 1232}, {"BOTH_FORCE_GETUP_B1", 1233},
    {"BOTH_FORCE_GETUP_B2", 1234}, {"BOTH_FORCE_GETUP_B3", 1235}, {"BOTH_FORCE_GETUP_B4", 1236}, {"BOTH_FORCE_GETUP_B5", 1237},
    {"BOTH_FORCE_GETUP_B6", 1238}, {"BOTH_GETUP_BROLL_B", 1239}, {"BOTH_GETUP_BROLL_F", 1240}, {"BOTH_GETUP_BROLL_L", 1241},
    {"BOTH_GETUP_BROLL_R", 1242}, {"BOTH_GETUP_FROLL_B", 1243}, {"BOTH_GETUP_FROLL_F", 1244}, {"BOTH_GETUP_FROLL_L", 1245},
    {"BOTH_GETUP_FROLL_R", 1246}, {"BOTH_WALL_FLIP_BACK1", 1247}, {"BOTH_WALL_FLIP_BACK2", 1248}, {"BOTH_SPIN1", 1249},
    {"BOTH_CEILING_CLING", 1250}, {"BOTH_CEILING_DROP", 1251}, {"BOTH_FJSS_TR_BL", 1252}, {"BOTH_FJSS_TL_BR", 1253},
    {"BOTH_RIGHTHANDCHOPPEDOFF", 1254}, {"BOTH_DEFLECTSLASH__R__L_FIN", 1255}, {"BOTH_BASHED1", 1256},
    {"BOTH_ARIAL_F1", 1257}, {"BOTH_BUTTERFLY_FR1", 1258}, {"BOTH_BUTTERFLY_FL1", 1259}, {"BOTH_BACK_FLIP_UP", 1260},
    {"BOTH_LOSE_SABER", 1261}, {"BOTH_STAFF_TAUNT", 1262}, {"BOTH_DUAL_TAUNT", 1263}, {"BOTH_A6_FB", 1264},
    {"BOTH_A6_LR", 1265}, {"BOTH_A7_HILT", 1266}, {"BOTH_ALORA_SPIN", 1267}, {"BOTH_ALORA_FLIP_1", 1268},
    {"BOTH_ALORA_FLIP_2", 1269}, {"BOTH_ALORA_FLIP_3", 1270}, {"BOTH_ALORA_FLIP_B", 1271}, {"BOTH_ALORA_SPIN_THROW", 1272},
    {"BOTH_ALORA_SPIN_SLASH", 1273}, {"BOTH_ALORA_TAUNT", 1274}, {"BOTH_ROSH_PAIN", 1275}, {"BOTH_ROSH_HEAL", 1276},
    {"BOTH_TAVION_SCEPTERGROUND", 1277}, {"BOTH_TAVION_SWORDPOWER", 1278}, {"BOTH_SCEPTER_START", 1279},
    {"BOTH_SCEPTER_HOLD", 1280}, {"BOTH_SCEPTER_STOP", 1281}, {"BOTH_KYLE_GRAB", 1282}, {"BOTH_KYLE_MISS", 1283},
    {"BOTH_KYLE_PA_1", 1284}, {"BOTH_PLAYER_PA_1", 1285}, {"BOTH_KYLE_PA_2", 1286}, {"BOTH_PLAYER_PA_2", 1287},
    {"BOTH_PLAYER_PA_FLY", 1288}, {"BOTH_KYLE_PA_3", 1289}, {"BOTH_PLAYER_PA_3", 1290}, {"BOTH_PLAYER_PA_3_FLY", 1291},
    {"BOTH_BUCK_RIDER", 1292}, {"BOTH_HOLD_START", 1293}, {"BOTH_HOLD_MISS", 1294}, {"BOTH_HOLD_IDLE", 1295},
    {"BOTH_HOLD_END", 1296}, {"BOTH_HOLD_ATTACK", 1297}, {"BOTH_HOLD_SNIFF", 1298}, {"BOTH_HOLD_DROP", 1299},
    {"BOTH_GRABBED", 1300}, {"BOTH_RELEASED", 1301}, {"BOTH_HANG_IDLE", 1302}, {"BOTH_HANG_ATTACK", 1303},
    {"BOTH_HANG_PAIN", 1304}, {"BOTH_HIT1", 1305}, {"BOTH_LADDER_UP1", 1306}, {"BOTH_LADDER_DWN1", 1307},
    {"BOTH_LADDER_IDLE", 1308}, {"BOTH_FLY_SHIELDED", 1309}, {"BOTH_SWIM_IDLE1", 1310}, {"BOTH_SWIMFORWARD", 1311},
    {"BOTH_SWIMBACKWARD", 1312}, {"BOTH_SLEEP1", 1313}, {"BOTH_SLEEP6START", 1314}, {"BOTH_SLEEP6STOP", 1315},
    {"BOTH_SLEEP1GETUP", 1316}, {"BOTH_SLEEP1GETUP2", 1317}, {"BOTH_CHOKE1START", 1318}, {"BOTH_CHOKE1STARTHOLD", 1319},
    {"BOTH_CHOKE1", 1320}, {"BOTH_CHOKE2", 1321}, {"BOTH_CHOKE3", 1322}, {"BOTH_POWERUP1", 1323}, {"BOTH_TURNON", 1324},
    {"BOTH_TURNOFF", 1325}, {"BOTH_BUTTON1", 1326}, {"BOTH_BUTTON2", 1327}, {"BOTH_BUTTON_HOLD", 1328},
    {"BOTH_BUTTON_RELEASE", 1329}, {"BOTH_RESISTPUSH", 1330}, {"BOTH_FORCEPUSH", 1331}, {"BOTH_FORCEPULL", 1332},
    {"BOTH_MINDTRICK1", 1333}, {"BOTH_MINDTRICK2", 1334}, {"BOTH_FORCELIGHTNING", 1335}, {"BOTH_FORCELIGHTNING_START", 1336},
    {"BOTH_FORCELIGHTNING_HOLD", 1337}, {"BOTH_FORCELIGHTNING_RELEASE", 1338}, {"BOTH_FORCEHEAL_START", 1339},
    {"BOTH_FORCEHEAL_STOP", 1340}, {"BOTH_FORCEHEAL_QUICK", 1341}, {"BOTH_SABERPULL", 1342}, {"BOTH_FORCEGRIP1", 1343},
    {"BOTH_FORCEGRIP3", 1344}, {"BOTH_FORCEGRIP3THROW", 1345}, {"BOTH_FORCEGRIP_HOLD", 1346}, {"BOTH_FORCEGRIP_RELEASE", 1347},
    {"BOTH_TOSS1", 1348}, {"BOTH_TOSS2", 1349}, {"BOTH_FORCE_RAGE", 1350}, {"BOTH_FORCE_2HANDEDLIGHTNING", 1351},
    {"BOTH_FORCE_2HANDEDLIGHTNING_START", 1352}, {"BOTH_FORCE_2HANDEDLIGHTNING_HOLD", 1353}, {"BOTH_FORCE_2HANDEDLIGHTNING_RELEASE", 1354},
    {"BOTH_FORCE_DRAIN", 1355}, {"BOTH_FORCE_DRAIN_START", 1356}, {"BOTH_FORCE_DRAIN_HOLD", 1357}, {"BOTH_FORCE_DRAIN_RELEASE", 1358},
    {"BOTH_FORCE_DRAIN_GRAB_START", 1359}, {"BOTH_FORCE_DRAIN_GRAB_HOLD", 1360}, {"BOTH_FORCE_DRAIN_GRAB_END", 1361},
    {"BOTH_FORCE_DRAIN_GRABBED", 1362}, {"BOTH_FORCE_ABSORB", 1363}, {"BOTH_FORCE_ABSORB_START", 1364},
    {"BOTH_FORCE_ABSORB_END", 1365}, {"BOTH_FORCE_PROTECT", 1366}, {"BOTH_FORCE_PROTECT_FAST", 1367}, {"BOTH_WIND", 1368},
    {"BOTH_STAND_TO_KNEEL", 1369}, {"BOTH_KNEEL_TO_STAND", 1370}, {"BOTH_TUSKENATTACK1", 1371}, {"BOTH_TUSKENATTACK2", 1372},
    {"BOTH_TUSKENATTACK3", 1373}, {"BOTH_TUSKENLUNGE1", 1374}, {"BOTH_TUSKENTAUNT1", 1375}, {"BOTH_COWER1_START", 1376},
    {"BOTH_COWER1", 1377}, {"BOTH_COWER1_STOP", 1378}, {"BOTH_SONICPAIN_START", 1379}, {"BOTH_SONICPAIN_HOLD", 1380},
    {"BOTH_SONICPAIN_END", 1381}, {"BOTH_STAND10", 1382}, {"BOTH_STAND10_TALK1", 1383}, {"BOTH_STAND10_TALK2", 1384},
    {"BOTH_STAND10TOSTAND1", 1385}, {"BOTH_STAND1_TALK1", 1386}, {"BOTH_STAND1_TALK2", 1387}, {"BOTH_STAND1_TALK3", 1388},
    {"BOTH_SIT4", 1389}, {"BOTH_SIT5", 1390}, {"BOTH_SIT5_TALK1", 1391}, {"BOTH_SIT5_TALK2", 1392}, {"BOTH_SIT5_TALK3", 1393},
    {"BOTH_SIT6", 1394}, {"BOTH_SIT7", 1395}, {"TORSO_DROPWEAP1", 1396}, {"TORSO_DROPWEAP4", 1397}, {"TORSO_RAISEWEAP1", 1398},
    {"TORSO_RAISEWEAP4", 1399}, {"TORSO_WEAPONREADY1", 1400}, {"TORSO_WEAPONREADY2", 1401}, {"TORSO_WEAPONREADY3", 1402},
    {"TORSO_WEAPONREADY4", 1403}, {"TORSO_WEAPONREADY10", 1404}, {"TORSO_WEAPONIDLE2", 1405}, {"TORSO_WEAPONIDLE3", 1406},
    {"TORSO_WEAPONIDLE4", 1407}, {"TORSO_WEAPONIDLE10", 1408}, {"TORSO_SURRENDER_START", 1409}, {"TORSO_SURRENDER_STOP", 1410},
    {"TORSO_CHOKING1", 1411}, {"TORSO_HANDSIGNAL1", 1412}, {"TORSO_HANDSIGNAL2", 1413}, {"TORSO_HANDSIGNAL3", 1414},
    {"TORSO_HANDSIGNAL4", 1415}, {"TORSO_HANDSIGNAL5", 1416}, {"LEGS_TURN1", 1417}, {"LEGS_TURN2", 1418},
    {"LEGS_LEAN_LEFT1", 1419}, {"LEGS_LEAN_RIGHT1", 1420}, {"LEGS_CHOKING1", 1421}, {"LEGS_LEFTUP1", 1422},
    {"LEGS_LEFTUP2", 1423}, {"LEGS_LEFTUP3", 1424}, {"LEGS_LEFTUP4", 1425}, {"LEGS_LEFTUP5", 1426}, {"LEGS_RIGHTUP1", 1427},
    {"LEGS_RIGHTUP2", 1428}, {"LEGS_RIGHTUP3", 1429}, {"LEGS_RIGHTUP4", 1430}, {"LEGS_RIGHTUP5", 1431},
    {"LEGS_S1_LUP1", 1432}, {"LEGS_S1_LUP2", 1433}, {"LEGS_S1_LUP3", 1434}, {"LEGS_S1_LUP4", 1435}, {"LEGS_S1_LUP5", 1436},
    {"LEGS_S1_RUP1", 1437}, {"LEGS_S1_RUP2", 1438}, {"LEGS_S1_RUP3", 1439}, {"LEGS_S1_RUP4", 1440}, {"LEGS_S1_RUP5", 1441},
    {"LEGS_S3_LUP1", 1442}, {"LEGS_S3_LUP2", 1443}, {"LEGS_S3_LUP3", 1444}, {"LEGS_S3_LUP4", 1445}, {"LEGS_S3_LUP5", 1446},
    {"LEGS_S3_RUP1", 1447}, {"LEGS_S3_RUP2", 1448}, {"LEGS_S3_RUP3", 1449}, {"LEGS_S3_RUP4", 1450}, {"LEGS_S3_RUP5", 1451},
    {"LEGS_S4_LUP1", 1452}, {"LEGS_S4_LUP2", 1453}, {"LEGS_S4_LUP3", 1454}, {"LEGS_S4_LUP4", 1455}, {"LEGS_S4_LUP5", 1456},
    {"LEGS_S4_RUP1", 1457}, {"LEGS_S4_RUP2", 1458}, {"LEGS_S4_RUP3", 1459}, {"LEGS_S4_RUP4", 1460}, {"LEGS_S4_RUP5", 1461},
    {"LEGS_S5_LUP1", 1462}, {"LEGS_S5_LUP2", 1463}, {"LEGS_S5_LUP3", 1464}, {"LEGS_S5_LUP4", 1465}, {"LEGS_S5_LUP5", 1466},
    {"LEGS_S5_RUP1", 1467}, {"LEGS_S5_RUP2", 1468}, {"LEGS_S5_RUP3", 1469}, {"LEGS_S5_RUP4", 1470}, {"LEGS_S5_RUP5", 1471},
    {"LEGS_S6_LUP1", 1472}, {"LEGS_S6_LUP2", 1473}, {"LEGS_S6_LUP3", 1474}, {"LEGS_S6_LUP4", 1475}, {"LEGS_S6_LUP5", 1476},
    {"LEGS_S6_RUP1", 1477}, {"LEGS_S6_RUP2", 1478}, {"LEGS_S6_RUP3", 1479}, {"LEGS_S6_RUP4", 1480}, {"LEGS_S6_RUP5", 1481},
    {"LEGS_S7_LUP1", 1482}, {"LEGS_S7_LUP2", 1483}, {"LEGS_S7_LUP3", 1484}, {"LEGS_S7_LUP4", 1485}, {"LEGS_S7_LUP5", 1486},
    {"LEGS_S7_RUP1", 1487}, {"LEGS_S7_RUP2", 1488}, {"LEGS_S7_RUP3", 1489}, {"LEGS_S7_RUP4", 1490}, {"LEGS_S7_RUP5", 1491},
    {"LEGS_TURN180", 1492}, {"BOTH_CIN_1", 1493}, {"BOTH_CIN_2", 1494}, {"BOTH_CIN_3", 1495}, {"BOTH_CIN_4", 1496},
    {"BOTH_CIN_5", 1497}, {"BOTH_CIN_6", 1498}, {"BOTH_CIN_7", 1499}, {"BOTH_CIN_8", 1500}, {"BOTH_CIN_9", 1501},
    {"BOTH_CIN_10", 1502}, {"BOTH_CIN_11", 1503}, {"BOTH_CIN_12", 1504}, {"BOTH_CIN_13", 1505}, {"BOTH_CIN_14", 1506},
    {"BOTH_CIN_15", 1507}, {"BOTH_CIN_16", 1508}, {"BOTH_CIN_17", 1509}, {"BOTH_CIN_18", 1510}, {"BOTH_CIN_19", 1511},
    {"BOTH_CIN_20", 1512}, {"BOTH_CIN_21", 1513}, {"BOTH_CIN_22", 1514}, {"BOTH_CIN_23", 1515}, {"BOTH_CIN_24", 1516},
    {"BOTH_CIN_25", 1517}, {"BOTH_CIN_26", 1518}, {"BOTH_CIN_27", 1519}, {"BOTH_CIN_28", 1520}, {"BOTH_CIN_29", 1521},
    {"BOTH_CIN_30", 1522}, {"BOTH_CIN_31", 1523}, {"BOTH_CIN_32", 1524}, {"BOTH_CIN_33", 1525}, {"BOTH_CIN_34", 1526},
    {"BOTH_CIN_35", 1527}, {"BOTH_CIN_36", 1528}, {"BOTH_CIN_37", 1529}, {"BOTH_CIN_38", 1530}, {"BOTH_CIN_39", 1531},
    {"BOTH_CIN_40", 1532}, {"BOTH_CIN_41", 1533}, {"BOTH_CIN_42", 1534}, {"BOTH_CIN_43", 1535}, {"BOTH_CIN_44", 1536},
    {"BOTH_CIN_45", 1537}, {"BOTH_CIN_46", 1538}, {"BOTH_CIN_47", 1539}, {"BOTH_CIN_48", 1540}, {"BOTH_CIN_49", 1541},
    {"BOTH_CIN_50", 1542},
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

/// @a table's entries of @a bit: their names in order, and by lower-cased name.
static NSArray<NSString *> *UDTableOf(const UDMenuTableEntry *table, UDMenuDialects bit, NSDictionary **lookup) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSMutableDictionary *byName = [NSMutableDictionary dictionary];
    for (int i = 0; table[i].name; i++) {
        if (!(table[i].dialects & bit)) continue;
        NSString *name = @(table[i].name);
        [names addObject:name];
        byName[name.lowercaseString] = @(table[i].method);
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
        _itemKeywords = UDTableOf(itemTable, bit, &lookup);
        _itemTable = lookup;
        _menuKeywords = UDTableOf(menuTable, bit, &lookup);
        _menuTable = lookup;
        _scriptCommands = UDTableOf(commandTable, bit, &lookup);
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

+ (UDMenuDialect *)dialectOfGame:(UDGameType)game path:(NSString *)path {
    NSString *lower = path.lowercaseString;
    if (game == UDGameTypeRTCW && [lower hasPrefix:@"ui_mp/"]) return [self wolfMultiplayer];
    if (game == UDGameTypeJediAcademy && [lower hasPrefix:@"ui/jamp/"]) return [self jediAcademyMultiplayer];
    return [self dialectsOfGame:game].firstObject;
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
        return @(types[type]);
    }
    if ([self isOneOf:UDMenuWolf] && type == ITEM_TYPE_MENUMODEL) return @"ITEM_TYPE_MENUMODEL";
    if ([self isOneOf:UDMenuWolfSP] && type == ITEM_TYPE_VALIDFILEFIELD) return @"ITEM_TYPE_VALIDFILEFIELD";
    if ([self isOneOf:UDMenuJA] && type == ITEM_TYPE_TEXTSCROLL) return @"ITEM_TYPE_TEXTSCROLL";
    if ([self isOneOf:UDMenuJAMP] && type == ITEM_TYPE_INTSLIDER) return @"ITEM_TYPE_INTSLIDER";
    return nil;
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

- (int)itemTypeNamed:(const char *)name { return UDIndexOfName(types, name); }
- (int)windowStyleNamed:(const char *)name { return UDIndexOfName(styles, name); }
- (int)alignmentNamed:(const char *)name { return UDIndexOfName(alignment, name); }

- (int)animationNamed:(const char *)name {
    for (int i = 0; i < (int)(sizeof(animTable) / sizeof(animTable[0])); i++) {
        if (strcasecmp(name, animTable[i].name) == 0) {
            return [self isOneOf:UDMenuJASP] ? animTable[i].id : i;
        }
    }
    return -1;
}

- (int)itemFlagNamed:(const char *)name {
    for (int i = 0; itemFlags[i].string; i++) {
        if (strcasecmp(name, itemFlags[i].string) == 0) return itemFlags[i].value;
    }
    return -1;
}

@end
