/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtSource.h — a file of Jedi Academy's ext_data or a siege file as
 * the games that read it read it: each game's read (UDExtFile, single
 * player's and multiplayer's; UDSiegeFile, multiplayer's), their problems
 * as one list, and what is at a place in the text (a block's
 * name, a key, a key's value) with what may be written there.
 *
 * Not in the engine: the engine reads a file and keeps what it holds;
 * this is what an editor or a language server asks of one as it is
 * written.
 */

#import <Foundation/Foundation.h>
#import "UDExtFile.h"
#import "UDSiegeFile.h"
#import "UDTextEdit.h"

NS_ASSUME_NONNULL_BEGIN

/// What an editor shows of a file: a block of an ext_data file (as the
/// first game that reads it reads it), or a group of a siege file (the
/// file's own pairs first, where it has any), its keys and values a row
/// each.
@interface UDExtSection : NSObject
/// Its name ("" for weapons.dat's and items.dat's unnamed, and a siege
/// file's own pairs).
@property (nonatomic, readonly, copy) NSString *name;
/// How deep a siege group is (0 for a block, or the file's groups).
@property (nonatomic, readonly) NSUInteger depth;
/// Its rows: the block's entries, the group's pairs (a value token each).
@property (nonatomic, readonly) NSArray<UDExtEntry *> *rows;
/// The keys it may have, each once, in the games' order.
@property (nonatomic, readonly) NSArray<UDExtKey *> *keys;
/// Whether the game takes it (an ext_data block's validity).
@property (nonatomic, readonly) BOOL isValid;
/// Of its keys, the one named @a name (case ignored), nil for none.
- (nullable UDExtKey *)keyNamed:(NSString *)name;
/// Whether a row of it has the key @a name (case ignored).
- (BOOL)hasRowOfKeyNamed:(NSString *)name;
@end

/// What a place in a file is.
typedef NS_ENUM(NSInteger, UDExtPlaceKind) {
    UDExtPlaceNone,             // between blocks, or in a brace
    UDExtPlaceComment,          // in a comment
    UDExtPlaceBlockName,        // a block's (or a group's) name
    UDExtPlaceKey,              // a key, or where one may be written
    UDExtPlaceValue,            // a key's value
};

/// What is at a place in a file, and what may be written there.
@interface UDExtPlace : NSObject
@property (nonatomic, readonly) UDExtPlaceKind kind;
/// The word there (a quoted value with its quotes), its bytes in the
/// text; empty, at the place, where none is.
@property (nonatomic, readonly) NSRange range;
/// The word's text (a quoted one's without its quotes).
@property (nonatomic, readonly, copy) NSString *text;
/// At a key: the keys the block (or group) may have, each once, in the
/// games' order. At a value, the key's alone.
@property (nonatomic, readonly) NSArray<UDExtKey *> *keys;
/// At a key or a value: the key written there, nil where the games do not
/// know it.
@property (nonatomic, readonly, nullable) UDExtKey *key;
/// At a value: which of the key's values it is (0 for the first), and
/// what it is.
@property (nonatomic, readonly) NSUInteger valueIndex;
@property (nonatomic, readonly) UDExtValueKind valueKind;
/// The block's name, or the siege group's ("" for a siege file's own).
@property (nonatomic, readonly, copy) NSString *blockName;
@end

/// The blocks of the other files, where a game looks for what a value names.
@protocol UDExtBlocks <NSObject>
/// Whether there is a block named @a name (case ignored) where the games
/// look for what a value of @a valueKind names: a vehicle weapon's, a
/// siege class's (a class file's ClassInfo name) …
- (BOOL)hasBlockNamed:(NSString *)name namedBy:(UDExtValueKind)valueKind;
@end

@interface UDExtSource : NSObject

/// Whether the file at @a path is one of these (an ext_data kind's, a
/// siege kind's).
+ (BOOL)isSourcePath:(NSString *)path;
/// The file at @a path, @a text its text, read by each game that reads its
/// kind; nil where @a path is none of these.
+ (nullable instancetype)sourceOfText:(NSData *)text path:(NSString *)path;
/// The same, and what the games find missing looking for what it names
/// in @a blocks: a vehicle's weapons among the vehicle weapons, a siege
/// team's classes among the siege classes.
+ (nullable instancetype)sourceOfText:(NSData *)text path:(NSString *)path blocks:(nullable id<UDExtBlocks>)blocks;

@property (nonatomic, readonly, copy) NSString *path;
@property (nonatomic, readonly, copy) NSData *text;
/// Its kind: an ext_data kind's (UDExtKindNone for a siege file), a siege
/// kind's (UDSiegeKindNone for ext_data).
@property (nonatomic, readonly) UDExtKind kind;
@property (nonatomic, readonly) UDSiegeKind siegeKind;
/// The games that read it.
@property (nonatomic, readonly) UDExtGame games;
/// Each game's read of an ext_data file, nil for a game that does not read
/// it (and for a siege file).
@property (nonatomic, readonly, nullable) UDExtFile *singlePlayer;
@property (nonatomic, readonly, nullable) UDExtFile *multiplayer;
/// A siege file's read, nil for ext_data.
@property (nonatomic, readonly, nullable) UDSiegeFile *siege;
/// The first game's read of an ext_data file.
@property (nonatomic, readonly, nullable) UDExtFile *file;
/// What the games' reads gave: one where both did, else marked with its game
/// ("Multiplayer: …", UDConfigProblem's merge).
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;

/// The names of its blocks, in order (a siege class's or team's name for
/// a class's or team's file, none for a map's).
@property (nonatomic, readonly) NSArray<NSString *> *blockNames;
/// Where the block (a siege class's or team's name) named @a name is, its
/// name's bytes; NSNotFound in location for none.
- (NSRange)rangeOfBlockNamed:(NSString *)name;

/// What is at byte @a location of the text.
- (UDExtPlace *)placeAt:(NSUInteger)location;
/// The names the value of @a key at @a part may be in the games that read
/// it (the key's own, or its kind's tables', single player's first); empty
/// for any (a number, a path, a block's name: UDExtBlockIndex's).
- (NSArray<NSString *> *)namesOfPart:(NSUInteger)part ofKey:(nullable UDExtKey *)key;
/// Not in the games: the values a new row of @a key is written with, one
/// a part, of its kind: its first name, a number (a colour's and a
/// vector's zeros), else (a string, a name the games look up) the key's
/// name.
- (NSArray<NSString *> *)defaultValuesOfKey:(UDExtKey *)key;

#pragma mark Edits
// Each returns the edit it made to the text (nil, none, and why in
// problem), the source then a fresh read of the text after it: an ext_data
// file's edited block read again (the others as they were, moved), a siege
// file read again (each of the game's lookups is of the whole text). A
// section and a row are numbered as sections has them.

/// What an editor shows: its blocks, or its groups.
@property (nonatomic, readonly) NSArray<UDExtSection *> *sections;
/// @a value as a token writes it: a word as it is, anything else quoted;
/// nil where no token holds it (a quote or a line break in it, a lone
/// brace, or nothing).
+ (nullable NSString *)tokenTextOf:(NSString *)value;
/// Whether the row's value at @a part (0 for its first) may be written: a
/// part its key has (a siege key one, a key the games do not know as many
/// as it has), the parts before it written.
- (BOOL)takesValuePart:(NSUInteger)part ofRow:(NSUInteger)row inSection:(NSUInteger)section;
/// The row's value at @a part (0 for its first) made @a value; a value it
/// lacks (the next after its last) added after it. Refused where its key
/// does not read it (-[UDExtKey takesValue:part:problem:]).
- (nullable UDTextEdit *)setValue:(NSString *)value part:(NSUInteger)part ofRow:(NSUInteger)row
                        inSection:(NSUInteger)section problem:(NSString *_Nullable *_Nullable)problem;
/// The row's key made @a key.
- (nullable UDTextEdit *)setKey:(NSString *)key ofRow:(NSUInteger)row inSection:(NSUInteger)section
                        problem:(NSString *_Nullable *_Nullable)problem;
/// A row "key values" added after the section's last (as it is indented).
- (nullable UDTextEdit *)addRow:(NSString *)key values:(NSArray<NSString *> *)values toSection:(NSUInteger)section
                        problem:(NSString *_Nullable *_Nullable)problem;
/// The row's line taken out (its tokens alone where a brace is on it).
- (nullable UDTextEdit *)removeRow:(NSUInteger)row ofSection:(NSUInteger)section;
/// The text of @a range made @a text (a row edit's Undo: what it wrote
/// back to what was there): the block that holds it read again (each game's
/// file, where no block holds it).
- (nullable UDTextEdit *)replaceText:(NSString *)text inRange:(NSRange)range;
/// An ext_data file's block named @a name (weapons.dat's and items.dat's:
/// unnamed) added after its last.
- (nullable UDTextEdit *)addBlockNamed:(NSString *)name problem:(NSString *_Nullable *_Nullable)problem;
/// An ext_data file's block at @a section taken out, its lines.
- (nullable UDTextEdit *)removeBlock:(NSUInteger)section;
/// @a text (what removeBlock: took out) put back at @a location, read as
/// the block at @a section.
- (nullable UDTextEdit *)insertBlockText:(NSString *)text at:(NSUInteger)location section:(NSUInteger)section;

/// Where the files whose blocks a value of @a valueKind names are (their
/// folder, their extension): an NPC's, a saber's, a vehicle weapon's, a
/// siege class's, a siege team's; NO for a value that names no block.
+ (BOOL)folder:(NSString *_Nullable *_Nullable)folder extension:(NSString *_Nullable *_Nullable)extension
    ofBlocksNamedBy:(UDExtValueKind)valueKind;

@end

NS_ASSUME_NONNULL_END
