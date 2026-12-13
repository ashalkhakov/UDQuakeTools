/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectFile.h — a Jedi Academy effect file (effects/…/(name).efx) as both of
 * the game's effects systems read it: its groups and pairs
 * (UDGenericParser2), single player's and multiplayer's templates, and
 * what either prints, once where both do.
 */

#import <Foundation/Foundation.h>
#import "UDEffectTemplate.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDEffectFile : NSObject

/// @a text (the file's bytes) read; @a files says which of the effects it
/// names are there (nil: all of them).
+ (instancetype)fileOfText:(NSData *)text files:(nullable id<UDEffectFiles>)files;

@property (nonatomic, readonly) NSData *text;
@property (nonatomic, readonly) UDGPGroup *topLevel;
/// Whether the text was read to its end (NO: a group or list it ends in).
@property (nonatomic, readonly, getter=isComplete) BOOL complete;
@property (nonatomic, readonly) UDEffectTemplate *singlePlayer;
@property (nonatomic, readonly) UDEffectTemplate *multiplayer;
- (UDEffectTemplate *)templateOfDialect:(UDEffectDialect *)dialect;

/// Both games' problems in the text's order: one where both print the same
/// thing there, else marked with its game ("Multiplayer: …").
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;

#pragma mark Editing

// Each edit writes its tokens and nothing else of the text (a value; a
// line, a list or a group added; lines taken out), and keeps the file as
// it would be read again: its groups and pairs moved with the text, the
// primitives it wrote in read again by both games (the others kept), what
// they print with them. It returns the edit, for the text's view to make;
// nil, with why, where what it would write would not be read back as it.

/// @a key of @a group (the top level's, a primitive's, a value group's)
/// made @a value: its value written over (a list's, the pair), or a line
/// added at the group's end.
- (nullable UDTextEdit *)setValue:(NSString *)value ofKey:(NSString *)key inGroup:(UDGPGroup *)group
                          problem:(NSString *_Nullable *_Nullable)problem;
/// @a key of @a group made a list of @a values, a line each.
- (nullable UDTextEdit *)setValues:(NSArray<NSString *> *)values ofKey:(NSString *)key inGroup:(UDGPGroup *)group
                           problem:(NSString *_Nullable *_Nullable)problem;
/// @a key's pair (its first) taken out of @a group: its lines.
- (nullable UDTextEdit *)removeKey:(NSString *)key inGroup:(UDGPGroup *)group;
/// An empty group @a name added at @a group's end (a primitive of a type,
/// at the top level's; a value group, in a primitive).
- (nullable UDTextEdit *)addGroupNamed:(NSString *)name toGroup:(UDGPGroup *)group
                               problem:(NSString *_Nullable *_Nullable)problem;
/// @a group taken out of its group: its lines.
- (UDTextEdit *)removeGroup:(UDGPGroup *)group;
/// @a group's lines again after it.
- (UDTextEdit *)duplicateGroup:(UDGPGroup *)group;
/// @a text (whole lines of groups and pairs: what a removal took out) put
/// back at @a location, in @a group.
- (UDTextEdit *)insertText:(NSString *)text at:(NSUInteger)location inGroup:(UDGPGroup *)group;

/// Whether @a value is written as a pair's value that reads back as it: on
/// one line, no comment in it, no quote or brace to start it.
+ (BOOL)isValue:(NSString *)value;

/// The innermost group at @a location (the top level, if none), and the
/// pair there, if any.
- (UDGPGroup *)groupAt:(NSUInteger)location;
- (nullable UDGPValue *)pairAt:(NSUInteger)location;

@end

NS_ASSUME_NONNULL_END
