/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuItem.m — Item_Parse and its keywords' functions (ioq3's
 * code/ui/ui_shared.c, ItemParse_*), Item_ValidateTypeData,
 * Item_InitControls, Item_SetScreenCoords; RTCW's keywords (iortcw's) and
 * Jedi Academy's (docs/specs/jka/menus.md), where a game reads one
 * differently its dialect's.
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
@implementation UDMenuTextScroll
@end

@implementation UDMenuItem

/*
Item_Init
*/
- (instancetype)init {
    self = [super init];
    if (self) {
        textscale = 0.55f;
        _dialect = [UDMenuDialect teamArena];
    }
    return self;
}

+ (NSArray<NSString *> *)keywordsOfDialect:(UDMenuDialect *)dialect {
    return dialect.itemKeywords;
}

+ (SEL)parserForKeyword:(const char *)keyword dialect:(UDMenuDialect *)dialect {
    return [dialect itemKeywordParser:keyword];
}

/// Whether its dialect is one of @a dialects.
- (BOOL)is:(UDMenuDialects)dialects {
    return [self.dialect isOneOf:dialects];
}

- (UDMenuListBox *)listBox { return [typeData isKindOfClass:[UDMenuListBox class]] ? typeData : nil; }
- (UDMenuEditField *)editField { return [typeData isKindOfClass:[UDMenuEditField class]] ? typeData : nil; }
- (UDMenuMulti *)multi { return [typeData isKindOfClass:[UDMenuMulti class]] ? typeData : nil; }
- (UDMenuModel *)model { return [typeData isKindOfClass:[UDMenuModel class]] ? typeData : nil; }
- (UDMenuTextScroll *)textScroll { return [typeData isKindOfClass:[UDMenuTextScroll class]] ? typeData : nil; }

/*
Item_ValidateTypeData: the dialect's types (RTCW's menu models and single
player's valid file fields, Jedi Academy's text scrolls, its multiplayer's
numeric fields given MAX_EDITFIELD to paint)
*/
- (void)validateTypeData {
    if (typeData) {
        return;
    }

    UDMenuDialect *dialect = self.dialect;
    if (type == ITEM_TYPE_LISTBOX) {
        typeData = [[UDMenuListBox alloc] init];
    } else if ([dialect itemTypeHasEditField:type]) {
        UDMenuEditField *editField = [[UDMenuEditField alloc] init];
        typeData = editField;
        if ([dialect itemTypePaintsMaxEditField:type]) {
            if (!editField->maxPaintChars) {
                editField->maxPaintChars = UD_MAX_EDITFIELD;
            }
        }
    } else if (type == ITEM_TYPE_MULTI) {
        typeData = [[UDMenuMulti alloc] init];
    } else if ([dialect itemTypeHasModel:type]) {
        typeData = [[UDMenuModel alloc] init];
    } else if ([dialect itemTypeHasTextScroll:type]) {
        typeData = [[UDMenuTextScroll alloc] init];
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

    // Jedi Academy multiplayer's text scroll: its lines made again, from
    // the first, where next painted
    UDMenuTextScroll *scrollPtr = self.textScroll;
    if (scrollPtr && [self is:UDMenuJAMP]) {
        scrollPtr->startLine = 0;
        scrollPtr->lines = nil;
    }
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
    if ([self is:UDMenuJA]) {
        [self setJAModel:temp module:handle.module];
        return YES;
    }
    if ([self is:UDMenuWolf]) {
        if (!asset) {
            asset = temp;       // DC->registerModel(temp)
            assetIsModel = YES;
        }
        return YES;
    }
    asset = temp;               // DC->registerModel(temp)
    assetIsModel = YES;
    if (modelPtr) modelPtr->angle = rand() % 360;
    return YES;
}

/// Jedi Academy's asset_model: the player's model word its path, a Ghoul2
/// model (.glm) always the item's, another only where it has none.
- (void)setJAModel:(NSString *)modelName module:(UDMenuModule)module {
    if (([self is:UDMenuJASP] || module == UDMenuModuleUI) && [modelName caseInsensitiveCompare:@"ui_char_model"] == NSOrderedSame) {
        modelName = @"models/players//model.glm";
    }
    if ([modelName.pathExtension caseInsensitiveCompare:@"glm"] == NSOrderedSame) {
        asset = modelName;          // the Ghoul2 model, registered where drawn
        assetIsModel = YES;
        itemFlags |= ITF_G2VALID;
    } else if (!asset) {
        asset = modelName;          // DC->registerModel(modelName)
        assetIsModel = YES;
        itemFlags &= ~ITF_G2VALID;
    }
}

// RTCW's model_animplay <startframe> <numframes> <loopframes> <fps>
- (BOOL)ItemParse_model_animplay:(UDMenuSource *)handle {
    [self validateTypeData];
    UDMenuModel *modelPtr = self.model ?: [[UDMenuModel alloc] init];   // C writes through any typeData
    modelPtr->animated = 1;
    if (![handle parseInt:&modelPtr->startframe]) {
        return NO;
    }
    if (![handle parseInt:&modelPtr->numframes]) {
        return NO;
    }
    if (![handle parseInt:&modelPtr->loopframes]) {
        return NO;
    }
    if (![handle parseInt:&modelPtr->fps]) {
        return NO;
    }
    modelPtr->frame = modelPtr->startframe + 1;
    modelPtr->oldframe = modelPtr->startframe;
    modelPtr->backlerp = 0.0f;
    modelPtr->frameTime = 0;        // DC->realTime: the menus' clock at their loading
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

// style <integer>; Jedi Academy single player's a name
- (BOOL)ItemParse_style:(UDMenuSource *)handle {
    if ([handle.dialect readsValueByNameOfKeyword:@"style"]) {
        return [self parseName:handle into:&style lookUp:@selector(windowStyleNamed:) warning:@"%@: no such window style"];
    }
    if (![handle parseInt:&style]) {
        if ([self is:UDMenuJAMP]) {
            [handle warning:@"style needs a number"];
        }
        return NO;
    }
    return YES;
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

// type <integer>; Jedi Academy single player's a name
- (BOOL)ItemParse_type:(UDMenuSource *)handle {
    if ([handle.dialect readsValueByNameOfKeyword:@"type"]) {
        int named = -1;
        if (![self parseName:handle into:&named lookUp:@selector(itemTypeNamed:) warning:@"%@: no such item type"]) {
            return NO;
        }
        if (named >= 0) {
            type = named;
            [self validateTypeData];
        }
        return YES;
    }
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
    if ([self is:UDMenuJAMP] && !typeData) {
        return NO;
    }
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
    if ([self is:UDMenuJAMP] && !typeData) {
        return NO;
    }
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

// textalign <integer>; Jedi Academy single player's a name
- (BOOL)ItemParse_textalign:(UDMenuSource *)handle {
    if ([handle.dialect readsValueByNameOfKeyword:@"textalign"]) {
        return [self parseName:handle into:&textalignment lookUp:@selector(alignmentNamed:) warning:@"%@: no such alignment"];
    }
    if (![handle parseInt:&textalignment]) {
        if ([self is:UDMenuJAMP]) {
            [handle warning:@"textalign needs a number"];
        }
        return NO;
    }
    return YES;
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
        // Jedi Academy's: a negative number is the player's colour, the
        // numbers before it kept
        if (f < 0 && [self is:UDMenuJA]) {
            flags |= WINDOW_PLAYERCOLOR;
            return YES;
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

// cvarStrList { <text> <value> … } (the dialect's MAX_MULTI_CVARS of them);
// Jedi Academy's "feeder" the game's species or languages
- (BOOL)ItemParse_cvarStrList:(UDMenuSource *)handle {
    NSString *token;
    int pass;
    BOOL warns = handle.dialect.warnsInsteadOfErrors;

    [self validateTypeData];
    if (!typeData)
        return NO;
    // C writes a multiDef_t's; another type's data is not one
    UDMenuMulti *multiPtr = self.multi ?: [[UDMenuMulti alloc] init];
    multiPtr->count = 0;
    multiPtr->strDef = YES;
    multiPtr->videoMode = NO;

    if (![handle parseString:&token])
        return NO;
    // Jedi Academy's: the game fills the list of some feeders
    if ([token caseInsensitiveCompare:@"feeder"] == NSOrderedSame && [self.dialect gameFillsFeeder:(int)special]) {
        return YES;
    }
    if (![token hasPrefix:@"{"]) {
        return NO;
    }

    pass = 0;
    while ( 1 ) {
        if (![handle parseString:&token]) {
            if (warns) [handle warning:@"the file ends inside an item"];
            else [handle error:@"end of file inside menu item"];
            return NO;
        }

        if ([token hasPrefix:@"}"]) {
            return YES;
        }

        if ([token hasPrefix:@","] || [token hasPrefix:@";"]) {
            continue;
        }

        if (pass == 0) {
            multiPtr->cvarList[multiPtr->count] = token;
            pass = 1;
        } else {
            multiPtr->cvarStr[multiPtr->count] = token;
            pass = 0;
            multiPtr->count++;
            if (multiPtr->count >= self.dialect.maxMultiCvars) {
                return NO;
            }
        }

    }
    return NO;
}

// cvarFloatList { <text> <value> … }
- (BOOL)ItemParse_cvarFloatList:(UDMenuSource *)handle {
    NSString *token;
    BOOL warns = !handle.dialect.readsWithPrecompiler;

    [self validateTypeData];
    if (!typeData)
        return NO;
    UDMenuMulti *multiPtr = self.multi ?: [[UDMenuMulti alloc] init];
    multiPtr->count = 0;
    multiPtr->strDef = NO;
    multiPtr->videoMode = NO;

    if (![handle parseString:&token])
        return NO;
    if (![token hasPrefix:@"{"]) {
        return NO;
    }

    while ( 1 ) {
        if (![handle parseString:&token]) {
            if (warns) [handle warning:@"the file ends inside an item"];
            else [handle error:@"end of file inside menu item"];
            return NO;
        }

        if ([token hasPrefix:@"}"]) {
            return YES;
        }

        if ([token hasPrefix:@","] || [token hasPrefix:@";"]) {
            continue;
        }

        multiPtr->cvarList[multiPtr->count] = token;
        if (![handle parseFloat:&multiPtr->cvarValue[multiPtr->count]]) {
            return NO;
        }

        multiPtr->count++;
        if (multiPtr->count >= self.dialect.maxMultiCvars) {
            return NO;
        }

    }
    return NO;
}

/// RTCW's ParseColorRange: a range of @a rangeType, not both types in one item.
- (BOOL)parseColorRange:(UDMenuSource *)handle type:(int)rangeType {
    UDMenuColorRange color;

    if ([self is:UDMenuWolf]) {
        if (numColors && rangeType != colorRangeType) {
            [handle error:@"both addColorRange and addColorRangeRel - set within same itemdef"];
            return NO;
        }
        colorRangeType = rangeType;
    }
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

- (BOOL)ItemParse_addColorRange:(UDMenuSource *)handle {
    return [self parseColorRange:handle type:RANGETYPE_ABSOLUTE];
}

// RTCW's addColorRangeRel
- (BOOL)ItemParse_addColorRangeRel:(UDMenuSource *)handle {
    return [self parseColorRange:handle type:RANGETYPE_RELATIVE];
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

#pragma mark - RTCW's keywords

// accept <script>: RTCW's onAccept, Jedi Academy single player's accept
- (BOOL)ItemParse_accept:(UDMenuSource *)handle {
    return [handle parseScript:&accept];
}

// textfile <file>: the file's text the item's (DC->fileText: UI_FileText's
// buffer, MAX_MENUDEFFILE long), none where it is not there
- (BOOL)ItemParse_textfile:(UDMenuSource *)handle {
    idToken token;
    if (![handle readToken:&token]) {
        return NO;
    }
    text = nil;
    void *buffer = NULL;
    NSString *fileName = [NSString stringWithUTF8String:token.text] ?: @"";
    int len = handle.fileSystem ? [handle.fileSystem readFile:fileName buffer:&buffer timestamp:NULL error:NULL] : -1;
    if (len >= 0 && buffer) {
        int kept = MIN(len, 4096 - 1);
        text = [[NSString alloc] initWithBytes:buffer length:kept encoding:NSISOLatin1StringEncoding];
        [handle.fileSystem freeFile:buffer error:NULL];
    }
    return YES;
}

// textfont <integer>
- (BOOL)ItemParse_textfont:(UDMenuSource *)handle {
    return [handle parseInt:&font];
}

// textsavegame: the text the save games' info, when they are read
- (BOOL)ItemParse_textsavegame:(UDMenuSource *)handle {
    // this'll get picked up when the savegames are parsed
    text = @"savegameinfo";
    textSavegameInfo = YES;
    return YES;
}

// noToggle (multiplayer's)
- (BOOL)ItemParse_noToggle:(UDMenuSource *)handle {
    cvarFlags |= CVAR_NOTOGGLE;
    return YES;
}

// origin <x> <y> (multiplayer's): its rect moved
- (BOOL)ItemParse_origin:(UDMenuSource *)handle {
    int x, y;

    if (![handle parseInt:&x]) {
        return NO;
    }
    if (![handle parseInt:&y]) {
        return NO;
    }
    rectClient.x += x;
    rectClient.y += y;
    return YES;
}

#pragma mark - Jedi Academy's keywords

// appearance_slot <integer>
- (BOOL)ItemParse_appearance_slot:(UDMenuSource *)handle {
    return [handle parseInt:&appearanceSlot];
}

// desctext <string>: kept as written, an @ reference resolved where painted
- (BOOL)ItemParse_desctext:(UDMenuSource *)handle {
    return [handle parseString:&descText];
}

// flag <name>: an item flag's bit added
- (BOOL)ItemParse_flag:(UDMenuSource *)handle {
    int bit = -1;
    if (![self parseName:handle into:&bit lookUp:@selector(itemFlagNamed:) warning:@"%@: no such item flag"]) {
        return NO;
    }
    if (bit >= 0) {
        flags |= bit;
    }
    return YES;
}

// font <integer>
- (BOOL)ItemParse_font:(UDMenuSource *)handle {
    [self validateTypeData];
    return [handle parseInt:&font];
}

/// A model item flag set (not 0) or cleared (0) by the number read.
- (BOOL)parseItemFlag:(int)bit from:(UDMenuSource *)handle {
    int i;
    if (![handle parseInt:&i]) {
        return NO;
    }
    if (i) {
        itemFlags |= bit;
    } else {
        itemFlags &= ~bit;
    }
    return YES;
}

- (BOOL)ItemParse_isCharacter:(UDMenuSource *)handle {
    return [self parseItemFlag:ITF_ISCHARACTER from:handle];
}

// multiplayer's cgame does not know the sabers
- (BOOL)ItemParse_isSaber:(UDMenuSource *)handle {
    if ([self is:UDMenuJAMP] && handle.module == UDMenuModuleCGame) {
        return NO;
    }
    return [self parseItemFlag:ITF_ISSABER from:handle];
}

- (BOOL)ItemParse_isSaber2:(UDMenuSource *)handle {
    if ([self is:UDMenuJAMP] && handle.module == UDMenuModuleCGame) {
        return NO;
    }
    return [self parseItemFlag:ITF_ISSABER2 from:handle];
}

/// Three numbers into @a out, where it is not NULL.
static BOOL UDParseVector(UDMenuSource *handle, float *out) {
    float v[3];
    if (![handle parseFloat:&v[0]] || ![handle parseFloat:&v[1]] || ![handle parseFloat:&v[2]]) {
        return NO;
    }
    if (out) {
        memcpy(out, v, sizeof(v));
    }
    return YES;
}

- (BOOL)ItemParse_model_g2mins:(UDMenuSource *)handle {
    [self validateTypeData];
    UDMenuModel *modelPtr = self.model;
    return UDParseVector(handle, modelPtr ? modelPtr->g2mins : NULL);
}

- (BOOL)ItemParse_model_g2maxs:(UDMenuSource *)handle {
    [self validateTypeData];
    UDMenuModel *modelPtr = self.model;
    return UDParseVector(handle, modelPtr ? modelPtr->g2maxs : NULL);
}

- (BOOL)ItemParse_model_g2scale:(UDMenuSource *)handle {
    [self validateTypeData];
    UDMenuModel *modelPtr = self.model;
    return UDParseVector(handle, modelPtr ? modelPtr->g2scale : NULL);
}

// model_g2skin <string>: empty, none (single player's clears it)
- (BOOL)ItemParse_model_g2skin:(UDMenuSource *)handle {
    NSString *skin;
    [self validateTypeData];
    UDMenuModel *modelPtr = self.model;
    if (![handle parseString:&skin]) {
        return NO;
    }
    if (skin.length == 0) {
        if (modelPtr && [self is:UDMenuJASP]) {
            modelPtr->g2skin = nil;
        }
        return YES;
    }
    if (modelPtr) {
        modelPtr->g2skin = skin;    // the skin registered where drawn
    }
    return YES;
}

// model_g2anim <animation>: its place in the game's list
- (BOOL)ItemParse_model_g2anim:(UDMenuSource *)handle {
    NSString *animName;
    [self validateTypeData];
    UDMenuModel *modelPtr = self.model;
    if (![handle parseString:&animName]) {
        return NO;
    }
    if (animName.length == 0) {
        return YES;
    }
    int anim = [self.dialect animationNamed:animName.UTF8String];
    if (anim < 0) {
        [handle warning:@"%@: no such animation", animName];
        return YES;
    }
    if (modelPtr) {
        modelPtr->g2anim = anim;
    }
    return YES;
}

// rectcvar <cvar>: the rect is the cvar's while the game runs
- (BOOL)ItemParse_rectcvar:(UDMenuSource *)handle {
    idToken token;
    return [handle readToken:&token];
}

- (BOOL)ItemParse_text2:(UDMenuSource *)handle {
    return [handle parseString:&text2];
}

- (BOOL)ItemParse_text2alignx:(UDMenuSource *)handle {
    return [handle parseFloat:&text2alignx];
}

- (BOOL)ItemParse_text2aligny:(UDMenuSource *)handle {
    return [handle parseFloat:&text2aligny];
}

/// A text scroll's number: the type data made first; NO without any.
- (BOOL)parseTextScrollValue:(int *)value from:(UDMenuSource *)handle {
    int i;
    [self validateTypeData];
    if (!typeData) {
        return NO;
    }
    if (![handle parseInt:&i]) {
        return NO;
    }
    if (self.textScroll) {
        *value = i;
    }
    return YES;
}

- (BOOL)ItemParse_maxLineChars:(UDMenuSource *)handle {
    int i = 0;
    if (![self parseTextScrollValue:&i from:handle]) {
        return NO;
    }
    if (self.textScroll) self.textScroll->maxLineChars = i;
    return YES;
}

- (BOOL)ItemParse_lineHeight:(UDMenuSource *)handle {
    int i = 0;
    if (![self parseTextScrollValue:&i from:handle]) {
        return NO;
    }
    if (self.textScroll) self.textScroll->lineHeight = i;
    return YES;
}

- (BOOL)ItemParse_invertyesno:(UDMenuSource *)handle {
    return [handle parseInt:&invertYesNo];
}

// scrollhidden: a list box without its scroll bar
- (BOOL)ItemParse_scrollhidden:(UDMenuSource *)handle {
    [self validateTypeData];
    UDMenuListBox *listPtr = self.listBox;
    if (type == ITEM_TYPE_LISTBOX && listPtr) {
        listPtr->scrollhidden = YES;
    }
    return YES;
}

- (BOOL)ItemParse_selectNext:(UDMenuSource *)handle {
    return [handle parseScript:&selectionNext];
}

- (BOOL)ItemParse_selectPrev:(UDMenuSource *)handle {
    return [handle parseScript:&selectionPrev];
}

// cvarSubString: the cvar test looks among the cvar's words
- (BOOL)ItemParse_cvarSubString:(UDMenuSource *)handle {
    cvarFlags |= CVAR_SUBSTRING;
    return YES;
}

- (BOOL)ItemParse_xoffset:(UDMenuSource *)handle {
    return [handle parseInt:&xoffset];
}

/*
===============
Item_Parse
===============
*/
- (BOOL)parse:(UDMenuSource *)handle {
    idToken token;
    BOOL warns = handle.dialect.warnsInsteadOfErrors;

    if (![handle readToken:&token])
        return NO;
    if (*token.text != '{') {
        return NO;
    }
    while ( 1 ) {
        if (![handle readToken:&token]) {
            if (warns) [handle warning:@"the file ends inside an item"];
            else [handle error:@"end of file inside menu item"];
            return NO;
        }

        if (*token.text == '}') {
            return YES;
        }

        if (warns) {
            if (![self parseKeyword:token.text start:handle.tokenStart line:handle.line from:handle
                      unknownFormat:@"%s: no such item keyword" failedFormat:@"%s: its value cannot be read"]) {
                return NO;
            }
        } else if (![self parseKeyword:token.text start:handle.tokenStart line:handle.line from:handle
                         unknownFormat:@"unknown menu item keyword %s" failedFormat:@"couldn't parse menu item keyword %s"]) {
            return NO;
        }
    }
    return NO;
}

@end
