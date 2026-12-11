/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtFile.h — a file of Jedi Academy's ext_data as a game reads it: its
 * named blocks (an NPC, a saber, a vehicle, a vehicle weapon), each its
 * keys and their values, and what the game printed reading them.
 *
 * The game joins the files of a kind (the .npc files under ext_data/npcs …) and reads the
 * block an NPC, a saber or a vehicle is named by, the first of that name:
 * it walks the names (a name, its braced section skipped) and reads the one
 * it wants with its kind's ParseParms. A file here is read the same way,
 * each block as if it were the one wanted, in the game chosen: single
 * player's (jasp, OpenJK's code/game) or multiplayer's (jamp, codemp/game),
 * which read some keys differently. Single player's weapons.dat and
 * items.dat are read as it reads them: block after block, each its '{'.
 *
 * Not in the engine: the tokens as the file has them (UDConfigToken), so
 * that an editor rewrites a value, and the keys' descriptions
 * (UDExtKey: what each value is, from the game's own tables and comments).
 */

#import <Foundation/Foundation.h>
#import "UDConfigText.h"

NS_ASSUME_NONNULL_BEGIN

/// What a file holds, by where the game looks for it.
typedef NS_ENUM(NSInteger, UDExtKind) {
    UDExtKindNone,
    UDExtKindNPC,               // ext_data/npcs/*.npc (NPC_LoadParms)
    UDExtKindSaber,             // ext_data/sabers/*.sab (WP_SaberLoadParms)
    UDExtKindVehicle,           // ext_data/vehicles/*.veh (BG_VehicleLoadParms)
    UDExtKindVehicleWeapon,     // ext_data/vehicles/weapons/*.vwp (BG_VehWeaponLoadParms)
    UDExtKindWeapons,           // ext_data/weapons.dat, single player's (WP_LoadWeaponParms)
    UDExtKindItems,             // ext_data/items.dat, single player's (IT_LoadItemParms)
};

/// Which game reads it: single player's, multiplayer's, or both.
typedef NS_OPTIONS(NSUInteger, UDExtGame) {
    UDExtGameSinglePlayer = 1 << 0,
    UDExtGameMultiplayer = 1 << 1,
    UDExtGameBoth = UDExtGameSinglePlayer | UDExtGameMultiplayer,
};

/// What a value is, as the game reads it (the vehicles' vehFieldType_t,
/// and what the other readers look a value up as).
typedef NS_ENUM(NSInteger, UDExtValueKind) {
    UDExtValueInt,
    UDExtValueFloat,
    UDExtValueBool,             // a number, not 0 true
    UDExtValueString,
    UDExtValueVector,           // three numbers in one token ("0 0 1")
    UDExtValueVehicleType,      // VehicleTable's VH_ names
    UDExtValueAnim,             // animTable's names
    UDExtValueVehicleWeapon,    // a .vwp block's name
    UDExtValueModel,            // a model's path
    UDExtValueEffect,           // an effect (effects/<name>.efx)
    UDExtValueShader,           // a shader, or an image
    UDExtValueSound,            // a sound file
    UDExtValueNPC,              // an .npc block's name
    UDExtValueVehicleModel,     // models/players/<name>/model.glm
    UDExtValueSkins,            // a model's skins, '|' between them
    UDExtValueBone,             // a bone or a tag of the model
    UDExtValueSaberType,        // saberTable's SABER_ names
    UDExtValueSaberColor,       // TranslateSaberColor's names
    UDExtValueSaberStyle,       // TranslateSaberStyle's names
    UDExtValueSaberMove,        // saberMoveTable's LS_ names
    UDExtValueForcePower,       // FPTable's FP_ names
    UDExtValueSkin,             // a skin file
    UDExtValueSaber,            // a .sab block's name
    UDExtValuePlayerModel,      // models/players/<name>
    UDExtValueSurfaces,         // a model's surfaces, ',' between them
    UDExtValueRGBA,             // four numbers, or a name of random colours
    UDExtValueTeam,             // TeamTable's TEAM_ names
    UDExtValueClass,            // ClassTable's CLASS_ names
    UDExtValueRank,             // TranslateRankName's names
    UDExtValueWeapon,           // WPTable's WP_ names
    UDExtValueMoveType,         // MoveTypeNameToEnum's names
    UDExtValueSoundSet,         // sound/chars/<name>
    UDExtValueName,             // one of the key's own names
    UDExtValueTriple,           // three numbers, a token each
    UDExtValueNameList,         // the key's own names, '|' between them
    UDExtValueForcePowerLevels, // force powers, each ",<level>" after it, '|' between them
    UDExtValueSiegeClass,       // a siege class's name (its .scl's ClassInfo name)
    UDExtValueSiegeTeam,        // a siege team's name (its .team's name)
    UDExtValueIgnored,          // read, not used
};

/// A key a block may have, as the game reads it.
@interface UDExtKey : NSObject
@property (nonatomic, readonly, copy) NSString *name;
/// Its values, in order (one for the vehicles' fields).
@property (nonatomic, readonly) NSArray<NSNumber *> *valueKinds;
@property (nonatomic, readonly) UDExtValueKind valueKind;
/// What the game's sources say of it ("" for nothing).
@property (nonatomic, readonly, copy) NSString *summary;
/// The games that read it.
@property (nonatomic, readonly) UDExtGame games;
/// The names its value is one of (VehicleTable's, animTable's), nil for any.
@property (nonatomic, readonly, nullable) NSArray<NSString *> *names;
/// Its values as they are written: "<number>", "<x y z>", "<saber>" …
@property (nonatomic, readonly, copy) NSString *syntax;
/// How many tokens its value is written in: three for a triple, four for
/// an RGBA, else one a value kind.
@property (nonatomic, readonly) NSUInteger partCount;
/// What its token at @a part is (a triple's and an RGBA's numbers: a
/// float, an RGBA's first: an RGBA).
- (UDExtValueKind)valueKindOfPart:(NSUInteger)part;
/// What a value of @a kind is, as it is written ("<number>", "<saber>" …).
+ (NSString *)syntaxOfValueKind:(UDExtValueKind)kind;
@end

/// A key as a block has it: its token, its values' (as many as were read),
/// and what it is (nil where the game does not know it).
@interface UDExtEntry : NSObject
@property (nonatomic, readonly) UDConfigToken *keyToken;
@property (nonatomic, readonly) NSArray<UDConfigToken *> *valueTokens;
@property (nonatomic, readonly, nullable) UDExtKey *key;
/// The first value's text, "" for none.
@property (nonatomic, readonly, copy) NSString *value;
@end

/// A named block as the file has it. weapons.dat's and items.dat's have no
/// name of their own: their name token is their '{', their name the value
/// of the key that says what they are of (weapontype, ammo, itemname), ""
/// where none does.
@interface UDExtBlock : NSObject
@property (nonatomic, readonly) UDConfigToken *nameToken;
@property (nonatomic, readonly, copy) NSString *name;
/// Its '{', nil where the name has none after it.
@property (nonatomic, readonly, nullable) UDConfigToken *openToken;
/// Its '}', nil where the file ends in it.
@property (nonatomic, readonly, nullable) UDConfigToken *closeToken;
/// Its keys, in order.
@property (nonatomic, readonly) NSArray<UDExtEntry *> *entries;
/// From its name to its '}' (or as far as the game skipped).
@property (nonatomic, readonly) NSRange range;
/// Whether its kind's reader takes it (ParseParms' qtrue, its index).
@property (nonatomic, readonly) BOOL isValid;
/// What the game printed reading it.
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;
/// Its last entry of @a key (case ignored), nil for none.
- (nullable UDExtEntry *)entryNamed:(NSString *)key;
@end

@interface UDExtFile : NSObject

/// The kind of the file at @a path (in a game's folder: ext_data/…, with
/// its extension), UDExtKindNone for none.
+ (UDExtKind)kindOfPath:(NSString *)path;
/// The games that read @a kind's files.
+ (UDExtGame)gamesOfKind:(UDExtKind)kind;
/// The keys @a game reads in @a kind's blocks, in the game's order.
+ (NSArray<UDExtKey *> *)keysOfKind:(UDExtKind)kind game:(UDExtGame)game;
/// The names a value of @a kind is one of in @a game (animTable's,
/// VehicleTable's), nil for any.
+ (nullable NSArray<NSString *> *)namesOfValueKind:(UDExtValueKind)kind game:(UDExtGame)game;
/// @a kind's key @a name in @a game (case ignored), nil for none.
+ (nullable UDExtKey *)keyNamed:(NSString *)name ofKind:(UDExtKind)kind game:(UDExtGame)game;

/// @a text (the file named @a name, a @a kind's) read as @a game reads it
/// (one game: single player's or multiplayer's).
+ (instancetype)fileOfText:(NSData *)text kind:(UDExtKind)kind game:(UDExtGame)game name:(NSString *)name;

@property (nonatomic, readonly) UDExtKind kind;
@property (nonatomic, readonly) UDExtGame game;
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly) NSData *text;
/// Its blocks, in order.
@property (nonatomic, readonly) NSArray<UDExtBlock *> *blocks;
/// Its first block named @a name (case ignored, as the game finds it).
- (nullable UDExtBlock *)blockNamed:(NSString *)name;
/// What the game printed reading its blocks.
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;

@end

NS_ASSUME_NONNULL_END
