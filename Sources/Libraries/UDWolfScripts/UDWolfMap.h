/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfMap.h — a Return to Castle Wolfenstein map's entities as the game
 * spawns them (iortcw): the .bsp's entity lump (CMod_LoadEntityString),
 * read pair by pair as G_ParseSpawnVars reads it, each entity's fields as
 * G_ParseField sets them. What its scripts name: the markers (targetname),
 * the AI characters (ainame), the scripted entities (scriptname).
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// An entity's spawn vars, in the order the lump has them.
@interface UDWolfMapEntity : NSObject
@property (nonatomic, readonly) NSArray<NSString *> *keys;
@property (nonatomic, readonly) NSArray<NSString *> *values;
/// The value G_ParseField leaves in the field @a key names (case ignored):
/// the last pair's; nil for none.
- (nullable NSString *)valueOfField:(NSString *)key;
@property (nonatomic, readonly, copy) NSString *classname;
@end

@interface UDWolfMap : NSObject

/// The map @a data (a .bsp) has; nil and why where it is no BSP the game
/// loads (CM_LoadMap's ident and version).
+ (nullable instancetype)mapOfData:(NSData *)data problem:(NSString *_Nullable *_Nullable)problem;
/// The map an entity lump's text describes.
+ (instancetype)mapOfEntityText:(NSData *)text;

/// The entities as far as G_ParseSpawnVars reads them.
@property (nonatomic, readonly) NSArray<UDWolfMapEntity *> *entities;
/// What G_ParseSpawnVars stops at (its G_Error), nil where it reads them all.
@property (nonatomic, readonly, copy, nullable) NSString *problem;

/// The values of @a field (targetname, ainame, scriptname) the entities
/// have, each once (case ignored), in the lump's order.
- (NSArray<NSString *> *)namesOfField:(NSString *)field;
/// The entities whose @a field is @a name (case ignored, as G_Find's
/// Q_stricmp and AICast_FindEntityForName compare).
- (NSArray<UDWolfMapEntity *> *)entitiesWithField:(NSString *)field named:(NSString *)name;

/// Where the game loads the map a script at @a path is of: maps/<map>.bsp
/// (a map's .ai and .script are named for it, a multiplayer checkpoint
/// game's <map>_cp.script too); nil for a path not under maps/.
+ (nullable NSString *)mapPathOfScriptPath:(NSString *)path;
/// The AI script of the map at @a mapPath (maps/<map>.bsp): maps/<map>.ai.
+ (NSString *)AIScriptPathOfMapPath:(NSString *)mapPath;
/// Whether @a path is a map's (a .bsp).
+ (BOOL)isMapPath:(NSString *)path;

@end

NS_ASSUME_NONNULL_END
