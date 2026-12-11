/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusBlock.m — a compiled ICARUS script's blocks and its file.
 */

#import "UDIcarusBlock.h"

_Static_assert(UDIcarusNUM_USER_TOKENS == 19 && UDIcarusID_EOF == 50 && UDIcarusTYPE_VARIABLE == 69
               && UDIcarusNUM_TYPES == 71, "the codes are the file's");

/// The file starts with these bytes, then the version.
static const unsigned char UDIcarusMagic[4] = { 'I', 'B', 'I', 0 };
static const float UDIcarusVersion = 1.57f;

static uint32_t UDReadWord(const unsigned char *bytes) {
    return (uint32_t)bytes[0] | (uint32_t)bytes[1] << 8 | (uint32_t)bytes[2] << 16 | (uint32_t)bytes[3] << 24;
}

static void UDAppendWord(NSMutableData *data, uint32_t word) {
    unsigned char bytes[4] = { (unsigned char)word, (unsigned char)(word >> 8), (unsigned char)(word >> 16),
                               (unsigned char)(word >> 24) };
    [data appendBytes:bytes length:4];
}

static uint32_t UDWordOfFloat(float value) {
    uint32_t word;
    memcpy(&word, &value, sizeof word);
    return word;
}

static float UDFloatOfWord(uint32_t word) {
    float value;
    memcpy(&value, &word, sizeof value);
    return value;
}

@implementation UDIcarusMember

- (instancetype)initWithID:(int)memberID data:(NSData *)data {
    if ((self = [super init])) {
        _memberID = memberID;
        _data = [data copy];
    }
    return self;
}

+ (instancetype)memberWithID:(int)memberID word:(uint32_t)word {
    NSMutableData *data = [NSMutableData dataWithCapacity:4];
    UDAppendWord(data, word);
    return [[self alloc] initWithID:memberID data:data];
}

+ (instancetype)memberWithID:(int)memberID float:(float)value {
    return [self memberWithID:memberID word:UDWordOfFloat(value)];
}

+ (instancetype)memberWithID:(int)memberID int:(int)value {
    return [self memberWithID:memberID word:(uint32_t)value];
}

+ (instancetype)memberWithID:(int)memberID string:(NSString *)value {
    NSMutableData *data = [[value dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES] mutableCopy]
        ?: [NSMutableData data];
    [data appendBytes:"" length:1];
    return [[self alloc] initWithID:memberID data:data];
}

- (uint32_t)word {
    return _data.length >= 4 ? UDReadWord(_data.bytes) : 0;
}

- (float)floatValue {
    return UDFloatOfWord([self word]);
}

- (int)intValue {
    return (int)[self word];
}

- (NSString *)stringValue {
    const char *bytes = _data.bytes;
    const char *zero = _data.length ? memchr(bytes, 0, _data.length) : NULL;
    NSUInteger length = zero ? (NSUInteger)(zero - bytes) : _data.length;
    return [[NSString alloc] initWithBytes:bytes length:length encoding:NSISOLatin1StringEncoding] ?: @"";
}

@end

@implementation UDIcarusBlock {
    NSMutableArray<UDIcarusMember *> *_members;
}

- (instancetype)initWithID:(int)blockID {
    if ((self = [super init])) {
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

@end

@implementation UDIcarusBlockStream

+ (NSData *)dataOfBlocks:(NSArray<UDIcarusBlock *> *)blocks {
    NSMutableData *data = [NSMutableData dataWithBytes:UDIcarusMagic length:sizeof UDIcarusMagic];
    UDAppendWord(data, UDWordOfFloat(UDIcarusVersion));
    for (UDIcarusBlock *block in blocks) {
        UDAppendWord(data, (uint32_t)block.blockID);
        UDAppendWord(data, (uint32_t)block.members.count);
        unsigned char flags = block.flags;
        [data appendBytes:&flags length:1];
        for (UDIcarusMember *member in block.members) {
            UDAppendWord(data, (uint32_t)member.memberID);
            UDAppendWord(data, (uint32_t)member.data.length);
            [data appendData:member.data];
        }
    }
    return data;
}

+ (BOOL)isBlockStream:(NSData *)data {
    return data.length >= sizeof UDIcarusMagic && memcmp(data.bytes, UDIcarusMagic, sizeof UDIcarusMagic) == 0;
}

+ (NSArray<UDIcarusBlock *> *)blocksOfData:(NSData *)data problem:(NSString **)problem {
    if (![self isBlockStream:data]) {
        if (problem) *problem = @"This is no ICARUS script the game reads: it does not start with IBI.";
        return nil;
    }
    const unsigned char *bytes = data.bytes;
    NSUInteger length = data.length;
    float version = length >= 8 ? UDFloatOfWord(UDReadWord(bytes + 4)) : 0.0f;
    if (length < 8 || version != UDIcarusVersion) {
        if (problem) {
            *problem = [NSString stringWithFormat:@"This is no ICARUS script the game reads: its version is %g, not 1.57.",
                                                  (double)version];
        }
        return nil;
    }
    NSMutableArray<UDIcarusBlock *> *blocks = [NSMutableArray array];
    NSUInteger at = 8;
    while (at < length) {
        NSUInteger number = blocks.count + 1;
        if (length - at < 9) return [self truncatedBlock:number problem:problem];
        int blockID = (int)UDReadWord(bytes + at);
        int count = (int)UDReadWord(bytes + at + 4);
        unsigned char flags = bytes[at + 8];
        at += 9;
        if (count < 0) break;
        UDIcarusBlock *block = [[UDIcarusBlock alloc] initWithID:blockID];
        block.flags = flags;
        for (int i = 0; i < count; i++) {
            if (length - at < 8) return [self truncatedBlock:number problem:problem];
            int memberID = (int)UDReadWord(bytes + at);
            int32_t size = (int32_t)UDReadWord(bytes + at + 4);
            at += 8;
            if (size < 0 || (NSUInteger)size > length - at) return [self truncatedBlock:number problem:problem];
            [block addMember:[[UDIcarusMember alloc] initWithID:memberID
                                                           data:[data subdataWithRange:NSMakeRange(at, (NSUInteger)size)]]];
            at += (NSUInteger)size;
        }
        [blocks addObject:block];
    }
    return blocks;
}

+ (nullable NSArray<UDIcarusBlock *> *)truncatedBlock:(NSUInteger)number problem:(NSString **)problem {
    if (problem) *problem = [NSString stringWithFormat:@"Block %lu runs past the file's end.", (unsigned long)number];
    return nil;
}

@end
