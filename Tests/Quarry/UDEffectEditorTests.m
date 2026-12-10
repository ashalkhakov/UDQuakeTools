/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectEditorTests.m — Jedi Academy's effect files' tabs, opened through
 * the extension in a Jedi Academy project of the test's own files: an
 * effect of sparks, a light and a sound, its shader. Its view and its
 * inspector's load from their XIB, connected; the inspector shows the rows
 * a primitive's type is made with, and each edit through them (a number
 * typed, a colour, a flag ticked, a name picked) writes its tokens and
 * nothing else, one Undo that puts the text back as it was, and Redo; the
 * effect plays as it is edited, a time sought always the same frame.
 */

#import "UDQuarryTestCase.h"
#import "UQProject.h"
#import "UDBaseDocument.h"
#import "UDEffectEditorViewController.h"
#import "UDEffectPreview.h"
#import "UDEffectTimelineView.h"
#import "UDEffectStageView.h"
#import "UDEffectFile.h"
#import "UDEffectDialect.h"
#import "UDGenericParser2.h"
#import "UDTransportController.h"
#import "UDShaderRenderer.h"
#import "UDSoftwareRenderer.h"
#import "UDInspectorViews.h"
#import "UDReferencePicker.h"

// An original effect: sparks thrown up, a flash of light, a crackle.
static NSString *const UDTestEffect =
    @"repeatDelay 1200\n"
     "\n"
     "particle\n"
     "{\n"
     "\tname sparks\n"
     "\tcount 8\n"
     "\tlife 500 800\n"
     "\tvelocity -40 -40 60 40 40 140\n"
     "\tgravity -200\n"
     "\trgb\n"
     "\t{\n"
     "\t\tstart 1 0.8 0.4\n"
     "\t\tend 1 0.2 0\n"
     "\t\tflags linear\n"
     "\t}\n"
     "\tsize\n"
     "\t{\n"
     "\t\tstart 4\n"
     "\t\tend 1\n"
     "\t\tflags linear\n"
     "\t}\n"
     "\tshaders\n"
     "\t[\n"
     "\t\tgfx/udtest/spark\n"
     "\t]\n"
     "}\n"
     "\n"
     "light\n"
     "{\n"
     "\tlife 300\n"
     "\tsize\n"
     "\t{\n"
     "\t\tstart 60\n"
     "\t}\n"
     "\trgb\n"
     "\t{\n"
     "\t\tstart 1 0.6 0.2\n"
     "\t}\n"
     "}\n"
     "\n"
     "sound\n"
     "{\n"
     "\tdelay 100\n"
     "\tsounds\n"
     "\t[\n"
     "\t\tsound/udtest/crackle.wav\n"
     "\t]\n"
     "}\n";

static NSString *const UDTestShaders =
    @"gfx/udtest/spark\n"
     "{\n"
     "\t{\n"
     "\t\tmap *white\n"
     "\t\tblendFunc GL_ONE GL_ONE\n"
     "\t\trgbGen vertex\n"
     "\t}\n"
     "}\n";

static NSString *const UDEffectPath = @"effects/udtest/sparks.efx";

@interface UDEffectEditorTests : UDQuarryTestCase
@end

@implementation UDEffectEditorTests

- (UDEffectEditorViewController *)openEffect {
    NSString *base = [self.scratchDirectory stringByAppendingPathComponent:@"install-jka"];
    NSDictionary<NSString *, NSString *> *files = @{
        [@"base/" stringByAppendingString:UDEffectPath]: UDTestEffect,
        @"base/shaders/udtest.shader": UDTestShaders,
    };
    for (NSString *path in files) {
        NSString *full = [base stringByAppendingPathComponent:path];
        [[NSFileManager defaultManager] createDirectoryAtPath:full.stringByDeletingLastPathComponent
                                  withIntermediateDirectories:YES attributes:nil error:NULL];
        XCTAssertTrue([[files[path] dataUsingEncoding:NSISOLatin1StringEncoding] writeToFile:full atomically:YES]);
    }
    UQTestWindow *controller = [self openWorkspaceWithSettings:@{
        @"game": @"jka", @"gamedir": @"base", @"fs_basepath": base, @"fs_savepath": base, @"fs_homepath": base,
        @"fs_cdpath": @"", @"fs_game": @"", @"fs_caseSensitiveOS": @YES}];
    [controller.window orderFront:nil];   // NSTabView sizes its views only in a window that is shown
    [controller showURL:[UQProject URLOfGamePath:UDEffectPath]];
    UDEffectEditorViewController *editor = (UDEffectEditorViewController *)controller.selectedEditor;
    XCTAssertTrue([editor isKindOfClass:[UDEffectEditorViewController class]], @"an effect opens in the effect editor, not %@", editor);
    if (![editor isKindOfClass:[UDEffectEditorViewController class]]) return nil;
    editor.preview.playing = NO;        // the tests choose the times drawn
    return editor;
}

/// Undo of @a name puts back @a before; Redo, @a after.
- (void)assertUndoOf:(NSString *)name in:(UDEffectEditorViewController *)editor before:(NSString *)before after:(NSString *)after {
    NSUndoManager *undoManager = editor.document.undoManager;
    XCTAssertEqualObjects(undoManager.undoActionName, name);
    [self finishEvent];
    [undoManager undo];
    XCTAssertEqualObjects(editor.currentText, before, @"Undo of %@ puts the text back", name);
    [undoManager redo];
    XCTAssertEqualObjects(editor.currentText, after, @"and Redo makes it again");
    [self finishEvent];
}

/// The file as the editor has it is the file its text reads as.
- (void)assertReadAgain:(UDEffectEditorViewController *)editor {
    UDEffectFile *again = [UDEffectFile fileOfText:editor.currentTextData files:nil];
    XCTAssertEqualObjects(editor.effectFile.text, again.text);
    XCTAssertEqual(editor.effectFile.topLevel.subGroups.count, again.topLevel.subGroups.count);
    XCTAssertEqual(editor.effectFile.multiplayer.primitives.count, again.multiplayer.primitives.count);
}

/// The inspector's row of @a key (in the value group @a group; nil, the
/// primitive's own) in @a column.
- (UDInspectorRowView *)row:(NSString *)key group:(nullable NSString *)group in:(NSView *)column {
    for (UDInspectorRowView *row in UDInspectorViewsOfClass(column, [UDInspectorRowView class])) {
        NSString *its = row.group.groupName.length > 0 ? row.group.groupName : nil;
        if ([row.keyName isEqualToString:key] && (its == group || [its isEqualToString:group])) return row;
    }
    return nil;
}

/// Its field of @a part of @a key's numbers.
- (UDInspectorValueField *)field:(NSString *)key part:(NSInteger)part group:(nullable NSString *)group in:(NSView *)column {
    for (UDInspectorValueField *field in UDInspectorViewsOfClass([self row:key group:group in:column], [UDInspectorValueField class])) {
        if (field.part == part) return field;
    }
    return nil;
}

/// @a text typed into @a field, and the field left.
- (void)type:(NSString *)text into:(UDInspectorValueField *)field of:(UDEffectEditorViewController *)editor {
    XCTAssertNotNil(field);
    field.stringValue = text;
    [NSApp sendAction:field.action to:field.target from:field];
}

/// Whether @a key's row (of @a group) is shown: its own and its group's.
- (BOOL)shows:(NSString *)key group:(nullable NSString *)group in:(UDEffectEditorViewController *)editor {
    UDInspectorRowView *row = [self row:key group:group in:editor.primitiveColumn];
    XCTAssertNotNil(row, @"a row of %@", key);
    return row != nil && !row.isHidden && !row.group.isHidden;
}

/// The flag button of @a flag in @a key's row.
- (UDInspectorFlagButton *)flag:(NSString *)flag of:(NSString *)key group:(nullable NSString *)group in:(UDEffectEditorViewController *)editor {
    for (UDInspectorFlagButton *button in UDInspectorViewsOfClass([self row:key group:group in:editor.primitiveColumn], [UDInspectorFlagButton class])) {
        if ([button.flagName isEqualToString:flag]) return button;
    }
    return nil;
}

/// The list row of @a key.
- (UDInspectorListView *)list:(NSString *)key in:(UDEffectEditorViewController *)editor {
    UDInspectorRowView *row = [self row:key group:nil in:editor.primitiveColumn];
    XCTAssertTrue([row isKindOfClass:[UDInspectorListView class]]);
    return (UDInspectorListView *)row;
}

- (void)testTheViewAndTheInspectorLoadConnected {
    UDEffectEditorViewController *editor = [self openEffect];
    if (editor == nil) return;
    XCTAssertNotNil(editor.viewerView);
    XCTAssertNotNil(editor.primitivesTable);
    XCTAssertNotNil(editor.addPrimitivePopUp);
    XCTAssertNotNil(editor.removePrimitiveButton);
    XCTAssertNotNil(editor.duplicatePrimitiveButton);
    XCTAssertTrue([editor.stageView isKindOfClass:[UDEffectStageView class]]);
    XCTAssertNotNil(editor.previewImageView);
    XCTAssertNotNil(editor.transportView);
    XCTAssertTrue([editor.timelineView isKindOfClass:[UDEffectTimelineView class]]);
    XCTAssertNotNil(editor.dialectPopUp);
    XCTAssertNotNil(editor.floorButton);
    XCTAssertNotNil(editor.statusField);
    XCTAssertNotNil(editor.effectView);
    XCTAssertTrue([editor.effectColumn isKindOfClass:[UDInspectorColumnView class]]);
    XCTAssertNotNil(editor.effectSummaryField);
    XCTAssertNotNil(editor.effectProblemField);
    XCTAssertNotNil(editor.primitiveView);
    XCTAssertNotNil(editor.primitiveScroll);
    XCTAssertTrue([editor.primitiveColumn isKindOfClass:[UDInspectorColumnView class]]);
    XCTAssertNotNil(editor.primitiveTitleField);
    XCTAssertNotNil(editor.primitiveSummaryField);
    XCTAssertNotNil(editor.noPrimitiveField);
    XCTAssertNotNil(editor.primitiveProblemField);
    XCTAssertEqual(editor.primitivesTable.dataSource, (id)editor);
    // each control says what it is of (the XIB's attributes), and sends its edit to the editor
    NSArray *fields = UDInspectorViewsOfClass(editor.primitiveColumn, [UDInspectorValueField class]);
    XCTAssertGreaterThan(fields.count, 40u);
    for (UDInspectorValueField *field in [fields arrayByAddingObjectsFromArray:UDInspectorViewsOfClass(editor.effectColumn, [UDInspectorValueField class])]) {
        XCTAssertGreaterThan(field.row.keyName.length, 0u, @"a field of a key");
        XCTAssertEqual(field.target, (id)editor);
        XCTAssertEqualObjects(NSStringFromSelector(field.action), @"changeValue:");
    }
    NSArray *wells = UDInspectorViewsOfClass(editor.primitiveColumn, [UDInspectorColorWell class]);
    XCTAssertEqual(wells.count, 4u, @"rgb's start and end, each its least and greatest");
    for (UDInspectorColorWell *well in wells) {
        XCTAssertEqualObjects(well.row.group.groupName, @"rgb");
        XCTAssertEqualObjects(NSStringFromSelector(well.action), @"setColorOfWell:");
    }
    NSArray *flags = UDInspectorViewsOfClass(editor.primitiveColumn, [UDInspectorFlagButton class]);
    XCTAssertEqual(flags.count, 17u + 15u + 5u * 5u + 1u, @"flags, spawn flags, five value groups' flags, shellsound");
    for (UDInspectorFlagButton *button in flags) {
        XCTAssertGreaterThan(button.flagName.length, 0u);
        XCTAssertEqual(button.target, (id)editor);
    }
    NSArray *lists = UDInspectorViewsOfClass(editor.primitiveColumn, [UDInspectorListView class]);
    XCTAssertEqual(lists.count, 7u, @"shaders, models, sounds, emitfx, impactfx, deathfx, playfx");
    for (UDInspectorListView *list in lists) {
        XCTAssertEqual(list.table.dataSource, (id)editor, @"%@'s table", list.keyName);
        XCTAssertEqual(list.table.delegate, (id)editor);
    }
    XCTAssertEqual(editor.timelineView.target, editor);
    XCTAssertEqual(editor.stageView.preview, editor.preview);
    XCTAssertEqual(editor.transport.playable, (id)editor.preview);

    NSArray<UDEditorPane *> *panes = editor.inspectorPanes;
    XCTAssertEqual(panes.count, 2u);
    XCTAssertEqual(panes.firstObject.view, editor.effectView);
    XCTAssertEqual(panes.lastObject.view, editor.primitiveView);

    // the file's primitives, a row and a lane each; the effect's own key
    XCTAssertEqual(editor.primitivesTable.numberOfRows, 3);
    XCTAssertEqual(editor.timelineView.primitives.count, 3u);
    XCTAssertEqualObjects([self field:@"repeatDelay" part:0 group:nil in:editor.effectColumn].stringValue, @"1200");
    XCTAssertTrue([editor.effectSummaryField.stringValue containsString:@"3 primitives"], @"%@", editor.effectSummaryField.stringValue);
    XCTAssertFalse(editor.noPrimitiveField.isHidden, @"none chosen");
    XCTAssertTrue(editor.primitiveScroll.isHidden);
    // a type of each a primitive can be, offered
    XCTAssertNotNil([editor.addPrimitivePopUp itemWithTitle:@"decal"]);
    XCTAssertNotNil([editor.addPrimitivePopUp itemWithTitle:@"fxrunner"]);
    XCTAssertEqual(editor.effectFile.problems.count, 0u, @"%@", editor.effectFile.problems);
}

- (void)testTheRowsAreThoseItsTypeIsMadeWith {
    UDEffectEditorViewController *editor = [self openEffect];
    if (editor == nil) return;
    [editor selectPrimitiveAtIndex:0];      // the sparks: a particle
    XCTAssertTrue(editor.noPrimitiveField.isHidden);
    XCTAssertEqualObjects(editor.primitiveTitleField.stringValue, @"Particle \u201Csparks\u201D");
    XCTAssertEqualObjects(editor.primitiveSummaryField.stringValue, [UDEffectDialect word:@"particle" in:editor.dialect.primitiveTypes].summary);
    for (NSString *key in @[ @"name", @"count", @"life", @"delay", @"origin", @"velocity", @"gravity", @"wind", @"rotation",
                             @"bounce", @"shaders", @"impactfx", @"flags", @"spawnFlags", @"materialImpact" ]) {
        XCTAssertTrue([self shows:key group:nil in:editor], @"a particle's %@", key);
    }
    for (NSString *key in @[ @"origin2", @"models", @"sounds", @"playfx", @"emitfx", @"density", @"angle", @"intensity", @"cullrange" ]) {
        XCTAssertFalse([self shows:key group:nil in:editor], @"not a particle's %@", key);
    }
    for (NSString *group in @[ @"rgb", @"alpha", @"size" ]) XCTAssertTrue([self shows:@"start" group:group in:editor], @"%@", group);
    for (NSString *group in @[ @"size2", @"length" ]) XCTAssertFalse([self shows:@"start" group:group in:editor], @"%@", group);
    // the shown ones stacked: each row under the last
    UDInspectorRowView *life = [self row:@"life" group:nil in:editor.primitiveColumn];
    UDInspectorRowView *delay = [self row:@"delay" group:nil in:editor.primitiveColumn];
    XCTAssertEqual(NSMinY(delay.frame), NSMaxY(life.frame));
    XCTAssertEqualWithAccuracy(NSHeight(editor.primitiveColumn.frame),
                               NSMaxY([editor.primitiveColumn.subviews.lastObject frame]), 0.5, @"the column as tall as its groups");

    [editor selectPrimitiveAtIndex:1];      // the light: a size, a colour, a life
    XCTAssertTrue([self shows:@"life" group:nil in:editor]);
    XCTAssertFalse([self shows:@"velocity" group:nil in:editor]);
    XCTAssertFalse([self shows:@"shaders" group:nil in:editor]);
    XCTAssertTrue([self shows:@"start" group:@"size" in:editor]);
    XCTAssertFalse([self shows:@"start" group:@"alpha" in:editor]);

    [editor selectPrimitiveAtIndex:2];      // the sound
    XCTAssertTrue([self shows:@"sounds" group:nil in:editor]);
    XCTAssertFalse([self shows:@"life" group:nil in:editor]);
    XCTAssertFalse([self shows:@"start" group:@"rgb" in:editor]);
    UDInspectorRowView *motion = [self row:@"velocity" group:nil in:editor.primitiveColumn];
    XCTAssertTrue(motion.group.isHidden, @"a group none of whose rows it has");

    // a camera shake's bounce is its intensity
    [editor.addPrimitivePopUp selectItemWithTitle:@"cameraShake"];
    [editor addPrimitive:editor.addPrimitivePopUp];
    XCTAssertTrue([self shows:@"intensity" group:nil in:editor]);
    XCTAssertFalse([self shows:@"bounce" group:nil in:editor]);
}

- (void)testANumberIsWrittenOverAndUndone {
    UDEffectEditorViewController *editor = [self openEffect];
    if (editor == nil) return;
    [editor selectPrimitiveAtIndex:0];
    NSView *column = editor.primitiveColumn;
    UDInspectorValueField *least = [self field:@"life" part:0 group:nil in:column];
    UDInspectorValueField *most = [self field:@"life" part:1 group:nil in:column];
    XCTAssertEqualObjects(least.stringValue, @"500");
    XCTAssertEqualObjects(most.stringValue, @"800");
    [self type:@"900" into:most of:editor];
    NSString *after = [UDTestEffect stringByReplacingOccurrencesOfString:@"\tlife 500 800\n" withString:@"\tlife 500 900\n"];
    XCTAssertEqualObjects(editor.currentText, after, @"the value's tokens written, nothing else");
    [self assertReadAgain:editor];
    XCTAssertEqual([editor.effectFile.multiplayer primitiveOfGroup:editor.selectedPrimitive].life.max, 900);
    [self assertUndoOf:@"life" in:editor before:UDTestEffect after:after];

    // a range's max left empty: its min alone, which the empty field shows
    [self type:@"" into:[self field:@"life" part:1 group:nil in:column] of:editor];
    XCTAssertTrue([editor.currentText containsString:@"\tlife 500\n"], @"%@", editor.currentText);
    XCTAssertEqualObjects([[self field:@"life" part:1 group:nil in:column].cell placeholderString], @"500");
    [self assertReadAgain:editor];

    // a vector's: its greatest corner's z; a key it has not, added
    XCTAssertEqualObjects([self field:@"velocity" part:5 group:nil in:column].stringValue, @"140");
    NSString *before = editor.currentText;
    [self type:@"4" into:[self field:@"origin" part:0 group:nil in:column] of:editor];
    XCTAssertTrue([editor.currentText containsString:@"\torigin 4 0 0\n"], @"%@", editor.currentText);
    [self assertUndoOf:@"origin" in:editor before:before after:editor.currentText];
    // all of it emptied: taken out
    [self type:@"" into:[self field:@"origin" part:0 group:nil in:column] of:editor];
    XCTAssertEqualObjects(editor.currentText, before);

    // what is not a number is refused, nothing written
    [self type:@"lots" into:[self field:@"gravity" part:0 group:nil in:column] of:editor];
    XCTAssertEqualObjects(editor.currentText, before);
    XCTAssertGreaterThan(editor.primitiveProblemField.stringValue.length, 0u);
    XCTAssertEqualObjects([self field:@"gravity" part:0 group:nil in:column].stringValue, @"-200", @"the field shows the file again");

    // a name, and the effect's own key in the Effect pane
    [self type:@"embers" into:[self field:@"name" part:0 group:nil in:column] of:editor];
    XCTAssertTrue([editor.currentText containsString:@"\tname embers\n"]);
    XCTAssertEqualObjects(editor.primitiveTitleField.stringValue, @"Particle \u201Cembers\u201D");
    [self type:@"1500" into:[self field:@"repeatDelay" part:0 group:nil in:editor.effectColumn] of:editor];
    XCTAssertTrue([editor.currentText hasPrefix:@"repeatDelay 1500\n"]);
    XCTAssertEqual(editor.preview.span, 1500);
    [self assertReadAgain:editor];
}

- (void)testAValueGroupIsAddedWithItsFirstKeyAndTakenOutWithItsLast {
    UDEffectEditorViewController *editor = [self openEffect];
    if (editor == nil) return;
    [editor selectPrimitiveAtIndex:0];
    UDInspectorValueField *start = [self field:@"start" part:0 group:@"alpha" in:editor.primitiveColumn];
    XCTAssertEqualObjects(start.stringValue, @"");
    [self type:@"0.5" into:start of:editor];
    XCTAssertTrue([editor.currentText containsString:@"\talpha\n\t{\n\t\tstart 0.5\n\t}\n"], @"%@", editor.currentText);
    XCTAssertEqualWithAccuracy([editor.effectFile.multiplayer primitiveOfGroup:editor.selectedPrimitive].alphaStart.min, 0.5f, 0.001f);
    [self assertReadAgain:editor];
    NSString *added = editor.currentText;
    [self assertUndoOf:@"alpha start" in:editor before:UDTestEffect after:added];

    [self type:@"" into:[self field:@"start" part:0 group:@"alpha" in:editor.primitiveColumn] of:editor];
    XCTAssertEqualObjects(editor.currentText, UDTestEffect, @"the group with its last key");
    [self assertUndoOf:@"alpha start" in:editor before:added after:UDTestEffect];
}

- (void)testAColourIsPickedBetweenTwo {
    UDEffectEditorViewController *editor = [self openEffect];
    if (editor == nil) return;
    [editor selectPrimitiveAtIndex:0];
    NSArray *wells = UDInspectorViewsOfClass([self row:@"start" group:@"rgb" in:editor.primitiveColumn], [UDInspectorColorWell class]);
    XCTAssertEqual(wells.count, 2u);
    UDInspectorColorWell *least = [wells[0] part] == 0 ? wells[0] : wells[1];
    UDInspectorColorWell *most = least == wells[0] ? wells[1] : wells[0];
    NSColor *shown = [least.color colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
    XCTAssertEqualWithAccuracy(shown.greenComponent, 0.8, 0.002);
    XCTAssertEqualWithAccuracy([most.color colorUsingColorSpaceName:NSCalibratedRGBColorSpace].greenComponent, 0.8, 0.002,
                               @"one colour: both wells it");
    most.color = [NSColor colorWithCalibratedRed:0 green:0 blue:1 alpha:1];
    [NSApp sendAction:most.action to:most.target from:most];
    XCTAssertTrue([editor.currentText containsString:@"\t\tstart 1 0.8 0.4 0 0 1\n"], @"%@", editor.currentText);
    [self assertReadAgain:editor];
    [self assertUndoOf:@"rgb start" in:editor before:UDTestEffect after:editor.currentText];
    // the same colour again: written as one
    most.color = [NSColor colorWithCalibratedRed:1 green:0.8 blue:0.4 alpha:1];
    [NSApp sendAction:most.action to:most.target from:most];
    XCTAssertEqualObjects(editor.currentText, UDTestEffect);
}

- (void)testFlagsAreTickedAndUnticked {
    UDEffectEditorViewController *editor = [self openEffect];
    if (editor == nil) return;
    [editor selectPrimitiveAtIndex:0];
    UDInspectorFlagButton *useAlpha = [self flag:@"useAlpha" of:@"flags" group:nil in:editor];
    XCTAssertEqual(useAlpha.state, NSControlStateValueOff);
    [useAlpha performClick:nil];
    XCTAssertTrue([editor.currentText containsString:@"\tflags useAlpha\n"], @"%@", editor.currentText);
    XCTAssertEqual([self flag:@"useAlpha" of:@"flags" group:nil in:editor].state, NSControlStateValueOn);
    XCTAssertTrue([editor.effectFile.multiplayer primitiveOfGroup:editor.selectedPrimitive].flags & UDFxUseAlpha);
    [self assertReadAgain:editor];
    NSString *ticked = editor.currentText;
    [self assertUndoOf:@"Set useAlpha" in:editor before:UDTestEffect after:ticked];

    // the last one off: the key goes
    [[self flag:@"useAlpha" of:@"flags" group:nil in:editor] performClick:nil];
    XCTAssertEqualObjects(editor.currentText, UDTestEffect);
    [self assertUndoOf:@"Clear useAlpha" in:editor before:ticked after:UDTestEffect];

    // spawn flags the same; a value group's, in it
    XCTAssertTrue([editor setFlag:@"orgOnSphere" of:@"spawnFlags" inValueGroup:nil on:YES]);
    XCTAssertTrue([editor.currentText containsString:@"\tspawnFlags orgOnSphere\n"]);
    XCTAssertTrue([editor.effectFile.multiplayer primitiveOfGroup:editor.selectedPrimitive].spawnFlags & UDFxOrgOnSphere);
    UDInspectorFlagButton *wave = [self flag:@"wave" of:@"flags" group:@"size" in:editor];
    XCTAssertEqual([self flag:@"linear" of:@"flags" group:@"size" in:editor].state, NSControlStateValueOn);
    [wave performClick:nil];
    XCTAssertTrue([editor.currentText containsString:@"\t\tend 1\n\t\tflags linear wave\n"], @"%@", editor.currentText);
    [self assertReadAgain:editor];

    // the other game's flags: shown, not to be ticked
    XCTAssertTrue([self flag:@"relative" of:@"flags" group:nil in:editor].isEnabled, @"multiplayer's");
    XCTAssertFalse([self flag:@"lessAttenuation" of:@"spawnFlags" group:nil in:editor].isEnabled, @"single player's");
}

- (void)testListsOfNamesArePickedTypedAndTakenOut {
    UDEffectEditorViewController *editor = [self openEffect];
    if (editor == nil) return;
    [editor selectPrimitiveAtIndex:0];
    UDInspectorListView *shaders = [self list:@"shaders" in:editor];
    XCTAssertEqual(shaders.table.numberOfRows, 1);
    NSTableColumn *name = [shaders.table tableColumnWithIdentifier:@"name"];
    XCTAssertNotNil([shaders.table tableColumnWithIdentifier:@"image"], @"a shader's picture beside it");
    XCTAssertEqualObjects([editor tableView:shaders.table objectValueForTableColumn:name row:0], @"gfx/udtest/spark");

    XCTAssertTrue(([editor setNames:@[ @"gfx/udtest/spark", @"gfx/udtest/ember" ] ofList:@"shaders"]));
    XCTAssertTrue([editor.currentText containsString:@"\t\tgfx/udtest/spark\n\t\tgfx/udtest/ember\n"], @"%@", editor.currentText);
    XCTAssertEqual(shaders.table.numberOfRows, 2);
    [self assertReadAgain:editor];
    NSString *two = editor.currentText;
    [self assertUndoOf:@"shaders" in:editor before:UDTestEffect after:two];

    // one typed over in its row; the one chosen taken out
    [editor tableView:shaders.table setObjectValue:@"gfx/udtest/flare" forTableColumn:name row:1];
    XCTAssertEqualObjects([editor namesOfList:@"shaders"], (@[ @"gfx/udtest/spark", @"gfx/udtest/flare" ]));
    [shaders.table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    [editor removeListItem:shaders.table];
    XCTAssertEqualObjects(editor.currentText, UDTestEffect);

    // a key it has not, written as one name
    XCTAssertTrue([editor setNames:@[ @"udtest/sparks" ] ofList:@"impactfx"]);
    XCTAssertTrue([editor.currentText containsString:@"\timpactfx udtest/sparks\n"], @"%@", editor.currentText);
    XCTAssertTrue([editor setNames:@[] ofList:@"impactfx"]);
    XCTAssertEqualObjects(editor.currentText, UDTestEffect);

    // what the pickers offer: the game's shaders and effects, as the keys name them
    NSMutableArray *details = [NSMutableArray array];
    UDReferenceField *field = [UDReferenceField fieldTitled:@"" key:@"shaders" controller:editor kind:UDReferenceShaders];
    XCTAssertTrue([[UDReferencePicker namesFor:field workspace:editor.workspace details:details] containsObject:@"gfx/udtest/spark"]);
    field.kind = UDReferenceEffects;
    XCTAssertTrue([[UDReferencePicker namesFor:field workspace:editor.workspace details:details] containsObject:@"udtest/sparks"]);
}

- (void)testPrimitivesAreAddedDuplicatedAndTakenOut {
    UDEffectEditorViewController *editor = [self openEffect];
    if (editor == nil) return;
    NSPopUpButton *popUp = editor.addPrimitivePopUp;
    [popUp selectItemWithTitle:@"decal"];
    [editor addPrimitive:popUp];
    XCTAssertEqual(editor.primitivesTable.numberOfRows, 4);
    XCTAssertEqual(editor.primitivesTable.selectedRow, 3, @"the new one chosen");
    XCTAssertEqualObjects(editor.selectedPrimitive.name.text, @"decal");
    XCTAssertTrue([editor.currentText hasPrefix:UDTestEffect]);
    [self assertReadAgain:editor];
    [self assertUndoOf:@"Add decal" in:editor before:UDTestEffect after:editor.currentText];
    [editor.document.undoManager undo];
    XCTAssertEqualObjects(editor.currentText, UDTestEffect);

    [editor selectPrimitiveAtIndex:1];
    [editor duplicatePrimitive:nil];
    XCTAssertEqual(editor.primitivesTable.numberOfRows, 4);
    XCTAssertEqual(editor.primitivesTable.selectedRow, 2, @"the copy chosen, after it");
    XCTAssertEqual(editor.effectFile.multiplayer.primitives.count, 4u);
    [self assertReadAgain:editor];
    NSString *duplicated = editor.currentText;
    [self assertUndoOf:@"Duplicate light" in:editor before:UDTestEffect after:duplicated];
    [editor.document.undoManager undo];

    [editor selectPrimitiveAtIndex:0];
    [editor removePrimitive:nil];
    XCTAssertEqual(editor.primitivesTable.numberOfRows, 2);
    XCTAssertFalse([editor.currentText containsString:@"sparks"]);
    [self assertReadAgain:editor];
    [self assertUndoOf:@"Remove particle" in:editor before:UDTestEffect after:editor.currentText];
}

- (void)testTheEffectPlaysAndATimeIsAlwaysTheSameFrame {
    UDEffectEditorViewController *editor = [self openEffect];
    if (editor == nil) return;
    UDEffectPreview *preview = editor.preview;
    XCTAssertEqual(preview.span, 1200, @"its repeatDelay");

    // the effect alone, the floor's grid not drawn
    preview.showsFloor = NO;
    [preview seekTo:200];
    NSUInteger effectOnly = preview.triangles.count;
    XCTAssertGreaterThan(effectOnly, 0u);
    preview.showsFloor = YES;
    [preview seekTo:200];
    UDTriangleList *frame = preview.triangles;
    XCTAssertNotNil(frame);
    XCTAssertEqual(preview.activeCount, 9u, @"eight sparks and the light");
    XCTAssertEqual(preview.lightCount, 1u);
    XCTAssertEqualObjects(preview.recentSounds, @[@"sound/udtest/crackle.wav"], @"the sound heard at 100 ms");
    XCTAssertTrue([editor.statusField.stringValue containsString:@"crackle"], @"%@", editor.statusField.stringValue);
    XCTAssertEqual(editor.timelineView.time, 200);
    NSData *picture = [preview softwarePicture].TIFFRepresentation;
    NSUInteger count = frame.count;
    XCTAssertGreaterThan(count, effectOnly, @"and the floor under it");

    // later, and back: the same frame
    [preview seekTo:700];
    XCTAssertEqual(preview.lightCount, 0u, @"the light is out");
    [preview seekTo:200];
    XCTAssertEqual(preview.triangles.count, count);
    XCTAssertEqualObjects([preview softwarePicture].TIFFRepresentation, picture);

    // another take: other sparks
    [editor newTake:nil];
    XCTAssertNotEqualObjects([preview softwarePicture].TIFFRepresentation, picture);
    preview.seed -= 1;
    XCTAssertEqualObjects([preview softwarePicture].TIFFRepresentation, picture);

    // an edit plays at once, at the time it is at
    [editor selectPrimitiveAtIndex:0];
    XCTAssertTrue([editor setValue:@"20" ofKey:@"count" inGroup:editor.selectedPrimitive problem:NULL]);
    XCTAssertEqual(preview.time, 200);
    XCTAssertEqual(preview.activeCount, 21u);
    XCTAssertTrue([editor setValue:@"2000" ofKey:@"repeatDelay" inGroup:editor.effectFile.topLevel problem:NULL]);
    XCTAssertEqual(preview.span, 2000);
    XCTAssertEqual(editor.timelineView.span, 2000);
}

- (void)testTheTimelineChoosesAndScrubs {
    UDEffectEditorViewController *editor = [self openEffect];
    if (editor == nil) return;
    UDEffectTimelineView *timeline = editor.timelineView;
    XCTAssertNotNil(timeline.window);
    // the second lane, at its middle
    NSPoint inLane = NSMakePoint(NSMidX(timeline.bounds), 16 + 20 * 1.5);
    XCTAssertEqual([timeline laneAtPoint:inLane], 1);
    NSPoint inWindow = [timeline convertPoint:inLane toView:nil];
    NSEvent *click = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:inWindow modifierFlags:0 timestamp:0
                                    windowNumber:timeline.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
    [timeline mouseDown:click];
    XCTAssertEqual(editor.primitivesTable.selectedRow, 1, @"the lane's primitive chosen");
    XCTAssertEqualObjects(editor.primitiveTitleField.stringValue, @"Light");
    XCTAssertEqual(editor.preview.time, [timeline timeAtX:inLane.x]);
    XCTAssertFalse(editor.preview.playing, @"scrubbing pauses it");
}

/// A mouse event of @a type at @a point of @a view, with @a flags.
- (NSEvent *)mouse:(NSEventType)type at:(NSPoint)point in:(NSView *)view flags:(NSEventModifierFlags)flags {
    return [NSEvent mouseEventWithType:type location:[view convertPoint:point toView:nil] modifierFlags:flags timestamp:0
                          windowNumber:view.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
}

- (void)testAnOriginIsDraggedOnTheStage {
    UDEffectEditorViewController *editor = [self openEffect];
    if (editor == nil) return;
    [editor selectPrimitiveAtIndex:1];      // the light, at the effect's origin
    UDEffectPreview *preview = editor.preview;
    XCTAssertEqual(preview.markedPrimitive, [editor.effectFile.multiplayer primitiveOfGroup:editor.selectedPrimitive],
                   @"the chosen primitive's origin marked");

    // a drag without Option turns the camera, writing nothing
    UDEffectStageView *stage = editor.stageView;
    NSPoint middle = NSMakePoint(NSMidX(stage.bounds), NSMidY(stage.bounds));
    float yaw = preview.yaw;
    [stage mouseDown:[self mouse:NSEventTypeLeftMouseDown at:middle in:stage flags:0]];
    [stage mouseDragged:[NSEvent mouseEventWithType:NSEventTypeLeftMouseDragged location:[stage convertPoint:middle toView:nil]
                                      modifierFlags:0 timestamp:0 windowNumber:stage.window.windowNumber context:nil
                                        eventNumber:0 clickCount:1 pressure:1]];
    [stage mouseUp:[self mouse:NSEventTypeLeftMouseUp at:middle in:stage flags:0]];
    XCTAssertEqualObjects(editor.currentText, UDTestEffect);
    preview.yaw = yaw;

    // with Option, the origin goes along, one Undo
    NSEventModifierFlags option = NSEventModifierFlagOption;
    [stage mouseDown:[self mouse:NSEventTypeLeftMouseDown at:middle in:stage flags:option]];
    NSPoint right = NSMakePoint(middle.x + 40, middle.y);
    [stage mouseDragged:[self mouse:NSEventTypeLeftMouseDragged at:NSMakePoint(middle.x + 20, middle.y) in:stage flags:option]];
    [stage mouseDragged:[self mouse:NSEventTypeLeftMouseDragged at:right in:stage flags:option]];
    [stage mouseUp:[self mouse:NSEventTypeLeftMouseUp at:right in:stage flags:option]];
    UDGPValue *origin = [editor.selectedPrimitive pairNamed:@"origin"];
    XCTAssertNotNil(origin, @"%@", editor.currentText);
    XCTAssertEqual([origin.topValue componentsSeparatedByString:@" "].count, 3u, @"%@", origin.topValue);
    // across the view, as the camera sees it: where it is made moved right on the screen
    UDPrimitiveTemplate *moved = [editor.effectFile.multiplayer primitiveOfGroup:editor.selectedPrimitive];
    float at[3];
    [preview worldOrigin:at ofPrimitive:moved];
    XCTAssertGreaterThan(fabsf(at[0]) + fabsf(at[1]) + fabsf(at[2]), 1.0f);
    XCTAssertEqual(preview.markedPrimitive, moved, @"the mark follows it");
    [self assertReadAgain:editor];
    [self assertUndoOf:@"Move Origin" in:editor before:UDTestEffect after:editor.currentText];
}

- (void)testSinglePlayersWordsAndPlay {
    UDEffectEditorViewController *editor = [self openEffect];
    if (editor == nil) return;
    XCTAssertTrue(editor.dialect.isMultiplayer);
    [editor selectPrimitiveAtIndex:0];
    XCTAssertTrue([self shows:@"wind" group:nil in:editor], @"multiplayer's wind");
    XCTAssertFalse([self shows:@"cullrange" group:nil in:editor]);
    [editor.dialectPopUp selectItemWithTag:0];
    [editor chooseDialect:editor.dialectPopUp];
    XCTAssertFalse(editor.dialect.isMultiplayer);
    XCTAssertEqual(editor.preview.dialect, editor.dialect);
    XCTAssertFalse([self shows:@"wind" group:nil in:editor], @"single player has none");
    XCTAssertTrue([self shows:@"cullrange" group:nil in:editor]);
    XCTAssertFalse([self flag:@"relative" of:@"flags" group:nil in:editor].isEnabled);
    XCTAssertTrue([self flag:@"lessAttenuation" of:@"spawnFlags" group:nil in:editor].isEnabled);
    [editor.preview seekTo:200];
    XCTAssertEqual(editor.preview.activeCount, 9u);
}

@end
