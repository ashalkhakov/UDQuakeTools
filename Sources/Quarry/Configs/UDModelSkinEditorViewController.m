/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDModelSkinEditorViewController.m
 */

#import "UDModelSkinEditorViewController.h"
#import "UDConfigEditing.h"
#import "UDWorkspaceItem.h"

NSString *const UDModelSkinSource = @"skin";

/// A new surface's names, to be typed over.
static NSString *const UDNewSurface = @"surface";
static NSString *const UDNewShader = @"*default";

@interface UDModelSkinEditorViewController ()
@property (nonatomic, readwrite, nullable) UDSkin *skin;
@end

@implementation UDModelSkinEditorViewController

- (NSString *)viewerNibName {
    return @"UDModelSkinView";
}

- (NSView *)viewerFirstResponder {
    return self.surfacesTable;
}

- (void)readText:(NSString *)text {
    self.skin = [UDSkin skinOfText:UDLatin1Data(text) name:self.item.path.lastPathComponent ?: @""];
    self.statusField.stringValue = @"";
    [self _showSkin];
}

- (void)_showSkin {
    [self.surfacesTable reloadData];
    [self showProblems:self.skin.problems source:UDModelSkinSource];
    if (self.statusField.stringValue.length == 0) self.statusField.stringValue = [self _summary];
}

/// What the game makes of the skin.
- (NSString *)_summary {
    UDSkin *skin = self.skin;
    if (skin.usesDefaultSkin) return @"No surfaces: the game draws the model's own shaders.";
    return skin.numSurfaces == 1 ? @"1 surface" : [NSString stringWithFormat:@"%d surfaces", skin.numSurfaces];
}

- (void)_showProblem:(nullable NSString *)problem {
    self.statusField.stringValue = problem ?: [self _summary];
    if (problem) NSBeep();
}

#pragma mark - The table

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return (NSInteger)self.skin.surfaces.count;
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    NSArray<UDSkinSurface *> *surfaces = self.skin.surfaces;
    if (row < 0 || row >= (NSInteger)surfaces.count) return nil;
    UDSkinSurface *surface = surfaces[(NSUInteger)row];
    NSString *identifier = column.identifier;
    if ([identifier isEqualToString:@"surface"]) return surface.surface.text;
    if ([identifier isEqualToString:@"shader"]) return surface.shader.text ?: @"";
    if (surface.isTag) return @"a tag: skipped";
    if (surface.isIgnored) return @"past the game's 256: skipped";
    if (surface.shader == nil) return @"no shader";
    return @"";
}

- (BOOL)tableView:(NSTableView *)tableView shouldEditTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if ([column.identifier isEqualToString:@"surface"]) return YES;
    if (![column.identifier isEqualToString:@"shader"] || row < 0 || row >= (NSInteger)self.skin.surfaces.count) return NO;
    return self.skin.surfaces[(NSUInteger)row].shader != nil;
}

- (void)tableView:(NSTableView *)tableView setObjectValue:(id)object forTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    UDSkinField field = [column.identifier isEqualToString:@"surface"] ? UDSkinFieldSurface : UDSkinFieldShader;
    if (row < 0) return;
    NSString *value = [[object description] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *problem = nil;
    BOOL set = [self setField:field ofSurface:(NSUInteger)row to:value problem:&problem];
    [self _showProblem:set ? nil : problem];
    [tableView reloadData];
}

#pragma mark - Edits

- (nullable UDConfigToken *)_tokenOf:(UDSkinField)field ofSurface:(NSUInteger)index {
    NSArray<UDSkinSurface *> *surfaces = self.skin.surfaces;
    if (index >= surfaces.count) return nil;
    return field == UDSkinFieldSurface ? surfaces[index].surface : surfaces[index].shader;
}

- (BOOL)setField:(UDSkinField)field ofSurface:(NSUInteger)index to:(NSString *)value problem:(NSString **)problem {
    NSString *before = [self _tokenOf:field ofSurface:index].text;
    if (before && [before isEqualToString:value]) return YES;
    return [self _setField:field ofSurface:index to:value problem:problem];
}

- (BOOL)_setField:(NSInteger)field ofSurface:(NSUInteger)index to:(NSString *)value problem:(NSString **)problem {
    NSString *before = [self _tokenOf:(UDSkinField)field ofSurface:index].text;
    UDTextEdit *edit = [self.skin setField:(UDSkinField)field ofSurface:index to:value inText:self.currentTextData problem:problem];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _setField:field ofSurface:index to:before problem:NULL];
    [undoManager setActionName:field == UDSkinFieldSurface ? @"Surface" : @"Shader"];
    [self _showSkin];
    return YES;
}

- (IBAction)addSurface:(id)sender {
    NSString *problem = nil;
    if (![self _addSurface:UDNewSurface shader:UDNewShader problem:&problem]) {
        [self _showProblem:problem];
        return;
    }
    NSInteger row = (NSInteger)self.skin.surfaces.count - 1;
    NSTableView *table = self.surfacesTable;
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    [table scrollRowToVisible:row];
    if (table.window) [table editColumn:[table columnWithIdentifier:@"surface"] row:row withEvent:nil select:YES];
}

- (BOOL)_addSurface:(NSString *)surface shader:(NSString *)shader problem:(NSString **)problem {
    UDTextEdit *edit = [self.skin addSurface:surface shader:shader inText:self.currentTextData problem:problem];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _removeSurface:self.skin.surfaces.count - 1 named:@"Add Surface"];
    [undoManager setActionName:@"Add Surface"];
    [self _showSkin];
    return YES;
}

- (IBAction)removeSurfaces:(id)sender {
    NSIndexSet *rows = self.surfacesTable.selectedRowIndexes;
    if (rows.count == 0) {
        NSBeep();
        return;
    }
    NSUndoManager *undoManager = self.editUndoManager;
    [undoManager beginUndoGrouping];
    // the last first: the others' indexes stay as they are
    NSString *name = rows.count == 1 ? @"Remove Surface" : @"Remove Surfaces";
    for (NSUInteger row = rows.lastIndex; row != NSNotFound; row = [rows indexLessThanIndex:row]) {
        [self _removeSurface:row named:name];
    }
    [undoManager endUndoGrouping];
    [undoManager setActionName:name];
    [self.surfacesTable deselectAll:nil];
}

- (BOOL)_removeSurface:(NSUInteger)index named:(NSString *)name {
    NSData *text = self.currentTextData;
    UDTextEdit *edit = [self.skin removeSurface:index inText:text];
    if (edit == nil) return NO;
    NSString *removed = UDLatin1String(text, edit.range);
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _insertSurfaceText:removed at:edit.range.location index:index named:name];
    [undoManager setActionName:name];
    [self _showSkin];
    return YES;
}

/// @a lines (what _removeSurface: took out) back at @a location.
- (BOOL)_insertSurfaceText:(NSString *)lines at:(NSUInteger)location index:(NSUInteger)index named:(NSString *)name {
    UDTextEdit *edit = [self.skin insertSurfaceText:lines at:location index:index inText:self.currentTextData];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _removeSurface:index named:name];
    [undoManager setActionName:name];
    [self _showSkin];
    return YES;
}

@end
