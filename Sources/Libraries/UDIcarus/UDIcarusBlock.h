/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusBlock.h — an ICARUS script's compiled form, the block stream
 * (BlockStream.cpp, ported): the blocks IBIze writes, each an ID and its
 * members (an ID and its data), in an .IBI file ("IBI", version 1.57) as
 * the games read it (CBlockStream::Open, ReadBlock).
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// The token, ID and type numbers of the block stream (tokenizer.h's,
/// interpreter.h's enums; the games' CIcarus has the same numbers).
typedef NS_ENUM(int, UDIcarusID) {
    UDIcarusTK_EOF = -1,
    UDIcarusTK_UNDEFINED,
    UDIcarusTK_COMMENT,
    UDIcarusTK_EOL,
    UDIcarusTK_CHAR,
    UDIcarusTK_STRING,
    UDIcarusTK_INT,
    UDIcarusTK_FLOAT,
    UDIcarusTK_IDENTIFIER,
    UDIcarusTK_USERDEF,

    UDIcarusTK_BLOCK_START = UDIcarusTK_USERDEF,
    UDIcarusTK_BLOCK_END,
    UDIcarusTK_VECTOR_START,
    UDIcarusTK_VECTOR_END,
    UDIcarusTK_OPEN_PARENTHESIS,
    UDIcarusTK_CLOSED_PARENTHESIS,
    UDIcarusTK_VECTOR,
    UDIcarusTK_GREATER_THAN,
    UDIcarusTK_LESS_THAN,
    UDIcarusTK_EQUALS,
    UDIcarusTK_NOT,
    UDIcarusNUM_USER_TOKENS,

    UDIcarusID_AFFECT = UDIcarusNUM_USER_TOKENS,
    UDIcarusID_SOUND,
    UDIcarusID_MOVE,
    UDIcarusID_ROTATE,
    UDIcarusID_WAIT,
    UDIcarusID_BLOCK_START,
    UDIcarusID_BLOCK_END,
    UDIcarusID_SET,
    UDIcarusID_LOOP,
    UDIcarusID_LOOPEND,
    UDIcarusID_PRINT,
    UDIcarusID_USE,
    UDIcarusID_FLUSH,
    UDIcarusID_RUN,
    UDIcarusID_KILL,
    UDIcarusID_REMOVE,
    UDIcarusID_CAMERA,
    UDIcarusID_GET,
    UDIcarusID_RANDOM,
    UDIcarusID_IF,
    UDIcarusID_ELSE,
    UDIcarusID_REM,
    UDIcarusID_TASK,
    UDIcarusID_DO,
    UDIcarusID_DECLARE,
    UDIcarusID_FREE,
    UDIcarusID_DOWAIT,
    UDIcarusID_SIGNAL,
    UDIcarusID_WAITSIGNAL,
    UDIcarusID_PLAY,
    UDIcarusID_TAG,
    UDIcarusID_EOF,
    UDIcarusNUM_IDS,

    UDIcarusTYPE_WAIT_COMPLETE = UDIcarusNUM_IDS,
    UDIcarusTYPE_WAIT_TRIGGERED,
    UDIcarusTYPE_ANGLES,
    UDIcarusTYPE_ORIGIN,
    UDIcarusTYPE_INSERT,
    UDIcarusTYPE_FLUSH,
    UDIcarusTYPE_PAN,
    UDIcarusTYPE_ZOOM,
    UDIcarusTYPE_MOVE,
    UDIcarusTYPE_FADE,
    UDIcarusTYPE_PATH,
    UDIcarusTYPE_ENABLE,
    UDIcarusTYPE_DISABLE,
    UDIcarusTYPE_SHAKE,
    UDIcarusTYPE_ROLL,
    UDIcarusTYPE_TRACK,
    UDIcarusTYPE_DISTANCE,
    UDIcarusTYPE_FOLLOW,
    UDIcarusTYPE_VARIABLE,
    UDIcarusTYPE_EOF,
    UDIcarusNUM_TYPES,
};

/// A block's member (CBlockMember): its ID and its data, as written.
@interface UDIcarusMember : NSObject
- (instancetype)initWithID:(int)memberID data:(NSData *)data;
+ (instancetype)memberWithID:(int)memberID float:(float)value;
+ (instancetype)memberWithID:(int)memberID int:(int)value;
/// A string's bytes and its 0 (CBlock::Write's strlen + 1).
+ (instancetype)memberWithID:(int)memberID string:(NSString *)value;
@property (nonatomic, readonly) int memberID;
@property (nonatomic, readonly) NSData *data;
/// The data as a float, an int (four bytes, little endian), a string (up
/// to its 0, Latin-1).
@property (nonatomic, readonly) float floatValue;
@property (nonatomic, readonly) int intValue;
@property (nonatomic, readonly) NSString *stringValue;
@end

/// A block (CBlock): its ID, its flags (0 as IBIze writes it), its members.
@interface UDIcarusBlock : NSObject
- (instancetype)initWithID:(int)blockID;
@property (nonatomic, readonly) int blockID;
@property (nonatomic) unsigned char flags;
@property (nonatomic, readonly) NSArray<UDIcarusMember *> *members;
- (void)addMember:(UDIcarusMember *)member;
/// CBlock::Write's overloads.
- (void)writeID:(int)memberID float:(float)value;
- (void)writeID:(int)memberID int:(int)value;
- (void)writeID:(int)memberID string:(NSString *)value;
@end

/// The .IBI file (CBlockStream).
@interface UDIcarusBlockStream : NSObject
/// The file IBIze writes of @a blocks: "IBI" and its 0, the version
/// (1.57), then each block (its ID, its members' count, its flags, each
/// member's ID, size and data), little endian.
+ (NSData *)dataOfBlocks:(NSArray<UDIcarusBlock *> *)blocks;
/// The blocks the games read of @a data (Open, then ReadBlock while a block
/// is available); nil, and why in @a problem, where Open refuses it (its
/// header, its version) or a block runs past the file's end.
+ (nullable NSArray<UDIcarusBlock *> *)blocksOfData:(NSData *)data problem:(NSString *_Nullable *_Nullable)problem;
/// Whether @a data starts as an .IBI does.
+ (BOOL)isBlockStream:(NSData *)data;
@end

NS_ASSUME_NONNULL_END
