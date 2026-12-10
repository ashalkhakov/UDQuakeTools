/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDAnimationConfigEditorViewController.m
 */

#import "UDAnimationConfigEditorViewController.h"
#import "UDConfigEditing.h"
#import "UDWorkspaceItem.h"

NSString *const UDAnimationConfigSource = @"animation.cfg";

/// The sexes' letters and the footsteps' names, as the popups' tags order them.
static NSString *const UDGenderLetters[] = { @"m", @"f", @"n" };
static NSString *const UDFootstepsNames[] = { @"normal", @"boot", @"flesh", @"mech", @"energy" };

/// The table's columns' fields.
static BOOL UDFieldOfColumn(NSString *identifier, UDAnimationField *field) {
    NSArray<NSString *> *columns = @[ @"first", @"frames", @"loop", @"fps" ];
    NSUInteger index = [columns indexOfObject:identifier];
    if (index == NSNotFound) return NO;
    *field = (UDAnimationField)index;
    return YES;
}

static NSString *UDFieldName(UDAnimationField field) {
    switch (field) {
        case UDAnimationFieldFirstFrame: return @"First Frame";
        case UDAnimationFieldNumFrames: return @"Frames";
        case UDAnimationFieldLoopFrames: return @"Looping Frames";
        case UDAnimationFieldFPS: return @"FPS";
    }
    return @"";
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

/// The animations the game makes after reading the file, listed after its own.
static const int UDMadeAnimations = UDAnim_MAX_TOTALANIMATIONS - UDAnim_MAX_ANIMATIONS - 1;

- (UDAnimNumber)_animationOfRow:(NSInteger)row {
    NSInteger read = (NSInteger)self.config.entries.count;
    if (row < 0) return UDAnim_MAX_TOTALANIMATIONS;
    if (row < read) return self.config.entries[(NSUInteger)row].anim;
    if (row < read + UDMadeAnimations) return (UDAnimNumber)(UDAnim_MAX_ANIMATIONS + 1 + (row - read));
    return UDAnim_MAX_TOTALANIMATIONS;
}

- (nullable UDAnimationEntry *)_entryOf:(UDAnimNumber)anim {
    for (UDAnimationEntry *entry in self.config.entries) {
        if (entry.anim == anim) return entry;
    }
    return nil;
}

- (NSInteger)rowOfAnimation:(UDAnimNumber)anim {
    NSInteger rows = [self numberOfRowsInTableView:self.animationsTable];
    for (NSInteger row = 0; row < rows; row++) {
        if ([self _animationOfRow:row] == anim) return row;
    }
    return -1;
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
    UDAnimationEntry *entry = [self _entryOf:anim];
    if (entry.isGestures) [text appendString:@" (TORSO_GESTURE's)"];
    return text;
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    if (self.config == nil) return 0;
    return (NSInteger)self.config.entries.count + UDMadeAnimations;
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    UDAnimNumber anim = [self _animationOfRow:row];
    if (anim >= UDAnim_MAX_TOTALANIMATIONS) return nil;
    NSString *identifier = column.identifier;
    if ([identifier isEqualToString:@"name"]) return UDAnimationName(anim);
    if ([identifier isEqualToString:@"engine"]) return [self _engineTextOf:anim];
    UDAnimationField field;
    if (!UDFieldOfColumn(identifier, &field)) return nil;
    return [[self _entryOf:anim] tokenOf:field].text ?: @"";
}

- (BOOL)tableView:(NSTableView *)tableView shouldEditTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    UDAnimationField field;
    if (!UDFieldOfColumn(column.identifier, &field)) return NO;
    return [[self _entryOf:[self _animationOfRow:row]] tokenOf:field] != nil;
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
    if (!UDConfigIsInteger(value)) {
        if (problem) *problem = [NSString stringWithFormat:@"%@ is a whole number.", UDFieldName(field)];
        return NO;
    }
    UDConfigToken *token = [[self _entryOf:anim] tokenOf:field];
    NSString *before = token.text;
    if (before && [before isEqualToString:value]) return YES;
    return [self _setField:field ofAnimation:anim to:value problem:problem];
}

- (BOOL)_setField:(NSInteger)field ofAnimation:(NSInteger)anim to:(NSString *)value problem:(NSString **)problem {
    NSString *before = [[self _entryOf:(UDAnimNumber)anim] tokenOf:(UDAnimationField)field].text;
    UDTextEdit *edit = [self.config setField:(UDAnimationField)field ofAnimation:(UDAnimNumber)anim to:value
                                      inText:self.currentTextData problem:problem];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    [[undoManager prepareWithInvocationTarget:self] _setField:field ofAnimation:anim to:before problem:NULL];
    [undoManager setActionName:[NSString stringWithFormat:@"%@ of %@", UDFieldName((UDAnimationField)field),
                                UDAnimationName((UDAnimNumber)anim)]];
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
    UDTextEdit *edit = [self.config setParameter:keyword values:values inText:self.currentTextData];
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
    NSData *text = self.currentTextData;
    UDTextEdit *edit = [self.config removeParameter:keyword inText:text];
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
    UDTextEdit *edit = [self.config insertParameterLine:line at:location inText:self.currentTextData];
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
    if (![self _setParameter:@"sex" values:@[ UDGenderLetters[tag] ] named:@"Sex"]) {
        [self _showProblem:@"The sex is not set."];
        [self _showConfig];
    }
}

- (IBAction)setFootsteps:(id)sender {
    NSInteger tag = self.footstepsPopUp.selectedTag;
    if (tag < 0 || tag > UDFootstepsEnergy || tag == self.config.footsteps) return;
    if (![self _setParameter:@"footsteps" values:@[ UDFootstepsNames[tag] ] named:@"Footsteps"]) {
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
    // each of its lines: the game takes any one
    NSUndoManager *undoManager = self.editUndoManager;
    [undoManager beginUndoGrouping];
    while ([self.config parameterNamed:keyword] && [self _removeParameter:keyword named:name]) {
    }
    [undoManager endUndoGrouping];
    [undoManager setActionName:name];
}

#pragma mark - Team Arena's animations

- (IBAction)addTeamArenaAnimations:(id)sender {
    if (![self _addTeamArenaAnimations]) [self _showProblem:@"The file has each of Team Arena's animations."];
}

- (BOOL)_addTeamArenaAnimations {
    UDAnimNumber first = self.config.firstGestures;
    UDTextEdit *edit = [self.config addTeamArenaAnimationsInText:self.currentTextData];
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
    UDTextEdit *edit = [self.config removeAnimationsFrom:(UDAnimNumber)first inText:self.currentTextData];
    if (edit == nil) return NO;
    [self applyTextEdit:edit];
    NSUndoManager *undoManager = self.editUndoManager;
    [(UDAnimationConfigEditorViewController *)[undoManager prepareWithInvocationTarget:self] _addTeamArenaAnimations];
    [undoManager setActionName:@"Add Team Arena Animations"];
    [self _showConfig];
    return YES;
}

@end
