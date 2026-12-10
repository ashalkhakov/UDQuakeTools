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
#import "UDInspectorViews.h"
#import "UDReferencePicker.h"
#import "UDGameWorkspace.h"

NSString *const UDEffectSource = @"efx";


/// @a word's index in @a words, case aside (NSNotFound: not there).
static NSUInteger UDIndexOfWord(NSArray<NSString *> *words, NSString *word) {
    for (NSUInteger i = 0; i < words.count; i++) {
        if ([words[i] caseInsensitiveCompare:word] == NSOrderedSame) return i;
    }
    return NSNotFound;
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
/// A list's name being picked: its key, the row it replaces (-1: added).
@property (nonatomic, copy, nullable) NSString *pickingKey;
@property (nonatomic) NSInteger pickingRow;
@property (nonatomic, strong, nullable) UDReferencePicker *picker;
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
    [self _showProblem:nil from:nil];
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
    [self _showInspector];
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
    [self _showProblem:nil from:nil];
    [self _showInspector];
}

/// Why an edit of @a control was not written (nil: none), in its pane.
- (void)_showProblem:(nullable NSString *)problem from:(nullable NSView *)control {
    BOOL effect = control != nil && self.effectColumn != nil && [control isDescendantOf:self.effectColumn];
    if (control == nil || effect) self.effectProblemField.stringValue = effect ? problem ?: @"" : @"";
    if (control == nil || !effect) self.primitiveProblemField.stringValue = !effect ? problem ?: @"" : @"";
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
    UDInspectorListView *list = [self _listOfTable:tableView];
    return list != nil ? (NSInteger)[self namesOfList:list.keyName].count : 0;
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
    UDInspectorListView *list = [self _listOfTable:tableView];
    NSArray<NSString *> *names = list != nil ? [self namesOfList:list.keyName] : @[];
    if (row >= (NSInteger)names.count) return nil;
    if ([column.identifier isEqualToString:@"image"]) return [self.preview pictureOfShaderNamed:names[(NSUInteger)row]];
    return names[(NSUInteger)row];
}

- (BOOL)tableView:(NSTableView *)tableView shouldEditTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    return [column.identifier isEqualToString:@"name"];
}

- (void)tableView:(NSTableView *)tableView setObjectValue:(id)object forTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if (row < 0) return;
    NSString *name = [[object description] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (tableView == self.primitivesTable) {
        NSArray<UDGPGroup *> *groups = [self _topLevel].subGroups;
        if (row >= (NSInteger)groups.count) return;
        NSString *problem = nil;
        UDGPGroup *group = groups[(NSUInteger)row];
        if (name.length == 0 && [group pairNamed:@"name"] == nil) return;
        BOOL set = name.length > 0 ? [self setValue:name ofKey:@"name" inGroup:group problem:&problem]
                                   : [self _removeKey:@"name" inGroupAt:group.indexPath named:@"Name"];
        [self _showProblem:set ? nil : problem from:tableView];
        return;
    }
    // a list's name typed over (taken out when nothing is typed)
    UDInspectorListView *list = [self _listOfTable:tableView];
    NSMutableArray<NSString *> *names = [[self namesOfList:list.keyName ?: @""] mutableCopy];
    if (list == nil || row >= (NSInteger)names.count || [names[(NSUInteger)row] isEqualToString:name]) return;
    if (name.length > 0) {
        names[(NSUInteger)row] = name;
    } else {
        [names removeObjectAtIndex:(NSUInteger)row];
    }
    [self setNames:names ofList:list.keyName];
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    if (notification.object != self.primitivesTable || self.showing) return;
    [self selectPrimitiveAtIndex:self.primitivesTable.selectedRow];
    if (self.selectedPrimitive != nil) [self showInspectorPaneTitled:@"Primitive"];
}

- (NSString *)tableView:(NSTableView *)tableView toolTipForCell:(NSCell *)cell rect:(NSRectPointer)rect
            tableColumn:(NSTableColumn *)column row:(NSInteger)row mouseLocation:(NSPoint)mouseLocation {
    if (tableView != self.primitivesTable) return nil;
    NSArray<UDGPGroup *> *groups = [self _topLevel].subGroups;
    if (row < 0 || row >= (NSInteger)groups.count) return nil;
    return [UDEffectDialect word:groups[(NSUInteger)row].name.text ?: @"" in:self.dialect.primitiveTypes].summary;
}

#pragma mark - The inspector: showing

/// The group a control of @a view's is of: the top level's (the Effect
/// pane's), the chosen primitive's, or its value group (nil when it has
/// none yet).
- (nullable UDGPGroup *)_groupOfView:(NSView *)view {
    if (self.effectColumn != nil && [view isDescendantOf:self.effectColumn]) return [self _topLevel];
    UDGPGroup *primitive = self.selectedPrimitive;
    NSString *groupName = [UDInspectorRowView rowOfView:view].group.groupName;
    if (groupName.length == 0 || primitive == nil) return primitive;
    return [self.dialect valueGroupNamed:groupName inPrimitive:primitive];
}

/// The value group a control of @a view's is of (nil: none).
- (nullable NSString *)_valueGroupNameOfView:(NSView *)view {
    NSString *groupName = [UDInspectorRowView rowOfView:view].group.groupName;
    return groupName.length > 0 ? groupName : nil;
}

/// The word of @a key as the group of @a view's controls takes it.
- (nullable UDEffectWord *)_wordOfKey:(NSString *)key forView:(NSView *)view {
    NSArray<UDEffectWord *> *words = (self.effectColumn != nil && [view isDescendantOf:self.effectColumn]) ? self.dialect.topLevelKeys
                                   : [self _valueGroupNameOfView:view] != nil ? self.dialect.groupKeys : self.dialect.primitiveKeys;
    return [UDEffectDialect word:key in:words];
}

- (void)_showInspector {
    [self _showControlsIn:self.effectColumn];
    UDEffectTemplate *played = [self.effectFile templateOfDialect:self.dialect];
    NSUInteger count = [self _topLevel].subGroups.count;
    NSString *primitives = count == 1 ? @"1 primitive" : [NSString stringWithFormat:@"%lu primitives", (unsigned long)count];
    NSString *span = [NSString stringWithFormat:@"plays for %.2f s", self.preview.span / 1000.0];
    NSString *again = played.repeatDelay > 0 ? [NSString stringWithFormat:@", again after %d ms", played.repeatDelay] : @"";
    self.effectSummaryField.stringValue = [NSString stringWithFormat:@"%@; %@%@.", primitives, span, again];
    [self.effectColumn tile];
    [self _showPrimitive];
}

/// The Primitive pane as the chosen primitive is: the rows its type is made
/// with, their values.
- (void)_showPrimitive {
    UDGPGroup *primitive = self.selectedPrimitive;
    self.noPrimitiveField.hidden = primitive != nil;
    self.primitiveScroll.hidden = primitive == nil;
    if (primitive == nil) return;
    UDEffectDialect *dialect = self.dialect;
    UDEffectPrimitiveType type = [dialect typeOfGroup:primitive];
    NSString *typeName = primitive.name.text ?: @"";
    if (typeName.length > 0) typeName = [[typeName substringToIndex:1].uppercaseString stringByAppendingString:[typeName substringFromIndex:1]];
    NSString *name = [dialect pairOfKey:@"name" inGroup:primitive].topValue;
    self.primitiveTitleField.stringValue = name.length > 0 ? [NSString stringWithFormat:@"%@ \u201C%@\u201D", typeName, name] : typeName;
    UDEffectWord *word = [UDEffectDialect word:primitive.name.text ?: @"" in:dialect.primitiveTypes];
    self.primitiveSummaryField.stringValue = word != nil ? word.summary
        : [NSString stringWithFormat:@"The game knows no primitive \u201C%@\u201D: it reads none of it.", primitive.name.text ?: @""];
    for (UDInspectorGroupView *group in self.primitiveColumn.subviews) {
        if (![group isKindOfClass:[UDInspectorGroupView class]]) continue;
        NSString *groupName = group.groupName.length > 0 ? group.groupName : nil;
        BOOL any = NO;
        for (UDInspectorRowView *row in group.rows) {
            BOOL shown = [dialect type:type reads:groupName ?: row.keyName];
            row.hidden = !shown;
            any = any || shown;
        }
        group.hidden = !any;
    }
    [self _showControlsIn:self.primitiveColumn];
    [self.primitiveColumn tile];
}

/// The text of @a pair's value: a list's names, comma-separated.
+ (NSString *)textOfPair:(UDGPValue *)pair {
    if (!pair.isWrittenAsList) return pair.topValue ?: @"";
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    for (UDConfigToken *value in pair.values) [values addObject:value.text];
    return [values componentsJoinedByString:@", "];
}

/// The words of @a pair's value (flags).
static NSArray<NSString *> *UDWordsOfPair(UDGPValue *pair) {
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    for (NSString *word in [pair.topValue ?: @"" componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]) {
        if (word.length > 0) [words addObject:word];
    }
    return words;
}

/// The words the dialect knows for @a key's value (its flags, spawn flags,
/// a value group's flags, materialImpact's).
- (NSArray<UDEffectWord *> *)_flagWordsOfKey:(NSString *)key inValueGroup:(nullable NSString *)groupName {
    if (groupName != nil) return self.dialect.groupFlags;
    if ([key caseInsensitiveCompare:@"spawnFlags"] == NSOrderedSame) return self.dialect.spawnFlags;
    if ([key caseInsensitiveCompare:@"materialImpact"] == NSOrderedSame) return self.dialect.materialImpacts;
    return self.dialect.flags;
}

/// Each control under @a column as its group's value is.
- (void)_showControlsIn:(nullable NSView *)column {
    if (column == nil) return;
    for (UDInspectorValueField *field in UDInspectorViewsOfClass(column, [UDInspectorValueField class])) {
        NSString *key = field.row.keyName;
        if (key.length == 0 || field.row.isHidden) continue;
        NSString *groupName = [self _valueGroupNameOfView:field];
        UDGPGroup *group = [self _groupOfView:field];
        UDGPValue *pair = group != nil ? [self.dialect pairOfKey:key inGroup:group] : nil;
        UDEffectWord *word = [self _wordOfKey:key forView:field];
        NSUInteger count = [word numberCountInGroup:groupName];
        NSString *value = @"", *placeholder = field.basePlaceholder;
        if (count == 0) {
            value = pair != nil ? [UDEffectEditorViewController textOfPair:pair] : @"";
        } else if ((NSUInteger)field.part < count) {
            NSArray<NSString *> *numbers = [word numbersOfValue:pair.topValue inGroup:groupName];
            NSUInteger required = [word requiredNumberCountInGroup:groupName];
            value = numbers[(NSUInteger)field.part];
            // a range's max, not written: its min stands in for it
            if ((NSUInteger)field.part >= required && required > 0) {
                NSString *least = numbers[((NSUInteger)field.part - required) % required];
                if (least.length > 0) placeholder = least;
            }
        }
        if (![field.stringValue isEqualToString:value]) field.stringValue = value;
        [(NSTextFieldCell *)field.cell setPlaceholderString:placeholder];
    }
    for (UDInspectorColorWell *well in UDInspectorViewsOfClass(column, [UDInspectorColorWell class])) {
        NSString *key = well.row.keyName;
        if (key.length == 0 || well.row.isHidden) continue;
        NSString *groupName = [self _valueGroupNameOfView:well];
        UDGPGroup *group = [self _groupOfView:well];
        UDEffectWord *word = [self _wordOfKey:key forView:well];
        NSArray<NSString *> *numbers = [word numbersOfValue:group != nil ? [self.dialect pairOfKey:key inGroup:group].topValue : nil
                                                    inGroup:groupName];
        if (numbers.count < 6) continue;
        NSUInteger at = well.part == 1 && numbers[3].length > 0 ? 3 : 0;
        // a colour not written is white (the template's default)
        CGFloat rgb[3];
        for (NSUInteger i = 0; i < 3; i++) rgb[i] = numbers[at + i].length > 0 ? numbers[at + i].doubleValue : 1;
        well.color = [NSColor colorWithCalibratedRed:rgb[0] green:rgb[1] blue:rgb[2] alpha:1];
    }
    for (UDInspectorFlagButton *button in UDInspectorViewsOfClass(column, [UDInspectorFlagButton class])) {
        NSString *key = button.row.keyName;
        if (key.length == 0 || button.flagName.length == 0 || button.row.isHidden) continue;
        NSString *groupName = [self _valueGroupNameOfView:button];
        UDGPGroup *group = [self _groupOfView:button];
        NSArray<NSString *> *words = group != nil ? UDWordsOfPair([self.dialect pairOfKey:key inGroup:group]) : @[];
        button.state = UDIndexOfWord(words, button.flagName) != NSNotFound ? NSControlStateValueOn : NSControlStateValueOff;
        // a flag of the other game's: shown, not to be ticked here
        button.enabled = [UDEffectDialect word:button.flagName in:[self _flagWordsOfKey:key inValueGroup:groupName]] != nil;
    }
    for (UDInspectorListView *list in UDInspectorViewsOfClass(column, [UDInspectorListView class])) {
        if (!list.isHidden) [list.table reloadData];
    }
}

#pragma mark - The inspector: edits

/// Whether @a text is a number as the game's atof would read all of.
static BOOL UDIsNumber(NSString *text) {
    NSScanner *scanner = [NSScanner scannerWithString:text];
    double value = 0;
    return [scanner scanDouble:&value] && scanner.isAtEnd;
}

- (IBAction)changeValue:(id)sender {
    if (![sender isKindOfClass:[UDInspectorValueField class]]) return;
    UDInspectorValueField *field = sender;
    NSString *key = field.row.keyName;
    if (key.length == 0) return;
    NSString *text = [field.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *groupName = [self _valueGroupNameOfView:field];
    UDGPGroup *group = [self _groupOfView:field];
    UDEffectWord *word = [self _wordOfKey:key forView:field];
    NSUInteger count = [word numberCountInGroup:groupName];
    NSString *value = text.length > 0 ? text : nil;
    if (count > 0) {
        if (text.length > 0 && !UDIsNumber(text)) {
            [self _showProblem:[NSString stringWithFormat:@"\u201C%@\u201D is not a number.", text] from:field];
            [self _showControlsIn:self.effectColumn];
            [self _showControlsIn:self.primitiveColumn];
            return;
        }
        NSMutableArray<NSString *> *numbers = [[word numbersOfValue:group != nil ? [self.dialect pairOfKey:key inGroup:group].topValue : nil
                                                            inGroup:groupName] mutableCopy];
        if ((NSUInteger)field.part >= numbers.count) return;
        numbers[(NSUInteger)field.part] = text;
        value = [word valueOfNumbers:numbers inGroup:groupName];
    }
    NSString *problem = nil;
    BOOL set = self.effectColumn != nil && [field isDescendantOf:self.effectColumn]
        ? [self _setValue:value ofKey:key inGroup:[self _topLevel] problem:&problem]
        : [self setValue:value ofKey:key inValueGroup:groupName problem:&problem];
    [self _showProblem:set ? nil : problem from:field];
    if (!set) [self _showInspector];
}

- (IBAction)setColorOfWell:(id)sender {
    if (![sender isKindOfClass:[UDInspectorColorWell class]]) return;
    UDInspectorColorWell *well = sender;
    NSString *key = well.row.keyName;
    NSString *groupName = [self _valueGroupNameOfView:well];
    UDGPGroup *group = [self _groupOfView:well];
    UDEffectWord *word = [self _wordOfKey:key ?: @"" forView:well];
    NSMutableArray<NSString *> *numbers = [[word numbersOfValue:group != nil ? [self.dialect pairOfKey:key inGroup:group].topValue : nil
                                                        inGroup:groupName] mutableCopy];
    if (key.length == 0 || numbers.count < 6) return;
    NSColor *color = [well.color colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
    if (color == nil) return;
    CGFloat rgb[3] = { color.redComponent, color.greenComponent, color.blueComponent };
    // the least a colour, the greatest the least's when it is not written
    for (NSUInteger i = 0; i < 3; i++) {
        if (numbers[i].length == 0) numbers[i] = @"1";
        if (numbers[3 + i].length == 0) numbers[3 + i] = numbers[i];
    }
    NSUInteger at = well.part == 1 ? 3 : 0;
    for (NSUInteger i = 0; i < 3; i++) numbers[at + i] = UDNumberText(roundf((float)rgb[i] * 1000) / 1000 + 0.0f);
    // one colour, not a range of one: written as three
    BOOL same = [[numbers subarrayWithRange:NSMakeRange(0, 3)] isEqualToArray:[numbers subarrayWithRange:NSMakeRange(3, 3)]];
    if (same) for (NSUInteger i = 3; i < 6; i++) numbers[i] = @"";
    NSString *problem = nil;
    BOOL set = [self setValue:[word valueOfNumbers:numbers inGroup:groupName] ofKey:key inValueGroup:groupName problem:&problem];
    [self _showProblem:set ? nil : problem from:well];
}

- (IBAction)changeFlag:(id)sender {
    if (![sender isKindOfClass:[UDInspectorFlagButton class]]) return;
    UDInspectorFlagButton *button = sender;
    NSString *key = button.row.keyName;
    if (key.length == 0 || button.flagName.length == 0) return;
    [self setFlag:button.flagName of:key inValueGroup:[self _valueGroupNameOfView:button] on:button.state == NSControlStateValueOn];
}

- (BOOL)setValue:(NSString *)value ofKey:(NSString *)key inValueGroup:(NSString *)groupName problem:(NSString **)problem {
    UDGPGroup *primitive = self.selectedPrimitive;
    if (primitive == nil) return NO;
    if (groupName == nil) return [self _setValue:value ofKey:key inGroup:primitive problem:problem];
    UDGPGroup *group = [self.dialect valueGroupNamed:groupName inPrimitive:primitive];
    NSString *name = [NSString stringWithFormat:@"%@ %@", groupName, key];
    if (group == nil) {
        if (value == nil) return YES;
        if (![UDEffectFile isValue:value]) {
            if (problem) *problem = @"A value is written on one line, without a comment, a quote or a lone brace.";
            return NO;
        }
        // the group added for it, and its key: one Undo
        NSUndoManager *undoManager = self.editUndoManager;
        [undoManager beginUndoGrouping];
        BOOL added = [self _addGroupNamed:groupName toGroupAt:primitive.indexPath named:name problem:problem];
        group = added ? [self.dialect valueGroupNamed:groupName inPrimitive:self.selectedPrimitive] : nil;
        BOOL set = group != nil && [self _setValues:@[value] list:NO ofKey:key inGroupAt:group.indexPath named:name problem:problem];
        [undoManager endUndoGrouping];
        [undoManager setActionName:name];
        return set;
    }
    UDGPValue *pair = [self.dialect pairOfKey:key inGroup:group];
    if (value != nil || pair == nil || group.pairs.count > 1 || group.subGroups.count > 0) {
        return [self _setValue:value ofKey:key inGroup:group named:name problem:problem];
    }
    // its last key taken out: the group with it
    return [self _removeGroupAt:group.indexPath named:name];
}

/// @a key of @a group (under the name it is written with) made @a value,
/// taken out for nil; named for Undo by its key.
- (BOOL)_setValue:(nullable NSString *)value ofKey:(NSString *)key inGroup:(UDGPGroup *)group problem:(NSString **)problem {
    return [self _setValue:value ofKey:key inGroup:group named:key problem:problem];
}

- (BOOL)_setValue:(nullable NSString *)value ofKey:(NSString *)key inGroup:(UDGPGroup *)group named:(NSString *)name
          problem:(NSString **)problem {
    UDGPValue *pair = [self.dialect pairOfKey:key inGroup:group];
    NSString *written = pair.name.text ?: key;
    if (value == nil) return pair == nil || [self _removeKey:written inGroupAt:group.indexPath named:name];
    if (pair != nil && !pair.isWrittenAsList && [pair.topValue isEqualToString:value]) return YES;
    return [self _setValues:@[value] list:NO ofKey:written inGroupAt:group.indexPath named:name problem:problem];
}

- (BOOL)setFlag:(NSString *)flag of:(NSString *)key inValueGroup:(NSString *)groupName on:(BOOL)on {
    UDGPGroup *primitive = self.selectedPrimitive;
    if (primitive == nil) return NO;
    UDGPGroup *group = groupName != nil ? [self.dialect valueGroupNamed:groupName inPrimitive:primitive] : primitive;
    NSMutableArray<NSString *> *words = [(group != nil ? UDWordsOfPair([self.dialect pairOfKey:key inGroup:group]) : @[]) mutableCopy];
    NSUInteger index = UDIndexOfWord(words, flag);
    if (on == (index != NSNotFound)) return YES;
    if (on) {
        [words addObject:flag];
    } else {
        [words removeObjectAtIndex:index];
    }
    NSString *value = words.count > 0 ? [words componentsJoinedByString:@" "] : nil;
    NSString *action = on ? [@"Set " stringByAppendingString:flag] : [@"Clear " stringByAppendingString:flag];
    BOOL set = [self setValue:value ofKey:key inValueGroup:groupName problem:NULL];
    if (set) [self.editUndoManager setActionName:action];
    return set;
}

#pragma mark - The inspector: lists

/// The list row whose table @a tableView is.
- (nullable UDInspectorListView *)_listOfTable:(NSTableView *)tableView {
    for (UDInspectorListView *list in UDInspectorViewsOfClass(self.primitiveColumn ?: (NSView *)[NSView new], [UDInspectorListView class])) {
        if (list.table == tableView) return list;
    }
    return nil;
}

- (NSArray<NSString *> *)namesOfList:(NSString *)key {
    UDGPGroup *primitive = self.selectedPrimitive;
    UDGPValue *pair = primitive != nil ? [self.dialect pairOfKey:key inGroup:primitive] : nil;
    if (pair == nil) return @[];
    if (!pair.isWrittenAsList) return pair.topValue.length > 0 ? @[pair.topValue] : @[];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (UDConfigToken *value in pair.values) [names addObject:value.text];
    return names;
}

- (BOOL)setNames:(NSArray<NSString *> *)names ofList:(NSString *)key {
    UDGPGroup *primitive = self.selectedPrimitive;
    if (primitive == nil) return NO;
    UDGPValue *pair = [self.dialect pairOfKey:key inGroup:primitive];
    NSString *written = pair.name.text ?: key;
    if ([[self namesOfList:key] isEqualToArray:names]) return YES;
    NSString *problem = nil;
    BOOL set = names.count == 0 ? (pair == nil || [self _removeKey:written inGroupAt:primitive.indexPath named:key])
                                : [self _setValues:names list:names.count > 1 || pair.isWrittenAsList ofKey:written
                                         inGroupAt:primitive.indexPath named:key problem:&problem];
    [self _showProblem:set ? nil : problem from:self.primitiveColumn];
    return set;
}

/// What a list's names are picked from.
- (UDReferenceField *)_referenceFieldOfList:(NSString *)key {
    NSString *canonical = [UDEffectDialect word:key in:self.dialect.primitiveKeys].canonicalName ?: key;
    UDReferenceKind kind = [canonical isEqualToString:@"shaders"] ? UDReferenceShaders
                         : [canonical isEqualToString:@"models"] ? UDReferenceModels
                         : [canonical isEqualToString:@"sounds"] ? UDReferenceSounds : UDReferenceEffects;
    return [UDReferenceField fieldTitled:[UDEffectDialect word:key in:self.dialect.primitiveKeys].summary ?: key
                                     key:key controller:self kind:kind];
}

/// The picker for @a list's names, the one chosen (or @a row's, -1 for a
/// new one) replaced by the one picked.
- (void)_pickForList:(UDInspectorListView *)list row:(NSInteger)row {
    NSWindow *window = self.view.window;
    if (list == nil || list.keyName.length == 0 || window == nil || self.workspace == nil) {
        NSBeep();
        return;
    }
    UDReferenceField *field = [self _referenceFieldOfList:list.keyName];
    NSMutableArray<NSString *> *details = [NSMutableArray array];
    NSArray<NSString *> *names = [UDReferencePicker namesFor:field workspace:self.workspace details:details];
    NSArray<NSString *> *current = [self namesOfList:list.keyName];
    self.pickingKey = list.keyName;
    self.pickingRow = row;
    self.picker = [[UDReferencePicker alloc] initWithTitle:field.title names:names details:details
                                                   current:row >= 0 && row < (NSInteger)current.count ? current[(NSUInteger)row] : nil];
    [self.picker beginSheetForWindow:window target:self action:@selector(_listItemPicked:)];
}

- (void)_listItemPicked:(UDReferencePicker *)picker {
    NSString *name = picker.chosenName;
    NSString *key = self.pickingKey;
    self.picker = nil;
    self.pickingKey = nil;
    if (name.length == 0 || key == nil) return;
    NSMutableArray<NSString *> *names = [[self namesOfList:key] mutableCopy];
    NSInteger row = self.pickingRow;
    if (row >= 0 && row < (NSInteger)names.count) {
        names[(NSUInteger)row] = name;
    } else {
        [names addObject:name];
    }
    [self setNames:names ofList:key];
}

- (IBAction)addListItem:(id)sender {
    [self _pickForList:(UDInspectorListView *)[UDInspectorRowView rowOfView:sender] row:-1];
}

- (IBAction)pickListItem:(id)sender {
    UDInspectorListView *list = (UDInspectorListView *)[UDInspectorRowView rowOfView:sender];
    [self _pickForList:list row:list.table.selectedRow];
}

- (IBAction)removeListItem:(id)sender {
    UDInspectorListView *list = (UDInspectorListView *)[UDInspectorRowView rowOfView:sender];
    NSInteger row = list.table.selectedRow;
    NSMutableArray<NSString *> *names = [[self namesOfList:list.keyName ?: @""] mutableCopy];
    if (![list isKindOfClass:[UDInspectorListView class]] || row < 0 || row >= (NSInteger)names.count) {
        NSBeep();
        return;
    }
    [names removeObjectAtIndex:(NSUInteger)row];
    [self setNames:names ofList:list.keyName];
}

#pragma mark - Primitives

- (IBAction)addPrimitive:(id)sender {
    UDEffectWord *word = self.addPrimitivePopUp.selectedItem.representedObject;
    if (![word isKindOfClass:[UDEffectWord class]]) return;
    NSString *problem = nil;
    if (![self _addGroupNamed:word.name toGroupAt:@[] named:[@"Add " stringByAppendingString:word.name] problem:&problem]) {
        [self _showProblem:problem from:self.primitivesTable];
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
    if (self.effectView == nil || self.primitiveView == nil) return @[];
    if (self.panes == nil) {
        self.panes = @[
            [UDEditorPane paneWithTitle:@"Effect" letters:@"E" red:0.62 green:0.42 blue:0.68 view:self.effectView],
            [UDEditorPane paneWithTitle:@"Primitive" letters:@"P" red:0.40 green:0.52 blue:0.72 view:self.primitiveView],
        ];
    }
    return self.panes;
}

@end
