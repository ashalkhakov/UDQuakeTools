/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuDisplay.m — ui_main.c's and cg_main.c's menu loading (ioq3), and
 * ui_shared.c's Menu_New, Menu_Reset and Menus_FindByName.
 */

#import "UDMenuDisplay.h"
#import "UDMenuKeyBindings.h"
#import "UDMenuFontInfo.h"
#import "UDMenuPainting.h"
#import "UDMenuCapture.h"
#import "idLexer.h"
#import "idDeclManager.h"

// ui_shared.h's asset names
#define ASSET_GRADIENTBAR           "ui/assets/gradientbar2.tga"
#define ASSET_SCROLLBAR             "ui/assets/scrollbar.tga"
#define ASSET_SCROLLBAR_ARROWDOWN   "ui/assets/scrollbar_arrow_dwn_a.tga"
#define ASSET_SCROLLBAR_ARROWUP     "ui/assets/scrollbar_arrow_up_a.tga"
#define ASSET_SCROLLBAR_ARROWLEFT   "ui/assets/scrollbar_arrow_left.tga"
#define ASSET_SCROLLBAR_ARROWRIGHT  "ui/assets/scrollbar_arrow_right.tga"
#define ASSET_SCROLL_THUMB          "ui/assets/scrollbar_thumb.tga"
#define ASSET_SLIDER_BAR            "ui/assets/slider2.tga"
#define ASSET_SLIDER_THUMB          "ui/assets/sliderbutt_1.tga"

#define BLINK_DIVISOR 200

// q_math.c's g_color_table
static const float g_color_table[8][4] = {
    {0.0f, 0.0f, 0.0f, 1.0f},
    {1.0f, 0.0f, 0.0f, 1.0f},
    {0.0f, 1.0f, 0.0f, 1.0f},
    {1.0f, 1.0f, 0.0f, 1.0f},
    {0.0f, 0.0f, 1.0f, 1.0f},
    {0.0f, 1.0f, 1.0f, 1.0f},
    {1.0f, 0.0f, 1.0f, 1.0f},
    {1.0f, 1.0f, 1.0f, 1.0f},
};
#define ColorIndex( c ) ( ( ( c ) - '0' ) & 0x07 )

/// Q_IsColorString: ^ and a letter or digit.
static BOOL Q_IsColorString( const char *p ) {
    if ( !p || p[0] != '^' || p[1] == 0 || p[1] < 0 ) return NO;
    return isalnum( (unsigned char)p[1] ) ? YES : NO;
}

/// A menu's text, as the game has it: its bytes (Latin-1).
static NSData *UDMenuTextBytes( NSString *text ) {
    NSMutableData *bytes = [[text dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES] mutableCopy] ?: [NSMutableData data];
    [bytes appendBytes:"" length:1];
    return bytes;
}

@implementation UDMenuAssets
- (void)registerFont:(NSString *)name pointSize:(int)pointSize as:(UDMenuFont)font {
    fontName[font] = [name copy];
    fontPointSize[font] = pointSize;
}
@end

@implementation UDMenuDisplay {
    id<idFileSystemReading> _fileSystem;
    NSMutableDictionary<NSString *, NSString *> *_cvars;            // by name, lower-cased
    NSMutableDictionary<NSString *, id> *_shaderHandles;            // by name: a handle, or NSNull for 0
    UDMenuFontInfo *_fonts[3];
    BOOL _assetsCached;
    id _whiteShader, _gradientBar, _scrollBar, _scrollBarArrowUp, _scrollBarArrowDown, _scrollBarArrowLeft,
       _scrollBarArrowRight, _scrollBarThumb, _sliderBar, _sliderThumb;
}

- (instancetype)initWithFileSystem:(id<idFileSystemReading>)fileSystem module:(UDMenuModule)module {
    self = [super init];
    if (self) {
        _fileSystem = fileSystem;
        _module = module;
        _assets = [[UDMenuAssets alloc] init];
        _menus = [NSMutableArray array];
        _problems = [NSMutableArray array];
        _cvars = [NSMutableDictionary dictionary];
        _shaderHandles = [NSMutableDictionary dictionary];
        // cvarTable's (ui_main.c; cg_main.c's cg_smallFont, cg_bigFont are these)
        _cvars[@"ui_smallfont"] = @"0.25";
        _cvars[@"ui_bigfont"] = @"0.4";
        _keyBindings = [[UDMenuKeyBindings alloc] init];
        _controls = [[UDMenuControls alloc] init];
    }
    return self;
}

/// Com_Printf's: a line of the load's, as a problem of no file's.
- (void)print:(NSString *)message file:(NSString *)file isError:(BOOL)isError {
    [self.problems addObject:[[UDMenuProblem alloc] initWithFile:file line:0 message:message isError:isError]];
}

- (UDMenuSource *)sourceOfFile:(NSString *)path {
    UDMenuSource *src = [[UDMenuSource alloc] initWithFile:path fileSystem:_fileSystem];
    src.problems = self.problems;
    return src;
}

/*
Menu_Reset
*/
- (void)reset {
    [self.menus removeAllObjects];
}

/*
Menus_FindByName
*/
- (UDMenu *)menuNamed:(NSString *)name {
    for (UDMenu *menu in self.menus) {
        if (menu->name && [menu->name caseInsensitiveCompare:name] == NSOrderedSame) {
            return menu;
        }
    }
    return nil;
}

/*
===============
Menu_New
===============
*/
- (nullable UDMenu *)newMenu:(UDMenuSource *)handle {
    if (self.menus.count < UD_MAX_MENUS) {
        UDMenu *menu = [[UDMenu alloc] initWithAssets:self.assets];
        menu.fileName = handle.fileName;
        int start = handle.tokenStart;
        if ([menu parse:handle]) {
            if (start >= 0 && handle.tokenEnd >= start) {
                menu.sourceRange = NSMakeRange(start, handle.tokenEnd - start);
            }
            [menu postParse];
            [self.menus addObject:menu];
            return menu;
        }
    }
    return nil;
}

/*
Asset_Parse (ui_main.c), CG_Asset_Parse (cg_main.c): the same keywords; the
UI's text font is registered for the menus' "font" not to register theirs.
*/
- (BOOL)parseAssets:(UDMenuSource *)handle {
    idToken token;
    NSString *tempStr;
    UDMenuAssets *assets = self.assets;

    if (![handle readToken:&token])
        return NO;
    if (strcasecmp(token.text, "{") != 0) {
        return NO;
    }

    while ( 1 ) {

        if (![handle readToken:&token])
            return NO;

        if (strcasecmp(token.text, "}") == 0) {
            return YES;
        }

        // font
        if (strcasecmp(token.text, "font") == 0) {
            int pointSize;
            if (![handle parseString:&tempStr] || ![handle parseInt:&pointSize]) {
                return NO;
            }
            [assets registerFont:tempStr pointSize:pointSize as:UDMenuFontText];
            if (self.module == UDMenuModuleUI) {
                assets->fontRegistered = YES;
            }
            continue;
        }

        if (strcasecmp(token.text, "smallFont") == 0) {
            int pointSize;
            if (![handle parseString:&tempStr] || ![handle parseInt:&pointSize]) {
                return NO;
            }
            [assets registerFont:tempStr pointSize:pointSize as:UDMenuFontSmall];
            continue;
        }

        if (strcasecmp(token.text, "bigFont") == 0) {
            int pointSize;
            if (![handle parseString:&tempStr] || ![handle parseInt:&pointSize]) {
                return NO;
            }
            [assets registerFont:tempStr pointSize:pointSize as:UDMenuFontBig];
            continue;
        }

        // gradientbar
        if (strcasecmp(token.text, "gradientbar") == 0) {
            if (![handle parseString:&tempStr]) {
                return NO;
            }
            assets->gradientBar = tempStr;      // trap_R_RegisterShaderNoMip(tempStr)
            continue;
        }

        // enterMenuSound
        if (strcasecmp(token.text, "menuEnterSound") == 0) {
            if (![handle parseString:&tempStr]) {
                return NO;
            }
            assets->menuEnterSound = tempStr;
            continue;
        }

        // exitMenuSound
        if (strcasecmp(token.text, "menuExitSound") == 0) {
            if (![handle parseString:&tempStr]) {
                return NO;
            }
            assets->menuExitSound = tempStr;
            continue;
        }

        // itemFocusSound
        if (strcasecmp(token.text, "itemFocusSound") == 0) {
            if (![handle parseString:&tempStr]) {
                return NO;
            }
            assets->itemFocusSound = tempStr;
            continue;
        }

        // menuBuzzSound
        if (strcasecmp(token.text, "menuBuzzSound") == 0) {
            if (![handle parseString:&tempStr]) {
                return NO;
            }
            assets->menuBuzzSound = tempStr;
            continue;
        }

        if (strcasecmp(token.text, "cursor") == 0) {
            if (![handle parseString:&tempStr]) {
                return NO;
            }
            assets->cursorStr = tempStr;
            continue;
        }

        if (strcasecmp(token.text, "fadeClamp") == 0) {
            if (![handle parseFloat:&assets->fadeClamp]) {
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "fadeCycle") == 0) {
            if (![handle parseInt:&assets->fadeCycle]) {
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "fadeAmount") == 0) {
            if (![handle parseFloat:&assets->fadeAmount]) {
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "shadowX") == 0) {
            if (![handle parseFloat:&assets->shadowX]) {
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "shadowY") == 0) {
            if (![handle parseFloat:&assets->shadowY]) {
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "shadowColor") == 0) {
            if (![handle parseColor:assets->shadowColor]) {
                return NO;
            }
            assets->shadowFadeClamp = assets->shadowColor[3];
            continue;
        }

    }
    return NO;
}

/*
UI_ParseMenu (ui_main.c), CG_ParseMenu (cg_main.c): the same, but for the
cgame's fallback when the file is not there.
*/
- (NSArray<UDMenu *> *)parseMenu:(UDMenuSource *)handle {
    NSMutableArray<UDMenu *> *added = [NSMutableArray array];
    idToken token;

    while ( 1 ) {
        if (![handle readToken:&token]) {
            break;
        }

        if ( token.text[0] == '}' ) {
            break;
        }

        if (strcasecmp(token.text, "assetGlobalDef") == 0) {
            if ([self parseAssets:handle]) {
                continue;
            } else {
                break;
            }
        }

        if (strcasecmp(token.text, "menudef") == 0) {
            // start a new menu
            UDMenu *menu = [self newMenu:handle];
            if (menu) [added addObject:menu];
        }
    }
    return added;
}

- (NSArray<UDMenu *> *)parseMenuFile:(NSString *)menuFile {
    UDMenuSource *handle;
    if (self.module == UDMenuModuleUI) {
        handle = [self sourceOfFile:menuFile];
    } else {
        handle = [self sourceOfFile:menuFile];
        if (!handle)
            handle = [self sourceOfFile:@"ui/testhud.menu"];
    }
    if (!handle) {
        return @[];
    }
    return [self parseMenu:handle];
}

- (NSArray<UDMenu *> *)parseMenuText:(NSData *)text name:(NSString *)menuFile {
    UDMenuSource *handle = [[UDMenuSource alloc] initWithText:text name:menuFile fileSystem:_fileSystem];
    handle.problems = self.problems;
    return [self parseMenu:handle];
}

- (NSArray<UDMenu *> *)menusOfFile:(NSString *)menuFile {
    NSMutableArray<UDMenu *> *menus = [NSMutableArray array];
    for (UDMenu *menu in self.menus) {
        if (menu.fileName && [menu.fileName caseInsensitiveCompare:menuFile] == NSOrderedSame) {
            [menus addObject:menu];
        }
    }
    return menus;
}

- (NSArray<UDMenu *> *)replaceMenusOfFile:(NSString *)menuFile withText:(NSData *)text {
    NSArray<UDMenu *> *old = [self menusOfFile:menuFile];
    NSUInteger place = old.count ? [self.menus indexOfObjectIdenticalTo:old.firstObject] : self.menus.count;
    [self.menus removeObjectsInArray:old];
    NSArray<UDMenu *> *added = [self parseMenuText:text name:menuFile];
    [self.menus removeObjectsInArray:added];
    [self.menus insertObjects:added atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(MIN(place, self.menus.count), added.count)]];
    return added;
}

/*
Load_Menu (ui_main.c)
*/
- (BOOL)loadMenu:(UDMenuSource *)handle {
    idToken token;

    if (![handle readToken:&token])
        return NO;
    if (token.text[0] != '{') {
        return NO;
    }

    while ( 1 ) {

        if (![handle readToken:&token])
            return NO;

        if ( token.text[0] == 0 ) {
            return NO;
        }

        if ( token.text[0] == '}' ) {
            return YES;
        }

        [self parseMenuFile:@(token.text)];
    }
    return NO;
}

/*
UI_LoadMenus (ui_main.c)
*/
- (void)loadUIMenus:(NSString *)menuFile reset:(BOOL)reset {
    idToken token;
    UDMenuSource *handle;

    handle = [self sourceOfFile:menuFile];
    if (!handle) {
        [self print:[NSString stringWithFormat:@"menu file not found: %@, using default", menuFile] file:menuFile isError:NO];
        handle = [self sourceOfFile:@"ui/menus.txt"];
        if (!handle) {
            [self print:@"default menu file not found: ui/menus.txt, unable to continue!" file:@"ui/menus.txt" isError:YES];
            return;
        }
    }

    if (reset) {
        [self reset];
    }

    while ( 1 ) {
        if (![handle readToken:&token])
            break;
        if ( token.text[0] == 0 || token.text[0] == '}') {
            break;
        }

        if (strcasecmp(token.text, "loadmenu") == 0) {
            if ([self loadMenu:handle]) {
                continue;
            } else {
                break;
            }
        }
    }
}

/// COM_ParseExt( p, qtrue ) over the lexer of COM_ParseExt's text.
static const char *UDParseExt(idLexer *src, idToken *token) {
    if (![src readToken:token error:NULL]) {
        idToken_Clear(token);
    }
    return token->text;
}

/*
CG_Load_Menu (cg_main.c)
*/
- (BOOL)loadCGameMenu:(idLexer *)p {
    idToken token;
    idToken_Init(&token);

    UDParseExt(p, &token);

    if (token.text[0] != '{') {
        return NO;
    }

    while ( 1 ) {

        UDParseExt(p, &token);

        if (strcasecmp(token.text, "}") == 0) {
            return YES;
        }

        if (!token.text[0]) {
            return NO;
        }

        [self parseMenuFile:@(token.text)];
    }
    return NO;
}

/*
CG_LoadMenus (cg_main.c)
*/
- (void)loadCGameMenus:(NSString *)menuFile {
    void *buffer = NULL;
    int len = [_fileSystem readFile:menuFile buffer:&buffer timestamp:NULL error:NULL];
    if (len < 0 || !buffer) {
        [self print:[NSString stringWithFormat:@"menu file not found: %@, using default", menuFile] file:menuFile isError:NO];
        menuFile = @"ui/hud.txt";
        len = [_fileSystem readFile:menuFile buffer:&buffer timestamp:NULL error:NULL];
        if (len < 0 || !buffer) {
            [self print:@"default menu file not found: ui/hud.txt, unable to continue!" file:menuFile isError:YES];
            return;
        }
    }

    if ( len >= UD_MAX_MENUDEFFILE ) {
        [_fileSystem freeFile:buffer error:NULL];
        [self print:[NSString stringWithFormat:@"menu file too large: %@ is %i, max allowed is %i", menuFile, len, UD_MAX_MENUDEFFILE]
               file:menuFile isError:YES];
        return;
    }

    // COM_Compress( buf ) drops the comments, which the lexer skips
    idLexer *p = [[idLexer alloc] initWithBuffer:buffer length:len name:menuFile flags:SHADER_LEXER_FLAGS
                                       fileSystem:_fileSystem error:NULL];

    [self reset];

    idToken token;
    idToken_Init(&token);
    while ( 1 ) {
        UDParseExt(p, &token);
        if (!token.text[0]) {
            break;
        }

        if ( strcasecmp( token.text, "}" ) == 0 ) {
            break;
        }

        if (strcasecmp(token.text, "loadmenu") == 0) {
            if ([self loadCGameMenu:p]) {
                continue;
            } else {
                break;
            }
        }
    }
    p = nil;
    [_fileSystem freeFile:buffer error:NULL];
}

- (void)loadMenus:(NSString *)menuFile reset:(BOOL)reset {
    if (self.module == UDMenuModuleUI) {
        [self loadUIMenus:menuFile reset:reset];
    } else {
        [self loadCGameMenus:menuFile];
    }
}

#pragma mark - The display context

- (void)setRenderer:(id<UDMenuRendering>)renderer {
    _renderer = renderer;
    [_shaderHandles removeAllObjects];
    for (int i = 0; i < 3; i++) _fonts[i] = nil;
    _assetsCached = NO;
}

- (NSString *)cvarString:(NSString *)name {
    return _cvars[name.lowercaseString] ?: @"";
}

- (float)cvarValue:(NSString *)name {
    return (float)atof([self cvarString:name].UTF8String);
}

- (BOOL)hasCvar:(NSString *)name {
    return _cvars[name.lowercaseString] != nil;
}

- (void)setCvar:(NSString *)name value:(NSString *)value {
    _cvars[name.lowercaseString] = [value copy] ?: @"";
}

- (id)shaderNamed:(NSString *)name {
    if (name == nil || self.renderer == nil) return nil;
    id known = _shaderHandles[name];
    if (known == nil) {
        known = [self.renderer registerShaderNoMip:name] ?: [NSNull null];
        _shaderHandles[name] = known;
    }
    return known == [NSNull null] ? nil : known;
}

- (UDMenuFontInfo *)font:(UDMenuFont)font {
    if (_fonts[font] == nil) {
        UDMenuFontInfo *registered = nil;
        if (self.assets->fontName[font] != nil) {
            registered = [self.renderer registerFont:self.assets->fontName[font] pointSize:self.assets->fontPointSize[font]];
        }
        _fonts[font] = registered ?: [[UDMenuFontInfo alloc] init];
    }
    return _fonts[font];
}

/// AssetCache (and _UI_Init's whiteShader): the shaders registered.
- (void)cacheAssets {
    if (_assetsCached) return;
    _assetsCached = YES;
    _whiteShader = [self shaderNamed:@"white"];
    _gradientBar = [self shaderNamed:@ASSET_GRADIENTBAR];
    _scrollBar = [self shaderNamed:@ASSET_SCROLLBAR];
    _scrollBarArrowDown = [self shaderNamed:@ASSET_SCROLLBAR_ARROWDOWN];
    _scrollBarArrowUp = [self shaderNamed:@ASSET_SCROLLBAR_ARROWUP];
    _scrollBarArrowLeft = [self shaderNamed:@ASSET_SCROLLBAR_ARROWLEFT];
    _scrollBarArrowRight = [self shaderNamed:@ASSET_SCROLLBAR_ARROWRIGHT];
    _scrollBarThumb = [self shaderNamed:@ASSET_SCROLL_THUMB];
    _sliderBar = [self shaderNamed:@ASSET_SLIDER_BAR];
    _sliderThumb = [self shaderNamed:@ASSET_SLIDER_THUMB];
}

- (id)whiteShader { [self cacheAssets]; return _whiteShader; }
- (id)gradientBar { [self cacheAssets]; return _gradientBar; }
- (id)scrollBar { [self cacheAssets]; return _scrollBar; }
- (id)scrollBarArrowUp { [self cacheAssets]; return _scrollBarArrowUp; }
- (id)scrollBarArrowDown { [self cacheAssets]; return _scrollBarArrowDown; }
- (id)scrollBarArrowLeft { [self cacheAssets]; return _scrollBarArrowLeft; }
- (id)scrollBarArrowRight { [self cacheAssets]; return _scrollBarArrowRight; }
- (id)scrollBarThumb { [self cacheAssets]; return _scrollBarThumb; }
- (id)sliderBar { [self cacheAssets]; return _sliderBar; }
- (id)sliderThumb { [self cacheAssets]; return _sliderThumb; }

- (void)setColor:(const float *)rgba {
    [self.renderer setColor:rgba];
}

/*
UI_DrawHandlePic
*/
- (void)drawHandlePicX:(float)x y:(float)y w:(float)w h:(float)h shader:(id)hShader {
    float s0, s1, t0, t1;

    if( w < 0 ) {   // flip about vertical
        w  = -w;
        s0 = 1;
        s1 = 0;
    }
    else {
        s0 = 0;
        s1 = 1;
    }

    if( h < 0 ) {   // flip about horizontal
        h  = -h;
        t0 = 1;
        t1 = 0;
    }
    else {
        t0 = 0;
        t1 = 1;
    }

    // UI_AdjustFrom640: the screen is the virtual one
    [self.renderer drawStretchPicX:x y:y w:w h:h s1:s0 t1:t0 s2:s1 t2:t1 shader:hShader];
}

/*
UI_FillRect
*/
- (void)fillRectX:(float)x y:(float)y w:(float)width h:(float)height color:(const float *)color {
    [self.renderer setColor:color];
    [self.renderer drawStretchPicX:x y:y w:width h:height s1:0 t1:0 s2:0 t2:0 shader:self.whiteShader];
    [self.renderer setColor:NULL];
}

/*
_UI_DrawSides
*/
- (void)drawSidesX:(float)x y:(float)y w:(float)w h:(float)h size:(float)size {
    [self.renderer drawStretchPicX:x y:y w:size h:h s1:0 t1:0 s2:0 t2:0 shader:self.whiteShader];
    [self.renderer drawStretchPicX:x + w - size y:y w:size h:h s1:0 t1:0 s2:0 t2:0 shader:self.whiteShader];
}

/*
_UI_DrawTopBottom
*/
- (void)drawTopBottomX:(float)x y:(float)y w:(float)w h:(float)h size:(float)size {
    [self.renderer drawStretchPicX:x y:y w:w h:size s1:0 t1:0 s2:0 t2:0 shader:self.whiteShader];
    [self.renderer drawStretchPicX:x y:y + h - size w:w h:size s1:0 t1:0 s2:0 t2:0 shader:self.whiteShader];
}

/*
_UI_DrawRect
*/
- (void)drawRectX:(float)x y:(float)y w:(float)width h:(float)height size:(float)size color:(const float *)color {
    [self.renderer setColor:color];

    [self drawTopBottomX:x y:y w:width h:height size:size];
    [self drawSidesX:x y:y w:width h:height size:size];

    [self.renderer setColor:NULL];
}

/// The font @a scale is drawn in: Text_Paint's choice (the cgame's takes
/// the big one above ui_bigFont, the UI's from it).
- (UDMenuFontInfo *)fontForScale:(float)scale {
    if (scale <= [self cvarValue:@"ui_smallFont"]) {
        return [self font:UDMenuFontSmall];
    } else if (self.module == UDMenuModuleCGame ? scale > [self cvarValue:@"ui_bigFont"] : scale >= [self cvarValue:@"ui_bigFont"]) {
        return [self font:UDMenuFontBig];
    }
    return [self font:UDMenuFontText];
}

/*
Text_Width
*/
- (int)textWidth:(NSString *)aText scale:(float)scale limit:(int)limit {
    int count, len;
    float out;
    const UDMenuGlyphInfo *glyph;
    float useScale;
    NSData *bytes = aText ? UDMenuTextBytes(aText) : nil;
    const char *text = bytes.bytes;
    const char *s = text;
    UDMenuFontInfo *font = [self fontForScale:scale];
    useScale = scale * font.glyphScale;
    out = 0;
    if (text) {
        len = (int)strlen(text);
        if (limit > 0 && len > limit) {
            len = limit;
        }
        count = 0;
        while (s && *s && count < len) {
            if ( Q_IsColorString(s) ) {
                s += 2;
                continue;
            } else {
                glyph = [font glyphAt:*s & 255];
                out += glyph->xSkip;
                s++;
                count++;
            }
        }
    }
    return (int)(out * useScale);
}

/*
Text_Height
*/
- (int)textHeight:(NSString *)aText scale:(float)scale limit:(int)limit {
    int len, count;
    float max;
    const UDMenuGlyphInfo *glyph;
    float useScale;
    NSData *bytes = aText ? UDMenuTextBytes(aText) : nil;
    const char *text = bytes.bytes;
    const char *s = text;
    UDMenuFontInfo *font = [self fontForScale:scale];
    useScale = scale * font.glyphScale;
    max = 0;
    if (text) {
        len = (int)strlen(text);
        if (limit > 0 && len > limit) {
            len = limit;
        }
        count = 0;
        while (s && *s && count < len) {
            if ( Q_IsColorString(s) ) {
                s += 2;
                continue;
            } else {
                glyph = [font glyphAt:*s & 255];
                if (max < glyph->height) {
                    max = glyph->height;
                }
                s++;
                count++;
            }
        }
    }
    return (int)(max * useScale);
}

/*
Text_PaintChar
*/
- (void)paintCharX:(float)x y:(float)y width:(float)width height:(float)height scale:(float)scale
             glyph:(const UDMenuGlyphInfo *)glyph shader:(id)hShader {
    float w, h;
    w = width * scale;
    h = height * scale;
    [self.renderer drawStretchPicX:x y:y w:w h:h s1:glyph->s t1:glyph->t s2:glyph->s2 t2:glyph->t2 shader:hShader];
}

/*
Text_Paint
*/
- (void)drawTextX:(float)x y:(float)y scale:(float)scale color:(const float *)color text:(NSString *)aText
           adjust:(float)adjust limit:(int)limit style:(int)style {
    int len, count;
    float newColor[4];
    float colorBlack[4] = { 0, 0, 0, 1 };
    const UDMenuGlyphInfo *glyph;
    float useScale;
    UDMenuFontInfo *font = [self fontForScale:scale];
    useScale = scale * font.glyphScale;
    if (aText) {
        NSData *bytes = UDMenuTextBytes(aText);
        const char *text = bytes.bytes;
        const char *s = text;
        [self.renderer setColor:color];
        memcpy(&newColor[0], &color[0], sizeof(newColor));
        len = (int)strlen(text);
        if (limit > 0 && len > limit) {
            len = limit;
        }
        count = 0;
        while (s && *s && count < len) {
            glyph = [font glyphAt:*s & 255];
            if ( Q_IsColorString( s ) ) {
                memcpy( newColor, g_color_table[ColorIndex(*(s+1))], sizeof( newColor ) );
                newColor[3] = color[3];
                [self.renderer setColor:newColor];
                s += 2;
                continue;
            } else {
                float yadj = useScale * glyph->top;
                if (style == ITEM_TEXTSTYLE_SHADOWED || style == ITEM_TEXTSTYLE_SHADOWEDMORE) {
                    int ofs = style == ITEM_TEXTSTYLE_SHADOWED ? 1 : 2;
                    colorBlack[3] = newColor[3];
                    [self.renderer setColor:colorBlack];
                    [self paintCharX:x + ofs y:y - yadj + ofs width:glyph->imageWidth height:glyph->imageHeight
                               scale:useScale glyph:glyph shader:[font shaderOfGlyph:*s & 255]];
                    [self.renderer setColor:newColor];
                    colorBlack[3] = 1.0;
                }
                [self paintCharX:x y:y - yadj width:glyph->imageWidth height:glyph->imageHeight
                           scale:useScale glyph:glyph shader:[font shaderOfGlyph:*s & 255]];

                x += (glyph->xSkip * useScale) + adjust;
                s++;
                count++;
            }
        }
        [self.renderer setColor:NULL];
    }
}

/*
Text_PaintWithCursor
*/
- (void)drawTextWithCursorX:(float)x y:(float)y scale:(float)scale color:(const float *)color text:(NSString *)aText
                  cursorPos:(int)cursorPos cursor:(char)cursor limit:(int)limit style:(int)style {
    if (self.module == UDMenuModuleCGame) {
        // CG_Text_PaintWithCursor
        [self drawTextX:x y:y scale:scale color:color text:aText adjust:0 limit:limit style:style];
        return;
    }
    int len, count;
    float newColor[4];
    float colorBlack[4] = { 0, 0, 0, 1 };
    const UDMenuGlyphInfo *glyph, *glyph2;
    float yadj;
    float useScale;
    UDMenuFontInfo *font = [self fontForScale:scale];
    useScale = scale * font.glyphScale;
    if (aText) {
        NSData *bytes = UDMenuTextBytes(aText);
        const char *text = bytes.bytes;
        const char *s = text;
        [self.renderer setColor:color];
        memcpy(&newColor[0], &color[0], sizeof(newColor));
        len = (int)strlen(text);
        if (limit > 0 && len > limit) {
            len = limit;
        }
        count = 0;
        glyph2 = [font glyphAt:cursor & 255];
        id cursorShader = [font shaderOfGlyph:cursor & 255];
        while (s && *s && count < len) {
            glyph = [font glyphAt:*s & 255];
            if ( Q_IsColorString( s ) ) {
                memcpy( newColor, g_color_table[ColorIndex(*(s+1))], sizeof( newColor ) );
                newColor[3] = color[3];
                [self.renderer setColor:newColor];
                s += 2;
                continue;
            } else {
                yadj = useScale * glyph->top;
                if (style == ITEM_TEXTSTYLE_SHADOWED || style == ITEM_TEXTSTYLE_SHADOWEDMORE) {
                    int ofs = style == ITEM_TEXTSTYLE_SHADOWED ? 1 : 2;
                    colorBlack[3] = newColor[3];
                    [self.renderer setColor:colorBlack];
                    [self paintCharX:x + ofs y:y - yadj + ofs width:glyph->imageWidth height:glyph->imageHeight
                               scale:useScale glyph:glyph shader:[font shaderOfGlyph:*s & 255]];
                    colorBlack[3] = 1.0;
                    [self.renderer setColor:newColor];
                }
                [self paintCharX:x y:y - yadj width:glyph->imageWidth height:glyph->imageHeight
                           scale:useScale glyph:glyph shader:[font shaderOfGlyph:*s & 255]];

                yadj = useScale * glyph2->top;
                if (count == cursorPos && !((self.realTime/BLINK_DIVISOR) & 1)) {
                    [self paintCharX:x y:y - yadj width:glyph2->imageWidth height:glyph2->imageHeight
                               scale:useScale glyph:glyph2 shader:cursorShader];
                }

                x += (glyph->xSkip * useScale);
                s++;
                count++;
            }
        }
        // need to paint cursor at end of text
        if (cursorPos == len && !((self.realTime/BLINK_DIVISOR) & 1)) {
            yadj = useScale * glyph2->top;
            [self paintCharX:x y:y - yadj width:glyph2->imageWidth height:glyph2->imageHeight
                       scale:useScale glyph:glyph2 shader:cursorShader];
        }

        [self.renderer setColor:NULL];
    }
}

#pragma mark - The game's

- (BOOL)ownerDrawVisible:(int)flags {
    return YES;
}

- (int)ownerDrawWidth:(int)ownerDraw scale:(float)scale {
    return 0;
}

- (float)ownerDrawValue:(int)ownerDraw {
    return 0;
}

- (int)feederCount:(float)feederID {
    return 0;
}

- (id)feederItemImage:(float)feederID index:(int)index {
    return nil;
}

- (NSString *)feederItemText:(float)feederID index:(int)index column:(int)column optionalImage:(id *)handle {
    *handle = nil;
    return @"";
}

- (void)ownerDrawItemX:(float)x y:(float)y w:(float)w h:(float)h textX:(float)textX textY:(float)textY
             ownerDraw:(int)ownerDraw flags:(int)ownerDrawFlags align:(int)align special:(float)special
                 scale:(float)scale color:(const float *)color shader:(id)shader style:(int)textStyle {
}

- (void)getTeamColor:(float *)color {
}

- (void)feederSelection:(float)feederID index:(int)index {
}

- (BOOL)ownerDrawHandleKey:(int)ownerDraw flags:(int)flags special:(float *)special key:(int)key {
    return NO;
}

/*
BindingFromName
*/
- (NSString *)nameOfBinding:(NSString *)command {
    return [self.controls nameOfBinding:command];
}

/*
_UI_Refresh: draw cursor
*/
- (void)paintCursor {
    // if (Menu_Count() > 0 && (trap_Key_GetCatcher() & KEYCATCH_UI)): the UI's menus have the keys
    if (self.module != UDMenuModuleUI || self.menus.count == 0) return;
    [self setColor:NULL];
    [self drawHandlePicX:self.cursorX - 16 y:self.cursorY - 16 w:32 h:32 shader:[self shaderNamed:self.assets->cursorStr]];
}

/*
Menu_PaintAll
*/
- (void)paintAll {
    [self.capture run:self];
    for (UDMenu *menu in self.menus) {
        [menu paint:self force:NO];
    }
}

@end
