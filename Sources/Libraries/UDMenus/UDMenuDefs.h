/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuDefs.h — the menus' limits, window flags, item types, alignments,
 * text styles, borders and window styles: Team Arena's (ioquake3's
 * ui_shared.h and menudef.h), RTCW's (iortcw's) and Jedi Academy's (the
 * values of docs/specs/jka/menus.md's data file). Where two games give a
 * bit different meanings, the dialect says which a file means.
 */

#ifndef UDMenuDefs_h
#define UDMenuDefs_h

// ui_shared.h
#define UD_MAX_COLOR_RANGES         10
#define UD_MAX_LB_COLUMNS           16
#define UD_MAX_TEXTSCROLL_LINES     256     // Jedi Academy: a text scroll's most lines
#define UD_MAX_MULTI_CVARS          64      // a cvar list's most rows, the largest dialect's (each its maxMultiCvars)
#define UD_MAX_SCRIPT_LENGTH        4096    // the longest PC_Script_Parse's buffer (UDMenuDialect)
#define UD_MAX_EDITFIELD            256
#define UD_MAX_MENU_KEYS            255     // RTCW's onKey[]

#define WINDOW_MOUSEOVER            0x00000001  // mouse is over it, non exclusive
#define WINDOW_HASFOCUS             0x00000002  // has cursor focus, exclusive
#define WINDOW_VISIBLE              0x00000004  // is visible
#define WINDOW_GREY                 0x00000008  // is visible but grey ( non-active )
#define WINDOW_DECORATION           0x00000010  // for decoration only, no mouse, keyboard, etc..
#define WINDOW_FADINGOUT            0x00000020  // fading out, non-active
#define WINDOW_FADINGIN             0x00000040  // fading in
#define WINDOW_MOUSEOVERTEXT        0x00000080  // mouse is over it, non exclusive
#define WINDOW_INTRANSITION         0x00000100  // window is in transition
#define WINDOW_FORECOLORSET         0x00000200  // forecolor was explicitly set ( used to color alpha images or not )
#define WINDOW_HORIZONTAL           0x00000400  // for list boxes and sliders, vertical is default this is set of horizontal
#define WINDOW_LB_LEFTARROW         0x00000800  // mouse is over left/up arrow
#define WINDOW_LB_RIGHTARROW        0x00001000  // mouse is over right/down arrow
#define WINDOW_LB_THUMB             0x00002000  // mouse is over thumb
#define WINDOW_LB_PGUP              0x00004000  // mouse is over page up
#define WINDOW_LB_PGDN              0x00008000  // mouse is over page down
#define WINDOW_ORBITING             0x00010000  // item is in orbit
#define WINDOW_OOB_CLICK            0x00020000  // close on out of bounds click
#define WINDOW_WRAPPED              0x00040000  // manually wrap text
#define WINDOW_AUTOWRAPPED          0x00080000  // auto wrap text
#define WINDOW_FORCED               0x00100000  // forced open
#define WINDOW_POPUP                0x00200000  // popup
#define WINDOW_BACKCOLORSET         0x00400000  // backcolor was explicitly set
#define WINDOW_TIMEDVISIBLE         0x00800000  // visibility timing ( NOT implemented )
// RTCW's and Jedi Academy's
#define WINDOW_INACTIVE             0x00000008  // Jedi Academy: there but not usable (Team Arena's grey bit)
#define WINDOW_IGNORE_HUDALPHA      0x01000000  // RTCW: the HUD's alpha not applied to it
#define WINDOW_PLAYERCOLOR          0x01000000  // Jedi Academy: a shader background in the player's colour
#define WINDOW_MODAL                0x02000000  // RTCW multiplayer: a modal menu
#define WINDOW_SCRIPTWAITING        0x02000000  // Jedi Academy single player: a delay holds back a script
#define WINDOW_INTRANSITIONMODEL    0x04000000  // Jedi Academy single player: a model's view is animated
#define WINDOW_IGNORE_ESCAPE        0x08000000  // Jedi Academy single player: Escape leaves the menu open

#define CVAR_ENABLE                 0x00000001
#define CVAR_DISABLE                0x00000002
#define CVAR_SHOW                   0x00000004
#define CVAR_HIDE                   0x00000008
#define CVAR_NOTOGGLE               0x00000010  // RTCW multiplayer: a yes/no not toggled by a click
#define CVAR_SUBSTRING              0x00000010  // Jedi Academy single player: the test looks among a list's words

// Jedi Academy's itemDef_t flags
#define ITF_G2VALID                 0x0001  // the model is a Ghoul2 one (.glm)
#define ITF_ISCHARACTER             0x0002  // it shows the player's character
#define ITF_ISSABER                 0x0004  // it shows the first saber
#define ITF_ISSABER2                0x0008  // it shows the second saber
#define ITF_ISANYSABER              (ITF_ISSABER | ITF_ISSABER2)

// RTCW's color ranges (menudef.h)
#define RANGETYPE_ABSOLUTE          0
#define RANGETYPE_RELATIVE          1

// menudef.h
#define ITEM_TYPE_TEXT              0       // simple text
#define ITEM_TYPE_BUTTON            1       // button, basically text with a border
#define ITEM_TYPE_RADIOBUTTON       2       // toggle button, may be grouped
#define ITEM_TYPE_CHECKBOX          3       // check box
#define ITEM_TYPE_EDITFIELD         4       // editable text, associated with a cvar
#define ITEM_TYPE_COMBO             5       // drop down list
#define ITEM_TYPE_LISTBOX           6       // scrollable list
#define ITEM_TYPE_MODEL             7       // model
#define ITEM_TYPE_OWNERDRAW         8       // owner draw, name specs what it is
#define ITEM_TYPE_NUMERICFIELD      9       // editable text, associated with a cvar
#define ITEM_TYPE_SLIDER            10      // mouse speed, volume, etc.
#define ITEM_TYPE_YESNO             11      // yes no cvar setting
#define ITEM_TYPE_MULTI             12      // multiple list setting, enumerated
#define ITEM_TYPE_BIND              13      // multiple list setting, enumerated
#define ITEM_TYPE_MENUMODEL         14      // RTCW: special menu model
#define ITEM_TYPE_VALIDFILEFIELD    15      // RTCW single player: text must be valid for use in a dos filename
#define ITEM_TYPE_TEXTSCROLL        14      // Jedi Academy: text broken into lines that scroll
#define ITEM_TYPE_INTSLIDER         15      // Jedi Academy multiplayer: a name only

#define ITEM_ALIGN_LEFT             0
#define ITEM_ALIGN_CENTER           1
#define ITEM_ALIGN_RIGHT            2
#define ITEM_ALIGN_CENTER2          3       // RTCW multiplayer: center around the x coord

// RTCW's fonts, an item's textfont (iortcw's menudef.h)
#define UI_FONT_DEFAULT         0   // auto-chose betwen big/reg/small
#define UI_FONT_NORMAL          1
#define UI_FONT_BIG             2
#define UI_FONT_SMALL           3
#define UI_FONT_HANDWRITING     4

// Jedi Academy's font styles, or'd into a font's handle (q_shared.h)
#define UD_JA_STYLE_DROPSHADOW      0x80000000u // drawn first in dark grey, moved down and right
#define UD_JA_STYLE_BLINK           0x40000000u // not drawn every other 128 milliseconds

#define ITEM_TEXTSTYLE_NORMAL           0
#define ITEM_TEXTSTYLE_BLINK            1
#define ITEM_TEXTSTYLE_PULSE            2
#define ITEM_TEXTSTYLE_SHADOWED         3
#define ITEM_TEXTSTYLE_OUTLINED         4
#define ITEM_TEXTSTYLE_OUTLINESHADOWED  5
#define ITEM_TEXTSTYLE_SHADOWEDMORE     6

#define WINDOW_BORDER_NONE          0       // no border
#define WINDOW_BORDER_FULL          1       // full border based on border color ( single pixel )
#define WINDOW_BORDER_HORZ          2       // horizontal borders only
#define WINDOW_BORDER_VERT          3       // vertical borders only
#define WINDOW_BORDER_KCGRADIENT    4       // horizontal border using the gradient bars

#define WINDOW_STYLE_EMPTY          0       // no background
#define WINDOW_STYLE_FILLED         1       // filled with background color
#define WINDOW_STYLE_GRADIENT       2       // gradient bar based on background color
#define WINDOW_STYLE_SHADER         3       // gradient bar based on background color
#define WINDOW_STYLE_TEAMCOLOR      4       // team color
#define WINDOW_STYLE_CINEMATIC      5       // cinematic

#define LISTBOX_TEXT                0x00
#define LISTBOX_IMAGE               0x01

/// rectDef_t
typedef struct {
    float x;    // horiz position
    float y;    // vert position
    float w;    // width
    float h;    // height
} UDMenuRect;

#endif
