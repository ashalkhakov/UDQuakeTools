#import "UDSoundEditorViewController.h"
#import "UDDeclManagedObjects.h"
#import "UDGameWorkspace.h"
#import "idDeclManager.h"
#import "idFileSystem.h"

@implementation UDSoundEditorViewController

- (instancetype)init {
    return [super initWithNibName:@"UDSoundEditorView" bundle:[NSBundle bundleForClass:[UDSoundEditorViewController class]]];
}

- (UDDeclSound *)sound {
    return (UDDeclSound *)self.declObject;
}

- (void)editingContextDidChange {
    [self checkReferences];
}

#pragma mark - The lists

/// A sample added after the selection of @a controller (at the end without
/// one), its path to be typed; or the selection taken off.
- (void)_addOrRemove:(NSInteger)segment key:(NSString *)key controller:(NSArrayController *)controller
               table:(NSTableView *)table {
    NSMutableArray *samples = [[self.sound valueForKey:key] mutableCopy] ?: [NSMutableArray array];
    NSUInteger selected = controller.selectionIndex;
    if (segment == 0) {
        NSUInteger at = selected != NSNotFound && selected < samples.count ? selected + 1 : samples.count;
        [samples insertObject:[UDSoundSample sampleToBeTyped] atIndex:at];
        [self.sound setValue:samples forKey:key];
        [controller setSelectionIndex:at];
        [table editColumn:0 row:(NSInteger)at withEvent:nil select:YES];
    } else if (selected != NSNotFound && selected < samples.count) {
        [self moveSelectionOffRow:selected inController:controller];
        [samples removeObjectAtIndex:selected];
        [self.sound setValue:samples forKey:key];
        [self selectRowAfterRemovingRow:selected inController:controller];
    } else {
        NSBeep();
    }
}

- (IBAction)addOrRemoveSample:(NSSegmentedControl *)sender {
    [self _addOrRemove:sender.selectedSegment key:@"samples" controller:self.samplesController table:self.samplesTable];
}

- (IBAction)addOrRemoveLeadin:(NSSegmentedControl *)sender {
    [self _addOrRemove:sender.selectedSegment key:@"leadins" controller:self.leadinsController table:self.leadinsTable];
}

#pragma mark - References

- (void)revealDiagnostic:(UDDiagnosticItem *)diagnostic {
    UDDeclReferenceProblem *problem = [self targetForDiagnostic:diagnostic];
    BOOL samples = [problem.list isEqualToString:@"samples"];
    if (!samples && ![problem.list isEqualToString:@"leadins"]) return;
    NSArrayController *controller = samples ? self.samplesController : self.leadinsController;
    NSUInteger index = problem.row;
    if (index >= [[controller arrangedObjects] count]) return;
    [controller setSelectionIndex:index];
    NSTableView *table = controller == self.samplesController ? self.samplesTable : self.leadinsTable;
    [table scrollRowToVisible:(NSInteger)index];
    [table.window makeFirstResponder:table];
}

#pragma mark - Pickers

/// A sample's or a leadin's sound file (the chosen row's); the alternate
/// sound shader.
- (UDReferenceField *)referenceFieldForTag:(NSInteger)tag {
    switch (tag) {
        case 1: return [UDReferenceField fieldTitled:@"A sample" key:@"path" controller:self.samplesController kind:UDReferenceSounds];
        case 2: return [UDReferenceField fieldTitled:@"A leadin" key:@"path" controller:self.leadinsController kind:UDReferenceSounds];
        case 3: {
            UDReferenceField *field = [UDReferenceField fieldTitled:@"The alternate sound" key:@"altSound" controller:self.objectController kind:UDReferenceDecls];
            field.declType = DECL_SOUND;
            return field;
        }
    }
    return nil;
}

@end
