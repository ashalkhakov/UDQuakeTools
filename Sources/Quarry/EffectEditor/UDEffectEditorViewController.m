/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectEditorViewController.m
 */

#import "UDEffectEditorViewController.h"
#import "UDConfigEditing.h"
#import "UDWorkspaceItem.h"
#import "UDEffectFile.h"
#import "UDEffectDialect.h"
#import "UDGenericParser2.h"
#import "UDEffectPreview.h"
#import "UDEffectStageView.h"
#import "UDEffectTimelineView.h"
#import "UDTransportController.h"
#import "UDEffectTemplate.h"

NSString *const UDEffectSource = @"efx";

/// The keys a primitive's flags are written under (and their other names).
static NSString *const UDFlagsKey = @"flags";
static NSString *const UDSpawnFlagsKey = @"spawnFlags";

/// @a word's index in @a words, case aside (NSNotFound: not there).
static NSUInteger UDIndexOfWord(NSArray<NSString *> *words, NSString *word) {
    for (NSUInteger i = 0; i < words.count; i++) {
        if ([words[i] caseInsensitiveCompare:word] == NSOrderedSame) return i;
    }
    return NSNotFound;
}

/// A key's row's name: a pair's or a value group's.
static NSString *UDNameOfRow(id row) {
    if ([row isKindOfClass:[UDGPGroup class]]) return [(UDGPGroup *)row name].text ?: @"";
    return [(UDGPValue *)row name].text ?: @"";
}

/// Rows in the text's order.
static NSInteger UDCompareByPlace(id a, id b, void *context) {
    NSUInteger x = [a isKindOfClass:[UDGPGroup class]] ? [(UDGPGroup *)a range].location : [(UDGPValue *)a range].location;
    NSUInteger y = [b isKindOfClass:[UDGPGroup class]] ? [(UDGPGroup *)b range].location : [(UDGPValue *)b range].location;
    return x < y ? NSOrderedAscending : (x > y ? NSOrderedDescending : NSOrderedSame);
}

@interface UDEffectEditorViewController ()
@property (nonatomic, readwrite, nullable) UDEffectFile *effectFile;
@property (nonatomic, readwrite) UDEffectDialect *dialect;
@property (nonatomic, readwrite, nullable) UDEffectPreview *preview;
@property (nonatomic, readwrite, nullable) UDTransportController *transport;
@property (nonatomic, copy, nullable) NSArray<UDEditorPane *> *panes;
/// The chosen primitive's place among the top level's groups (nil: none).
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *selectedPath;
/// The tables are being filled: their selections are not the user's.
@property (nonatomic) BOOL showing;
/// An origin being dragged: the primitive as it was, its origin's pair's
/// values then (nil: it had none).
@property (nonatomic, strong, nullable) UDPrimitiveTemplate *draggedPrimitive;
@property (nonatomic, copy, nullable) NSArray<NSString *> *draggedFrom;
@property (nonatomic) BOOL draggingOrigin;
@end

@implementation UDEffectEditorViewController

- (UDEffectDialect *)dialect {
    if (_dialect == nil) _dialect = [UDEffectDialect multiplayer];
    return _dialect;
}

- (NSString *)viewerNibName {
    return @"UDEffectView";
}

- (NSView *)viewerFirstResponder {
    return self.primitivesTable;
}

- (void)viewerDidLoad {
    if (self.preview == nil && self.previewImageView != nil) {
        UDEffectPreview *preview = [[UDEffectPreview alloc] initWithImageView:self.previewImageView workspace:self.workspace];
        preview.effectPath = self.item.path;
        preview.dialect = self.dialect;
        preview.target = self;
        preview.action = @selector(previewDrew:);
        self.preview = preview;
        self.stageView.preview = preview;
        self.transport = [[UDTransportController alloc] init];
        self.transport.playable = preview;
        preview.transport = self.transport;
        [self.transport installInView:self.transportView];
    }
    self.timelineView.target = self;
    self.timelineView.action = @selector(timelineClicked:);
    self.stageView.target = self;
    self.stageView.dragAction = @selector(stageDragged:);
    [self.dialectPopUp selectItemWithTag:self.dialect.isMultiplayer ? 1 : 0];
    [self _fillPrimitivePopUp];
}

- (void)readText:(NSString *)text {
    self.effectFile = [UDEffectFile fileOfText:UDLatin1Data(text) files:self.preview];
    self.keysProblemField.stringValue = @"";
    [self _showFile];
}

#pragma mark - Showing

- (UDGPGroup *)_topLevel {
    return self.effectFile.topLevel;
}

- (UDGPGroup *)selectedPrimitive {
    NSArray<NSNumber *> *path = self.selectedPath;
    return path != nil ? [[self _topLevel] groupAtIndexPath:path] : nil;
}

/// The group whose keys the inspector shows: the chosen primitive's, else
/// the top level's.
- (nullable UDGPGroup *)_shownGroup {
    return self.selectedPrimitive ?: [self _topLevel];
}

/// The file as it is now: its primitives, the one chosen, its keys, its
/// flags, what plays, what the games print.
- (void)_showFile {
    UDEffectFile *file = self.effectFile;
    if (self.selectedPrimitive == nil) self.selectedPath = nil;
    self.showing = YES;
    [self.primitivesTable reloadData];
    NSInteger row = self.selectedPath != nil ? self.selectedPath[0].integerValue : -1;
    if (row >= 0) {
        [self.primitivesTable selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    } else {
        [self.primitivesTable deselectAll:nil];
    }
    self.showing = NO;
    [self _showTimeline];
    self.preview.effectFile = file;
    self.timelineView.span = self.preview.span;
    [self _showKeys];
    [self.flagsTable reloadData];
    [self.spawnFlagsTable reloadData];
    self.removePrimitiveButton.enabled = row >= 0;
    self.duplicatePrimitiveButton.enabled = row >= 0;
    if (file != nil) [self showProblems:file.problems source:UDEffectSource];
}

- (void)_showTimeline {
    UDEffectTemplate *played = [self.effectFile templateOfDialect:self.dialect];
    NSMutableArray *lanes = [NSMutableArray array];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (UDGPGroup *group in [self _topLevel].subGroups) {
        [lanes addObject:[played primitiveOfGroup:group] ?: (id)[NSNull null]];
        [names addObject:group.name.text ?: @"?"];
    }
    self.timelineView.names = names;
    self.timelineView.primitives = lanes;
    self.timelineView.selectedIndex = self.selectedPath != nil ? self.selectedPath[0].integerValue : -1;
    self.preview.markedPrimitive = [played primitiveOfGroup:self.selectedPrimitive];
}

- (void)selectPrimitiveAtIndex:(NSInteger)index {
    NSArray<UDGPGroup *> *groups = [self _topLevel].subGroups;
    self.selectedPath = index >= 0 && index < (NSInteger)groups.count ? @[@(index)] : nil;
    [self _showSelection];
}

/// The inspector and the timeline as the choice is now.
- (void)_showSelection {
    NSInteger row = self.selectedPath != nil ? self.selectedPath[0].integerValue : -1;
    if (self.primitivesTable.selectedRow != row) {
        self.showing = YES;
        if (row >= 0) {
            [self.primitivesTable selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
            [self.primitivesTable scrollRowToVisible:row];
        } else {
            [self.primitivesTable deselectAll:nil];
        }
        self.showing = NO;
    }
    self.timelineView.selectedIndex = row;
    self.preview.markedPrimitive = [[self.effectFile templateOfDialect:self.dialect] primitiveOfGroup:self.selectedPrimitive];
    self.removePrimitiveButton.enabled = row >= 0;
    self.duplicatePrimitiveButton.enabled = row >= 0;
    self.keysProblemField.stringValue = @"";
    [self _showKeys];
    [self.flagsTable reloadData];
    [self.spawnFlagsTable reloadData];
}

- (void)_showProblem:(nullable NSString *)problem {
    self.keysProblemField.stringValue = problem ?: @"";
    if (problem) NSBeep();
}

/// What the preview drew: the timeline's time, and what is going on.
- (void)previewDrew:(id)sender {
    UDEffectPreview *preview = self.preview;
    self.timelineView.span = preview.span;
    self.timelineView.time = preview.time;
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    [parts addObject:preview.activeCount == 1 ? @"1 effect" : [NSString stringWithFormat:@"%lu effects", (unsigned long)preview.activeCount]];
    if (preview.lightCount > 0) {
        [parts addObject:preview.lightCount == 1 ? @"1 light" : [NSString stringWithFormat:@"%lu lights", (unsigned long)preview.lightCount]];
    }
    NSArray<NSString *> *sounds = preview.recentSounds;
    if (sounds.count > 0) [parts addObject:[@"♪ " stringByAppendingString:[sounds componentsJoinedByString:@", "]]];
    NSString *notes = preview.notes;
    if (notes.length > 0) [parts addObject:[notes componentsSeparatedByString:@"\n"].firstObject];
    NSString *status = [parts componentsJoinedByString:@" · "];
    if (![self.statusField.stringValue isEqualToString:status]) self.statusField.stringValue = status;
    self.statusField.toolTip = notes.length > 0 ? notes : nil;
}

#pragma mark - The view's controls

- (void)_fillPrimitivePopUp {
    NSPopUpButton *popUp = self.addPrimitivePopUp;
    if (popUp == nil) return;
    while (popUp.numberOfItems > 1) [popUp removeItemAtIndex:popUp.numberOfItems - 1];
    for (UDEffectWord *word in self.dialect.primitiveTypes) {
        if (![word.name isEqualToString:word.canonicalName]) continue;
        [popUp addItemWithTitle:word.name];
        NSMenuItem *item = popUp.lastItem;
        item.representedObject = word;
        item.toolTip = word.summary;
    }
}

- (IBAction)chooseDialect:(id)sender {
    UDEffectDialect *dialect = self.dialectPopUp.selectedTag == 1 ? [UDEffectDialect multiplayer] : [UDEffectDialect singlePlayer];
    if (dialect == self.dialect) return;
    self.dialect = dialect;
    self.preview.dialect = dialect;
    [self _fillPrimitivePopUp];
    [self _showFile];
}

- (IBAction)newTake:(id)sender {
    self.preview.seed += 1;
}

- (IBAction)toggleFloor:(id)sender {
    self.preview.showsFloor = self.floorButton.state == NSControlStateValueOn;
}

- (IBAction)timelineClicked:(id)sender {
    UDEffectTimelineView *timeline = self.timelineView;
    NSInteger lane = timeline.clickedIndex;
    if (lane >= 0) {
        NSInteger shown = self.selectedPath != nil ? self.selectedPath[0].integerValue : -1;
        if (lane != shown) [self selectPrimitiveAtIndex:lane];
    }
    [self.preview seekTo:timeline.scrubTime];
}

- (IBAction)stageDragged:(id)sender {
    UDEffectStageView *stage = self.stageView;
    UDGPGroup *group = self.selectedPrimitive;
    NSUndoManager *undoManager = self.editUndoManager;
    switch (stage.dragPhase) {
        case UDStageDragBegan: {
            self.draggedPrimitive = [[self.effectFile templateOfDialect:self.dialect] primitiveOfGroup:group];
            if (self.draggedPrimitive == nil) {
                NSBeep();
                return;
            }
            UDGPValue *pair = [group pairNamed:@"origin"];
            self.draggedFrom = pair != nil ? @[pair.topValue ?: @""] : nil;
            self.draggingOrigin = YES;
            // each step written; the drag one Undo, when it ends
            [undoManager disableUndoRegistration];
            break;
        }
        case UDStageDragMoved: {
            if (!self.draggingOrigin || group == nil) return;
            float change[3];
            NSSize offset = stage.dragOffset;
            [self.preview originChange:change ofPrimitive:self.draggedPrimitive forDragX:offset.width y:offset.height
                        inViewOfHeight:NSHeight(stage.bounds)];
            NSString *value = [UDEffectEditorViewController origin:self.draggedFrom.firstObject movedBy:change];
            [self _setValues:@[value] list:NO ofKey:@"origin" inGroupAt:group.indexPath named:@"Move Origin" problem:NULL];
            break;
        }
        case UDStageDragEnded: {
            if (!self.draggingOrigin) return;
            self.draggingOrigin = NO;
            [undoManager enableUndoRegistration];
            NSString *now = [group pairNamed:@"origin"].topValue;
            NSString *was = self.draggedFrom.firstObject;
            if (group == nil || now == nil || [now isEqualToString:was ?: @""]) return;
            if (was == nil) {
                [[undoManager prepareWithInvocationTarget:self] _removeKey:@"origin" inGroupAt:group.indexPath named:@"Move Origin"];
            } else {
                [[undoManager prepareWithInvocationTarget:self] _setValues:@[was] list:NO ofKey:@"origin"
                                                                 inGroupAt:group.indexPath named:@"Move Origin" problem:NULL];
            }
            [undoManager setActionName:@"Move Origin"];
            break;
        }
    }
}

/// An origin's value (@a written: "x y z", or a range's six; nil, none)
/// moved by @a change: each corner, to a tenth.
+ (NSString *)origin:(nullable NSString *)written movedBy:(const float *)change {
    NSMutableArray<NSNumber *> *numbers = [NSMutableArray array];
    for (NSString *part in [written ?: @"" componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]) {
        if (part.length > 0) [numbers addObject:@(part.floatValue)];
    }
    NSUInteger count = numbers.count >= 6 ? 6 : 3;
    while (numbers.count < count) [numbers addObject:@0];
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    for (NSUInteger i = 0; i < count; i++) {
        float moved = numbers[i].floatValue + change[i % 3];
        [values addObject:UDNumberText(roundf(moved * 10) / 10 + 0.0f)];       // + 0: no "-0"
    }
    return [values componentsJoinedByString:@" "];
}

#pragma mark - Tables

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    if (tableView == self.primitivesTable) return (NSInteger)[self _topLevel].subGroups.count;
    if (self.selectedPrimitive == nil) return 0;
    return (NSInteger)[self _flagWordsOfTable:tableView].count;
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if (row < 0) return nil;
    if (tableView == self.primitivesTable) {
        NSArray<UDGPGroup *> *groups = [self _topLevel].subGroups;
        if (row >= (NSInteger)groups.count) return nil;
        UDGPGroup *group = groups[(NSUInteger)row];
        if ([column.identifier isEqualToString:@"type"]) return group.name.text ?: @"";
        return [group pairNamed:@"name"].topValue ?: @"";
    }
    NSArray<UDEffectWord *> *words = [self _flagWordsOfTable:tableView];
    if (row >= (NSInteger)words.count) return nil;
    UDEffectWord *word = words[(NSUInteger)row];
    if ([column.identifier isEqualToString:@"flag"]) return word.name;
    NSString *key = tableView == self.flagsTable ? UDFlagsKey : UDSpawnFlagsKey;
    return @(UDIndexOfWord([self _flagsOf:key], word.name) != NSNotFound);
}

- (BOOL)tableView:(NSTableView *)tableView shouldEditTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if (tableView == self.primitivesTable) return [column.identifier isEqualToString:@"name"];
    return [column.identifier isEqualToString:@"on"];
}

- (void)tableView:(NSTableView *)tableView setObjectValue:(id)object forTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if (row < 0) return;
    if (tableView == self.primitivesTable) {
        NSArray<UDGPGroup *> *groups = [self _topLevel].subGroups;
        if (row >= (NSInteger)groups.count) return;
        NSString *name = [[object description] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *problem = nil;
        UDGPGroup *group = groups[(NSUInteger)row];
        if (name.length == 0 && [group pairNamed:@"name"] == nil) return;
        BOOL set = name.length > 0 ? [self setValue:name ofKey:@"name" inGroup:group problem:&problem]
                                   : [self _removeKey:@"name" inGroupAt:group.indexPath named:@"Name"];
        [self _showProblem:set ? nil : problem];
        return;
    }
    NSArray<UDEffectWord *> *words = [self _flagWordsOfTable:tableView];
    if (row >= (NSInteger)words.count) return;
    [self setFlag:words[(NSUInteger)row].name of:tableView == self.flagsTable ? UDFlagsKey : UDSpawnFlagsKey on:[object boolValue]];
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    if (notification.object != self.primitivesTable || self.showing) return;
    [self selectPrimitiveAtIndex:self.primitivesTable.selectedRow];
}

- (NSString *)tableView:(NSTableView *)tableView toolTipForCell:(NSCell *)cell rect:(NSRectPointer)rect
            tableColumn:(NSTableColumn *)column row:(NSInteger)row mouseLocation:(NSPoint)mouseLocation {
    if (tableView == self.primitivesTable) {
        NSArray<UDGPGroup *> *groups = [self _topLevel].subGroups;
        if (row < 0 || row >= (NSInteger)groups.count) return nil;
        return [UDEffectDialect word:groups[(NSUInteger)row].name.text ?: @"" in:self.dialect.primitiveTypes].summary;
    }
    NSArray<UDEffectWord *> *words = [self _flagWordsOfTable:tableView];
    return row >= 0 && row < (NSInteger)words.count ? words[(NSUInteger)row].summary : nil;
}

#pragma mark - Flags

- (NSArray<UDEffectWord *> *)_flagWordsOfTable:(NSTableView *)tableView {
    NSArray<UDEffectWord *> *all = tableView == self.flagsTable ? self.dialect.flags : self.dialect.spawnFlags;
    NSMutableArray<UDEffectWord *> *words = [NSMutableArray array];
    for (UDEffectWord *word in all) {
        if ([word.name isEqualToString:word.canonicalName]) [words addObject:word];
    }
    return words;
}

/// The chosen primitive's pair of @a key, under its name or its other one
/// ("flag", "spawnFlag").
- (nullable UDGPValue *)_flagsPairOf:(NSString *)key {
    UDGPGroup *primitive = self.selectedPrimitive;
    return [primitive pairNamed:key] ?: [primitive pairNamed:[key substringToIndex:key.length - 1]];
}

/// The words of the chosen primitive's @a key.
- (NSArray<NSString *> *)_flagsOf:(NSString *)key {
    NSString *value = [self _flagsPairOf:key].topValue ?: @"";
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    for (NSString *word in [value componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]) {
        if (word.length > 0) [words addObject:word];
    }
    return words;
}

- (BOOL)setFlag:(NSString *)name of:(NSString *)key on:(BOOL)on {
    UDGPGroup *primitive = self.selectedPrimitive;
    if (primitive == nil) return NO;
    NSMutableArray<NSString *> *words = [[self _flagsOf:key] mutableCopy];
    NSUInteger index = UDIndexOfWord(words, name);
    if (on == (index != NSNotFound)) return YES;
    if (on) {
        [words addObject:name];
    } else {
        [words removeObjectAtIndex:index];
    }
    NSString *pairName = [self _flagsPairOf:key].name.text ?: key;
    NSString *action = on ? [@"Set " stringByAppendingString:name] : [@"Clear " stringByAppendingString:name];
    if (words.count == 0) return [self _removeKey:pairName inGroupAt:primitive.indexPath named:action];
    return [self _setValues:@[[words componentsJoinedByString:@" "]] list:NO ofKey:pairName
                  inGroupAt:primitive.indexPath named:action problem:NULL];
}

#pragma mark - Keys

/// A group's pairs and groups, in the text's order.
- (NSArray *)_rowsOfGroup:(UDGPGroup *)group {
    NSMutableArray *rows = [NSMutableArray arrayWithArray:group.pairs];
    [rows addObjectsFromArray:group.subGroups];
    [rows sortUsingFunction:UDCompareByPlace context:NULL];
    return rows;
}

- (void)_showKeys {
    UDGPGroup *primitive = self.selectedPrimitive;
    if (primitive != nil) {
        NSString *name = [primitive pairNamed:@"name"].topValue;
        self.keysTitleField.stringValue = name.length > 0 ? [NSString stringWithFormat:@"%@ “%@”", primitive.name.text, name]
                                                          : primitive.name.text ?: @"";
    } else {
        self.keysTitleField.stringValue = @"The effect";
    }
    NSOutlineView *outline = self.keysOutline;
    NSInteger selected = outline.selectedRow;
    [outline reloadData];
    [outline expandItem:nil expandChildren:YES];
    if (selected >= 0 && selected < outline.numberOfRows) {
        [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)selected] byExtendingSelection:NO];
    }
    [self _showKeyChoice];
}

/// The chosen key's row's item.
- (nullable id)_chosenKey {
    NSInteger row = self.keysOutline.selectedRow;
    return row >= 0 ? [self.keysOutline itemAtRow:row] : nil;
}

/// The group a key would be added to: the chosen value group (or the one
/// the chosen key is in), else the shown group.
- (nullable UDGPGroup *)_groupToAddTo {
    id chosen = [self _chosenKey];
    if ([chosen isKindOfClass:[UDGPGroup class]]) return chosen;
    id parent = chosen != nil ? [self.keysOutline parentForItem:chosen] : nil;
    return [parent isKindOfClass:[UDGPGroup class]] ? parent : [self _shownGroup];
}

/// The add menu and − as the chosen key is.
- (void)_showKeyChoice {
    NSPopUpButton *popUp = self.addKeyPopUp;
    while (popUp.numberOfItems > 1) [popUp removeItemAtIndex:popUp.numberOfItems - 1];
    UDGPGroup *group = [self _groupToAddTo];
    BOOL primitive = group.parent != nil && group.parent.parent == nil;
    for (UDEffectWord *word in group != nil ? [self.dialect wordsOfGroup:group] : @[]) {
        if (![word.name isEqualToString:word.canonicalName]) continue;
        // a primitive's flags are ticked in Flags
        if (primitive && ([word.name isEqualToString:UDFlagsKey] || [word.name isEqualToString:UDSpawnFlagsKey])) continue;
        BOOL present = [group pairNamed:word.name] != nil;
        for (UDGPGroup *sub in group.subGroups) present = present || [sub.name.text caseInsensitiveCompare:word.name] == NSOrderedSame;
        if (present) continue;
        [popUp addItemWithTitle:word.name];
        popUp.lastItem.representedObject = word;
        popUp.lastItem.toolTip = word.summary;
    }
    popUp.enabled = popUp.numberOfItems > 1;
    self.removeKeyButton.enabled = [self _chosenKey] != nil;
}

- (NSInteger)outlineView:(NSOutlineView *)outlineView numberOfChildrenOfItem:(id)item {
    UDGPGroup *group = item ?: [self _shownGroup];
    return [group isKindOfClass:[UDGPGroup class]] ? (NSInteger)[self _rowsOfGroup:group].count : 0;
}

- (id)outlineView:(NSOutlineView *)outlineView child:(NSInteger)index ofItem:(id)item {
    return [self _rowsOfGroup:item ?: [self _shownGroup]][(NSUInteger)index];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView isItemExpandable:(id)item {
    return [item isKindOfClass:[UDGPGroup class]];
}

/// A pair's value as the inspector writes it: a list's values with commas.
+ (NSString *)textOfPair:(UDGPValue *)pair {
    if (!pair.isWrittenAsList) return pair.topValue ?: @"";
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    for (UDConfigToken *value in pair.values) [values addObject:value.text];
    return [values componentsJoinedByString:@", "];
}

- (id)outlineView:(NSOutlineView *)outlineView objectValueForTableColumn:(NSTableColumn *)column byItem:(id)item {
    BOOL group = [item isKindOfClass:[UDGPGroup class]];
    if ([column.identifier isEqualToString:@"key"]) return UDNameOfRow(item);
    return group ? @"" : [UDEffectEditorViewController textOfPair:item];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView shouldEditTableColumn:(NSTableColumn *)column item:(id)item {
    return [column.identifier isEqualToString:@"value"] && [item isKindOfClass:[UDGPValue class]];
}

- (void)outlineView:(NSOutlineView *)outlineView setObjectValue:(id)object forTableColumn:(NSTableColumn *)column byItem:(id)item {
    if (![item isKindOfClass:[UDGPValue class]]) return;
    UDGPValue *pair = item;
    id parent = [outlineView parentForItem:item];
    UDGPGroup *group = [parent isKindOfClass:[UDGPGroup class]] ? parent : [self _shownGroup];
    NSString *value = [[object description] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *problem = nil;
    BOOL set = [self setValue:value ofKey:pair.name.text inGroup:group problem:&problem];
    [self _showProblem:set ? nil : problem];
}

- (void)outlineViewSelectionDidChange:(NSNotification *)notification {
    [self _showKeyChoice];
}

- (NSString *)outlineView:(NSOutlineView *)outlineView toolTipForCell:(NSCell *)cell rect:(NSRectPointer)rect
              tableColumn:(NSTableColumn *)column item:(id)item mouseLocation:(NSPoint)mouseLocation {
    id parent = [outlineView parentForItem:item];
    UDGPGroup *group = [parent isKindOfClass:[UDGPGroup class]] ? parent : [self _shownGroup];
    UDEffectWord *word = [UDEffectDialect word:UDNameOfRow(item) in:[self.dialect wordsOfGroup:group]];
    if (word == nil) return nil;
    return word.syntax.length > 0 ? [NSString stringWithFormat:@"%@ %@\n%@", word.name, word.syntax, word.summary] : word.summary;
}

- (IBAction)addKey:(id)sender {
    UDEffectWord *word = self.addKeyPopUp.selectedItem.representedObject;
    UDGPGroup *group = [self _groupToAddTo];
    if (![word isKindOfClass:[UDEffectWord class]] || group == nil) return;
    BOOL valueGroup = group.parent != nil && group.parent.parent == nil
        && [UDEffectDialect word:word.name in:self.dialect.primitiveGroups] != nil;
    NSString *problem = nil;
    BOOL added;
    if (valueGroup) {
        added = [self _addGroupNamed:word.name toGroupAt:group.indexPath named:[@"Add " stringByAppendingString:word.name] problem:&problem];
    } else {
        NSString *value = [word placeholderValueInGroup:group.name.text];
        // a value group's flags: one to start with
        if (value.length == 0) value = self.dialect.groupFlags.firstObject.name ?: @"0";
        added = [self _setValues:@[value] list:NO ofKey:word.name inGroupAt:group.indexPath
                           named:[@"Add " stringByAppendingString:word.name] problem:&problem];
    }
    [self _showProblem:added ? nil : problem];
    if (!added) return;
    // the new key chosen, its value being typed
    NSOutlineView *outline = self.keysOutline;
    for (NSInteger row = 0; row < outline.numberOfRows; row++) {
        id item = [outline itemAtRow:row];
        NSString *name = UDNameOfRow(item);
        id parent = [outline parentForItem:item];
        UDGPGroup *holder = [parent isKindOfClass:[UDGPGroup class]] ? parent : [self _shownGroup];
        if (![name isEqualToString:word.name] || ![holder.indexPath isEqualToArray:group.indexPath]) continue;
        [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
        [outline scrollRowToVisible:row];
        if (outline.window != nil && !valueGroup) {
            [outline editColumn:[outline columnWithIdentifier:@"value"] row:row withEvent:nil select:YES];
        }
        break;
    }
}

- (IBAction)removeKey:(id)sender {
    id chosen = [self _chosenKey];
    if (chosen == nil) {
        NSBeep();
        return;
    }
    if ([chosen isKindOfClass:[UDGPGroup class]]) {
        [self _removeGroupAt:[(UDGPGroup *)chosen indexPath] named:[@"Remove " stringByAppendingString:UDNameOfRow(chosen)]];
        return;
    }
    id parent = [self.keysOutline parentForItem:chosen];
    UDGPGroup *group = [parent isKindOfClass:[UDGPGroup class]] ? parent : [self _shownGroup];
    NSString *key = [(UDGPValue *)chosen name].text;
    [self _removeKey:key inGroupAt:group.indexPath named:[@"Remove " stringByAppendingString:key]];
}

#pragma mark - Primitives

- (IBAction)addPrimitive:(id)sender {
    UDEffectWord *word = self.addPrimitivePopUp.selectedItem.representedObject;
    if (![word isKindOfClass:[UDEffectWord class]]) return;
    NSString *problem = nil;
    if (![self _addGroupNamed:word.name toGroupAt:@[] named:[@"Add " stringByAppendingString:word.name] problem:&problem]) {
        [self _showProblem:problem];
        return;
    }
    [self selectPrimitiveAtIndex:(NSInteger)[self _topLevel].subGroups.count - 1];
}

- (IBAction)removePrimitive:(id)sender {
    UDGPGroup *primitive = self.selectedPrimitive;
    if (primitive == nil) {
        NSBeep();
        return;
    }
    NSInteger index = self.selectedPath[0].integerValue;
    [self _removeGroupAt:primitive.indexPath named:[@"Remove " stringByAppendingString:primitive.name.text ?: @"Primitive"]];
    NSInteger count = (NSInteger)[self _topLevel].subGroups.count;
    [self selectPrimitiveAtIndex:count == 0 ? -1 : MIN(index, count - 1)];
}

- (IBAction)duplicatePrimitive:(id)sender {
    UDGPGroup *primitive = self.selectedPrimitive;
    if (primitive == nil) {
        NSBeep();
        return;
    }
    NSArray<NSNumber *> *path = primitive.indexPath;
    [self _duplicateGroupAt:path named:[@"Duplicate " stringByAppendingString:primitive.name.text ?: @"Primitive"]];
    [self selectPrimitiveAtIndex:path.lastObject.integerValue + 1];
}

#pragma mark - Edits, each one Undo

/// @a edit (the file's, made) made in the text, its Undo (registered
/// already) named @a name; the view as the file now is.
- (void)_apply:(UDTextEdit *)edit named:(NSString *)name {
    [self applyTextEdit:edit];
    [self.editUndoManager setActionName:name];
    [self _showFile];
}

- (BOOL)setValue:(NSString *)value ofKey:(NSString *)key inGroup:(UDGPGroup *)group problem:(NSString **)problem {
    UDGPValue *pair = [group pairNamed:key];
    NSArray<NSString *> *values = @[value];
    if (pair.isWrittenAsList) {
        NSMutableArray<NSString *> *items = [NSMutableArray array];
        for (NSString *item in [value componentsSeparatedByString:@","]) {
            NSString *trimmed = [item stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if (trimmed.length > 0) [items addObject:trimmed];
        }
        values = items;
    }
    if (pair != nil && [[UDEffectEditorViewController textOfPair:pair] isEqualToString:[values componentsJoinedByString:@", "]]) return YES;
    return [self _setValues:values list:pair.isWrittenAsList ofKey:key inGroupAt:group.indexPath named:key problem:problem];
}

- (BOOL)_setValues:(NSArray<NSString *> *)values list:(BOOL)list ofKey:(NSString *)key inGroupAt:(NSArray<NSNumber *> *)path
             named:(NSString *)name problem:(NSString **)problem {
    UDGPGroup *group = [[self _topLevel] groupAtIndexPath:path];
    if (group == nil) return NO;
    // what puts it back
    UDGPValue *before = [group pairNamed:key];
    NSMutableArray<NSString *> *was = [NSMutableArray array];
    if (before.isWrittenAsList) {
        for (UDConfigToken *token in before.values) [was addObject:token.text];
    } else if (before.topValue != nil) {
        [was addObject:before.topValue];
    }
    UDTextEdit *edit = list ? [self.effectFile setValues:values ofKey:key inGroup:group problem:problem]
                            : [self.effectFile setValue:values.firstObject ?: @"" ofKey:key inGroup:group problem:problem];
    if (edit == nil) return NO;
    NSUndoManager *undoManager = self.editUndoManager;
    if (before == nil) {
        [[undoManager prepareWithInvocationTarget:self] _removeKey:key inGroupAt:path named:name];
    } else {
        [[undoManager prepareWithInvocationTarget:self] _setValues:was list:before.isWrittenAsList ofKey:key inGroupAt:path
                                                             named:name problem:NULL];
    }
    [self _apply:edit named:name];
    return YES;
}

- (BOOL)_removeKey:(NSString *)key inGroupAt:(NSArray<NSNumber *> *)path named:(NSString *)name {
    UDGPGroup *group = [[self _topLevel] groupAtIndexPath:path];
    NSData *text = self.effectFile.text;
    UDTextEdit *edit = group != nil ? [self.effectFile removeKey:key inGroup:group] : nil;
    if (edit == nil) return NO;
    NSString *removed = UDLatin1String(text, edit.range);
    [[self.editUndoManager prepareWithInvocationTarget:self] _insertText:removed at:edit.range.location inGroupAt:path
                                                                    group:NO key:key named:name];
    [self _apply:edit named:name];
    return YES;
}

/// @a text (lines a removal took out) back at @a location in the group at
/// @a path: a pair of @a key, or (@a group) a group, the one at @a key's
/// index.
- (BOOL)_insertText:(NSString *)text at:(NSUInteger)location inGroupAt:(NSArray<NSNumber *> *)path
              group:(BOOL)isGroup key:(NSString *)key named:(NSString *)name {
    UDGPGroup *group = [[self _topLevel] groupAtIndexPath:path];
    if (group == nil) return NO;
    UDTextEdit *edit = [self.effectFile insertText:text at:location inGroup:group];
    NSUndoManager *undoManager = self.editUndoManager;
    if (isGroup) {
        [[undoManager prepareWithInvocationTarget:self] _removeGroupAt:[path arrayByAddingObject:@(key.integerValue)] named:name];
    } else {
        [[undoManager prepareWithInvocationTarget:self] _removeKey:key inGroupAt:path named:name];
    }
    [self _apply:edit named:name];
    return YES;
}

- (BOOL)_addGroupNamed:(NSString *)groupName toGroupAt:(NSArray<NSNumber *> *)path named:(NSString *)name
               problem:(NSString **)problem {
    UDGPGroup *group = [[self _topLevel] groupAtIndexPath:path];
    if (group == nil) return NO;
    UDTextEdit *edit = [self.effectFile addGroupNamed:groupName toGroup:group problem:problem];
    if (edit == nil) return NO;
    // it is the last of its group's
    NSUInteger index = [[self _topLevel] groupAtIndexPath:path].subGroups.count - 1;
    [[self.editUndoManager prepareWithInvocationTarget:self] _removeGroupAt:[path arrayByAddingObject:@(index)] named:name];
    [self _apply:edit named:name];
    return YES;
}

- (BOOL)_removeGroupAt:(NSArray<NSNumber *> *)path named:(NSString *)name {
    UDGPGroup *group = path.count > 0 ? [[self _topLevel] groupAtIndexPath:path] : nil;
    if (group == nil) return NO;
    NSData *text = self.effectFile.text;
    UDTextEdit *edit = [self.effectFile removeGroup:group];
    NSString *removed = UDLatin1String(text, edit.range);
    NSArray<NSNumber *> *parentPath = [path subarrayWithRange:NSMakeRange(0, path.count - 1)];
    [[self.editUndoManager prepareWithInvocationTarget:self] _insertText:removed at:edit.range.location inGroupAt:parentPath
                                                                   group:YES key:path.lastObject.stringValue named:name];
    [self _apply:edit named:name];
    return YES;
}

- (BOOL)_duplicateGroupAt:(NSArray<NSNumber *> *)path named:(NSString *)name {
    UDGPGroup *group = path.count > 0 ? [[self _topLevel] groupAtIndexPath:path] : nil;
    if (group == nil) return NO;
    UDTextEdit *edit = [self.effectFile duplicateGroup:group];
    NSArray<NSNumber *> *copyPath = [[path subarrayWithRange:NSMakeRange(0, path.count - 1)]
                                     arrayByAddingObject:@(path.lastObject.integerValue + 1)];
    [[self.editUndoManager prepareWithInvocationTarget:self] _removeGroupAt:copyPath named:name];
    [self _apply:edit named:name];
    return YES;
}

#pragma mark - The inspector

- (NSArray<UDEditorPane *> *)inspectorPanes {
    if (self.keysView == nil) return @[];
    if (self.panes == nil) {
        self.panes = @[
            [UDEditorPane paneWithTitle:@"Keys" letters:@"K" red:0.62 green:0.42 blue:0.68 view:self.keysView],
            [UDEditorPane paneWithTitle:@"Flags" letters:@"F" red:0.42 green:0.58 blue:0.40 view:self.flagsView],
        ];
    }
    return self.panes;
}

@end
