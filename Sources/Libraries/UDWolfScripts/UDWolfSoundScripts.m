/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfSoundScripts.m — CG_SoundLoadSoundFiles, CG_SoundParseSounds and
 * CG_SoundScriptPrecache's lookup (cg_sound.c, single player's), iortcw's,
 * ported. Each sound keeps where its name is; the sounds themselves are
 * not loaded.
 */

#import "UDWolfSoundScripts.h"
#import "UDQShared.h"

/// MAX_SOUND_FILES, MAX_BUFFER (cg_sound.c), MAX_SOUND_SCRIPTS (cg_local.h).
static const int UDWolfMaxSoundFiles = 128;
static const NSUInteger UDWolfMaxSoundBuffer = 20000;
static const int UDWolfMaxSoundScripts = 4096;

@interface UDWolfSoundScript ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite, copy) NSString *path;
@property (nonatomic, readwrite) NSUInteger location;
@property (nonatomic, readwrite) NSMutableArray<NSString *> *mutableFiles;
@property (nonatomic, readwrite, copy) NSString *channel;
@property (nonatomic, readwrite) NSMutableArray<NSString *> *mutableToggles;
@end

@implementation UDWolfSoundScript

- (NSArray<NSString *> *)files {
    return self.mutableFiles;
}

- (NSArray<NSString *> *)toggles {
    return self.mutableToggles;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@ (%@) %@", self.name, self.path, self.files];
}

@end

@interface UDWolfSoundScripts ()
@property (nonatomic, readwrite) NSMutableArray<UDWolfSoundScript *> *mutableSounds;
@property (nonatomic, readwrite) NSMutableArray<NSString *> *mutableProblems;
@property (nonatomic) NSMutableDictionary<NSString *, UDWolfSoundScript *> *byName;
@end

static NSString *UDWolfSoundString(const char *token) {
    return [[NSString alloc] initWithCString:token encoding:NSISOLatin1StringEncoding] ?: @"";
}

@implementation UDWolfSoundScripts

+ (instancetype)soundScriptsOfGameFiles:(id<UDWolfGameFiles>)files {
    UDWolfSoundScripts *scripts = [[UDWolfSoundScripts alloc] init];
    scripts.mutableSounds = [NSMutableArray array];
    scripts.mutableProblems = [NSMutableArray array];
    scripts.byName = [NSMutableDictionary dictionary];

    // CG_SoundLoadSoundFiles
    NSString *list = @"sound/scripts/filelist.txt";
    NSData *listData = [files wolfContentsOfFile:list];
    if (listData.length == 0) {
        [scripts.mutableProblems addObject:@"WARNING: no sound files found (filelist.txt not found in sound/scripts)"];
        return scripts;
    }
    if (listData.length > UDWolfMaxSoundBuffer) {
        [scripts.mutableProblems addObject:[NSString stringWithFormat:@"%@ is too big, make it smaller (max = %i bytes)", list, (int)UDWolfMaxSoundBuffer]];
        return scripts;
    }
    NSMutableArray<NSString *> *soundFiles = [NSMutableArray array];
    NSMutableData *buffer = [listData mutableCopy];
    [buffer appendBytes:"" length:1];
    const char *text = buffer.bytes;
    char token[UD_MAX_TOKEN_CHARS];
    while (1) {
        UD_COM_ParseExt(&text, YES, token);
        if (!token[0]) break;
        if ((int)soundFiles.count == UDWolfMaxSoundFiles) break;    // soundFiles[MAX_SOUND_FILES] (the engine overruns it)
        [soundFiles addObject:UDWolfSoundString(token)];
    }
    if (soundFiles.count == 0) {
        [scripts.mutableProblems addObject:@"WARNING: no sound files found"];
        return scripts;
    }
    for (NSString *soundFile in soundFiles) {
        NSString *path = [@"sound/scripts/" stringByAppendingString:soundFile];
        NSData *data = [files wolfContentsOfFile:path];
        if (data.length == 0) {
            [scripts.mutableProblems addObject:[NSString stringWithFormat:@"Couldn't load %@", path]];
            return scripts;
        }
        if (data.length > UDWolfMaxSoundBuffer) {
            [scripts.mutableProblems addObject:[NSString stringWithFormat:@"%@ is too big, make it smaller (max = %i bytes)", path, (int)UDWolfMaxSoundBuffer]];
            return scripts;
        }
        if (![scripts _parse:data path:path]) return scripts;
    }
    return scripts;
}

/// CG_SoundParseSounds: NO where it stops (CG_Error).
- (BOOL)_parse:(NSData *)data path:(NSString *)path {
    NSMutableData *buffer = [data mutableCopy];
    [buffer appendBytes:"" length:1];
    const char *base = buffer.bytes, *text = base;
    UDParseSession session;
    UD_COM_BeginParseSession(&session);
    char token[UD_MAX_TOKEN_CHARS];
    UDWolfSoundScript *sound = nil;
    NSString *soundName = @"";
    BOOL inSound = NO, wantSoundName = YES;
    while (1) {
        UD_COM_ParseExtIn(&session, &text, YES, token);
        if (!token[0]) {
            if (inSound) return [self _stop:[NSString stringWithFormat:@"no concluding '}' in sound %@, file %@", soundName, path]];
            return YES;
        }
        if (!strcasecmp(token, "{")) {
            if (inSound) return [self _stop:[NSString stringWithFormat:@"no concluding '}' in sound %@, file %@", soundName, path]];
            if (wantSoundName) return [self _stop:[NSString stringWithFormat:@"'{' found but not expected, after %@, file %@", soundName, path]];
            inSound = YES;
            continue;
        }
        if (!strcasecmp(token, "}")) {
            if (!inSound) return [self _stop:[NSString stringWithFormat:@"'}' unexpected after sound %@, file %@", soundName, path]];
            [self.mutableSounds addObject:sound];
            self.byName[sound.name.lowercaseString] = sound;     // the hash chain's head: the last of a name
            if ((int)self.mutableSounds.count == UDWolfMaxSoundScripts) return [self _stop:@"MAX_SOUND_SCRIPTS exceeded.\nReduce number of sound scripts."];
            inSound = NO;
            wantSoundName = YES;
            continue;
        }
        if (!inSound) {
            if (!wantSoundName) {
                return [self _stop:[NSString stringWithFormat:@"'%@' unexpected after sound %@, file %@", UDWolfSoundString(token), soundName, path]];
            }
            sound = [[UDWolfSoundScript alloc] init];
            sound.name = UDWolfSoundString(token);
            soundName = sound.name;
            sound.path = path;
            sound.location = (NSUInteger)(session.tokenStart - base);
            sound.mutableFiles = [NSMutableArray array];
            sound.mutableToggles = [NSMutableArray array];
            sound.channel = @"auto";
            wantSoundName = NO;
            continue;
        }
        if (!strcasecmp(token, "channel")) continue;
        BOOL found = NO;
        for (const char *const *channel = (const char *const[]){ "local", "announcer", "body", "voice", "weapon", "item", "auto", NULL }; *channel; channel++) {
            if (!strcasecmp(token, *channel)) {
                sound.channel = UDWolfSoundString(*channel);
                found = YES;
                break;
            }
        }
        if (found) continue;
        if (!strcasecmp(token, "global") || !strcasecmp(token, "streaming") || !strcasecmp(token, "looping")) {
            [sound.mutableToggles addObject:UDWolfSoundString(token).lowercaseString];
            continue;
        }
        if (!strcasecmp(token, "shake")) {
            UD_COM_ParseExtIn(&session, &text, NO, token);
            UD_COM_ParseExtIn(&session, &text, NO, token);
            UD_COM_ParseExtIn(&session, &text, NO, token);
            // (no continue: the last token goes on to the "sound" test, as the engine's does)
        }
        if (!strcasecmp(token, "sound")) {
            UD_COM_ParseExtIn(&session, &text, YES, token);
            [sound.mutableFiles addObject:UDWolfSoundString(token)];
            continue;
        }
    }
}

- (BOOL)_stop:(NSString *)message {
    [self.mutableProblems addObject:message];
    return NO;
}

- (NSArray<UDWolfSoundScript *> *)sounds {
    return self.mutableSounds;
}

- (NSArray<NSString *> *)problems {
    return self.mutableProblems;
}

- (UDWolfSoundScript *)soundNamed:(NSString *)name {
    return self.byName[name.lowercaseString];
}

+ (BOOL)nameIsFile:(NSString *)name {
    // strstr( str, ".wav" ): case kept
    return [name rangeOfString:@".wav"].location != NSNotFound;
}

+ (NSArray<NSString *> *)pathsOfSoundFile:(NSString *)name {
    if (name.pathExtension.length) return @[ name ];
    return @[ [name stringByAppendingString:@".wav"], [name stringByAppendingString:@".ogg"] ];
}

+ (BOOL)isSoundScriptPath:(NSString *)path {
    return [path.lowercaseString hasPrefix:@"sound/scripts/"];
}

@end
