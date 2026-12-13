#import "UDPDAEditorViewController.h"
#import "UDDeclItem.h"
#import "UDDeclDocument.h"
#import "UDDeclManagedObjects.h"

@interface UDPDAEditorViewController ()
@end

@implementation UDPDAEditorViewController

- (instancetype)init {
    self = [super initWithNibName:@"UDPDAEditorView" bundle:[NSBundle bundleForClass:[UDPDAEditorViewController class]]];
    return self;
}

- (UDDeclPDA *)pda {
    return (UDDeclPDA *)self.declObject;
}

- (void)declDidLoad {
    // Child decl relationships are unordered sets; present them sorted by name.
    NSArray *byName = @[[NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES selector:@selector(caseInsensitiveCompare:)]];
    self.audioArrayController.sortDescriptors = byName;
    self.emailArrayController.sortDescriptors = byName;
    self.videoArrayController.sortDescriptors = byName;
}

#pragma mark - References

- (void)editingContextDidChange {
    [self checkReferences];
}

- (void)revealDiagnostic:(UDDiagnosticItem *)diagnostic {
    UDDeclReferenceProblem *problem = [self targetForDiagnostic:diagnostic];
    if (problem.list == nil || problem.object == nil) return;
    [self.tabView selectTabViewItemWithIdentifier:problem.list];
    NSArrayController *controller = [problem.list isEqualToString:@"emails"] ? self.emailArrayController
        : [problem.list isEqualToString:@"audios"] ? self.audioArrayController : self.videoArrayController;
    [controller setSelectedObjects:@[problem.object]];
}

// Runs a modal child-editor session (a sheet) on a child of the editing
// context: the sheet's edits stay there until OK saves them into the editing
// context, in one undo group named for it; Cancel just lets the child go,
// and the editing context never saw them.
- (NSModalResponse)runModalEditSession:(NSModalResponse (^)(NSManagedObjectContext *sheetContext))session
                            actionName:(NSString *)actionName {
    NSManagedObjectContext *context = self.editingContext;
    NSManagedObjectContext *sheetContext = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    sheetContext.parentContext = context;

    NSModalResponse result = session(sheetContext);
    if (result != NSModalResponseOK || !sheetContext.hasChanges) {
        return result;
    }

    NSUndoManager *undoManager = context.undoManager;
    [context processPendingChanges];
    [undoManager beginUndoGrouping];
    [undoManager setActionName:actionName];
    NSError *error = nil;
    if (![sheetContext save:&error]) {
        NSLog(@"UDPDAEditorViewController: %@ did not reach the PDA: %@", actionName, error);
    }
    [context processPendingChanges];
    [undoManager endUndoGrouping];
    return result;
}

- (IBAction)generateId:(id)sender {
    self.pda.ident = [UDDeclPDA ud_newIdent];
}

/// A new child of @a typeName, edited in its sheet (@a open) and, on OK,
/// added to the PDA's @a relationship: all in one sheet context.
- (void)addChildOfType:(NSString *)typeName relationship:(NSString *)relationship
            actionName:(NSString *)actionName open:(NSModalResponse (^)(id child))open {
    [self runModalEditSession:^NSModalResponse(NSManagedObjectContext *sheetContext) {
        UDDeclBase *child = [self.pda ud_newChildOfTypeName:typeName inContext:sheetContext declManager:self.workspace.declManager];
        if (child == nil) {
            return NSModalResponseCancel;
        }
        NSModalResponse result = open(child);
        if (result == NSModalResponseOK) {
            [[[sheetContext objectWithID:self.pda.objectID] mutableSetValueForKey:relationship] addObject:child];
        }
        return result;
    } actionName:actionName];
}

/// @a child, as it is in a sheet context, edited in its sheet (@a open).
- (void)editChild:(UDDeclBase *)child actionName:(NSString *)actionName open:(NSModalResponse (^)(id child))open {
    [self runModalEditSession:^NSModalResponse(NSManagedObjectContext *sheetContext) {
        return open([sheetContext objectWithID:child.objectID]);
    } actionName:actionName];
}

/**
 * Detaches the array controller's selected child decls from one of the
 * PDA's to-many relationships. Used instead of -[NSArrayController remove:]:
 * Apple's contentSet binding routes that removal through the model, but
 * GNUstep's array controller mutates its content collection in place — and
 * the content here is the relationship's (immutable) set, which raises and
 * leaves the app wedged mid-event. Editing the model directly behaves
 * identically on both platforms (and the decl itself stays in its source
 * file either way).
 */
- (void)detachSelectedFrom:(NSArrayController *)controller relationship:(NSString *)key {
    NSArray *selected = controller.selectedObjects;
    if (selected.count == 0) {
        return;
    }
    [self.pda ud_removeChildren:selected fromRelationship:key];
}

- (IBAction)addOrRemoveAudioLog:(NSSegmentedControl *)sender {
    if (sender.selectedSegment == 0) {
        [self addChildOfType:@"audio" relationship:@"audios" actionName:@"Add Audio Log"
                        open:^NSModalResponse(id child) { return [self openAudioEditor:child]; }];
    } else {
        [self detachSelectedFrom:self.audioArrayController relationship:@"audios"];
    }
}

- (NSModalResponse)openAudioEditor:(UDDeclAudio *)audio {
    // Lazily load the NIB each time, or keep the controller around
    UDPDAAudioEditorViewController *editorVC = [[UDPDAAudioEditorViewController alloc] init];
    editorVC.workspace = self.workspace;
    editorVC.editingAudio = audio;
    [[NSBundle bundleForClass:[UDPDAEditorViewController class]] loadNibNamed:@"UDPDAAudioEditorView"
                                 owner:editorVC
                       topLevelObjects:nil];

    NSModalResponse result = [NSApp runModalForWindow:editorVC.window];
    return result;
}

- (IBAction)addOrRemoveEmail:(NSSegmentedControl *)sender {
    if (sender.selectedSegment == 0) {
        [self addChildOfType:@"email" relationship:@"emails" actionName:@"Add Email"
                        open:^NSModalResponse(id child) { return [self openEmailEditor:child]; }];
    } else {
        [self detachSelectedFrom:self.emailArrayController relationship:@"emails"];
    }
}

- (NSModalResponse)openEmailEditor:(UDDeclEmail *)email {
    UDPDAEmailEditorViewController *editorVC = [[UDPDAEmailEditorViewController alloc] init];
    editorVC.workspace = self.workspace;
    editorVC.editingEmail = email;
    [[NSBundle bundleForClass:[UDPDAEditorViewController class]] loadNibNamed:@"UDPDAEmailEditorView"
                                 owner:editorVC
                       topLevelObjects:nil];

    NSModalResponse result = [NSApp runModalForWindow:editorVC.window];
    return result;
}

- (IBAction)addOrRemoveVideo:(NSSegmentedControl *)sender {
    if (sender.selectedSegment == 0) {
        [self addChildOfType:@"video" relationship:@"videos" actionName:@"Add Video"
                        open:^NSModalResponse(id child) { return [self openVideoEditor:child]; }];
    } else {
        [self detachSelectedFrom:self.videoArrayController relationship:@"videos"];
    }
}

- (NSModalResponse)openVideoEditor:(UDDeclVideo *)video {
    // Lazily load the NIB each time, or keep the controller around
    UDPDAVideoEditorViewController *editorVC = [[UDPDAVideoEditorViewController alloc] init];
    editorVC.workspace = self.workspace;
    editorVC.editingVideo = video;
    [[NSBundle bundleForClass:[UDPDAEditorViewController class]] loadNibNamed:@"UDPDAVideoEditorView"
                                 owner:editorVC
                       topLevelObjects:nil];

    NSModalResponse result = [NSApp runModalForWindow:editorVC.window];
    return result;
}

/// The row a double-click was on (none on empty space); sent otherwise (the
/// keyboard, a test), the row selected.
static NSInteger UDRowToEdit(NSTableView *tableView) {
    NSEventType type = [NSApp currentEvent].type;
    BOOL clicked = type == NSEventTypeLeftMouseDown || type == NSEventTypeLeftMouseUp;
    return clicked ? tableView.clickedRow : tableView.selectedRow;
}

- (IBAction)audioLogEdit:(id)sender {
    if (![sender isKindOfClass:[NSTableView class]]) {
        return;
    }
    NSInteger row = UDRowToEdit((NSTableView *)sender);
    if (row < 0) return;

    UDDeclAudio *selected = self.audioArrayController.arrangedObjects[row];
    [self editChild:selected actionName:@"Edit Audio Log"
               open:^NSModalResponse(id child) { return [self openAudioEditor:child]; }];
}

- (IBAction)emailEdit:(id)sender {
    if (![sender isKindOfClass:[NSTableView class]]) {
        return;
    }
    NSInteger row = UDRowToEdit((NSTableView *)sender);
    if (row < 0) return;

    UDDeclEmail *selected = self.emailArrayController.arrangedObjects[row];
    [self editChild:selected actionName:@"Edit Email"
               open:^NSModalResponse(id child) { return [self openEmailEditor:child]; }];
}

- (IBAction)videoEdit:(id)sender {
    if (![sender isKindOfClass:[NSTableView class]]) {
        return;
    }
    NSInteger row = UDRowToEdit((NSTableView *)sender);
    if (row < 0) return;

    UDDeclVideo *selected = self.videoArrayController.arrangedObjects[row];
    [self editChild:selected actionName:@"Edit Video"
               open:^NSModalResponse(id child) { return [self openVideoEditor:child]; }];
}

@end

@interface UDPDAChildEditorViewController ()
@property (nonatomic, strong, readwrite, nullable) UDReferencePicker *referencePicker;
@property (nonatomic, strong, nullable) UDReferenceField *pickedField;
@end

@implementation UDPDAChildEditorViewController

- (UDReferenceField *)referenceFieldForTag:(NSInteger)tag {
    return nil;
}

/// A "…": its field's picker, a sheet over this one; the name chosen set
/// as the field's value.
- (IBAction)pickReference:(id)sender {
    UDReferenceField *field = [self referenceFieldForTag:[sender tag]];
    if (field == nil || self.workspace == nil || self.window.attachedSheet != nil) {
        NSBeep();
        return;
    }
    NSMutableArray<NSString *> *details = [NSMutableArray array];
    NSArray<NSString *> *names = [UDReferencePicker namesFor:field workspace:self.workspace details:details];
    id current = [field.controller valueForKeyPath:[@"selection." stringByAppendingString:field.key]];
    self.pickedField = field;
    self.referencePicker = [[UDReferencePicker alloc] initWithTitle:field.title names:names details:details
                                                            current:[current isKindOfClass:[NSString class]] ? current : nil];
    [self.referencePicker beginSheetForWindow:self.window target:self action:@selector(_referencePicked:)];
}

- (void)_referencePicked:(UDReferencePicker *)picker {
    UDReferenceField *field = self.pickedField;
    if (field == nil || picker.chosenName == nil) return;
    [field.controller setValue:picker.chosenName forKeyPath:[@"selection." stringByAppendingString:field.key]];
}

@end

@implementation UDPDAAudioEditorViewController

/// idDeclAudio's preview (a material) and audio (a sound shader).
- (UDReferenceField *)referenceFieldForTag:(NSInteger)tag {
    if (tag == 1) {
        return [UDReferenceField fieldTitled:@"The audio log's preview" key:@"preview" controller:self.objectController kind:UDReferenceMaterials];
    }
    if (tag == 2) {
        UDReferenceField *field = [UDReferenceField fieldTitled:@"The audio log's sound" key:@"audio" controller:self.objectController kind:UDReferenceDecls];
        field.declType = DECL_SOUND;
        return field;
    }
    return nil;
}

- (void)awakeFromNib {
    self.objectController.content = self.editingAudio;
}

- (IBAction)ok:(id)sender {
    // Clicking a button does not resign the first responder, so a text field
    // still being edited (no Enter yet) — and especially an NSTextView, whose
    // value binding only commits when editing ends — would otherwise lose its
    // in-flight value. Force editing to end, then ask the controller's
    // registered editors to commit, before the modal is torn down.
    if (![self.window makeFirstResponder:nil]) {
        [self.window endEditingFor:nil];
    }
    [self.objectController commitEditing];
    [NSApp stopModalWithCode:NSModalResponseOK];
    [self.window orderOut:sender];
}

- (IBAction)cancel:(id)sender {
    // Throw away any in-flight (uncommitted) field editing so it cannot get
    // pushed into the object after the session's undo group has closed.
    [self.objectController discardEditing];
    [NSApp stopModalWithCode:NSModalResponseCancel];
    [self.window orderOut:sender];
}

@end


@implementation UDPDAEmailEditorViewController

- (void)awakeFromNib {
    self.objectController.content = self.editingEmail;
}

- (IBAction)ok:(id)sender {
    // Clicking a button does not resign the first responder, so a text field
    // still being edited (no Enter yet) — and especially an NSTextView, whose
    // value binding only commits when editing ends — would otherwise lose its
    // in-flight value. Force editing to end, then ask the controller's
    // registered editors to commit, before the modal is torn down.
    if (![self.window makeFirstResponder:nil]) {
        [self.window endEditingFor:nil];
    }
    [self.objectController commitEditing];
    [NSApp stopModalWithCode:NSModalResponseOK];
    [self.window orderOut:sender];
}

- (IBAction)cancel:(id)sender {
    // Throw away any in-flight (uncommitted) field editing so it cannot get
    // pushed into the object after the session's undo group has closed.
    [self.objectController discardEditing];
    [NSApp stopModalWithCode:NSModalResponseCancel];
    [self.window orderOut:sender];
}

@end

@implementation UDPDAVideoEditorViewController

/// idDeclVideo's preview and video (materials) and audio (a sound shader).
- (UDReferenceField *)referenceFieldForTag:(NSInteger)tag {
    if (tag == 1) {
        return [UDReferenceField fieldTitled:@"The video's preview" key:@"preview" controller:self.objectController kind:UDReferenceMaterials];
    }
    if (tag == 2) {
        return [UDReferenceField fieldTitled:@"The video (its material)" key:@"video" controller:self.objectController kind:UDReferenceMaterials];
    }
    if (tag == 3) {
        UDReferenceField *field = [UDReferenceField fieldTitled:@"The video's sound" key:@"audio" controller:self.objectController kind:UDReferenceDecls];
        field.declType = DECL_SOUND;
        return field;
    }
    return nil;
}

- (void)awakeFromNib {
    self.objectController.content = self.editingVideo;
}

- (IBAction)ok:(id)sender {
    // Clicking a button does not resign the first responder, so a text field
    // still being edited (no Enter yet) — and especially an NSTextView, whose
    // value binding only commits when editing ends — would otherwise lose its
    // in-flight value. Force editing to end, then ask the controller's
    // registered editors to commit, before the modal is torn down.
    if (![self.window makeFirstResponder:nil]) {
        [self.window endEditingFor:nil];
    }
    [self.objectController commitEditing];
    [NSApp stopModalWithCode:NSModalResponseOK];
    [self.window orderOut:sender];
}

- (IBAction)cancel:(id)sender {
    // Throw away any in-flight (uncommitted) field editing so it cannot get
    // pushed into the object after the session's undo group has closed.
    [self.objectController discardEditing];
    [NSApp stopModalWithCode:NSModalResponseCancel];
    [self.window orderOut:sender];
}

@end
