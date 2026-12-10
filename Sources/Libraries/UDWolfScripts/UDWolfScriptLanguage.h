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

/// MAX_SCRIPT_EVENTS: a block's events.
@property (nonatomic, readonly) int maxEvents;
/// AICAST_MAX_SCRIPT_STACK_ITEMS, G_MAX_SCRIPT_STACK_ITEMS: an event's actions.
@property (nonatomic, readonly) int maxStackItems;

@end

NS_ASSUME_NONNULL_END
