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

- (void)uiRegisterFont:(NSString *)name {
    if (!registeredFonts) registeredFonts = [NSMutableArray array];
    for (NSString *known in registeredFonts) {
        if ([known isEqualToString:name]) return;
    }
    [registeredFonts addObject:[name copy]];
}
@end

@implementation UDMenuDisplay {
    id<idFileSystemReading> _fileSystem;
    NSMutableDictionary<NSString *, NSString *> *_cvars;            // by name, lower-cased
    NSMutableDictionary<NSString *, id> *_shaderHandles;            // by name: a handle, or NSNull for 0
    UDMenuFontInfo *_fonts[UDMenuFontCount];
    NSMutableDictionary<NSString *, UDMenuJAFont *> *_jaFonts;     // Jedi Academy's, by name
    UDStringEdPackage *_stringEd;                                   // Jedi Academy's strings, read when first asked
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

/// An asset's string: PC_String_Parse's; Jedi Academy single player's
/// PC_ParseString's, which says which keyword's it lacks.
- (BOOL)parseAsset:(const char *)keyword string:(NSString *__strong *)out from:(UDMenuSource *)handle {
    if ([handle parseString:out]) {
        return YES;
    }
    if ([self is:UDMenuJASP]) [handle warning:@"Bad 1st parameter for keyword '%s'", keyword];
    return NO;
}

/// A font, its name and point size; Jedi Academy's registered by name alone
/// (RE_RegisterFont), single player's point size not needed.
- (BOOL)parseAssetFont:(const char *)keyword as:(UDMenuFont)font from:(UDMenuSource *)handle {
    NSString *tempStr;
    int pointSize = 0;
    if ([self is:UDMenuJASP]) {
        // mediumFont's message calls it 'font'
        if (![self parseAsset:(font == UDMenuFontMedium ? "font" : keyword) string:&tempStr from:handle]) {
            return NO;
        }
        [handle parseInt:&pointSize];       // "not used anymore"
        pointSize = 0;
    } else if (![handle parseString:&tempStr] || ![handle parseInt:&pointSize]) {
        return NO;
    }
    if ([self is:UDMenuJASP]) {
        // UI_RegisterFont( tempStr ): only mediumFont's is kept, as qhMediumFont
        [self.assets uiRegisterFont:tempStr];
        if (font == UDMenuFontMedium) [self.assets registerFont:tempStr pointSize:0 as:font];
        return YES;
    }
    if ([self is:UDMenuJA]) pointSize = 0;
    [self.assets registerFont:tempStr pointSize:pointSize as:font];
    return YES;
}

/// A sound of the assets' (trap_S_RegisterSound): its name, by keyword.
- (void)setAssetSound:(NSString *)name keyword:(const char *)keyword {
    UDMenuAssets *assets = self.assets;
    if (!assets->sounds) assets->sounds = [NSMutableDictionary dictionary];
    assets->sounds[@(keyword)] = name;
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
    BOOL ui = self.module == UDMenuModuleUI;

    if (![handle readToken:&token])
        return NO;
    if ([self is:UDMenuJASP] ? token.text[0] != '{' : strcasecmp(token.text, "{") != 0) {
        return NO;
    }

    while ( 1 ) {

        if (![handle readToken:&token])
            return NO;

        if ([self is:UDMenuJASP] ? token.text[0] == '}' : strcasecmp(token.text, "}") == 0) {
            return YES;
        }

        // font (Jedi Academy single player's mediumFont)
        if (strcasecmp(token.text, [self is:UDMenuJASP] ? "mediumFont" : "font") == 0) {
            if (![self parseAssetFont:token.text as:UDMenuFontText from:handle]) {
                return NO;
            }
            if (ui) {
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
                if ([self is:UDMenuJASP]) [handle warning:@"Bad 1st parameter for keyword '%s'", token.text];
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "fadeCycle") == 0) {
            if (![handle parseInt:&assets->fadeCycle]) {
                if ([self is:UDMenuJASP]) [handle warning:@"Bad 1st parameter for keyword '%s'", token.text];
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "fadeAmount") == 0) {
            if (![handle parseFloat:&assets->fadeAmount]) {
                if ([self is:UDMenuJASP]) [handle warning:@"Bad 1st parameter for keyword '%s'", token.text];
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "shadowX") == 0) {
            if (![handle parseFloat:&assets->shadowX]) {
                if ([self is:UDMenuJASP]) [handle warning:@"Bad 1st parameter for keyword '%s'", token.text];
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "shadowY") == 0) {
            if (![handle parseFloat:&assets->shadowY]) {
                if ([self is:UDMenuJASP]) [handle warning:@"Bad 1st parameter for keyword '%s'", token.text];
                return NO;
            }
            continue;
        }

        if (strcasecmp(token.text, "shadowColor") == 0) {
            if (![handle parseColor:assets->shadowColor]) {
                if ([self is:UDMenuJASP]) [handle warning:@"Bad 1st parameter for keyword '%s'", token.text];
                return NO;
            }
            assets->shadowFadeClamp = assets->shadowColor[3];
            continue;
        }

        if (ui && [self is:UDMenuJA]) {
            // the UI's sounds: multiplayer's a token, read or not; single
            // player's a string, which it must have
            static const char *const multiplayer[] = {
                "moveRollSound", "moveJumpSound", "datapadmoveSaberSound1", "datapadmoveSaberSound2",
                "datapadmoveSaberSound3", "datapadmoveSaberSound4", "datapadmoveSaberSound5",
                "datapadmoveSaberSound6", NULL
            };
            static const char *const singlePlayer[] = {
                "forceChosenSound", "forceUnchosenSound", "datapadmoveRollSound", "datapadmoveJumpSound",
                "datapadmoveSaberSound1", "datapadmoveSaberSound2", "datapadmoveSaberSound3",
                "datapadmoveSaberSound4", "datapadmoveSaberSound5", "datapadmoveSaberSound6", NULL
            };
            const char *const *sounds = [self is:UDMenuJAMP] ? multiplayer : singlePlayer;
            BOOL found = NO;
            for (int i = 0; sounds[i]; i++) {
                if (strcasecmp(token.text, sounds[i]) != 0) continue;
                found = YES;
                if ([self is:UDMenuJAMP]) {
                    idToken sound;
                    if ([handle readToken:&sound]) {
                        [self setAssetSound:@(sound.text) keyword:sounds[i]];
                    }
                } else {
                    // datapadmoveJumpSound's message names datapadmoveRoll
                    const char *named = strcmp(sounds[i], "datapadmoveJumpSound") == 0 ? "datapadmoveRoll" : sounds[i];
                    if (![self parseAsset:named string:&tempStr from:handle]) {
                        return NO;
                    }
                    [self setAssetSound:tempStr keyword:sounds[i]];
                }
                break;
            }
            if (found) {
                continue;
            }

            // precaching various sound files used in the menus
            if (strcasecmp(token.text, "precacheSound") == 0) {
                NSString *script;
                [handle parseScript:&script];      // registered as the menus play them
                continue;
            }
        }

    }
    return NO;
}

/*
UI_ParseMenu (ui_main.c), CG_ParseMenu (cg_main.c): the same, but for the
cgame's fallback when the file is not there. Jedi Academy single player's
reads words, skips braces, and warns of what it doesn't know (its cgame
reads no assetGlobalDef, nor stops at a brace).
*/
- (NSArray<UDMenu *> *)parseMenu:(UDMenuSource *)handle {
    NSMutableArray<UDMenu *> *added = [NSMutableArray array];
    idToken token;
    BOOL singlePlayerJA = [self is:UDMenuJASP];
    BOOL ui = self.module == UDMenuModuleUI;

    while ( 1 ) {
        if (![handle readToken:&token]) {
            break;
        }

        if (singlePlayerJA && !ui) {
            if (strcasecmp(token.text, "menudef") == 0) {
                // start a new menu
                UDMenu *menu = [self newMenu:handle];
                if (menu) [added addObject:menu];
            }
            continue;
        }

        if (singlePlayerJA && token.text[0] == '{') {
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

        if (singlePlayerJA) {
            [handle warning:@"Invalid keyword '%s'", token.text];
        }
    }
    return added;
}

- (NSArray<UDMenu *> *)parseMenuFile:(NSString *)menuFile {
    UDMenuSource *handle;
    BOOL singlePlayerJA = [self is:UDMenuJASP];
    if (self.module == UDMenuModuleUI) {
        handle = [self sourceOfFile:menuFile];
        if (!handle && singlePlayerJA) {
            [self print:[NSString stringWithFormat:@"UI_ParseMenu: Unable to load menu %@", menuFile] file:menuFile isError:NO];
        }
    } else {
        handle = [self sourceOfFile:menuFile];
        if (!handle) {
            NSString *testHUD = self.dialect.testHUDMenu;
            if (singlePlayerJA) {
                [self print:[NSString stringWithFormat:@"Unable to load hud menu file:%@. Using default %@.", menuFile, testHUD]
                       file:menuFile isError:NO];
            }
            handle = [self sourceOfFile:testHUD];
            if (!handle && singlePlayerJA) {
                [self print:[NSString stringWithFormat:@"Unable to load default %@.", testHUD] file:testHUD isError:NO];
            }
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
Load_Menu (ui_main.c). Jedi Academy single player's never stops at the end
of the list (it parses "" over and over); this one does.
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
    BOOL singlePlayerJA = [self is:UDMenuJASP];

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

        if (singlePlayerJA && token.text[0] == '{') {
            continue;
        }

        if (strcasecmp(token.text, "loadmenu") == 0) {
            if ([self loadMenu:handle]) {
                continue;
            } else {
                break;
            }
        }

        if (singlePlayerJA) {
            [self print:[NSString stringWithFormat:@"Unknown keyword '%s' in menus file %@", token.text, menuFile]
                   file:menuFile isError:NO];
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
CG_LoadMenus (cg_main.c): Jedi Academy's says it is the HUD's, and keeps the
menus loaded before.
*/
- (void)loadCGameMenus:(NSString *)menuFile {
    void *buffer = NULL;
    NSString *defaultList = self.dialect.defaultHUDList;
    BOOL ja = [self is:UDMenuJA];
    int len = [_fileSystem readFile:menuFile buffer:&buffer timestamp:NULL error:NULL];
    if (len < 0 || !buffer) {
        NSString *message;
        if (!ja) {
            message = [NSString stringWithFormat:@"menu file not found: %@, using default", menuFile];
        } else if (menuFile.length && [[NSScanner scannerWithString:menuFile] scanInt:NULL]) {  // cg_hudFiles 1
            message = @"hud menu file skipped, using default";
        } else {
            message = [NSString stringWithFormat:@"hud menu file not found: %@, using default", menuFile];
        }
        [self print:message file:menuFile isError:NO];
        menuFile = defaultList;
        len = [_fileSystem readFile:menuFile buffer:&buffer timestamp:NULL error:NULL];
        if (len < 0 || !buffer) {
            NSString *error = [self is:UDMenuJAMP]
                ? [NSString stringWithFormat:@"default hud menu file not found: %@, unable to continue!", defaultList]
                : [NSString stringWithFormat:@"default menu file not found: %@, unable to continue!",
                   [self is:UDMenuJASP] ? @"ui/hud.txt" : defaultList];
            [self print:error file:menuFile isError:YES];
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
    for (int i = 0; i < UDMenuFontCount; i++) _fonts[i] = nil;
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

#pragma mark - Jedi Academy's fonts

/// RE_RegisterFont( name ): registered once.
- (nullable UDMenuJAFont *)jaFontNamed:(nullable NSString *)name {
    if (name == nil) return nil;
    UDMenuJAFont *font = _jaFonts[name];
    if (font == nil && [self.renderer respondsToSelector:@selector(registerJAFont:)]) {
        font = [self.renderer registerJAFont:name];
        if (font) _jaFonts[name] = font;
    }
    return font;
}

- (nullable UDMenuJAFont *)jaFontOf:(int)iMenuFont {
    UDMenuAssets *assets = self.assets;
    if ([self is:UDMenuJASP]) {
        // UI_MenuFontToReal (ItemParse_font's): the font registered n-th, else
        // the medium one; Text_Paint's 0 the medium one too
        NSArray<NSString *> *registered = assets->registeredFonts;
        if (iMenuFont >= 1 && iMenuFont <= (int)registered.count) {
            return [self jaFontNamed:registered[(NSUInteger)iMenuFont - 1]];
        }
        return [self jaFontNamed:assets->fontName[UDMenuFontMedium]];
    }
    // MenuFontToHandle
    switch (iMenuFont) {
        case 1: return [self jaFontNamed:assets->fontName[UDMenuFontSmall]];
        case 2: return [self jaFontNamed:assets->fontName[UDMenuFontMedium]];
        case 3: return [self jaFontNamed:assets->fontName[UDMenuFontBig]];
        case 4: return [self jaFontNamed:assets->fontName[UDMenuFontSmall2]];
    }
    return [self jaFontNamed:assets->fontName[UDMenuFontMedium]];
}

/*
RE_Font_DrawString (Jedi Academy's): a line of @a psText from its top at
ox, oy; iMaxPixelWidth -1 for all of it. STYLE_BLINK hides it every other
128 ms, STYLE_DROPSHADOW draws it dark grey first, offset.
*/
- (void)jaDrawStringX:(int)ox y:(int)oy text:(const char *)psText color:(nullable const float *)rgba font:(UDMenuJAFont *)curfont
               styles:(int)styles maxPixelWidth:(int)iMaxPixelWidth scale:(float)fScale inShadow:(BOOL)gbInShadow {
    float fox, foy, fx, fy;
    int colour, offset;
    const UDMenuJAGlyph *pLetter;

    if (styles & UD_JA_STYLE_BLINK) {
        if ((self.realTime >> 7) & 1) {
            return;
        }
    }
    if (curfont == nil || psText == NULL) {
        return;
    }

    // Draw a dropshadow if required
    if (styles & UD_JA_STYLE_DROPSHADOW) {
        offset = (int)floorf(curfont.pointSize * fScale * 0.075f + 0.5f);
        const float v4DKGREY2[4] = { 0.15f, 0.15f, 0.15f, rgba ? rgba[3] : 1.0f };
        [self jaDrawStringX:ox + offset y:oy + offset text:psText color:v4DKGREY2 font:curfont styles:0
              maxPixelWidth:iMaxPixelWidth scale:fScale inShadow:YES];
    }

    [self.renderer setColor:rgba];

    // Now we take off the training wheels and become a big font renderer
    // It's all floats from here on out
    fox = ox;
    foy = oy;
    fx = fox;
    foy += (curfont.height - (curfont.descender >> 1)) * fScale;

    BOOL bNextTextWouldOverflow = NO;
    while (*psText && !bNextTextWouldOverflow) {
        unsigned int uiLetter = (unsigned char)*psText++;

        switch (uiLetter) {
        case 10:                        // linefeed
            fx = fox;
            foy += curfont.pointSize * fScale;
            break;
        case 13:                        // Return
            break;
        case 32:                        // Space
            pLetter = [curfont glyphOf:' '];
            fx += pLetter->horizAdvance * fScale;
            bNextTextWouldOverflow = (iMaxPixelWidth != -1 && ((fx - fox) > (float)iMaxPixelWidth)) ? YES : NO;    // yeuch
            break;
        case '^':
            if (*psText >= '0' && *psText <= '9') {
                colour = ColorIndex(*psText++);
                if (!gbInShadow) {
                    float color[4];
                    memcpy(color, g_color_table[colour], sizeof(color));
                    color[3] = rgba ? rgba[3] : 1.0f;
                    [self.renderer setColor:color];
                }
                break;
            }
            // purposely falls through
        default: {
            pLetter = [curfont glyphOf:uiLetter];
            if (!pLetter->width) {
                pLetter = [curfont glyphOf:'.'];
            }
            float fThisScale = fScale;
            float fAdvancePixels = pLetter->horizAdvance * fThisScale;
            bNextTextWouldOverflow = (iMaxPixelWidth != -1 && (((fx + fAdvancePixels) - fox) > (float)iMaxPixelWidth)) ? YES : NO;   // yeuch
            if (!bNextTextWouldOverflow) {
                fy = foy - pLetter->baseline * fThisScale;
                [self.renderer drawStretchPicX:fx + pLetter->horizOffset * fThisScale y:fy
                                             w:pLetter->width * fThisScale h:pLetter->height * fThisScale
                                            s1:pLetter->s t1:pLetter->t s2:pLetter->s2 t2:pLetter->t2 shader:curfont.shader];
                fx += fAdvancePixels;
            }
            break;
        }
        }
    }
    // let it remember the old color
}

/*
Text_Paint (Jedi Academy's): the text style made the font's (STYLE_BLINK,
STYLE_DROPSHADOW); @a limit the most pixels drawn (0: all)
*/
- (void)jaDrawTextX:(float)x y:(float)y scale:(float)scale color:(const float *)color text:(const char *)text
              limit:(int)limit style:(int)style font:(int)iMenuFont {
    int iStyleOR = 0;
    // kludge.. convert JK2 menu styles to SOF2 printstring ctrl codes...
    switch (style) {
    case ITEM_TEXTSTYLE_NORMAL:         iStyleOR = 0; break;                     // JK2 normal text
    case ITEM_TEXTSTYLE_BLINK:          iStyleOR = [self is:UDMenuJASP] ? 0 : UD_JA_STYLE_BLINK; break;   // JK2 fast blinking
    case ITEM_TEXTSTYLE_PULSE:          iStyleOR = UD_JA_STYLE_BLINK; break;     // JK2 slow pulsing
    case ITEM_TEXTSTYLE_SHADOWED:       iStyleOR = UD_JA_STYLE_DROPSHADOW; break;  // JK2 drop shadow
    case ITEM_TEXTSTYLE_OUTLINED:       iStyleOR = UD_JA_STYLE_DROPSHADOW; break;
    case ITEM_TEXTSTYLE_OUTLINESHADOWED: iStyleOR = UD_JA_STYLE_DROPSHADOW; break;
    case ITEM_TEXTSTYLE_SHADOWEDMORE:   iStyleOR = UD_JA_STYLE_DROPSHADOW; break;
    }
    [self jaDrawStringX:(int)x y:(int)y text:text color:color font:[self jaFontOf:iMenuFont] styles:iStyleOR
          maxPixelWidth:!limit ? -1 : limit scale:scale inShadow:NO];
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
        // R_Font_StrLenPixels
        UDMenuJAFont *font = [self jaFontOf:fontIndex];
        return font ? [font strLenPixels:text scale:scale] : 0;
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
        // R_Font_HeightPixels
        UDMenuJAFont *font = [self jaFontOf:fontIndex];
        return font ? [font heightPixelsAtScale:scale] : 0;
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
            NSData *bytes = UDMenuTextBytes(aText);
            [self jaDrawTextX:x y:y scale:scale color:color text:bytes.bytes limit:limit style:style font:fontIndex];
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
        // Jedi Academy's: the text, then the cursor after its first cursorPos characters, blinking
        if (aText == nil) return;
        NSData *bytes = UDMenuTextBytes(aText);
        const char *text = bytes.bytes;
        [self jaDrawTextX:x y:y scale:scale color:color text:text limit:limit style:style font:fontIndex];
        char sTemp[1024];
        int iCopyCount = limit > 0 ? MIN((int)strlen(text), limit) : (int)strlen(text);
        iCopyCount = MIN(iCopyCount, cursorPos);
        iCopyCount = MIN(iCopyCount, (int)sizeof(sTemp) - 1);
        if (iCopyCount < 0) iCopyCount = 0;
        strncpy(sTemp, text, (size_t)iCopyCount);
        sTemp[iCopyCount] = '\0';
        UDMenuJAFont *font = [self jaFontOf:fontIndex];
        int iNextXpos = font ? [font strLenPixels:sTemp scale:scale] : 0;
        char cursorText[2] = { cursor, 0 };
        [self jaDrawTextX:x + iNextXpos y:y scale:scale color:color text:cursorText limit:limit
                    style:style | ITEM_TEXTSTYLE_BLINK font:fontIndex];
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

#pragma mark - Strings

- (NSString *)stringEdString:(NSString *)reference {
    if (_stringEd == nil) {
        _stringEd = [[UDStringEdPackage alloc] initWithFileSystem:self.fileSystem language:@"english"];
        for (NSString *problem in _stringEd.problems) {
            [self print:problem file:@"" isError:YES];
        }
    }
    return [_stringEd stringOf:reference];
}

- (NSString *)resolvedText:(NSString *)text {
    if ([self is:UDMenuJA] && [text hasPrefix:@"@"]) {
        return [self stringEdString:[text substringFromIndex:1]];
    }
    return text;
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
