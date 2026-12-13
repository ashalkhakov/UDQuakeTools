/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtFile.h — a file of Jedi Academy's ext_data as a game reads it: its
 * named blocks (an NPC, a saber, a vehicle, a vehicle weapon), each its
 * keys and their values, and what reading them gave.
 *
 * A game joins the files of a kind (the .npc files under ext_data/npcs …)
 * and wants a block by its name, the first of that name: it walks the
 * names (a name, its braced section passed over) and reads the one it
 * wants. A file here is walked the same way and each block read as if it
 * were the one wanted, in the game chosen: single player's or
 * multiplayer's, which read some keys differently. Single player's
 * weapons.dat and items.dat are read as it reads them: block after block,
 * each a '{' (docs/specs/jka/extdata.md).
 *
 * Kept beside what the game takes: the tokens as the file has them
 * (UDConfigToken), so that an editor rewrites a value, and the keys'
 * descriptions (UDExtKey, from Data/extdata.json).
 */

#import <Foundation/Foundation.h>
#import "UDConfigText.h"

NS_ASSUME_NONNULL_BEGIN

/// What a file holds, by where the game looks for it.
typedef NS_ENUM(NSInteger, UDExtKind) {
    UDExtKindNone,
    UDExtKindNPC,               // ext_data/npcs/*.npc
    UDExtKindSaber,             // ext_data/sabers/*.sab
    UDExtKindVehicle,           // ext_data/vehicles/*.veh
    UDExtKindVehicleWeapon,     // ext_data/vehicles/weapons/*.vwp
    UDExtKindWeapons,           // ext_data/weapons.dat, single player's
    UDExtKindItems,             // ext_data/items.dat, single player's
};

/// Which game reads it: single player's, multiplayer's, or both.
typedef NS_OPTIONS(NSUInteger, UDExtGame) {
    UDExtGameSinglePlayer = 1 << 0,
    UDExtGameMultiplayer = 1 << 1,
    UDExtGameBoth = UDExtGameSinglePlayer | UDExtGameMultiplayer,
};

/// What a value is, as the game reads it (Data/extdata.json's valueKinds,
/// in their order: from VehicleType on, a name).
typedef NS_ENUM(NSInteger, UDExtValueKind) {
    UDExtValueInt,
    UDExtValueFloat,
    UDExtValueBool,             // a number, not 0 true
    UDExtValueString,
    UDExtValueVector,           // three numbers in one token ("0 0 1")
    UDExtValueVehicleType,      // the vehicle types' VH_ names
    UDExtValueAnim,             // an animation's name
    UDExtValueVehicleWeapon,    // a .vwp block's name
    UDExtValueModel,            // a model's path
    UDExtValueEffect,           // an effect (effects/<name>.efx)
    UDExtValueShader,           // a shader, or an image
    UDExtValueSound,            // a sound file
    UDExtValueNPC,              // an .npc block's name
    UDExtValueVehicleModel,     // models/players/<name>/model.glm
    UDExtValueSkins,            // a model's skins, '|' between them
    UDExtValueBone,             // a bone or a tag of the model
    UDExtValueSaberType,        // the saber types' SABER_ names
    UDExtValueSaberColor,       // a blade colour's name
    UDExtValueSaberStyle,       // a saber style's name
    UDExtValueSaberMove,        // a saber move's LS_ name
    UDExtValueForcePower,       // a force power's FP_ name
    UDExtValueSkin,             // a skin file
    UDExtValueSaber,            // a .sab block's name
    UDExtValuePlayerModel,      // models/players/<name>
    UDExtValueSurfaces,         // a model's surfaces, ',' between them
    UDExtValueRGBA,             // four numbers, or a name of random colours
    UDExtValueTeam,             // an NPC team's name
    UDExtValueClass,            // an NPC class's CLASS_ name
    UDExtValueRank,             // a rank's name
    UDExtValueWeapon,           // a weapon's WP_ name
    UDExtValueMoveType,         // a move type's name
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
/// What it is (the data's description, "" for none).
@property (nonatomic, readonly, copy) NSString *summary;
/// The games that read it.
@property (nonatomic, readonly) UDExtGame games;
/// The names its value is one of (its table's), nil for any.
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
/// Whether a value of @a kind is a list, its names between '|'s.
+ (BOOL)valueKindIsList:(UDExtValueKind)kind;
/// Whether @a value is one its value at @a part is read as (a whole
/// number, a number); why not in @a problem.
- (BOOL)takesValue:(NSString *)value part:(NSUInteger)part problem:(NSString *_Nullable *_Nullable)problem;
/// Which game alone reads it, of those that read the file (@a games):
/// "Single player only.", "Multiplayer only." (where both read the file);
/// nil where both do.
- (nullable NSString *)gameNoteAmong:(UDExtGame)games;
@end

/// A key as a block has it: its token, its values' (as many as were read),
/// and what it is (nil where the game does not know it).
@interface UDExtEntry : NSObject
@property (nonatomic, readonly) UDConfigToken *keyToken;
@property (nonatomic, readonly) NSArray<UDConfigToken *> *valueTokens;
@property (nonatomic, readonly, nullable) UDExtKey *key;
/// The first value's text, "" for none.
@property (nonatomic, readonly, copy) NSString *value;
/// Its value at @a part as the game reads it (a quoted token's text
/// without its quotes), "" where it has none.
- (NSString *)valueOfPart:(NSUInteger)part;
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
/// Whether the game takes it.
@property (nonatomic, readonly) BOOL isValid;
/// What reading it gave.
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
/// The names a value of @a kind is one of in @a game (the animations,
/// the vehicle types …), nil for any.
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
/// What reading its blocks gave, block after block.
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;

@end

NS_ASSUME_NONNULL_END
