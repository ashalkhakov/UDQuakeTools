/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuItem.h — the games' itemDef_t and the data of its types
 * (listBoxDef_t, editFieldDef_t, multiDef_t, modelDef_t, Jedi Academy's
 * textScrollDef_t), with Item_Parse and its keywords' functions (ioq3's
 * code/ui/ui_shared.c; what iortcw's and OpenJK's add, and where theirs
 * differ, UDMenuDialect's). An asset (a shader's or a model's), a sound, a
 * skin, is its name here, registered where drawn.
 */

#import "UDMenuWindow.h"

@class UDMenu;

NS_ASSUME_NONNULL_BEGIN

typedef struct {
    int pos;
    int width;
    int maxChars;
} UDMenuColumnInfo;

typedef struct {
    float color[4];
    float low;
    float high;
} UDMenuColorRange;

/// listBoxDef_t
@interface UDMenuListBox : NSObject {
@public
    int startPos;
    int endPos;
    int drawPadding;
    int cursorPos;
    float elementWidth;
    float elementHeight;
    int elementStyle;
    int numColumns;
    UDMenuColumnInfo columnInfo[UD_MAX_LB_COLUMNS];
    NSString *_Nullable doubleClick;
    BOOL notselectable;
    BOOL scrollhidden;          // Jedi Academy
}
@end

/// editFieldDef_t
@interface UDMenuEditField : NSObject {
@public
    float minVal;               // edit field limits
    float maxVal;
    float defVal;
    float range;
    int maxChars;               // for edit fields
    int maxPaintChars;          // for edit fields
    int paintOffset;
}
@end

/// multiDef_t
@interface UDMenuMulti : NSObject {
@public
    NSString *_Nullable cvarList[UD_MAX_MULTI_CVARS];
    NSString *_Nullable cvarStr[UD_MAX_MULTI_CVARS];
    float cvarValue[UD_MAX_MULTI_CVARS];
    int count;
    BOOL strDef;
    BOOL videoMode;             // ioq3's
}
@end

/// modelDef_t
@interface UDMenuModel : NSObject {
@public
    int angle;
    float origin[3];
    float fov_x;
    float fov_y;
    int rotationSpeed;
    // RTCW's model_animplay
    int animated;
    int startframe;
    int numframes;
    int loopframes;
    int fps;
    int frame;
    int oldframe;
    float backlerp;
    int frameTime;
    // Jedi Academy's Ghoul2 model
    float g2mins[3];            // required
    float g2maxs[3];            // required
    float g2scale[3];           // optional
    NSString *_Nullable g2skin; // optional: the skin's name
    int g2anim;                 // optional: UDMenuDialect's animationNamed:
}
@end

/// Jedi Academy's textScrollDef_t
@interface UDMenuTextScroll : NSObject {
@public
    int startPos;
    int endPos;
    float lineHeight;
    int maxLineChars;
    int drawPadding;
    int iLineCount;
    /// pLines: the lines it shows (Item_TextScroll_BuildLines), NSNull for
    /// one to skip.
    NSMutableArray *_Nullable pLines;
}
@end

@interface UDMenuItem : UDMenuWindow {
@public
    UDMenuRect textRect;            // rectangle the text ( if any ) consumes
    int type;                       // text, button, radiobutton, checkbox, textfield, listbox, combo
    int alignment;                  // left center right
    int textalignment;              // ( optional ) alignment for text within rect based on text width
    float textalignx;               // ( optional ) text alignment x coord
    float textaligny;               // ( optional ) text alignment x coord
    float textscale;                // scale percentage from 72pts
    int textStyle;                  // ( optional ) style, normal and shadowed are it for now
    NSString *_Nullable text;       // display text
    __weak UDMenu *_Nullable parent;    // menu owner
    NSString *_Nullable asset;      // the asset's name: a model's (asset_model) or a shader's
    BOOL assetIsModel;
    NSString *_Nullable mouseEnterText; // mouse enter script
    NSString *_Nullable mouseExitText;  // mouse exit script
    NSString *_Nullable mouseEnter;     // mouse enter script
    NSString *_Nullable mouseExit;      // mouse exit script
    NSString *_Nullable action;         // select script
    NSString *_Nullable onFocus;        // select script
    NSString *_Nullable leaveFocus;     // select script
    NSString *_Nullable cvar;           // associated cvar
    NSString *_Nullable cvarTest;       // associated cvar for enable actions
    NSString *_Nullable enableCvar;     // enable, disable, show, or hide based on value, this can contain a list
    int cvarFlags;                      // what type of action to take on cvarenables
    NSString *_Nullable focusSound;
    int numColors;                      // number of color ranges
    UDMenuColorRange colorRanges[UD_MAX_COLOR_RANGES];
    float special;                      // used for feeder id's etc.. diff per type
    int cursorPos;                      // cursor position in characters
    id _Nullable typeData;              // type specific data
    // RTCW's and Jedi Academy's
    int font;                           // RTCW's textfont; Jedi Academy's iMenuFont (font)
    NSString *_Nullable accept;         // RTCW's onAccept, Jedi Academy's accept: run when Enter is pressed
    // RTCW's
    BOOL textSavegameInfo;              // textsavegame
    int colorRangeType;                 // RANGETYPE_ABSOLUTE or RANGETYPE_RELATIVE
    // Jedi Academy's
    NSString *_Nullable text2;          // display text, 2nd line
    float text2alignx;                  // ( optional ) text2 alignment x coord
    float text2aligny;                  // ( optional ) text2 alignment y coord
    NSString *_Nullable descText;       // description text
    int itemFlags;                      // itemDef_t's flags: ITF_ (its window's are flags)
    NSString *_Nullable selectionNext;  // single player's
    NSString *_Nullable selectionPrev;
    int appearanceSlot;                 // order of appearance
    int invertYesNo;
    int xoffset;                        // used for yes/no and multi
    BOOL disabled;                      // multiplayer's: does not get focus or act on its hotkey
    int value;                          // single player's: an auto-wrapped text's lines (its scroll), a multi's value without a cvar
}

/// Item_Init: a text scale of 0.55, the window's defaults.
- (instancetype)init;

/// Item_Parse: "{ keyword value … }" from @a src, its dialect's keywords.
/// NO, an error printed, where a keyword's value does not parse or the file
/// ends.
- (BOOL)parse:(UDMenuSource *)src;

/// The dialect it was read in (its menu's), Team Arena's before.
@property (nonatomic, strong) UDMenuDialect *dialect;
/// Whether its dialect is one of @a dialects.
- (BOOL)is:(UDMenuDialects)dialects;

/// Item_ValidateTypeData: its type's data, made once its type is known
/// (the dialect's types).
- (void)validateTypeData;
/// Item_InitControls: a list box back at its top.
- (void)initControls;

@property (nonatomic, readonly, nullable) UDMenuListBox *listBox;      // typeData, when a list box's
@property (nonatomic, readonly, nullable) UDMenuEditField *editField;  // when an edit field's (text, sliders, …)
@property (nonatomic, readonly, nullable) UDMenuMulti *multi;
@property (nonatomic, readonly, nullable) UDMenuModel *model;
@property (nonatomic, readonly, nullable) UDMenuTextScroll *textScroll;

/// Item_SetScreenCoords: placed at its rectClient from (@a x, @a y).
- (void)setScreenCoordsX:(float)x y:(float)y;
/// Item_UpdatePosition: placed in its menu.
- (void)updatePosition;

@end

NS_ASSUME_NONNULL_END
