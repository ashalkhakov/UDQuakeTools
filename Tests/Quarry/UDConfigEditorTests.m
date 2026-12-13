/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDConfigEditorTests.m — Quake 3's configs' tabs, opened through the
 * extension in a Quake 3 project of the test's own files: a player model's
 * animation.cfg, its skin, an arena file. Each view loads from its XIB,
 * connected; each edit writes its tokens and nothing else, one Undo that
 * puts the text back as it was, and Redo; an edited source is read when the
 * view comes back, what the game prints of it in Issues.
 */

#import "UDQuarryTestCase.h"
#import "UQProject.h"
#import "UDBaseDocument.h"
#import "UDAnimationConfigEditorViewController.h"
#import "UDModelSkinEditorViewController.h"
#import "UDArenaEditorViewController.h"
#import <UDCodeKit/UDDiagnosticStore.h>

// An original player model's animation.cfg: Quake 3's 25 animations, Team
// Arena's six left out (the game takes TORSO_GESTURE's).
static NSString *const UDTestAnimationConfig =
    @"// udtest's animations\n"
     "sex m\n"
     "footsteps boot\n"
     "headoffset 0 0 0\n"
     "\n"
     "0 30 0 25 // BOTH_DEATH1\n"
     "29 1 0 25 // BOTH_DEAD1\n"
     "30 30 0 25 // BOTH_DEATH2\n"
     "59 1 0 25 // BOTH_DEAD2\n"
     "60 30 0 25 // BOTH_DEATH3\n"
     "89 1 0 25 // BOTH_DEAD3\n"
     "90 40 0 20 // TORSO_GESTURE\n"
     "130 6 0 15 // TORSO_ATTACK\n"
     "136 6 0 15 // TORSO_ATTACK2\n"
     "142 5 0 20 // TORSO_DROP\n"
     "147 4 0 20 // TORSO_RAISE\n"
     "151 1 0 15 // TORSO_STAND\n"
     "152 1 0 15 // TORSO_STAND2\n"
     "153 8 8 20 // LEGS_WALKCR\n"
     "161 12 12 20 // LEGS_WALK\n"
     "173 9 9 18 // LEGS_RUN\n"
     "182 10 10 20 // LEGS_BACK\n"
     "192 10 10 15 // LEGS_SWIM\n"
     "202 8 0 15 // LEGS_JUMP\n"
     "210 4 0 15 // LEGS_LAND\n"
     "214 8 0 15 // LEGS_JUMPB\n"
     "222 4 0 15 // LEGS_LANDB\n"
     "226 10 10 15 // LEGS_IDLE\n"
     "236 10 10 15 // LEGS_IDLECR\n"
     "246 7 7 15 // LEGS_TURN\n";

static NSString *const UDTestSkin =
    @"tag_torso,\n"
     "l_legs,models/players/udtest/udlegs.tga\n"
     "l_feet,models/players/udtest/udfeet.tga\n";

static NSString *const UDTestArenas =
    @"{\n"
     "map \"udm1\"\n"
     "longname \"The First\"\n"
     "fraglimit 20\n"
     "type \"ffa tourney\"\n"
     "}\n"
     "{\n"
     "map \"udm2\"\n"
     "longname \"The Second\"\n"
     "bots\n"
     "}\n";

static NSString *const UDAnimationPath = @"models/players/udtest/animation.cfg";
static NSString *const UDSkinPath = @"models/players/udtest/lower_default.skin";
static NSString *const UDArenaPath = @"scripts/udmaps.arena";

/// A 2 × 2 32-bit TGA (udm1's levelshot).
static NSData *UDTestLevelshot(void) {
    uint8_t bytes[18 + 16] = { 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0, 2, 0, 32, 8 };
    for (int i = 0; i < 4; i++) {
        bytes[18 + i * 4 + 0] = 40;        // B
        bytes[18 + i * 4 + 1] = 120;       // G
        bytes[18 + i * 4 + 2] = 200;       // R
        bytes[18 + i * 4 + 3] = 255;       // A
    }
    return [NSData dataWithBytes:bytes length:sizeof bytes];
}

@interface UDConfigEditorTests : UDQuarryTestCase
@end

@implementation UDConfigEditorTests

- (UQTestWindow *)openFixture {
    NSString *base = [self.scratchDirectory stringByAppendingPathComponent:@"install-quake3"];
    NSDictionary<NSString *, id> *files = @{
        [@"baseq3/" stringByAppendingString:UDAnimationPath]: UDTestAnimationConfig,
        [@"baseq3/" stringByAppendingString:UDSkinPath]: UDTestSkin,
        [@"baseq3/" stringByAppendingString:UDArenaPath]: UDTestArenas,
        @"baseq3/levelshots/udm1.tga": UDTestLevelshot(),
    };
    for (NSString *path in files) {
        NSString *full = [base stringByAppendingPathComponent:path];
        [[NSFileManager defaultManager] createDirectoryAtPath:full.stringByDeletingLastPathComponent
                                  withIntermediateDirectories:YES attributes:nil error:NULL];
        id contents = files[path];
        NSData *data = [contents isKindOfClass:[NSData class]] ? contents : [contents dataUsingEncoding:NSISOLatin1StringEncoding];
        XCTAssertTrue([data writeToFile:full atomically:YES]);
    }
    UQTestWindow *controller = [self openWorkspaceWithSettings:@{
        @"game": @"quake3", @"fs_basepath": base, @"fs_savepath": base, @"fs_homepath": base,
        @"fs_cdpath": @"", @"fs_game": @"", @"fs_caseSensitiveOS": @YES}];
    [controller.window orderFront:nil];   // NSTabView sizes its views only in a window that is shown
    return controller;
}

- (id)open:(NSString *)path ofClass:(Class)class in:(UQTestWindow *)controller {
    [controller showURL:[UQProject URLOfGamePath:path]];
    UDBaseEditorViewController *editor = controller.selectedEditor;
    XCTAssertTrue([editor isKindOfClass:class], @"%@ opens in %@, not %@", path, class, editor);
    return [editor isKindOfClass:class] ? editor : nil;
}

/// The column @a identifier of @a table.
- (NSTableColumn *)column:(NSString *)identifier of:(NSTableView *)table {
    return [table tableColumnWithIdentifier:identifier];
}

/// Undo of @a name puts back @a before; Redo, @a after.
- (void)assertUndoOf:(NSString *)name in:(UDStructuredTextEditorViewController *)editor
              before:(NSString *)before after:(NSString *)after {
    NSUndoManager *undoManager = editor.document.undoManager;
    XCTAssertEqualObjects(undoManager.undoActionName, name);
    [self finishEvent];
    [undoManager undo];
    XCTAssertEqualObjects(editor.currentText, before, @"Undo of %@ puts the text back", name);
    [undoManager redo];
    XCTAssertEqualObjects(editor.currentText, after, @"and Redo makes it again");
    [self finishEvent];
}

#pragma mark - animation.cfg

- (void)testAnAnimationConfigOpensInItsTables {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDAnimationConfigEditorViewController *editor = [self open:UDAnimationPath ofClass:[UDAnimationConfigEditorViewController class] in:controller];
    if (editor == nil) return;
    XCTAssertFalse(editor.showsSource);
    XCTAssertFalse(editor.editorDocument.isDocumentEdited, @"opening it is no edit");
    for (NSString *outlet in @[ @"viewerView", @"genderPopUp", @"footstepsPopUp", @"headOffsetXField", @"headOffsetYField",
                                @"headOffsetZField", @"fixedLegsButton", @"fixedTorsoButton", @"animationsTable",
                                @"teamArenaButton", @"statusField" ]) {
        XCTAssertNotNil([editor valueForKey:outlet], @"%@ connected", outlet);
    }
    XCTAssertEqual(editor.animationsTable.dataSource, (id)editor);
    XCTAssertTrue(editor.config.isValid);
    XCTAssertEqual(editor.genderPopUp.selectedTag, UDGenderMale);
    XCTAssertEqual(editor.footstepsPopUp.selectedTag, UDFootstepsBoot);
    XCTAssertTrue(editor.teamArenaButton.isEnabled, @"Team Arena's six can be added");

    // the file's rows, then the ones the game makes
    NSTableView *table = editor.animationsTable;
    XCTAssertEqual(table.numberOfRows, UDAnim_MAX_ANIMATIONS + (UDAnim_MAX_TOTALANIMATIONS - UDAnim_MAX_ANIMATIONS - 1));
    NSInteger walk = [editor rowOfAnimation:UDAnim_LEGS_WALKCR];
    XCTAssertEqualObjects([editor tableView:table objectValueForTableColumn:[self column:@"name" of:table] row:walk], @"LEGS_WALKCR");
    XCTAssertEqualObjects([editor tableView:table objectValueForTableColumn:[self column:@"first" of:table] row:walk], @"153");
    NSString *engine = [editor tableView:table objectValueForTableColumn:[self column:@"engine" of:table] row:walk];
    XCTAssertTrue([engine hasPrefix:@"frames 90–97, 50 ms each"], @"the legs' frames less the torso's: %@", engine);
    NSInteger getFlag = [editor rowOfAnimation:UDAnim_TORSO_GETFLAG];
    XCTAssertEqualObjects([editor tableView:table objectValueForTableColumn:[self column:@"first" of:table] row:getFlag], @"");
    XCTAssertFalse([editor tableView:table shouldEditTableColumn:[self column:@"first" of:table] row:getFlag],
                   @"a row the file lacks has no token to edit");
}

- (void)testAnimationEditsWriteTheirTokens {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDAnimationConfigEditorViewController *editor = [self open:UDAnimationPath ofClass:[UDAnimationConfigEditorViewController class] in:controller];
    if (editor == nil) return;
    NSString *text = UDTestAnimationConfig;
    NSTableView *table = editor.animationsTable;

    // a frame, through the table
    NSInteger attack = [editor rowOfAnimation:UDAnim_TORSO_ATTACK];
    [editor tableView:table setObjectValue:@"131" forTableColumn:[self column:@"first" of:table] row:attack];
    NSString *after = [text stringByReplacingOccurrencesOfString:@"130 6 0 15" withString:@"131 6 0 15"];
    XCTAssertEqualObjects(editor.currentText, after, @"the token and nothing else");
    XCTAssertEqual([editor.config animation:UDAnim_TORSO_ATTACK].firstFrame, 131);
    [self finishEvent];
    XCTAssertTrue(editor.editorDocument.isDocumentEdited);
    [self assertUndoOf:@"First Frame of TORSO_ATTACK" in:editor before:text after:after];
    text = after;

    // not a number: refused
    [editor tableView:table setObjectValue:@"fast" forTableColumn:[self column:@"fps" of:table] row:attack];
    XCTAssertEqualObjects(editor.currentText, text);
    XCTAssertGreaterThan(editor.statusField.stringValue.length, 0u, @"why, in the status line");

    // the sex
    [editor.genderPopUp selectItemWithTag:UDGenderFemale];
    [editor setGender:editor.genderPopUp];
    after = [text stringByReplacingOccurrencesOfString:@"sex m" withString:@"sex f"];
    XCTAssertEqualObjects(editor.currentText, after);
    XCTAssertEqual(editor.config.gender, UDGenderFemale);
    [self assertUndoOf:@"Sex" in:editor before:text after:after];
    text = after;

    // the head offset
    editor.headOffsetZField.stringValue = @"1.5";
    [editor setHeadOffset:editor.headOffsetZField];
    after = [text stringByReplacingOccurrencesOfString:@"headoffset 0 0 0" withString:@"headoffset 0 0 1.5"];
    XCTAssertEqualObjects(editor.currentText, after);
    [self assertUndoOf:@"Head Offset" in:editor before:text after:after];
    text = after;

    // fixed legs: a line of its own; off again
    editor.fixedLegsButton.state = NSControlStateValueOn;
    [editor setFixed:editor.fixedLegsButton];
    XCTAssertTrue(editor.config.fixedLegs);
    after = editor.currentText;
    XCTAssertTrue([after containsString:@"headoffset 0 0 1.5\nfixedlegs\n"], @"after the last parameter: %@", after);
    [self assertUndoOf:@"Fixed Legs" in:editor before:text after:after];
    editor.fixedLegsButton.state = NSControlStateValueOff;
    [editor setFixed:editor.fixedLegsButton];
    XCTAssertFalse(editor.config.fixedLegs);
    XCTAssertEqualObjects(editor.currentText, text);
    [self assertUndoOf:@"Fixed Legs" in:editor before:after after:text];

    // Team Arena's animations, after the last
    [editor addTeamArenaAnimations:nil];
    after = editor.currentText;
    XCTAssertTrue([after hasPrefix:text]);
    XCTAssertEqual(editor.config.firstGestures, UDAnim_MAX_ANIMATIONS, @"the file has them all");
    XCTAssertFalse(editor.teamArenaButton.isEnabled);
    [self assertUndoOf:@"Add Team Arena Animations" in:editor before:text after:after];
}

- (void)testAnEditedAnimationConfigIsReadWhenTheViewComesBack {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDAnimationConfigEditorViewController *editor = [self open:UDAnimationPath ofClass:[UDAnimationConfigEditorViewController class] in:controller];
    if (editor == nil) return;
    editor.showsSource = YES;
    XCTAssertTrue([editor.viewerView isHidden], @"the source is shown instead");
    [self typeText:[UDTestAnimationConfig stringByReplacingOccurrencesOfString:@"sex m" withString:@"sex n"]
      intoTextView:editor.editorTextView];
    [self finishEvent];
    editor.showsSource = NO;
    XCTAssertFalse([editor.viewerView isHidden]);
    XCTAssertEqual(editor.genderPopUp.selectedTag, UDGenderNeuter, @"the edited text is read");
    XCTAssertEqualObjects(editor.document.undoManager.undoActionName, @"Edit Source");

    // too few animations: the game's error, in Issues
    editor.showsSource = YES;
    [self typeText:@"sex m\n0 30 0 25\n" intoTextView:editor.editorTextView];
    [self finishEvent];
    editor.showsSource = NO;
    XCTAssertFalse(editor.config.isValid);
    NSArray<UDDiagnosticItem *> *issues = editor.diagnosticStore.allDiagnostics;
    XCTAssertGreaterThan(issues.count, 0u, @"the game's error should be in Issues");
}

#pragma mark - .skin

- (void)testSkinEditsWriteTheirNames {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDModelSkinEditorViewController *editor = [self open:UDSkinPath ofClass:[UDModelSkinEditorViewController class] in:controller];
    if (editor == nil) return;
    XCTAssertNotNil(editor.viewerView);
    XCTAssertNotNil(editor.statusField);
    NSTableView *table = editor.surfacesTable;
    XCTAssertNotNil(table);
    XCTAssertEqual(table.dataSource, (id)editor);
    XCTAssertEqual(table.numberOfRows, 3);
    XCTAssertEqualObjects([editor tableView:table objectValueForTableColumn:[self column:@"note" of:table] row:0], @"a tag: skipped");
    XCTAssertEqualObjects(editor.statusField.stringValue, @"2 surfaces");
    NSString *text = UDTestSkin;

    // a shader, through the table
    [editor tableView:table setObjectValue:@"models/players/udtest/udlegs2.tga" forTableColumn:[self column:@"shader" of:table] row:1];
    NSString *after = [text stringByReplacingOccurrencesOfString:@"udlegs.tga" withString:@"udlegs2.tga"];
    XCTAssertEqualObjects(editor.currentText, after);
    [self assertUndoOf:@"Shader" in:editor before:text after:after];
    text = after;

    // a name with a comma: refused
    [editor tableView:table setObjectValue:@"l_a,b" forTableColumn:[self column:@"surface" of:table] row:1];
    XCTAssertEqualObjects(editor.currentText, text);

    // a surface added
    [editor addSurface:nil];
    after = editor.currentText;
    XCTAssertEqualObjects(after, [text stringByAppendingString:@"surface,*default\n"]);
    XCTAssertEqual(table.numberOfRows, 4);
    [self assertUndoOf:@"Add Surface" in:editor before:text after:after];
    [editor.document.undoManager undo];
    [self finishEvent];

    // two taken out, one Undo
    [table selectRowIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(1, 2)] byExtendingSelection:NO];
    [editor removeSurfaces:nil];
    XCTAssertEqualObjects(editor.currentText, @"tag_torso,\n");
    XCTAssertEqual(editor.skin.numSurfaces, 0);
    [self assertUndoOf:@"Remove Surfaces" in:editor before:text after:@"tag_torso,\n"];
}

#pragma mark - arenas

- (void)testArenaEditsWriteTheirTokens {
    UQTestWindow *controller = [self openFixture];
    if (controller == nil) return;
    UDArenaEditorViewController *editor = [self open:UDArenaPath ofClass:[UDArenaEditorViewController class] in:controller];
    if (editor == nil) return;
    for (NSString *outlet in @[ @"viewerView", @"arenasTable", @"pairsTable", @"levelshotView", @"statusField" ]) {
        XCTAssertNotNil([editor valueForKey:outlet], @"%@ connected", outlet);
    }
    NSTableView *arenas = editor.arenasTable, *pairs = editor.pairsTable;
    XCTAssertEqual(arenas.numberOfRows, 2);
    XCTAssertEqualObjects([editor tableView:arenas objectValueForTableColumn:[self column:@"longname" of:arenas] row:1], @"The Second");
    XCTAssertEqual(editor.shownArena, 0, @"the first chosen");
    XCTAssertEqual(pairs.numberOfRows, 4);
    XCTAssertNotNil(editor.levelshotView.image, @"udm1's levelshot");
    NSString *text = UDTestArenas;

    // a value, through the table: quoted where it is more than a word
    [editor tableView:pairs setObjectValue:@"ffa team" forTableColumn:[self column:@"value" of:pairs] row:3];
    NSString *after = [text stringByReplacingOccurrencesOfString:@"\"ffa tourney\"" withString:@"\"ffa team\""];
    XCTAssertEqualObjects(editor.currentText, after);
    [self assertUndoOf:@"Value" in:editor before:text after:after];
    text = after;

    // a value with a quote: refused
    [editor tableView:pairs setObjectValue:@"a\"b" forTableColumn:[self column:@"value" of:pairs] row:2];
    XCTAssertEqualObjects(editor.currentText, text);

    // a key added and taken out
    [editor addPair:nil];
    after = editor.currentText;
    XCTAssertEqual(pairs.numberOfRows, 5);
    XCTAssertTrue([after containsString:@"type \"ffa team\"\nkey value\n}"], @"%@", after);
    [self assertUndoOf:@"Add Key" in:editor before:text after:after];
    [editor.document.undoManager undo];
    [self finishEvent];
    [pairs selectRowIndexes:[NSIndexSet indexSetWithIndex:2] byExtendingSelection:NO];
    [editor removePair:nil];
    after = [text stringByReplacingOccurrencesOfString:@"fraglimit 20\n" withString:@""];
    XCTAssertEqualObjects(editor.currentText, after);
    [self assertUndoOf:@"Remove Key" in:editor before:text after:after];
    [editor.document.undoManager undo];
    [self finishEvent];

    // the second arena: no levelshot; taken out, and an arena added
    [arenas selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    XCTAssertNil(editor.levelshotView.image);
    XCTAssertEqual(pairs.numberOfRows, 3);
    XCTAssertEqualObjects([editor tableView:pairs objectValueForTableColumn:[self column:@"value" of:pairs] row:2], @"<NULL>",
                          @"a key without a value: the game's");
    [editor tableView:pairs setObjectValue:@"sarge" forTableColumn:[self column:@"value" of:pairs] row:2];
    after = [text stringByReplacingOccurrencesOfString:@"bots\n" withString:@"bots sarge\n"];
    XCTAssertEqualObjects(editor.currentText, after);
    [self assertUndoOf:@"Value" in:editor before:text after:after];
    [editor.document.undoManager undo];
    [self finishEvent];
    [editor removeArena:nil];
    after = editor.currentText;
    XCTAssertFalse([after containsString:@"udm2"]);
    XCTAssertEqual(arenas.numberOfRows, 1);
    [self assertUndoOf:@"Remove Arena" in:editor before:text after:after];
    [editor.document.undoManager undo];
    [self finishEvent];
    [editor addArena:nil];
    XCTAssertEqual(arenas.numberOfRows, 3);
    XCTAssertEqual(editor.shownArena, 2, @"the new one chosen");
    after = editor.currentText;
    XCTAssertTrue([after hasPrefix:text]);
    [self assertUndoOf:@"Add Arena" in:editor before:text after:after];
}

@end
