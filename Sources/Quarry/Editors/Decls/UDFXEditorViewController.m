#import "UDFXEditorViewController.h"
#import "UDDeclManagedObjects.h"
#import "UDGameWorkspace.h"
#import "idDeclManager.h"
#import "idFileSystem.h"
#import "UDFXTimelineView.h"
#import "UDParticlePreview.h"
#import "UDTransportController.h"

/// An action dragged in the list: its row.
static NSPasteboardType const UDFXActionRowType = @"org.udquaketools.fx-action-row";

@interface UDFXEditorViewController ()
@property (nonatomic, strong, readwrite, nullable) UDTransportController *transport;
@property (nonatomic, strong, readwrite, nullable) UDParticlePreview *preview;
@property (nonatomic, copy, nullable) NSArray<UDEditorPane *> *panes;
@property (nonatomic) BOOL observingSelection;
@end

@implementation UDFXEditorViewController

- (instancetype)init {
    return [super initWithNibName:@"UDFXEditorView" bundle:[NSBundle bundleForClass:[UDFXEditorViewController class]]];
}

- (UDDeclFX *)fx {
    return (UDDeclFX *)self.declObject;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.actionsController addObserver:self forKeyPath:@"selectionIndexes" options:0 context:NULL];
    self.observingSelection = YES;
    [self.actionsTable registerForDraggedTypes:@[UDFXActionRowType]];
    // each column from its top
    for (NSScrollView *scroll in @[self.effectScroll ?: [NSNull null], self.actionScroll ?: [NSNull null]]) {
        if (![scroll isKindOfClass:[NSScrollView class]]) continue;
        NSView *document = scroll.documentView;
        [document scrollPoint:NSMakePoint(0, NSMaxY(document.bounds))];
    }
    [self showInspector];
}

- (void)dealloc {
    if (_observingSelection) [_actionsController removeObserver:self forKeyPath:@"selectionIndexes"];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (object == self.actionsController) {
        [self showInspector];
    }
}

- (NSArray<UDEditorPane *> *)inspectorPanes {
    if (self.panes == nil && self.inspectorView != nil && self.documentInspectorView != nil) {
        self.panes = @[[UDEditorPane paneWithTitle:@"FX" letters:@"FX" red:0.62 green:0.42 blue:0.68 view:self.documentInspectorView],
                       [UDEditorPane paneWithTitle:@"Action" letters:@"A" red:0.40 green:0.52 blue:0.72 view:self.inspectorView]];
    }
    return self.panes ?: @[];
}

/// The Action pane: the selected action's keywords, or "No Action Selected".
- (void)showInspector {
    NSUInteger selected = self.actionsController.selectionIndex;
    BOOL action = selected != NSNotFound && selected < self.fx.actions.count;
    [self.inspectorTabs selectTabViewItemWithIdentifier:action ? @"action" : @"none"];
}

- (IBAction)showSelectionInspector:(id)sender {
    NSUInteger selected = self.actionsController.selectionIndex;
    if (selected != NSNotFound && selected < self.fx.actions.count) [self showInspectorPaneTitled:@"Action"];
}

- (void)declDidLoad {
    // the FX's keywords first, no action chosen
    [self.actionsController setSelectionIndexes:[NSIndexSet indexSet]];
    if (self.previewView != nil) {
        self.preview = [[UDParticlePreview alloc] initWithImageView:self.previewView workspace:self.workspace];
        self.preview.target = self;
        self.preview.action = @selector(previewDidDraw:);
        self.transport = [[UDTransportController alloc] init];
        self.transport.playable = self.preview;
        self.preview.transport = self.transport;
        [self.transport installInView:self.transportView];
        self.timelineView.target = self;
        self.timelineView.action = @selector(scrubTimeline:);
    }
}

- (void)editingContextDidChange {
    [self checkReferences];
    self.preview.fxActions = self.fx.actions;
    self.timelineView.actions = self.fx.actions;
    self.timelineView.duration = self.preview.fxDuration;
}

/// A click or a drag on the timeline: the preview paused there.
- (void)scrubTimeline:(UDFXTimelineView *)timeline {
    [self.preview seekTo:timeline.scrubTime];
}

/// The preview's frame drawn: the timeline at its time.
- (void)previewDidDraw:(UDParticlePreview *)preview {
    self.timelineView.states = preview.fxStates;
    self.timelineView.time = preview.time;
}

#pragma mark - The actions

- (IBAction)addOrRemoveAction:(id)sender {
    NSInteger segment = [sender respondsToSelector:@selector(selectedSegment)] ? [sender selectedSegment] : 0;
    NSUInteger count = self.fx.actions.count;
    NSUInteger selected = self.actionsController.selectionIndex;
    if (segment == 0) {
        NSUInteger at = [self.fx ud_addNewActionAtIndex:selected != NSNotFound && selected < count ? selected + 1 : count];
        [self.actionsController setSelectionIndex:at];
    } else if (selected != NSNotFound && selected < count) {
        [self moveSelectionOffRow:selected inController:self.actionsController];
        [self.fx ud_removeActionAtIndex:selected];
        [self selectRowAfterRemovingRow:selected inController:self.actionsController];
    } else {
        NSBeep();
    }
}

#pragma mark - Dragging an action to another place

// The rows are the array controller's (the content binding).
- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return (NSInteger)[self.actionsController.arrangedObjects count];
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    return nil;
}

- (BOOL)tableView:(NSTableView *)tableView writeRowsWithIndexes:(NSIndexSet *)rows toPasteboard:(NSPasteboard *)pasteboard {
    if (rows.count != 1) return NO;
    [pasteboard declareTypes:@[UDFXActionRowType] owner:nil];
    [pasteboard setString:[NSString stringWithFormat:@"%lu", (unsigned long)rows.firstIndex] forType:UDFXActionRowType];
    return YES;
}

- (NSDragOperation)tableView:(NSTableView *)tableView validateDrop:(id<NSDraggingInfo>)info proposedRow:(NSInteger)row
       proposedDropOperation:(NSTableViewDropOperation)operation {
    if ([info draggingSource] != tableView || [[info draggingPasteboard] stringForType:UDFXActionRowType] == nil) {
        return NSDragOperationNone;
    }
    [tableView setDropRow:row dropOperation:NSTableViewDropAbove];
    return NSDragOperationMove;
}

- (BOOL)tableView:(NSTableView *)tableView acceptDrop:(id<NSDraggingInfo>)info row:(NSInteger)row
    dropOperation:(NSTableViewDropOperation)operation {
    NSString *from = [[info draggingPasteboard] stringForType:UDFXActionRowType];
    if (from == nil) return NO;
    return [self moveActionAtIndex:(NSUInteger)from.integerValue toRow:(NSUInteger)row];
}

- (BOOL)moveActionAtIndex:(NSUInteger)index toRow:(NSUInteger)row {
    NSUInteger to = [self.fx ud_moveActionAtIndex:index toRow:row];
    if (to == NSNotFound) return NO;
    [self.actionsController setSelectionIndex:to];
    return YES;
}

#pragma mark - Pickers

/// What an action uses, by its kind (ParseSingleFXAction's): a light's or
/// a decal's material, a model, a particle, a sound shader, an entityDef,
/// or an earlier action's name.
- (UDReferenceField *)referenceFieldForTag:(NSInteger)tag {
    NSArray<UDFXAction *> *selected = self.actionsController.selectedObjects;
    UDFXAction *action = selected.firstObject;
    if (action == nil) return nil;
    NSArrayController *actions = self.actionsController;
    if (tag == 2) {
        UDReferenceField *field = [UDReferenceField fieldTitled:@"The action that starts it" key:@"fire" controller:actions kind:UDReferenceNames];
        NSMutableArray<NSString *> *details = [NSMutableArray array];
        field.names = [self.fx ud_namesOfActionsBefore:action kinds:nil kindsOut:details];
        field.details = details;
        return field;
    }
    if (tag != 1) return nil;
    declType_t type = DECL_MAX_TYPES;
    NSString *usedKind = nil;
    switch ([action ud_dataNamesDeclType:&type usedKind:&usedKind]) {
        case UDFXActionDataNothing: return nil;
        case UDFXActionDataMaterial:
            return [UDReferenceField fieldTitled:@"A material" key:@"data" controller:actions kind:UDReferenceMaterials];
        case UDFXActionDataModel:
            return [UDReferenceField fieldTitled:@"A model" key:@"data" controller:actions kind:UDReferenceModels];
        case UDFXActionDataEarlierAction: {
            UDReferenceField *field = [UDReferenceField fieldTitled:@"An earlier action" key:@"data" controller:actions kind:UDReferenceNames];
            NSMutableArray<NSString *> *details = [NSMutableArray array];
            field.names = [self.fx ud_namesOfActionsBefore:action kinds:@[usedKind ?: @""] kindsOut:details];
            field.details = details;
            return field;
        }
        case UDFXActionDataDecl: break;
    }
    NSString *kind = action.kind ?: @"";
    UDReferenceField *field = [UDReferenceField fieldTitled:[NSString stringWithFormat:@"What the %@ uses", kind] key:@"data"
                                                 controller:actions kind:UDReferenceDecls];
    field.declType = type;
    return field;
}

#pragma mark - References

- (void)revealDiagnostic:(UDDiagnosticItem *)diagnostic {
    UDDeclReferenceProblem *problem = [self targetForDiagnostic:diagnostic];
    if (problem == nil || problem.row >= self.fx.actions.count) return;
    [self.actionsController setSelectionIndex:problem.row];
    [self.actionsTable scrollRowToVisible:(NSInteger)problem.row];
    [self.view.window makeFirstResponder:self.actionsTable];
    [self showSelectionInspector:nil];
}

@end
