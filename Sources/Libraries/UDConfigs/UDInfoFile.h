/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDInfoFile.h — a file of info blocks, as Quake 3's UI reads its arenas
 * (scripts/arenas.txt and scripts/<name>.arena; ioq3's UI_ParseInfos): each
 * "{ key value … }" an info string (Info_SetValueForKey), a key's value the
 * rest of its line's first token ("<NULL>" where it has none).
 *
 * Not in the engine: the tokens as the file has them, and the edits that
 * change a key's or a value's token, or add or take out a pair's line or
 * a block's lines, and nothing else (UDConfigText), each made to the file
 * as it makes it: the block it is in reads its pairs again.
 */

#import <Foundation/Foundation.h>
#import "UDConfigText.h"

NS_ASSUME_NONNULL_BEGIN

/// MAX_ARENAS, MAX_ARENAS_TEXT (bg_public.h).
#define UD_MAX_ARENAS 1024
#define UD_MAX_ARENAS_TEXT 8192

/// A key and its value as the file has them.
@interface UDInfoPair : NSObject
@property (nonatomic, readonly) UDConfigToken *key;
/// Its value's token; nil where its line has none.
@property (nonatomic, readonly, nullable) UDConfigToken *value;
/// The value the engine sets: its token's, "<NULL>" where it has none.
@property (nonatomic, readonly) NSString *valueText;
@end

/// A block ("{ … }") as the file has it, and the info string it makes.
@interface UDInfo : NSObject
@property (nonatomic, readonly) UDConfigToken *open;
/// Its "}"; nil where the file ends before it.
@property (nonatomic, readonly, nullable) UDConfigToken *close;
@property (nonatomic, readonly) NSArray<UDInfoPair *> *pairs;
/// The info string ("\\key\\value…", the newest pair first).
@property (nonatomic, readonly) NSString *infoString;
/// Info_ValueForKey: @a key's value (case ignored), "" for none.
- (NSString *)infoValueForKey:(NSString *)key;
/// Its map's levelshot, as the game's UI finds it ("levelshots/<map>",
/// an image's name without its extension); nil where it names no map.
@property (nonatomic, readonly, nullable) NSString *levelshotName;
@end

/// Which of a pair's tokens an edit writes.
typedef NS_ENUM(NSInteger, UDInfoField) { UDInfoFieldKey, UDInfoFieldValue };

@interface UDInfoFile : NSObject

/// UI_LoadArenasFromFile, UI_ParseInfos: @a text (the file named @a name)
/// read, as many blocks as MAX_ARENAS.
+ (instancetype)infoFileOfText:(NSData *)text name:(NSString *)name;

@property (nonatomic, readonly, copy) NSString *name;
/// Its text as it is now: the one it was read from, each edit made to it.
@property (nonatomic, readonly, copy) NSData *text;
/// The blocks the engine takes (the infos), in order.
@property (nonatomic, readonly) NSArray<UDInfo *> *infos;
/// What the engine printed reading it (and setting its values).
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;

/// @a value as a token writes it: a word as it is, anything else quoted;
/// nil where the game cannot read and set it (a line break in it, or one
/// of the characters Info_SetValueForKey refuses: a backslash, ; or "), or it is empty.
+ (nullable NSString *)tokenTextOf:(NSString *)value;
/// What a new arena is written with: a map, its long name, its type (each
/// a key and its value), to be typed over.
+ (NSArray<NSArray<NSString *> *> *)pairsOfNewArena;

/// The edit that makes the pair at @a pair of the block at @a info's
/// @a field @a value (a value its line lacks added after its key), made
/// to the file; nil, nothing changed and why in @a problem, where it is no
/// token.
- (nullable UDTextEdit *)setField:(UDInfoField)field ofPair:(NSUInteger)pair info:(NSUInteger)info to:(NSString *)value problem:(NSString *_Nullable *_Nullable)problem;
/// The edit that takes the pair's value out, and what is between it and its
/// key (setField:'s Undo where its line lacked one), made to the file; nil
/// where it has none.
- (nullable UDTextEdit *)removeValueOfPair:(NSUInteger)pair info:(NSUInteger)info;
/// The edit that adds the line "key value" after the block's last pair (as
/// it is indented), made to the file.
- (nullable UDTextEdit *)addPair:(NSString *)key value:(NSString *)value toInfo:(NSUInteger)info problem:(NSString *_Nullable *_Nullable)problem;
/// The edit that takes the pair's line out (its tokens alone where
/// something else is on it), made to the file.
- (nullable UDTextEdit *)removePair:(NSUInteger)pair ofInfo:(NSUInteger)info;
/// The edit that puts back @a lines (what removePair: took out) at
/// @a location, read as the pair at @a pair of the block at @a info.
- (nullable UDTextEdit *)insertPairText:(NSString *)lines at:(NSUInteger)location pair:(NSUInteger)pair info:(NSUInteger)info;

/// The edit that adds a block of @a pairs (each a key and its value) after
/// the last one, made to the file.
- (nullable UDTextEdit *)addInfoWithPairs:(NSArray<NSArray<NSString *> *> *)pairs problem:(NSString *_Nullable *_Nullable)problem;
/// The edit that takes the block at @a info's lines out, made to the file.
- (nullable UDTextEdit *)removeInfo:(NSUInteger)info;
/// The edit that puts back @a lines (what removeInfo: took out) at
/// @a location, read as the block at @a info.
- (nullable UDTextEdit *)insertInfoText:(NSString *)lines at:(NSUInteger)location info:(NSUInteger)info;

@end

NS_ASSUME_NONNULL_END
