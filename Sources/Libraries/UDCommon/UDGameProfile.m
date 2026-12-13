/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDGameProfile.m — what a game (or a mod) is made of, as data.
 */

#import "UDGameProfile.h"

NSErrorDomain const UDGameProfileErrorDomain = @"UDGameProfile";

static NSError *UDProfileError(NSString *identifier, NSString *message) {
    NSString *text = [NSString stringWithFormat:@"The game profile %@: %@", identifier, message];
    return [NSError errorWithDomain:UDGameProfileErrorDomain code:1 userInfo:@{NSLocalizedDescriptionKey: text}];
}

static NSString *UDGamePath(NSString *path) {
    return [path stringByReplacingOccurrencesOfString:@"\\" withString:@"/"];
}

@implementation UDGameFileEntry

- (instancetype)initWithDictionary:(NSDictionary *)dictionary {
    if (!(self = [super init])) return nil;
    NSString *folder = dictionary[@"folder"];
    _folder = [UDGamePath(folder ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];
    _extension = [dictionary[@"extension"] copy];
    if (_extension.length > 0 && ![_extension hasPrefix:@"."]) _extension = [@"." stringByAppendingString:_extension];
    if (_extension.length == 0) _extension = nil;
    _name = [dictionary[@"name"] length] > 0 ? [dictionary[@"name"] copy] : nil;
    _format = [dictionary[@"format"] copy];
    _listed = dictionary[@"list"] != nil ? [dictionary[@"list"] boolValue] : YES;
    return self;
}

- (BOOL)matchesPath:(NSString *)path {
    NSString *lower = UDGamePath(path).lowercaseString;
    if (_folder.length > 0 && ![lower hasPrefix:[_folder.lowercaseString stringByAppendingString:@"/"]]) return NO;
    NSString *file = lower.lastPathComponent;
    if (_extension != nil && ![file hasSuffix:_extension.lowercaseString]) return NO;
    if (_name != nil && ![file isEqualToString:_name.lowercaseString]) return NO;
    return YES;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@/*%@ %@", _folder, _name ?: _extension ?: @"", _format];
}

@end

@implementation UDGameProfile {
    NSArray<NSString *> *_otherGameDirectories;     // "detect"'s "gamedirs"
    NSArray<NSString *> *_pakPrefixes;              // its "pakPrefixes"
    NSString *_pakFormat;                           // its "pakFormat"
    NSArray<UDGameFileEntry *> *_pakMarks;          // its "files"
    NSDictionary<NSString *, NSDictionary *> *_assets;  // "assets": a kind's "folders" and "extensions"
}

static BOOL UDIsString(id value) { return [value isKindOfClass:[NSString class]] && [value length] > 0; }

/// Whether @a value is left out, or an array of names.
static BOOL UDIsNames(id value) {
    if (value == nil) return YES;
    if (![value isKindOfClass:[NSArray class]]) return NO;
    for (id name in value) {
        if (!UDIsString(name)) return NO;
    }
    return YES;
}

/// Whether @a value is an array of objects, each with a string at every
/// key of @a keys; else why not, in @a error.
static BOOL UDCheckObjects(id value, NSString *key, NSArray<NSString *> *keys, NSString *identifier, NSError **error) {
    if (value == nil) return YES;
    if (![value isKindOfClass:[NSArray class]]) {
        if (error) *error = UDProfileError(identifier, [NSString stringWithFormat:@"\"%@\" is no array.", key]);
        return NO;
    }
    NSUInteger index = 0;
    for (id object in value) {
        if (![object isKindOfClass:[NSDictionary class]]) {
            if (error) *error = UDProfileError(identifier, [NSString stringWithFormat:@"\"%@\"[%lu] is no object.", key, (unsigned long)index]);
            return NO;
        }
        for (NSString *required in keys) {
            if (!UDIsString(object[required])) {
                if (error) *error = UDProfileError(identifier, [NSString stringWithFormat:@"\"%@\"[%lu] has no \"%@\".",
                                                                key, (unsigned long)index, required]);
                return NO;
            }
        }
        index++;
    }
    return YES;
}

typedef struct {
    const char *identifier;
    const char *json;
} UDBuiltInProfile;

static const UDBuiltInProfile UDBuiltInProfiles[] = {
#include "UDGameProfiles.inc"
};

/// The object at @a key ("fileSystem", "assets") of the built-in profile
/// @a identifier, read from its JSON alone (a profile is being made: the
/// built-in ones may be too).
static NSDictionary *UDBuiltInObject(NSString *identifier, NSString *key) {
    for (size_t i = 0; i < sizeof(UDBuiltInProfiles) / sizeof(UDBuiltInProfiles[0]); i++) {
        if (![identifier isEqualToString:@(UDBuiltInProfiles[i].identifier)]) continue;
        NSData *json = [NSData dataWithBytes:UDBuiltInProfiles[i].json length:strlen(UDBuiltInProfiles[i].json)];
        NSDictionary *dictionary = [NSJSONSerialization JSONObjectWithData:json options:0 error:NULL];
        id object = [dictionary isKindOfClass:[NSDictionary class]] ? dictionary[key] : nil;
        return [object isKindOfClass:[NSDictionary class]] ? object : nil;
    }
    return nil;
}

- (nullable instancetype)initWithDictionary:(NSDictionary *)dictionary identifier:(NSString *)identifier error:(NSError **)error {
    if (!(self = [super init])) return nil;
    _identifier = [identifier copy];
    _dictionaryRepresentation = [dictionary copy];
    if (!UDIsString(dictionary[@"name"])) {
        if (error) *error = UDProfileError(identifier, @"it has no \"name\".");
        return nil;
    }
    _displayName = [dictionary[@"name"] copy];
    UDGame *engine = UDIsString(dictionary[@"engine"]) ? [UDGame gameWithIdentifier:dictionary[@"engine"]] : nil;
    if (engine == nil || engine.type == UDGameTypeUnknown) {
        NSArray *names = [[[UDGame allGames] valueForKey:@"identifier"] filteredArrayUsingPredicate:
                             [NSPredicate predicateWithFormat:@"SELF != 'unknown'"]];
        if (error) *error = UDProfileError(identifier, [NSString stringWithFormat:@"its \"engine\" is none of %@.",
                                                         [names componentsJoinedByString:@", "]]);
        return nil;
    }
    _engine = engine.type;
    id fileSystem = dictionary[@"fileSystem"];
    if (fileSystem != nil && ![fileSystem isKindOfClass:[NSDictionary class]]) {
        if (error) *error = UDProfileError(identifier, @"\"fileSystem\" is no object.");
        return nil;
    }
    // what it leaves out, its engine's built-in profile's (one built in has both)
    NSDictionary *engineFileSystem = UDIsString(fileSystem[@"gamedir"]) && UDIsString(fileSystem[@"pakFileExtension"])
        ? nil : UDBuiltInObject(engine.identifier, @"fileSystem");
    _defaultGameDirectory = [UDIsString(fileSystem[@"gamedir"]) ? fileSystem[@"gamedir"] : engineFileSystem[@"gamedir"] ?: @"" copy];
    _pakFileExtension = [UDIsString(fileSystem[@"pakFileExtension"]) ? fileSystem[@"pakFileExtension"]
                                                                     : engineFileSystem[@"pakFileExtension"] ?: @"" copy];
    id detect = dictionary[@"detect"];
    if (detect != nil && ![detect isKindOfClass:[NSDictionary class]]) {
        if (error) *error = UDProfileError(identifier, @"\"detect\" is no object.");
        return nil;
    }
    for (NSString *key in @[ @"gamedirs", @"pakPrefixes" ]) {
        if (!UDIsNames(detect[key])) {
            if (error) *error = UDProfileError(identifier, [NSString stringWithFormat:@"\"detect\"'s \"%@\" is no array of names.", key]);
            return nil;
        }
    }
    if (!UDCheckObjects(detect[@"files"], @"detect.files", @[], identifier, error)) return nil;
    _otherGameDirectories = [detect[@"gamedirs"] copy] ?: @[];
    _pakPrefixes = [detect[@"pakPrefixes"] copy] ?: @[];
    _pakFormat = UDIsString(detect[@"pakFormat"]) ? [detect[@"pakFormat"] copy] : nil;
    NSMutableArray<UDGameFileEntry *> *marks = [NSMutableArray array];
    for (NSDictionary *mark in detect[@"files"]) [marks addObject:[[UDGameFileEntry alloc] initWithDictionary:mark]];
    _pakMarks = marks;

    if (!UDCheckObjects(dictionary[@"declTypes"], @"declTypes", @[ @"type", @"format" ], identifier, error)
        || !UDCheckObjects(dictionary[@"declFolders"], @"declFolders", @[ @"folder", @"extension", @"type" ], identifier, error)
        || !UDCheckObjects(dictionary[@"files"], @"files", @[ @"format" ], identifier, error)) {
        return nil;
    }
    _declTypes = [dictionary[@"declTypes"] copy] ?: @[];
    _declFolders = [dictionary[@"declFolders"] copy] ?: @[];
    for (NSDictionary *folder in _declFolders) {
        if ([self formatOfDeclType:folder[@"type"]] == nil) {
            if (error) *error = UDProfileError(identifier, [NSString stringWithFormat:@"the folder %@ has decls of the type %@, which \"declTypes\" has not.",
                                                             folder[@"folder"], folder[@"type"]]);
            return nil;
        }
    }
    NSMutableArray<UDGameFileEntry *> *files = [NSMutableArray array];
    for (NSDictionary *file in dictionary[@"files"]) {
        UDGameFileEntry *entry = [[UDGameFileEntry alloc] initWithDictionary:file];
        if (entry.listed && entry.extension == nil) {
            if (error) *error = UDProfileError(identifier, [NSString stringWithFormat:@"the listed files in %@ have no \"extension\".",
                                                             entry.format]);
            return nil;
        }
        [files addObject:entry];
    }
    _files = files;

    id assets = dictionary[@"assets"];
    if (assets != nil && ![assets isKindOfClass:[NSDictionary class]]) {
        if (error) *error = UDProfileError(identifier, @"\"assets\" is no object.");
        return nil;
    }
    for (NSString *kind in assets) {
        NSDictionary *asset = assets[kind];
        if (![asset isKindOfClass:[NSDictionary class]] || !UDIsNames(asset[@"folders"]) || !UDIsNames(asset[@"extensions"])) {
            if (error) *error = UDProfileError(identifier, [NSString stringWithFormat:
                                                  @"\"assets\"' \"%@\" is no object of \"folders\" and \"extensions\", arrays of names.", kind]);
            return nil;
        }
    }
    // left out, its engine's built-in profile's
    _assets = [assets ?: UDBuiltInObject(engine.identifier, @"assets") ?: @{} copy];
    return self;
}

// ---------------------------------------------------------------------------
// MARK: - The built-in profiles
// ---------------------------------------------------------------------------

+ (NSArray<UDGameProfile *> *)builtInProfiles {
    static NSArray<UDGameProfile *> *profiles = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray *all = [NSMutableArray array];
        for (size_t i = 0; i < sizeof(UDBuiltInProfiles) / sizeof(UDBuiltInProfiles[0]); i++) {
            NSData *json = [NSData dataWithBytes:UDBuiltInProfiles[i].json length:strlen(UDBuiltInProfiles[i].json)];
            NSDictionary *dictionary = [NSJSONSerialization JSONObjectWithData:json options:0 error:NULL];
            NSError *error = nil;
            UDGameProfile *profile = [dictionary isKindOfClass:[NSDictionary class]]
                ? [[UDGameProfile alloc] initWithDictionary:dictionary identifier:@(UDBuiltInProfiles[i].identifier) error:&error] : nil;
            if (profile) [all addObject:profile];
            else NSLog(@"UDGameProfile: the built-in %s does not load: %@", UDBuiltInProfiles[i].identifier, error.localizedDescription);
        }
        profiles = all;
    });
    return profiles;
}

+ (nullable UDGameProfile *)builtInProfileWithIdentifier:(NSString *)identifier {
    for (UDGameProfile *profile in [self builtInProfiles]) {
        if ([profile.identifier isEqualToString:identifier]) return profile;
    }
    return nil;
}

+ (UDGameProfile *)builtInProfileOfGame:(UDGameType)game {
    for (UDGameProfile *profile in [self builtInProfiles]) {
        if (profile.engine == game) return profile;
    }
    return [self builtInProfileWithIdentifier:@"doom3"];
}

// ---------------------------------------------------------------------------
// MARK: - A mod's profile
// ---------------------------------------------------------------------------

+ (nullable UDGameProfile *)profileNamed:(NSString *)name inFolder:(nullable NSString *)folder error:(NSError **)error {
    return [self _profileNamed:name inFolder:folder visited:[NSMutableSet set] error:error];
}

+ (nullable UDGameProfile *)profileWithDictionary:(NSDictionary *)dictionary identifier:(NSString *)identifier
                                          inFolder:(nullable NSString *)folder error:(NSError **)error {
    return [self _profileWithDictionary:dictionary identifier:identifier inFolder:folder visited:[NSMutableSet set] error:error];
}

+ (nullable UDGameProfile *)_profileNamed:(NSString *)name inFolder:(nullable NSString *)folder
                                  visited:(NSMutableSet<NSString *> *)visited error:(NSError **)error {
    UDGameProfile *builtIn = [self builtInProfileWithIdentifier:name];
    if (builtIn) return builtIn;
    NSString *path = name.isAbsolutePath || folder.length == 0 ? name : [folder stringByAppendingPathComponent:name];
    path = path.stringByStandardizingPath;
    if (![name.pathExtension.lowercaseString isEqualToString:@"json"]) {
        NSArray *names = [[self builtInProfiles] valueForKey:@"identifier"];
        if (error) *error = UDProfileError(name, [NSString stringWithFormat:@"it is none of the built-in ones (%@) and no .json file.",
                                                   [names componentsJoinedByString:@", "]]);
        return nil;
    }
    if ([visited containsObject:path]) {
        if (error) *error = UDProfileError(name, @"it extends itself.");
        return nil;
    }
    [visited addObject:path];
    NSError *readError = nil;
    NSData *data = [NSData dataWithContentsOfFile:path options:0 error:&readError];
    if (data == nil) {
        if (error) *error = UDProfileError(name, [NSString stringWithFormat:@"%@ does not read: %@", path,
                                                   readError.localizedDescription ?: @"no such file"]);
        return nil;
    }
    NSError *jsonError = nil;
    NSDictionary *dictionary = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError];
    if (![dictionary isKindOfClass:[NSDictionary class]]) {
        if (error) *error = UDProfileError(name, [NSString stringWithFormat:@"it is no JSON object%@",
                                                   jsonError ? [@": " stringByAppendingString:jsonError.localizedDescription] : @"."]);
        return nil;
    }
    return [self _profileWithDictionary:dictionary identifier:name inFolder:path.stringByDeletingLastPathComponent
                                visited:visited error:error];
}

+ (nullable UDGameProfile *)_profileWithDictionary:(NSDictionary *)dictionary identifier:(NSString *)identifier
                                          inFolder:(nullable NSString *)folder visited:(NSMutableSet<NSString *> *)visited
                                             error:(NSError **)error {
    NSMutableDictionary *keys = [NSMutableDictionary dictionary];
    id extends = dictionary[@"extends"];
    if (extends != nil) {
        if (!UDIsString(extends)) {
            if (error) *error = UDProfileError(identifier, @"\"extends\" is no name.");
            return nil;
        }
        UDGameProfile *base = [self _profileNamed:extends inFolder:folder visited:visited error:error];
        if (base == nil) return nil;
        [keys addEntriesFromDictionary:base.dictionaryRepresentation];
    }
    // each key whole: a mod's "files" are its files, not the base's and its
    [keys addEntriesFromDictionary:dictionary];
    [keys removeObjectForKey:@"extends"];
    return [[UDGameProfile alloc] initWithDictionary:keys identifier:identifier error:error];
}

// ---------------------------------------------------------------------------
// MARK: - What it says
// ---------------------------------------------------------------------------

- (nullable NSString *)formatOfDeclType:(NSString *)type {
    for (NSDictionary *declType in _declTypes) {
        if ([declType[@"type"] caseInsensitiveCompare:type] == NSOrderedSame) return declType[@"format"];
    }
    return nil;
}

- (UDGameType)dialectOfDeclType:(NSString *)type {
    NSString *format = [self formatOfDeclType:type];
    UDGame *game = format ? [UDGame gameWithIdentifier:format] : nil;
    return game != nil && game.type != UDGameTypeUnknown ? game.type : _engine;
}

- (UDGameType)shaderDialect {
    return [self dialectOfDeclType:@"shader"];
}

- (NSArray<UDGameFileEntry *> *)fileEntriesOfPath:(NSString *)path {
    NSMutableArray *entries = [NSMutableArray array];
    for (UDGameFileEntry *entry in _files) {
        if ([entry matchesPath:path]) [entries addObject:entry];
    }
    return entries;
}

- (NSArray<NSString *> *)fileFormats {
    NSMutableOrderedSet *formats = [NSMutableOrderedSet orderedSet];
    for (UDGameFileEntry *entry in _files) [formats addObject:entry.format];
    return formats.array;
}

- (NSArray<NSString *> *)assetFoldersOfKind:(NSString *)kind {
    NSArray *folders = _assets[kind][@"folders"];
    return [folders isKindOfClass:[NSArray class]] ? folders : @[];
}

- (NSArray<NSString *> *)assetExtensionsOfKind:(NSString *)kind {
    NSArray *extensions = _assets[kind][@"extensions"];
    return [extensions isKindOfClass:[NSArray class]] ? extensions : @[];
}

// ---------------------------------------------------------------------------
// MARK: - Its paks (Pak Manager's detection)
// ---------------------------------------------------------------------------

- (BOOL)hasGameFolderNamed:(NSString *)folder {
    if (folder.length == 0) return NO;
    if ([_defaultGameDirectory caseInsensitiveCompare:folder] == NSOrderedSame) return YES;
    for (NSString *other in _otherGameDirectories) {
        if ([other caseInsensitiveCompare:folder] == NSOrderedSame) return YES;
    }
    return NO;
}

- (BOOL)hasPakExtension:(NSString *)extension {
    return extension.length > 0 && [_pakFileExtension caseInsensitiveCompare:extension] == NSOrderedSame;
}

- (BOOL)namesPak:(NSString *)fileName {
    NSString *lower = fileName.lowercaseString;
    for (NSString *prefix in _pakPrefixes) {
        if ([lower hasPrefix:prefix.lowercaseString]) return YES;
    }
    return NO;
}

- (BOOL)hasPakPrefixes {
    return _pakPrefixes.count > 0;
}

- (BOOL)isPakFormat:(NSString *)format {
    return format.length > 0 && [_pakFormat isEqualToString:format];
}

- (BOOL)marksPath:(NSString *)path {
    NSString *lower = UDGamePath(path).lowercaseString;
    for (NSDictionary *folder in _declFolders) {
        NSString *prefix = [[folder[@"folder"] lowercaseString] stringByAppendingString:@"/"];
        if ([lower hasPrefix:prefix] && [lower hasSuffix:[folder[@"extension"] lowercaseString]]) return YES;
    }
    for (UDGameFileEntry *entry in _files) {
        if (entry.folder.length > 0 && [entry matchesPath:path]) return YES;
    }
    for (UDGameFileEntry *mark in _pakMarks) {
        if ([mark matchesPath:path]) return YES;
    }
    return NO;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<UDGameProfile %@ (%@)>", _identifier, _displayName];
}

@end
