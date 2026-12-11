/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDAnimationConfigEditorViewController.m
 */

#import "UDAnimationConfigEditorViewController.h"
#import "UDConfigEditing.h"
#import "UDWorkspaceItem.h"

NSString *const UDAnimationConfigSource = @"animation.cfg";


/// The table's columns' fields.
static BOOL UDFieldOfColumn(NSString *identifier, UDAnimationField *field) {
    NSArray<NSString *> *columns = @[ @"first", @"frames", @"loop", @"fps" ];
    NSUInteger index = [columns indexOfObject:identifier];
    if (index == NSNotFound) return NO;
    *field = (UDAnimationField)index;
    return YES;
}

@interface UDAnimationConfigEditorViewController ()
@property (nonatomic, readwrite, nullable) UDAnimationConfig *config;
@end

@implementation UDAnimationConfigEditorViewController

- (NSString *)viewerNibName {
    return @"UDAnimationConfigView";
}

- (NSView *)viewerFirstResponder {
    return self.animationsTable;
}

- (void)readText:(NSString *)text {
    self.config = [UDAnimationConfig configOfText:UDLatin1Data(text) name:self.item.path.lastPathComponent ?: @""];
    self.statusField.stringValue = @"";
    [self _showConfig];
}

/// The config's values in the controls, its animations in the table, its
/// problems the tab's issues.
- (void)_showConfig {
    UDAnimationConfig *config = self.config;
    [self.genderPopUp selectItemWithTag:config.gender];
    [self.footstepsPopUp selectItemWithTag:config.footsteps];
    self.headOffsetXField.stringValue = UDNumberText(config.headOffsetX);
    self.headOffsetYField.stringValue = UDNumberText(config.headOffsetY);
    self.headOffsetZField.stringValue = UDNumberText(config.headOffsetZ);
    self.fixedLegsButton.state = config.fixedLegs ? NSControlStateValueOn : NSControlStateValueOff;
    self.fixedTorsoButton.state = config.fixedTorso ? NSControlStateValueOn : NSControlStateValueOff;
    self.teamArenaButton.enabled = config.isValid && config.firstGestures < UDAnim_MAX_ANIMATIONS;
    [self.animationsTable reloadData];
    [self showProblems:config.problems source:UDAnimationConfigSource];
}

- (void)_showProblem:(nullable NSString *)problem {
    self.statusField.stringValue = problem ?: @"";
    if (problem) NSBeep();
}

#pragma mark - The animations

- (UDAnimNumber)_animationOfRow:(NSInteger)row {
    return [self.config listedAnimationAtIndex:row];
}

- (NSInteger)rowOfAnimation:(UDAnimNumber)anim {
    return self.config ? [self.config indexOfListedAnimation:anim] : -1;
}

/// What the game plays of @a anim.
- (NSString *)_engineTextOf:(UDAnimNumber)anim {
    UDAnimation animation = [self.config animation:anim];
    NSMutableString *text = [NSMutableString string];
    if (animation.numFrames <= 0) {
        [text appendFormat:@"frame %d", animation.firstFrame];
    } else {
        [text appendFormat:@"frames %d–%d", animation.firstFrame, animation.firstFrame + animation.numFrames - 1];
    }
    [text appendFormat:@", %d ms each", animation.frameLerp];
    if (animation.loopFrames > 0) [text appendFormat:@", loops %d", animation.loopFrames];
    if (animation.reversed) [text appendString:@", reversed"];
    if (animation.flipflop) [text appendString:@", flip-flop"];
    UDAnimationEntry *entry = [self.config entryOfAnimation:anim];
    if (entry.isGestures) [text appendString:@" (TORSO_GESTURE's)"];
    return text;
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return self.config.listedAnimationCount;
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    UDAnimNumber anim = [self _animationOfRow:row];
    if (anim >= UDAnim_MAX_TOTALANIMATIONS) return nil;
    NSString *identifier = column.identifier;
    if ([identifier isEqualToString:@"name"]) return [UDAnimationConfig nameOfAnimation:anim];
    if ([identifier isEqualToString:@"engine"]) return [self _engineTextOf:anim];
    UDAnimationField field;
    if (!UDFieldOfColumn(identifier, &field)) return nil;
    return [[self.config entryOfAnimation:anim] tokenOf:field].text ?: @"";
}

- (BOOL)tableView:(NSTableView *)tableView shouldEditTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    UDAnimationField field;
    if (!UDFieldOfColumn(column.identifier, &field)) return NO;
    return [[self.config entryOfAnimation:[self _animationOfRow:row]] tokenOf:field] != nil;
}

- (void)tableView:(NSTableView *)tableView setObjectValue:(id)object forTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    UDAnimationField field;
    if (!UDFieldOfColumn(column.identifier, &field)) return;
    NSString *value = [[object description] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *problem = nil;
    BOOL set = [self setField:field ofAnimation:[self _animationOfRow:row] to:value problem:&problem];
    [self _showProblem:set ? nil : problem];
    [tableView reloadData];
}

- (BOOL)setField:(UDAnimationField)field ofAnimation:(UDAnimNumber)anim to:(NSString *)value problem:(NSString **)problem {
    if (![UDAnimationConfig isValue:value ofField:field problem:problem]) return NO;
    UDConfigToken *token = [[self.config entryOfAnimation:anim] tokenOf:field];
    NSString *before = token.text;
    if (before && [before isEqualToString:value]) return YES;
    return [self _setField:field ofAnimation:anim to:value problem:problem];
}

- (BOOL)_setField:(NSInteger)field ofAnimation:(NSInteger)anim to:(NSString *)value problem:(NSString **)problem {
    NSString *before = [[self.config entryOfAnimation:(UDAnimNumber)anim] tokenOf:(UDAnimationField)field].text;
    UDTextEdit *edit = [self.config setField:(UDAnimationField)field ofAnimation:(UDAnimNumber)anim to:value problem:problem];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _setField:field ofAnimation:anim to:before problem:NULL];
    [undoManager setActionName:[NSString stringWithFormat:@"%@ of %@", [UDAnimationConfig nameOfField:(UDAnimationField)field],
                                [UDAnimationConfig nameOfAnimation:(UDAnimNumber)anim]]];
    [self _showConfig];
    return YES;
}

#pragma mark - The parameters

/// The parameter @a keyword's values @a values, one Undo named @a name:
/// its last line's tokens, or a line of it added.
- (BOOL)_setParameter:(NSString *)keyword values:(NSArray<NSString *> *)values named:(NSString *)name {
    UDAnimationParameter *last = [self.config parameterNamed:keyword];
    NSMutableArray<NSString *> *before = nil;
    if (last) {
        before = [NSMutableArray array];
        for (UDConfigToken *token in last.values) [before addObject:token.text];
        if ([before isEqualToArray:values]) return YES;
    }
    UDTextEdit *edit = [self.config setParameter:keyword values:values];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    if (before && before.count == values.count) {
        [[undoManager prepareWithInvocationTarget:self] _setParameter:keyword values:before named:name];
    } else {
        [[undoManager prepareWithInvocationTarget:self] _removeParameter:keyword named:name];
    }
    [undoManager setActionName:name];
    [self _showConfig];
    return YES;
}

/// The last line of @a keyword taken out, one Undo named @a name.
- (BOOL)_removeParameter:(NSString *)keyword named:(NSString *)name {
    NSData *text = self.config.text;
    UDTextEdit *edit = [self.config removeParameter:keyword];
    if (edit == nil) return NO;
    NSString *removed = UDLatin1String(text, edit.range);
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _insertParameterLine:removed at:edit.range.location
                                                                 keyword:keyword named:name];
    [undoManager setActionName:name];
    [self _showConfig];
    return YES;
}

/// @a line (what _removeParameter: took out) back at @a location.
- (BOOL)_insertParameterLine:(NSString *)line at:(NSUInteger)location keyword:(NSString *)keyword named:(NSString *)name {
    UDTextEdit *edit = [self.config insertParameterLine:line at:location];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _removeParameter:keyword named:name];
    [undoManager setActionName:name];
    [self _showConfig];
    return YES;
}

- (IBAction)setGender:(id)sender {
    NSInteger tag = self.genderPopUp.selectedTag;
    if (tag < 0 || tag > UDGenderNeuter || tag == self.config.gender) return;
    if (![self _setParameter:@"sex" values:@[ [UDAnimationConfig wordOfGender:(UDGender)tag] ] named:@"Sex"]) {
        [self _showProblem:@"The sex is not set."];
        [self _showConfig];
    }
}

- (IBAction)setFootsteps:(id)sender {
    NSInteger tag = self.footstepsPopUp.selectedTag;
    if (tag < 0 || tag > UDFootstepsEnergy || tag == self.config.footsteps) return;
    if (![self _setParameter:@"footsteps" values:@[ [UDAnimationConfig wordOfFootsteps:(UDFootsteps)tag] ] named:@"Footsteps"]) {
        [self _showProblem:@"The footsteps are not set."];
        [self _showConfig];
    }
}

- (IBAction)setHeadOffset:(id)sender {
    NSArray<NSTextField *> *fields = @[ self.headOffsetXField, self.headOffsetYField, self.headOffsetZField ];
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    for (NSTextField *field in fields) {
        NSString *value = [field.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!UDConfigIsFloat(value)) {
            [self _showProblem:@"The head offset is three numbers."];
            [self _showConfig];
            return;
        }
        [values addObject:value];
    }
    UDAnimationConfig *config = self.config;
    if (values[0].floatValue == config.headOffsetX && values[1].floatValue == config.headOffsetY
        && values[2].floatValue == config.headOffsetZ) {
        [self _showConfig];     // as it is
        return;
    }
    self.statusField.stringValue = @"";
    [self _setParameter:@"headoffset" values:values named:@"Head Offset"];
}

- (IBAction)setFixed:(id)sender {
    BOOL torso = [sender tag] == 1;
    NSString *keyword = torso ? @"fixedtorso" : @"fixedlegs";
    NSString *name = torso ? @"Fixed Torso" : @"Fixed Legs";
    BOOL on = (torso ? self.fixedTorsoButton : self.fixedLegsButton).state == NSControlStateValueOn;
    BOOL is = torso ? self.config.fixedTorso : self.config.fixedLegs;
    if (on == is) return;
    if (on) {
        [self _setParameter:keyword values:@[] named:name];
        return;
    }
    // each of its lines, as the config takes them out
    NSArray<NSString *> *removed = nil;
    NSArray<UDTextEdit *> *edits = [self.config removeParameters:keyword removed:&removed];
    if (edits.count == 0) return;
    NSUndoManager *undoManager = self.editUndoManager;
    [undoManager beginUndoGrouping];
    for (NSUInteger i = 0; i < edits.count; i++) {
        [self applyTextEdit:edits[i]];
        [[undoManager prepareWithInvocationTarget:self] _insertParameterLine:removed[i] at:edits[i].range.location
                                                                     keyword:keyword named:name];
    }
    [undoManager endUndoGrouping];
    [undoManager setActionName:name];
    [self _showConfig];
}

#pragma mark - Team Arena's animations

- (IBAction)addTeamArenaAnimations:(id)sender {
    if (![self _addTeamArenaAnimations]) [self _showProblem:@"The file has each of Team Arena's animations."];
}

- (BOOL)_addTeamArenaAnimations {
    UDAnimNumber first = self.config.firstGestures;
    UDTextEdit *edit = [self.config addTeamArenaAnimations];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _removeAnimationsFrom:first];
    [undoManager setActionName:@"Add Team Arena Animations"];
    [self _showConfig];
    return YES;
}

/// Team Arena's animations from @a first taken out (add's Undo).
- (BOOL)_removeAnimationsFrom:(NSInteger)first {
    UDTextEdit *edit = [self.config removeAnimationsFrom:(UDAnimNumber)first];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    [(UDAnimationConfigEditorViewController *)[undoManager prepareWithInvocationTarget:self] _addTeamArenaAnimations];
    [undoManager setActionName:@"Add Team Arena Animations"];
    [self _showConfig];
    return YES;
}

@end
