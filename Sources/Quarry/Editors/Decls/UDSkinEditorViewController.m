#import "UDSkinEditorViewController.h"
#import "UDDeclManagedObjects.h"
#import "UDGameWorkspace.h"
#import "idDeclManager.h"
#import "idFileSystem.h"

@implementation UDSkinEditorViewController

- (instancetype)init {
    return [super initWithNibName:@"UDSkinEditorView" bundle:[NSBundle bundleForClass:[UDSkinEditorViewController class]]];
}

- (UDDeclSkin *)skin {
    return (UDDeclSkin *)self.declObject;
}

- (void)editingContextDidChange {
    [self checkReferences];
}

#pragma mark - The lists

/// @a element added after the selection of @a controller (at the end without
/// one), in the skin's @a key; or the selection taken off.
- (void)_addOrRemove:(NSInteger)segment element:(UDDeclElement *)element key:(NSString *)key
          controller:(NSArrayController *)controller {
    NSMutableArray *elements = [[self.skin valueForKey:key] mutableCopy] ?: [NSMutableArray array];
    NSUInteger selected = controller.selectionIndex;
    if (segment == 0) {
        NSUInteger at = selected != NSNotFound && selected < elements.count ? selected + 1 : elements.count;
        [elements insertObject:element atIndex:at];
        [self.skin setValue:elements forKey:key];
        [controller setSelectionIndex:at];
    } else if (selected != NSNotFound && selected < elements.count) {
        [self moveSelectionOffRow:selected inController:controller];
        [elements removeObjectAtIndex:selected];
        [self.skin setValue:elements forKey:key];
        [self selectRowAfterRemovingRow:selected inController:controller];
    } else {
        NSBeep();
    }
}

- (IBAction)addOrRemoveMapping:(NSSegmentedControl *)sender {
    [self _addOrRemove:sender.selectedSegment element:[UDSkinMapping mappingToBeEdited]
                   key:@"mappings" controller:self.mappingsController];
}

- (IBAction)addOrRemoveModel:(NSSegmentedControl *)sender {
    [self _addOrRemove:sender.selectedSegment element:[UDSkinModel modelToBeTyped]
                   key:@"associatedModels" controller:self.modelsController];
    if (sender.selectedSegment == 0 && self.modelsController.selectionIndex != NSNotFound) {
        [self.modelsTable editColumn:0 row:(NSInteger)self.modelsController.selectionIndex withEvent:nil select:YES];
    }
}

#pragma mark - References

- (void)revealDiagnostic:(UDDiagnosticItem *)diagnostic {
    UDDeclReferenceProblem *problem = [self targetForDiagnostic:diagnostic];
    BOOL mappings = [problem.list isEqualToString:@"mappings"];
    if (!mappings && ![problem.list isEqualToString:@"associatedModels"]) return;
    NSArrayController *controller = mappings ? self.mappingsController : self.modelsController;
    // By its row: an edit puts a copy of the element in its place, the row
    // the same.
    NSUInteger index = problem.row;
    if (index >= [[controller arrangedObjects] count]) return;
    [controller setSelectionIndex:index];
    NSTableView *table = controller == self.mappingsController ? self.mappingsTable : self.modelsTable;
    [table scrollRowToVisible:(NSInteger)index];
    [table.window makeFirstResponder:table];
}

#pragma mark - Pickers

/// A mapping's materials (the one replaced, its replacement), a model the
/// skin is for: the chosen row's.
- (UDReferenceField *)referenceFieldForTag:(NSInteger)tag {
    switch (tag) {
        case 1: return [UDReferenceField fieldTitled:@"The material replaced" key:@"from" controller:self.mappingsController kind:UDReferenceMaterials];
        case 2: return [UDReferenceField fieldTitled:@"The material it is replaced with" key:@"to" controller:self.mappingsController kind:UDReferenceMaterials];
        case 3: return [UDReferenceField fieldTitled:@"A model the skin is for" key:@"path" controller:self.modelsController kind:UDReferenceModels];
    }
    return nil;
}

@end
