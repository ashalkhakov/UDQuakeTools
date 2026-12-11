/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtFileEditing.m — an ext_data file kept as a fresh read of its text as
 * it is edited: the blocks after an edit moved, the edited one read again
 * as the game reads it (UDExtFileReading.h).
 */

#import "UDExtFileReading.h"

@interface UDExtFile ()
- (void)_setText:(NSData *)text;
- (UDExtReader *)_readerOf:(NSData *)text;
- (UDExtBlock *)_blockNamedBy:(UDConfigToken *)nameToken reader:(UDExtReader *)reader walk:(UDExtReader *)walk
                            p:(const char *_Nullable *_Nonnull)p;
@end

@implementation UDExtFile (UDExtEditing)

/// The text made @a text, and every block moved as @a edit moves what
/// follows it.
- (void)_takeText:(NSData *)text followingEdit:(UDTextEdit *)edit except:(nullable UDExtBlock *)except {
    [self _setText:text];
    for (UDExtBlock *block in self.blocks) {
        if (block != except) [block followEdit:edit];
    }
}

/// The block whose name (or '{') is at @a location, read from the text as
/// it is now.
- (UDExtBlock *)_blockAt:(NSUInteger)location {
    UDExtReader *reader = [self _readerOf:self.text];
    UDExtReader *walk = [self _readerOf:self.text];
    const char *p = walk.start + location;
    UDX_COM_ParseExt(walk, &p, YES);
    UDConfigToken *first = walk.lastToken;
    if (self.kind == UDExtKindWeapons || self.kind == UDExtKindItems) {
        [reader beginParseSession:@""];
        const char *holdBuf = reader.start + NSMaxRange(first.range);
        return [self _datBlockOpenedBy:first reader:reader holdBuf:&holdBuf];
    }
    return [self _blockNamedBy:first reader:reader walk:walk p:&p];
}

/// The blocks made @a blocks, the file's problems theirs.
- (void)_takeBlocks:(NSArray<UDExtBlock *> *)blocks {
    NSMutableArray<UDConfigProblem *> *problems = [NSMutableArray array];
    for (UDExtBlock *block in blocks) [problems addObjectsFromArray:block.problems];
    [self _setBlocks:blocks problems:problems];
}

- (void)followEdit:(UDTextEdit *)edit text:(NSData *)text rereading:(NSUInteger)index {
    UDExtBlock *edited = index < self.blocks.count ? self.blocks[index] : nil;
    [self _takeText:text followingEdit:edit except:nil];
    NSMutableArray<UDExtBlock *> *blocks = [self.blocks mutableCopy];
    if (edited != nil) blocks[index] = [self _blockAt:edited.nameToken.range.location];
    [self _takeBlocks:blocks];
}

- (void)followEdit:(UDTextEdit *)edit text:(NSData *)text insertingBlockAt:(NSUInteger)location index:(NSUInteger)index {
    [self _takeText:text followingEdit:edit except:nil];
    NSMutableArray<UDExtBlock *> *blocks = [self.blocks mutableCopy];
    [blocks insertObject:[self _blockAt:location] atIndex:MIN(index, blocks.count)];
    [self _takeBlocks:blocks];
}

- (void)followEdit:(UDTextEdit *)edit text:(NSData *)text removingBlock:(NSUInteger)index {
    NSMutableArray<UDExtBlock *> *blocks = [self.blocks mutableCopy];
    UDExtBlock *removed = index < blocks.count ? blocks[index] : nil;
    if (removed) [blocks removeObjectAtIndex:index];
    [self _setBlocks:blocks problems:@[]];
    [self _takeText:text followingEdit:edit except:removed];
    [self _takeBlocks:blocks];
}

@end
