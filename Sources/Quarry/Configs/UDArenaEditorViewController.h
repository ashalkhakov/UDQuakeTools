/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDArenaEditorViewController.h — Quake 3's arenas (scripts/arenas.txt,
 * scripts/*.arena) as tables: the arenas (their maps and names), the
 * chosen one's keys and values as the game reads them (UI_ParseInfos), and
 * its map's levelshot. Each edit writes its tokens alone, one Undo.
 */

#import "UDStructuredTextEditorViewController.h"
#import "UDInfoFile.h"

NS_ASSUME_NONNULL_BEGIN

/// The tab's issues' source: what the game printed reading the file.
extern NSString *const UDArenaSource;

@interface UDArenaEditorViewController : UDStructuredTextEditorViewController <NSTableViewDataSource, NSTableViewDelegate>

@property (weak) IBOutlet NSTableView *arenasTable;
@property (weak) IBOutlet NSTableView *pairsTable;
@property (weak) IBOutlet NSImageView *levelshotView;
@property (weak) IBOutlet NSTextField *statusField;

/// The file as read (and edited since).
@property (nonatomic, readonly, nullable) UDInfoFile *infoFile;
/// The arena shown (its index), -1 for none.
@property (nonatomic, readonly) NSInteger shownArena;

/// The shown arena's pair at @a pair's @a field made @a value, one Undo;
/// NO, and why in @a problem, where it cannot be.
- (BOOL)setField:(UDInfoField)field ofPair:(NSUInteger)pair to:(NSString *)value
         problem:(NSString *_Nullable *_Nullable)problem;

/// A block of a new arena after the last, chosen.
- (IBAction)addArena:(nullable id)sender;
/// The chosen arena's block taken out.
- (IBAction)removeArena:(nullable id)sender;
/// A key added to the chosen arena, its name being typed.
- (IBAction)addPair:(nullable id)sender;
/// The chosen key's line taken out.
- (IBAction)removePair:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
