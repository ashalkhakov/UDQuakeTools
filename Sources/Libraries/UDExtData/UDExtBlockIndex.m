/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtBlockIndex.m
 */

#import "UDExtBlockIndex.h"

@interface UDExtNamedBlock ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite, copy) NSString *path;
@property (nonatomic, readwrite) NSRange range;
@property (nonatomic, readwrite) int line;
@end

@implementation UDExtNamedBlock
@end

@implementation UDExtBlockIndex {
    __weak id<UDExtFiles> _files;
    NSMutableDictionary<NSNumber *, NSArray<UDExtNamedBlock *> *> *_blocks;
}

- (instancetype)initWithFiles:(id<UDExtFiles>)files {
    if (!(self = [super init])) return nil;
    _files = files;
    _blocks = [NSMutableDictionary dictionary];
    return self;
}

- (NSArray<UDExtNamedBlock *> *)blocksNamedBy:(UDExtValueKind)valueKind {
    NSArray<UDExtNamedBlock *> *known = _blocks[@(valueKind)];
    if (known != nil) return known;
    id<UDExtFiles> files = _files;
    NSString *folder = nil, *extension = nil;
    NSMutableArray<UDExtNamedBlock *> *blocks = [NSMutableArray array];
    if (files != nil && [UDExtSource folder:&folder extension:&extension ofBlocksNamedBy:valueKind]) {
        for (NSString *path in [files pathsInFolder:folder extension:extension]) {
            NSData *text = [files dataOfPath:path];
            if (text == nil) continue;
            // their names alone: what they name in turn is not looked for
            UDExtSource *source = [UDExtSource sourceOfText:text path:path];
            for (NSString *name in source.blockNames) {
                UDExtNamedBlock *block = [[UDExtNamedBlock alloc] init];
                block.name = name;
                block.path = path;
                block.range = [source rangeOfBlockNamed:name];
                block.line = UDConfigLineAt(text, block.range.location);
                [blocks addObject:block];
            }
        }
    }
    _blocks[@(valueKind)] = blocks;
    return blocks;
}

- (NSArray<UDExtNamedBlock *> *)blocksNamed:(NSString *)name namedBy:(UDExtValueKind)valueKind {
    NSMutableArray<UDExtNamedBlock *> *found = [NSMutableArray array];
    for (UDExtNamedBlock *block in [self blocksNamedBy:valueKind]) {
        if ([block.name caseInsensitiveCompare:name] == NSOrderedSame) [found addObject:block];
    }
    return found;
}

- (NSArray<NSString *> *)namesOfBlocksNamedBy:(UDExtValueKind)valueKind {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (UDExtNamedBlock *block in [self blocksNamedBy:valueKind]) {
        if ([seen containsObject:block.name.lowercaseString]) continue;
        [seen addObject:block.name.lowercaseString];
        [names addObject:block.name];
    }
    return names;
}

- (BOOL)hasBlockNamed:(NSString *)name namedBy:(UDExtValueKind)valueKind {
    return [self blocksNamed:name namedBy:valueKind].count > 0;
}

- (void)forget {
    [_blocks removeAllObjects];
}

@end
