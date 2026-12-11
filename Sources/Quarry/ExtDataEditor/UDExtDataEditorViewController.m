/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtDataEditorViewController.m
 */

#import "UDExtDataEditorViewController.h"
#import "UDExtBlockIndex.h"
#import "UDReferencePicker.h"
#import "UDConfigEditing.h"
#import "UDWorkspaceItem.h"
#import "UDGameWorkspace.h"
#import "idFileSystem.h"

NSString *const UDExtDataSource = @"ext_data";

/// A new block's name, to be typed over.
static NSString *const UDNewBlockName = @"new_block";

/// @a column's identifier ("key", or the value part's "0" … "3"); GNUstep
/// types it id.
static NSString *UDColumnIdentifier(NSTableColumn *column) {
    id identifier = column.identifier;
    return [identifier isKindOfClass:[NSString class]] ? identifier : @"";
}

/// The value part @a column shows (0 for the key's).
static NSUInteger UDColumnPart(NSTableColumn *column) {
    NSString *identifier = UDColumnIdentifier(column);
    return identifier.length == 1 && isdigit([identifier characterAtIndex:0]) ? (NSUInteger)identifier.integerValue : 0;
}

@interface UDExtDataEditorViewController () <UDExtFiles>
@property (nonatomic, readwrite, nullable) UDExtSource *source;
@property (nonatomic, readwrite) NSUInteger namesPart;
@property (nonatomic, readwrite) NSArray<NSString *> *shownNames;
@property (nonatomic, readwrite, nullable) UDReferencePicker *keyPicker;
@end

@implementation UDExtDataEditorViewController {
    /// The blocks the values name, in the workspace's files.
    UDExtBlockIndex *_index;
    /// The sections as the source has them, read once per edit.
    NSArray<UDExtSection *> *_sections;
}

- (NSString *)viewerNibName {
    return @"UDExtDataView";
}

- (NSView *)viewerFirstResponder {
    return self.rowsTable;
}

- (void)viewerDidLoad {
    _shownNames = @[];
    _index = [[UDExtBlockIndex alloc] initWithFiles:self];
}

- (void)readText:(NSString *)text {
    NSInteger shown = self.sectionsTable.selectedRow;
    [_index forget];
    self.source = [UDExtSource sourceOfText:UDLatin1Data(text) path:self.item.path ?: @"" blocks:_index];
    self.statusField.stringValue = @"";
    [self _showFile];
    NSInteger count = (NSInteger)_sections.count;
    if (count > 0) [self _chooseSection:MIN(MAX(shown, 0), count - 1)];
    [self _showSection];
}

#pragma mark - The files the index reads (UDExtFiles)

- (NSArray<NSString *> *)pathsInFolder:(NSString *)folder extension:(NSString *)extension {
    idFileSystem *fileSystem = self.workspace.fileSystem;
    if (fileSystem == nil) return @[];
    idFileList *files = [fileSystem listFilesTree:folder extension:extension sorted:YES inGameDir:nil error:NULL];
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    for (int i = 0; i < [files numFiles]; i++) {
        [paths addObject:[[files fileByIndex:i] stringByReplacingOccurrencesOfString:@"\\" withString:@"/"]];
    }
    [fileSystem freeFileList:files];
    return paths;
}

- (NSData *)dataOfPath:(NSString *)path {
    // this file as it is now, not as it was saved
    if (self.item.path && [path caseInsensitiveCompare:self.item.path] == NSOrderedSame) return self.currentTextData;
    idFileSystem *fileSystem = self.workspace.fileSystem;
    void *buffer = NULL;
    int length = fileSystem ? [fileSystem readFile:path buffer:&buffer timestamp:NULL error:NULL] : -1;
    if (length < 0 || buffer == NULL) return nil;
    NSData *data = [NSData dataWithBytes:buffer length:(NSUInteger)length];
    [fileSystem freeFile:buffer error:NULL];
    return data;
}

#pragma mark - Showing

- (NSInteger)shownSection {
    NSInteger row = self.sectionsTable.selectedRow;
    return row >= 0 && row < (NSInteger)_sections.count ? row : -1;
}

- (nullable UDExtSection *)_shownSection {
    NSInteger section = self.shownSection;
    return section >= 0 ? _sections[(NSUInteger)section] : nil;
}

- (nullable UDExtEntry *)_chosenRow {
    NSInteger row = self.rowsTable.selectedRow;
    NSArray<UDExtEntry *> *rows = [self _shownSection].rows;
    return row >= 0 && row < (NSInteger)rows.count ? rows[(NSUInteger)row] : nil;
}

- (void)_chooseSection:(NSInteger)section {
    [self.sectionsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)section] byExtendingSelection:NO];
    [self.sectionsTable scrollRowToVisible:section];
}

- (void)_chooseRow:(NSInteger)row {
    if (row < 0 || row >= self.rowsTable.numberOfRows) return;
    [self.rowsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    [self.rowsTable scrollRowToVisible:row];
}

/// The section at @a section chosen, where another is (an Undo of its edit).
- (void)_showSectionAt:(NSUInteger)section {
    if (self.shownSection != (NSInteger)section && section < _sections.count) [self _chooseSection:(NSInteger)section];
}

/// The tables as the file is, its problems the tab's issues.
- (void)_showFile {
    _sections = self.source.sections ?: @[];
    [self.sectionsTable reloadData];
    [self.rowsTable reloadData];
    [self _showChosenRow];
    [self showProblems:self.source.problems ?: @[] source:UDExtDataSource];
    if (self.statusField.stringValue.length == 0) self.statusField.stringValue = [self _summary];
}

- (NSString *)_summary {
    NSUInteger count = _sections.count;
    NSString *what = self.source.siege ? @"group" : @"block";
    return count == 1 ? [NSString stringWithFormat:@"1 %@", what]
                      : [NSString stringWithFormat:@"%lu %@s", (unsigned long)count, what];
}

- (void)_showProblem:(nullable NSString *)problem {
    self.statusField.stringValue = problem ?: [self _summary];
    if (problem) NSBeep();
}

/// The chosen section's rows; Add Key… where it takes keys.
- (void)_showSection {
    [self.rowsTable reloadData];
    self.addKeyButton.enabled = [self _shownSection].keys.count > 0;
    [self _showChosenRow];
}

/// The chosen row's key's documentation, and the names its value at
/// namesPart may be.
- (void)_showChosenRow {
    UDExtEntry *row = [self _chosenRow];
    UDExtKey *key = row.key;
    if (row == nil) {
        self.documentationField.stringValue = @"";
    } else if (key == nil) {
        self.documentationField.stringValue = [NSString stringWithFormat:@"%@: the games do not read this key here.", row.keyToken.text];
    } else {
        NSString *games = key.games == UDExtGameSinglePlayer ? @"\n\nSingle player only."
                        : key.games == UDExtGameMultiplayer && self.source.games == UDExtGameBoth ? @"\n\nMultiplayer only." : @"";
        self.documentationField.stringValue = [NSString stringWithFormat:@"%@ %@\n\n%@%@", key.name, key.syntax,
                                                                         key.summary, games];
    }
    [self filterNames:nil];
}

/// The names the chosen row's value at namesPart may be: the blocks or
/// effects there are, or the games' tables.
- (NSArray<NSString *> *)_names {
    UDExtKey *key = [self _chosenRow].key;
    if (key == nil) return @[];
    UDExtValueKind kind = [key valueKindOfPart:self.namesPart];
    if ([UDExtSource folder:NULL extension:NULL ofBlocksNamedBy:kind]) return [_index namesOfBlocksNamedBy:kind];
    if (kind == UDExtValueEffect) {
        NSMutableArray<NSString *> *effects = [NSMutableArray array];
        for (NSString *file in [self pathsInFolder:@"effects" extension:@".efx"]) {
            NSString *name = [file.lowercaseString hasPrefix:@"effects/"] ? [file substringFromIndex:@"effects/".length] : file;
            [effects addObject:name.stringByDeletingPathExtension];
        }
        return effects;
    }
    return [self.source namesOfPart:self.namesPart ofKey:key];
}

- (IBAction)filterNames:(id)sender {
    NSString *filter = self.namesFilter.stringValue ?: @"";
    NSArray<NSString *> *names = [self _names];
    if (filter.length > 0) {
        names = [names filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF CONTAINS[c] %@", filter]];
    }
    self.shownNames = names;
    [self.namesTable reloadData];
}

- (IBAction)rowsClicked:(id)sender {
    NSInteger column = self.rowsTable.clickedColumn;
    NSUInteger part = column >= 0 ? UDColumnPart(self.rowsTable.tableColumns[(NSUInteger)column]) : 0;
    if (part != self.namesPart) {
        self.namesPart = part;
        [self filterNames:nil];
    }
}

#pragma mark - The tables

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    if (tableView == self.sectionsTable) return (NSInteger)_sections.count;
    if (tableView == self.namesTable) return (NSInteger)self.shownNames.count;
    return (NSInteger)[self _shownSection].rows.count;
}

/// A value token's text as the game reads it: its quotes off.
static NSString *UDUnquoted(NSString *text) {
    if (text.length >= 2 && [text hasPrefix:@"\""] && [text hasSuffix:@"\""]) return [text substringWithRange:NSMakeRange(1, text.length - 2)];
    return [text hasPrefix:@"\""] ? [text substringFromIndex:1] : text;
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if (tableView == self.sectionsTable) {
        if (row < 0 || row >= (NSInteger)_sections.count) return nil;
        UDExtSection *section = _sections[(NSUInteger)row];
        NSString *name = section.name.length ? section.name : self.source.siege ? @"(the file)" : @"(unnamed)";
        return [[@"" stringByPaddingToLength:section.depth * 3 withString:@" " startingAtIndex:0] stringByAppendingString:name];
    }
    if (tableView == self.namesTable) {
        return row >= 0 && row < (NSInteger)self.shownNames.count ? self.shownNames[(NSUInteger)row] : nil;
    }
    NSArray<UDExtEntry *> *rows = [self _shownSection].rows;
    if (row < 0 || row >= (NSInteger)rows.count) return nil;
    UDExtEntry *entry = rows[(NSUInteger)row];
    if ([UDColumnIdentifier(column) isEqualToString:@"key"]) return entry.keyToken.text;
    NSUInteger part = UDColumnPart(column);
    return part < entry.valueTokens.count ? UDUnquoted(entry.valueTokens[part].text) : @"";
}

- (void)tableView:(NSTableView *)tableView willDisplayCell:(id)cell forTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if (![cell isKindOfClass:[NSTextFieldCell class]]) return;
    NSColor *color = NSColor.controlTextColor;
    if (tableView == self.sectionsTable && row >= 0 && row < (NSInteger)_sections.count && !_sections[(NSUInteger)row].isValid) {
        color = NSColor.systemRedColor;
    } else if (tableView == self.rowsTable && [UDColumnIdentifier(column) isEqualToString:@"key"]) {
        NSArray<UDExtEntry *> *rows = [self _shownSection].rows;
        if (row >= 0 && row < (NSInteger)rows.count && rows[(NSUInteger)row].key == nil) color = NSColor.systemRedColor;
    }
    [(NSTextFieldCell *)cell setTextColor:color];
}

- (NSString *)tableView:(NSTableView *)tableView toolTipForCell:(NSCell *)cell rect:(NSRectPointer)rect
            tableColumn:(NSTableColumn *)column row:(NSInteger)row mouseLocation:(NSPoint)mouseLocation {
    if (tableView != self.rowsTable) return @"";
    NSArray<UDExtEntry *> *rows = [self _shownSection].rows;
    if (row < 0 || row >= (NSInteger)rows.count) return @"";
    UDExtKey *key = rows[(NSUInteger)row].key;
    return key ? [NSString stringWithFormat:@"%@ %@: %@", key.name, key.syntax, key.summary] : @"";
}

/// A value part is edited where the key has it, and the parts before it are written.
- (BOOL)tableView:(NSTableView *)tableView shouldEditTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if (tableView != self.rowsTable) return NO;
    NSArray<UDExtEntry *> *rows = [self _shownSection].rows;
    if (row < 0 || row >= (NSInteger)rows.count) return NO;
    if ([UDColumnIdentifier(column) isEqualToString:@"key"]) return YES;
    UDExtEntry *entry = rows[(NSUInteger)row];
    NSUInteger part = UDColumnPart(column);
    NSUInteger parts = self.source.siege ? 1 : MAX(entry.key.partCount, entry.valueTokens.count);
    return part < parts && part <= entry.valueTokens.count;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    if (notification.object == self.sectionsTable) [self _showSection];
    else if (notification.object == self.rowsTable) [self _showChosenRow];
}

- (void)tableView:(NSTableView *)tableView setObjectValue:(id)object forTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if (tableView != self.rowsTable || row < 0) return;
    NSString *problem = nil;
    NSString *value = [object description];
    BOOL set = [UDColumnIdentifier(column) isEqualToString:@"key"]
        ? [self setKey:value ofRow:(NSUInteger)row problem:&problem]
        : [self setValue:value part:UDColumnPart(column) ofRow:(NSUInteger)row problem:&problem];
    [self _showProblem:set ? nil : problem];
    [tableView reloadData];
}

#pragma mark - Edits

/// Whether @a value is one a value of @a kind is read as; why not in @a problem.
static BOOL UDValueFits(NSString *value, UDExtValueKind kind, NSString **problem) {
    switch (kind) {
        case UDExtValueInt:
        case UDExtValueBool:
            if (UDConfigIsInteger(value)) return YES;
            if (problem) *problem = @"The game reads a whole number here.";
            return NO;
        case UDExtValueFloat:
            if (UDConfigIsFloat(value)) return YES;
            if (problem) *problem = @"The game reads a number here.";
            return NO;
        default:
            return YES;
    }
}

- (BOOL)setValue:(NSString *)value part:(NSUInteger)part ofRow:(NSUInteger)row problem:(NSString **)problem {
    NSInteger section = self.shownSection;
    NSArray<UDExtEntry *> *rows = [self _shownSection].rows;
    if (section < 0 || row >= rows.count) return NO;
    UDExtEntry *entry = rows[row];
    if (part < entry.valueTokens.count && [UDUnquoted(entry.valueTokens[part].text) isEqualToString:value]) return YES;
    if (entry.key && !UDValueFits(value, [entry.key valueKindOfPart:part], problem)) return NO;
    NSData *before = self.currentTextData;
    UDTextEdit *edit = [self.source setValue:value part:part ofRow:row inSection:(NSUInteger)section problem:problem];
    if (edit == nil) return NO;
    [self _made:edit before:before section:(NSUInteger)section named:[NSString stringWithFormat:@"Value of %@", entry.keyToken.text]];
    return YES;
}

- (BOOL)setKey:(NSString *)key ofRow:(NSUInteger)row problem:(NSString **)problem {
    NSInteger section = self.shownSection;
    NSArray<UDExtEntry *> *rows = [self _shownSection].rows;
    if (section < 0 || row >= rows.count) return NO;
    if ([rows[row].keyToken.text isEqualToString:key]) return YES;
    NSData *before = self.currentTextData;
    UDTextEdit *edit = [self.source setKey:key ofRow:row inSection:(NSUInteger)section problem:problem];
    if (edit == nil) return NO;
    [self _made:edit before:before section:(NSUInteger)section named:@"Key"];
    return YES;
}

/// @a edit (made in the source, of @a before) made in the text, its Undo
/// what was there written back, named @a name.
- (void)_made:(UDTextEdit *)edit before:(NSData *)before section:(NSUInteger)section named:(NSString *)name {
    NSString *replaced = UDLatin1String(before, edit.range);
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _replaceText:replaced
                                                         inRange:NSMakeRange(edit.range.location, edit.replacementLength)
                                                         section:section named:name];
    [undoManager setActionName:name];
    [self _showFile];
    [self _showSectionAt:section];
}

/// An edit's Undo (or Redo): the text of @a range made @a text.
- (BOOL)_replaceText:(NSString *)text inRange:(NSRange)range section:(NSUInteger)section named:(NSString *)name {
    NSData *before = self.currentTextData;
    UDTextEdit *edit = [self.source replaceText:text inRange:range];
    if (edit == nil) return NO;
    [self _made:edit before:before section:section named:name];
    return YES;
}

/// A value of @a key's kind: its first name, a number, a word.
- (NSArray<NSString *> *)_defaultValuesOf:(UDExtKey *)key {
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    for (NSUInteger part = 0; part < key.partCount; part++) {
        UDExtValueKind kind = [key valueKindOfPart:part];
        NSString *name = [self.source namesOfPart:part ofKey:key].firstObject;
        if (kind == UDExtValueRGBA || kind == UDExtValueTriple) name = @"0";
        else if (kind == UDExtValueVector) name = @"0 0 0";
        [values addObject:name ?: (kind == UDExtValueString || kind >= UDExtValueVehicleType ? key.name : @"0")];
    }
    return values;
}

- (IBAction)addKey:(id)sender {
    UDExtSection *section = [self _shownSection];
    NSWindow *window = self.view.window;
    if (section.keys.count == 0 || window == nil) {
        NSBeep();
        return;
    }
    // the keys, each once, with their syntax and what they do; those the
    // block has said so
    NSMutableSet<NSString *> *present = [NSMutableSet set];
    for (UDExtEntry *row in section.rows) [present addObject:row.keyToken.text.lowercaseString];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSMutableArray<NSString *> *details = [NSMutableArray array];
    NSSortDescriptor *byName = [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES selector:@selector(caseInsensitiveCompare:)];
    for (UDExtKey *key in [section.keys sortedArrayUsingDescriptors:@[ byName ]]) {
        if ([names containsObject:key.name]) continue;
        [names addObject:key.name];
        NSString *detail = key.summary.length ? [NSString stringWithFormat:@"%@: %@", key.syntax, key.summary] : key.syntax;
        if ([present containsObject:key.name.lowercaseString]) detail = [@"(set) " stringByAppendingString:detail];
        [details addObject:detail];
    }
    NSString *title = [NSString stringWithFormat:@"A key of %@", section.name.length ? section.name : @"the block"];
    self.keyPicker = [[UDReferencePicker alloc] initWithTitle:title names:names details:details current:nil];
    [self.keyPicker beginSheetForWindow:window target:self action:@selector(_keyPicked:)];
}

- (void)_keyPicked:(UDReferencePicker *)picker {
    NSString *name = picker.chosenName;
    self.keyPicker = nil;
    NSString *problem = nil;
    if (name.length && ![self addKeyNamed:name problem:&problem]) [self _showProblem:problem];
}

- (BOOL)addKeyNamed:(NSString *)name problem:(NSString **)problem {
    NSInteger section = self.shownSection;
    UDExtKey *key = nil;
    for (UDExtKey *candidate in [self _shownSection].keys) {
        if ([candidate.name caseInsensitiveCompare:name] == NSOrderedSame) {
            key = candidate;
            break;
        }
    }
    if (section < 0 || key == nil) {
        if (problem) *problem = [NSString stringWithFormat:@"The games do not read %@ here.", name];
        return NO;
    }
    NSData *before = self.currentTextData;
    UDTextEdit *edit = [self.source addRow:key.name values:[self _defaultValuesOf:key] toSection:(NSUInteger)section problem:problem];
    if (edit == nil) return NO;
    [self _made:edit before:before section:(NSUInteger)section named:@"Add Key"];
    NSInteger row = self.rowsTable.numberOfRows - 1;
    [self _chooseRow:row];
    if (self.rowsTable.window) [self.rowsTable editColumn:[self.rowsTable columnWithIdentifier:@"0"] row:row withEvent:nil select:YES];
    return YES;
}

- (IBAction)removeKey:(id)sender {
    NSInteger section = self.shownSection;
    NSInteger row = self.rowsTable.selectedRow;
    NSData *before = self.currentTextData;
    UDTextEdit *edit = section >= 0 && row >= 0 ? [self.source removeRow:(NSUInteger)row ofSection:(NSUInteger)section] : nil;
    if (edit == nil) {
        NSBeep();
        return;
    }
    [self _made:edit before:before section:(NSUInteger)section named:@"Remove Key"];
    [self _chooseRow:MIN(row, self.rowsTable.numberOfRows - 1)];
}

- (IBAction)useName:(id)sender {
    NSInteger row = self.rowsTable.selectedRow;
    NSInteger name = self.namesTable.selectedRow;
    if (row < 0 || name < 0 || name >= (NSInteger)self.shownNames.count) {
        NSBeep();
        return;
    }
    NSString *problem = nil;
    BOOL set = [self setValue:self.shownNames[(NSUInteger)name] part:self.namesPart ofRow:(NSUInteger)row problem:&problem];
    [self _showProblem:set ? nil : problem];
    [self _chooseRow:row];
}

#pragma mark - Blocks

- (IBAction)addBlock:(id)sender {
    NSString *problem = nil;
    if (![self _addBlockNamed:UDNewBlockName problem:&problem]) {
        [self _showProblem:problem];
        return;
    }
    [self _chooseSection:(NSInteger)_sections.count - 1];
}

- (BOOL)_addBlockNamed:(NSString *)name problem:(NSString **)problem {
    UDTextEdit *edit = [self.source addBlockNamed:name problem:problem];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _removeBlock:self.source.sections.count - 1 named:@"Add Block"];
    [undoManager setActionName:@"Add Block"];
    [self _showFile];
    return YES;
}

- (IBAction)removeBlock:(id)sender {
    NSInteger section = self.shownSection;
    if (section < 0 || self.source.siege != nil || ![self _removeBlock:(NSUInteger)section named:@"Remove Block"]) {
        [self _showProblem:self.source.siege ? @"A siege file's groups are the game's to ask for." : nil];
        if (!self.source.siege) NSBeep();
        return;
    }
    NSInteger count = (NSInteger)_sections.count;
    if (count > 0) [self _chooseSection:MIN(section, count - 1)];
}

- (BOOL)_removeBlock:(NSUInteger)section named:(NSString *)name {
    NSData *before = self.currentTextData;
    UDTextEdit *edit = [self.source removeBlock:section];
    if (edit == nil) return NO;
    NSString *removed = UDLatin1String(before, edit.range);
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _insertBlockText:removed at:edit.range.location section:section named:name];
    [undoManager setActionName:name];
    [self _showFile];
    return YES;
}

- (BOOL)_insertBlockText:(NSString *)text at:(NSUInteger)location section:(NSUInteger)section named:(NSString *)name {
    UDTextEdit *edit = [self.source insertBlockText:text at:location section:section];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _removeBlock:section named:name];
    [undoManager setActionName:name];
    [self _showFile];
    [self _chooseSection:(NSInteger)section];
    return YES;
}

@end
