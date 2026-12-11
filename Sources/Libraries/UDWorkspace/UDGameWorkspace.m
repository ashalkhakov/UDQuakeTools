//
//  UDGameWorkspace.m
//  PakManager
//
//  Created by artyom on 7/20/26.
//

#import "UDGameWorkspace.h"

#import <CoreData/CoreData.h>

#import "idFileSystem.h"
#import "idDeclManager.h"
#import "UDDeclIncrementalStore.h"

NSNotificationName const UDWorkspaceToolSettingsDidChangeNotification = @"UDWorkspaceToolSettingsDidChangeNotification";

@implementation UDGameWorkspace {
    NSDictionary *_toolSettings;
    NSPersistentStoreCoordinator *_declStoreCoordinator;
    id _startupTarget;             // while a background startup runs
    SEL _startupAction;
}

- (instancetype)initWithDictionary:(NSDictionary *)dict rootDirectory:(NSString *)rootDir {
    self = [super init];
    if (self) {
        _rootDirectory = [rootDir copy];
        [self applySettingsFromDictionary:dict];
        // the tools' own, not the settings sheet's (which applies a copy
        // made while they may change)
        _toolSettings = [dict[@"tools"] isKindOfClass:[NSDictionary class]] ? dict[@"tools"] : @{};
    }
    return self;
}

#pragma mark - A project's workspace

static NSError *UDWorkspaceError(NSInteger code, NSString *message, NSString *suggestion) {
    NSMutableDictionary *info = [NSMutableDictionary dictionaryWithObject:message forKey:NSLocalizedDescriptionKey];
    if (suggestion) info[NSLocalizedRecoverySuggestionErrorKey] = suggestion;
    return [NSError errorWithDomain:@"UDGameWorkspace" code:code userInfo:info];
}

+ (instancetype)workspaceWithSettings:(NSDictionary *)settings inFolder:(NSString *)folder {
    NSMutableDictionary *withFolder = [settings mutableCopy];
    if (folder) withFolder[@"profileFolder"] = folder;
    NSString *basePath = [settings[@"fs_basepath"] isKindOfClass:[NSString class]] ? settings[@"fs_basepath"] : @"";
    return [[self alloc] initWithDictionary:withFolder rootDirectory:basePath];
}

+ (NSString *)settingsPathInFolder:(NSString *)folder {
    NSArray *names = [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:NULL]
                         sortedArrayUsingSelector:@selector(compare:)];
    for (NSString *name in names) {
        if ([name.pathExtension isEqualToString:@"qworkspace"]) return [folder stringByAppendingPathComponent:name];
    }
    return nil;
}

+ (NSDictionary *)settingsInFolder:(NSString *)folder error:(NSError **)error {
    NSString *path = [self settingsPathInFolder:folder];
    if (path == nil) {
        if (error) *error = UDWorkspaceError(2, @"The folder has no .qworkspace.", nil);
        return nil;
    }
    NSError *failure = nil;
    NSData *data = [NSData dataWithContentsOfFile:path options:0 error:&failure];
    id settings = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:&failure] : nil;
    if (![settings isKindOfClass:[NSDictionary class]]) {
        if (error) *error = failure ?: UDWorkspaceError(3, @"Its .qworkspace isn't a Quarry workspace's settings.", nil);
        return nil;
    }
    return settings;
}

+ (instancetype)workspaceInFolder:(NSString *)folder error:(NSError **)error {
    NSDictionary *settings = [self settingsInFolder:folder error:error];
    return settings ? [self workspaceWithSettings:settings inFolder:folder] : nil;
}

+ (BOOL)writeNewSettings:(NSDictionary *)settings inFolder:(NSString *)folder error:(NSError **)error {
    if ([self settingsPathInFolder:folder] != nil) {
        if (error) *error = UDWorkspaceError(4, @"The folder has a Quarry workspace already.", nil);
        return NO;
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:settings options:NSJSONWritingPrettyPrinted error:error];
    NSString *path = [folder stringByAppendingPathComponent:[folder.lastPathComponent stringByAppendingPathExtension:@"qworkspace"]];
    return data && [data writeToFile:path options:NSDataWritingAtomic error:error];
}

- (NSDictionary *)dictionaryRepresentationForTools {
    NSMutableDictionary *dictionary = [self.dictionaryRepresentation mutableCopy];
    if (self.profileFolder) dictionary[@"profileFolder"] = self.profileFolder;
    return dictionary;
}

/// The game's own folder (BASEGAME): gamedir, or the profile's when it is empty.
- (NSString *)_gameDirectory {
    return self.gamedir.length > 0 ? self.gamedir : self.profile.defaultGameDirectory ?: @"";
}

- (BOOL)validateSettings:(NSError **)error {
    NSString *basepath = self.fs_basepath;
    NSString *game = self.fs_game;
    NSFileManager *files = [NSFileManager defaultManager];
    if (self.profileError != nil) {
        if (error) *error = UDWorkspaceError(5, @"The game profile does not load.", self.profileError.localizedDescription);
        return NO;
    }
    if (basepath.length == 0) {
        if (error) *error = UDWorkspaceError(6, @"Game folder required", @"Please select the game's installation directory.");
        return NO;
    }
    if (game.length == 0) {
        if (error) *error = UDWorkspaceError(7, @"Mod folder required",
                                             [NSString stringWithFormat:@"Please select the mod directory (e.g. %@).", [self _gameDirectory]]);
        return NO;
    }
    NSString *gamedir = [self _gameDirectory];
    if (![files fileExistsAtPath:[basepath stringByAppendingPathComponent:gamedir]]) {
        if (error) *error = UDWorkspaceError(8, [NSString stringWithFormat:@"The selected folder should contain at least the '%@' directory.", gamedir],
                                             @"Please select the game's installation directory.");
        return NO;
    }
    if (![game isEqualToString:gamedir] && ![files fileExistsAtPath:[basepath stringByAppendingPathComponent:game]]) {
        if (error) *error = UDWorkspaceError(9, @"The selected folder should contain the mod directory.", @"Please select the mod directory.");
        return NO;
    }
    return YES;
}

#pragma mark - The tools' settings

- (nullable NSDictionary *)settingsForTool:(NSString *)tool {
    return _toolSettings[tool];
}

- (void)setSettings:(nullable NSDictionary *)settings forTool:(NSString *)tool {
    NSMutableDictionary *tools = [_toolSettings mutableCopy] ?: [NSMutableDictionary dictionary];
    tools[tool] = settings;
    _toolSettings = tools;
    [[NSNotificationCenter defaultCenter] postNotificationName:UDWorkspaceToolSettingsDidChangeNotification object:self
                                                      userInfo:@{@"tool": tool}];
}

- (void)setGame:(UDGameType)game {
    self.profileName = [UDGameProfile builtInProfileOfGame:game].identifier;
}

/// Another profile: the folder and pak extension that were the old
/// profile's defaults become the new one's; ones set otherwise stay.
- (void)_useProfile:(UDGameProfile *)profile {
    UDGameProfile *old = _profile;
    _profile = profile;
    _game = profile.engine;
    if (self.gamedir.length == 0 || (old != nil && [self.gamedir isEqualToString:old.defaultGameDirectory])) {
        self.gamedir = profile.defaultGameDirectory;
    }
    if (self.pakFileExtension.length == 0 || (old != nil && [self.pakFileExtension isEqualToString:old.pakFileExtension])) {
        self.pakFileExtension = profile.pakFileExtension;
    }
}

- (void)setProfileName:(NSString *)name {
    [self willChangeValueForKey:@"game"];
    [self willChangeValueForKey:@"profile"];
    [self willChangeValueForKey:@"profileError"];
    [self willChangeValueForKey:@"profileSummary"];
    _profileName = name.length > 0 ? [name copy] : @"doom3";
    NSError *error = nil;
    UDGameProfile *profile = [UDGameProfile profileNamed:_profileName inFolder:_profileFolder error:&error];
    _profileError = profile == nil ? error : nil;
    [self _useProfile:profile ?: [UDGameProfile builtInProfileWithIdentifier:@"doom3"]];
    [self didChangeValueForKey:@"profileSummary"];
    [self didChangeValueForKey:@"profileError"];
    [self didChangeValueForKey:@"profile"];
    [self didChangeValueForKey:@"game"];
}

+ (BOOL)automaticallyNotifiesObserversForKey:(NSString *)key {
    if ([key isEqualToString:@"profileName"]) return YES;
    if ([@[ @"game", @"profile", @"profileError", @"profileSummary" ] containsObject:key]) return NO;
    return [super automaticallyNotifiesObserversForKey:key];
}

- (NSString *)profileSummary {
    return _profileError != nil ? _profileError.localizedDescription : _profile.displayName ?: @"";
}

- (void)applySettingsFromDictionary:(NSDictionary *)dict {
    if ([dict[@"profileFolder"] isKindOfClass:[NSString class]]) self.profileFolder = dict[@"profileFolder"];
    // what the settings leave out is the profile's
    _profile = nil;
    self.gamedir = dict[@"gamedir"] ?: @"";
    self.pakFileExtension = dict[@"pakFileExtension"] ?: @"";
    self.profileName = [dict[@"game"] isKindOfClass:[NSString class]] ? dict[@"game"] : @"doom3";

    self.fs_basepath  = dict[@"fs_basepath"] ?: @"";
    self.fs_homepath  = dict[@"fs_homepath"] ?: @"";
    self.fs_savepath  = dict[@"fs_savepath"] ?: @"";
    self.fs_cdpath    = dict[@"fs_cdpath"] ?: @"";
    self.fs_game      = dict[@"fs_game"] ?: @"";
    self.fs_game_base = dict[@"fs_game_base"] ?: @"";

    // Primitives
    self.fs_debug     = [dict[@"fs_debug"] boolValue];
    self.fs_restrict  = [dict[@"fs_restrict"] boolValue];
    self.fs_copyfiles = [dict[@"fs_copyfiles"] intValue];

    // For settings whose default is not the zero value, check if the key
    // exists first.
    if (dict[@"fs_caseSensitiveOS"] != nil) {
        self.fs_caseSensitiveOS = [dict[@"fs_caseSensitiveOS"] boolValue];
    } else {
        self.fs_caseSensitiveOS = YES; // Default value
    }

    self.decl_show = dict[@"decl_show"] != nil ? [dict[@"decl_show"] integerValue] : 0;
    self.com_SingleDeclFile = [dict[@"com_SingleDeclFile"] boolValue];
    self.com_singleDeclFileName = dict[@"com_singleDeclFileName"] ?: @"";

    if (dict[@"com_singleDeclFileWriteMode"] != nil) {
        self.com_singleDeclFileWriteMode = [dict[@"com_singleDeclFileWriteMode"] integerValue];
    } else {
        self.com_singleDeclFileWriteMode = 1; // default
    }

    self.gameExecutable = dict[@"gameExecutable"] ?: @"";
    self.gameArguments = dict[@"gameArguments"] ?: @"";
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *dict = [@{
        @"game": self.profileName ?: @"doom3",
        @"pakFileExtension": self.pakFileExtension ?: @"",
        @"gamedir": self.gamedir ?: @"",
        @"fs_basepath": self.fs_basepath ?: @"",
        @"fs_homepath": self.fs_homepath ?: @"",
        @"fs_savepath": self.fs_savepath ?: @"",
        @"fs_cdpath": self.fs_cdpath ?: @"",
        @"fs_game": self.fs_game ?: @"",
        @"fs_game_base": self.fs_game_base ?: @"",
        @"fs_debug": @(self.fs_debug),
        @"fs_restrict": @(self.fs_restrict),
        @"fs_copyfiles": @(self.fs_copyfiles),
        @"fs_caseSensitiveOS": @(self.fs_caseSensitiveOS),
        @"decl_show": @(self.decl_show),
        @"com_SingleDeclFile": @(self.com_SingleDeclFile),
        @"com_singleDeclFileName": self.com_singleDeclFileName,
        @"com_singleDeclFileWriteMode": @(self.com_singleDeclFileWriteMode),
        @"gameExecutable": self.gameExecutable ?: @"",
        @"gameArguments": self.gameArguments ?: @""
    } mutableCopy];
    if (_toolSettings.count > 0) {
        dict[@"tools"] = _toolSettings;
    }
    return dict;
}

// ---------------------------------------------------------
// Lifetime Management
// ---------------------------------------------------------

- (BOOL)startup:(NSError **)error {
    // Call this ONCE when you first load a workspace into your app.
    // They will live in memory until this UDGameWorkspace is destroyed.
    if (_profileError != nil) {
        if (error) *error = _profileError;
        return NO;
    }
    if (!self.fileSystem) {
        self.fileSystem = [[idFileSystem alloc] initWithSettings:self];
    }
    
    if (!self.declManager) {
        self.declManager = [[idDeclManager alloc] initWithSettings:self fileSystem:self.fileSystem];
    }
    
    
    if (![self.fileSystem startup:error]) {
        return NO;
    }
    if (![self.declManager startup:error]) {
        return NO;
    }
    
    return YES;
}

- (void)startupInBackgroundWithTarget:(id)target action:(SEL)action {
    _startupTarget = target;
    _startupAction = action;
    _startupError = nil;
    [NSThread detachNewThreadSelector:@selector(_startupThread) toTarget:self withObject:nil];
}

- (void)_startupThread {
    @autoreleasepool {
        NSError *error = nil;
        if (![self startup:&error]) {
            _startupError = error ?: [NSError errorWithDomain:@"UDGameWorkspace" code:1
                                                     userInfo:@{ NSLocalizedDescriptionKey: @"The workspace did not start." }];
        }
        [self performSelectorOnMainThread:@selector(_startupDidFinish) withObject:nil waitUntilDone:NO];
    }
}

- (void)_startupDidFinish {
    id target = _startupTarget;
    SEL action = _startupAction;
    _startupTarget = nil;
    _startupAction = NULL;
    if (target != nil && action != NULL) {
        ((void (*)(id, SEL, UDGameWorkspace *))[target methodForSelector:action])(target, action, self);
    }
}

-(void)shutdown {
    _declStoreCoordinator = nil;
    [self.declManager shutdown];
    [self.fileSystem shutdown:NO];
}

// ---------------------------------------------------------
// Decl editing (Core Data over idDeclManager)
// ---------------------------------------------------------

- (NSPersistentStoreCoordinator *)declStoreCoordinator {
    if (_declStoreCoordinator != nil) {
        return _declStoreCoordinator;
    }

    if (self.declManager == nil) {
        NSLog(@"UDGameWorkspace: workspace has no declManager; no decl store coordinator");
        return nil;
    }

    NSError *error = nil;
    _declStoreCoordinator = [UDDeclIncrementalStore newStoreCoordinatorForDeclManager:self.declManager error:&error];
    if (_declStoreCoordinator == nil) {
        NSLog(@"UDGameWorkspace: could not build decl store coordinator: %@", error);
    }
    return _declStoreCoordinator;
}

- (NSManagedObjectContext *)newDeclEditingContextWithError:(NSError **)error {
    NSPersistentStoreCoordinator *coordinator = self.declStoreCoordinator;
    if (coordinator == nil) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:@"UDGameWorkspace"
                                          code:1
                                      userInfo:@{NSLocalizedDescriptionKey: @"Could not build the decl editing stack"}];
        }
        return nil;
    }
    return [UDDeclIncrementalStore newEditingContextForCoordinator:coordinator];
}

#pragma mark - Game paths on disk

- (NSArray<NSString *> *)gameFolders {
    NSMutableArray<NSString *> *games = [NSMutableArray array];
    for (NSString *game in @[self.fs_game ?: @"", self.fs_game_base ?: @""]) {
        if (game.length > 0 && ![games containsObject:game]) [games addObject:game];
    }
    NSString *gamedir = [self _gameDirectory];
    if (gamedir.length > 0 && ![games containsObject:gamedir]) [games addObject:gamedir];
    NSMutableArray<NSString *> *folders = [NSMutableArray array];
    for (NSString *base in @[self.fs_savepath ?: @"", self.fs_basepath ?: @"", self.fs_cdpath ?: @""]) {
        if (base.length == 0) continue;
        for (NSString *game in games) {
            NSString *folder = [base.stringByStandardizingPath stringByAppendingPathComponent:game];
            if (![folders containsObject:folder]) [folders addObject:folder];
        }
    }
    return folders;
}

- (NSString *)diskPathOfGamePath:(NSString *)gamePath {
    NSFileManager *files = [NSFileManager defaultManager];
    NSString *existing = nil;
    for (NSString *folder in self.gameFolders) {
        NSString *path = [folder stringByAppendingPathComponent:gamePath];
        if ([files fileExistsAtPath:path]) return path;
        if (existing == nil && [files fileExistsAtPath:folder]) existing = folder;
    }
    return [existing ?: self.gameFolders.firstObject ?: @"" stringByAppendingPathComponent:gamePath];
}

- (NSString *)gamePathOfDiskPath:(NSString *)path {
    NSString *standard = path.stringByStandardizingPath;
    for (NSString *folder in self.gameFolders) {
        NSString *prefix = [folder stringByAppendingString:@"/"];
        if ([standard hasPrefix:prefix]) return [standard substringFromIndex:prefix.length];
    }
    return nil;
}

@end
