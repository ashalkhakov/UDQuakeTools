/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtBlockIndex.h — the blocks a value names, where the games look for
 * them: the NPCs (ext_data/npcs/*.npc), sabers, vehicle weapons, siege
 * classes and teams, each by its name, in the files' order (the first of
 * a name is the one the games take).
 *
 * Not in the engine: the games join a kind's files and look a name up when
 * they want it; an editor asks what there is, and where.
 */

#import <Foundation/Foundation.h>
#import "UDExtSource.h"

NS_ASSUME_NONNULL_BEGIN

/// What an index reads: a folder's files, and a file's text.
@protocol UDExtFiles <NSObject>
/// The files under @a folder with @a extension (".npc"), in order.
- (NSArray<NSString *> *)pathsInFolder:(NSString *)folder extension:(NSString *)extension;
/// The file's text as it is now; nil, none.
- (nullable NSData *)dataOfPath:(NSString *)path;
@end

/// A block a value may name: its name, its file, its name's bytes and line.
@interface UDExtNamedBlock : NSObject
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly, copy) NSString *path;
@property (nonatomic, readonly) NSRange range;
/// The line its name is on (1 for the first).
@property (nonatomic, readonly) int line;
@end

@interface UDExtBlockIndex : NSObject <UDExtBlocks>

/// An index of @a files' blocks (not kept: it is the index's owner's).
- (instancetype)initWithFiles:(id<UDExtFiles>)files;

/// The blocks a value of @a valueKind names, in the files' order; empty
/// for a value that names none. Read once, until forget.
- (NSArray<UDExtNamedBlock *> *)blocksNamedBy:(UDExtValueKind)valueKind;
/// Those named @a name (case ignored): the first is the one the games take.
- (NSArray<UDExtNamedBlock *> *)blocksNamed:(NSString *)name namedBy:(UDExtValueKind)valueKind;
/// Their names, each once, in order.
- (NSArray<NSString *> *)namesOfBlocksNamedBy:(UDExtValueKind)valueKind;
/// The files changed: read them again when asked.
- (void)forget;

@end

NS_ASSUME_NONNULL_END
