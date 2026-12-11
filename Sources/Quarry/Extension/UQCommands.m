/*---------------------------------------------------------------------------------------------
 *  UQCommands.m
 *--------------------------------------------------------------------------------------------*/

#import "UQCommands.h"
#import "UQFileFormat.h"
#import "UQProject.h"
#import "UDGameWorkspace.h"
#import "UDDeclManagedObjects.h"
#import "UDDeclTextChecker.h"
#import "UDNewDeclWindowController.h"
#import "UDTextPromptPanel.h"
#import "idDeclManager.h"
#import "UQFindViewController.h"
#import "UDWorkspaceSettingsWindowController.h"
#import "UDIcarusScript.h"
#import <objc/runtime.h>

static UDDiagnosticSource const UQDiagnosticSourceDeclTest = @"test";
static UDDiagnosticSource const UQDiagnosticSourceCompile = @"compile";

@implementation UQCommands {
    NSArray<NSMenuItem *> *_menuItems;
    __weak id<UDExtension> _extension;
    NSURL *_folder;
    UQFindViewController *_find;
    UDWorkspaceSettingsWindowController *_settings;
}

- (instancetype)initWithProject:(UQProject *)project extension:(id<UDExtension>)extension {
    if (!(self = [super init])) return nil;
    _project = project;
    _extension = extension;
    [self _loadMenu];
    return self;
}

- (instancetype)initWithFolder:(NSURL *)folder {
    if (!(self = [super init])) return nil;
    _folder = [folder copy];
    [self _loadMenu];
    return self;
}

/// Its items (UQEditorMenus.xib's): a project's, or a folder's.
- (void)_loadMenu {
    NSNib *nib = [[NSNib alloc] initWithNibNamed:@"UQEditorMenus" bundle:[NSBundle bundleForClass:[UQCommands class]]];
    [nib instantiateWithOwner:self topLevelObjects:NULL];
    NSMenu *menu = _project ? _menu : _folderMenu;
    _menuItems = [menu.itemArray copy];
    [menu removeAllItems];
}

- (NSArray<NSMenuItem *> *)menuItems {
    return _menuItems;
}

- (UDGameWorkspace *)_workspace {
    return _project.workspace;
}

// ---------------------------------------------------------------------------
// MARK: - New decls
// ---------------------------------------------------------------------------

- (BOOL)createDeclOfTypeName:(NSString *)typeName named:(NSString *)name fileName:(NSString *)fileName error:(NSError **)error {
    NSManagedObjectContext *context = [self._workspace newDeclEditingContextWithError:error];
    if (!context) return NO;
    NSString *entityName = [UDDeclBase ud_entityNameForDeclTypeName:typeName
                                                            inModel:context.persistentStoreCoordinator.managedObjectModel];
    if (!entityName) {
        if (error) *error = [NSError errorWithDomain:@"UQCommandsErrorDomain" code:1 userInfo:@{
            NSLocalizedDescriptionKey: [NSString stringWithFormat:@"A %@ can't be made here.", typeName] }];
        return NO;
    }
    UDDeclBase *decl = [NSEntityDescription insertNewObjectForEntityForName:entityName inManagedObjectContext:context];
    decl.name = name;
    if (fileName.length > 0) {
        NSFetchRequest *request = [NSFetchRequest fetchRequestWithEntityName:@"DeclFile"];
        request.predicate = [NSPredicate predicateWithFormat:@"fileName ==[c] %@", fileName];
        NSManagedObject *file = [[context executeFetchRequest:request error:NULL] firstObject];
        if (!file) {
            file = [NSEntityDescription insertNewObjectForEntityForName:@"DeclFile" inManagedObjectContext:context];
            [file setValue:fileName forKey:@"fileName"];
        }
        [decl setValue:file forKey:@"sourceFile"];
    }
    return [context save:error];
}

/// The made decl: the tree read again, it in its tab.
- (void)_show:(NSString *)typeName name:(NSString *)name {
    [_project reloadTree];
    [_project.workbench showURL:[UQProject URLOfDeclType:typeName name:name]];
}

- (void)_present:(NSError *)error {
    [[NSAlert alertWithError:error] runModal];
}

/// DialogDeclNew's type, name and file; the decl starts from its type's
/// default definition, in that file (a new one, or one the decls are in).
- (IBAction)newDecl:(id)sender {
    UDNewDeclWindowController *dialog = [[UDNewDeclWindowController alloc] initWithDeclManager:self._workspace.declManager typeName:nil];
    if ([dialog runModal] != NSModalResponseOK) return;
    NSError *error = nil;
    if (![self createDeclOfTypeName:dialog.typeName named:dialog.declName fileName:dialog.fileName error:&error]) {
        [self _present:error];
        return;
    }
    [self _show:dialog.typeName name:dialog.declName];
}

- (IBAction)newPDA:(id)sender {
    [self _newDeclOfTypeName:@"pda" title:@"New PDA" fileName:@"newpdas/<name>.pda"];
}

- (IBAction)newSkin:(id)sender {
    [self _newDeclOfTypeName:@"skin" title:@"New Skin" fileName:@"skins/<name>.skin"];
}

/// A decl of its own name, in a file of its own (the type's folder, where
/// the store puts a new decl).
- (void)_newDeclOfTypeName:(NSString *)typeName title:(NSString *)title fileName:(NSString *)fileName {
    idDeclManager *declManager = self._workspace.declManager;
    declType_t type = [declManager declTypeFromName:typeName];
    NSString *value = [declManager newName:type base:[typeName stringByAppendingString:@"_"]];
    while (YES) {
        NSString *entered = [UDTextPromptPanel runModalPromptWithTitle:title
            message:[NSString stringWithFormat:@"It gets a file of its own, %@, written when it is saved.", fileName]
            initialValue:value okButtonTitle:@"Create"];
        if (!entered) return;
        value = entered;
        NSString *name = [entered stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!name.length) continue;
        if ([declManager findDeclWithoutParsing:type name:name makeDefault:NO]) {
            NSAlert *taken = [[NSAlert alloc] init];
            taken.messageText = @"Name already in use";
            taken.informativeText = [NSString stringWithFormat:@"A %@ decl named “%@” already exists. Choose a different name.", typeName, name];
            [taken runModal];
            continue;
        }
        NSError *error = nil;
        if (![self createDeclOfTypeName:typeName named:name fileName:nil error:&error]) {
            [self _present:error];
            return;
        }
        [self _show:typeName name:name];
        return;
    }
}

// ---------------------------------------------------------------------------
// MARK: - Test Declaration (DialogDeclEditor's)
// ---------------------------------------------------------------------------

/// The front document, when it is one of the project's decls: its type and
/// name through *typeName and *name.
- (nullable UDCodeDocument *)_declDocument:(NSString **)typeName name:(NSString **)name {
    UDCodeDocument *document = _project.workbench.selectedDocument;
    NSString *path = nil;
    if (![UQProject parseURL:document.URL typeName:typeName name:name path:&path] || path) return nil;
    return document;
}

- (NSArray<UDDiagnosticItem *> *)problemsOfDeclDocument:(UDCodeDocument *)document {
    NSString *typeName = nil, *name = nil;
    [UQProject parseURL:document.URL typeName:&typeName name:&name path:NULL];
    // the custom document's text is its objects' now; a text document's, its text
    NSString *text = [document.customDocument respondsToSelector:@selector(textOfDocument)]
        ? [document.customDocument textOfDocument] : [document.textModel getValue];
    // TestDecl's braces, and the lexer as the decl manager has it; then, as
    // OnBnClickedTest has the decl parse its new text, the type's parser
    NSMutableArray<UDDeclTextProblem *> *problems =
        [[UDDeclTextChecker problemsInDeclText:text ?: @"" fileSystem:self._workspace.fileSystem] mutableCopy];
    BOOL bracesHold = YES;
    for (UDDeclTextProblem *problem in problems) {
        if (problem.isError) bracesHold = NO;
    }
    NSManagedObjectModel *model = self._workspace.declStoreCoordinator.managedObjectModel;
    NSString *entityName = typeName && model ? [UDDeclBase ud_entityNameForDeclTypeName:typeName inModel:model] : nil;
    NSEntityDescription *entity = entityName ? [model.entitiesByName objectForKey:entityName] : nil;
    Class declClass = entity ? NSClassFromString(entity.managedObjectClassName) : Nil;
    if (bracesHold && [declClass isSubclassOfClass:[UDDeclBase class]] && name) {
        [problems addObjectsFromArray:[declClass ud_problemsParsingText:text name:name declManager:self._workspace.declManager]];
    }
    NSMutableArray<UDDiagnosticItem *> *items = [NSMutableArray array];
    for (UDDeclTextProblem *problem in problems) {
        [items addObject:[[UDDiagnosticItem alloc] initWithLine:problem.line column:0 message:problem.message
                                                       severity:problem.isError ? UDDiagnosticSeverityError : UDDiagnosticSeverityWarning
                                                         source:UQDiagnosticSourceDeclTest]];
    }
    return items;
}

- (IBAction)testDecl:(id)sender {
    UDCodeDocument *document = [self _declDocument:NULL name:NULL];
    if (!document) {
        NSBeep();
        return;
    }
    [document.diagnosticStore setDiagnostics:[self problemsOfDeclDocument:document] forSource:UQDiagnosticSourceDeclTest];
    // until its next edit, which takes what it found away
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center removeObserver:self name:UDCodeDocumentTextDidChangeNotification object:document];
    [center addObserver:self selector:@selector(_testedDocumentDidChange:) name:UDCodeDocumentTextDidChangeNotification object:document];
}

- (void)_testedDocumentDidChange:(NSNotification *)note {
    UDCodeDocument *document = note.object;
    [document.diagnosticStore clearSource:UQDiagnosticSourceDeclTest];
    [document.diagnosticStore clearSource:UQDiagnosticSourceCompile];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:UDCodeDocumentTextDidChangeNotification object:document];
}

// ---------------------------------------------------------------------------
// MARK: - Compile Script (IBIze's)
// ---------------------------------------------------------------------------

/// The front document, when it is a Jedi Academy script's source or a
/// compiled script: its path in the game through *path.
- (nullable UDCodeDocument *)_scriptDocument:(NSString **)path {
    UDCodeDocument *document = _project.workbench.selectedDocument;
    NSString *gamePath = nil;
    if (![UQProject parseURL:document.URL typeName:NULL name:NULL path:&gamePath] || !gamePath) return nil;
    NSString *format = [UQFileFormat formatOfPath:gamePath inWorkspace:self._workspace].name;
    if (!([format isEqualToString:@"jka.icarus"] || [format isEqualToString:@"jka.ibi"])) return nil;
    if (path) *path = gamePath;
    return document;
}

- (NSArray<UDDiagnosticItem *> *)compileScriptDocument:(UDCodeDocument *)document error:(NSError **)error {
    NSString *path = nil;
    [UQProject parseURL:document.URL typeName:NULL name:NULL path:&path];
    NSString *text = [document.textModel getValue] ?: @"";
    NSData *source = [text dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES];
    UDIcarusCompilation *compilation = nil;
    if ([UDIcarusScript isCompiledPath:path]) {
        // a compiled script's text: the document saved where it compiles,
        // which writes its .IBI (the project's) and leaves it unmodified
        compilation = [UDIcarusScript compileText:source];
        if (compilation.data && ![document saveToURL:document.URL error:error]) return nil;
    } else {
        compilation = [_project compileScriptText:text atPath:path error:error];
        if (!compilation) return nil;
    }
    NSMutableArray<UDDiagnosticItem *> *items = [NSMutableArray array];
    for (UDConfigProblem *problem in compilation.problems) {
        [items addObject:[[UDDiagnosticItem alloc] initWithLine:[problem lineIn:source] column:0 message:problem.message
                                                       severity:problem.isError ? UDDiagnosticSeverityError : UDDiagnosticSeverityWarning
                                                         source:UQDiagnosticSourceCompile]];
    }
    return items;
}

- (IBAction)compileScript:(id)sender {
    UDCodeDocument *document = [self _scriptDocument:NULL];
    if (!document) {
        NSBeep();
        return;
    }
    NSError *error = nil;
    NSArray<UDDiagnosticItem *> *problems = [self compileScriptDocument:document error:&error];
    if (!problems) {
        [self _present:error];
        return;
    }
    [document.diagnosticStore setDiagnostics:problems forSource:UQDiagnosticSourceCompile];
    if (problems.count == 0) [_project reloadTree];
    // until its next edit, which takes what IBIze said away
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center removeObserver:self name:UDCodeDocumentTextDidChangeNotification object:document];
    [center addObserver:self selector:@selector(_testedDocumentDidChange:) name:UDCodeDocumentTextDidChangeNotification object:document];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (IBAction)showWorkspaceSettings:(id)sender {
    if (_settings) {
        [_settings showWindow:nil];
        return;
    }
    NSBundle *bundle = [NSBundle bundleForClass:[UQCommands class]];
    // its XIB from this bundle, it the XIB's owner
    UDWorkspaceSettingsWindowController *settings = [UDWorkspaceSettingsWindowController alloc];
    _settings = [settings initWithWindowNibPath:[bundle pathForResource:@"UDWorkspaceSettings" ofType:@"nib"]
                                                    ?: [bundle pathForResource:@"UDWorkspaceSettings" ofType:@"xib"]
                                          owner:settings];
    _settings.workspace = self._workspace;
    _settings.target = self;
    _settings.action = @selector(_settingsDidFinish:);
    [_settings showWindow:nil];
}

- (void)_settingsDidFinish:(UDWorkspaceSettingsWindowController *)settings {
    _settings = nil;
    if (settings.result != NSModalResponseOK) return;
    NSError *error = nil;
    if (![_project applySettings:settings.scratchWorkspace.dictionaryRepresentation error:&error]) [self _present:error];
}

// ---------------------------------------------------------------------------
// MARK: - New Quarry Workspace (a folder's)
// ---------------------------------------------------------------------------

- (BOOL)writeNewWorkspaceWithSettings:(NSDictionary *)settings error:(NSError **)error {
    NSArray *names = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:_folder.path error:NULL];
    if ([[names valueForKey:@"pathExtension"] containsObject:@"qworkspace"]) {
        if (error) *error = [NSError errorWithDomain:@"UQCommandsErrorDomain" code:2 userInfo:@{
            NSLocalizedDescriptionKey: @"The folder has a Quarry workspace already." }];
        return NO;
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:settings options:NSJSONWritingPrettyPrinted error:error];
    NSURL *file = [_folder URLByAppendingPathComponent:[_folder.lastPathComponent stringByAppendingPathExtension:@"qworkspace"]];
    return data && [data writeToURL:file options:NSDataWritingAtomic error:error];
}

- (IBAction)newWorkspace:(id)sender {
    if (_settings) {
        [_settings showWindow:nil];
        return;
    }
    NSBundle *bundle = [NSBundle bundleForClass:[UQCommands class]];
    UDWorkspaceSettingsWindowController *settings = [UDWorkspaceSettingsWindowController alloc];
    _settings = [settings initWithWindowNibPath:[bundle pathForResource:@"UDWorkspaceSettings" ofType:@"nib"]
                                                    ?: [bundle pathForResource:@"UDWorkspaceSettings" ofType:@"xib"]
                                          owner:settings];
    _settings.profileFolder = _folder.path;     // a mod's profile file's
    _settings.target = self;
    _settings.action = @selector(_newWorkspaceDidFinish:);
    [_settings showWindow:nil];
}

- (void)_newWorkspaceDidFinish:(UDWorkspaceSettingsWindowController *)settings {
    _settings = nil;
    if (settings.result != NSModalResponseOK) return;
    NSError *error = nil;
    if (![self writeNewWorkspaceWithSettings:settings.scratchWorkspace.dictionaryRepresentation error:&error]) {
        [self _present:error];
        return;
    }
    // its navigator and its game come with the window, as a project's do
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"The folder is a Quarry workspace now.";
    alert.informativeText = @"Open the folder again (File > Open Folder…) to browse its decls.";
    [alert runModal];
}

- (IBAction)findInDecls:(id)sender {
    if (!_find) _find = [[UQFindViewController alloc] initWithProject:_project];
    [_project.workbench showBottomAreaViewController:_find title:@"Find in Decls" extension:_extension];
    [_find.view.window makeFirstResponder:_find.searchField];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item {
    SEL action = item.action;
    if (sel_isEqual(action, @selector(newWorkspace:))) return _folder != nil;
    if (sel_isEqual(action, @selector(testDecl:))) return [self _declDocument:NULL name:NULL] != nil;
    if (sel_isEqual(action, @selector(compileScript:))) return [self _scriptDocument:NULL] != nil;
    return self._workspace != nil;
}

@end
