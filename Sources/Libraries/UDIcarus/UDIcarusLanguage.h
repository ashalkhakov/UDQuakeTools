/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusLanguage.h — what ICARUS' words are: the statements and value
 * functions scripts write (their arguments as the compiler reads them), the
 * keys of set ( "SET_…", value ) and which of Jedi Academy's games handle
 * each (Data/icarus.json), the names a key's value is one of, and the words
 * an argument is one of (affect's, declare's, get's, tag's, camera's,
 * sound's, play's).
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_OPTIONS(NSUInteger, UDIcarusGame) {
    UDIcarusGameSinglePlayer = 1 << 0,  ///< single player's game handles it
    UDIcarusGameMultiplayer = 1 << 1,   ///< multiplayer's game handles it
    UDIcarusGameBoth = UDIcarusGameSinglePlayer | UDIcarusGameMultiplayer,
};

/// A statement, or a value's function (get, random, tag).
@interface UDIcarusCommand : NSObject
/// As scripts write it: "affect", "set" …
@property (nonatomic, readonly, copy) NSString *name;
/// Its arguments, as the compiler reads them: affect ( "name", FLUSH|INSERT ) { … }
@property (nonatomic, readonly, copy) NSString *syntax;
@property (nonatomic, readonly, copy) NSString *summary;
/// Whether it is a value's (get, random, tag), not a statement.
@property (nonatomic, readonly, getter=isValue) BOOL value;
@end

/// A key of set ( "SET_…", value ).
@interface UDIcarusSetKey : NSObject
@property (nonatomic, readonly, copy) NSString *name;
/// What its value is: 's' a string, 'd' an integer, 'f' a number, 'v' a
/// vector ("x y z"), 't' a name of a table; 0 for none said.
@property (nonatomic, readonly) unichar kind;
/// The table a 't' key's value is one of (BOOL_TYPES …); nil for none.
@property (nonatomic, readonly, copy, nullable) NSString *table;
/// The value BehavEd offered; nil for none.
@property (nonatomic, readonly, copy, nullable) NSString *defaultValue;
/// The files its value names, as BehavEd browsed them ("scripts/*.txt",
/// "sound/*.*"); nil for none.
@property (nonatomic, readonly, copy, nullable) NSString *files;
@property (nonatomic, readonly, copy) NSString *summary;
/// The group of keys it is in ("switches", "parameters" …).
@property (nonatomic, readonly, copy) NSString *section;
/// The games that handle it; 0: neither does, it sets the variable of its
/// name.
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
/// The command @a name names (case ignored, as the compiler finds it); nil
/// for none.
- (nullable UDIcarusCommand *)commandNamed:(NSString *)name;

/// The keys, in the data's order.
@property (nonatomic, readonly) NSArray<UDIcarusSetKey *> *setKeys;
/// The key @a name names (case ignored, as the games find it); nil for
/// none.
- (nullable UDIcarusSetKey *)setKeyNamed:(NSString *)name;

/// The words @a command's argument @a index (from 0) is one of: affect's
/// second (FLUSH, INSERT), declare's and get's first (FLOAT, VECTOR,
/// STRING), tag's second (ORIGIN, ANGLES), camera's first (its commands),
/// sound's first (the channels the games tell apart), play's first; nil for
/// an argument of no such words.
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
