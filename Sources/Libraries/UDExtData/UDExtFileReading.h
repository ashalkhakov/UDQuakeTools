/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtFileReading.h — not public: what the readers of the kinds share with
 * the file. The rows Data/extdata.json is compiled into (UDExtKeyTables.inc,
 * Scripts/gen-ext-data-tables.py); a key's way of being read in each game; a
 * block as it is read; the reader of a block, whose kinds' halves are in
 * UDExtVehicles.m, UDExtSabers.m, UDExtNPCs.m and UDExtDat.m.
 */

#import "UDExtFile.h"
#import "UDSiegeFile.h"
#import "UDExtTokenizer.h"

NS_ASSUME_NONNULL_BEGIN

#pragma mark - The data's rows

/// How a key's value is read (the data's readModes).
typedef NS_ENUM(NSInteger, UDExtReadMode) {
    UDExtReadNone,              // the game does not read the key
    UDExtReadWord,
    UDExtReadInt,
    UDExtReadIntOrSkip,
    UDExtReadFloat,
    UDExtReadFloatOrSkip,
    UDExtReadSkipLine,
    UDExtReadBlades,
    UDExtReadFamily,
    UDExtReadRgba,
    UDExtReadScale,
    UDExtReadAxisScale,
    UDExtReadInts3,
    UDExtReadFloats3OrSkip,
};

/// What a number must be: at least a, more than a, or from a to b.
typedef NS_ENUM(NSInteger, UDExtCheckRule) {
    UDExtCheckNone,
    UDExtCheckAtLeast,
    UDExtCheckAbove,
    UDExtCheckFromTo,
};

typedef struct UDExtCheck {
    UDExtCheckRule rule;
    double a, b;
} UDExtCheck;

/// A key of the data: its value's kind, its games (UDExtGame), its table
/// (-1 for none), how each game reads it and checks it, weapons.dat's and
/// items.dat's range, longest value (-1 for any) and whether it names its
/// block.
typedef struct UDExtKeyRow {
    const char *name;
    UDExtValueKind kind;
    unsigned games;
    int table;
    UDExtReadMode readSP, readMP;
    UDExtCheck checkSP, checkMP, range;
    int maxLength;
    BOOL namesBlock;
    const char *summary;
} UDExtKeyRow;

/// The table a kind of value takes in each game.
typedef struct UDExtValueTableRow {
    UDExtValueKind kind;
    int tableSP, tableMP;
} UDExtValueTableRow;

/// A single player blade key's prefix.
typedef struct UDExtFamilyRow {
    const char *prefix;
    UDExtReadMode read;
    UDExtValueKind kind;
} UDExtFamilyRow;

typedef struct UDExtSiegeKeyRow {
    UDSiegeKind file;
    UDSiegeRole role;
    const char *name;
    UDExtValueKind kind;
    int table;
    const char *summary;
} UDExtSiegeKeyRow;

extern const int UDExtTokenBytes;
extern const int UDExtMaxBlades;
extern const int UDExtSiegeClassesPerTeam;
extern const int UDExtSiegeClassFileBytes;
extern const int UDExtSiegeTeamFileBytes;
extern const int UDExtSiegeMapFileBytes;

/// The names of the data's table @a table (its index), nil for -1.
NSArray<NSString *> *_Nullable UDExtNamesOfTable(int table);
/// The names customRGBA takes instead of four numbers.
NSArray<NSString *> *UDExtRandomTintNames(void);
/// The single player blade key prefixes, in the order they are tried.
const UDExtFamilyRow *UDExtSaberFamilies(size_t *count);
/// The siege keys of the data.
const UDExtSiegeKeyRow *UDExtSiegeKeys(size_t *count);

#pragma mark - Keys and blocks

@interface UDExtKey ()
/// Its row of the data, NULL for a key made otherwise.
@property (nonatomic, readonly, nullable) const UDExtKeyRow *row;
/// How @a game reads it.
- (UDExtReadMode)readModeIn:(UDExtGame)game;
/// What @a game checks its number against.
- (UDExtCheck)checkIn:(UDExtGame)game;
@end

@interface UDExtBlock ()
@property (nonatomic, readwrite) UDConfigToken *nameToken;
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite, nullable) UDConfigToken *openToken;
@property (nonatomic, readwrite, nullable) UDConfigToken *closeToken;
@property (nonatomic, readwrite) NSArray<UDExtEntry *> *entries;
@property (nonatomic, readwrite) NSRange range;
@property (nonatomic, readwrite) BOOL isValid;
@property (nonatomic, readwrite) NSArray<UDConfigProblem *> *problems;
/// Moved (its tokens, its range, its problems) as @a edit moves what
/// follows it.
- (void)followEdit:(UDTextEdit *)edit;
@end

@interface UDExtEntry ()
- (instancetype)initWithKeyToken:(UDConfigToken *)keyToken valueTokens:(NSArray<UDConfigToken *> *)valueTokens
                             key:(nullable UDExtKey *)key;
@end

/// A block as its reader reads it: its tokens, its entries and its
/// messages as they come.
@interface UDExtBlockBuilder : NSObject
/// @a nameToken: its name (weapons.dat's and items.dat's: its '{').
- (instancetype)initWithNameToken:(UDConfigToken *)nameToken;
@property (nonatomic, readonly) UDConfigToken *nameToken;
/// Its name where it is not its name token's (weapons.dat's and
/// items.dat's: a key's value, "" before one).
@property (nonatomic, copy, nullable) NSString *blockName;
@property (nonatomic, nullable) UDConfigToken *openToken;
@property (nonatomic, nullable) UDConfigToken *closeToken;
/// Whether the game takes it.
@property (nonatomic) BOOL valid;
/// An entry of @a keyToken and @a valueTokens (their empty ones left out),
/// @a key what it is.
- (void)addEntryOfKeyToken:(UDConfigToken *)keyToken values:(NSArray<UDConfigToken *> *)valueTokens
                       key:(nullable UDExtKey *)key;
- (void)addWarning:(NSString *)message at:(NSUInteger)location;
- (void)addError:(NSString *)message at:(NSUInteger)location;
/// The block, @a end where the reading (or the walk) stopped when it found
/// no '}'.
- (UDExtBlock *)blockEndingAt:(NSUInteger)end;
@end

#pragma mark - Reading

/// The reader of a file's blocks, in one game: the walk that finds them,
/// and the reading of each, as the kinds' readers do it.
@interface UDExtBlockReader : NSObject
- (instancetype)initWithText:(NSData *)text kind:(UDExtKind)kind game:(UDExtGame)game;
@property (nonatomic, readonly) UDExtKind kind;
@property (nonatomic, readonly) UDExtGame game;
/// The file's blocks.
- (NSArray<UDExtBlock *> *)blocks;
/// The block whose name (weapons.dat's and items.dat's: '{') is at
/// @a location, read alone.
- (UDExtBlock *)blockAt:(NSUInteger)location;

// What the kinds' readers share: the tokens of the block being read, and
// the block.
@property (nonatomic, readonly) UDExtTokenizer *tokenizer;
@property (nonatomic, readonly) UDExtBlockBuilder *builder;
/// The key of the kind named @a name in the game, nil for none.
- (nullable UDExtKey *)keyNamed:(NSString *)name;
/// A value read on the line after @a keyToken in @a mode (word, int,
/// float, their -or-skip ones, skip-line): its token, nil for none (and
/// the messages a missing number gives).
- (nullable UDConfigToken *)valueOf:(UDConfigToken *)keyToken mode:(UDExtReadMode)mode;
/// The '{' after a saber's or an NPC's name: NO, with a message, for none.
- (BOOL)openNamedBlock;
/// The next key of a saber's or an NPC's block (@a what, as the messages
/// name it): nil at its '}' (the block valid) or where the text ends first
/// (an error).
- (nullable UDConfigToken *)nextKeyOf:(NSString *)what;
/// A number @a check fails for: message C1 at @a value; NO for it.
- (BOOL)checkValue:(UDConfigToken *)value ofKey:(UDConfigToken *)keyToken mode:(UDExtReadMode)mode
             check:(UDExtCheck)check;
@end

/// Each kind's reading of a block, from just after its name (weapons.dat's
/// and items.dat's: its '{'), into the builder.
@interface UDExtBlockReader (UDExtKinds)
- (void)readVehicle;
- (void)readSaber;
- (void)readNPC;
/// weapons.dat's or items.dat's: NO where the file's reading ends with it.
- (BOOL)readDatBlock;
@end

@interface UDExtFile (UDExtReading)
- (void)_setText:(NSData *)text;
- (void)_setBlocks:(NSArray<UDExtBlock *> *)blocks problems:(NSArray<UDConfigProblem *> *)problems;
@end

/// The file kept as a fresh read of its text as it is edited, a block at a
/// time (UDExtSource's edits). Each block is read as if it were the one
/// wanted, so an edit in one leaves the others as they were read: they are
/// moved, and it is read again.
@interface UDExtFile (UDExtEditing)
/// @a text the text after @a edit: the blocks moved, the one at @a index
/// (NSNotFound for none) read again.
- (void)followEdit:(UDTextEdit *)edit text:(NSData *)text rereading:(NSUInteger)index;
/// @a text the text after @a edit, which wrote a block at @a location (its
/// name's, or its '{'): the blocks moved, it read as the block at @a index.
- (void)followEdit:(UDTextEdit *)edit text:(NSData *)text insertingBlockAt:(NSUInteger)location index:(NSUInteger)index;
/// @a text the text after @a edit, which took the block at @a index out.
- (void)followEdit:(UDTextEdit *)edit text:(NSData *)text removingBlock:(NSUInteger)index;
@end

/// The keys of @a kind, all games', in the data's order.
NSArray<UDExtKey *> *UDExtAllKeys(UDExtKind kind);
/// A key of the data's @a row.
UDExtKey *UDExtKeyOfRow(const UDExtKeyRow *row);
UDExtKey *UDExtMakeKey(NSString *name, NSArray<NSNumber *> *valueKinds, NSString *summary, UDExtGame games,
                       NSArray<NSString *> *_Nullable names);
/// The names a value of @a kind is one of in @a game, nil for any.
NSArray<NSString *> *_Nullable UDExtNamesOfValueKind(UDExtValueKind kind, UDExtGame game);

NS_ASSUME_NONNULL_END
