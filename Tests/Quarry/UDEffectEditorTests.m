/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectEditorTests.m — Jedi Academy's effect files' tabs, opened through
 * the extension in a Jedi Academy project of the test's own files: an
 * effect of sparks, a light and a sound, its shader. Its view and its
 * inspector's load from their XIB, connected; each edit writes its tokens
 * and nothing else, one Undo that puts the text back as it was, and Redo;
 * the effect plays as it is edited, a time sought always the same frame.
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

/// The row of the keys outline whose key is @a key.
- (NSInteger)rowOfKey:(NSString *)key in:(UDEffectEditorViewController *)editor {
    NSOutlineView *outline = editor.keysOutline;
    NSTableColumn *column = [outline tableColumnWithIdentifier:@"key"];
    for (NSInteger row = 0; row < outline.numberOfRows; row++) {
        id item = [outline itemAtRow:row];
        if ([[editor outlineView:outline objectValueForTableColumn:column byItem:item] isEqual:key]) return row;
    }
    return -1;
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
    XCTAssertNotNil(editor.keysView);
    XCTAssertNotNil(editor.keysTitleField);
    XCTAssertNotNil(editor.keysOutline);
    XCTAssertNotNil(editor.addKeyPopUp);
    XCTAssertNotNil(editor.removeKeyButton);
    XCTAssertNotNil(editor.keysProblemField);
    XCTAssertNotNil(editor.flagsView);
    XCTAssertNotNil(editor.flagsTable);
    XCTAssertNotNil(editor.spawnFlagsTable);
    XCTAssertEqual(editor.primitivesTable.dataSource, (id)editor);
    XCTAssertEqual(editor.keysOutline.dataSource, (id)editor);
    XCTAssertEqual(editor.flagsTable.dataSource, (id)editor);
    XCTAssertEqual(editor.spawnFlagsTable.dataSource, (id)editor);
    XCTAssertEqual(editor.timelineView.target, editor);
    XCTAssertEqual(editor.stageView.preview, editor.preview);
    XCTAssertEqual(editor.transport.playable, (id)editor.preview);

    NSArray<UDEditorPane *> *panes = editor.inspectorPanes;
    XCTAssertEqual(panes.count, 2u);
    XCTAssertEqual(panes.firstObject.view, editor.keysView);
    XCTAssertEqual(panes.lastObject.view, editor.flagsView);

    // the file's primitives, a row and a lane each; the effect's own key
    XCTAssertEqual(editor.primitivesTable.numberOfRows, 3);
    XCTAssertEqual(editor.timelineView.primitives.count, 3u);
    XCTAssertEqualObjects(editor.keysTitleField.stringValue, @"The effect");
    XCTAssertGreaterThanOrEqual([self rowOfKey:@"repeatDelay" in:editor], 0);
    // a type of each a primitive can be, offered
    XCTAssertNotNil([editor.addPrimitivePopUp itemWithTitle:@"decal"]);
    XCTAssertNotNil([editor.addPrimitivePopUp itemWithTitle:@"fxrunner"]);
    XCTAssertEqual(editor.effectFile.problems.count, 0u, @"%@", editor.effectFile.problems);
}

- (void)testAValueIsWrittenOverAndUndone {
    UDEffectEditorViewController *editor = [self openEffect];
    if (editor == nil) return;
    [editor selectPrimitiveAtIndex:0];
    XCTAssertEqualObjects(editor.keysTitleField.stringValue, @"particle “sparks”");
    NSInteger row = [self rowOfKey:@"life" in:editor];
    XCTAssertGreaterThanOrEqual(row, 0);
    NSOutlineView *outline = editor.keysOutline;
    [editor outlineView:outline setObjectValue:@"600 900" forTableColumn:[outline tableColumnWithIdentifier:@"value"]
                 byItem:[outline itemAtRow:row]];
    NSString *after = [UDTestEffect stringByReplacingOccurrencesOfString:@"\tlife 500 800\n" withString:@"\tlife 600 900\n"];
    XCTAssertEqualObjects(editor.currentText, after, @"the value's tokens written, nothing else");
    [self assertReadAgain:editor];
    XCTAssertEqual([editor.effectFile.multiplayer primitiveOfGroup:editor.selectedPrimitive].life.max, 900);
    [self assertUndoOf:@"life" in:editor before:UDTestEffect after:after];

    // a list's values, with commas
    row = [self rowOfKey:@"shaders" in:editor];
    XCTAssertEqualObjects([editor outlineView:outline objectValueForTableColumn:[outline tableColumnWithIdentifier:@"value"]
                                       byItem:[outline itemAtRow:row]], @"gfx/udtest/spark");
    [editor outlineView:outline setObjectValue:@"gfx/udtest/spark, gfx/udtest/ember"
         forTableColumn:[outline tableColumnWithIdentifier:@"value"] byItem:[outline itemAtRow:row]];
    XCTAssertTrue([editor.currentText containsString:@"\t\tgfx/udtest/spark\n\t\tgfx/udtest/ember\n"], @"%@", editor.currentText);
    [self assertReadAgain:editor];

    // what the game would not read back as it is refused, nothing written
    NSString *before = editor.currentText;
    row = [self rowOfKey:@"gravity" in:editor];
    [editor outlineView:outline setObjectValue:@"}" forTableColumn:[outline tableColumnWithIdentifier:@"value"]
                 byItem:[outline itemAtRow:row]];
    XCTAssertEqualObjects(editor.currentText, before);
    XCTAssertGreaterThan(editor.keysProblemField.stringValue.length, 0u);
}

- (void)testFlagsAreTickedAndUnticked {
    UDEffectEditorViewController *editor = [self openEffect];
    if (editor == nil) return;
    XCTAssertEqual(editor.flagsTable.numberOfRows, 0, @"no primitive chosen, no flags");
    [editor selectPrimitiveAtIndex:0];
    NSTableView *flags = editor.flagsTable;
    XCTAssertGreaterThan(flags.numberOfRows, 0);
    NSInteger useAlpha = -1;
    NSTableColumn *flagColumn = [flags tableColumnWithIdentifier:@"flag"], *on = [flags tableColumnWithIdentifier:@"on"];
    for (NSInteger row = 0; row < flags.numberOfRows; row++) {
        if ([[editor tableView:flags objectValueForTableColumn:flagColumn row:row] isEqual:@"useAlpha"]) useAlpha = row;
    }
    XCTAssertGreaterThanOrEqual(useAlpha, 0);
    XCTAssertEqualObjects([editor tableView:flags objectValueForTableColumn:on row:useAlpha], @NO);
    [editor tableView:flags setObjectValue:@YES forTableColumn:on row:useAlpha];
    XCTAssertTrue([editor.currentText containsString:@"\tflags useAlpha\n"], @"%@", editor.currentText);
    XCTAssertEqualObjects([editor tableView:flags objectValueForTableColumn:on row:useAlpha], @YES);
    XCTAssertTrue([editor.effectFile.multiplayer primitiveOfGroup:editor.selectedPrimitive].flags & UDFxUseAlpha);
    [self assertReadAgain:editor];
    NSString *ticked = editor.currentText;
    [self assertUndoOf:@"Set useAlpha" in:editor before:UDTestEffect after:ticked];

    // the last one off: the key goes
    [editor setFlag:@"useAlpha" of:@"flags" on:NO];
    XCTAssertEqualObjects(editor.currentText, UDTestEffect);
    [self assertUndoOf:@"Clear useAlpha" in:editor before:ticked after:UDTestEffect];

    // spawn flags the same
    XCTAssertTrue([editor setFlag:@"orgOnSphere" of:@"spawnFlags" on:YES]);
    XCTAssertTrue([editor.currentText containsString:@"\tspawnFlags orgOnSphere\n"]);
    XCTAssertTrue([editor.effectFile.multiplayer primitiveOfGroup:editor.selectedPrimitive].spawnFlags & UDFxOrgOnSphere);
    [self assertReadAgain:editor];
}

- (void)testKeysAreAddedAndTakenOut {
    UDEffectEditorViewController *editor = [self openEffect];
    if (editor == nil) return;
    [editor selectPrimitiveAtIndex:2];      // the sound
    NSPopUpButton *popUp = editor.addKeyPopUp;
    XCTAssertNil([popUp itemWithTitle:@"delay"], @"what it has is not offered");
    XCTAssertNil([popUp itemWithTitle:@"flags"], @"flags are ticked in Flags");
    XCTAssertNotNil([popUp itemWithTitle:@"origin"]);
    [popUp selectItemWithTitle:@"origin"];
    [editor addKey:popUp];
    NSString *added = editor.currentText;
    XCTAssertTrue([added containsString:@"\torigin 0 0 0\n}\n"], @"%@", added);
    [self assertReadAgain:editor];
    [self assertUndoOf:@"Add origin" in:editor before:UDTestEffect after:added];

    // a value group, and a key in it
    [popUp selectItemWithTitle:@"rgb"];
    [editor addKey:popUp];
    XCTAssertTrue([editor.currentText containsString:@"\trgb\n\t{\n\t}\n}\n"], @"%@", editor.currentText);
    NSInteger rgb = [self rowOfKey:@"rgb" in:editor];
    XCTAssertGreaterThanOrEqual(rgb, 0);
    [editor.keysOutline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)rgb] byExtendingSelection:NO];
    XCTAssertNotNil([popUp itemWithTitle:@"start"], @"a value group's keys offered in it");
    [popUp selectItemWithTitle:@"start"];
    [editor addKey:popUp];
    XCTAssertTrue([editor.currentText containsString:@"\t{\n\t\tstart 1 1 1\n\t}\n"], @"a colour starts white: %@", editor.currentText);
    [self assertReadAgain:editor];

    // the key chosen taken out, and put back by Undo
    NSString *before = editor.currentText;
    NSInteger delay = [self rowOfKey:@"delay" in:editor];
    [editor.keysOutline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)delay] byExtendingSelection:NO];
    [editor removeKey:nil];
    XCTAssertFalse([editor.currentText containsString:@"delay 100"]);
    [self assertReadAgain:editor];
    [self assertUndoOf:@"Remove delay" in:editor before:before after:editor.currentText];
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
    XCTAssertEqualObjects(editor.keysTitleField.stringValue, @"light");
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
    XCTAssertNotNil([editor.addKeyPopUp itemWithTitle:@"wind"], @"multiplayer's wind");
    [editor.dialectPopUp selectItemWithTag:0];
    [editor chooseDialect:editor.dialectPopUp];
    XCTAssertFalse(editor.dialect.isMultiplayer);
    XCTAssertEqual(editor.preview.dialect, editor.dialect);
    XCTAssertNil([editor.addKeyPopUp itemWithTitle:@"wind"], @"single player has none");
    XCTAssertNotNil([editor.addKeyPopUp itemWithTitle:@"cullrange"]);
    [editor.preview seekTo:200];
    XCTAssertEqual(editor.preview.activeCount, 9u);
}

@end
