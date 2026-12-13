/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDGenericParser2.h — the group text Jedi Academy's effect files are written
 * in, read as both games read it (docs/specs/jka/effects.md, section c): a
 * file of groups ("name { … }") and pairs ("name value", the value the rest
 * of its line; "name [ … ]", a list of lines). Each name and value keeps its
 * place in the text, so an editor rewrites a token and nothing else.
 *
 * As the games read it: a value is read to its line's end or a comment, and
 * only what is below a blank is taken off its end ("{ " is no group's
 * brace); a value may be on the line after its name; a group or list the
 * text ends in stops the reading, with what came before it kept.
 */

#import <Foundation/Foundation.h>
#import "UDConfigText.h"

NS_ASSUME_NONNULL_BEGIN

/// A pair: its name and its value, or a list's values.
@interface UDGPValue : NSObject
/// Every token moved as @a edit moves what follows it.
- (void)followEdit:(UDTextEdit *)edit;
@property (nonatomic, readonly) UDConfigToken *name;
/// Its values in order: one for "name value", the list's for "name [ … ]"
/// (none for an empty list).
@property (nonatomic, readonly) NSArray<UDConfigToken *> *values;
/// "[" and "]" of a list; nil for a pair of one value (and "]" for a list
/// the text ends in).
@property (nonatomic, readonly, nullable) UDConfigToken *open;
@property (nonatomic, readonly, nullable) UDConfigToken *close;
/// The first value's text, or nil.
@property (nonatomic, readonly, nullable) NSString *topValue;
/// More than one value: a list to the game.
@property (nonatomic, readonly, getter=isList) BOOL list;
/// Whether its values are written in [ ] (one of them, maybe: not a list
/// to the game then, a list to its writer).
@property (nonatomic, readonly, getter=isWrittenAsList) BOOL writtenAsList;
/// From its name to its last value (or "]").
@property (nonatomic, readonly) NSRange range;
/// Its values' texts as names: a list's each, else its value (none where
/// that is empty).
@property (nonatomic, readonly) NSArray<NSString *> *names;
/// Its value's words (a flags pair's flags).
@property (nonatomic, readonly) NSArray<NSString *> *words;
/// Whether its value's words have @a word (case ignored).
- (BOOL)hasWord:(NSString *)word;
/// The value of @a pair (nil: none) with @a word added (on) or taken out,
/// case ignored, each other word kept; nil where no word is left.
+ (nullable NSString *)valueOfPair:(nullable UDGPValue *)pair withWord:(NSString *)word on:(BOOL)on;
@end

/// A group: its pairs and its groups, each in the file's order.
@interface UDGPGroup : NSObject
/// The text's groups and pairs (the top level, which has no name), and
/// whether the text was read to its end: NO when a group or list is not
/// closed.
+ (instancetype)topLevelOfText:(NSData *)text complete:(BOOL *_Nullable)complete;
/// Nil for the top level.
@property (nonatomic, readonly, nullable) UDConfigToken *name;
@property (nonatomic, readonly, nullable) UDConfigToken *open;
/// Nil for the top level, and for a group the text ends in.
@property (nonatomic, readonly, nullable) UDConfigToken *close;
@property (nonatomic, readonly, weak, nullable) UDGPGroup *parent;
@property (nonatomic, readonly) NSArray<UDGPValue *> *pairs;
@property (nonatomic, readonly) NSArray<UDGPGroup *> *subGroups;
/// From its name to its "}" (or the text's end).
@property (nonatomic, readonly) NSRange range;
/// The first pair named @a name (case aside), or nil.
- (nullable UDGPValue *)pairNamed:(NSString *)name;
/// Whether it holds nothing but @a pair (no other pair, no group): what
/// taking @a pair out leaves empty.
- (BOOL)holdsOnly:(UDGPValue *)pair;

// Editing (UDEffectFile's): the tree kept as the text is edited.
/// Every token moved as @a edit moves what follows it (the top level's end too).
- (void)followEdit:(UDTextEdit *)edit;
/// @a pair or @a group (its own) out of it.
- (void)removePair:(UDGPValue *)pair;
- (void)removeSubGroup:(UDGPGroup *)group;
/// The pairs and groups of @a text (a group's body), which an edit wrote at
/// @a location, in it among its own by their places.
- (void)insertBodyOfText:(NSData *)text at:(NSUInteger)location;
/// The innermost group holding @a location (itself, if none of its groups do).
- (UDGPGroup *)groupHolding:(NSUInteger)location;
/// Where it is among the groups from the top level down: its index in its
/// parent's subGroups, after its parent's own (empty for the top level). An
/// edit makes groups anew; their places find them again.
@property (nonatomic, readonly) NSArray<NSNumber *> *indexPath;
/// The group at @a indexPath under it (itself for an empty one), nil where
/// there is none.
- (nullable UDGPGroup *)groupAtIndexPath:(NSArray<NSNumber *> *)indexPath;
@end

/// What a place in a text is to the reading.
typedef NS_ENUM(NSInteger, UDGPPlaceKind) {
    UDGPPlaceName,          ///< a pair's or a group's name (a "}" too)
    UDGPPlaceValue,         ///< a pair's value (a "{" or "[" too)
    UDGPPlaceListValue,     ///< a line of a list (its "]" too)
    UDGPPlaceComment,       ///< in a comment: no token
};

/// A place in a text read as the games read it to there, the way a text
/// being written is: what the place is, in which groups, whose value. Read
/// in the text's characters (an editor's), not its bytes.
@interface UDGPPlace : NSObject
/// @a text read up to @a location.
+ (instancetype)placeAt:(NSUInteger)location inText:(NSString *)text;
@property (nonatomic, readonly) UDGPPlaceKind kind;
/// The names of the groups it is in, the outermost first.
@property (nonatomic, readonly) NSArray<NSString *> *groups;
/// The name of the pair or list whose value it is; nil for a name.
@property (nonatomic, readonly, copy, nullable) NSString *pairName;
/// The token it is in, all of it (a quoted one without its quotes); empty,
/// at the place, between tokens.
@property (nonatomic, readonly) NSRange range;
@property (nonatomic, readonly, copy) NSString *text;
@end

NS_ASSUME_NONNULL_END
