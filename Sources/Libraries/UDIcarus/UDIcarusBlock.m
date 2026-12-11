/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusBlock.m — BlockStream.cpp (OpenJK's codemp/icarus, IBIze's
 * writer; code/icarus, the game's reader), ported.
 */

#import "UDIcarusBlock.h"

/// IBI_HEADER_ID and its 0 (IBI_HEADER_ID_LENGTH), IBI_VERSION.
static const char UDIcarusHeader[4] = { 'I', 'B', 'I', 0 };
static const float UDIcarusVersion = 1.57f;

static uint32_t UDLittle32(uint32_t value) {
    return NSSwapHostIntToLittle(value);
}

@implementation UDIcarusMember

- (instancetype)initWithID:(int)memberID data:(NSData *)data {
    self = [super init];
    if (self) {
        _memberID = memberID;
        _data = [data copy];
    }
    return self;
}

+ (instancetype)memberWithID:(int)memberID float:(float)value {
    uint32_t bits;
    memcpy(&bits, &value, sizeof bits);
    bits = UDLittle32(bits);
    return [[self alloc] initWithID:memberID data:[NSData dataWithBytes:&bits length:sizeof bits]];
}

+ (instancetype)memberWithID:(int)memberID int:(int)value {
    uint32_t bits = UDLittle32((uint32_t)value);
    return [[self alloc] initWithID:memberID data:[NSData dataWithBytes:&bits length:sizeof bits]];
}

+ (instancetype)memberWithID:(int)memberID string:(NSString *)value {
    NSMutableData *data = [[value dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES] mutableCopy];
    [data appendBytes:"" length:1];
    return [[self alloc] initWithID:memberID data:data];
}

- (uint32_t)_bits {
    uint32_t bits = 0;
    if (_data.length >= sizeof bits) memcpy(&bits, _data.bytes, sizeof bits);
    return NSSwapLittleIntToHost(bits);
}

- (float)floatValue {
    uint32_t bits = [self _bits];
    float value;
    memcpy(&value, &bits, sizeof value);
    return value;
}

- (int)intValue {
    return (int)[self _bits];
}

- (NSString *)stringValue {
    const char *bytes = _data.bytes;
    NSUInteger length = 0;
    while (length < _data.length && bytes[length] != 0) length++;
    return [[NSString alloc] initWithBytes:bytes length:length encoding:NSISOLatin1StringEncoding] ?: @"";
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<%d: %@>", _memberID, _data];
}

@end

@implementation UDIcarusBlock {
    NSMutableArray<UDIcarusMember *> *_members;
}

- (instancetype)initWithID:(int)blockID {
    self = [super init];
    if (self) {
        _blockID = blockID;
        _members = [NSMutableArray array];
    }
    return self;
}

- (NSArray<UDIcarusMember *> *)members {
    return _members;
}

- (void)addMember:(UDIcarusMember *)member {
    [_members addObject:member];
}

- (void)writeID:(int)memberID float:(float)value {
    [self addMember:[UDIcarusMember memberWithID:memberID float:value]];
}

- (void)writeID:(int)memberID int:(int)value {
    [self addMember:[UDIcarusMember memberWithID:memberID int:value]];
}

- (void)writeID:(int)memberID string:(NSString *)value {
    [self addMember:[UDIcarusMember memberWithID:memberID string:value]];
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<block %d %@>", _blockID, _members];
}

@end

@implementation UDIcarusBlockStream

static void UDAppend32(NSMutableData *data, uint32_t value) {
    value = UDLittle32(value);
    [data appendBytes:&value length:sizeof value];
}

+ (NSData *)dataOfBlocks:(NSArray<UDIcarusBlock *> *)blocks {
    NSMutableData *data = [NSMutableData data];
    // CBlockStream::Create
    [data appendBytes:UDIcarusHeader length:sizeof UDIcarusHeader];
    uint32_t version;
    memcpy(&version, &UDIcarusVersion, sizeof version);
    UDAppend32(data, version);
    // WriteBlock, WriteMember
    for (UDIcarusBlock *block in blocks) {
        UDAppend32(data, (uint32_t)block.blockID);
        UDAppend32(data, (uint32_t)block.members.count);
        unsigned char flags = block.flags;
        [data appendBytes:&flags length:1];
        for (UDIcarusMember *member in block.members) {
            UDAppend32(data, (uint32_t)member.memberID);
            UDAppend32(data, (uint32_t)member.data.length);
            [data appendData:member.data];
        }
    }
    return data;
}

+ (BOOL)isBlockStream:(NSData *)data {
    return data.length >= sizeof UDIcarusHeader && memcmp(data.bytes, UDIcarusHeader, sizeof UDIcarusHeader) == 0;
}

/// The int at @a pos (LittleLong); NO past the end.
static BOOL UDRead32(NSData *data, NSUInteger *pos, uint32_t *value) {
    if (*pos + 4 > data.length) return NO;
    memcpy(value, (const char *)data.bytes + *pos, 4);
    *value = NSSwapLittleIntToHost(*value);
    *pos += 4;
    return YES;
}

+ (NSArray<UDIcarusBlock *> *)blocksOfData:(NSData *)data problem:(NSString **)problem {
    // Open: the header and the version
    NSUInteger pos = 0;
    uint32_t versionBits = 0;
    if (data.length < sizeof UDIcarusHeader || strncmp(data.bytes, UDIcarusHeader, sizeof UDIcarusHeader) != 0) {
        if (problem) *problem = @"This is no ICARUS script the game reads: it does not start with IBI.";
        return nil;
    }
    pos = sizeof UDIcarusHeader;
    float version = 0;
    if (UDRead32(data, &pos, &versionBits)) memcpy(&version, &versionBits, sizeof version);
    if (version != UDIcarusVersion) {
        if (problem) *problem = [NSString stringWithFormat:@"This is no ICARUS script the game reads: its version is %g, not 1.57.", version];
        return nil;
    }
    // ReadBlock while a block is available
    NSMutableArray<UDIcarusBlock *> *blocks = [NSMutableArray array];
    while (pos < data.length) {
        uint32_t blockID, count;
        if (!UDRead32(data, &pos, &blockID) || !UDRead32(data, &pos, &count) || pos + 1 > data.length) {
            if (problem) *problem = [NSString stringWithFormat:@"Block %lu runs past the file's end.", (unsigned long)blocks.count + 1];
            return nil;
        }
        unsigned char flags = ((const unsigned char *)data.bytes)[pos++];
        // a block of no members' count stops the game's reading
        if ((int)count < 0) break;
        UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:(int)blockID];
        block.flags = flags;
        for (uint32_t i = 0; i < count; i++) {
            uint32_t memberID, size;
            if (!UDRead32(data, &pos, &memberID) || !UDRead32(data, &pos, &size) || pos + size > data.length) {
                if (problem) *problem = [NSString stringWithFormat:@"Block %lu runs past the file's end.", (unsigned long)blocks.count + 1];
                return nil;
            }
            // ID_RANDOM's data the game makes Q3_INFINITE (randomised when
            // first checked); here it is kept as written
            [block addMember:[[UDIcarusMember alloc] initWithID:(int)memberID
                                                           data:[data subdataWithRange:NSMakeRange(pos, size)]]];
            pos += size;
        }
        [blocks addObject:block];
    }
    return blocks;
}

@end
