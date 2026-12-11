/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusText.h — an ICARUS script's text as its tokens make it: its
 * calls (a statement's, a value function's: a name, its parenthesis, its
 * arguments), what is at a place in it, and its problems: where compiling
 * stops, then the set keys and values neither game handles.
 */

#import <Foundation/Foundation.h>
#import "UDIcarusScript.h"

@class UDIcarusSetKey;

NS_ASSUME_NONNULL_BEGIN

/// An argument: a token (a string, a number, a word, an operator), a call
/// (get, random, tag) or a vector.
@interface UDIcarusArgument : NSObject
/// Its bytes (a string's with its quotes).
@property (nonatomic, readonly) NSRange range;
/// The token it is; nil for a call or a vector.
@property (nonatomic, readonly, nullable) UDIcarusToken *token;
/// Whether it is a string.
@property (nonatomic, readonly, getter=isString) BOOL string;
/// A string's text, a token's; nil for a call or a vector.
@property (nonatomic, readonly, copy, nullable) NSString *text;
@end

/// A name and what is between the parentheses after it.
@interface UDIcarusCall : NSObject
/// As written.
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly) NSRange nameRange;
/// From its '(' to its ')', or to where the text ends unclosed.
@property (nonatomic, readonly) NSRange parenthesisRange;
@property (nonatomic, readonly) NSArray<UDIcarusArgument *> *arguments;
/// The call it is an argument of; nil for a statement.
@property (nonatomic, readonly, weak, nullable) UDIcarusCall *parent;
/// The string argument @a index's text; nil where it is no string.
- (nullable NSString *)stringArgument:(NSUInteger)index;
@end

typedef NS_ENUM(NSInteger, UDIcarusPlaceKind) {
    UDIcarusPlaceNone,
    /// A statement's or a value function's name, or where one goes.
    UDIcarusPlaceCommand,
    /// An argument of a call, or where one goes.
    UDIcarusPlaceArgument,
};

/// What is at a byte of the text.
@interface UDIcarusPlace : NSObject
@property (nonatomic, readonly) UDIcarusPlaceKind kind;
/// The word or the string (inside its quotes) at it, or an empty range at it.
@property (nonatomic, readonly) NSRange range;
/// What is in the range.
@property (nonatomic, readonly, copy) NSString *text;
/// The call it is in, or the one it names.
@property (nonatomic, readonly, nullable) UDIcarusCall *call;
/// The argument's index (from 0).
@property (nonatomic, readonly) NSUInteger argument;
/// Whether it is in a string.
@property (nonatomic, readonly, getter=isString) BOOL string;
@end

@interface UDIcarusText : NSObject

+ (instancetype)textOfData:(NSData *)data;

@property (nonatomic, readonly) NSData *data;
@property (nonatomic, readonly) NSArray<UDIcarusToken *> *tokens;
/// Its calls, each statement's and its arguments', in the text's order.
@property (nonatomic, readonly) NSArray<UDIcarusCall *> *calls;
/// What compiling it gives.
@property (nonatomic, readonly) UDIcarusCompilation *compilation;

/// Where compiling stops, then warnings: a set key neither game knows (and no
/// variable declared of its name: it sets one), a value of none of its
/// key's table's names.
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;

/// What is at byte @a location; a string being written there (its closing
/// quote not yet) counts as one.
- (UDIcarusPlace *)placeAt:(NSUInteger)location;

/// The strings given as argument @a index of the calls named @a name (case
/// ignored): task's 0, the tasks; declare's 1, the variables.
- (NSArray<UDIcarusArgument *> *)stringArguments:(NSUInteger)index ofCalls:(NSString *)name;

/// The set key @a call (a set's, a get's) names; nil for none or a variable.
- (nullable UDIcarusSetKey *)setKeyOfCall:(UDIcarusCall *)call;

// What a place's argument is (UDIcarusLanguage's roles)
/// Whether @a place is where a set key goes (set's first, get's second).
- (BOOL)isKeyAt:(UDIcarusPlace *)place;
/// The key at @a place (isKeyAt:), nil for none or a variable.
- (nullable UDIcarusSetKey *)keyAt:(UDIcarusPlace *)place;
/// The key whose value @a place is (set's second), nil for none.
- (nullable UDIcarusSetKey *)keyOfValueAt:(UDIcarusPlace *)place;
/// Whether @a place is where a script's name goes: run's, or the value of
/// a key whose value is a script.
- (BOOL)namesScriptAt:(UDIcarusPlace *)place;
/// What makes the name at @a place ("task", "declare", "signal": the
/// command), nil for none; and the strings in the text that make one.
- (nullable NSString *)makerOfNameAt:(UDIcarusPlace *)place;
- (NSArray<UDIcarusArgument *> *)madeNamesAt:(UDIcarusPlace *)place;

@end

NS_ASSUME_NONNULL_END
