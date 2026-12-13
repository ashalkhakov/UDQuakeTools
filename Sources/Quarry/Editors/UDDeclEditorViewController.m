#import "UDDeclEditorViewController.h"
#import "UDDeclItem.h"
#import "UDDeclDocument.h"
#import "UDDeclManagedObjects.h"
#import "UDDeclTextChecker.h"
#import "UDGameWorkspace.h"
#import "idDeclManager.h"
#import "idFileSystem.h"
#import "UDMD5Mesh.h"
#import <UDCodeKit/UDCodeKit.h>
#import <objc/runtime.h>
#import "UDReferencePicker.h"

@interface UDDeclEditorViewController ()
@property (nonatomic, strong, readwrite, nullable) UDDiagnosticStore *diagnosticStore;
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *diagnosticTargets;
// The source, while it is up: its session and editor, the text it was shown
// with, and the editor's views it covers.
@property (nonatomic, strong, nullable) UDEditorSession *sourceSession;
@property (nonatomic, strong, nullable) UDCodeEditorViewController *sourceEditor;
@property (nonatomic, copy, nullable) NSString *shownSourceText;
@property (nonatomic, copy, nullable) NSArray<NSView *> *coveredViews;
// The selections of the editor's lists while an element is being replaced.
@property (nonatomic, copy, nullable) NSArray<NSIndexSet *> *keptSelections;
@end

static NSString *UDDiagnosticKey(UDDiagnosticItem *diagnostic) {
    return [NSString stringWithFormat:@"%ld:%@", (long)diagnostic.line, diagnostic.message];
}


@interface UDDeclEditorViewController ()
@property (nonatomic, strong, readwrite, nullable) UDReferencePicker *referencePicker;
@property (nonatomic, strong, nullable) UDReferenceField *pickedField;
@property (nonatomic, strong, readwrite, nullable) UDExpressionEditor *expressionEditor;
@property (nonatomic, strong, nullable) UDReferenceField *expressionField;
@end

@implementation UDDeclEditorViewController

- (void)setDocument:(UDDeclDocument *)document {
    _document = document;
    // No `viewLoaded` check: GNUstep's NSViewController doesn't have it, and
    // none is needed — the objectController outlet is nil until the view nib
    // has loaded (reading it does NOT trigger loading), so this assignment is
    // a harmless no-op before then; -viewDidLoad sets the content itself.
    if (document != nil) {
        self.objectController.content = document.declObject;
    }
}

- (__kindof UDDeclBase *)declObject {
    return self.document.declObject;
}

- (NSManagedObjectContext *)editingContext {
    return self.document.editingContext;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    // a document it was given (UDCode's custom document's), else its item's
    if (self.document == nil) {
        if (self.item == nil || self.item.kind != UDWorkspaceItemKindDecl) {
            return;
        }

        UDDeclItem *declItem = (UDDeclItem *)self.item;
        NSError *error = nil;

        self.document = [[UDDeclDocument alloc] initWithType:declItem.type name:declItem.declName inWorkspace:self.workspace error:&error];
        if (self.document == nil) {
            NSLog(@"%@: failed to open decl of type %@ name %@: %@", [self class], [self.workspace.declManager declTypeName:declItem.type], declItem.declName, error);
            return;
        }

        if (![self.document readFromURL:[NSURL URLWithString:@"http://localhost/unused.txt"] ofType:@"" error:&error]) {
            NSLog(@"%@: failed to read decl of type %@ name %@: %@", [self class], [self.workspace.declManager declTypeName:declItem.type], declItem.declName, error);
        }
    }

    self.objectController.content = self.declObject;
    self.diagnosticStore = [[UDDiagnosticStore alloc] init];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_editingContextDidChange:)
                                                 name:NSManagedObjectContextObjectsDidChangeNotification
                                               object:self.editingContext];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_editingContextDidSave:)
                                                 name:NSManagedObjectContextDidSaveNotification
                                               object:self.editingContext];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_elementWillBeReplaced:)
                                                 name:UDDeclElementWillBeReplacedNotification object:self.declObject];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_elementWasReplaced:)
                                                 name:UDDeclElementWasReplacedNotification object:self.declObject];
    [self _checkParse];
    [self declDidLoad];
    [self editingContextDidChange];
}

#pragma mark - The selection across an element's edit

/// The editor's lists: its NSArrayController properties.
- (NSArray<NSArrayController *> *)_arrayControllers {
    NSMutableArray<NSArrayController *> *controllers = [NSMutableArray array];
    for (Class cls = [self class]; cls != Nil && cls != [UDDeclEditorViewController class]; cls = class_getSuperclass(cls)) {
        unsigned int count = 0;
        objc_property_t *properties = class_copyPropertyList(cls, &count);
        for (unsigned int i = 0; i < count; i++) {
            const char *attributes = property_getAttributes(properties[i]);
            static const char type[] = "T@\"NSArrayController\"";
            if (attributes == NULL || strncmp(attributes, type, sizeof type - 1) != 0) continue;
            id controller = [self valueForKey:@(property_getName(properties[i]))];
            if (controller != nil) [controllers addObject:controller];
        }
        free(properties);
    }
    return controllers;
}

- (void)_elementWillBeReplaced:(NSNotification *)notification {
    NSArray<NSArrayController *> *controllers = [self _arrayControllers];
    self.keptSelections = [controllers valueForKey:@"selectionIndexes"];
}

/// The selection the edit found, back: the controller's own is gone with
/// the element it replaced.
- (void)_elementWasReplaced:(NSNotification *)notification {
    NSArray<NSArrayController *> *controllers = [self _arrayControllers];
    NSArray<NSIndexSet *> *kept = self.keptSelections;
    self.keptSelections = nil;
    if (kept.count != controllers.count) return;
    for (NSUInteger i = 0; i < controllers.count; i++) {
        NSArrayController *controller = controllers[i];
        if ([controller.selectionIndexes isEqualToIndexSet:kept[i]]) continue;
        if (kept[i].count > 0 && kept[i].lastIndex >= [controller.arrangedObjects count]) continue;
        [controller setSelectionIndexes:kept[i]];
    }
}

/// What the decl's parser says of its text, as the decl manager read it:
/// where the engine would give up on it and make it a default, say.
- (void)_checkParse {
    NSData *source = self.declObject.sourceText;
    NSString *text = source != nil ? [[NSString alloc] initWithData:source encoding:NSUTF8StringEncoding] : nil;
    if (text == nil) return;
    NSMutableArray<UDDiagnosticItem *> *items = [NSMutableArray array];
    for (UDDeclTextProblem *problem in [[self.declObject class] ud_problemsParsingText:text name:self.declObject.name
                                                                            declManager:self.workspace.declManager]) {
        [items addObject:[[UDDiagnosticItem alloc] initWithLine:problem.line column:0 message:problem.message
                                                       severity:problem.isError ? UDDiagnosticSeverityError : UDDiagnosticSeverityWarning
                                                         source:@"parse"]];
    }
    [self.diagnosticStore setDiagnostics:items forSource:@"parse"];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)_editingContextDidChange:(NSNotification *)notification {
    [self editingContextDidChange];
    if (self.showsSource) [self _refreshUneditedSource];
}

#pragma mark - The source

/// Saved from the source: what it shows is the decl now.
- (void)_editingContextDidSave:(NSNotification *)notification {
    if (self.showsSource) self.shownSourceText = self.sourceEditor.textView.string;
}

- (NSTextView *)sourceTextView {
    return self.sourceEditor.textView;
}

- (nullable NSString *)_currentDeclText:(NSError **)error {
    NSData *text = [self.declObject ud_currentText:error];
    if (text == nil) return nil;
    return [self.document editorTextFromFileText:[[NSString alloc] initWithData:text encoding:NSUTF8StringEncoding] ?: @""];
}

- (void)setShowsSource:(BOOL)showsSource {
    if (showsSource == _showsSource || self.declObject == nil) return;
    if (showsSource) {
        NSError *error = nil;
        NSString *text = [self _currentDeclText:&error];
        if (text == nil) {
            [self presentError:error];
            return;
        }
        [self _showSourceText:text];
    } else {
        if (![self _readSourceIntoDecl]) return;
        [self _hideSource];
    }
    _showsSource = showsSource;
}

- (void)_showSourceText:(NSString *)text {
    UDCodeDocument *code = [[UDCodeDocument alloc] initWithText:@"" fileURL:nil
        languageMode:[[UDLanguageModeRegistry sharedRegistry] modeForIdentifier:[UDBaseEditorViewController languageForDeclType:self.document.declType]]];
    self.sourceSession = [[UDEditorSession alloc] initWithDocument:code];
    self.sourceEditor = [[UDCodeEditorViewController alloc] initWithTextStorage:self.sourceSession.textStorage];
    [self.sourceEditor configureForLanguageMode:code.languageMode];

    self.coveredViews = self.view.subviews;
    for (NSView *view in self.coveredViews) view.hidden = YES;
    self.sourceEditor.view.frame = self.view.bounds;
    self.sourceEditor.view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self.view addSubview:self.sourceEditor.view];
#ifdef __APPLE__
    NSAppearanceName appearance = [NSApp.effectiveAppearance
        bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
    BOOL dark = [appearance isEqualToString:NSAppearanceNameDarkAqua];
#else
    BOOL dark = NO;          // GNUstep: no appearances; the light theme
#endif
    [self.sourceSession activateWithTheme:[[TreeSitterTheme alloc] initWithMode:dark]];

    // The document fills the text view, counts its edits, and saves from it
    // while it is up; its edits go on the document's undo stack.
    self.shownSourceText = text;
    self.document.textContent = text;
    [self.document setTextView:self.sourceEditor.textView];
    self.sourceSession.textStorage.textModel.undoManager = self.document.undoManager;
    [self.view.window makeFirstResponder:self.sourceEditor.textView];
}

/// The text read into the decl, when it was edited: one undoable edit,
/// which takes the text's own edits' place on the undo stack.
- (BOOL)_readSourceIntoDecl {
    NSString *text = self.sourceEditor.textView.string;
    if ([text isEqualToString:self.shownSourceText]) return YES;

    NSUndoManager *undoManager = self.document.undoManager;
    NSData *data = [[self.document fileTextFromEditorText:text] dataUsingEncoding:NSUTF8StringEncoding];
    // Text that does not parse changes nothing: the source stays up.
    NSError *error = nil;
    if ([[self.declObject class] ud_parseValuesFromText:data name:self.declObject.name fileName:nil lineNum:1
                                              fileSystem:self.workspace.fileSystem error:&error] == nil && error != nil) {
        [self presentError:error];
        return NO;
    }
    // The context's changes go on the undo stack as it processes them:
    // inside the group, so that they are one undo.
    [undoManager beginUndoGrouping];
    [self.declObject ud_applyText:data error:NULL];
    [self.editingContext processPendingChanges];
    [undoManager setActionName:@"Edit Source"];
    [undoManager endUndoGrouping];
    [undoManager removeAllActionsWithTarget:self.sourceSession.textStorage.textModel];
    [undoManager removeAllActionsWithTarget:self.sourceEditor.textView.textStorage];
    return YES;
}

- (void)_hideSource {
    [self.document setTextView:nil];
    [self.document.undoManager removeAllActionsWithTarget:self.sourceSession.textStorage.textModel];
    [self.sourceEditor.view removeFromSuperview];
    for (NSView *view in self.coveredViews) view.hidden = NO;
    [self.sourceSession close];
    self.sourceSession = nil;
    self.sourceEditor = nil;
    self.coveredViews = nil;
    self.shownSourceText = nil;
}

/// An undo past the text's edits, back into the editor's, or a save: the
/// text shows the decl as it is now, if it is as it was shown.
- (void)_refreshUneditedSource {
    NSTextView *textView = self.sourceEditor.textView;
    if (textView == nil || ![textView.string isEqualToString:self.shownSourceText]) return;
    NSString *text = [self _currentDeclText:NULL];
    if (text == nil || [text isEqualToString:self.shownSourceText]) return;
    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager disableUndoRegistration];
    [textView.textStorage replaceCharactersInRange:NSMakeRange(0, textView.textStorage.length) withString:text];
    [undoManager enableUndoRegistration];
    self.shownSourceText = text;
}

- (NSInteger)lineOfDeclTextContaining:(NSString *)text {
    NSData *source = self.declObject.sourceText;
    NSString *declText = source != nil ? [[NSString alloc] initWithData:source encoding:NSUTF8StringEncoding] : nil;
    NSRange found = [declText rangeOfString:text options:NSCaseInsensitiveSearch];
    if (found.location == NSNotFound) return 1;
    NSInteger line = 1;
    for (NSUInteger i = 0; i < found.location; i++) {
        if ([declText characterAtIndex:i] == '\n') line++;
    }
    return line;
}

- (void)moveSelectionOffRow:(NSUInteger)row inController:(NSArrayController *)controller {
    if (row >= 1) {
        [controller setSelectionIndex:row - 1];
    } else {
        [controller setSelectionIndexes:[NSIndexSet indexSet]];
    }
}

- (void)selectRowAfterRemovingRow:(NSUInteger)row inController:(NSArrayController *)controller {
    NSUInteger count = [controller.arrangedObjects count];
    if (count == 0) {
        [controller setSelectionIndexes:[NSIndexSet indexSet]];
        return;
    }
    NSUInteger index = row >= 1 ? row - 1 : 0;
    [controller setSelectionIndex:MIN(index, count - 1)];
}

#pragma mark - References

- (idDeclManager *)declManager {
    return self.workspace.declManager;
}

- (idFileSystem *)fileSystem {
    return self.workspace.fileSystem;
}

- (NSArray<NSString *> *)jointNamesOfModelDef:(NSString *)name {
    UDGameWorkspace *workspace = self.workspace;
    return [UDMD5Mesh jointNamesOfModelDef:name declManager:workspace.declManager fileSystem:workspace.fileSystem];
}

- (NSString *)meshOfModelDef:(NSString *)name {
    return [UDMD5Mesh meshOfModelDef:name declManager:self.workspace.declManager];
}

/// The issues' source of what a decl references.
static UDDiagnosticSource const UDReferencesSource = @"references";

- (void)checkReferences {
    UDDeclBase *decl = self.declObject;
    if (decl == nil || self.diagnosticStore == nil) return;
    [self showReferenceProblems:[decl ud_referenceProblemsIn:self]];
}

- (void)showReferenceProblems:(NSArray<UDDeclReferenceProblem *> *)problems {
    if (self.diagnosticStore == nil) return;
    [self removeDiagnosticTargets];
    NSMutableArray<UDDiagnosticItem *> *items = [NSMutableArray array];
    for (UDDeclReferenceProblem *problem in problems) {
        UDDiagnosticItem *item = [[UDDiagnosticItem alloc] initWithLine:[self lineOfDeclTextContaining:problem.near ?: @""] column:0
            message:problem.message severity:problem.isError ? UDDiagnosticSeverityError : UDDiagnosticSeverityWarning
            source:UDReferencesSource];
        [items addObject:item];
        [self setTarget:problem forDiagnostic:item];
    }
    [self.diagnosticStore setDiagnostics:items forSource:UDReferencesSource];
}

#pragma mark - Pickers

- (UDReferenceField *)referenceFieldForTag:(NSInteger)tag {
    return nil;
}

- (NSArray<NSString *> *)namesFor:(UDReferenceField *)field details:(NSMutableArray<NSString *> *)details {
    return [UDReferencePicker namesFor:field workspace:self.workspace details:details];
}

- (IBAction)pickReference:(id)sender {
    UDReferenceField *field = [self referenceFieldForTag:[sender tag]];
    NSWindow *window = self.view.window;
    if (field == nil || field.controller == nil || window == nil || window.attachedSheet != nil) {
        NSBeep();
        return;
    }
    NSMutableArray<NSString *> *details = [NSMutableArray array];
    NSArray<NSString *> *names = [self namesFor:field details:details];
    id current = [field.controller valueForKeyPath:[@"selection." stringByAppendingString:field.key]];
    self.pickedField = field;
    self.referencePicker = [[UDReferencePicker alloc] initWithTitle:field.title names:names details:details
                                                            current:[current isKindOfClass:[NSString class]] ? current : nil];
    [self.referencePicker beginSheetForWindow:window target:self action:@selector(_referencePicked:)];
}

/// The picker's choice, as the field's value (as its binding sets it).
- (void)_referencePicked:(UDReferencePicker *)picker {
    UDReferenceField *field = self.pickedField;
    NSString *name = picker.chosenName;
    if (field == nil || name == nil) return;
    [field.controller setValue:name forKeyPath:[@"selection." stringByAppendingString:field.key]];
}

#pragma mark - Expressions

- (UDReferenceField *)expressionFieldForTag:(NSInteger)tag {
    return nil;
}

- (NSArray<UDExpressionCategory *> *)expressionCategoriesFor:(UDReferenceField *)field {
    return @[];
}

- (NSString *)problemWithExpression:(NSString *)text for:(UDReferenceField *)field {
    return nil;
}

- (IBAction)editExpression:(id)sender {
    UDReferenceField *field = [self expressionFieldForTag:[sender tag]];
    NSWindow *window = self.view.window;
    if (field == nil || field.controller == nil || window == nil || window.attachedSheet != nil) {
        NSBeep();
        return;
    }
    id current = [field.controller valueForKeyPath:[@"selection." stringByAppendingString:field.key]];
    self.expressionField = field;
    self.expressionEditor = [[UDExpressionEditor alloc] initWithTitle:field.title
                                                                 text:[current isKindOfClass:[NSString class]] ? current : @""
                                                           categories:[self expressionCategoriesFor:field]];
    self.expressionEditor.checker = self;
    [self.expressionEditor beginSheetForWindow:window target:self action:@selector(_expressionEdited:)];
}

- (NSString *)expressionEditor:(UDExpressionEditor *)editor problemWith:(NSString *)text {
    return self.expressionField != nil ? [self problemWithExpression:text for:self.expressionField] : nil;
}

/// The expression as the field's value (as its binding sets it).
- (void)_expressionEdited:(UDExpressionEditor *)editor {
    UDReferenceField *field = self.expressionField;
    if (field == nil) return;
    [field.controller setValue:editor.text forKeyPath:[@"selection." stringByAppendingString:field.key]];
}

- (void)declDidLoad {
}

- (void)editingContextDidChange {
}

- (void)revealDiagnostic:(UDDiagnosticItem *)diagnostic {
}

- (void)setTarget:(id)target forDiagnostic:(UDDiagnosticItem *)diagnostic {
    if (self.diagnosticTargets == nil) self.diagnosticTargets = [NSMutableDictionary dictionary];
    self.diagnosticTargets[UDDiagnosticKey(diagnostic)] = target;
}

- (id)targetForDiagnostic:(UDDiagnosticItem *)diagnostic {
    return self.diagnosticTargets[UDDiagnosticKey(diagnostic)];
}

- (void)removeDiagnosticTargets {
    [self.diagnosticTargets removeAllObjects];
}

@end
