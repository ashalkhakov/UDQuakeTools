/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDShaderEditorTests.m — an idTech 3 shader's editor, driven through the
 * extension: its keywords, its stages, its game's own, and an edit written
 * back with the rest of the file as it was.
 */

#import "UDQuarryTestCase.h"
#import "UDDeclEditorViewController.h"
#import "UDShaderEditorViewController.h"
#import "UQProject.h"
#import "UQExtension.h"
#import "UDDeclManagedObjects.h"
#import <UDCodeKit/UDCodeKit.h>
#import "UDShaderParser.h"
#import "UDShaderPreview.h"
#import "UDShaderRenderer.h"
#import "UDGuiGLView.h"
#import "UDInspectorViews.h"

// Shaders of the tests' own, in Quake 3's layout.
static NSString *const UDShaderEditorFixture =
    @"// the tests' shaders\n"
     "textures/ud_test/wall\n"
     "{\n"
     "\tqer_editorimage textures/ud_test/wall.tga\n"
     "\tsurfaceparm nomarks\n"
     "\t{\n"
     "\t\tmap textures/ud_test/wall.tga\n"
     "\t\trgbGen identity\n"
     "\t}\n"
     "\t{\n"
     "\t\tmap $lightmap\n"
     "\t\tblendFunc filter\n"
     "\t}\n"
     "}\n"
     "\n"
     "textures/ud_test/lost\n"
     "{\n"
     "\t{\n"
     "\t\tmap textures/ud_test/missing.tga\n"
     "\t}\n"
     "}\n"
     "\n"
     "textures/ud_test/scroll\n"
     "{\n"
     "\t{\n"
     "\t\tmap textures/ud_test/wall\n"
     "\t\ttcMod scroll 0.5 0\n"
     "\t}\n"
     "}\n"
     "\n"
     "textures/ud_test/grate\n"
     "{\n"
     "\t{\n"
     "\t\tmap $whiteimage\n"
     "\t\trgbGen const ( 0 1 0 )\n"
     "\t}\n"
     "\t{\n"
     "\t\tmap textures/ud_test/grate.tga\n"
     "\t\talphaFunc GE128\n"
     "\t\tdepthWrite\n"
     "\t}\n"
     "}\n";

/// An uncompressed TGA (type 2) of the tests' own: its left half @a left,
/// its right half @a right (RGBA; 32 bits with @a alpha, else 24).
static NSData *UDTestTGA(int width, int height, BOOL alpha, const uint8_t left[4], const uint8_t right[4]) {
    NSMutableData *data = [NSMutableData dataWithLength:18];
    uint8_t *header = data.mutableBytes;
    header[2] = 2;
    header[12] = (uint8_t)width; header[13] = (uint8_t)(width >> 8);
    header[14] = (uint8_t)height; header[15] = (uint8_t)(height >> 8);
    header[16] = alpha ? 32 : 24;
    for (int y = 0; y < height; y++) {          // its bottom row first
        for (int x = 0; x < width; x++) {
            const uint8_t *c = x < width / 2 ? left : right;
            uint8_t bgra[4] = { c[2], c[1], c[0], c[3] };
            [data appendBytes:bgra length:alpha ? 4 : 3];
        }
    }
    return data;
}

static const uint8_t UDTestRed[4] = { 255, 0, 0, 255 }, UDTestBlue[4] = { 0, 0, 255, 255 };
static const uint8_t UDTestClearRed[4] = { 255, 0, 0, 0 };

// Jedi Academy's: in shaders/, its stage glowing.
static NSString *const UDShaderEditorJKAFixture =
    @"textures/ud_test/forcefield\n"
     "{\n"
     "\tsurfaceparm forcefield\n"
     "\t{\n"
     "\t\tmap textures/ud_test/wall\n"
     "\t\tglow\n"
     "\t}\n"
     "}\n";

@interface UDShaderEditorTests : UDQuarryTestCase
@property (nonatomic, copy) NSString *basePath;
@end

@implementation UDShaderEditorTests

/// A game's install of @a files (path → text, or bytes), under the case's
/// scratch directory, opened as a project.
- (UQTestWindow *)openGame:(NSString *)game files:(NSDictionary<NSString *, id> *)files {
    self.basePath = [self.scratchDirectory stringByAppendingPathComponent:[@"install-" stringByAppendingString:game]];
    for (NSString *path in files) {
        NSString *full = [self.basePath stringByAppendingPathComponent:path];
        [[NSFileManager defaultManager] createDirectoryAtPath:full.stringByDeletingLastPathComponent
                                  withIntermediateDirectories:YES attributes:nil error:NULL];
        id contents = files[path];
        NSData *data = [contents isKindOfClass:[NSData class]] ? contents : [contents dataUsingEncoding:NSUTF8StringEncoding];
        XCTAssertTrue([data writeToFile:full atomically:YES]);
    }
    return [self openWorkspaceWithSettings:@{
        @"game": game, @"fs_basepath": self.basePath, @"fs_savepath": self.basePath, @"fs_homepath": self.basePath,
        @"fs_cdpath": @"", @"fs_game": @"", @"fs_caseSensitiveOS": @YES}];
}

- (UQTestWindow *)openQuake3 {
    return [self openGame:@"quake3" files:@{@"baseq3/scripts/ud_test.shader": UDShaderEditorFixture,
                                            @"baseq3/textures/ud_test/wall.tga": UDTestTGA(8, 8, NO, UDTestRed, UDTestBlue),
                                            @"baseq3/textures/ud_test/grate.tga": UDTestTGA(8, 8, YES, UDTestClearRed, UDTestBlue)}];
}

- (UDShaderEditorViewController *)openShader:(NSString *)name in:(UQTestWindow *)controller {
    UDBaseEditorViewController *editor = [self openOutlinePath:[@"shader/" stringByAppendingString:name] inController:controller];
    XCTAssertTrue([editor isKindOfClass:[UDShaderEditorViewController class]], @"a shader opens in its editor, not %@", editor);
    return [editor isKindOfClass:[UDShaderEditorViewController class]] ? (UDShaderEditorViewController *)editor : nil;
}

/// The surfaceparm list's rows: name → checked.
- (NSDictionary<NSString *, NSNumber *> *)surfaceParmsOf:(UDShaderEditorViewController *)editor {
    NSMutableDictionary *parms = [NSMutableDictionary dictionary];
    NSTableView *table = editor.surfaceParmsTable;
    NSTableColumn *name = [table tableColumnWithIdentifier:@"name"], *on = [table tableColumnWithIdentifier:@"on"];
    for (NSInteger row = 0; row < [editor numberOfRowsInTableView:table]; row++) {
        parms[[editor tableView:table objectValueForTableColumn:name row:row]] = @([[editor tableView:table objectValueForTableColumn:on row:row] boolValue]);
    }
    return parms;
}

/// The surfaceparm list's @a name checked or not, as a click in its box.
- (void)setSurfaceParm:(NSString *)parm on:(BOOL)on in:(UDShaderEditorViewController *)editor {
    NSTableView *table = editor.surfaceParmsTable;
    NSTableColumn *nameColumn = [table tableColumnWithIdentifier:@"name"];
    for (NSInteger row = 0; row < [editor numberOfRowsInTableView:table]; row++) {
        if (![[editor tableView:table objectValueForTableColumn:nameColumn row:row] isEqual:parm]) continue;
        [editor tableView:table setObjectValue:@(on) forTableColumn:[table tableColumnWithIdentifier:@"on"] row:row];
        return;
    }
    XCTFail(@"%@ is in the list", parm);
}

- (NSString *)stageTitleOf:(UDShaderEditorViewController *)editor row:(NSInteger)row {
    return [editor tableView:editor.stagesTable objectValueForTableColumn:[editor.stagesTable tableColumnWithIdentifier:@"stage"] row:row];
}

- (void)testAShaderOpensWithItsKeywordsStagesAndSurfaceParms {
    UQTestWindow *controller = [self openQuake3];
    UDShaderEditorViewController *editor = [self openShader:@"textures/ud_test/wall" in:controller];
    if (editor == nil) return;

    // the shader's keywords in a pane of their own; no stage chosen
    XCTAssertEqualObjects([editor.inspectorPanes valueForKey:@"title"], (@[@"Shader", @"Stage"]));
    XCTAssertEqualObjects(editor.inspectorTabs.selectedTabViewItem.identifier, @"none", @"No Stage Selected");
    XCTAssertEqualObjects(((NSTextField *)[self viewBoundTo:@"qerEditorImage" inView:editor.documentInspectorView]).stringValue,
                          @"textures/ud_test/wall.tga");
    // its surfaceparms: Quake 3's, the one it has checked
    NSDictionary<NSString *, NSNumber *> *parms = [self surfaceParmsOf:editor];
    XCTAssertEqual(parms.count, [UDShaderParser surfaceParmNamesForGame:UDGameTypeQuake3].count);
    XCTAssertEqualObjects(parms[@"nomarks"], @YES);
    XCTAssertEqualObjects(parms[@"nodraw"], @NO);
    // another game's keywords are not there
    XCTAssertTrue(editor.rtcwShaderGroup.isHidden, @"RTCW's keywords are not a Quake 3 shader's");
    XCTAssertTrue(editor.jkaShaderGroup.isHidden);
    XCTAssertTrue([self viewBoundTo:@"sunShader" inView:editor.documentInspectorView].isHiddenOrHasHiddenAncestor);
    XCTAssertTrue([self viewBoundTo:@"material" inView:editor.documentInspectorView].isHiddenOrHasHiddenAncestor);
    NSView *sun = [self viewBoundTo:@"q3mapSun" inView:editor.documentInspectorView];
    XCTAssertFalse(sun.isHiddenOrHasHiddenAncestor);
    NSView *column = editor.shaderScroll.documentView;
    CGFloat shown = 0;
    for (NSView *view in column.subviews) if (!view.isHidden) shown += NSHeight(view.frame);
    XCTAssertEqual(NSHeight(column.frame), shown, @"the column as tall as what it shows: the hidden groups take no room");

    // the stages, by what they draw
    XCTAssertEqual(editor.stagesTable.numberOfRows, 2);
    XCTAssertEqualObjects([self stageTitleOf:editor row:0], @"textures/ud_test/wall.tga");
    XCTAssertEqualObjects([self stageTitleOf:editor row:1], @"$lightmap");
    XCTAssertEqual(editor.diagnosticStore.allDiagnostics.count, 0U, @"%@", [editor.diagnosticStore.allDiagnostics valueForKey:@"message"]);

    // a stage chosen in the centre: its keywords
    [editor.stagesController setSelectionIndex:1];
    XCTAssertEqualObjects(editor.inspectorTabs.selectedTabViewItem.identifier, @"stage");
    XCTAssertEqualObjects(((NSTextField *)[self viewBoundTo:@"map" inView:editor.inspectorView]).stringValue, @"$lightmap");
    XCTAssertEqualObjects(((NSPopUpButton *)[self viewBoundTo:@"blendMode" inView:editor.inspectorView]).titleOfSelectedItem, @"filter");
    XCTAssertEqualObjects(((NSPopUpButton *)[self viewBoundTo:@"blendSource" inView:editor.inspectorView]).titleOfSelectedItem, @"GL_DST_COLOR");
    XCTAssertEqualObjects(editor.previewLabel.stringValue, @"The surface's lightmap.");
    [editor.stagesController setSelectionIndex:0];
    XCTAssertEqualObjects(((NSPopUpButton *)[self viewBoundTo:@"blendMode" inView:editor.inspectorView]).titleOfSelectedItem, @"none");
    XCTAssertEqualObjects(((NSComboBox *)[self viewBoundTo:@"rgbGen" inView:editor.inspectorView]).stringValue, @"identity");
    XCTAssertEqualObjects(editor.previewLabel.stringValue, @"textures/ud_test/wall.tga (8 × 8)");
    XCTAssertNotNil(editor.stageImageView.image, @"the picture the game loads");
}

- (void)testAnImageTheGameDoesNotFindIsAnIssue {
    UQTestWindow *controller = [self openQuake3];
    UDShaderEditorViewController *editor = [self openShader:@"textures/ud_test/lost" in:controller];
    if (editor == nil) return;
    NSArray<NSString *> *messages = [editor.diagnosticStore.allDiagnostics valueForKey:@"message"];
    XCTAssertTrue([[messages componentsJoinedByString:@"\n"] containsString:@"could not find 'textures/ud_test/missing.tga'"], @"%@", messages);
    [editor.stagesController setSelectionIndex:0];
    XCTAssertTrue([editor.previewLabel.stringValue containsString:@"default"], @"%@", editor.previewLabel.stringValue);
}

/// The item called @a title of @a popUp chosen, as a click on it does.
- (void)choose:(NSString *)title inPopUp:(NSPopUpButton *)popUp {
    NSInteger index = [popUp indexOfItemWithTitle:title];
    XCTAssertNotEqual(index, -1, @"%@ is offered", title);
    if (index != -1) [popUp.menu performActionForItemAtIndex:index];
}

- (void)testEditingAShaderChangesOnlyWhatIsEdited {
    UQTestWindow *controller = [self openQuake3];
    UDShaderEditorViewController *editor = [self openShader:@"textures/ud_test/wall" in:controller];
    if (editor == nil) return;

    [self setSurfaceParm:@"nomarks" on:NO in:editor];
    [self setSurfaceParm:@"nodraw" on:YES in:editor];
    [self finishEvent];
    XCTAssertEqualObjects([self surfaceParmsOf:editor][@"nodraw"], @YES);
    [self typeText:@"0.5" intoField:[self viewBoundTo:@"qerTrans" inView:editor.documentInspectorView]];
    [editor.stagesController setSelectionIndex:0];
    [self choose:@"add" inPopUp:[self viewBoundTo:@"blendMode" inView:editor.inspectorView]];
    [self finishEvent];
    XCTAssertEqualObjects([self stageTitleOf:editor row:0], @"textures/ud_test/wall.tga");
    // a lightmap stage added, last, and chosen; the old one taken off
    NSMenuItem *lightmap = [[NSMenuItem alloc] initWithTitle:@"Lightmap" action:NULL keyEquivalent:@""];
    lightmap.tag = 2;
    [editor addStage:lightmap];
    [self finishEvent];
    XCTAssertEqual(editor.stagesTable.numberOfRows, 3);
    XCTAssertEqual(editor.stagesController.selectionIndex, 2U);
    [editor.stagesController setSelectionIndex:1];
    NSSegmentedControl *plusMinus = [self segmentedControlWithAction:@selector(addOrRemoveStage:) inView:editor.view];
    [plusMinus setSelectedSegment:1];
    [editor addOrRemoveStage:plusMinus];
    [self finishEvent];
    XCTAssertEqual(editor.stagesTable.numberOfRows, 2);

    [NSApp sendAction:@selector(saveDocument:) to:controller from:nil];
    [self spinUntil:^BOOL{ return NO; } timeout:0.1];
    NSString *saved = [NSString stringWithContentsOfFile:[self.basePath stringByAppendingPathComponent:@"baseq3/scripts/ud_test.shader"]
                                                encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertEqualObjects(saved,
        @"// the tests' shaders\n"
         "textures/ud_test/wall\n"
         "{\n"
         "\tqer_editorimage textures/ud_test/wall.tga\n"
         "\tsurfaceparm\tnodraw\n"
         "\tqer_trans\t0.5\n"
         "\t{\n"
         "\t\tmap textures/ud_test/wall.tga\n"
         "\t\trgbGen identity\n"
         "\t\tblendFunc\tadd\n"
         "\t}\n"
         "\t{\n"
         "\t\tmap\t$lightmap\n"
         "\t\trgbGen\tidentity\n"
         "\t}\n"
         "}\n"
         "\n"
         "textures/ud_test/lost\n"
         "{\n"
         "\t{\n"
         "\t\tmap textures/ud_test/missing.tga\n"
         "\t}\n"
         "}\n"
         "\n"
         "textures/ud_test/scroll\n"
         "{\n"
         "\t{\n"
         "\t\tmap textures/ud_test/wall\n"
         "\t\ttcMod scroll 0.5 0\n"
         "\t}\n"
         "}\n"
         "\n"
         "textures/ud_test/grate\n"
         "{\n"
         "\t{\n"
         "\t\tmap $whiteimage\n"
         "\t\trgbGen const ( 0 1 0 )\n"
         "\t}\n"
         "\t{\n"
         "\t\tmap textures/ud_test/grate.tga\n"
         "\t\talphaFunc GE128\n"
         "\t\tdepthWrite\n"
         "\t}\n"
         "}\n");
}

/// The inspector's columns as the XIB lays them out: tiled columns, each
/// game's keywords a group shown for its dialect, connected.
- (void)testTheInspectorsGroupsLoadAndAreConnected {
    UDShaderEditorViewController *editor = [[UDShaderEditorViewController alloc] init];
    XCTAssertNotNil(editor.view);
    for (NSScrollView *scroll in @[editor.shaderScroll, editor.stageScroll]) {
        XCTAssertTrue([scroll.documentView isKindOfClass:[UDInspectorColumnView class]], @"%@", scroll.documentView);
    }
    NSDictionary<NSString *, NSView *> *groups = @{ @"rtcw": editor.rtcwShaderGroup, @"jka": editor.jkaShaderGroup };
    NSDictionary<NSString *, NSView *> *stageGroups = @{ @"rtcw": editor.rtcwStageGroup, @"jka": editor.jkaStageGroup };
    for (NSDictionary<NSString *, NSView *> *each in @[groups, stageGroups]) {
        for (NSString *dialect in each) {
            UDInspectorGroupView *group = (UDInspectorGroupView *)each[dialect];
            XCTAssertTrue([group isKindOfClass:[UDInspectorGroupView class]], @"%@", group);
            XCTAssertTrue([group isShownFor:dialect]);
            XCTAssertFalse([group isShownFor:@"quake3"]);
            XCTAssertTrue([group.superview isKindOfClass:[UDInspectorColumnView class]]);
            XCTAssertGreaterThan([(NSView *)group.subviews.firstObject subviews].count, 0u, @"its keywords' rows");
        }
    }
}

- (void)testAJediAcademyShaderHasItsGamesKeywords {
    UQTestWindow *controller = [self openGame:@"jka" files:@{@"base/shaders/ud_test.shader": UDShaderEditorJKAFixture,
                                                             @"base/textures/ud_test/wall.jpg": @"(an image)"}];
    UDShaderEditorViewController *editor = [self openShader:@"textures/ud_test/forcefield" in:controller];
    if (editor == nil) return;
    XCTAssertTrue(editor.rtcwShaderGroup.isHidden);
    XCTAssertFalse(editor.jkaShaderGroup.isHidden, @"Jedi Academy's keywords");
    XCTAssertNotNil([self viewBoundTo:@"material" inView:editor.documentInspectorView]);
    NSDictionary<NSString *, NSNumber *> *parms = [self surfaceParmsOf:editor];
    XCTAssertEqual(parms.count, [UDShaderParser surfaceParmNamesForGame:UDGameTypeJediAcademy].count, @"its game's surfaceparms");
    XCTAssertEqualObjects(parms[@"forcefield"], @YES);
    [editor.stagesController setSelectionIndex:0];
    XCTAssertEqual(((NSButton *)[self viewBoundTo:@"glow" inView:editor.inspectorView]).state, NSOnState);
    XCTAssertTrue(editor.rtcwStageGroup.isHidden);
    XCTAssertFalse(editor.jkaStageGroup.isHidden);
    XCTAssertEqualObjects(editor.previewLabel.stringValue, @"textures/ud_test/wall");
}

/// Every bound control has its help: its keyword and what it does.
- (void)checkHelpUnder:(NSView *)view of:(NSString *)what {
    __block NSUInteger checked = 0;
    [self forEachViewUnder:view do:^BOOL(NSView *candidate) {
        for (NSString *binding in @[NSValueBinding, NSSelectedValueBinding, NSSelectedIndexBinding]) {
            NSString *keyPath = [candidate infoForBinding:binding][NSObservedKeyPathKey];
            if (![keyPath hasPrefix:@"selection."]) continue;
            checked++;
            XCTAssertTrue([candidate.toolTip containsString:@" "], @"%@: %@ has help, not %@", what, keyPath, candidate.toolTip);
        }
        return YES;
    }];
    XCTAssertGreaterThan(checked, 0U, @"%@", what);
}

- (void)testEveryShaderControlHasHelp {
    UQTestWindow *controller = [self openQuake3];
    UDShaderEditorViewController *editor = [self openShader:@"textures/ud_test/wall" in:controller];
    if (editor == nil) return;
    [self checkHelpUnder:editor.documentInspectorView of:@"shader"];
    [editor.stagesController setSelectionIndex:0];
    [self checkHelpUnder:editor.inspectorView of:@"shader stage"];
    XCTAssertTrue([editor.surfaceParmsTable.enclosingScrollView.toolTip hasPrefix:@"surfaceparm:"]);
}

#pragma mark - The text

/// A shader's text is in the shader grammar: in the source, its keywords
/// highlighted unlike its arguments; as the project's document, its mode.
- (void)testAShadersTextIsInTheShaderGrammar {
    UQTestWindow *controller = [self openQuake3];
    UDShaderEditorViewController *editor = [self openShader:@"textures/ud_test/wall" in:controller];
    if (editor == nil) return;
    XCTAssertEqualObjects([controller.quarry languageModeOfURL:[UQProject URLOfDeclType:@"shader" name:@"textures/ud_test/wall"]], @"idshader");
    XCTAssertEqualObjects([controller.quarry languageModeOfURL:[UQProject URLOfDeclType:@"material" name:@"textures/ud_test/wall"]], @"iddecl",
                          @"a type of another grammar's");

    // the mode as UDCode registers it from the bundle's LanguageInfo.plist
    NSBundle *bundle = [NSBundle bundleForClass:[UQExtension class]];
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[bundle pathForResource:@"LanguageInfo" ofType:@"plist"]];
    NSDictionary *shader = nil;
    for (NSDictionary *mode in info[@"languageModes"]) {
        if ([mode[@"identifier"] isEqualToString:@"idshader"]) shader = mode;
    }
    XCTAssertEqualObjects(shader[@"fileExtensions"], @[ @"shader" ]);
    NSString *queryFile = shader[@"highlightsQueryFile"];
    NSString *query = [NSString stringWithContentsOfFile:[bundle pathForResource:queryFile.stringByDeletingPathExtension ofType:queryFile.pathExtension]
                                                encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertGreaterThan(query.length, 0U, @"%@ in the bundle", queryFile);
    UQExtension *extension = [[UQExtension alloc] init];
    LanguageFunc grammar = (LanguageFunc)[extension languageFuncForIdentifier:@"idshader"];
    XCTAssertTrue(grammar != NULL);
    [[UDLanguageModeRegistry sharedRegistry] registerMode:[[UDLanguageMode alloc] initWithIdentifier:@"idshader" displayName:shader[@"displayName"]
        fileExtensions:shader[@"fileExtensions"] languageFunc:grammar highlightsQuery:query indentsQuery:nil lspLanguageID:nil
        languageServerCommand:nil defaultNewDocumentText:@"" languageConfiguration:[UDLanguageConfiguration emptyConfiguration]
        keyHandler:nil extension:nil]];

    editor.showsSource = YES;
    [self finishEvent];
    NSTextView *text = editor.sourceTextView;
    NSString *string = text.string;
    NSRange keyword = [string rangeOfString:@"surfaceparm"];
    XCTAssertNotEqual(keyword.location, (NSUInteger)NSNotFound, @"%@", string);
    if (keyword.location == NSNotFound) return;
    NSRange argument = [string rangeOfString:@"nomarks" options:0 range:NSMakeRange(NSMaxRange(keyword), string.length - NSMaxRange(keyword))];
    // highlighted from the main queue, once parsed
    NSColor *keywordColor, *argumentColor;
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5];
    do {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        keywordColor = [text.textStorage attribute:NSForegroundColorAttributeName atIndex:keyword.location effectiveRange:NULL];
        argumentColor = [text.textStorage attribute:NSForegroundColorAttributeName atIndex:argument.location effectiveRange:NULL];
    } while ([keywordColor isEqual:argumentColor] && [deadline timeIntervalSinceNow] > 0);
    XCTAssertNotNil(keywordColor);
    XCTAssertFalse([keywordColor isEqual:argumentColor], @"a keyword stands out from its argument: %@ %@", keywordColor, argumentColor);
}

#pragma mark - The preview

/// The pixel at @a x @a y of @a picture, RGB.
- (NSArray<NSNumber *> *)pixelOf:(NSBitmapImageRep *)picture x:(NSInteger)x y:(NSInteger)y {
    const uint8_t *p = picture.bitmapData + y * picture.bytesPerRow + x * (picture.bitsPerPixel / 8);
    return @[@(p[0]), @(p[1]), @(p[2])];
}

- (void)assertPixelOf:(NSBitmapImageRep *)picture x:(NSInteger)x y:(NSInteger)y is:(NSArray<NSNumber *> *)rgb what:(NSString *)what {
    NSArray<NSNumber *> *pixel = [self pixelOf:picture x:x y:y];
    for (int k = 0; k < 3; k++) {
        XCTAssertEqualWithAccuracy(pixel[k].intValue, rgb[k].intValue, 6, @"%@: %@ at %ld %ld", what, pixel, (long)x, (long)y);
    }
}

/// The preview paused at @a msec, drawn by the software renderer.
- (NSBitmapImageRep *)previewOf:(UDShaderEditorViewController *)editor at:(int)msec {
    [editor.preview seekTo:msec];
    return [editor.preview softwarePicture];
}

- (void)testThePreviewDrawsTheShadersStagesOnASquare {
    UQTestWindow *controller = [self openQuake3];
    UDShaderEditorViewController *editor = [self openShader:@"textures/ud_test/wall" in:controller];
    if (editor == nil) return;
    XCTAssertNotNil(editor.preview);
    XCTAssertNotNil(editor.transport.playable, @"its time controls");
    NSBitmapImageRep *picture = [self previewOf:editor at:0];
    XCTAssertEqual(picture.pixelsWide, editor.preview.renderer.size);
    // the square fills the middle: the image's red half on its left, its
    // blue one on its right (the lightmap, *white without a map, filters
    // nothing out); black around it
    NSInteger size = picture.pixelsWide;
    [self assertPixelOf:picture x:size * 3 / 10 y:size / 2 is:@[@255, @0, @0] what:@"the left half"];
    [self assertPixelOf:picture x:size * 7 / 10 y:size / 2 is:@[@0, @0, @255] what:@"the right half"];
    [self assertPixelOf:picture x:2 y:2 is:@[@0, @0, @0] what:@"around the square"];
    XCTAssertEqualObjects(editor.preview.notes, @"");
    XCTAssertEqualObjects(editor.previewNotesLabel.stringValue, @"");
}

- (void)testThePreviewPlaysTheShadersTime {
    UQTestWindow *controller = [self openQuake3];
    UDShaderEditorViewController *editor = [self openShader:@"textures/ud_test/scroll" in:controller];
    if (editor == nil) return;
    // "textures/ud_test/wall": the .tga R_LoadImage finds for a name without one
    NSInteger size = editor.preview.renderer.size;
    NSBitmapImageRep *start = [self previewOf:editor at:0];
    [self assertPixelOf:start x:size * 3 / 10 y:size / 2 is:@[@255, @0, @0] what:@"at the start"];
    // tcMod scroll 0.5 0: a second on, the image half a turn along
    NSBitmapImageRep *later = [self previewOf:editor at:1000];
    [self assertPixelOf:later x:size * 3 / 10 y:size / 2 is:@[@0, @0, @255] what:@"a second on"];
    [self assertPixelOf:later x:size * 7 / 10 y:size / 2 is:@[@255, @0, @0] what:@"a second on"];
    XCTAssertFalse(editor.preview.playing, @"paused where it was sought");
    XCTAssertEqual(editor.preview.time, 1000);
}

- (void)testThePreviewTestsAlphaAsTheStageSays {
    UQTestWindow *controller = [self openQuake3];
    UDShaderEditorViewController *editor = [self openShader:@"textures/ud_test/grate" in:controller];
    if (editor == nil) return;
    NSInteger size = editor.preview.renderer.size;
    NSBitmapImageRep *picture = [self previewOf:editor at:0];
    // alphaFunc GE128: the grate's clear half is not drawn over the green
    [self assertPixelOf:picture x:size * 3 / 10 y:size / 2 is:@[@0, @255, @0] what:@"under the clear half"];
    [self assertPixelOf:picture x:size * 7 / 10 y:size / 2 is:@[@0, @0, @255] what:@"the opaque half"];
}

- (void)testAShaderTheGameGivesUpOnPreviewsAsItsDefault {
    UQTestWindow *controller = [self openQuake3];
    UDShaderEditorViewController *editor = [self openShader:@"textures/ud_test/lost" in:controller];
    if (editor == nil) return;
    NSInteger size = editor.preview.renderer.size;
    NSBitmapImageRep *picture = [self previewOf:editor at:0];
    // tr.defaultShader: *default, a dark box with white edges
    [self assertPixelOf:picture x:size / 2 y:size / 2 is:@[@32, @32, @32] what:@"the default image's middle"];
    XCTAssertTrue([editor.previewNotesLabel.stringValue containsString:@"default"], @"%@", editor.previewNotesLabel.stringValue);
}

- (void)testAnEditIsPreviewed {
    UQTestWindow *controller = [self openQuake3];
    UDShaderEditorViewController *editor = [self openShader:@"textures/ud_test/wall" in:controller];
    if (editor == nil) return;
    NSInteger size = editor.preview.renderer.size;
    // the first stage's colors halved: rgbGen const ( 0.5 0.5 0.5 )
    [editor.stagesController setSelectionIndex:0];
    [editor showSelectionInspector:nil];
    [self finishEvent];
    [self typeText:@"const ( 0.5 0.5 0.5 )" intoField:[self viewBoundTo:@"rgbGen" inView:editor.inspectorView]];
    [self finishEvent];
    NSBitmapImageRep *picture = [self previewOf:editor at:0];
    [self assertPixelOf:picture x:size * 3 / 10 y:size / 2 is:@[@127, @0, @0] what:@"the red half, halved"];
}

- (void)testGLDrawsWhatTheSoftwareRendererDrawsOfAShader {
    UQTestWindow *controller = [self openQuake3];
    UDShaderEditorViewController *editor = [self openShader:@"textures/ud_test/grate" in:controller];
    if (editor == nil) return;
    UDGuiGLView *gl = editor.preview.glView;
    if (gl == nil) {
        NSLog(@"UDShaderEditorTests: no GL here; the preview draws in software");
        return;
    }
#ifdef __APPLE__
    gl.wantsBestResolutionOpenGLSurface = NO;
#endif
    [editor.preview seekTo:0];
    NSBitmapImageRep *drawn = [gl readPicture];
    NSBitmapImageRep *expected = [editor.preview softwarePicture];
    XCTAssertNotNil(drawn);
    NSInteger size = expected.pixelsWide, off = 0, samples = 0;
    for (NSInteger y = 8; y < size; y += 16) {
        for (NSInteger x = 8; x < size; x += 16) {
            NSArray<NSNumber *> *a = [self pixelOf:drawn x:x * drawn.pixelsWide / size y:y * drawn.pixelsHigh / size];
            NSArray<NSNumber *> *b = [self pixelOf:expected x:x y:y];
            for (int k = 0; k < 3; k++) {
                if (abs(a[k].intValue - b[k].intValue) > 8) off++;
                samples++;
            }
        }
    }
    XCTAssertLessThan(off, samples / 50, @"GL (%@) should draw what software draws: %ld of %ld off", gl.glDescription, (long)off, (long)samples);
}

@end
