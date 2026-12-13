/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfScriptLanguage.h — what one of Return to Castle Wolfenstein's
 * script parsers knows (iortcw): AICast_ScriptParse's (a map's .ai, its AI
 * characters'), single player's G_Script_ScriptParse (a map's .script, its
 * entities') and multiplayer's: their events and actions, in the engine's
 * order, the AI's attributes and states, and their limits.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, UDWolfScriptKind) {
    UDWolfScriptKindAI,         ///< maps/<map>.ai: AICast_ScriptParse
    UDWolfScriptKindEntity,     ///< maps/<map>.script: G_Script_ScriptParse
};

/// What an action's param names.
typedef NS_ENUM(NSInteger, UDWolfScriptParamKind) {
    UDWolfScriptParamWord,          ///< one of its words
    UDWolfScriptParamInt,           ///< a number (atoi)
    UDWolfScriptParamFloat,         ///< a number (atof)
    UDWolfScriptParamDuration,      ///< milliseconds (atoi), or one of its words
    UDWolfScriptParamText,          ///< any text
    UDWolfScriptParamTag,           ///< a tag of the parent's model
    UDWolfScriptParamAccum,         ///< an accum buffer's index
    UDWolfScriptParamCvar,          ///< a cvar's name
    UDWolfScriptParamAny,           ///< anything
    UDWolfScriptParamMarker,        ///< an entity's targetname (G_Find)
    UDWolfScriptParamCast,          ///< an AI character's ainame (AICast_FindEntityForName: case kept)
    UDWolfScriptParamTarget,        ///< an entity's targetname, else an AI's ainame
    UDWolfScriptParamScripted,      ///< an AI's ainame, else an entity's scriptname
    UDWolfScriptParamAttached,      ///< an entity's targetname, else its scriptname
    UDWolfScriptParamTrigger,       ///< the name of the other's "trigger" event
    UDWolfScriptParamItem,          ///< an item's classname or pickup name
    UDWolfScriptParamSound,         ///< a sound script's name, or a .wav
    UDWolfScriptParamMusic,         ///< a sound file
    UDWolfScriptParamCamera,        ///< cameras/<name>.camera
    UDWolfScriptParamAnimation,     ///< an animation of the character's model
    UDWolfScriptParamAnimValue,     ///< a value of the condition before it
    UDWolfScriptParamMap,           ///< a map: maps/<name>.bsp
    UDWolfScriptParamScriptFile,    ///< a map's scripts: maps/<name>.ai, .script
    UDWolfScriptParamShader,        ///< a shader's name
    UDWolfScriptParamAttribute,     ///< an AI attribute
};

/// A param of an action, as its function reads it.
@interface UDWolfScriptParam : NSObject
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly) UDWolfScriptParamKind kind;
/// The words it may be (compared with case ignored), none for none.
@property (nonatomic, readonly) NSArray<NSString *> *words;
/// What the reading says of it, nil for nothing.
@property (nonatomic, readonly, copy, nullable) NSString *summary;
@property (nonatomic, readonly, getter=isOptional) BOOL optional;
/// Whether it is the rest of the line (one value: a name, text; or, a
/// word param, any number of its words).
@property (nonatomic, readonly, getter=isRest) BOOL rest;
/// Whether it is found anywhere after the first token (strstr), not in its place.
@property (nonatomic, readonly, getter=isAnywhere) BOOL anywhere;
/// What the game says when it is not there, nil for nothing; whether that stops it (G_Error).
@property (nonatomic, readonly, copy, nullable) NSString *missingMessage;
@property (nonatomic, readonly) BOOL missingIsFatal;
/// What the game says when it names nothing (or is out of range), nil for nothing.
@property (nonatomic, readonly, copy, nullable) NSString *unknownMessage;
@property (nonatomic, readonly) BOOL unknownIsFatal;
/// Whether the game ignores a value that is none of its words.
@property (nonatomic, readonly, getter=isIgnoredWhenUnknown) BOOL ignoredWhenUnknown;
/// Its range, nil for no bound.
@property (nonatomic, readonly, nullable) NSNumber *minimum;
@property (nonatomic, readonly, nullable) NSNumber *maximum;
/// The classname the entity it names must have (gotomarker's ai_marker), nil for any.
@property (nonatomic, readonly, copy, nullable) NSString *classname;
/// What it is, in words: "an entity's targetname" …
@property (nonatomic, readonly, copy) NSString *kindDescription;
/// Whether its kind is a number's (int, float, duration, accum).
@property (nonatomic, readonly, getter=isNumeric) BOOL numeric;

// What it names, as its function finds it: the one place each kind's
// lookups are said (the reading's checks, completion, hover and
// definition ask here).
/// Whether it names an AI character by its ainame (cast, target, scripted).
@property (nonatomic, readonly) BOOL namesCharacter;
/// The fields of the map's entities it names, in the order its function
/// looks: targetname (marker, target, attached), scriptname (scripted,
/// attached); none for another.
@property (nonatomic, readonly) NSArray<NSString *> *entityFields;
/// Whether what it names runs a block of the map's scripts of its name (a
/// character's or a scripted entity's: cast, target, scripted, attached).
@property (nonatomic, readonly) BOOL namesBlock;
/// The files the game looks for when it is @a value, in its order: a
/// sound file (a .wav named; music: one without an extension a .wav, else
/// an .ogg), cameras/<name>.camera, maps/<name>.bsp, maps/<name>.ai or
/// .script (aiscriptname's, entityscriptname's); none for a param that
/// names no file (a sound script's sound among them).
- (NSArray<NSString *> *)pathsOfValue:(NSString *)value;
/// Where the files its values name are (music's sound/music, cameras/,
/// maps/), nil for a param that names none; their extensions ("" for any).
@property (nonatomic, readonly, copy, nullable) NSString *filesFolder;
@property (nonatomic, readonly) NSArray<NSString *> *filesExtensions;
/// The value that names the file at @a path, one of filesFolder's: the
/// path for music, the name without its folder and extension for the
/// others.
- (NSString *)valueOfFile:(NSString *)path;
/// Whether @a token is one of its words (case ignored).
- (BOOL)hasWord:(NSString *)token;
/// Whether @a token can be it: one of its words, a number for a number's
/// param, anything for a name's or a text's.
- (BOOL)canBe:(NSString *)token;
/// Whether @a token reads as a number (atoi, atof: a sign, then a digit or a point).
+ (BOOL)tokenIsNumber:(NSString *)token;
@end

/// An item of bg_itemlist.
@interface UDWolfItem : NSObject
@property (nonatomic, readonly, copy) NSString *classname;
/// Its pickup_name, "" for none.
@property (nonatomic, readonly, copy) NSString *pickupName;
/// Its giType: IT_WEAPON, IT_AMMO …
@property (nonatomic, readonly, copy) NSString *type;
@end

/// An event or an action, as its parser's table names it.
@interface UDWolfScriptWord : NSObject
@property (nonatomic, readonly, copy) NSString *name;
/// Its function's "syntax:" line(s), nil where it has none.
@property (nonatomic, readonly, copy, nullable) NSString *syntax;
/// What its function's comment (or its table row's) says it does, nil for
/// nothing.
@property (nonatomic, readonly, copy, nullable) NSString *summary;
/// Its index in its table (an event's eventNum).
@property (nonatomic, readonly) NSInteger index;
/// An action's params, in the order its function reads them (none for an event).
@property (nonatomic, readonly) NSArray<UDWolfScriptParam *> *params;
/// What the game always stops at when an action runs (spawncast's), nil for none.
@property (nonatomic, readonly, copy, nullable) NSString *failure;
/// The param each of an action's @a tokens is, as its function reads them
/// (an anywhere param's word wherever it is; an optional param passed over
/// for a token that cannot be it): one per token, NSNull for one it reads
/// nothing from. A rest param that is one value takes all the tokens left.
- (NSArray *)paramsOfTokens:(NSArray<NSString *> *)tokens;
/// The params the token after @a tokens can be, as paramsOfTokens would
/// read it: the next in order (and those after an optional one, up to the
/// first required one), a rest param it is in, an anywhere param not given.
- (NSArray<UDWolfScriptParam *> *)paramsAfterTokens:(NSArray<NSString *> *)tokens;
@end

@interface UDWolfScriptLanguage : NSObject

/// AICast_ScriptParse's (single player's game code; multiplayer's maps have
/// no AI scripts).
+ (instancetype)AIScripts;
/// G_Script_ScriptParse's, single player's or multiplayer's.
+ (instancetype)entityScriptsOfMultiplayer:(BOOL)multiplayer;
/// The parser that reads @a path: a .ai the AI's; a .script under maps/ an
/// entity script, multiplayer's where its map is (maps/mp_*: the
/// multiplayer game's maps are named so); nil for any other file.
+ (nullable instancetype)languageOfPath:(NSString *)path;
/// The scripts whose blocks a script at @a path triggers (trigger's
/// character or entity): its own first, then the other of its map's .ai
/// and .script.
+ (NSArray<NSString *> *)triggeredScriptPathsOfPath:(NSString *)path;

@property (nonatomic, readonly) UDWolfScriptKind kind;
@property (nonatomic, readonly, getter=isMultiplayer) BOOL multiplayer;
/// The function its errors name: "AICast_ScriptParse", "G_Script_ScriptParse".
@property (nonatomic, readonly, copy) NSString *parserName;
/// What a script of it is called in its messages: "AI script", "entity script".
@property (nonatomic, readonly, copy) NSString *displayName;

@property (nonatomic, readonly) NSArray<UDWolfScriptWord *> *events;
@property (nonatomic, readonly) NSArray<UDWolfScriptWord *> *actions;
/// The event @a name names (case ignored), as the parser's EventForString
/// finds it; nil for none.
- (nullable UDWolfScriptWord *)eventNamed:(NSString *)name;
/// The action @a name names (case ignored), as ActionForString finds it.
- (nullable UDWolfScriptWord *)actionNamed:(NSString *)name;

/// The AI's attributes (castAttributeStrings), an attributes block's
/// names; none for entities.
@property (nonatomic, readonly) NSArray<NSString *> *attributes;
/// The states a statechange event names (animStateStr); none for entities.
@property (nonatomic, readonly) NSArray<NSString *> *states;
/// The statechange event's index (its params are states), -1 for none.
@property (nonatomic, readonly) NSInteger stateChangeEvent;

/// bg_itemlist's items (index 0, none, left out).
@property (nonatomic, readonly) NSArray<UDWolfItem *> *items;
/// The item @a name names, as the script actions find one: by classname,
/// else pickup name, item by item, case ignored; nil for none.
- (nullable UDWolfItem *)itemNamed:(NSString *)name;
/// The AI characters' classnames (g_spawn.c's ai_* spawns).
@property (nonatomic, readonly) NSArray<NSString *> *characterClasses;
/// The "skin" (model/skin) a character of @a classname has when its entity
/// gives none (aiDefaults' default; case counts, as G_CallSpawn finds it),
/// nil for no character's.
- (nullable NSString *)defaultSkinOfCharacterClass:(NSString *)classname;
/// The animation conditions (animConditionsStr).
@property (nonatomic, readonly) NSArray<NSString *> *animConditions;
/// The values the condition @a condition takes (case ignored), nil where the
/// game has none (it crashes reading one) or there is no such condition.
- (nullable NSArray<NSString *> *)valuesOfAnimCondition:(NSString *)condition;

/// The number of characters of an action's params the parser keeps:
/// AICast_ScriptParse's params[MAX_QPATH] (63), G_Script_ScriptParse's
/// params[MAX_INFO_STRING] (1023).
@property (nonatomic, readonly) NSUInteger maxParamsLength;

/// MAX_SCRIPT_EVENTS: a block's events.
@property (nonatomic, readonly) int maxEvents;
/// AICAST_MAX_SCRIPT_STACK_ITEMS, G_MAX_SCRIPT_STACK_ITEMS: an event's actions.
@property (nonatomic, readonly) int maxStackItems;

@end

NS_ASSUME_NONNULL_END
