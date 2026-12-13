/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectDialect.h — the words of Jedi Academy's effect files as one of the
 * two games knows them (single player, multiplayer): the primitives' types,
 * the keys a primitive and its value groups take, the flags, and where the
 * games differ. Both read the same files (one effects/ folder for both).
 * The words are the data's (Data/effects.json; docs/specs/jka/effects.md).
 */

#import <Foundation/Foundation.h>

@class UDGPPlace, UDGPGroup, UDGPValue;

NS_ASSUME_NONNULL_BEGIN

/// A primitive's type (the data's primitiveTypes[].value).
typedef NS_ENUM(NSInteger, UDEffectPrimitiveType) {
    UDEffectPrimitiveNone = 0,
    UDEffectPrimitiveParticle,          ///< a sprite
    UDEffectPrimitiveLine,
    UDEffectPrimitiveTail,              ///< a comet's tail
    UDEffectPrimitiveCylinder,
    UDEffectPrimitiveEmitter,           ///< emits effects as it moves, a model with it
    UDEffectPrimitiveSound,
    UDEffectPrimitiveDecal,             ///< projected onto the world
    UDEffectPrimitiveOrientedParticle,
    UDEffectPrimitiveElectricity,
    UDEffectPrimitiveFxRunner,          ///< plays other effects
    UDEffectPrimitiveLight,
    UDEffectPrimitiveCameraShake,
    UDEffectPrimitiveScreenFlash,
};

// The flags (the data's bits): a primitive's, its value groups' (shifted into the primitive's), its spawn flags.
enum {
    UDFxLinear = 0x1, UDFxRand = 0x2, UDFxNonLinear = 0x4, UDFxWave = 0x8, UDFxClamp = 0xC,
    UDFxGenericMask = 0xF, UDFxParmMask = 0xC,
    UDFxAlphaShift = 0, UDFxRGBShift = 4, UDFxSizeShift = 8, UDFxLengthShift = 12, UDFxSize2Shift = 16,
    UDFxPaperPhysics = 0x00010000, UDFxLocalizedFlash = 0x00010000, UDFxPlayerView = 0x00010000,
    UDFxGhoul2Trace = 0x00020000, UDFxGhoul2Decals = 0x00040000,
    UDFxDepthHack = 0x00100000, UDFxRelative = 0x00200000, UDFxSetShaderTime = 0x00400000,
    UDFxExpensivePhysics = 0x00800000, UDFxAttachedModel = 0x01000000, UDFxApplyPhysics = 0x02000000,
    UDFxUseBBox = 0x04000000, UDFxUseAlpha = 0x08000000, UDFxEmitFx = 0x10000000,
    UDFxDeathRunsFx = 0x20000000, UDFxKillOnImpact = 0x40000000, UDFxImpactRunsFx = 0x80000000u,
    // lines and electricity
    UDFxTaper = 0x01000000, UDFxBranch = 0x02000000, UDFxGrow = 0x04000000,
};
enum {
    UDFxOrgOnSphere = 0x00001, UDFxAxisFromSphere = 0x00002, UDFxOrgOnCylinder = 0x00004,
    UDFxOrg2FromTrace = 0x00010, UDFxTraceImpactFx = 0x00020, UDFxOrg2IsOffset = 0x00040,
    UDFxCheapOrgCalc = 0x00100, UDFxCheapOrg2Calc = 0x00200, UDFxVelIsAbsolute = 0x00400,
    UDFxAccelIsAbsolute = 0x00800, UDFxRandRotAroundFwd = 0x01000, UDFxEvenDistribution = 0x02000,
    UDFxRGBComponentInterp = 0x04000, UDFxAffectedByWind = 0x10000, UDFxSndLessAttenuation = 0x20000,
};

/// What a primitive's list names: shaders, models, sounds, or effects
/// (emitfx, playfx, …).
typedef NS_ENUM(NSInteger, UDEffectNamesKind) {
    UDEffectNamesShaders,
    UDEffectNamesModels,
    UDEffectNamesSounds,
    UDEffectNamesEffects,
};

/// A word the effects know: a primitive's type, a key, a group, a flag.
@interface UDEffectWord : NSObject
@property (nonatomic, readonly, copy) NSString *name;
/// The word it is another name of ("shader" of "shaders"), or its own name.
@property (nonatomic, readonly, copy) NSString *canonicalName;
/// What it does, for help.
@property (nonatomic, readonly, copy) NSString *summary;
/// What its value is written as ("<min> [max]", "<flag> …"), or empty.
@property (nonatomic, readonly, copy) NSString *syntax;
/// A type's UDEffectPrimitiveType, a flag's bits; 0 otherwise.
@property (nonatomic, readonly) uint32_t value;
/// What a key is written with when it is added in @a group (a value
/// group's name, "rgb"; the primitive's type; nil at the top level): its
/// syntax's numbers 0 (a colour white), its names as the syntax names them;
/// empty for flags, added a word at a time.
- (NSString *)placeholderValueInGroup:(nullable NSString *)group;

/// How many numbers its value is written with in @a group (as
/// placeholderValueInGroup:): all it may have, and those it must
/// ("<min> [max]" 2 and 1; origin's 6 and 3; a bounding box corner's 3
/// and 3; an rgb group's start 6 and 3); 0 for a value that is not
/// numbers (a name, flags, a list).
- (NSUInteger)numberCountInGroup:(nullable NSString *)group;
- (NSUInteger)requiredNumberCountInGroup:(nullable NSString *)group;
/// @a value's numbers, numberCountInGroup: of them, "" for those not
/// written (a range's max, when it has only its min).
- (NSArray<NSString *> *)numbersOfValue:(nullable NSString *)value inGroup:(nullable NSString *)group;
/// The value @a numbers (numberCountInGroup: of them, "" for one not
/// given) are written as: the ones it must have, "0" for one not given,
/// then the rest, if any is given, each not given its required one's (a
/// range's max its min); nil when none is given.
- (nullable NSString *)valueOfNumbers:(NSArray<NSString *> *)numbers inGroup:(nullable NSString *)group;
/// The number that stands in for @a value's number at @a part where it is
/// not written: a range's max its min's (as the game reads it); nil for
/// none.
- (nullable NSString *)standInNumberAtPart:(NSUInteger)part ofValue:(nullable NSString *)value inGroup:(nullable NSString *)group;
/// @a value (nil: not written) with its number at @a part made @a number
/// ("" to leave it out): in @a written the value it is then (nil: none, as
/// valueOfNumbers:inGroup: writes it). NO, and why in @a problem, where
/// @a number is not a number atof reads all of, or @a part none of its.
- (BOOL)valueOf:(nullable NSString *)value withNumber:(NSString *)number atPart:(NSUInteger)part
        inGroup:(nullable NSString *)group written:(NSString *_Nullable *_Nonnull)written
        problem:(NSString *_Nullable *_Nullable)problem;
/// The colour at @a part (0 the least, 1 the greatest: a colour's value is
/// a range of two) of @a value: a number not written is white's (the
/// template's default), the greatest the least where it is not written.
/// NO where the value is not a colour's (six numbers).
- (BOOL)color:(float *)rgb atPart:(NSUInteger)part ofValue:(nullable NSString *)value inGroup:(nullable NSString *)group;
/// @a value with its colour at @a part made @a rgb (three numbers, to a
/// thousandth): the least white where it is not written, the greatest the
/// least; one colour, not a range of one, written as three. Nil where the
/// value is not a colour's.
- (nullable NSString *)valueOf:(nullable NSString *)value withColor:(const float *)rgb atPart:(NSUInteger)part
                       inGroup:(nullable NSString *)group;
@end

@class UDEffectDialect;

/// A word as the games know it: the first's (single player's) word, and
/// the dialects that have it.
@interface UDEffectKnownWord : NSObject
@property (nonatomic, readonly) UDEffectWord *word;
@property (nonatomic, readonly, copy) NSArray<UDEffectDialect *> *dialects;
/// What it does, and which game alone knows it where one does ("…\n\n
/// Multiplayer only.").
@property (nonatomic, readonly, copy) NSString *documentation;
@end

@interface UDEffectDialect : NSObject

+ (instancetype)singlePlayer;
+ (instancetype)multiplayer;
/// Both, single player's first.
+ (NSArray<UDEffectDialect *> *)allDialects;

@property (nonatomic, readonly, getter=isMultiplayer) BOOL multiplayer;
/// "Single player", "Multiplayer".
@property (nonatomic, readonly, copy) NSString *displayName;

/// The top level's: its pair (repeatDelay) and the primitives' types.
@property (nonatomic, readonly) NSArray<UDEffectWord *> *topLevelKeys;
@property (nonatomic, readonly) NSArray<UDEffectWord *> *primitiveTypes;
/// A primitive's pairs and groups, a group's pairs.
@property (nonatomic, readonly) NSArray<UDEffectWord *> *primitiveKeys;
@property (nonatomic, readonly) NSArray<UDEffectWord *> *primitiveGroups;
@property (nonatomic, readonly) NSArray<UDEffectWord *> *groupKeys;
/// flags, spawnFlags, a group's flags.
@property (nonatomic, readonly) NSArray<UDEffectWord *> *flags;
@property (nonatomic, readonly) NSArray<UDEffectWord *> *spawnFlags;
@property (nonatomic, readonly) NSArray<UDEffectWord *> *groupFlags;
/// materialImpact's values (multiplayer's "shellsound").
@property (nonatomic, readonly) NSArray<UDEffectWord *> *materialImpacts;
/// The words @a key's value takes, one of them a flag: a value group's
/// flags (in the group @a groupName, nil for none), spawnFlags',
/// materialImpact's, else a primitive's flags.
- (NSArray<UDEffectWord *> *)flagWordsOfKey:(NSString *)key inValueGroup:(nullable NSString *)groupName;

/// The word of @a words named @a name (case aside), or nil.
+ (nullable UDEffectWord *)word:(NSString *)name in:(NSArray<UDEffectWord *> *)words;

/// What either game takes at @a place, single player's first, each word
/// once (case ignored) with the games that know it: what a language server
/// offers and describes of an effect file read by both.
+ (NSArray<UDEffectKnownWord *> *)knownWordsAt:(UDGPPlace *)place;

/// What may be written at @a place (UDGenericParser2.h): the top level's
/// pair and types, a primitive's keys and groups, a group's keys, or the
/// flags a flags pair takes; none elsewhere.
- (NSArray<UDEffectWord *> *)wordsAt:(UDGPPlace *)place;
/// Whether @a place is a value naming effects (playfx, impactfx, deathfx,
/// emitfx).
- (BOOL)namesEffectsAt:(UDGPPlace *)place;
/// The words @a group takes: the top level's pair (not the primitives'
/// types, which are groups); a primitive's keys and value groups; a value
/// group's keys.
- (NSArray<UDEffectWord *> *)wordsOfGroup:(UDGPGroup *)group;

/// The type of @a group, a primitive's (its name: particle, light, …);
/// UDEffectPrimitiveNone for a name that is none of the dialect's.
- (UDEffectPrimitiveType)typeOfGroup:(UDGPGroup *)group;
/// The keys, value groups and lists a primitive of @a type is played
/// with in the dialect's game: those any type uses (name, count, delay,
/// origin, radius and height for orgOnSphere and orgOnCylinder, flags,
/// spawnFlags, single player's cullrange), and its own (life, velocity,
/// rgb, shaders, …), each under the name it is known by for the type (a
/// camera shake's bounce is its intensity).
- (NSArray<NSString *> *)keysReadByType:(UDEffectPrimitiveType)type;
/// Whether @a key (a name keysReadByType: gives) is one @a type is made with.
- (BOOL)type:(UDEffectPrimitiveType)type reads:(NSString *)key;
/// @a group's pair of @a key, under any of its names (vel, velocity;
/// flag, flags): the first; nil for none.
- (nullable UDGPValue *)pairOfKey:(NSString *)key inGroup:(UDGPGroup *)group;
/// A primitive's value group @a name (rgb, alpha, size, size2, length),
/// under any of its names (width, size); nil for none.
- (nullable UDGPGroup *)valueGroupNamed:(NSString *)name inPrimitive:(UDGPGroup *)primitive;

/// What a primitive's list (@a key, under any of its names) names.
- (UDEffectNamesKind)namesKindOfKey:(NSString *)key;
/// An origin's value (@a value: "x y z", or a range's six; nil, none)
/// moved by @a change (x, y, z): each corner, to a tenth.
+ (NSString *)origin:(nullable NSString *)value movedBy:(const float *)change;

/// Where the game looks for the effect a primitive names (playfx env/fire):
/// "effects/env/fire.efx".
- (NSString *)pathOfEffectNamed:(NSString *)name;
/// Where either game looks for it: each game's path, once, single
/// player's first.
+ (NSArray<NSString *> *)pathsOfEffectNamed:(NSString *)name;
/// Whether @a place is a value naming effects to either game.
+ (BOOL)namesEffectsAt:(UDGPPlace *)place;
/// The effect files' folder ("effects") and extension (".efx"), as a
/// listing of the game's files is asked for them.
+ (NSString *)effectsFolder;
+ (NSString *)effectFileExtension;
/// Whether @a path is an effect file's (an .efx).
+ (BOOL)isEffectPath:(NSString *)path;
/// The name an effect file at @a path (under effectsFolder) is played by,
/// as RegisterEffect is given it: its path under the folder, its extension
/// off ("env/fire"); nil for none.
+ (nullable NSString *)effectNameOfPath:(NSString *)path;

// What differs
/// Whether cullrange is read (single player's); multiplayer skips it.
@property (nonatomic, readonly) BOOL readsCullRange;
/// Whether bounce turns physics on (multiplayer's).
@property (nonatomic, readonly) BOOL elasticityAppliesPhysics;
/// A primitive's elasticity before its bounce (multiplayer's 0.1).
@property (nonatomic, readonly) float defaultElasticity;
/// The largest effect file the game reads (multiplayer's buffer, 65535
/// bytes); 0, any.
@property (nonatomic, readonly) NSUInteger maxFileLength;
/// "there is no effect file %@" (a format of the path): the same in both.
@property (nonatomic, readonly, copy) NSString *loadFailedFormat;

@end

NS_ASSUME_NONNULL_END
