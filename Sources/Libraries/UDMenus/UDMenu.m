/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenu.m — Menu_Parse and its keywords' functions (ioq3's
 * code/ui/ui_shared.c, MenuParse_*), each the method of its name; where a
 * game's differs (iortcw's, OpenJK's), its dialect's.
 */

#import "UDMenu.h"
#import "UDMenuDisplay.h"

@implementation UDMenu

/*
Menu_Init
*/
- (instancetype)initWithAssets:(UDMenuAssets *)assets {
    return [self initWithAssets:assets dialect:[UDMenuDialect teamArena]];
}

- (instancetype)initWithAssets:(UDMenuAssets *)assets dialect:(UDMenuDialect *)dialect {
    self = [super init];
    if (self) {
        _assets = assets;
        _dialect = dialect;
        _items = [NSMutableArray array];
        cursorItem = -1;
        fadeAmount = assets->fadeAmount;
        fadeClamp = assets->fadeClamp;
        fadeCycle = assets->fadeCycle;
    }
    return self;
}

+ (NSArray<NSString *> *)keywordsOfDialect:(UDMenuDialect *)dialect {
    return dialect.menuKeywords;
}

+ (SEL)parserForKeyword:(const char *)keyword dialect:(UDMenuDialect *)dialect {
    return [dialect menuKeywordParser:keyword];
}

/// Whether its dialect is one of @a dialects.
- (BOOL)is:(UDMenuDialects)dialects {
    return [self.dialect isOneOf:dialects];
}

/*
Menu_UpdatePosition
*/
- (void)updatePosition {
    float x = rect.x;
    float y = rect.y;
    if (border != 0) {
        x += borderSize;
        y += borderSize;
    }

    for (UDMenuItem *item in self.items) {
        [item setScreenCoordsX:x y:y];
    }
}

/*
Menu_PostParse
*/
- (void)postParse {
    if (fullScreen) {
        rect.x = 0;
        rect.y = 0;
        rect.w = 640;
        rect.h = 480;
    }
    [self updatePosition];
}

#pragma mark - Menu Keyword Parse functions

- (BOOL)MenuParse_font:(UDMenuSource *)handle {
    if (![handle parseString:&font]) {
        return NO;
    }
    UDMenuAssets *assets = self.assets;
    if (!assets->fontRegistered) {
        if ([self is:UDMenuJA]) {
            // DC->Assets.qhMediumFont = DC->RegisterFont(menu->font) (single
            // player's UI_RegisterFont)
            [assets registerFont:font pointSize:0 as:UDMenuFontMedium];
            if ([self is:UDMenuJASP]) [assets uiRegisterFont:font];
        } else {
            // DC->registerFont(menu->font, 48, &DC->Assets.textFont)
            [assets registerFont:font pointSize:48 as:UDMenuFontText];
        }
        assets->fontRegistered = YES;
    }
    return YES;
}

- (BOOL)MenuParse_name:(UDMenuSource *)handle {
    return [handle parseString:&name];
}

- (BOOL)MenuParse_fullscreen:(UDMenuSource *)handle {
    return [handle parseInt:&fullScreen];
}

- (BOOL)MenuParse_rect:(UDMenuSource *)handle {
    return [handle parseRect:&rect];
}

// style <integer>; Jedi Academy single player's by name
- (BOOL)MenuParse_style:(UDMenuSource *)handle {
    if ([self is:UDMenuJASP]) {
        return [self parseName:handle into:&style lookUp:@selector(windowStyleNamed:) warning:@"Unknown menu style value '%@'"];
    }
    if (![handle parseInt:&style]) {
        if ([self is:UDMenuJAMP]) [handle warning:@"Unknown menu style value"];
        return NO;
    }
    return YES;
}

- (BOOL)MenuParse_visible:(UDMenuSource *)handle {
    int i;

    if (![handle parseInt:&i]) {
        return NO;
    }
    if (i) {
        flags |= WINDOW_VISIBLE;
    }
    return YES;
}

- (BOOL)MenuParse_onOpen:(UDMenuSource *)handle {
    return [handle parseScript:&onOpen];
}

- (BOOL)MenuParse_onClose:(UDMenuSource *)handle {
    return [handle parseScript:&onClose];
}

- (BOOL)MenuParse_onESC:(UDMenuSource *)handle {
    return [handle parseScript:&onESC];
}

- (BOOL)MenuParse_border:(UDMenuSource *)handle {
    return [handle parseInt:&border];
}

- (BOOL)MenuParse_borderSize:(UDMenuSource *)handle {
    return [handle parseFloat:&borderSize];
}

- (BOOL)MenuParse_backcolor:(UDMenuSource *)handle {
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

- (BOOL)MenuParse_forecolor:(UDMenuSource *)handle {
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

- (BOOL)MenuParse_bordercolor:(UDMenuSource *)handle {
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

- (BOOL)MenuParse_focuscolor:(UDMenuSource *)handle {
    int i;
    float f;

    for (i = 0; i < 4; i++) {
        if (![handle parseFloat:&f]) {
            return NO;
        }
        focusColor[i] = f;
    }
    return YES;
}

- (BOOL)MenuParse_disablecolor:(UDMenuSource *)handle {
    int i;
    float f;
    for (i = 0; i < 4; i++) {
        if (![handle parseFloat:&f]) {
            return NO;
        }
        disableColor[i] = f;
    }
    return YES;
}

- (BOOL)MenuParse_outlinecolor:(UDMenuSource *)handle {
    return [handle parseColor:outlineColor];
}

- (BOOL)MenuParse_background:(UDMenuSource *)handle {
    NSString *buff;

    if (![handle parseString:&buff]) {
        return NO;
    }
    background = buff;          // DC->registerShaderNoMip(buff)
    return YES;
}

- (BOOL)MenuParse_cinematic:(UDMenuSource *)handle {
    return [handle parseString:&cinematicName];
}

- (BOOL)MenuParse_ownerdrawFlag:(UDMenuSource *)handle {
    int i;

    if (![handle parseInt:&i]) {
        return NO;
    }
    ownerDrawFlags |= i;
    return YES;
}

- (BOOL)MenuParse_ownerdraw:(UDMenuSource *)handle {
    return [handle parseInt:&ownerDraw];
}

// decoration
- (BOOL)MenuParse_popup:(UDMenuSource *)handle {
    flags |= WINDOW_POPUP;
    return YES;
}

- (BOOL)MenuParse_outOfBounds:(UDMenuSource *)handle {
    flags |= WINDOW_OOB_CLICK;
    return YES;
}

- (BOOL)MenuParse_soundLoop:(UDMenuSource *)handle {
    return [handle parseString:&soundName];
}

- (BOOL)MenuParse_fadeClamp:(UDMenuSource *)handle {
    return [handle parseFloat:&fadeClamp];
}

- (BOOL)MenuParse_fadeAmount:(UDMenuSource *)handle {
    return [handle parseFloat:&fadeAmount];
}

- (BOOL)MenuParse_fadeCycle:(UDMenuSource *)handle {
    return [handle parseInt:&fadeCycle];
}

- (BOOL)MenuParse_itemDef:(UDMenuSource *)handle {
    int maxItems = self.dialect.maxMenuItems;
    if (self.items.count < maxItems) {
        UDMenuItem *item = [[UDMenuItem alloc] init];
        item.dialect = self.dialect;
        item.fileName = handle.fileName;
        int start = handle.tokenStart;
        if (![item parse:handle]) {
            return NO;
        }
        if (start >= 0 && handle.tokenEnd >= start) {
            item.sourceRange = NSMakeRange(start, handle.tokenEnd - start);
        }
        [item initControls];
        item->parent = self;
        [self.items addObject:item];
    } else if ([self is:UDMenuJASP]) {
        [handle warning:@"Exceeded item/menu max of %d", maxItems];
    }
    return YES;
}

// RTCW's

// execKey <key> { <script> }: the script run when the key (the token's
// first character) is pressed
- (BOOL)MenuParse_execKey:(UDMenuSource *)handle {
    idToken token;
    if (![handle readToken:&token]) {      // PC_Char_Parse
        return NO;
    }
    char keyname = token.text[0];
    // single player's index is unsigned; multiplayer's a signed char, which
    // only an index past 127 makes negative: none is kept for it here
    int keyindex = [self is:UDMenuWolfSP] ? (unsigned char)keyname : keyname;
    NSString *script;
    if (![handle parseScript:&script]) {
        return NO;
    }
    if (keyindex >= 0 && keyindex < UD_MAX_MENU_KEYS) {
        onKey[keyindex] = script;
    }
    return YES;
}

// execKeyInt <key code> { <script> }
- (BOOL)MenuParse_execKeyInt:(UDMenuSource *)handle {
    int keyname;
    if (![handle parseInt:&keyname]) {
        return NO;
    }
    NSString *script;
    if (![handle parseScript:&script]) {
        return NO;
    }
    // the game doesn't check: past the array is past its menu
    if (keyname >= 0 && keyname < UD_MAX_MENU_KEYS) {
        onKey[keyname] = script;
    }
    return YES;
}

- (BOOL)MenuParse_onROQDone:(UDMenuSource *)handle {
    return [handle parseScript:&onROQDone];
}

- (BOOL)MenuParse_modal:(UDMenuSource *)handle {
    flags |= WINDOW_MODAL;
    return YES;
}

// Jedi Academy's

- (BOOL)MenuParse_onAccept:(UDMenuSource *)handle {
    return [handle parseScript:&onAccept];
}

- (BOOL)MenuParse_descX:(UDMenuSource *)handle {
    return [handle parseInt:&descX];
}

- (BOOL)MenuParse_descY:(UDMenuSource *)handle {
    return [handle parseInt:&descY];
}

- (BOOL)MenuParse_descScale:(UDMenuSource *)handle {
    return [handle parseFloat:&descScale];
}

- (BOOL)MenuParse_descTextStyle:(UDMenuSource *)handle {
    return [handle parseInt:&descTextStyle];
}

- (BOOL)MenuParse_appearanceIncrement:(UDMenuSource *)handle {
    return [handle parseFloat:&appearanceIncrement];
}

// descAlignment <integer>; single player's by name
- (BOOL)MenuParse_descAlignment:(UDMenuSource *)handle {
    if ([self is:UDMenuJASP]) {
        return [self parseName:handle into:&descAlignment lookUp:@selector(alignmentNamed:) warning:@"Unknown desc alignment value '%@'"];
    }
    if (![handle parseInt:&descAlignment]) {
        [handle warning:@"Unknown desc alignment value"];
        return NO;
    }
    return YES;
}

- (BOOL)MenuParse_descColor:(UDMenuSource *)handle {
    int i;
    float f;

    for (i = 0; i < 4; i++) {
        if (![handle parseFloat:&f]) {
            return NO;
        }
        descColor[i] = f;
    }
    return YES;
}

- (BOOL)MenuParse_ignoreescape:(UDMenuSource *)handle {
    int i;
    if (![handle parseInt:&i]) {
        return NO;
    }
    if (i) {
        flags |= WINDOW_IGNORE_ESCAPE;
    }
    return YES;
}

/*
===============
Menu_Parse
===============
*/
- (BOOL)parse:(UDMenuSource *)handle {
    idToken token;
    // Jedi Academy single player's reads words (PC_ParseExt), warning
    BOOL com = !handle.dialect.readsWithPrecompiler;

    if (![handle readToken:&token])
        return NO;
    if (*token.text != '{') {
        if (com) [handle warning:@"Misplaced {"];
        return NO;
    }

    while ( 1 ) {

        if (![handle readToken:&token]) {
            if (com) [handle warning:@"End of file inside menu."];
            else [handle error:@"end of file inside menu"];
            return NO;
        }

        if (*token.text == '}') {
            return YES;
        }

        if (com) {
            if (![self parseKeyword:token.text start:handle.tokenStart line:handle.line from:handle
                      unknownFormat:@"Unknown menu keyword %s" failedFormat:@"Couldn't parse menu keyword %s as %s"]) {
                return NO;
            }
        } else if (![self parseKeyword:token.text start:handle.tokenStart line:handle.line from:handle
                         unknownFormat:@"unknown menu keyword %s" failedFormat:@"couldn't parse menu keyword %s"]) {
            return NO;
        }
    }
    return NO;
}

@end
