/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuItem.m — Item_Parse and its keywords' functions (ioq3's
 * code/ui/ui_shared.c, ItemParse_*), each the method of its name; a
 * keyword's function is the same in each game that has it (iortcw's,
 * OpenJK's), but where its dialect's differs (UDMenuDialect).
 *
 * Where C writes a keyword's value through typeData of another type than
 * the keyword's (a list box's "cvar" writes an edit field's limits into
 * the list box's memory) or through none (crashing), the value is read
 * and dropped here; where C checks that there is typeData, so does this.
 * ioq3's and OpenJK's Item_ApplyHacks are not here: they change what the
 * games' menus say (a field's length, the video modes) for the ports' own
 * runs, not what the files say, which is what an editor shows. What the
 * game knows as it runs (Jedi Academy's species and languages for a
 * cvarStrList feeder, its renderer's anisotropy for a cvarFloat) is not
 * known here: the list is empty, the value the file's.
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

    // Jedi Academy multiplayer's text scroll at its top, its lines built
    // again (where next painted: they are measured in the display's fonts)
    if ([self is:UDMenuJAMP] && type == ITEM_TYPE_TEXTSCROLL) {
        UDMenuTextScroll *scrollPtr = self.textScroll;
        if (scrollPtr) {
            scrollPtr->startPos = 0;
            scrollPtr->endPos = 0;
            scrollPtr->pLines = nil;
        }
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

// asset_model <string>: RTCW's registers the first alone, keeps the angle;
// Jedi Academy's takes ui_char_model for the player's model, a Ghoul2 model
// (.glm) or an MD3
- (BOOL)ItemParse_asset_model:(UDMenuSource *)handle {
    NSString *temp;
    [self validateTypeData];
    UDMenuModel *modelPtr = self.model;

    if (![handle parseString:&temp]) {
        return NO;
    }
    if ([self is:UDMenuJA]) {
        if ([temp caseInsensitiveCompare:@"ui_char_model"] == NSOrderedSame && ([self is:UDMenuJASP] || handle.module == UDMenuModuleUI)) {
            // the cvar's value: the game's (ui_char_model, single player's g_char_model), none here
            temp = @"models/players//model.glm";
        }
        return [self asset_model_go:temp];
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

/// Jedi Academy's ItemParse_asset_model_go: a Ghoul2 model (.glm, its
/// instance made where drawn, its animation and skin the model's data's),
/// else the first MD3 registered.
- (BOOL)asset_model_go:(NSString *)name {
    [self validateTypeData];
    if (name.length >= 4 && [[name substringFromIndex:name.length - 4] caseInsensitiveCompare:@".glm"] == NSOrderedSame) {
        //it's a ghoul2 model then
        asset = name;           // G2API_InitGhoul2Model( &item->ghoul2, name, … )
        assetIsModel = YES;
        itemFlags |= ITF_G2VALID;
    } else if (!asset) {
        //guess it's just an md3
        asset = name;           // DC->registerModel(name)
        assetIsModel = YES;
        itemFlags &= ~ITF_G2VALID;
    }
    return YES;
}

// model_g2mins, model_g2maxs, model_g2scale <number> <number> <number>
- (BOOL)parseVector:(float *)v from:(UDMenuSource *)handle {
    float f[3];
    if ([handle parseFloat:&f[0]]) {
        if ([handle parseFloat:&f[1]]) {
            if ([handle parseFloat:&f[2]]) {
                memcpy(v, f, sizeof(f));
                return YES;
            }
        }
    }
    return NO;
}

- (BOOL)ItemParse_model_g2mins:(UDMenuSource *)handle {
    [self validateTypeData];
    float v[3];
    if (![self parseVector:v from:handle]) return NO;
    if (self.model) memcpy(self.model->g2mins, v, sizeof(v));
    return YES;
}

- (BOOL)ItemParse_model_g2maxs:(UDMenuSource *)handle {
    [self validateTypeData];
    float v[3];
    if (![self parseVector:v from:handle]) return NO;
    if (self.model) memcpy(self.model->g2maxs, v, sizeof(v));
    return YES;
}

- (BOOL)ItemParse_model_g2scale:(UDMenuSource *)handle {
    [self validateTypeData];
    float v[3];
    if (![self parseVector:v from:handle]) return NO;
    if (self.model) memcpy(self.model->g2scale, v, sizeof(v));
    return YES;
}

// model_g2skin <string>: multiplayer's registered (an empty one none);
// single player's ItemParse_model_g2skin_go (an empty one turns it off)
- (BOOL)ItemParse_model_g2skin:(UDMenuSource *)handle {
    [self validateTypeData];
    NSString *skinName;
    if (![handle parseString:&skinName]) {
        return NO;
    }
    if (skinName.length == 0) {
        //it was parsed correctly so still return true.
        if ([self is:UDMenuJASP] && self.model) self.model->g2skin = nil;
        return YES;
    }
    if (self.model) self.model->g2skin = skinName;     // R_RegisterSkin
    return YES;
}

// model_g2anim <animation>: animTable's (UDMenuDialect)
- (BOOL)ItemParse_model_g2anim:(UDMenuSource *)handle {
    [self validateTypeData];
    NSString *animName;
    if (![handle parseString:&animName]) {
        return NO;
    }
    if (animName.length == 0) {
        //it was parsed correctly so still return true.
        return YES;
    }
    int anim = [self.dialect animationNamed:animName.UTF8String];
    if (anim < 0) {
        [handle warning:@"Could not find '%@' in the anim table", animName];
        return YES;
    }
    if (self.model) self.model->g2anim = anim;
    return YES;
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

/// Jedi Academy single player's reading of a value by its name (styles[],
/// types[], alignment[]): the name's index into @a value, a warning where
/// it has none (the value kept).
// style <integer>; Jedi Academy single player's by name
- (BOOL)ItemParse_style:(UDMenuSource *)handle {
    if ([self is:UDMenuJASP]) {
        return [self parseName:handle into:&style lookUp:@selector(windowStyleNamed:) warning:@"Unknown item style value '%@'"];
    }
    if (![handle parseInt:&style]) {
        if ([self is:UDMenuJAMP]) [handle warning:@"Unknown item style value"];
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

// type <integer>; Jedi Academy single player's by name
- (BOOL)ItemParse_type:(UDMenuSource *)handle {
    if ([self is:UDMenuJASP]) {
        int found = -1;
        if (![self parseName:handle into:&found lookUp:@selector(itemTypeNamed:) warning:@"Unknown item type value '%@'"]) {
            return NO;
        }
        if (found >= 0) {
            type = found;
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
    if ([self is:UDMenuJAMP] && !typeData) return NO;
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
    if ([self is:UDMenuJAMP] && !typeData) return NO;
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
    if ([self is:UDMenuJASP]) {
        return [self parseName:handle into:&textalignment lookUp:@selector(alignmentNamed:) warning:@"Unknown text alignment value '%@'"];
    }
    if (![handle parseInt:&textalignment]) {
        if ([self is:UDMenuJAMP]) [handle warning:@"Unknown text alignment value"];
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
        if ([self is:UDMenuJA] && f < 0) {
            // the player's color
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

/// Jedi Academy's lists the game fills (cvarStrList feeder): its species'
/// or its languages', where the item's feeder is theirs (each side's
/// menudef.h's FEEDER_PLAYER_SPECIES, FEEDER_LANGUAGES).
- (BOOL)isGameFilledFeeder {
    BOOL sp = [self is:UDMenuJASP];
    return special == (sp ? 0x10 : 0x13) || special == (sp ? 0x17 : 0x28);
}

// cvarStrList { <text> <value> … } (the dialect's MAX_MULTI_CVARS of them);
// Jedi Academy's "feeder" the game's species or languages
- (BOOL)ItemParse_cvarStrList:(UDMenuSource *)handle {
    NSString *token;
    int pass;
    BOOL warns = !handle.dialect.readsWithPrecompiler;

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
    if ([self is:UDMenuJA] && [token caseInsensitiveCompare:@"feeder"] == NSOrderedSame && [self isGameFilledFeeder]) {
        // uiInfo.playerSpecies, the languages: the game's
        return YES;
    }
    if (![token hasPrefix:@"{"]) {
        return NO;
    }

    pass = 0;
    while ( 1 ) {
        if (![handle parseString:&token]) {
            if (warns) [handle warning:@"end of file inside menu item"]; else [handle error:@"end of file inside menu item"];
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
            if (warns) [handle warning:@"end of file inside menu item"]; else [handle error:@"end of file inside menu item"];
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
- (BOOL)ItemParse_Appearance_slot:(UDMenuSource *)handle {
    return [handle parseInt:&appearanceSlot];
}

// flag <name>: itemFlags[]'s (WINDOW_INACTIVE)
- (BOOL)ItemParse_flag:(UDMenuSource *)handle {
    NSString *tempStr;
    if (![handle parseString:&tempStr]) {
        return NO;
    }
    int value = [self.dialect itemFlagNamed:tempStr.UTF8String];
    if (value < 0) {
        [handle warning:[self is:UDMenuJASP] ? @"Unknown item flag value '%@'" : @"Unknown item style value '%@'", tempStr];
        return YES;
    }
    flags |= value;
    return YES;
}

// font <integer>: FONT_SMALL, FONT_MEDIUM, FONT_LARGE, FONT_SMALL2 (single
// player's UI_MenuFontToReal makes it a font's handle where drawn)
- (BOOL)ItemParse_font:(UDMenuSource *)handle {
    [self validateTypeData];
    return [handle parseInt:&font];
}

// desctext <string>
- (BOOL)ItemParse_descText:(UDMenuSource *)handle {
    return [handle parseString:&descText];
}

// text2 <string>
- (BOOL)ItemParse_text2:(UDMenuSource *)handle {
    return [handle parseString:&text2];
}

- (BOOL)ItemParse_text2alignx:(UDMenuSource *)handle {
    return [handle parseFloat:&text2alignx];
}

- (BOOL)ItemParse_text2aligny:(UDMenuSource *)handle {
    return [handle parseFloat:&text2aligny];
}

/// isCharacter, isSaber, isSaber2 <integer>: @a flag set or cleared. (The
/// multiplayer cgame reads no saber: it fails there.)
- (BOOL)parseItemFlag:(int)flag from:(UDMenuSource *)handle {
    int i;
    if (![handle parseInt:&i]) {
        return NO;
    }
    if (i) {
        itemFlags |= flag;
    } else {
        itemFlags &= ~flag;
    }
    return YES;
}

- (BOOL)ItemParse_isCharacter:(UDMenuSource *)handle {
    return [self parseItemFlag:ITF_ISCHARACTER from:handle];
}

- (BOOL)ItemParse_isSaber:(UDMenuSource *)handle {
    if ([self is:UDMenuJAMP] && handle.module == UDMenuModuleCGame) return NO;
    return [self parseItemFlag:ITF_ISSABER from:handle];        // UI_CacheSaberGlowGraphics, UI_SaberLoadParms
}

- (BOOL)ItemParse_isSaber2:(UDMenuSource *)handle {
    if ([self is:UDMenuJAMP] && handle.module == UDMenuModuleCGame) return NO;
    return [self parseItemFlag:ITF_ISSABER2 from:handle];
}

// xoffset <integer>: multiplayer's fails where it reads one (but no file
// says it: its table's "xoffset\t\t" matches none)
- (BOOL)ItemParse_xoffset:(UDMenuSource *)handle {
    if ([handle parseInt:&xoffset]) {
        return ![self is:UDMenuJAMP];
    }
    return [self is:UDMenuJAMP];
}

// lineHeight <integer>: a text scroll's (multiplayer's typeData a union:
// any type's data passes)
- (BOOL)ItemParse_lineHeight:(UDMenuSource *)handle {
    int height;
    [self validateTypeData];
    if (!typeData) {
        return NO;
    }
    if (![handle parseInt:&height]) {
        return NO;
    }
    if (self.textScroll) self.textScroll->lineHeight = height;
    return YES;
}

// maxLineChars <integer>: a text scroll's (multiplayer's)
- (BOOL)ItemParse_maxLineChars:(UDMenuSource *)handle {
    int chars;
    [self validateTypeData];
    if (!typeData || ![handle parseInt:&chars]) {
        return NO;
    }
    if (self.textScroll) self.textScroll->maxLineChars = chars;
    return YES;
}

// scrollhidden: a list box's scroll bar hidden
- (BOOL)ItemParse_scrollhidden:(UDMenuSource *)handle {
    [self validateTypeData];
    UDMenuListBox *listPtr = self.listBox;
    if (type == ITEM_TYPE_LISTBOX && listPtr) {
        listPtr->scrollhidden = YES;
    }
    return YES;
}

// invertyesno <integer>
- (BOOL)ItemParse_invertyesno:(UDMenuSource *)handle {
    return [handle parseInt:&invertYesNo];
}

// rectcvar <cvar> (multiplayer's): the rect the cvar's four numbers, where
// it has them (the game's cvars: none here)
- (BOOL)ItemParse_rectcvar:(UDMenuSource *)handle {
    idToken token;
    if (![handle readToken:&token]) {
        return NO;
    }
    // There may be no cvar built for this, and that's okay. . . I guess.
    return YES;
}

// selectNext, selectPrev <script> (single player's)
- (BOOL)ItemParse_selectionNext:(UDMenuSource *)handle {
    return [handle parseScript:&selectionNext];
}

- (BOOL)ItemParse_selectionPrev:(UDMenuSource *)handle {
    return [handle parseScript:&selectionPrev];
}

// cvarSubString (single player's): the enable cvar's value a part of the cvar's
- (BOOL)ItemParse_cvarsubstring:(UDMenuSource *)handle {
    cvarFlags |= CVAR_SUBSTRING;
    return YES;
}

/*
===============
Item_Parse
===============
*/
- (BOOL)parse:(UDMenuSource *)handle {
    idToken token;
    BOOL sp = !handle.dialect.readsWithPrecompiler;     // Jedi Academy single player's

    self.dialect = handle.dialect;
    if (![handle readWord:&token])
        return NO;
    if (*token.text != '{') {
        return NO;
    }
    while ( 1 ) {
        if (![handle readWord:&token]) {
            if (sp) [handle warning:@"End of file inside menu item"]; else [handle error:@"end of file inside menu item"];
            return NO;
        }

        if (*token.text == '}') {
            return YES;
        }

        if (![self parseKeyword:token.text start:handle.tokenStart line:handle.line from:handle
                  unknownFormat:sp ? @"Unknown item keyword '%s'" : @"unknown menu item keyword %s"
                   failedFormat:sp ? @"Couldn't parse item keyword '%s'" : @"couldn't parse menu item keyword %s"]) {
            return NO;
        }
    }
    return NO;
}

@end
