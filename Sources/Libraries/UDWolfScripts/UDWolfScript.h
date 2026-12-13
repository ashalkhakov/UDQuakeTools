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

/// What a script's text says of a place in it (a cursor's), as the
/// parser's tokens (COM_ParseExt: words, quoted strings, comments none; a
/// token starting with "{" or "}" a brace) up to it make it: how deep in
/// braces it is, the words before it on its line at that depth, the first
/// word of the statement whose braces it is in ("trigger" in an event's,
/// "attributes" in an AI's attributes), and the word it is in or touches.
/// Not the engine's: the engine reads a whole script; this is what an
/// editor or a language server asks of one as it is written.
@interface UDWolfScriptPlace : NSObject
/// The place at byte @a location of @a text (where a word is written).
+ (instancetype)placeAt:(NSUInteger)location inText:(NSData *)text;
/// The place of the word at (or touching) byte @a location of @a text: at
/// its start (what a word written is); at @a location where none is.
+ (instancetype)placeOfWordAt:(NSUInteger)location inText:(NSData *)text;
@property (nonatomic, readonly) NSInteger depth;
/// Whether it is in a quoted string or a comment (where nothing is offered).
@property (nonatomic, readonly) BOOL inStringOrComment;
/// The words before it on its line, at its depth (a quoted one without its quotes).
@property (nonatomic, readonly) NSArray<NSString *> *lineWords;
/// The first word of the statement whose braces it is in, "" for none.
@property (nonatomic, readonly, copy) NSString *opener;
/// The token it is in or touches, as the parser reads it (a quoted one
/// without its quotes), nil for none; its bytes (a quoted one's with them).
@property (nonatomic, readonly, copy, nullable) NSString *word;
@property (nonatomic, readonly) NSRange wordRange;

/// Whether it is in an AI's attributes block; and there, where an
/// attribute's name goes (the block's words are names and values in turn).
@property (nonatomic, readonly) BOOL isInAttributes;
@property (nonatomic, readonly) BOOL isAtAttributeName;
/// Whether its line is an event "trigger …" (an action's, in an event's braces).
@property (nonatomic, readonly) BOOL isInTrigger;
/// The action whose params it is among (its line's first word, in an
/// event's braces), nil for none.
- (nullable UDWolfScriptWord *)actionIn:(UDWolfScriptLanguage *)language;
/// The params its line gives before it (the words after the action's name).
@property (nonatomic, readonly) NSArray<NSString *> *paramTokens;
/// The param its word is of its line's action, nil for none (a word the
/// action reads nothing from).
- (nullable UDWolfScriptParam *)paramOfWordIn:(UDWolfScriptLanguage *)language;
@end

NS_ASSUME_NONNULL_END
