/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusBlock.h — the blocks of a compiled ICARUS script (.IBI): the
 * codes the file holds, a block and its members, and the file itself.
 * The codes are Data/icarus.json's tokens, ids and types.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// The codes: tokens (TK_), statements and value functions (ID_), the words
/// written as numbers (TYPE_).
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

/// One member of a block: a code and its bytes (a float, an integer, or a
/// string and its zero byte), little endian.
@interface UDIcarusMember : NSObject
- (instancetype)initWithID:(int)memberID data:(NSData *)data;
+ (instancetype)memberWithID:(int)memberID float:(float)value;
+ (instancetype)memberWithID:(int)memberID int:(int)value;
/// The string's Latin-1 bytes, then a zero byte.
+ (instancetype)memberWithID:(int)memberID string:(NSString *)value;
@property (nonatomic, readonly) int memberID;
@property (nonatomic, readonly, copy) NSData *data;
/// The first four bytes as a float; 0 where there are fewer.
@property (nonatomic, readonly) float floatValue;
/// The first four bytes as an integer; 0 where there are fewer.
@property (nonatomic, readonly) int intValue;
/// The bytes before the first zero, as Latin-1.
@property (nonatomic, readonly, copy) NSString *stringValue;
@end

/// A statement as the file holds it: its code, its flags, its members.
@interface UDIcarusBlock : NSObject
- (instancetype)initWithID:(int)blockID;
@property (nonatomic, readonly) int blockID;
@property (nonatomic) unsigned char flags;
@property (nonatomic, readonly) NSArray<UDIcarusMember *> *members;
- (void)addMember:(UDIcarusMember *)member;
- (void)writeID:(int)memberID float:(float)value;
- (void)writeID:(int)memberID int:(int)value;
- (void)writeID:(int)memberID string:(NSString *)value;
@end

/// The .IBI file: a header, then the blocks.
@interface UDIcarusBlockStream : NSObject
/// The file of @a blocks.
+ (NSData *)dataOfBlocks:(NSArray<UDIcarusBlock *> *)blocks;
/// The blocks of @a data as the game reads them; nil, and why in @a
/// problem, where it does not.
+ (nullable NSArray<UDIcarusBlock *> *)blocksOfData:(NSData *)data problem:(NSString *_Nullable *_Nullable)problem;
/// Whether @a data starts as a compiled script does.
+ (BOOL)isBlockStream:(NSData *)data;
@end

NS_ASSUME_NONNULL_END
