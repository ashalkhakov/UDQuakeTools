/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDGameProfile.h — what a game (or a mod) is made of, as data: the engine
 * whose file system and renderer it has, the decl types it registers and
 * the folders they are read from, and which of its files are in which
 * format. The built-in games' are JSON (Games/*.json, compiled in); a mod
 * writes its own, usually extending one ("extends"), and its .qworkspace's
 * "game" names it. docs/PROFILES.md is the reference.
 */

#import <Foundation/Foundation.h>
#import "UDGame.h"

NS_ASSUME_NONNULL_BEGIN

extern NSErrorDomain const UDGameProfileErrorDomain;

/// One of a profile's "files": where files of a format are, and whether the
/// project's tree lists them.
@interface UDGameFileEntry : NSObject
/// The folder they are under, at any depth ("" for anywhere).
@property (nonatomic, readonly, copy) NSString *folder;
/// Their extension with its dot (".menu"), or nil for any.
@property (nonatomic, readonly, copy, nullable) NSString *extension;
/// Their file name ("animation.cfg"), or nil for any.
@property (nonatomic, readonly, copy, nullable) NSString *name;
/// The format they are in ("jka.efx"): which mode, editor and language
/// server they get (Quarry's UQFileFormat).
@property (nonatomic, readonly, copy) NSString *format;
/// Whether the tree lists them (it lists @a folder's files with
/// @a extension, so a listed entry names both).
@property (nonatomic, readonly) BOOL listed;

/// Whether @a path (a game path, "ui/main.menu") is under its folder, with
/// its extension and name, case ignored.
- (BOOL)matchesPath:(NSString *)path;
@end

@interface UDGameProfile : NSObject

/// What the .qworkspace's "game" says: a built-in profile's identifier
/// ("quake3"), or a profile file's path, relative to the project's folder.
@property (nonatomic, readonly, copy) NSString *identifier;
@property (nonatomic, readonly, copy) NSString *displayName;
/// The engine: the file system's search paths, the renderer and the images
/// it has ("engine": a UDGame identifier).
@property (nonatomic, readonly) UDGameType engine;
/// The defaults of the workspace settings a .qworkspace leaves out
/// ("fileSystem"): the game's own folder (BASEGAME: "baseq3") and its paks'
/// extension ("pk3"). The built-in profiles are where these facts are; a
/// profile file that leaves one out has its engine's built-in one's.
@property (nonatomic, readonly, copy) NSString *defaultGameDirectory;
@property (nonatomic, readonly, copy) NSString *pakFileExtension;
/// The decl types the decl manager registers, in order: each a dictionary
/// of "type" (its name, "material") and "format" (whose parser: "doom3",
/// or the shader dialect: "quake3", "rtcw", "jka").
@property (nonatomic, readonly, copy) NSArray<NSDictionary<NSString *, NSString *> *> *declTypes;
/// The folders decls are read from: each "folder", "extension", "type" and
/// "recursive" (a boolean, NO when left out).
@property (nonatomic, readonly, copy) NSArray<NSDictionary *> *declFolders;
@property (nonatomic, readonly, copy) NSArray<UDGameFileEntry *> *files;
/// Its keys, "extends" resolved: what extending it starts from.
@property (nonatomic, readonly, copy) NSDictionary *dictionaryRepresentation;

/// The built-in profiles, in the order the settings list them.
+ (NSArray<UDGameProfile *> *)builtInProfiles;
+ (nullable UDGameProfile *)builtInProfileWithIdentifier:(NSString *)identifier;
/// The built-in profile whose engine is @a game (Doom 3's for one without).
+ (UDGameProfile *)builtInProfileOfGame:(UDGameType)game;

/// The profile a .qworkspace's "game" names: a built-in one, or the JSON
/// file at @a name (relative to @a folder, or absolute).
+ (nullable UDGameProfile *)profileNamed:(NSString *)name inFolder:(nullable NSString *)folder error:(NSError **)error;
/// A profile of @a dictionary (a profile file's object), named @a
/// identifier; its "extends" is a built-in profile or a file relative to
/// @a folder. Its keys replace the extended profile's, each whole.
+ (nullable UDGameProfile *)profileWithDictionary:(NSDictionary *)dictionary identifier:(NSString *)identifier
                                          inFolder:(nullable NSString *)folder error:(NSError **)error;

/// The format of the decl type named @a type, or nil when it has none.
- (nullable NSString *)formatOfDeclType:(NSString *)type;
/// The game whose dialect the decl type @a type is read in: its format,
/// when that names a game ("rtcw"); else the engine.
- (UDGameType)dialectOfDeclType:(NSString *)type;
/// The game whose dialect its shaders are read in (the "shader" decl
/// type's format: "quake3", "rtcw", "jka"; else its engine): what the decl
/// manager registers, the shader codecs and the renderers' parsers read in.
@property (nonatomic, readonly) UDGameType shaderDialect;
/// The entries whose folder, extension and name @a path has, in order: the
/// first whose format takes the path is its.
- (NSArray<UDGameFileEntry *> *)fileEntriesOfPath:(NSString *)path;
/// The formats its files are in, each once, in order.
- (NSArray<NSString *> *)fileFormats;

/// Where its game keeps the files of a kind ("assets"; left out, its
/// engine's built-in profile's): the folders a kind's files are under, at
/// any depth, and their extensions with their dots. The kinds: "image",
/// "model", "sound", "video", "gui", "program" (what a picker offers).
/// None, for a kind it does not name.
- (NSArray<NSString *> *)assetFoldersOfKind:(NSString *)kind;
- (NSArray<NSString *> *)assetExtensionsOfKind:(NSString *)kind;

// Its paks, as Pak Manager recognises them ("detect" adds to what the
// file system and the files say).
/// Whether @a folder is one its own paks are in: its game folder, or one of
/// "detect"'s "gamedirs" (a mission pack's), case ignored.
- (BOOL)hasGameFolderNamed:(NSString *)folder;
/// Whether @a extension (no dot) is its paks', case ignored.
- (BOOL)hasPakExtension:(NSString *)extension;
/// Whether @a fileName starts as its own paks' names do ("detect"'s
/// "pakPrefixes": "mp_pak"), and whether it has such prefixes at all.
- (BOOL)namesPak:(NSString *)fileName;
@property (nonatomic, readonly) BOOL hasPakPrefixes;
/// Whether @a format (an archive codec's identifier) is its paks' alone
/// ("detect"'s "pakFormat").
- (BOOL)isPakFormat:(NSString *)format;
/// Whether a pak's file at @a path is one of its game's: a file of one of
/// its decl folders, of a "files" entry with a folder, or one "detect"'s
/// "files" match.
- (BOOL)marksPath:(NSString *)path;

@end

NS_ASSUME_NONNULL_END
