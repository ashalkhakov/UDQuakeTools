/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuPlayer.m
 */

#import "UDMenuPlayer.h"
#import "UDGameWorkspace.h"
#import "UQFileFormat.h"
#import "UDMenuDisplay.h"
#import "UDMenuRenderer.h"
#import "UDMenuScripting.h"
#import "UDMenuKeyHandling.h"
#import "UDMenuKeyCodes.h"
#import "UDMenuConsole.h"
#import "UDMenuSource.h"
#import "UDSoftwareRenderer.h"
#import "UDGuiPlayer.h"
#import "idFileSystem.h"

/// A frame each 1/60 s.
static const NSTimeInterval UDMenuFrameInterval = 1.0 / 60.0;

/// The timer's target: the player, not held (the player holds the timer).
@interface UDMenuPlayerTicker : NSObject
@property (nonatomic, weak) UDMenuPlayer *player;
- (void)tick:(NSTimer *)timer;
@end

@interface UDMenuPlayer ()
@property (nonatomic, weak) UDGameWorkspace *workspace;
@property (nonatomic, strong, readwrite, nullable) UDMenuDisplay *display;
@property (nonatomic, strong, readwrite) UDMenuRenderer *renderer;
@property (nonatomic, copy, readwrite, nullable) NSString *listFile;
@property (nonatomic, copy, readwrite) NSArray<NSString *> *menuNames;
@property (nonatomic, copy, readwrite, nullable) NSString *openMenuName;
@property (nonatomic, copy, readwrite) NSArray<NSDictionary *> *diagnostics;
@property (nonatomic, readwrite) int time;
@property (nonatomic, strong, readwrite, nullable) UDTriangleList *triangles;
@property (nonatomic, strong, readwrite, nullable) NSImage *frame;
@property (nonatomic, strong, nullable) NSTimer *timer;
@property (nonatomic, strong, nullable) NSDate *lastTick;
@property (nonatomic, strong, nullable) UDSoftwareRenderer *software;
/// What the last load read, for -restart.
@property (nonatomic, copy, nullable) NSString *path;
@property (nonatomic, copy, nullable) NSString *text;
- (void)_tick;
@end

@implementation UDMenuPlayerTicker

- (void)tick:(NSTimer *)timer {
    UDMenuPlayer *player = self.player;
    if (player == nil) {
        [timer invalidate];
        return;
    }
    [player _tick];
}

@end

@implementation UDMenuPlayer

- (instancetype)initWithWorkspace:(UDGameWorkspace *)workspace {
    self = [super init];
    if (self) {
        _workspace = workspace;
        _renderer = [[UDMenuRenderer alloc] initWithDeclManager:workspace.declManager fileSystem:workspace.fileSystem];
        _menuNames = @[];
        _diagnostics = @[];
        _playing = YES;
        _drawsPicture = YES;
        _drawsCursor = YES;
        UDMenuPlayerTicker *ticker = [[UDMenuPlayerTicker alloc] init];
        ticker.player = self;
        _timer = [NSTimer scheduledTimerWithTimeInterval:UDMenuFrameInterval target:ticker selector:@selector(tick:) userInfo:nil repeats:YES];
    }
    return self;
}

- (void)dealloc {
    [_timer invalidate];
}

#pragma mark - Loading

/// A display of @a list's menus, loaded by its module of @a dialect's game.
- (UDMenuDisplay *)_displayOfList:(UDMenuList *)list dialect:(UDMenuDialect *)dialect {
    UDMenuDisplay *display = [[UDMenuDisplay alloc] initWithFileSystem:self.workspace.fileSystem module:list.module
                                                               dialect:dialect];
    [display executeConfigs];       // Com_Init's, before the UI starts
    [display loadMenus:list.path reset:YES];
    return display;
}

/// The dialects a menu file at @a qpath may be read in: its format's first
/// (the profile's for the file: RTCW's ui_mp, Jedi Academy's ui/jamp are
/// multiplayer's), then the profile's other menu formats'; a file it says
/// nothing of, its engine's.
- (NSArray<UDMenuDialect *> *)_dialectsOfFile:(NSString *)qpath {
    UDGameWorkspace *workspace = self.workspace;
    UDMenuDialect *first = [UDMenuDialect dialectOfFormat:[UQFileFormat formatOfPath:qpath inWorkspace:workspace].name]
        ?: [UDMenuDialect dialectOfGame:workspace.game path:qpath];
    NSMutableArray<UDMenuDialect *> *dialects = [NSMutableArray arrayWithObject:first];
    for (NSString *format in workspace.profile.fileFormats) {
        UDMenuDialect *dialect = [UDMenuDialect dialectOfFormat:format];
        if (dialect != nil && ![dialects containsObject:dialect]) [dialects addObject:dialect];
    }
    return dialects;
}

- (BOOL)loadText:(NSString *)text path:(NSString *)qpath menu:(NSString *)menuName {
    self.path = qpath;
    self.text = text;

    // the list it is in: the first that loads a menu of it, of the games'
    // that may read it (the UI's lists, then the cgame's: UI_LoadMenus's
    // menus.txt at start, ingame.txt in a game; CG_LoadMenus's cg_hudFiles)
    UDMenuDisplay *display = nil;
    self.listFile = nil;
    for (UDMenuDialect *dialect in [self _dialectsOfFile:qpath]) {
        for (UDMenuList *list in dialect.menuLists) {
            UDMenuDisplay *candidate = [self _displayOfList:list dialect:dialect];
            if (display == nil) display = candidate;       // the first list's, for a file in none
            if ([candidate menusOfFile:qpath].count > 0) {
                display = candidate;
                self.listFile = list.path;
                break;
            }
        }
        if (self.listFile) break;
    }
    NSUInteger problemsBefore = display.problems.count;
    NSArray<UDMenu *> *menus;
    if (text != nil) {
        menus = [display replaceMenusOfFile:qpath withText:[text dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES]];
    } else if (self.listFile == nil) {
        menus = [display parseMenuFile:qpath];
    } else {
        menus = [display menusOfFile:qpath];
    }
    // what the list's loading said of this file, and what its text said
    NSMutableArray<NSDictionary *> *diagnostics = [NSMutableArray array];
    for (NSUInteger index = 0; index < display.problems.count; index++) {
        UDMenuProblem *problem = display.problems[index];
        BOOL ours = [problem.file caseInsensitiveCompare:qpath] == NSOrderedSame;
        if (ours && (text == nil || index >= problemsBefore)) {
            [diagnostics addObject:@{ @"line": @(problem.line), @"message": problem.message, @"error": @(problem.isError) }];
        }
    }
    self.diagnostics = diagnostics;
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (UDMenu *menu in menus) {
        if (menu->name.length) [names addObject:menu->name];
    }
    self.menuNames = names;

    display.renderer = self.renderer;
    display.realTime = self.time;
    self.display = display;
    self.openMenuName = nil;
    if (display.module == UDMenuModuleUI) {
        NSString *open = (menuName && [names containsObject:menuName]) ? menuName : names.firstObject;
        if (open) [self openMenuNamed:open];
    }
    [self renderFrameAt:self.time];
    return menus.count > 0;
}

- (void)openMenuNamed:(NSString *)name {
    [self.display closeAll];
    [self.display openMenuNamed:name];
    self.openMenuName = name;
    // the mouse where it is, over the menu now open
    [self.display mouseMoveX:self.display.cursorX y:self.display.cursorY];
}

- (void)restart {
    if (self.path == nil) return;
    NSString *open = self.openMenuName;
    self.time = 0;
    self.lastTick = nil;
    [self loadText:self.text path:self.path menu:open];
}

- (void)keepText:(NSString *)text {
    self.text = text;
    // its menus' names as the edits left them (menus added, taken out)
    if (self.path == nil) return;
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (UDMenu *menu in [self.display menusOfFile:self.path]) {
        if (menu->name.length) [names addObject:menu->name];
    }
    self.menuNames = names;
}

#pragma mark - Frames

- (void)setPlaying:(BOOL)playing {
    _playing = playing;
    self.lastTick = nil;
}

- (void)_tick {
    if (!self.playing || self.display == nil) return;
    NSDate *now = [NSDate date];
    int elapsed = self.lastTick ? (int)([now timeIntervalSinceDate:self.lastTick] * 1000) : (int)(UDMenuFrameInterval * 1000);
    self.lastTick = now;
    [self renderFrameAt:self.time + MAX(elapsed, 0)];
}

- (void)renderFrameAt:(int)time {
    self.time = time;
    UDMenuDisplay *display = self.display;
    if (display == nil) return;
    display.realTime = time;
    [self.renderer beginFrameAt:time];
    [display paintAll];
    if (self.drawsCursor) [display paintCursor];
    self.triangles = [self.renderer endFrame];
    if (self.drawsPicture) {
        NSSize size = self.renderer.screenSize;
        if (self.software == nil) {
            self.software = [[UDSoftwareRenderer alloc] initWithWidth:(int)size.width height:(int)size.height declManager:nil fileSystem:nil];
        }
        const float black[4] = { 0, 0, 0, 1 };
        [self.software clearToColor:black];
        [self.software drawTriangles:self.triangles];
        self.frame = [UDGuiPlayer imageOf:self.software.image];
    }
    id target = self.target;
    if (target && self.action) {
        [NSApp sendAction:self.action to:target from:self];
    }
}

#pragma mark - Input

- (void)moveMouseTo:(NSPoint)point {
    NSSize screen = self.renderer.screenSize;
    float x = MAX(0, MIN(point.x, screen.width)), y = MAX(0, MIN(point.y, screen.height));
    [self.display mouseMoveX:x y:y];
}

- (void)key:(int)key down:(BOOL)down {
    [self.display keyEvent:key down:down];
}

- (void)character:(unichar)character {
    [self.display keyEvent:character | Q3_K_CHAR_FLAG down:YES];
}

@end
