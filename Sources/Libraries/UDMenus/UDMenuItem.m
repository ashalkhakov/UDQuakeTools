/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuItem.m — Item_Parse and its keywords' functions (ioq3's
 * code/ui/ui_shared.c, ItemParse_*), each the method of its name.
 *
 * Where C writes a keyword's value through typeData of another type than
 * the keyword's (a list box's "cvar" writes an edit field's limits into
 * the list box's memory) or through none (crashing), the value is read
 * and dropped here; where C checks that there is typeData, so does this.
 * ioq3's Item_ApplyHacks is not here: it changes what Team Arena's menus
 * say (a field's length, the video modes) for ioq3's own run, not what
 * the files say, which is what an editor shows.
 */

#import "UDMenuItem.h"
#import "UDMenu.h"
#import <stdlib.h>

@implementation UDMenuListBox
@end
@implementation UDMenuEditField
@end
@implementation UDMenuMulti
@end
@implementation UDMenuModel
@end

static const char *const itemParseKeywords[][2] = {
    {"name", "ItemParse_name:"},
    {"text", "ItemParse_text:"},
    {"group", "ItemParse_group:"},
    {"asset_model", "ItemParse_asset_model:"},
    {"asset_shader", "ItemParse_asset_shader:"},
    {"model_origin", "ItemParse_model_origin:"},
    {"model_fovx", "ItemParse_model_fovx:"},
    {"model_fovy", "ItemParse_model_fovy:"},
    {"model_rotation", "ItemParse_model_rotation:"},
    {"model_angle", "ItemParse_model_angle:"},
    {"rect", "ItemParse_rect:"},
    {"style", "ItemParse_style:"},
    {"decoration", "ItemParse_decoration:"},
    {"notselectable", "ItemParse_notselectable:"},
    {"wrapped", "ItemParse_wrapped:"},
    {"autowrapped", "ItemParse_autowrapped:"},
    {"horizontalscroll", "ItemParse_horizontalscroll:"},
    {"type", "ItemParse_type:"},
    {"elementwidth", "ItemParse_elementwidth:"},
    {"elementheight", "ItemParse_elementheight:"},
    {"feeder", "ItemParse_feeder:"},
    {"elementtype", "ItemParse_elementtype:"},
    {"columns", "ItemParse_columns:"},
    {"border", "ItemParse_border:"},
    {"bordersize", "ItemParse_bordersize:"},
    {"visible", "ItemParse_visible:"},
    {"ownerdraw", "ItemParse_ownerdraw:"},
    {"align", "ItemParse_align:"},
    {"textalign", "ItemParse_textalign:"},
    {"textalignx", "ItemParse_textalignx:"},
    {"textaligny", "ItemParse_textaligny:"},
    {"textscale", "ItemParse_textscale:"},
    {"textstyle", "ItemParse_textstyle:"},
    {"backcolor", "ItemParse_backcolor:"},
    {"forecolor", "ItemParse_forecolor:"},
    {"bordercolor", "ItemParse_bordercolor:"},
    {"outlinecolor", "ItemParse_outlinecolor:"},
    {"background", "ItemParse_background:"},
    {"onFocus", "ItemParse_onFocus:"},
    {"leaveFocus", "ItemParse_leaveFocus:"},
    {"mouseEnter", "ItemParse_mouseEnter:"},
    {"mouseExit", "ItemParse_mouseExit:"},
    {"mouseEnterText", "ItemParse_mouseEnterText:"},
    {"mouseExitText", "ItemParse_mouseExitText:"},
    {"action", "ItemParse_action:"},
    {"special", "ItemParse_special:"},
    {"cvar", "ItemParse_cvar:"},
    {"maxChars", "ItemParse_maxChars:"},
    {"maxPaintChars", "ItemParse_maxPaintChars:"},
    {"focusSound", "ItemParse_focusSound:"},
    {"cvarFloat", "ItemParse_cvarFloat:"},
    {"cvarStrList", "ItemParse_cvarStrList:"},
    {"cvarFloatList", "ItemParse_cvarFloatList:"},
    {"addColorRange", "ItemParse_addColorRange:"},
    {"ownerdrawFlag", "ItemParse_ownerdrawFlag:"},
    {"enableCvar", "ItemParse_enableCvar:"},
    {"cvarTest", "ItemParse_cvarTest:"},
    {"disableCvar", "ItemParse_disableCvar:"},
    {"showCvar", "ItemParse_showCvar:"},
    {"hideCvar", "ItemParse_hideCvar:"},
    {"cinematic", "ItemParse_cinematic:"},
    {"doubleclick", "ItemParse_doubleClick:"},
    {NULL, NULL}
};

@implementation UDMenuItem

/*
Item_Init
*/
- (instancetype)init {
    self = [super init];
    if (self) {
        textscale = 0.55f;
    }
    return self;
}

+ (NSArray<NSString *> *)keywordNames {
    static NSArray<NSString *> *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ names = [self keywordNames:itemParseKeywords]; });
    return names;
}

+ (SEL)parseSelectorForKeyword:(const char *)keyword {
    static NSDictionary *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ table = [self keywordTable:itemParseKeywords]; });
    return [self selectorForKeyword:keyword inTable:table];
}

- (UDMenuListBox *)listBox { return [typeData isKindOfClass:[UDMenuListBox class]] ? typeData : nil; }
- (UDMenuEditField *)editField { return [typeData isKindOfClass:[UDMenuEditField class]] ? typeData : nil; }
- (UDMenuMulti *)multi { return [typeData isKindOfClass:[UDMenuMulti class]] ? typeData : nil; }
- (UDMenuModel *)model { return [typeData isKindOfClass:[UDMenuModel class]] ? typeData : nil; }

/*
Item_ValidateTypeData
*/
- (void)validateTypeData {
    if (typeData) {
        return;
    }

    if (type == ITEM_TYPE_LISTBOX) {
        typeData = [[UDMenuListBox alloc] init];
    } else if (type == ITEM_TYPE_EDITFIELD || type == ITEM_TYPE_NUMERICFIELD || type == ITEM_TYPE_YESNO || type == ITEM_TYPE_BIND || type == ITEM_TYPE_SLIDER || type == ITEM_TYPE_TEXT) {
        UDMenuEditField *editField = [[UDMenuEditField alloc] init];
        typeData = editField;
        if (type == ITEM_TYPE_EDITFIELD) {
            if (!editField->maxPaintChars) {
                editField->maxPaintChars = UD_MAX_EDITFIELD;
            }
        }
    } else if (type == ITEM_TYPE_MULTI) {
        typeData = [[UDMenuMulti alloc] init];
    } else if (type == ITEM_TYPE_MODEL) {
        typeData = [[UDMenuModel alloc] init];
    }
}

/*
Item_InitControls
*/
- (void)initControls {
    if (type == ITEM_TYPE_LISTBOX) {
        UDMenuListBox *listPtr = self.listBox;
        cursorPos = 0;
        if (listPtr) {
            listPtr->cursorPos = 0;
            listPtr->startPos = 0;
            listPtr->endPos = 0;
            listPtr->cursorPos = 0;
        }
    }
}

/*
Item_SetScreenCoords
*/
- (void)setScreenCoordsX:(float)x y:(float)y {
    if (border != 0) {
        x += borderSize;
        y += borderSize;
    }

    rect.x = x + rectClient.x;
    rect.y = y + rectClient.y;
    rect.w = rectClient.w;
    rect.h = rectClient.h;

    // force the text rects to recompute
    textRect.w = 0;
    textRect.h = 0;
}

/*
Item_UpdatePosition
*/
- (void)updatePosition {
    UDMenu *menu = parent;
    if (menu == nil) {
        return;
    }

    float x = menu->rect.x;
    float y = menu->rect.y;

    if (menu->border != 0) {
        x += menu->borderSize;
        y += menu->borderSize;
    }

    [self setScreenCoordsX:x y:y];
}

#pragma mark - Item Keyword Parse functions

// name <string>
- (BOOL)ItemParse_name:(UDMenuSource *)handle {
    return [handle parseString:&name];
}

// focusSound <string>
- (BOOL)ItemParse_focusSound:(UDMenuSource *)handle {
    NSString *temp;
    if (![handle parseString:&temp]) {
        return NO;
    }
    focusSound = temp;          // DC->registerSound(temp, qfalse)
    return YES;
}

// text <string>
- (BOOL)ItemParse_text:(UDMenuSource *)handle {
    return [handle parseString:&text];
}

// group <string>
- (BOOL)ItemParse_group:(UDMenuSource *)handle {
    return [handle parseString:&group];
}

// asset_model <string>
- (BOOL)ItemParse_asset_model:(UDMenuSource *)handle {
    NSString *temp;
    [self validateTypeData];
    UDMenuModel *modelPtr = self.model;

    if (![handle parseString:&temp]) {
        return NO;
    }
    asset = temp;               // DC->registerModel(temp)
    assetIsModel = YES;
    if (modelPtr) modelPtr->angle = rand() % 360;
    return YES;
}

// asset_shader <string>
- (BOOL)ItemParse_asset_shader:(UDMenuSource *)handle {
    NSString *temp;

    if (![handle parseString:&temp]) {
        return NO;
    }
    asset = temp;               // DC->registerShaderNoMip(temp)
    assetIsModel = NO;
    return YES;
}

// model_origin <number> <number> <number>
- (BOOL)ItemParse_model_origin:(UDMenuSource *)handle {
    [self validateTypeData];
    UDMenuModel *modelPtr = self.model;
    float origin[3];

    if ([handle parseFloat:&origin[0]]) {
        if ([handle parseFloat:&origin[1]]) {
            if ([handle parseFloat:&origin[2]]) {
                if (modelPtr) memcpy(modelPtr->origin, origin, sizeof(origin));
                return YES;
            }
        }
    }
    return NO;
}

// model_fovx <number>
- (BOOL)ItemParse_model_fovx:(UDMenuSource *)handle {
    [self validateTypeData];
    float f;
    if (![handle parseFloat:&f]) {
        return NO;
    }
    if (self.model) self.model->fov_x = f;
    return YES;
}

// model_fovy <number>
- (BOOL)ItemParse_model_fovy:(UDMenuSource *)handle {
    [self validateTypeData];
    float f;
    if (![handle parseFloat:&f]) {
        return NO;
    }
    if (self.model) self.model->fov_y = f;
    return YES;
}

// model_rotation <integer>
- (BOOL)ItemParse_model_rotation:(UDMenuSource *)handle {
    [self validateTypeData];
    int i;
    if (![handle parseInt:&i]) {
        return NO;
    }
    if (self.model) self.model->rotationSpeed = i;
    return YES;
}

// model_angle <integer>
- (BOOL)ItemParse_model_angle:(UDMenuSource *)handle {
    [self validateTypeData];
    int i;
    if (![handle parseInt:&i]) {
        return NO;
    }
    if (self.model) self.model->angle = i;
    return YES;
}

// rect <rectangle>
- (BOOL)ItemParse_rect:(UDMenuSource *)handle {
    return [handle parseRect:&rectClient];
}

// style <integer>
- (BOOL)ItemParse_style:(UDMenuSource *)handle {
    return [handle parseInt:&style];
}

// decoration
- (BOOL)ItemParse_decoration:(UDMenuSource *)handle {
    flags |= WINDOW_DECORATION;
    return YES;
}

// notselectable
- (BOOL)ItemParse_notselectable:(UDMenuSource *)handle {
    [self validateTypeData];
    UDMenuListBox *listPtr = self.listBox;
    if (type == ITEM_TYPE_LISTBOX && listPtr) {
        listPtr->notselectable = YES;
    }
    return YES;
}

// manually wrapped
- (BOOL)ItemParse_wrapped:(UDMenuSource *)handle {
    flags |= WINDOW_WRAPPED;
    return YES;
}

// auto wrapped
- (BOOL)ItemParse_autowrapped:(UDMenuSource *)handle {
    flags |= WINDOW_AUTOWRAPPED;
    return YES;
}

// horizontalscroll
- (BOOL)ItemParse_horizontalscroll:(UDMenuSource *)handle {
    flags |= WINDOW_HORIZONTAL;
    return YES;
}

// type <integer>
- (BOOL)ItemParse_type:(UDMenuSource *)handle {
    if (![handle parseInt:&type]) {
        return NO;
    }
    [self validateTypeData];
    return YES;
}

// elementwidth, used for listbox image elements
// uses textalignx for storage
- (BOOL)ItemParse_elementwidth:(UDMenuSource *)handle {
    [self validateTypeData];
    float f;
    if (![handle parseFloat:&f]) {
        return NO;
    }
    if (self.listBox) self.listBox->elementWidth = f;
    return YES;
}

// elementheight, used for listbox image elements
// uses textaligny for storage
- (BOOL)ItemParse_elementheight:(UDMenuSource *)handle {
    [self validateTypeData];
    float f;
    if (![handle parseFloat:&f]) {
        return NO;
    }
    if (self.listBox) self.listBox->elementHeight = f;
    return YES;
}

// feeder <float>
- (BOOL)ItemParse_feeder:(UDMenuSource *)handle {
    return [handle parseFloat:&special];
}

// elementtype, used to specify what type of elements a listbox contains
// uses textstyle for storage
- (BOOL)ItemParse_elementtype:(UDMenuSource *)handle {
    [self validateTypeData];
    if (!typeData)
        return NO;
    int i;
    if (![handle parseInt:&i]) {
        return NO;
    }
    if (self.listBox) self.listBox->elementStyle = i;
    return YES;
}

// columns sets a number of columns and an x pos and width per..
- (BOOL)ItemParse_columns:(UDMenuSource *)handle {
    int num, i;

    [self validateTypeData];
    if (!typeData)
        return NO;
    UDMenuListBox *listPtr = self.listBox;
    if ([handle parseInt:&num]) {
        if (num > UD_MAX_LB_COLUMNS) {
            num = UD_MAX_LB_COLUMNS;
        }
        if (listPtr) listPtr->numColumns = num;
        for (i = 0; i < num; i++) {
            int pos, width, maxChars;

            if ([handle parseInt:&pos] && [handle parseInt:&width] && [handle parseInt:&maxChars]) {
                if (listPtr) {
                    listPtr->columnInfo[i].pos = pos;
                    listPtr->columnInfo[i].width = width;
                    listPtr->columnInfo[i].maxChars = maxChars;
                }
            } else {
                return NO;
            }
        }
    } else {
        return NO;
    }
    return YES;
}

- (BOOL)ItemParse_border:(UDMenuSource *)handle {
    return [handle parseInt:&border];
}

- (BOOL)ItemParse_bordersize:(UDMenuSource *)handle {
    return [handle parseFloat:&borderSize];
}

- (BOOL)ItemParse_visible:(UDMenuSource *)handle {
    int i;

    if (![handle parseInt:&i]) {
        return NO;
    }
    if (i) {
        flags |= WINDOW_VISIBLE;
    }
    return YES;
}

- (BOOL)ItemParse_ownerdraw:(UDMenuSource *)handle {
    if (![handle parseInt:&ownerDraw]) {
        return NO;
    }
    type = ITEM_TYPE_OWNERDRAW;
    return YES;
}

- (BOOL)ItemParse_align:(UDMenuSource *)handle {
    return [handle parseInt:&alignment];
}

- (BOOL)ItemParse_textalign:(UDMenuSource *)handle {
    return [handle parseInt:&textalignment];
}

- (BOOL)ItemParse_textalignx:(UDMenuSource *)handle {
    return [handle parseFloat:&textalignx];
}

- (BOOL)ItemParse_textaligny:(UDMenuSource *)handle {
    return [handle parseFloat:&textaligny];
}

- (BOOL)ItemParse_textscale:(UDMenuSource *)handle {
    return [handle parseFloat:&textscale];
}

- (BOOL)ItemParse_textstyle:(UDMenuSource *)handle {
    return [handle parseInt:&textStyle];
}

- (BOOL)ItemParse_backcolor:(UDMenuSource *)handle {
    int i;
    float f;

    for (i = 0; i < 4; i++) {
        if (![handle parseFloat:&f]) {
            return NO;
        }
        backColor[i] = f;
    }
    return YES;
}

- (BOOL)ItemParse_forecolor:(UDMenuSource *)handle {
    int i;
    float f;

    for (i = 0; i < 4; i++) {
        if (![handle parseFloat:&f]) {
            return NO;
        }
        foreColor[i] = f;
        flags |= WINDOW_FORECOLORSET;
    }
    return YES;
}

- (BOOL)ItemParse_bordercolor:(UDMenuSource *)handle {
    int i;
    float f;

    for (i = 0; i < 4; i++) {
        if (![handle parseFloat:&f]) {
            return NO;
        }
        borderColor[i] = f;
    }
    return YES;
}

- (BOOL)ItemParse_outlinecolor:(UDMenuSource *)handle {
    return [handle parseColor:outlineColor];
}

- (BOOL)ItemParse_background:(UDMenuSource *)handle {
    NSString *temp;

    if (![handle parseString:&temp]) {
        return NO;
    }
    background = temp;          // DC->registerShaderNoMip(temp)
    return YES;
}

- (BOOL)ItemParse_cinematic:(UDMenuSource *)handle {
    return [handle parseString:&cinematicName];
}

- (BOOL)ItemParse_doubleClick:(UDMenuSource *)handle {
    [self validateTypeData];
    if (!typeData) {
        return NO;
    }

    NSString *script;
    if (![handle parseScript:&script]) {
        return NO;
    }
    if (self.listBox) self.listBox->doubleClick = script;
    return YES;
}

- (BOOL)ItemParse_onFocus:(UDMenuSource *)handle {
    return [handle parseScript:&onFocus];
}

- (BOOL)ItemParse_leaveFocus:(UDMenuSource *)handle {
    return [handle parseScript:&leaveFocus];
}

- (BOOL)ItemParse_mouseEnter:(UDMenuSource *)handle {
    return [handle parseScript:&mouseEnter];
}

- (BOOL)ItemParse_mouseExit:(UDMenuSource *)handle {
    return [handle parseScript:&mouseExit];
}

- (BOOL)ItemParse_mouseEnterText:(UDMenuSource *)handle {
    return [handle parseScript:&mouseEnterText];
}

- (BOOL)ItemParse_mouseExitText:(UDMenuSource *)handle {
    return [handle parseScript:&mouseExitText];
}

- (BOOL)ItemParse_action:(UDMenuSource *)handle {
    return [handle parseScript:&action];
}

- (BOOL)ItemParse_special:(UDMenuSource *)handle {
    return [handle parseFloat:&special];
}

- (BOOL)ItemParse_cvarTest:(UDMenuSource *)handle {
    return [handle parseString:&cvarTest];
}

- (BOOL)ItemParse_cvar:(UDMenuSource *)handle {
    [self validateTypeData];
    if (![handle parseString:&cvar]) {
        return NO;
    }
    UDMenuEditField *editPtr = self.editField;
    if (editPtr) {
        editPtr->minVal = -1;
        editPtr->maxVal = -1;
        editPtr->defVal = -1;
    }
    return YES;
}

- (BOOL)ItemParse_maxChars:(UDMenuSource *)handle {
    int maxChars;

    [self validateTypeData];
    if (!typeData)
        return NO;

    if (![handle parseInt:&maxChars]) {
        return NO;
    }
    if (self.editField) self.editField->maxChars = maxChars;
    return YES;
}

- (BOOL)ItemParse_maxPaintChars:(UDMenuSource *)handle {
    int maxChars;

    [self validateTypeData];
    if (!typeData)
        return NO;

    if (![handle parseInt:&maxChars]) {
        return NO;
    }
    if (self.editField) self.editField->maxPaintChars = maxChars;
    return YES;
}

- (BOOL)ItemParse_cvarFloat:(UDMenuSource *)handle {
    [self validateTypeData];
    if (!typeData)
        return NO;
    UDMenuEditField *editPtr = self.editField;
    float defVal, minVal, maxVal;
    if ([handle parseString:&cvar] &&
        [handle parseFloat:&defVal] &&
        [handle parseFloat:&minVal] &&
        [handle parseFloat:&maxVal]) {
        if (editPtr) {
            editPtr->defVal = defVal;
            editPtr->minVal = minVal;
            editPtr->maxVal = maxVal;
        }
        return YES;
    }
    return NO;
}

- (BOOL)ItemParse_cvarStrList:(UDMenuSource *)handle {
    idToken token;
    int pass;

    [self validateTypeData];
    if (!typeData)
        return NO;
    // C writes a multiDef_t's; another type's data is not one
    UDMenuMulti *multiPtr = self.multi ?: [[UDMenuMulti alloc] init];
    multiPtr->count = 0;
    multiPtr->strDef = YES;
    multiPtr->videoMode = NO;

    if (![handle readToken:&token])
        return NO;
    if (*token.text != '{') {
        return NO;
    }

    pass = 0;
    while ( 1 ) {
        if (![handle readToken:&token]) {
            [handle error:@"end of file inside menu item"];
            return NO;
        }

        if (*token.text == '}') {
            return YES;
        }

        if (*token.text == ',' || *token.text == ';') {
            continue;
        }

        NSString *string = [NSString stringWithUTF8String:token.text] ?: @"";
        if (pass == 0) {
            multiPtr->cvarList[multiPtr->count] = string;
            pass = 1;
        } else {
            multiPtr->cvarStr[multiPtr->count] = string;
            pass = 0;
            multiPtr->count++;
            if (multiPtr->count >= UD_MAX_MULTI_CVARS) {
                return NO;
            }
        }

    }
    return NO;
}

- (BOOL)ItemParse_cvarFloatList:(UDMenuSource *)handle {
    idToken token;

    [self validateTypeData];
    if (!typeData)
        return NO;
    UDMenuMulti *multiPtr = self.multi ?: [[UDMenuMulti alloc] init];
    multiPtr->count = 0;
    multiPtr->strDef = NO;
    multiPtr->videoMode = NO;

    if (![handle readToken:&token])
        return NO;
    if (*token.text != '{') {
        return NO;
    }

    while ( 1 ) {
        if (![handle readToken:&token]) {
            [handle error:@"end of file inside menu item"];
            return NO;
        }

        if (*token.text == '}') {
            return YES;
        }

        if (*token.text == ',' || *token.text == ';') {
            continue;
        }

        multiPtr->cvarList[multiPtr->count] = [NSString stringWithUTF8String:token.text] ?: @"";
        if (![handle parseFloat:&multiPtr->cvarValue[multiPtr->count]]) {
            return NO;
        }

        multiPtr->count++;
        if (multiPtr->count >= UD_MAX_MULTI_CVARS) {
            return NO;
        }

    }
    return NO;
}

- (BOOL)ItemParse_addColorRange:(UDMenuSource *)handle {
    UDMenuColorRange color;

    if ([handle parseFloat:&color.low] &&
        [handle parseFloat:&color.high] &&
        [handle parseColor:color.color]) {
        if (numColors < UD_MAX_COLOR_RANGES) {
            colorRanges[numColors] = color;
            numColors++;
        }
        return YES;
    }
    return NO;
}

- (BOOL)ItemParse_ownerdrawFlag:(UDMenuSource *)handle {
    int i;
    if (![handle parseInt:&i]) {
        return NO;
    }
    ownerDrawFlags |= i;
    return YES;
}

- (BOOL)ItemParse_enableCvar:(UDMenuSource *)handle {
    if ([handle parseScript:&enableCvar]) {
        cvarFlags = CVAR_ENABLE;
        return YES;
    }
    return NO;
}

- (BOOL)ItemParse_disableCvar:(UDMenuSource *)handle {
    if ([handle parseScript:&enableCvar]) {
        cvarFlags = CVAR_DISABLE;
        return YES;
    }
    return NO;
}

- (BOOL)ItemParse_showCvar:(UDMenuSource *)handle {
    if ([handle parseScript:&enableCvar]) {
        cvarFlags = CVAR_SHOW;
        return YES;
    }
    return NO;
}

- (BOOL)ItemParse_hideCvar:(UDMenuSource *)handle {
    if ([handle parseScript:&enableCvar]) {
        cvarFlags = CVAR_HIDE;
        return YES;
    }
    return NO;
}

/*
===============
Item_Parse
===============
*/
- (BOOL)parse:(UDMenuSource *)handle {
    idToken token;

    if (![handle readToken:&token])
        return NO;
    if (*token.text != '{') {
        return NO;
    }
    while ( 1 ) {
        if (![handle readToken:&token]) {
            [handle error:@"end of file inside menu item"];
            return NO;
        }

        if (*token.text == '}') {
            return YES;
        }

        if (![self parseKeyword:token.text start:handle.tokenStart line:handle.line from:handle
                  unknownFormat:@"unknown menu item keyword %s" failedFormat:@"couldn't parse menu item keyword %s"]) {
            return NO;
        }
    }
    return NO;
}

@end
