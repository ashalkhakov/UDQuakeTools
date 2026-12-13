//
//  UDGameWorkspace.h
//  PakManager
//
//  Created by artyom on 7/20/26.
//

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

#import "UDGame.h"
#import "UDEngineSettings.h"

@class idFileSystem, idDeclManager;
@class NSManagedObjectContext, NSPersistentStoreCoordinator;

/// Posted when a tool's settings change (the object: the workspace; the
/// user info's "tool": the tool's name).
extern NSNotificationName const UDWorkspaceToolSettingsDidChangeNotification;

@interface UDGameWorkspace : NSObject <UDEngineSettings>

// The root folder on the user's drive (e.g., "/Users/bob/Games/Doom3/d3xp")
@property (nonatomic, copy) NSString *rootDirectory;

// The engine whose files these are: its profile's. Setting one gives the
// workspace that engine's built-in profile.
@property (assign, nonatomic) UDGameType game;

// What the game is made of (UDGameProfile): its decl types and folders, the
// formats its files are in. The settings' "game" names it: a built-in
// profile ("quake3"), or a profile file, relative to profileFolder (a mod's,
// "mymod.json"); a workspace without one is Doom 3's.
@property (strong, nonatomic, readonly) UDGameProfile *profile;
// What "game" says. Set, the workspace takes the profile it names, and its
// game folder and pak extension, where they were the old one's, its.
@property (copy, nonatomic) NSString *profileName;
// The folder a profile file's path is relative to: the project's, where its
// .qworkspace is. A settings dictionary's "profileFolder" sets it (the
// project passes it on to its tools), and dictionaryRepresentation leaves it out.
@property (copy, nonatomic, nullable) NSString *profileFolder;
// Why the profile profileName names does not load (the workspace has Doom
// 3's meanwhile, and does not start), or nil.
@property (strong, nonatomic, readonly, nullable) NSError *profileError;
// The profile's name, or why it does not load: what the settings show.
@property (nonatomic, readonly) NSString *profileSummary;

// variables
@property (strong, nonatomic) NSString *pakFileExtension; // "pk4"
@property (strong, nonatomic) NSString *gamedir; // the default game dir
@property (assign, nonatomic) BOOL fs_debug;
@property (assign, nonatomic) BOOL fs_restrict;
@property (assign, nonatomic) int fs_copyfiles;
@property (strong, nonatomic) NSString* fs_basepath;
@property (strong, nonatomic) NSString* fs_homepath;
@property (strong, nonatomic) NSString* fs_savepath;
@property (strong, nonatomic) NSString* fs_cdpath;
@property (strong, nonatomic) NSString* fs_game;
@property (strong, nonatomic) NSString* fs_game_base;
@property (assign, nonatomic) BOOL fs_caseSensitiveOS;

@property (assign, nonatomic) NSInteger decl_show; // set to 1 to print parses, 2 to also print references
@property (assign, nonatomic) BOOL com_SingleDeclFile; // load decls from a packed single .decls file instead of scanning loose decl folders
@property (strong, nonatomic) NSString *com_singleDeclFileName; // override packed decl file used by com_SingleDeclFile and writeDeclFile
@property (assign, nonatomic) NSInteger com_singleDeclFileWriteMode; // packed .decls writer policy: 0 = openQ4 extended game types, 1 = exact retail game types

// (not the engine's) The game the scripts are debugged in: its executable
// (an application bundle or a program) and the arguments it is started with
// besides the workspace's paths, as a command line has them ("+map game/mars_city1").
@property (strong, nonatomic) NSString *gameExecutable;
@property (strong, nonatomic) NSString *gameArguments;

// Engine Subsystems (Lifetimes are bound to the workspace, not the stack)
@property (nonatomic, strong) idFileSystem *fileSystem;
@property (nonatomic, strong) idDeclManager *declManager;

// The lazily-created shared persistent store coordinator (with a
// UDDeclIncrementalStore bound to this workspace's declManager). Every decl
// editing context of this workspace sits on top of this one coordinator.
// Returns nil (and logs) if the stack could not be built, e.g. when the
// workspace has no decl manager yet.
// (Requires CoreData; on GNUstep this is provided by FreeCoreData.)
@property (nonatomic, strong, readonly) NSPersistentStoreCoordinator *declStoreCoordinator;

// A FRESH editing context over declStoreCoordinator, with its own undo
// manager. Each open decl document creates one, giving VSCode-style
// per-document buffers: many decls can be modified at the same time, each
// document's -save: pushes only ITS changes down into idDeclManager (which
// then rewrites the affected decl files), and unsaved edits in one document
// are invisible to the others.
- (NSManagedObjectContext *)newDeclEditingContextWithError:(NSError **)error;

// Serialization
- (instancetype)initWithDictionary:(NSDictionary *)dict rootDirectory:(NSString *)rootDir;

/// A project's workspace: @a settings (a .qworkspace's, or a tool's
/// dictionaryRepresentationForTools), its profile file, when it names one,
/// relative to @a folder (the project's, where its .qworkspace is; nil:
/// the settings' "profileFolder"), its root the base path.
+ (instancetype)workspaceWithSettings:(NSDictionary *)settings inFolder:(NSString *)folder;
/// The workspace of the .qworkspace in @a folder (the first by name), or
/// nil and why: the folder has none, or it is no workspace's settings.
+ (instancetype)workspaceInFolder:(NSString *)folder error:(NSError **)error;
/// The .qworkspace in @a folder (the first by name), or nil.
+ (NSString *)settingsPathInFolder:(NSString *)folder;
/// The settings of the .qworkspace in @a folder, as it has them, or nil
/// and why.
+ (NSDictionary *)settingsInFolder:(NSString *)folder error:(NSError **)error;
/// Writes @a settings as a new .qworkspace in @a folder, named after it;
/// NO, and why, when the folder has one already.
+ (BOOL)writeNewSettings:(NSDictionary *)settings inFolder:(NSString *)folder error:(NSError **)error;
/// Its settings as a tool it starts is given them (udscript-lsp's
/// --settings, udscript-dap's launch): dictionaryRepresentation, with the
/// folder its profile file is relative to ("profileFolder").
- (NSDictionary *)dictionaryRepresentationForTools;

/// Whether its settings make a workspace that can start: its profile loads,
/// the base path has the game's folder (gamedir), and the mod's folder is
/// there; else NO and why (the error's description says what is wrong, its
/// recovery suggestion what to do).
- (BOOL)validateSettings:(NSError **)error;

/// The tools' own settings, kept with the workspace's (its
/// dictionaryRepresentation's "tools"), each a dictionary by the tool's
/// name: "GUIEditor" (rvGEOptions' registry). Set, it posts
/// UDWorkspaceToolSettingsDidChangeNotification. Read from the dictionary
/// the workspace is made with; applySettingsFromDictionary: leaves them.
- (nullable NSDictionary *)settingsForTool:(NSString *)tool;
- (void)setSettings:(nullable NSDictionary *)settings forTool:(NSString *)tool;
- (NSDictionary *)dictionaryRepresentation;

/// (not the engine's) The folders a file's game path ("script/lamp.script")
/// is relative to on disk, in the search paths' order: each of fs_savepath,
/// fs_basepath and fs_cdpath, with fs_game, fs_game_base and gamedir (the
/// game's own folder: Doom 3's base, Quake 3's baseq3). Read
/// from the settings alone (no -startup:).
@property (nonatomic, readonly) NSArray<NSString *> *gameFolders;
/// The file at @a gamePath on disk; one in a pak named where it would be in
/// the first of the gameFolders there is (a debugger's name for a script,
/// the same for its editor and its adapter). And back: nil for what no
/// game folder holds.
- (NSString *)diskPathOfGamePath:(NSString *)gamePath;
- (nullable NSString *)gamePathOfDiskPath:(NSString *)path;

// Re-applies a settings dictionary (same keys as dictionaryRepresentation)
// onto this workspace, filling in the usual defaults for missing keys. Used
// by the settings window: edits happen on a scratch UDGameWorkspace copy, and on
// OK its dictionaryRepresentation is applied back here. Changing paths/game
// settings on a RUNNING workspace requires a -shutdown / -startup: cycle
// afterwards to take effect.
- (void)applySettingsFromDictionary:(NSDictionary *)dict;

// Initialization
- (BOOL)startup:(NSError **)error;
- (void)shutdown;

// -startup: on a thread of its own, the paks and decls read off the main
// thread; then @a action goes to @a target on the main thread, with this
// workspace. Nothing else uses the workspace until then. -startupError says
// why it did not start, or is nil.
- (void)startupInBackgroundWithTarget:(id)target action:(SEL)action;
@property (nonatomic, readonly) NSError *startupError;

@end
