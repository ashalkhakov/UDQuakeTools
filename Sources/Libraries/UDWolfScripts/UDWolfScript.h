/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfScript.h — a Return to Castle Wolfenstein script (a map's .ai or
 * .script) as its parser reads it: AICast_ScriptParse, G_Script_ScriptParse
 * (iortcw). The engine reads the file once for each AI character or
 * scripted entity, finding the block of its name and skipping the others;
 * here the file is read so for each name it has (and for none), each block
 * of a name with its events and their actions, and what the game stops at
 * (G_Error's message) a problem where it stops.
 *
 *     name { event params { action params … } … } …
 */

#import <Foundation/Foundation.h>
#import "UDWolfScriptLanguage.h"
#import "UDConfigText.h"

NS_ASSUME_NONNULL_BEGIN

/// An action as its event's stack has it: its name and its params (one
/// line's tokens).
@interface UDWolfScriptAction : NSObject
@property (nonatomic, readonly) UDConfigToken *name;
@property (nonatomic, readonly) NSArray<UDConfigToken *> *params;
@property (nonatomic, readonly) UDWolfScriptWord *word;
/// From its name to its last param.
@property (nonatomic, readonly) NSRange range;
@end

/// An event: its name, its params (the tokens before its "{", joined by
/// spaces as the engine keeps them), its actions.
@interface UDWolfScriptEvent : NSObject
@property (nonatomic, readonly) UDConfigToken *name;
@property (nonatomic, readonly) UDWolfScriptWord *word;
@property (nonatomic, readonly) NSArray<UDConfigToken *> *params;
/// The params as the event holds them ("" for none).
@property (nonatomic, readonly, copy) NSString *paramsText;
/// Its "{" and "}"; nil where the parse stopped before them.
@property (nonatomic, readonly, nullable) UDConfigToken *open;
@property (nonatomic, readonly, nullable) UDConfigToken *close;
@property (nonatomic, readonly) NSArray<UDWolfScriptAction *> *actions;
/// From its name to its "}" (or as far as it was read).
@property (nonatomic, readonly) NSRange range;
@end

/// A character's or entity's block.
@interface UDWolfScriptBlock : NSObject
@property (nonatomic, readonly) UDConfigToken *name;
@property (nonatomic, readonly, nullable) UDConfigToken *open;
@property (nonatomic, readonly, nullable) UDConfigToken *close;
/// Whether the game reads it: the first block of its name (case ignored);
/// a later one is never reached.
@property (nonatomic, readonly, getter=isRead) BOOL read;
/// Its events, as far as the parse of its name went (none for a block not
/// read).
@property (nonatomic, readonly) NSArray<UDWolfScriptEvent *> *events;
/// An AI's "attributes" blocks' names and values, in pairs (name, value).
@property (nonatomic, readonly) NSArray<UDConfigToken *> *attributes;
/// From its name to its "}" (or as far as the file was read).
@property (nonatomic, readonly) NSRange range;
@end

@interface UDWolfScript : NSObject

/// @a text (the file named @a name) read by @a language's parser.
+ (instancetype)scriptOfText:(NSData *)text language:(UDWolfScriptLanguage *)language name:(NSString *)name;

@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly) UDWolfScriptLanguage *language;
/// The blocks, in order, as far as the file reads.
@property (nonatomic, readonly) NSArray<UDWolfScriptBlock *> *blocks;
/// Where the game stops (each once, in the file's order), and the blocks it
/// never reaches.
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;

/// The block the game reads for @a name (case ignored), nil for none.
- (nullable UDWolfScriptBlock *)blockNamed:(NSString *)name;
/// The event of @a block the game runs for the event @a eventName with
/// @a params (AICast_ScriptEvent, G_Script_ScriptEvent): the first of that
/// event whose params are none or @a params, case ignored
/// (EventMatch_StringEqual).
- (nullable UDWolfScriptEvent *)eventOfBlock:(UDWolfScriptBlock *)block named:(NSString *)eventName params:(NSString *)params;

/// The block, the event, the action at @a location (in its range), nil for none.
- (nullable UDWolfScriptBlock *)blockAt:(NSUInteger)location;
- (nullable UDWolfScriptEvent *)eventAt:(NSUInteger)location;
- (nullable UDWolfScriptAction *)actionAt:(NSUInteger)location;

@end

NS_ASSUME_NONNULL_END
