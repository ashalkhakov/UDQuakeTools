/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuDisplay.m — ui_main.c's and cg_main.c's menu loading (ioq3), and
 * ui_shared.c's Menu_New, Menu_Reset and Menus_FindByName.
 */

#import "UDMenuDisplay.h"
#import "UDMenuKeyBindings.h"
#import "UDMenuFontInfo.h"
#import "UDMenuJAFont.h"
#import "UDStringEdPackage.h"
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

- (void)listFont:(NSString *)name {
    if (name.length == 0) return;
    if (listedFonts == nil) listedFonts = [NSMutableArray array];
    for (NSString *listed in listedFonts) {
        if ([listed caseInsensitiveCompare:name] == NSOrderedSame) return;
    }
    [listedFonts addObject:[name copy]];
}

@end

@implementation UDMenuDisplay {
    id<idFileSystemReading> _fileSystem;
    NSMutableDictionary<NSString *, NSString *> *_cvars;            // by name, lower-cased
    NSMutableDictionary<NSString *, id> *_shaderHandles;            // by name: a handle, or NSNull for 0
    UDMenuFontInfo *_fonts[UDMenuFontCount];
    NSMutableDictionary<NSString *, UDMenuJAFont *> *_jaFonts;      // Jedi Academy's, by name, lower-cased
    UDStringEdPackage *_strings;                                    // read when first asked
    BOOL _assetsCached;
    id _whiteShader, _gradientBar, _scrollBar, _scrollBarArrowUp, _scrollBarArrowDown, _scrollBarArrowLeft,
       _scrollBarArrowRight, _scrollBarThumb, _sliderBar, _sliderThumb;
}

- (instancetype)initWithFileSystem:(id<idFileSystemReading>)fileSystem module:(UDMenuModule)module {
    return [self initWithFileSystem:fileSystem module:module dialect:[UDMenuDialect teamArena]];
}

- (instancetype)initWithFileSystem:(id<idFileSystemReading>)fileSystem module:(UDMenuModule)module
                           dialect:(UDMenuDialect *)dialect {
    self = [super init];
    if (self) {
        _fileSystem = fileSystem;
        _module = module;
        _dialect = dialect;
        _assets = [[UDMenuAssets alloc] init];
        _menus = [NSMutableArray array];
        _problems = [NSMutableArray array];
        _cvars = [NSMutableDictionary dictionary];
        _shaderHandles = [NSMutableDictionary dictionary];
        _jaFonts = [NSMutableDictionary dictionary];
        // cvarTable's (ui_main.c; cg_main.c's cg_smallFont, cg_bigFont are these)
        _cvars[@"ui_smallfont"] = @"0.25";
        _cvars[@"ui_bigfont"] = @"0.4";
        _keyBindings = [[UDMenuKeyBindings alloc] init];
        _controls = [[UDMenuControls alloc] init];
    }
    return self;
}

/// Whether its dialect is one of @a dialects.
- (BOOL)is:(UDMenuDialects)dialects {
    return [self.dialect isOneOf:dialects];
}

/// Com_Printf's: a line of the load's, as a problem of no file's.
- (void)print:(NSString *)message file:(NSString *)file isError:(BOOL)isError {
    [self.problems addObject:[[UDMenuProblem alloc] initWithFile:file line:0 message:message isError:isError]];
}

- (UDMenuSource *)sourceOfFile:(NSString *)path {
    UDMenuSource *src = [[UDMenuSource alloc] initWithFile:path fileSystem:_fileSystem dialect:self.dialect module:self.module];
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
    if (self.menus.count < self.dialect.maxMenus) {
        UDMenu *menu = [[UDMenu alloc] initWithAssets:self.assets dialect:self.dialect];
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

/// An assets' string (Jedi Academy single player's missing one a warning).
- (BOOL)parseAsset:(const char *)keyword string:(NSString *__strong *)value from:(UDMenuSource *)handle {
    if ([handle parseString:value]) return YES;
    if (handle.dialect.warnsInsteadOfErrors) [handle warning:@"%s: its value is missing", keyword];
    return NO;
}

/// An assets' font: its name and its point size, registered as @a font.
/// Jedi Academy multiplayer's size is read and not used; single player's
/// may be on the line or not, each font named goes on its font list, and
/// only the medium one is registered.
- (BOOL)parseAssetFont:(const char *)keyword as:(UDMenuFont)font from:(UDMenuSource *)handle {
    NSString *name;
    int pointSize = 0;
    UDMenuAssets *assets = self.assets;
    if ([self is:UDMenuJASP]) {
        if (![self parseAsset:keyword string:&name from:handle]) {
            return NO;
        }
        [handle skipNumberOnLine];
        [assets listFont:name];
        if (font == UDMenuFontMedium) {
            [assets registerFont:name pointSize:0 as:font];
        }
        return YES;
    }
    if (![handle parseString:&name] || ![handle parseInt:&pointSize]) {
        return NO;
    }
    [assets registerFont:name pointSize:[self is:UDMenuJAMP] ? 0 : pointSize as:font];
    return YES;
}

/// A brace: the token, or (read a word at a time) a word's first character.
static BOOL UDIsBrace(const idToken *token, char brace, BOOL words) {
    return token->text[0] == brace && (words || token->text[1] == 0);
}


/*
Asset_Parse (ui_main.c), CG_Asset_Parse (cg_main.c): the same keywords; the
UI's text font is registered for the menus' "font" not to register theirs.
What a game adds is its dialect's: RTCW's handwritingFont; Jedi Academy's
fonts (small2Font, single player's mediumFont for font) and sounds. A
keyword it doesn't know is passed over.
*/
- (BOOL)parseAssets:(UDMenuSource *)handle {
    idToken token;
    NSString *tempStr;
    UDMenuAssets *assets = self.assets;
    BOOL warns = handle.dialect.warnsInsteadOfErrors;
    BOOL words = [self is:UDMenuJASP];
    const char *fontKeyword = words ? "mediumFont" : "font";

    if (![handle readToken:&token])
        return NO;
    if (!UDIsBrace(&token, '{', words)) {
        return NO;
    }

    while ( 1 ) {

        if (![handle readToken:&token])
            return NO;

        if (UDIsBrace(&token, '}', words)) {
            return YES;
        }

        // font (single player's medium font, a missing one named font)
        if (strcasecmp(token.text, fontKeyword) == 0) {
            if (![self parseAssetFont:"font" as:UDMenuFontMedium from:handle]) {
                return NO;
            }
            if (self.module == UDMenuModuleUI) {
                assets->fontRegistered = YES;
            }
            continue;
        }

        if (strcasecmp(token.text, "smallFont") == 0) {
            if (![self parseAssetFont:token.text as:UDMenuFontSmall from:handle]) {
                return NO;
            }
            continue;
        }

        if ([self is:UDMenuJAMP] && strcasecmp(token.text, "small2Font") == 0) {
            if (![self parseAssetFont:token.text as:UDMenuFontSmall2 from:handle]) {
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "bigFont") == 0) {
            if (![self parseAssetFont:token.text as:UDMenuFontBig from:handle]) {
                return NO;
            }
            continue;
        }

        // handwriting
        if ([self is:UDMenuWolfSP] && strcasecmp(token.text, "handwritingFont") == 0) {
            if (![self parseAssetFont:token.text as:UDMenuFontHandwriting from:handle]) {
                return NO;
            }
            continue;
        }

        // gradientbar
        if (strcasecmp(token.text, "gradientbar") == 0) {
            if (![self parseAsset:token.text string:&tempStr from:handle]) {
                return NO;
            }
            assets->gradientBar = tempStr;      // trap_R_RegisterShaderNoMip(tempStr)
            continue;
        }

        // enterMenuSound
        if (strcasecmp(token.text, "menuEnterSound") == 0) {
            if (![self parseAsset:token.text string:&tempStr from:handle]) {
                return NO;
            }
            assets->menuEnterSound = tempStr;
            continue;
        }

        // exitMenuSound
        if (strcasecmp(token.text, "menuExitSound") == 0) {
            if (![self parseAsset:token.text string:&tempStr from:handle]) {
                return NO;
            }
            assets->menuExitSound = tempStr;
            continue;
        }

        // itemFocusSound
        if (strcasecmp(token.text, "itemFocusSound") == 0) {
            if (![self parseAsset:token.text string:&tempStr from:handle]) {
                return NO;
            }
            assets->itemFocusSound = tempStr;
            continue;
        }

        // menuBuzzSound
        if (strcasecmp(token.text, "menuBuzzSound") == 0) {
            if (![self parseAsset:token.text string:&tempStr from:handle]) {
                return NO;
            }
            assets->menuBuzzSound = tempStr;
            continue;
        }

        if (strcasecmp(token.text, "cursor") == 0) {
            if (![self parseAsset:token.text string:&tempStr from:handle]) {
                return NO;
            }
            assets->cursorStr = tempStr;
            continue;
        }

        if (strcasecmp(token.text, "fadeClamp") == 0) {
            if (![handle parseFloat:&assets->fadeClamp]) {
                if (warns) [handle warning:@"%s: its value is missing", token.text];
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "fadeCycle") == 0) {
            if (![handle parseInt:&assets->fadeCycle]) {
                if (warns) [handle warning:@"%s: its value is missing", token.text];
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "fadeAmount") == 0) {
            if (![handle parseFloat:&assets->fadeAmount]) {
                if (warns) [handle warning:@"%s: its value is missing", token.text];
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "shadowX") == 0) {
            if (![handle parseFloat:&assets->shadowX]) {
                if (warns) [handle warning:@"%s: its value is missing", token.text];
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "shadowY") == 0) {
            if (![handle parseFloat:&assets->shadowY]) {
                if (warns) [handle warning:@"%s: its value is missing", token.text];
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "shadowColor") == 0) {
            if (![handle parseColor:assets->shadowColor]) {
                if (warns) [handle warning:@"%s: its value is missing", token.text];
                return NO;
            }
            assets->shadowFadeClamp = assets->shadowColor[3];
            continue;
        }

        // Jedi Academy's UI sounds, and precacheSound: the UI's alone
        if ([self is:UDMenuJA] && self.module == UDMenuModuleUI) {
            NSString *keyword = @(token.text);
            if ([self is:UDMenuJAMP] && [self isUISound:keyword]) {
                // the next token, where there is one
                idToken value;
                if ([handle readToken:&value]) {
                    [self keepSound:@(value.text) as:keyword];
                }
                continue;
            }
            if ([self is:UDMenuJASP] && [self isUISound:keyword]) {
                if (![self parseAsset:token.text string:&tempStr from:handle]) {
                    return NO;
                }
                [self keepSound:tempStr as:keyword];
                continue;
            }
            if (strcasecmp(token.text, "precacheSound") == 0) {
                // read, not run
                if (![handle parseScript:&tempStr]) {
                    return NO;
                }
                continue;
            }
        }
        // any other word: passed over

    }
    return NO;
}

/*
UI_ParseMenu (ui_main.c), CG_ParseMenu (cg_main.c): the same, but for the
cgame's test HUD menu where a file is not there (parseMenuFile). Jedi
Academy single player's UI passes { over and warns of a word it does not
expect; its cgame reads the menudefs alone.
*/
- (NSArray<UDMenu *> *)parseMenu:(UDMenuSource *)handle {
    NSMutableArray<UDMenu *> *added = [NSMutableArray array];
    idToken token;
    BOOL words = [self is:UDMenuJASP];

    while ( 1 ) {
        if (![handle readToken:&token]) {
            break;
        }

        if (words && self.module == UDMenuModuleCGame) {
            if (strcasecmp(token.text, "menudef") == 0) {
                UDMenu *menu = [self newMenu:handle];
                if (menu) [added addObject:menu];
            }
            continue;
        }

        if (words && token.text[0] == '{') {
            continue;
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
            continue;
        }

        if (words) {
            [handle warning:@"%s: not expected here (assetGlobalDef or menudef)", token.text];
        }
    }
    return added;
}

- (NSArray<UDMenu *> *)parseMenuFile:(NSString *)menuFile {
    UDMenuSource *handle;
    handle = [self sourceOfFile:menuFile];
    if (!handle) {
        if (self.module == UDMenuModuleCGame) {
            // CG_ParseMenu: the test HUD menu instead
            NSString *testHUD = self.dialect.testHUDMenu;
            if ([self is:UDMenuJASP]) {
                [self print:[NSString stringWithFormat:@"%@: no such HUD menu file; reading %@ instead", menuFile, testHUD]
                       file:menuFile isError:NO];
            }
            handle = [self sourceOfFile:testHUD];
            if (!handle && [self is:UDMenuJASP]) {
                [self print:[NSString stringWithFormat:@"%@: no such HUD menu file either", testHUD] file:testHUD isError:NO];
            }
        } else if ([self is:UDMenuJASP]) {
            [self print:[NSString stringWithFormat:@"%@: no such menu file", menuFile] file:menuFile isError:NO];
        }
    }
    if (!handle) {
        return @[];
    }
    return [self parseMenu:handle];
}

- (NSArray<UDMenu *> *)parseMenuText:(NSData *)text name:(NSString *)menuFile {
    UDMenuSource *handle = [[UDMenuSource alloc] initWithText:text name:menuFile fileSystem:_fileSystem
                                                      dialect:self.dialect module:self.module];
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
Load_Menu (ui_main.c): the menu files a loadmenu names, between braces.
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
UI_LoadMenus (ui_main.c): the dialect's default list where the one asked for
is not there (Jedi Academy multiplayer's global defines are its sources').
*/
- (void)loadUIMenus:(NSString *)menuFile reset:(BOOL)reset {
    idToken token;
    UDMenuSource *handle;
    NSString *defaultList = self.dialect.defaultMenuList;
    BOOL words = [self is:UDMenuJASP];

    handle = [self sourceOfFile:menuFile];
    if (!handle) {
        [self print:[NSString stringWithFormat:@"menu file not found: %@, using default", menuFile] file:menuFile isError:NO];
        handle = [self sourceOfFile:defaultList];
        if (!handle) {
            [self print:[NSString stringWithFormat:@"default menu file not found: %@, unable to continue!", defaultList]
                   file:defaultList isError:YES];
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

        if (words && token.text[0] == '{') {
            continue;
        }

        if (strcasecmp(token.text, "loadmenu") == 0) {
            if ([self loadMenu:handle]) {
                continue;
            } else {
                break;
            }
        }

        if (words) {
            [self print:[NSString stringWithFormat:@"%s: not expected in the menu list %@ (loadmenu)", token.text, handle.fileName]
                   file:handle.fileName isError:NO];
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
CG_LoadMenus (cg_main.c): the HUD list's menu files. Jedi Academy's says
in its own words that the list is not there, and keeps the menus read.
*/
/// Whether @a name is a number (Jedi Academy's way of asking for the
/// default HUD).
static BOOL UDIsNumberName(NSString *name) {
    if (name.length == 0) return NO;
    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    return [name rangeOfCharacterFromSet:digits.invertedSet].location == NSNotFound;
}

- (void)loadCGameMenus:(NSString *)menuFile {
    void *buffer = NULL;
    NSString *defaultList = self.dialect.defaultHUDList;
    BOOL ja = [self is:UDMenuJA];

    int len = [_fileSystem readFile:menuFile buffer:&buffer timestamp:NULL error:NULL];
    if (len < 0 || buffer == NULL) {
        if (!ja) {
            [self print:[NSString stringWithFormat:@"menu file not found: %@, using default", menuFile] file:menuFile isError:NO];
        } else if (UDIsNumberName(menuFile)) {
            [self print:@"the HUD list is given as a number: reading the default one" file:menuFile isError:NO];
        } else {
            [self print:[NSString stringWithFormat:@"%@: no such HUD list; reading the default one", menuFile] file:menuFile isError:NO];
        }
        buffer = NULL;
        len = [_fileSystem readFile:defaultList buffer:&buffer timestamp:NULL error:NULL];
        if (len < 0 || buffer == NULL) {
            if (ja) {
                [self print:[NSString stringWithFormat:@"%@: no such HUD list; no HUD menus read", defaultList]
                       file:defaultList isError:YES];
            } else {
                [self print:[NSString stringWithFormat:@"default menu file not found: %@, unable to continue!", defaultList]
                       file:defaultList isError:YES];
            }
            return;
        }
    }

    int maxMenuDefFile = self.dialect.maxMenuDefFile;
    if ( len >= maxMenuDefFile ) {
        [_fileSystem freeFile:buffer error:NULL];
        [self print:[NSString stringWithFormat:@"menu file too large: %@ is %i, max allowed is %i", menuFile, len, maxMenuDefFile]
               file:menuFile isError:YES];
        return;
    }

    // COM_Compress( buf ) drops the comments, which the lexer skips
    idLexer *p = [[idLexer alloc] initWithBuffer:buffer length:len name:menuFile flags:SHADER_LEXER_FLAGS
                                       fileSystem:_fileSystem error:NULL];

    // Menu_Reset (not Jedi Academy's)
    if (!ja) {
        [self reset];
    }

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
    [_jaFonts removeAllObjects];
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
    if (font < 0 || font >= UDMenuFontCount) font = UDMenuFontText;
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

/// The font of RTCW's @a font (UI_FONT_*: 0 picks by @a scale) or of Team
/// Arena's text at @a scale: Text_Paint's choice. Team Arena's UI and RTCW
/// multiplayer's take the big font from ui_bigFont, the cgame's and RTCW
/// single player's above it; RTCW multiplayer's activeFont is always 0.
- (UDMenuFontInfo *)fontOf:(int)font scale:(float)scale {
    if ([self is:UDMenuWolfSP]) {
        switch (font) {
            case UI_FONT_DEFAULT:
                if (scale <= [self cvarValue:@"ui_smallFont"]) return [self font:UDMenuFontSmall];
                if (scale > [self cvarValue:@"ui_bigFont"]) return [self font:UDMenuFontBig];
                return [self font:UDMenuFontText];
            case UI_FONT_BIG: return [self font:UDMenuFontBig];
            case UI_FONT_SMALL: return [self font:UDMenuFontSmall];
            case UI_FONT_HANDWRITING: return [self font:UDMenuFontHandwriting];
            default: return [self font:UDMenuFontText];
        }
    }
    if (scale <= [self cvarValue:@"ui_smallFont"]) {
        return [self font:UDMenuFontSmall];
    } else if (self.module == UDMenuModuleCGame ? scale > [self cvarValue:@"ui_bigFont"] : scale >= [self cvarValue:@"ui_bigFont"]) {
        return [self font:UDMenuFontBig];
    }
    return [self font:UDMenuFontText];
}

#pragma mark - Jedi Academy's text

/// The font of @a name: the renderer's, else the file read here (no
/// shader), else one of no glyphs; each once.
- (UDMenuJAFont *)jaFontNamed:(nullable NSString *)name {
    NSString *key = name.lowercaseString ?: @"";
    UDMenuJAFont *font = _jaFonts[key];
    if (font) return font;
    if (name.length && [self.renderer respondsToSelector:@selector(registerJAFont:)]) {
        font = [self.renderer registerJAFont:name];
    } else if (name.length && _fileSystem) {
        void *buffer = NULL;
        int len = [_fileSystem readFile:[UDMenuJAFont fileNameOf:name] buffer:&buffer timestamp:NULL error:NULL];
        NSData *data = nil;
        if (len > 0 && buffer) {
            data = [NSData dataWithBytes:buffer length:(NSUInteger)len];
            [_fileSystem freeFile:buffer error:NULL];
        }
        font = [[UDMenuJAFont alloc] initWithData:data name:name];
    }
    font = font ?: [[UDMenuJAFont alloc] initWithData:nil name:name ?: @""];
    _jaFonts[key] = font;
    return font;
}

/// The font of an item's font number: multiplayer's 1 small, 2 medium,
/// 3 big, 4 the second small; single player's n the n-th listed. Any other
/// the medium.
- (UDMenuJAFont *)jaFont:(int)menuFont {
    UDMenuAssets *assets = self.assets;
    NSString *name = assets->fontName[UDMenuFontMedium];
    if ([self is:UDMenuJASP]) {
        NSArray<NSString *> *listed = assets->listedFonts;
        if (menuFont >= 1 && menuFont <= (int)listed.count) {
            name = listed[menuFont - 1];
        }
    } else {
        switch (menuFont) {
            case 1: name = assets->fontName[UDMenuFontSmall]; break;
            case 3: name = assets->fontName[UDMenuFontBig]; break;
            case 4: name = assets->fontName[UDMenuFontSmall2]; break;
            default: break;
        }
    }
    return [self jaFontNamed:name];
}

/// An item's text style as the font draws it: blink and drop shadow bits.
- (unsigned)jaStyleOf:(int)style {
    switch (style) {
        case ITEM_TEXTSTYLE_BLINK: return [self is:UDMenuJAMP] ? UD_JA_STYLE_BLINK : 0;
        case ITEM_TEXTSTYLE_PULSE: return UD_JA_STYLE_BLINK;
        case ITEM_TEXTSTYLE_SHADOWED:
        case ITEM_TEXTSTYLE_OUTLINED:
        case ITEM_TEXTSTYLE_OUTLINESHADOWED:
        case ITEM_TEXTSTYLE_SHADOWEDMORE: return UD_JA_STYLE_DROPSHADOW;
        default: return 0;
    }
}

/// @a text's glyphs from the pen at @a x @a y (the text's top), at most
/// @a limit pixels (0: no limit); its colour codes followed where @a codes.
- (void)jaPaint:(const unsigned char *)text x:(float)x y:(float)y font:(UDMenuJAFont *)font scale:(float)scale
          color:(const float *)color limit:(int)limit codes:(BOOL)codes {
    float newColor[4];
    [self.renderer setColor:color];
    float penX = x;
    float penY = y + (font.height - font.descender / 2) * scale;
    float right = x + limit;
    for (const unsigned char *s = text; *s; s++) {
        if (*s == '\n') {
            penX = x;
            penY += font.pointSize * scale;
            continue;
        }
        if (*s == '\r') {
            continue;
        }
        if (*s == '^' && s[1] >= '0' && s[1] <= '9') {
            if (codes) {
                memcpy(newColor, g_color_table[ColorIndex(s[1])], sizeof(newColor));
                newColor[3] = color[3];
                [self.renderer setColor:newColor];
            }
            s++;
            continue;
        }
        if (*s == ' ') {
            penX += [font advanceOf:' '] * scale;
            if (limit > 0 && penX > right) break;
            continue;
        }
        unsigned char c = [font glyphOf:*s]->width ? *s : '.';
        const UDMenuJAGlyph *glyph = [font glyphOf:c];
        float advance = [font advanceOf:c] * scale;
        if (limit > 0 && penX + advance > right) {
            break;
        }
        [self.renderer drawStretchPicX:penX + glyph->xOffset * scale y:penY - glyph->baseline * scale
                                     w:glyph->width * scale h:glyph->height * scale
                                    s1:glyph->s1 t1:glyph->t1 s2:glyph->s2 t2:glyph->t2 shader:font.shader];
        penX += advance;
    }
    [self.renderer setColor:NULL];
}

/// Jedi Academy's text drawn from its top, in its style's blink and shadow.
- (void)jaDrawText:(const char *)text x:(float)x y:(float)y font:(UDMenuJAFont *)font scale:(float)scale
             color:(const float *)color limit:(int)limit style:(unsigned)style {
    if (text == NULL) return;
    if ((style & UD_JA_STYLE_BLINK) && ((self.realTime / 128) & 1)) {
        return;
    }
    x = (int)x;
    y = (int)y;
    if (style & UD_JA_STYLE_DROPSHADOW) {
        int offset = (int)lroundf(font.pointSize * scale * 0.075f);
        float shadow[4] = { 0.15f, 0.15f, 0.15f, color[3] };
        [self jaPaint:(const unsigned char *)text x:x + offset y:y + offset font:font scale:scale color:shadow limit:limit codes:NO];
    }
    [self jaPaint:(const unsigned char *)text x:x y:y font:font scale:scale color:color limit:limit codes:YES];
}

#pragma mark - Text

/*
Text_Width
*/
- (int)textWidth:(NSString *)aText font:(int)fontIndex scale:(float)scale limit:(int)limit {
    int count, len;
    float out;
    const UDMenuGlyphInfo *glyph;
    float useScale;
    NSData *bytes = aText ? UDMenuTextBytes(aText) : nil;
    const char *text = bytes.bytes;
    const char *s = text;
    if ([self is:UDMenuJA]) {
        return [[self jaFont:fontIndex] widthOf:text scale:scale];
    }
    UDMenuFontInfo *font = [self fontOf:fontIndex scale:scale];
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
- (int)textHeight:(NSString *)aText font:(int)fontIndex scale:(float)scale limit:(int)limit {
    int len, count;
    float max;
    const UDMenuGlyphInfo *glyph;
    float useScale;
    if ([self is:UDMenuJA]) {
        return [[self jaFont:fontIndex] heightAtScale:scale];
    }
    NSData *bytes = aText ? UDMenuTextBytes(aText) : nil;
    const char *text = bytes.bytes;
    const char *s = text;
    // RTCW multiplayer's Text_Height picks by the scale alone
    UDMenuFontInfo *font = [self fontOf:[self is:UDMenuWolfSP] ? fontIndex : UI_FONT_DEFAULT scale:scale];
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
- (void)drawTextX:(float)x y:(float)y font:(int)fontIndex scale:(float)scale color:(const float *)color text:(NSString *)aText
           adjust:(float)adjust limit:(int)limit style:(int)style {
    int len, count;
    float newColor[4];
    float colorBlack[4] = { 0, 0, 0, 1 };
    const UDMenuGlyphInfo *glyph;
    float useScale;
    if ([self is:UDMenuJA]) {
        if (aText) {
            [self jaDrawText:UDMenuTextBytes(aText).bytes x:x y:y font:[self jaFont:fontIndex] scale:scale
                       color:color limit:limit style:[self jaStyleOf:style]];
        }
        return;
    }
    UDMenuFontInfo *font = [self fontOf:fontIndex scale:scale];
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
            int index = (unsigned char)*s & 255;
            // RTCW multiplayer's: don't draw tabs and newlines
            if ([self is:UDMenuWolfMP] && index < 20) {
                s++;
                count++;
                continue;
            }
            glyph = [font glyphAt:index];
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
                               scale:useScale glyph:glyph shader:[font shaderOfGlyph:index]];
                    [self.renderer setColor:newColor];
                    colorBlack[3] = 1.0;
                }
                [self paintCharX:x y:y - yadj width:glyph->imageWidth height:glyph->imageHeight
                           scale:useScale glyph:glyph shader:[font shaderOfGlyph:index]];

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
- (void)drawTextWithCursorX:(float)x y:(float)y font:(int)fontIndex scale:(float)scale color:(const float *)color text:(NSString *)aText
                  cursorPos:(int)cursorPos cursor:(char)cursor limit:(int)limit style:(int)style {
    if ([self is:UDMenuJA]) {
        // the text, then the cursor after its first cursorPos bytes, blinking
        if (aText == nil) return;
        UDMenuJAFont *font = [self jaFont:fontIndex];
        unsigned jaStyle = [self jaStyleOf:style];
        NSData *bytes = UDMenuTextBytes(aText);
        [self jaDrawText:bytes.bytes x:x y:y font:font scale:scale color:color limit:limit style:jaStyle];
        int count = MIN(MIN(cursorPos, 1023), (int)strlen(bytes.bytes));
        char before[1024];
        memcpy(before, bytes.bytes, (size_t)MAX(count, 0));
        before[MAX(count, 0)] = 0;
        int offset = [font widthOf:before scale:scale];
        if (limit > 0 && offset > limit) offset = limit;
        char cursorText[2] = { cursor, 0 };
        [self jaDrawText:cursorText x:x + offset y:y font:font scale:scale color:color limit:0
                   style:jaStyle | UD_JA_STYLE_BLINK];
        return;
    }
    if (self.module == UDMenuModuleCGame) {
        // CG_Text_PaintWithCursor
        [self drawTextX:x y:y font:fontIndex scale:scale color:color text:aText adjust:0 limit:limit style:style];
        return;
    }
    int len, count;
    float newColor[4];
    float colorBlack[4] = { 0, 0, 0, 1 };
    const UDMenuGlyphInfo *glyph, *glyph2;
    float yadj;
    float useScale;
    UDMenuFontInfo *font = [self fontOf:fontIndex scale:scale];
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

#pragma mark - Jedi Academy's strings

- (NSString *)stringEdString:(NSString *)reference {
    if (_strings == nil) {
        _strings = [[UDStringEdPackage alloc] initWithFileSystem:_fileSystem language:@"english"];
        for (NSString *problem in _strings.problems) {
            [self print:problem file:@"" isError:YES];
        }
    }
    return [_strings stringOf:reference];
}

- (NSString *)resolvedText:(NSString *)text {
    if (text.length > 0 && [text characterAtIndex:0] == '@' && [self is:UDMenuJA]) {
        return [self stringEdString:[text substringFromIndex:1]];
    }
    return text;
}

/// The UI sounds of the dialect's assets.
- (BOOL)isUISound:(NSString *)keyword {
    static NSArray<NSString *> *mp, *sp;
    if (mp == nil) {
        NSArray<NSString *> *sabers = @[@"datapadmoveSaberSound1", @"datapadmoveSaberSound2", @"datapadmoveSaberSound3",
                                        @"datapadmoveSaberSound4", @"datapadmoveSaberSound5", @"datapadmoveSaberSound6"];
        mp = [@[@"moveRollSound", @"moveJumpSound"] arrayByAddingObjectsFromArray:sabers];
        sp = [@[@"forceChosenSound", @"forceUnchosenSound", @"datapadmoveRollSound", @"datapadmoveJumpSound"]
              arrayByAddingObjectsFromArray:sabers];
    }
    for (NSString *sound in [self is:UDMenuJASP] ? sp : mp) {
        if ([sound caseInsensitiveCompare:keyword] == NSOrderedSame) return YES;
    }
    return NO;
}

- (void)keepSound:(NSString *)sound as:(NSString *)keyword {
    UDMenuAssets *assets = self.assets;
    if (assets->sounds == nil) assets->sounds = [NSMutableDictionary dictionary];
    assets->sounds[keyword] = sound;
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
