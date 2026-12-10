/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectDialect.h — what one of Jedi Academy's effects systems knows
 * (Raven's single player code/cgame/FxTemplate.cpp and FxScheduler.cpp,
 * multiplayer's codemp/client): the primitives' types, the keys a primitive
 * and its groups take, the flags, and where the two differ. Both read the
 * same files (the game's base has one effects/ for both).
 */

#import <Foundation/Foundation.h>

@class UDGPPlace, UDGPGroup, UDGPValue;

NS_ASSUME_NONNULL_BEGIN

/// EPrimType.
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

// The flags (FxPrimitives.h): a primitive's, its groups' (shifted), its spawn flags (FxScheduler.h).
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

/// The word of @a words named @a name (case aside), or nil.
+ (nullable UDEffectWord *)word:(NSString *)name in:(NSArray<UDEffectWord *> *)words;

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
/// The keys, value groups and lists CreateEffect makes a primitive of
/// @a type with, as the dialect's FxScheduler does (FX_AddParticle's
/// arguments, …): those any type is made with (name, count, delay, origin,
/// radius and height for orgOnSphere and orgOnCylinder, flags, spawnFlags,
/// single player's cullrange), and its own (life, velocity, rgb, shaders,
/// …), each under the name it is known by for the type (a camera shake's
/// bounce is its intensity).
- (NSArray<NSString *> *)keysReadByType:(UDEffectPrimitiveType)type;
/// Whether @a key (a name keysReadByType: gives) is one @a type is made with.
- (BOOL)type:(UDEffectPrimitiveType)type reads:(NSString *)key;
/// @a group's pair of @a key, under any of its names (vel, velocity;
/// flag, flags): the first, as the game's FindPair; nil for none.
- (nullable UDGPValue *)pairOfKey:(NSString *)key inGroup:(UDGPGroup *)group;
/// A primitive's value group @a name (rgb, alpha, size, size2, length),
/// under any of its names (width, size); nil for none.
- (nullable UDGPGroup *)valueGroupNamed:(NSString *)name inPrimitive:(UDGPGroup *)primitive;

/// Where the game looks for the effect a primitive names (playfx env/fire):
/// RegisterEffect's file, "effects/env/fire.efx".
- (NSString *)pathOfEffectNamed:(NSString *)name;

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
/// "Effect file load failed: %s" or "RegisterEffect: failed to load: %s"
/// (a format of the path).
@property (nonatomic, readonly, copy) NSString *loadFailedFormat;

@end

NS_ASSUME_NONNULL_END
