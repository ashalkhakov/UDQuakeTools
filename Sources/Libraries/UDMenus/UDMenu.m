/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenu.m — Menu_Parse and its keywords' functions (ioq3's
 * code/ui/ui_shared.c, MenuParse_*), each the method of its name.
 */

#import "UDMenu.h"
#import "UDMenuDisplay.h"

static const char *const menuParseKeywords[][2] = {
    {"font", "MenuParse_font:"},
    {"name", "MenuParse_name:"},
    {"fullscreen", "MenuParse_fullscreen:"},
    {"rect", "MenuParse_rect:"},
    {"style", "MenuParse_style:"},
    {"visible", "MenuParse_visible:"},
    {"onOpen", "MenuParse_onOpen:"},
    {"onClose", "MenuParse_onClose:"},
    {"onESC", "MenuParse_onESC:"},
    {"border", "MenuParse_border:"},
    {"borderSize", "MenuParse_borderSize:"},
    {"backcolor", "MenuParse_backcolor:"},
    {"forecolor", "MenuParse_forecolor:"},
    {"bordercolor", "MenuParse_bordercolor:"},
    {"focuscolor", "MenuParse_focuscolor:"},
    {"disablecolor", "MenuParse_disablecolor:"},
    {"outlinecolor", "MenuParse_outlinecolor:"},
    {"background", "MenuParse_background:"},
    {"ownerdraw", "MenuParse_ownerdraw:"},
    {"ownerdrawFlag", "MenuParse_ownerdrawFlag:"},
    {"outOfBoundsClick", "MenuParse_outOfBounds:"},
    {"soundLoop", "MenuParse_soundLoop:"},
    {"itemDef", "MenuParse_itemDef:"},
    {"cinematic", "MenuParse_cinematic:"},
    {"popup", "MenuParse_popup:"},
    {"fadeClamp", "MenuParse_fadeClamp:"},
    {"fadeCycle", "MenuParse_fadeCycle:"},
    {"fadeAmount", "MenuParse_fadeAmount:"},
    {NULL, NULL}
};

@implementation UDMenu

/*
Menu_Init
*/
- (instancetype)initWithAssets:(UDMenuAssets *)assets {
    self = [super init];
    if (self) {
        _assets = assets;
        _items = [NSMutableArray array];
        cursorItem = -1;
        fadeAmount = assets->fadeAmount;
        fadeClamp = assets->fadeClamp;
        fadeCycle = assets->fadeCycle;
    }
    return self;
}

+ (NSArray<NSString *> *)keywordNames {
    static NSArray<NSString *> *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ names = [self keywordNames:menuParseKeywords]; });
    return names;
}

+ (SEL)parseSelectorForKeyword:(const char *)keyword {
    static NSDictionary *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ table = [self keywordTable:menuParseKeywords]; });
    return [self selectorForKeyword:keyword inTable:table];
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
        [assets registerFont:font pointSize:48 as:UDMenuFontText];   // DC->registerFont(menu->font, 48, &DC->Assets.textFont)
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

- (BOOL)MenuParse_style:(UDMenuSource *)handle {
    return [handle parseInt:&style];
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
    if (self.items.count < UD_MAX_MENUITEMS) {
        UDMenuItem *item = [[UDMenuItem alloc] init];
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

    if (![handle readToken:&token])
        return NO;
    if (*token.text != '{') {
        return NO;
    }

    while ( 1 ) {

        if (![handle readToken:&token]) {
            [handle error:@"end of file inside menu"];
            return NO;
        }

        if (*token.text == '}') {
            return YES;
        }

        if (![self parseKeyword:token.text start:handle.tokenStart line:handle.line from:handle
                  unknownFormat:@"unknown menu keyword %s" failedFormat:@"couldn't parse menu keyword %s"]) {
            return NO;
        }
    }
    return NO;
}

@end
