/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDArenaEditorViewController.m
 */

#import "UDArenaEditorViewController.h"
#import "UDConfigEditing.h"
#import "UDWorkspaceItem.h"
#import "UDGameWorkspace.h"
#import "UDIdTech3Images.h"
#import "UDGuiPlayer.h"

NSString *const UDArenaSource = @"arenas";

/// A new arena's and a new key's names, to be typed over.
static NSString *const UDNewKey = @"key";
static NSString *const UDNewValue = @"value";

@interface UDArenaEditorViewController ()
@property (nonatomic, readwrite, nullable) UDInfoFile *infoFile;
/// The map whose levelshot is shown ("" for none).
@property (nonatomic, copy, nullable) NSString *levelshotMap;
@end

@implementation UDArenaEditorViewController

- (NSString *)viewerNibName {
    return @"UDArenaView";
}

- (NSView *)viewerFirstResponder {
    return self.arenasTable;
}

- (void)readText:(NSString *)text {
    NSInteger shown = self.arenasTable.selectedRow;
    self.infoFile = [UDInfoFile infoFileOfText:UDLatin1Data(text) name:self.item.path.lastPathComponent ?: @""];
    self.statusField.stringValue = @"";
    [self.arenasTable reloadData];
    NSInteger count = (NSInteger)self.infoFile.infos.count;
    if (count > 0) [self _chooseArena:MIN(MAX(shown, 0), count - 1)];
    [self _showFile];
}

- (NSInteger)shownArena {
    NSInteger row = self.arenasTable.selectedRow;
    return row >= 0 && row < (NSInteger)self.infoFile.infos.count ? row : -1;
}

- (nullable UDInfo *)_shownInfo {
    NSInteger arena = self.shownArena;
    return arena >= 0 ? self.infoFile.infos[(NSUInteger)arena] : nil;
}

- (void)_chooseArena:(NSInteger)arena {
    [self.arenasTable selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)arena] byExtendingSelection:NO];
    [self.arenasTable scrollRowToVisible:arena];
}

/// The arena at @a arena chosen, where another is (an Undo of its edit).
- (void)_showArena:(NSUInteger)arena {
    if (self.shownArena != (NSInteger)arena && arena < self.infoFile.infos.count) [self _chooseArena:(NSInteger)arena];
}

/// The tables as the file is, its problems the tab's issues.
- (void)_showFile {
    [self.arenasTable reloadData];
    [self.pairsTable reloadData];
    [self _showLevelshot];
    [self showProblems:self.infoFile.problems source:UDArenaSource];
    if (self.statusField.stringValue.length == 0) self.statusField.stringValue = [self _summary];
}

- (NSString *)_summary {
    NSUInteger count = self.infoFile.infos.count;
    return count == 1 ? @"1 arena" : [NSString stringWithFormat:@"%lu arenas", (unsigned long)count];
}

- (void)_showProblem:(nullable NSString *)problem {
    self.statusField.stringValue = problem ?: [self _summary];
    if (problem) NSBeep();
}

/// The shown arena's map's levelshot, as the game's UI finds it
/// ("levelshots/<map>").
- (void)_showLevelshot {
    NSString *map = [[self _shownInfo] infoValueForKey:@"map"] ?: @"";
    if (self.levelshotMap && [self.levelshotMap isEqualToString:map]) return;
    self.levelshotMap = map;
    UDImage *image = nil;
    UDGameWorkspace *workspace = self.workspace;
    if (map.length && workspace.fileSystem) {
        image = [UDImage ud_idTech3ImageNamed:[@"levelshots/" stringByAppendingString:map] game:workspace.game
                                   fileSystem:workspace.fileSystem problem:NULL];
    }
    self.levelshotView.image = image ? [UDGuiPlayer imageOf:image] : nil;
}

#pragma mark - The tables

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    if (tableView == self.arenasTable) return (NSInteger)self.infoFile.infos.count;
    return (NSInteger)[self _shownInfo].pairs.count;
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    NSString *identifier = column.identifier;
    if (tableView == self.arenasTable) {
        NSArray<UDInfo *> *infos = self.infoFile.infos;
        if (row < 0 || row >= (NSInteger)infos.count) return nil;
        return [infos[(NSUInteger)row] infoValueForKey:identifier];
    }
    NSArray<UDInfoPair *> *pairs = [self _shownInfo].pairs;
    if (row < 0 || row >= (NSInteger)pairs.count) return nil;
    UDInfoPair *pair = pairs[(NSUInteger)row];
    return [identifier isEqualToString:@"key"] ? pair.key.text : pair.valueText;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    if (notification.object != self.arenasTable) return;
    [self.pairsTable reloadData];
    [self _showLevelshot];
}

- (void)tableView:(NSTableView *)tableView setObjectValue:(id)object forTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if (tableView != self.pairsTable || row < 0) return;
    UDInfoField field = [column.identifier isEqualToString:@"key"] ? UDInfoFieldKey : UDInfoFieldValue;
    NSString *problem = nil;
    BOOL set = [self setField:field ofPair:(NSUInteger)row to:[object description] problem:&problem];
    [self _showProblem:set ? nil : problem];
    [tableView reloadData];
}

#pragma mark - A pair's edits

- (BOOL)setField:(UDInfoField)field ofPair:(NSUInteger)pair to:(NSString *)value problem:(NSString **)problem {
    NSInteger arena = self.shownArena;
    UDInfo *info = [self _shownInfo];
    if (info == nil || pair >= info.pairs.count) return NO;
    UDConfigToken *token = field == UDInfoFieldKey ? info.pairs[pair].key : info.pairs[pair].value;
    if (token && [token.text isEqualToString:value]) return YES;
    return [self _setField:field ofPair:pair info:(NSUInteger)arena to:value problem:problem];
}

/// The token's text made @a value; a value its line lacked added (Undo
/// takes it out again).
- (BOOL)_setField:(NSInteger)field ofPair:(NSUInteger)pair info:(NSUInteger)arena to:(NSString *)value
          problem:(NSString **)problem {
    UDInfoPair *record = self.infoFile.infos[arena].pairs[pair];
    UDConfigToken *token = field == UDInfoFieldKey ? record.key : record.value;
    NSString *before = token.text;
    UDTextEdit *edit = [self.infoFile setField:(UDInfoField)field ofPair:pair info:arena to:value
                                        inText:self.currentTextData problem:problem];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    [self _showArena:arena];
    NSUndoManager *undoManager = self.editUndoManager;
    NSString *name = field == UDInfoFieldKey ? @"Key" : @"Value";
    if (before) {
        [[undoManager prepareWithInvocationTarget:self] _setField:field ofPair:pair info:arena to:before problem:NULL];
    } else {
        [[undoManager prepareWithInvocationTarget:self] _removeValueOfPair:pair info:arena value:value];
    }
    [undoManager setActionName:name];
    [self _showFile];
    return YES;
}

/// The value a line lacked, which _setField: added, taken out again; Redo
/// sets @a value.
- (BOOL)_removeValueOfPair:(NSUInteger)pair info:(NSUInteger)arena value:(NSString *)value {
    UDTextEdit *edit = [self.infoFile removeValueOfPair:pair info:arena inText:self.currentTextData];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    [self _showArena:arena];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _setField:UDInfoFieldValue ofPair:pair info:arena to:value problem:NULL];
    [undoManager setActionName:@"Value"];
    [self _showFile];
    return YES;
}

- (IBAction)addPair:(id)sender {
    NSInteger arena = self.shownArena;
    if (arena < 0) {
        NSBeep();
        return;
    }
    NSString *problem = nil;
    if (![self _addPair:UDNewKey value:UDNewValue info:(NSUInteger)arena problem:&problem]) {
        [self _showProblem:problem];
        return;
    }
    NSTableView *table = self.pairsTable;
    NSInteger row = table.numberOfRows - 1;
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    [table scrollRowToVisible:row];
    if (table.window) [table editColumn:[table columnWithIdentifier:@"key"] row:row withEvent:nil select:YES];
}

- (BOOL)_addPair:(NSString *)key value:(NSString *)value info:(NSUInteger)arena problem:(NSString **)problem {
    UDTextEdit *edit = [self.infoFile addPair:key value:value toInfo:arena inText:self.currentTextData problem:problem];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    [self _showArena:arena];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _removePair:self.infoFile.infos[arena].pairs.count - 1
                                                         ofInfo:arena named:@"Add Key"];
    [undoManager setActionName:@"Add Key"];
    [self _showFile];
    return YES;
}

- (IBAction)removePair:(id)sender {
    NSInteger arena = self.shownArena;
    NSInteger row = self.pairsTable.selectedRow;
    if (arena < 0 || row < 0 || ![self _removePair:(NSUInteger)row ofInfo:(NSUInteger)arena named:@"Remove Key"]) {
        NSBeep();
    }
}

- (BOOL)_removePair:(NSUInteger)pair ofInfo:(NSUInteger)arena named:(NSString *)name {
    NSData *text = self.currentTextData;
    UDTextEdit *edit = [self.infoFile removePair:pair ofInfo:arena inText:text];
    if (edit == nil) return NO;
    NSString *removed = UDLatin1String(text, edit.range);
    [self applyTextEdit:edit];
    [self _showArena:arena];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _insertPairText:removed at:edit.range.location pair:pair
                                                               info:arena named:name];
    [undoManager setActionName:name];
    [self _showFile];
    return YES;
}

- (BOOL)_insertPairText:(NSString *)lines at:(NSUInteger)location pair:(NSUInteger)pair info:(NSUInteger)arena
                  named:(NSString *)name {
    UDTextEdit *edit = [self.infoFile insertPairText:lines at:location pair:pair info:arena inText:self.currentTextData];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    [self _showArena:arena];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _removePair:pair ofInfo:arena named:name];
    [undoManager setActionName:name];
    [self _showFile];
    return YES;
}

#pragma mark - The arenas' edits

- (IBAction)addArena:(id)sender {
    NSArray *pairs = @[ @[ @"map", @"mapname" ], @[ @"longname", @"New Arena" ], @[ @"type", @"ffa" ] ];
    NSString *problem = nil;
    if (![self _addInfoWithPairs:pairs problem:&problem]) {
        [self _showProblem:problem];
        return;
    }
    [self _chooseArena:(NSInteger)self.infoFile.infos.count - 1];
}

- (BOOL)_addInfoWithPairs:(NSArray<NSArray<NSString *> *> *)pairs problem:(NSString **)problem {
    UDTextEdit *edit = [self.infoFile addInfoWithPairs:pairs inText:self.currentTextData problem:problem];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    [self.arenasTable reloadData];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _removeInfo:self.infoFile.infos.count - 1 named:@"Add Arena"];
    [undoManager setActionName:@"Add Arena"];
    [self _showFile];
    return YES;
}

- (IBAction)removeArena:(id)sender {
    NSInteger arena = self.shownArena;
    if (arena < 0 || ![self _removeInfo:(NSUInteger)arena named:@"Remove Arena"]) {
        NSBeep();
        return;
    }
    NSInteger count = (NSInteger)self.infoFile.infos.count;
    if (count > 0) [self _chooseArena:MIN(arena, count - 1)];
}

- (BOOL)_removeInfo:(NSUInteger)arena named:(NSString *)name {
    NSData *text = self.currentTextData;
    UDTextEdit *edit = [self.infoFile removeInfo:arena inText:text];
    if (edit == nil) return NO;
    NSString *removed = UDLatin1String(text, edit.range);
    [self applyTextEdit:edit];
    [self.arenasTable reloadData];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _insertInfoText:removed at:edit.range.location info:arena named:name];
    [undoManager setActionName:name];
    [self _showFile];
    return YES;
}

- (BOOL)_insertInfoText:(NSString *)lines at:(NSUInteger)location info:(NSUInteger)arena named:(NSString *)name {
    UDTextEdit *edit = [self.infoFile insertInfoText:lines at:location info:arena inText:self.currentTextData];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    [self.arenasTable reloadData];
    [self _chooseArena:(NSInteger)arena];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _removeInfo:arena named:name];
    [undoManager setActionName:name];
    [self _showFile];
    return YES;
}

@end
