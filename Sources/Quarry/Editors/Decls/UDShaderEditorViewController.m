/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDShaderEditorViewController.m — an idTech 3 shader's editor.
 */

#import "UDShaderEditorViewController.h"
#import "idFileSystem.h"
#import "UDDeclManagedObjects.h"
#import "UDDeclTextChecker.h"
#import "UDEngineSettings.h"
#import "UDGameWorkspace.h"
#import "UDShaderParser.h"
#import "UDShaderPreview.h"
#import "UDShaderRenderer.h"
#import "UDImageProgram.h"
#import "UDIdTech3Images.h"
#import "UDTransportController.h"
#import <objc/runtime.h>

static UDDiagnosticSource const UDShaderParseSource = @"parse";
/// A stage dragged in the list: its row.
static NSPasteboardType const UDShaderStageRowType = @"org.udquaketools.shader-stage-row";

@interface UDShaderEditorViewController ()
@property (nonatomic, strong, readwrite, nullable) UDShaderParser *parser;
@property (nonatomic, strong, readwrite, nullable) UDShaderPreview *preview;
@property (nonatomic, strong, readwrite, nullable) UDTransportController *transport;
@property (nonatomic) BOOL observingSelection;
@property (nonatomic, copy) NSArray<UDEditorPane *> *panes;
/// The surfaceparms the surfaceparm list shows: the shader's game's.
@property (nonatomic, copy) NSArray<NSString *> *surfaceParmNames;
@end

@implementation UDShaderEditorViewController

- (instancetype)init {
    return [super initWithNibName:@"UDShaderEditorView" bundle:[NSBundle bundleForClass:[UDShaderEditorViewController class]]];
}

- (UDDeclShader *)shader {
    return (UDDeclShader *)self.declObject;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.stagesController addObserver:self forKeyPath:@"selectionIndexes" options:0 context:NULL];
    self.observingSelection = YES;
    [self.stagesTable registerForDraggedTypes:@[UDShaderStageRowType]];
    [self showInspector];
}

- (NSArray<UDEditorPane *> *)inspectorPanes {
    if (self.panes == nil && self.inspectorView != nil && self.documentInspectorView != nil) {
        self.panes = @[[UDEditorPane paneWithTitle:@"Shader" letters:@"Sh" red:0.62 green:0.42 blue:0.68 view:self.documentInspectorView],
                       [UDEditorPane paneWithTitle:@"Stage" letters:@"S" red:0.40 green:0.52 blue:0.72 view:self.inspectorView]];
    }
    return self.panes ?: @[];
}

/// The Stage pane: the selected stage's keywords, or "No Stage Selected".
- (void)showInspector {
    [self.inspectorTabs selectTabViewItemWithIdentifier:[self selectedStage] != NSNotFound ? @"stage" : @"none"];
}

- (IBAction)showSelectionInspector:(id)sender {
    if ([self selectedStage] != NSNotFound) [self showInspectorPaneTitled:@"Stage"];
}

- (void)dealloc {
    if (_observingSelection) [_stagesController removeObserver:self forKeyPath:@"selectionIndexes"];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (object == self.stagesController) {
        [self showInspector];
        [self showStageImage];
    }
}

- (void)declDidLoad {
    // the shader's keywords first, no stage chosen
    [self.stagesController setSelectionIndexes:[NSIndexSet indexSet]];
    UDGameType game = [self.shader ud_game];
    self.surfaceParmNames = [self.shader ud_surfaceParmNames];
    [self.surfaceParmsTable reloadData];
    [self removeGroups:@[game == UDGameTypeRTCW ? [NSNull null] : self.rtcwShaderGroup ?: [NSNull null],
                         game == UDGameTypeJediAcademy ? [NSNull null] : self.jkaShaderGroup ?: [NSNull null]]];
    [self removeGroups:@[game == UDGameTypeRTCW ? [NSNull null] : self.rtcwStageGroup ?: [NSNull null],
                         game == UDGameTypeJediAcademy ? [NSNull null] : self.jkaStageGroup ?: [NSNull null]]];
    // each column from its top
    for (NSScrollView *scroll in @[self.shaderScroll ?: [NSNull null], self.stageScroll ?: [NSNull null]]) {
        if (![scroll isKindOfClass:[NSScrollView class]]) continue;
        NSView *document = scroll.documentView;
        [document scrollPoint:NSMakePoint(0, NSMaxY(document.bounds))];
    }
    // the shader playing, its time controls under it
    if (self.shaderPreviewView != nil && self.preview == nil) {
        self.preview = [[UDShaderPreview alloc] initWithImageView:self.shaderPreviewView workspace:self.workspace game:game];
        self.transport = [[UDTransportController alloc] init];
        self.transport.playable = self.preview;
        self.preview.transport = self.transport;
        [self.transport installInView:self.transportView];
    }
    [self reparse];
}

/// Another game's keywords out of their column: each group's rows (the
/// views its frame holds) taken out, what is above it moved down into its
/// place, the column that much shorter.
- (void)removeGroups:(NSArray *)groups {
    for (NSView *group in groups) {
        if (![group isKindOfClass:[NSView class]] || group.superview == nil) continue;
        NSView *column = group.superview;
        NSRect frame = group.frame;
        for (NSView *view in [column.subviews copy]) {
            if (view == group || NSContainsRect(frame, view.frame)) [view removeFromSuperview];
        }
        BOOL autoresizes = column.autoresizesSubviews;
        column.autoresizesSubviews = NO;
        for (NSView *view in column.subviews) {
            if (NSMinY(view.frame) >= NSMaxY(frame)) [view setFrameOrigin:NSMakePoint(NSMinX(view.frame), NSMinY(view.frame) - NSHeight(frame))];
        }
        [column setFrameSize:NSMakeSize(NSWidth(column.frame), NSHeight(column.frame) - NSHeight(frame))];
        column.autoresizesSubviews = autoresizes;
    }
}

- (void)editingContextDidChange {
    [self reparse];
    [self.stagesTable reloadData];
    [self.surfaceParmsTable reloadData];
    [self showStageImage];
}

#pragma mark - The stages

- (NSUInteger)selectedStage {
    NSUInteger selected = self.stagesController.selectionIndex;
    return selected != NSNotFound && selected < self.shader.stages.count ? selected : NSNotFound;
}

/// A stage of @a lines (its keywords, a line each), last, selected.
- (void)addStageOfLines:(NSArray<NSString *> *)lines {
    NSUInteger count = self.shader.stages.count;
    NSMutableString *text = [NSMutableString stringWithString:@"{\n"];
    for (NSString *line in lines) [text appendFormat:@"\t\t%@\n", line];
    [text appendString:@"\t}"];
    [self.shader ud_insertStageText:text atIndex:count];
    if (self.shader.stages.count == count + 1) [self.stagesController setSelectionIndex:count];
}

- (IBAction)addOrRemoveStage:(id)sender {
    NSInteger segment = [sender respondsToSelector:@selector(selectedSegment)] ? [sender selectedSegment] : 0;
    NSUInteger selected = [self selectedStage];
    if (segment == 0) {
        // the built-in white image (R_CreateBuiltinImages' *white): a stage
        // that draws, its image to be chosen
        [self addStageOfLines:@[@"map\t*white"]];
    } else if (selected != NSNotFound) {
        [self moveSelectionOffRow:selected inController:self.stagesController];
        [self.shader ud_removeStageAtIndex:selected];
        [self selectRowAfterRemovingRow:selected inController:self.stagesController];
    } else {
        NSBeep();
    }
}

- (IBAction)addStage:(id)sender {
    NSInteger tag = [sender respondsToSelector:@selector(selectedItem)] ? [[sender selectedItem] tag]
                  : [sender respondsToSelector:@selector(tag)] ? [sender tag] : 0;
    // the stages the games' own shaders are made of
    NSArray<NSString *> *lines = tag == 1 ? @[@"map\t*white"]
                               : tag == 2 ? @[@"map\t$lightmap", @"rgbGen\tidentity"]
                               : tag == 3 ? @[@"map\t$lightmap", @"blendFunc\tfilter", @"rgbGen\tidentity"]
                               : tag == 4 ? @[@"map\t*white", @"tcGen\tenvironment", @"blendFunc\tadd"] : nil;
    if (lines == nil) {
        NSBeep();
        return;
    }
    [self addStageOfLines:lines];
}

- (IBAction)moveStage:(id)sender {
    NSInteger segment = [sender respondsToSelector:@selector(selectedSegment)] ? [sender selectedSegment] : 0;
    NSUInteger selected = [self selectedStage];
    NSUInteger to = segment == 0 ? selected - 1 : selected + 1;
    if (selected == NSNotFound || (segment == 0 && selected == 0) || to >= self.shader.stages.count) {
        NSBeep();
        return;
    }
    [self.shader ud_exchangeStageAtIndex:selected withStageAtIndex:to];
    [self.stagesController setSelectionIndex:to];
}

- (IBAction)copy:(id)sender {
    NSUInteger selected = [self selectedStage];
    if (selected == NSNotFound) {
        NSBeep();
        return;
    }
    NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
    // declareTypes:owner: (GNUstep has no -clearContents)
    [pasteboard declareTypes:@[NSPasteboardTypeString] owner:nil];
    [pasteboard setString:self.shader.stages[selected].text forType:NSPasteboardTypeString];
}

- (IBAction)paste:(id)sender {
    NSString *text = [[[NSPasteboard generalPasteboard] stringForType:NSPasteboardTypeString]
                      stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (text.length == 0) {
        NSBeep();
        return;
    }
    NSUInteger selected = [self selectedStage];
    NSUInteger at = selected != NSNotFound ? selected + 1 : self.shader.stages.count;
    NSUInteger before = self.shader.stages.count;
    [self.shader ud_insertStageText:text atIndex:at];
    if (self.shader.stages.count == before + 1) {
        [self.stagesController setSelectionIndex:at];
    }
}

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem {
    if (sel_isEqual(menuItem.action, @selector(copy:))) {
        return [self selectedStage] != NSNotFound;
    }
    if (sel_isEqual(menuItem.action, @selector(paste:))) {
        return [[NSPasteboard generalPasteboard] stringForType:NSPasteboardTypeString] != nil;
    }
    return YES;
}

#pragma mark - The tables: the stages' names, the surfaceparms

/// A stage, by what it draws: its image (its first, of an animation), its
/// cinematic; "stage <row>" for neither.
+ (NSString *)titleOfStage:(UDShaderStage *)stage row:(NSInteger)row {
    for (NSString *key in @[@"map", @"clampMap", @"videoMap", @"map32", @"map16", @"mapComp", @"mapNoComp"]) {
        NSString *value = [stage valueForKey:key];
        if (value.length > 0) return value;
    }
    for (NSString *key in @[@"animMap", @"clampAnimMap", @"oneshotAnimMap", @"animMapComp", @"animMapNoComp"]) {
        NSArray<NSString *> *words = [[stage valueForKey:key] componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        // its frequency, then its images
        NSMutableArray<NSString *> *images = [NSMutableArray array];
        for (NSString *word in words) if (word.length > 0) [images addObject:word];
        if (images.count > 1) return [NSString stringWithFormat:@"%@ (%lu frames)", images[1], (unsigned long)images.count - 1];
    }
    return [NSString stringWithFormat:@"stage %ld", (long)row];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    if (tableView == self.surfaceParmsTable) return (NSInteger)self.surfaceParmNames.count;
    return (NSInteger)[self.stagesController.arrangedObjects count];
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    if (tableView == self.surfaceParmsTable) {
        if (row < 0 || (NSUInteger)row >= self.surfaceParmNames.count) return nil;
        NSString *name = self.surfaceParmNames[(NSUInteger)row];
        if ([tableColumn.identifier isEqualToString:@"name"]) return name;
        return [self.shader valueForKey:[UDDeclShader ud_surfaceParmKeyForName:name]];
    }
    if (![tableColumn.identifier isEqualToString:@"stage"]) return nil;
    NSArray<UDShaderStage *> *stages = self.stagesController.arrangedObjects;
    if (row < 0 || (NSUInteger)row >= stages.count) return nil;
    return [[self class] titleOfStage:stages[(NSUInteger)row] row:row];
}

/// A surfaceparm checked or not: the shader's surfaceparm line put in or
/// taken out.
- (void)tableView:(NSTableView *)tableView setObjectValue:(id)object forTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    if (tableView != self.surfaceParmsTable || ![tableColumn.identifier isEqualToString:@"on"]) return;
    if (row < 0 || (NSUInteger)row >= self.surfaceParmNames.count) return;
    NSString *key = [UDDeclShader ud_surfaceParmKeyForName:self.surfaceParmNames[(NSUInteger)row]];
    [self.shader setValue:@([object boolValue]) forKey:key];
}

#pragma mark - Dragging a stage to another place

- (BOOL)tableView:(NSTableView *)tableView writeRowsWithIndexes:(NSIndexSet *)rows toPasteboard:(NSPasteboard *)pasteboard {
    if (tableView != self.stagesTable || rows.count != 1) return NO;
    [pasteboard declareTypes:@[UDShaderStageRowType] owner:nil];
    [pasteboard setString:[NSString stringWithFormat:@"%lu", (unsigned long)rows.firstIndex] forType:UDShaderStageRowType];
    return YES;
}

- (NSDragOperation)tableView:(NSTableView *)tableView validateDrop:(id<NSDraggingInfo>)info proposedRow:(NSInteger)row
       proposedDropOperation:(NSTableViewDropOperation)operation {
    if ([info draggingSource] != tableView || [[info draggingPasteboard] stringForType:UDShaderStageRowType] == nil) {
        return NSDragOperationNone;
    }
    [tableView setDropRow:row dropOperation:NSTableViewDropAbove];
    return NSDragOperationMove;
}

- (BOOL)tableView:(NSTableView *)tableView acceptDrop:(id<NSDraggingInfo>)info row:(NSInteger)row
    dropOperation:(NSTableViewDropOperation)operation {
    NSString *from = [[info draggingPasteboard] stringForType:UDShaderStageRowType];
    if (from == nil) return NO;
    return [self moveStageAtIndex:(NSUInteger)from.integerValue toRow:(NSUInteger)row];
}

- (BOOL)moveStageAtIndex:(NSUInteger)index toRow:(NSUInteger)row {
    NSUInteger count = self.shader.stages.count;
    if (index >= count || row > count) return NO;
    NSUInteger to = row > index ? row - 1 : row;
    if (to == index) return NO;
    for (NSUInteger at = index; at != to; at = to > at ? at + 1 : at - 1) {
        [self.shader ud_exchangeStageAtIndex:at withStageAtIndex:to > at ? at + 1 : at - 1];
    }
    [self.stagesController setSelectionIndex:to];
    return YES;
}

#pragma mark - Pickers

- (UDReferenceField *)referenceFieldForTag:(NSInteger)tag {
    switch (tag) {
        case 1: return [UDReferenceField fieldTitled:@"The stage's image" key:@"map" controller:self.stagesController kind:UDReferenceImages];
        case 2: return [UDReferenceField fieldTitled:@"A cinematic" key:@"videoMap" controller:self.stagesController kind:UDReferenceVideos];
        case 3: return [UDReferenceField fieldTitled:@"The editor's image" key:@"qerEditorImage" controller:self.objectController kind:UDReferenceImages];
        case 4: return [UDReferenceField fieldTitled:@"The stage's image" key:@"clampMap" controller:self.stagesController kind:UDReferenceImages];
    }
    return nil;
}

#pragma mark - What the game says

- (void)reparse {
    UDDeclShader *shader = self.shader;
    if (shader == nil || self.diagnosticStore == nil) return;
    NSData *data = [shader ud_currentText:NULL];
    NSString *text = data != nil ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
    if (text == nil) return;
    idFileSystem *fileSystem = self.workspace.fileSystem;
    self.parser = [[UDShaderParser alloc] initWithText:text name:shader.name ?: @"" game:[shader ud_game] fileSystem:fileSystem];

    NSMutableArray<UDDiagnosticItem *> *parsed = [NSMutableArray array];
    for (UDDeclTextProblem *problem in self.parser.problems) {
        [parsed addObject:[[UDDiagnosticItem alloc] initWithLine:problem.line column:0 message:problem.message
                                                        severity:problem.isError ? UDDiagnosticSeverityError : UDDiagnosticSeverityWarning
                                                          source:UDShaderParseSource]];
    }
    [self.diagnosticStore setDiagnostics:parsed forSource:UDShaderParseSource];
    self.preview.shader = self.parser;
    self.previewNotesLabel.stringValue = self.preview.notes ?: @"";
}

#pragma mark - The stage's image

/// The parse's stage that is the selected one in the text.
- (nullable UDShaderStageInfo *)selectedStageInfo {
    NSUInteger selected = [self selectedStage];
    if (selected == NSNotFound) return nil;
    for (UDShaderStageInfo *stage in self.parser.stages) {
        if (stage.textIndex == (NSInteger)selected) return stage;
    }
    return nil;
}

/// @a image as AppKit shows it.
static NSImage *UDShaderImageFromPixels(UDImage *image) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:image.width pixelsHigh:image.height
                                                                 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
                                                                colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:image.width * 4
                                                                  bitsPerPixel:32];
    memcpy(rep.bitmapData, image.pixels.bytes, (size_t)(image.width * image.height * 4));
    NSImage *result = [[NSImage alloc] initWithSize:NSMakeSize(image.width, image.height)];
    [result addRepresentation:rep];
    return result;
}

/// What the game makes of the selected stage's image: the lightmap, a
/// cinematic, its images (the first one's picture, as the game loads
/// it), or that it does not get there.
- (void)showStageImage {
    if (self.parser == nil) [self reparse];
    UDShaderStageInfo *stage = [self selectedStageInfo];
    NSString *label = @"";
    UDImage *pixels = nil;
    if ([self selectedStage] == NSNotFound) {
        label = @"";
    } else if (self.parser.defaulted) {
        label = @"The game gives up on the shader and draws its default one (see Issues).";
    } else if (stage == nil) {
        label = @"The game does not get to this stage.";
    } else if (stage.isLightmap) {
        label = @"The surface's lightmap.";
    } else if (stage.isVideoMap) {
        label = [NSString stringWithFormat:@"A cinematic: %@", stage.videoMapName ?: @""];
    } else if (stage.imageNames.count > 0) {
        NSString *name = stage.imageNames[0];
        pixels = self.preview != nil ? [self.preview.renderer imageNamed:name]
                                     : [UDImage ud_idTech3ImageNamed:name game:[self.shader ud_game] fileSystem:self.workspace.fileSystem problem:NULL];
        NSString *size = pixels != nil ? [NSString stringWithFormat:@" (%d × %d)", pixels.width, pixels.height] : @"";
        label = stage.imageNames.count > 1
            ? [NSString stringWithFormat:@"%lu frames, %g a second: %@%@", (unsigned long)stage.imageNames.count,
               stage.imageAnimationSpeed, [stage.imageNames componentsJoinedByString:@", "], size]
            : [name stringByAppendingString:size];
    } else {
        label = @"No image: the game draws its default image.";
    }
    self.previewLabel.stringValue = label;
    self.stageImageView.image = pixels != nil ? UDShaderImageFromPixels(pixels) : nil;
}

@end
