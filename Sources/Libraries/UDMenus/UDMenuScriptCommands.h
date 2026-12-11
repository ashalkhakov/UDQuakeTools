/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuScriptCommands.h — what a menu's scripts may say, and a script as
 * its statements. The commands are the menu system's own (commandList's
 * Script_*, each reading its arguments as its function does) and the UI
 * module's (ui_main.c's UI_RunMenuScript, reached through a word the menu
 * system does not know: "uiScript StartServer"); an argument names an
 * item, a menu, a cvar, a sound, a colour … The cvars are those each game
 * registers (its modules' cvarTables, the engine's Cvar_Get), with their
 * defaults. Not the engine's: what the editor shows a script as, and how
 * a statement is changed in the script's text, its layout kept.
 */

#import <Foundation/Foundation.h>
#import "UDMenuDialect.h"
#import "UDMenuDisplay.h"

NS_ASSUME_NONNULL_BEGIN

/// What an argument names.
typedef NS_ENUM(NSInteger, UDMenuArgumentKind) {
    UDMenuArgumentWord,         ///< a word of the command's own
    UDMenuArgumentNumber,       ///< a number (or several: wordCount of them)
    UDMenuArgumentItem,         ///< an item's name or group, in the script's menu
    UDMenuArgumentMenu,         ///< a menu's name
    UDMenuArgumentCvar,         ///< a cvar's name
    UDMenuArgumentValue,        ///< a cvar's value
    UDMenuArgumentText,         ///< a text shown
    UDMenuArgumentCommand,      ///< a console command
    UDMenuArgumentSound,        ///< a sound file
    UDMenuArgumentShader,       ///< a shader (or an image)
    UDMenuArgumentColor,        ///< red green blue alpha
    UDMenuArgumentRect,         ///< x y w h
    UDMenuArgumentColorName,    ///< backcolor, forecolor or bordercolor
};

/// One of a command's arguments.
@interface UDMenuScriptArgument : NSObject
/// As its function names it: "cvar", "item", "rectFrom".
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly) UDMenuArgumentKind kind;
/// The words it takes: 4 for a colour or a rect, else 1 (or the count a
/// number's signature says: numbers3).
@property (nonatomic, readonly) NSUInteger wordCount;
/// Whether the command does without it (defer's warning menu).
@property (nonatomic, readonly, getter=isOptional) BOOL optional;
/// Whether a new word of it is quoted, as the games' files write one (a
/// text, a console command, a sound file).
@property (nonatomic, readonly, getter=isWrittenQuoted) BOOL writtenQuoted;
@end

/// A command a script may say.
@interface UDMenuScriptCommand : NSObject
/// As its table names it ("setcvar", "StartServer"); compared, case ignored.
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly, copy) NSArray<UDMenuScriptArgument *> *arguments;
/// What it does (the menu system's commands), one sentence.
@property (nonatomic, readonly, copy) NSString *summary;
/// Whether it is the UI module's (said after a word of the script's own:
/// "uiScript"), not the menu system's.
@property (nonatomic, readonly, getter=isGames) BOOL games;
/// "setcvar cvar value": its name and its arguments' names.
@property (nonatomic, readonly, copy) NSString *syntax;
@end

/// A cvar a game registers.
@interface UDMenuCvar : NSObject
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly, copy) NSString *defaultValue;
/// Who registers it: "ui", "cgame", "game" or "engine".
@property (nonatomic, readonly, copy) NSString *module;
@end

/// A script's statement: its words as the text has them (quotes kept),
/// where it is in the script's text.
@interface UDMenuScriptStatement : NSObject
@property (nonatomic, readonly, copy) NSArray<NSString *> *words;
/// From its first word's start to its last's end, in the script's text.
@property (nonatomic, readonly) NSRange range;
/// Whether a ';' follows it.
@property (nonatomic, readonly) BOOL ended;
/// Its words from @a start (the first argument's) as @a arguments read
/// them, at most @a limit of them: each argument's words as strings
/// (their quotes off), joined by a space; where the words past them start
/// in @a end.
- (NSArray<NSString *> *)valuesOfArguments:(NSArray<UDMenuScriptArgument *> *)arguments from:(NSUInteger)start
                                     limit:(NSUInteger)limit end:(NSUInteger *)end;
/// Its words with its arguments (from @a start) made @a values (one each
/// of the first of @a arguments; empty, left out unless one after it is
/// not: then ""), each written as it was (quoted where it was; a new one
/// as its argument is written), then @a more's words (those past them).
- (NSArray<NSString *> *)wordsWithArguments:(NSArray<UDMenuScriptArgument *> *)arguments from:(NSUInteger)start
                                     values:(NSArray<NSString *> *)values more:(nullable NSString *)more;
@end

/// A script's value ("{ open main ; close intro }", as the file has it):
/// its statements, and its text with one changed, the rest as it was.
@interface UDMenuScript : NSObject
/// @a text read word by word: quoted words whole, ';' between statements
/// (a word of its own where @a dialect reads the file a word at a time,
/// Jedi Academy single player's; else wherever it is), comments skipped.
- (instancetype)initWithText:(NSString *)text dialect:(UDMenuDialect *)dialect;
@property (nonatomic, readonly, copy) NSString *text;
@property (nonatomic, readonly, copy) NSArray<UDMenuScriptStatement *> *statements;

/// The text, the statement at @a index made @a words.
- (NSString *)textReplacingStatementAtIndex:(NSUInteger)index withWords:(NSArray<NSString *> *)words;
/// The text, @a words a statement at @a index (count: after the last),
/// laid out as the statements around it are (a line each, or a line).
- (NSString *)textInsertingWords:(NSArray<NSString *> *)words atIndex:(NSUInteger)index;
/// The text, the statement at @a index and its ';' taken out.
- (NSString *)textRemovingStatementAtIndex:(NSUInteger)index;
/// The text, the statement at @a from moved to be at @a to (among the
/// others: 0 the first).
- (NSString *)textMovingStatementAtIndex:(NSUInteger)from toIndex:(NSUInteger)to;

/// A word as a script has it: @a string quoted where it must be (empty, a
/// space, a ';', a brace, a quote) or where @a quoted.
+ (NSString *)wordOfString:(NSString *)string quoted:(BOOL)quoted;
/// A word's string: its quotes off.
+ (NSString *)stringOfWord:(NSString *)word;
@end

@interface UDMenuDialect (UDMenuScriptCommands)

/// commandList's commands, in its order; the UI module's (none for the
/// cgame's HUD menus: CG_RunMenuScript reads none of its own), by name.
@property (nonatomic, readonly, copy) NSArray<UDMenuScriptCommand *> *menuScriptCommands;
@property (nonatomic, readonly, copy) NSArray<UDMenuScriptCommand *> *gameScriptCommands;
/// The word the UI module's commands are said after.
@property (nonatomic, readonly, copy) NSString *gameScriptWord;
/// What @a statement says: its command (the menu system's by its first
/// word, else the UI module's by its second), and where its arguments
/// start in its words; nil for a command neither has.
- (nullable UDMenuScriptCommand *)commandOfStatement:(UDMenuScriptStatement *)statement
                                       argumentStart:(nullable NSUInteger *)start;
- (nullable UDMenuScriptCommand *)menuScriptCommandNamed:(NSString *)name;
- (nullable UDMenuScriptCommand *)gameScriptCommandNamed:(NSString *)name;

/// The keywords whose values are scripts (onOpen …, action …), those its
/// tables have, in their order.
@property (nonatomic, readonly, copy) NSArray<NSString *> *menuScriptKeywords;
@property (nonatomic, readonly, copy) NSArray<NSString *> *itemScriptKeywords;

/// The cvars its game registers, by name; the one of @a name (case ignored).
@property (nonatomic, readonly, copy) NSArray<UDMenuCvar *> *cvars;
- (nullable UDMenuCvar *)cvarNamed:(NSString *)name;

@end

@interface UDMenuDisplay (UDMenuScriptCommands)

/// The cvars its menus name (an item's cvar and cvarTest, a script's
/// arguments that are cvars), each with where it is first named: "main,
/// item video" (its menu, its window).
- (NSDictionary<NSString *, NSString *> *)cvarsNamedInMenus;
/// The cvars a cvar may be picked from: those its game registers (each
/// with its module and default in @a details), then those its menus name
/// that it does not (where they are named), by name.
- (NSArray<NSString *> *)cvarNamesWithDetails:(NSMutableArray<NSString *> *)details;
/// The names of its menus that have one (what a script's menu argument
/// names), their files' names in @a files.
- (NSArray<NSString *> *)menuNamesWithFiles:(NSMutableArray<NSString *> *)files;

@end

NS_ASSUME_NONNULL_END
