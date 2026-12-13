/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfMap.m — CM_LoadMap's header checks and CMod_LoadEntityString
 * (cm_load.c), G_ParseSpawnVars and G_ParseField's lookup (g_spawn.c),
 * iortcw's, ported.
 */

#import "UDWolfMap.h"
#import "UDQShared.h"

/// BSP_IDENT ("IBSP"), BSP_VERSION, LUMP_ENTITIES, HEADER_LUMPS (qfiles.h).
static const int UDWolfBSPIdent = ('P' << 24) + ('S' << 16) + ('B' << 8) + 'I';
static const int UDWolfBSPVersion = 47;
static const int UDWolfHeaderLumps = 17;
/// MAX_SPAWN_VARS (g_local.h).
static const int UDWolfMaxSpawnVars = 64;

@interface UDWolfMapEntity ()
@property (nonatomic, readwrite) NSMutableArray<NSString *> *mutableKeys;
@property (nonatomic, readwrite) NSMutableArray<NSString *> *mutableValues;
@end

@implementation UDWolfMapEntity

- (NSArray<NSString *> *)keys {
    return self.mutableKeys;
}

- (NSArray<NSString *> *)values {
    return self.mutableValues;
}

- (NSString *)valueOfField:(NSString *)key {
    // G_SpawnGEntityFromSpawnVars: G_ParseField for each pair in turn
    NSString *value = nil;
    for (NSUInteger i = 0; i < self.mutableKeys.count; i++) {
        if ([self.mutableKeys[i] caseInsensitiveCompare:key] == NSOrderedSame) value = self.mutableValues[i];
    }
    return value;
}

- (NSString *)classname {
    return [self valueOfField:@"classname"] ?: @"";
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@ %@", self.classname, [NSDictionary dictionaryWithObjects:self.mutableValues forKeys:self.mutableKeys]];
}

@end

@interface UDWolfMap ()
@property (nonatomic, readwrite) NSMutableArray<UDWolfMapEntity *> *mutableEntities;
@property (nonatomic, readwrite, copy, nullable) NSString *problem;
@end

static int UDWolfLittleLong(const unsigned char *p) {
    return (int)((unsigned)p[0] | (unsigned)p[1] << 8 | (unsigned)p[2] << 16 | (unsigned)p[3] << 24);
}

static NSString *UDWolfString(const char *token) {
    return [[NSString alloc] initWithCString:token encoding:NSISOLatin1StringEncoding] ?: @"";
}

@implementation UDWolfMap

+ (instancetype)mapOfData:(NSData *)data problem:(NSString **)problem {
    const unsigned char *bytes = data.bytes;
    NSUInteger headerSize = 8 + 8 * (NSUInteger)UDWolfHeaderLumps;
    if (data.length < headerSize) {
        if (problem) *problem = @"CM_LoadMap: the file is too short to be a map";
        return nil;
    }
    int version = UDWolfLittleLong(bytes + 4);
    if (UDWolfLittleLong(bytes) != UDWolfBSPIdent || version != UDWolfBSPVersion) {
        if (problem) *problem = [NSString stringWithFormat:@"CM_LoadMap: has wrong version number (%i should be %i)", version, UDWolfBSPVersion];
        return nil;
    }
    int offset = UDWolfLittleLong(bytes + 8), length = UDWolfLittleLong(bytes + 12);
    if (offset < 0 || length < 0 || (NSUInteger)offset + (NSUInteger)length > data.length) {
        if (problem) *problem = @"CM_LoadMap: the entity lump is outside the file";
        return nil;
    }
    return [self mapOfEntityText:[data subdataWithRange:NSMakeRange((NSUInteger)offset, (NSUInteger)length)]];
}

+ (instancetype)mapOfEntityText:(NSData *)text {
    UDWolfMap *map = [[UDWolfMap alloc] init];
    map.mutableEntities = [NSMutableArray array];
    // the lump, NUL-terminated as the hunk copy is read (COM_Parse stops at the first NUL)
    NSMutableData *terminated = [text mutableCopy];
    [terminated appendBytes:"" length:1];
    const char *p = terminated.bytes;
    char token[UD_MAX_TOKEN_CHARS], key[UD_MAX_TOKEN_CHARS];
    // G_SpawnEntitiesFromString: while ( G_ParseSpawnVars() ) …
    while (1) {
        // trap_GetEntityToken: COM_Parse; false at the end with nothing read
        UD_COM_Parse(NULL, &p, token);
        if (!p && !token[0]) break;
        if (token[0] != '{') {
            map.problem = [NSString stringWithFormat:@"G_ParseSpawnVars: found %s when expecting {", token];
            break;
        }
        UDWolfMapEntity *entity = [[UDWolfMapEntity alloc] init];
        entity.mutableKeys = [NSMutableArray array];
        entity.mutableValues = [NSMutableArray array];
        BOOL closed = NO;
        while (1) {
            UD_COM_Parse(NULL, &p, key);
            if (!p && !key[0]) {
                map.problem = @"G_ParseSpawnVars: EOF without closing brace";
                break;
            }
            if (key[0] == '}') {
                closed = YES;
                break;
            }
            UD_COM_Parse(NULL, &p, token);
            if (!p && !token[0]) {
                map.problem = @"G_ParseSpawnVars: EOF without closing brace";
                break;
            }
            if (token[0] == '}') {
                map.problem = @"G_ParseSpawnVars: closing brace without data";
                break;
            }
            if ((int)entity.mutableKeys.count == UDWolfMaxSpawnVars) {
                map.problem = @"G_ParseSpawnVars: MAX_SPAWN_VARS";
                break;
            }
            [entity.mutableKeys addObject:UDWolfString(key)];
            [entity.mutableValues addObject:UDWolfString(token)];
        }
        if (!closed) break;
        [map.mutableEntities addObject:entity];
    }
    return map;
}

- (NSArray<UDWolfMapEntity *> *)entities {
    return self.mutableEntities;
}

- (NSArray<NSString *> *)namesOfField:(NSString *)field {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (UDWolfMapEntity *entity in self.mutableEntities) {
        NSString *name = [entity valueOfField:field];
        if (name.length == 0 || [seen containsObject:name.lowercaseString]) continue;
        [seen addObject:name.lowercaseString];
        [names addObject:name];
    }
    return names;
}

- (NSArray<UDWolfMapEntity *> *)entitiesWithField:(NSString *)field named:(NSString *)name {
    NSMutableArray<UDWolfMapEntity *> *found = [NSMutableArray array];
    for (UDWolfMapEntity *entity in self.mutableEntities) {
        NSString *value = [entity valueOfField:field];
        if (value && [value caseInsensitiveCompare:name] == NSOrderedSame) [found addObject:entity];
    }
    return found;
}

+ (NSString *)mapPathOfScriptPath:(NSString *)path {
    NSString *slashed = [path stringByReplacingOccurrencesOfString:@"\\" withString:@"/"];
    NSArray<NSString *> *parts = slashed.pathComponents;
    if (parts.count != 2 || [parts.firstObject caseInsensitiveCompare:@"maps"] != NSOrderedSame) return nil;
    NSString *map = parts.lastObject.stringByDeletingPathExtension;
    // multiplayer's checkpoint games read maps/<map>_cp.script (G_Script_ScriptLoad)
    if ([map.lowercaseString hasPrefix:@"mp_"] && [map.lowercaseString hasSuffix:@"_cp"]) map = [map substringToIndex:map.length - 3];
    return [NSString stringWithFormat:@"maps/%@.bsp", map];
}

+ (NSString *)AIScriptPathOfMapPath:(NSString *)mapPath {
    return [mapPath.stringByDeletingPathExtension stringByAppendingPathExtension:@"ai"];
}

+ (BOOL)isMapPath:(NSString *)path {
    return [path.lowercaseString hasSuffix:@".bsp"];
}

@end
