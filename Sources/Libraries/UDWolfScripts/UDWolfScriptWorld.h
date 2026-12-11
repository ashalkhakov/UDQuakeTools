/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfScriptWorld.h — what a Return to Castle Wolfenstein script's
 * actions name, as the game finds it when they run (iortcw): the map's
 * entities and AI characters, the characters' animations (their models'
 * wolfanim.cfg), the sound scripts, the game's files. And what the game
 * says running each action of a script there: the action functions' G_Error
 * and G_Printf, and what they do without a word (a name that finds
 * nothing, a number read as 0).
 */

#import <Foundation/Foundation.h>
#import "UDWolfScript.h"
#import "UDWolfMap.h"
#import "UDWolfSoundScripts.h"

NS_ASSUME_NONNULL_BEGIN

/// A model's animation config, models/players/<model>/wolfanim.cfg, as
/// BG_AnimParseAnimConfig reads it.
@interface UDWolfAnimationConfig : NSObject
+ (instancetype)configOfText:(NSData *)text;
/// Where the game reads @a model's: models/players/<model>/wolfanim.cfg.
+ (NSString *)pathOfModel:(NSString *)model;
/// Its "version" (0 for none): a version 2 or later names its animations,
/// an earlier one has animStrings' (and playanim reads it another way).
@property (nonatomic, readonly) int version;
/// Its animations' names, lowercased, in its order.
@property (nonatomic, readonly) NSArray<NSString *> *names;
/// Where the animation @a name (case ignored) is named in the text, its
/// name's first byte (the first of that name); NSNotFound for none.
- (NSUInteger)locationOfAnimationNamed:(NSString *)name;
/// What the parse stops at (BG_AnimParseError), nil for nothing.
@property (nonatomic, readonly, copy, nullable) NSString *problem;
@end

@interface UDWolfScriptWorld : NSObject

/// A world of what is known: the game's @a files, its map's entities
/// (@a map), its sound scripts, its AI script (@a aiScript, for the
/// characters' names when there is no map); nil for what is not.
- (instancetype)initWithFiles:(nullable id<UDWolfGameFiles>)files
                          map:(nullable UDWolfMap *)map
                 soundScripts:(nullable UDWolfSoundScripts *)soundScripts
                     aiScript:(nullable UDWolfScript *)aiScript;

@property (nonatomic, readonly, nullable) id<UDWolfGameFiles> files;
@property (nonatomic, readonly, nullable) UDWolfMap *map;
@property (nonatomic, readonly, nullable) UDWolfSoundScripts *soundScripts;
@property (nonatomic, readonly, nullable) UDWolfScript *aiScript;

/// The AI characters' names (the map's ai_* entities' ainames, else the AI
/// script's blocks), "player" with them; nil where neither is known.
@property (nonatomic, readonly, nullable) NSArray<NSString *> *castNames;
/// Whether a character is named @a name, as AICast_FindEntityForName finds
/// one (strcmp: case counts); YES where the characters are not known.
- (BOOL)hasCastNamed:(NSString *)name;
/// Whether the game runs @a language's block @a name: a character's (its
/// ainame, case ignored), an entity's (its scriptname); YES where the map
/// is not known.
- (BOOL)runsBlockNamed:(NSString *)name language:(UDWolfScriptLanguage *)language;
/// Whether an entity's @a field (targetname, scriptname) is @a name (case
/// ignored, as G_Find), of @a classname where one is given; YES where the
/// map is not known.
- (BOOL)hasEntityWithField:(NSString *)field named:(NSString *)name classname:(nullable NSString *)classname;
/// Whether the game has the file @a path; YES where its files are not known.
- (BOOL)hasFile:(NSString *)path;
/// Whether the game has the sound @a path (one without an extension a .wav
/// or an .ogg, as its codecs find it); YES where its files are not known.
- (BOOL)hasSoundFile:(NSString *)path;
/// Whether something is named @a value where @a param looks (a character,
/// an entity's field: UDWolfScriptParam's namesCharacter, entityFields);
/// YES for a param that names neither, and where they are not known.
- (BOOL)hasValue:(NSString *)value namedBy:(UDWolfScriptParam *)param;

/// The model the character @a ainame has: its entity's "skin" (else its
/// class's default) up to its "/"; nil where it is not known.
- (nullable NSString *)modelOfCast:(NSString *)ainame language:(UDWolfScriptLanguage *)language;
/// That model's animation config, nil where there is none (each read once).
- (nullable UDWolfAnimationConfig *)animationsOfModel:(NSString *)model;

@end

@interface UDWolfScript (UDWorld)
/// What the game says running @a world's actions of the blocks it reads,
/// in the text's order: warnings (UDConfigProblem's error NO), "When this
/// runs, the game stops: …" for its G_Error.
- (NSArray<UDConfigProblem *> *)problemsInWorld:(UDWolfScriptWorld *)world;
@end

@interface UDWolfScriptAction (UDWorld)
/// Its params as the action reads them: the line's tokens joined in the
/// parser's buffer (a token with a blank quoted), as much as @a language
/// keeps (maxParamsLength), read again token by token (COM_ParseExt).
- (NSArray<NSString *> *)paramsReadIn:(UDWolfScriptLanguage *)language;
/// The joined params, and whether the buffer cut them.
- (NSString *)paramsTextIn:(UDWolfScriptLanguage *)language cut:(nullable BOOL *)cut;
@end

NS_ASSUME_NONNULL_END
