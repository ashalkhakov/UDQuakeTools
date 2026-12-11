/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfSoundScripts.h — Return to Castle Wolfenstein's sound scripts as
 * single player's cgame loads them (iortcw's CG_SoundLoadSoundFiles,
 * CG_SoundParseSounds): the files sound/scripts/filelist.txt lists, each
 * a list of named sounds. A script's sound name without ".wav" is one of
 * them (CG_SoundScriptPrecache); with it, a file.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Where the sound scripts are read from: the game's files.
@protocol UDWolfGameFiles <NSObject>
/// The game file @a path's contents, nil where there is none.
- (nullable NSData *)wolfContentsOfFile:(NSString *)path;
@optional
/// Whether the game has the file @a path, without reading it (a map is
/// megabytes); where it is not implemented, whether its contents are there.
- (BOOL)wolfHasFile:(NSString *)path;
@end

/// A named sound of a sound script.
@interface UDWolfSoundScript : NSObject
@property (nonatomic, readonly, copy) NSString *name;
/// The file it is in (sound/scripts/…), and where its name is there.
@property (nonatomic, readonly, copy) NSString *path;
@property (nonatomic, readonly) NSUInteger location;
/// Its "sound" files, in the file's order.
@property (nonatomic, readonly) NSArray<NSString *> *files;
/// Its channel word ("voice", "auto" …) and toggles ("streaming", "looping", "global").
@property (nonatomic, readonly, copy) NSString *channel;
@property (nonatomic, readonly) NSArray<NSString *> *toggles;
@end

@interface UDWolfSoundScripts : NSObject

/// The sound scripts @a files has, as the cgame loads them.
+ (instancetype)soundScriptsOfGameFiles:(id<UDWolfGameFiles>)files;

/// The sounds, in the order they were read.
@property (nonatomic, readonly) NSArray<UDWolfSoundScript *> *sounds;
/// What the cgame stops at (its CG_Error) or warns of, each once.
@property (nonatomic, readonly) NSArray<NSString *> *problems;

/// The sound CG_SoundScriptPrecache finds for @a name (case ignored: the
/// last read of that name), nil for none.
- (nullable UDWolfSoundScript *)soundNamed:(NSString *)name;
/// Whether @a name is a file's (it has ".wav" in it), not a script's.
+ (BOOL)nameIsFile:(NSString *)name;
/// The files the game looks for, for a sound file named @a name: itself,
/// or, without an extension, a .wav, else an .ogg (S_CodecOpenStream,
/// S_CodecLoad).
+ (NSArray<NSString *> *)pathsOfSoundFile:(NSString *)name;
/// Whether @a path is a sound script's (or their list's): what the sound
/// scripts are read from.
+ (BOOL)isSoundScriptPath:(NSString *)path;

@end

NS_ASSUME_NONNULL_END
