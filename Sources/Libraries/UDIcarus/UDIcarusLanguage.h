/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusLanguage.h — what ICARUS' words are: the statements IBIze
 * compiles (their arguments as its interpreter reads them), the keys of
 * set ( "SET_…", value ) as Jedi Academy's games know them (setType_e's
 * annotations, each game's Q3_Set: UDIcarusTables.inc, generated from
 * OpenJK), the names a key's value is one of, and the words an argument is
 * one of (affect's, declare's, get's, tag's, camera's, sound's).
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_OPTIONS(NSUInteger, UDIcarusGame) {
    UDIcarusGameSinglePlayer = 1 << 0,  ///< code/game's Q3_Set
    UDIcarusGameMultiplayer = 1 << 1,   ///< codemp/game's Q3_Set (g_ICARUScb.c)
    UDIcarusGameBoth = UDIcarusGameSinglePlayer | UDIcarusGameMultiplayer,
};

/// A statement, or a value's function (get, random, tag).
@interface UDIcarusCommand : NSObject
/// As scripts write it: "affect", "set" …
@property (nonatomic, readonly, copy) NSString *name;
/// Its arguments, as the interpreter reads them: affect ( "name", FLUSH|INSERT ) { … }
@property (nonatomic, readonly, copy) NSString *syntax;
@property (nonatomic, readonly, copy) NSString *summary;
/// Whether it is a value's (get, random, tag), not a statement.
@property (nonatomic, readonly, getter=isValue) BOOL value;
@end

/// A key of set ( "SET_…", value ).
@interface UDIcarusSetKey : NSObject
@property (nonatomic, readonly, copy) NSString *name;
/// What its value is, as BehavEd's annotation has it: 's' a string, 'd' an
/// integer, 'f' a float, 'v' a vector ("x y z"), 't' a name of a table;
/// 0 for none said.
@property (nonatomic, readonly) unichar kind;
/// The table a 't' key's value is one of (BOOL_TYPES …); nil for none.
@property (nonatomic, readonly, copy, nullable) NSString *table;
/// The value BehavEd offered; nil for none.
@property (nonatomic, readonly, copy, nullable) NSString *defaultValue;
/// The files its value names, as BehavEd browsed them ("scripts/*.txt",
/// "sound/*.*"); nil for none.
@property (nonatomic, readonly, copy, nullable) NSString *files;
@property (nonatomic, readonly, copy) NSString *summary;
/// The part of setType_e it is in ("booleans", "Special tables").
@property (nonatomic, readonly, copy) NSString *section;
/// The games whose Q3_Set knows it; 0: neither does, it sets the variable
/// of its name.
@property (nonatomic, readonly) UDIcarusGame games;
/// The names its value is one of (its table's), nil where any is.
@property (nonatomic, readonly, nullable) NSArray<NSString *> *valueNames;
/// What its value is, in words: "a string", "true or false (BOOL_TYPES)" …
@property (nonatomic, readonly, copy) NSString *valueDescription;
@end

@interface UDIcarusLanguage : NSObject

+ (UDIcarusLanguage *)language;

/// The statements, then the values' functions.
@property (nonatomic, readonly) NSArray<UDIcarusCommand *> *commands;
/// The command @a name names (case ignored, as the interpreter finds it);
/// nil for none.
- (nullable UDIcarusCommand *)commandNamed:(NSString *)name;

/// setType_e's keys, in its order.
@property (nonatomic, readonly) NSArray<UDIcarusSetKey *> *setKeys;
/// The key @a name names (case ignored, as GetIDForString finds it); nil
/// for none.
- (nullable UDIcarusSetKey *)setKeyNamed:(NSString *)name;

/// The words @a command's argument @a index (from 0) is one of: affect's
/// second (FLUSH, INSERT), declare's and get's first (FLOAT, VECTOR,
/// STRING), tag's second (ORIGIN, ANGLES), camera's first (its commands),
/// sound's first (the channels the games tell apart); nil for an argument
/// of no such words.
- (nullable NSArray<NSString *> *)wordsOfArgument:(NSUInteger)index ofCommand:(NSString *)command;
/// What @a word, one of an argument's, does; nil for nothing said.
- (nullable NSString *)summaryOfWord:(NSString *)word ofCommand:(NSString *)command;

/// Where the game looks for the script @a name names (run's, a
/// SET_…SCRIPT's): scripts/<name>.IBI; its source beside it, .txt.
+ (NSString *)compiledPathOfScriptNamed:(NSString *)name;
+ (NSString *)sourcePathOfScriptNamed:(NSString *)name;
/// The name a script at @a path is run by: its path under scripts/,
/// without its extension; nil where it is not under scripts/.
+ (nullable NSString *)scriptNameOfPath:(NSString *)path;

@end

NS_ASSUME_NONNULL_END
