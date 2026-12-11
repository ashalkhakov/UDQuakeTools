/*---------------------------------------------------------------------------------------------
 *  UQProject.m
 *--------------------------------------------------------------------------------------------*/

#import "UQProject.h"
#import "UDWolfScriptLanguage.h"
#import "UDExtSource.h"
#import "UDIcarusScript.h"
#import "UDGameWorkspace.h"
#import "UDWorkspaceManager.h"
#import "UDPathTree.h"
#import "UDDeclItem.h"
#import "UDFileItem.h"
#import "UDBaseEditorViewController.h"
#import "idDeclManager.h"
#import "idFileSystem.h"
#import "idStr.h"

NSNotificationName const UQProjectDidStartNotification = @"UQProjectDidStartNotification";

static NSString *const UQScheme = @"quarry";
static NSString *const UQFileRoot = @"file";

static NSError *UQError(NSString *message) {
    return [NSError errorWithDomain:@"UQProjectErrorDomain" code:1 userInfo:@{ NSLocalizedDescriptionKey: message }];
}

/// A game starting reads its paks on a thread of its own; two at once share
/// its parsers' tables, so they start one after the other.
static NSMutableArray<UQProject *> *UQStarting;

@implementation UQProject {
    NSMutableArray<void (^)(UDGameWorkspace *)> *_waiting;
    BOOL _started;
    UDGameWorkspace *_starting;
    UDPathTree *_tree;          // every decl, script and GUI
    UDPathTree *_shown;         // what the filter leaves of it; nil: all of it
    NSString *_filter;
    NSMutableSet<NSString *> *_crlfPaths;   // the game files read with \r\n: written back with it
}

- (instancetype)initWithFolder:(NSURL *)folder workbench:(id<UDWorkbench>)workbench {
    if (!(self = [super init])) return nil;
    _folder = [folder copy];
    _workbench = workbench;
    _waiting = [NSMutableArray array];
    _tree = [[UDPathTree alloc] init];
    _filter = @"";
    _crlfPaths = [NSMutableSet set];
    NSArray *names = [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder.path error:NULL]
                         sortedArrayUsingSelector:@selector(compare:)];
    for (NSString *name in names) {
        if ([name.pathExtension isEqualToString:@"qworkspace"]) {
            _workspaceFileURL = [folder URLByAppendingPathComponent:name];
            break;
        }
    }
    [self _start];
    return self;
}

// ---------------------------------------------------------------------------
// MARK: - Its game
// ---------------------------------------------------------------------------

- (void)_start {
    NSError *error = nil;
    NSData *data = _workspaceFileURL ? [NSData dataWithContentsOfURL:_workspaceFileURL options:0 error:&error] : nil;
    NSDictionary *settings = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:&error] : nil;
    if (![settings isKindOfClass:[NSDictionary class]]) {
        [self _didFail:error ?: UQError(_workspaceFileURL ? @"Its .qworkspace isn't a Quarry workspace's settings."
                                                          : @"The folder has no .qworkspace.")];
        return;
    }
    _starting = [[UDGameWorkspace alloc] initWithDictionary:settings rootDirectory:settings[@"fs_basepath"]];
    if (!UQStarting) UQStarting = [NSMutableArray array];
    [UQStarting addObject:self];
    if (UQStarting.count == 1) [_starting startupInBackgroundWithTarget:self action:@selector(_didStart:)];
}

- (void)_didStart:(UDGameWorkspace *)workspace {
    [UQStarting removeObject:self];
    UQProject *next = UQStarting.firstObject;
    if (next) [next->_starting startupInBackgroundWithTarget:next action:@selector(_didStart:)];
    if (workspace.startupError) {
        [self _didFail:workspace.startupError];
        return;
    }
    _workspace = workspace;
    _starting = nil;
    [[UDWorkspaceManager sharedManager] registerWorkspace:workspace];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_toolSettingsDidChange:)
                                                 name:UDWorkspaceToolSettingsDidChangeNotification object:workspace];
    [self _readTree];
    _started = YES;
    [_treeView refresh];
    [[NSNotificationCenter defaultCenter] postNotificationName:UQProjectDidStartNotification object:self];
    NSArray *waiting = [_waiting copy];
    [_waiting removeAllObjects];
    for (void (^block)(UDGameWorkspace *) in waiting) block(workspace);
}

/// A tool's settings (the GUI editor's grid, the debugger's port): kept in
/// its .qworkspace at once, as Quarry's workspace document saved them.
- (void)_toolSettingsDidChange:(NSNotification *)note {
    NSData *data = _workspaceFileURL ? [NSData dataWithContentsOfURL:_workspaceFileURL] : nil;
    NSMutableDictionary *settings = [(data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil) mutableCopy];
    if (![settings isKindOfClass:[NSMutableDictionary class]]) return;
    settings[@"tools"] = _workspace.dictionaryRepresentation[@"tools"] ?: @{};
    [[NSJSONSerialization dataWithJSONObject:settings options:NSJSONWritingPrettyPrinted error:NULL]
        writeToURL:_workspaceFileURL atomically:YES];
}

- (void)_didFail:(NSError *)error {
    _startupError = error;
    _starting = nil;
    _started = YES;
    NSLog(@"Quarry: %@ not started: %@", _workspaceFileURL.lastPathComponent ?: _folder.lastPathComponent, error.localizedDescription);
    [_treeView refresh];
    [[NSNotificationCenter defaultCenter] postNotificationName:UQProjectDidStartNotification object:self];
    NSArray *waiting = [_waiting copy];
    [_waiting removeAllObjects];
    for (void (^block)(UDGameWorkspace *) in waiting) block(nil);
}

- (BOOL)applySettings:(NSDictionary *)settings error:(NSError **)error {
    NSData *data = [NSJSONSerialization dataWithJSONObject:settings options:NSJSONWritingPrettyPrinted error:error];
    if (!data || !_workspaceFileURL || ![data writeToURL:_workspaceFileURL options:NSDataWritingAtomic error:error]) {
        if (error && !*error) *error = UQError(@"The folder has no .qworkspace to write.");
        return NO;
    }
    // still starting: once it has, again
    if (!_started) {
        __weak UQProject *weakSelf = self;
        [self whenStarted:^(UDGameWorkspace *workspace) { [weakSelf applySettings:settings error:NULL]; }];
        return YES;
    }
    if (_workspace) {
        [[NSNotificationCenter defaultCenter] removeObserver:self name:UDWorkspaceToolSettingsDidChangeNotification object:_workspace];
        [[UDWorkspaceManager sharedManager] closeWorkspace:_workspace];
    }
    _workspace = nil;
    _startupError = nil;
    _started = NO;
    [_tree deleteAllItems];
    _shown = nil;
    [_treeView refresh];
    [self _start];
    return YES;
}

- (void)whenStarted:(void (^)(UDGameWorkspace *))block {
    if (_started) block(_workspace);
    else [_waiting addObject:[block copy]];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    if (_workspace) {
        [[UDWorkspaceManager sharedManager] closeWorkspace:_workspace];
    }
}

// ---------------------------------------------------------------------------
// MARK: - URLs
// ---------------------------------------------------------------------------

/// quarry:<path>, its path's characters escaped as a URL's path's.
static NSURL *UQURLOfPath(NSString *path) {
    NSString *escaped = [path stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
    return [NSURL URLWithString:[NSString stringWithFormat:@"%@:%@", UQScheme, escaped]];
}

+ (NSURL *)URLOfDeclType:(NSString *)typeName name:(NSString *)name {
    return UQURLOfPath([NSString stringWithFormat:@"/%@/%@", typeName, name]);
}

+ (NSURL *)URLOfGamePath:(NSString *)path {
    return UQURLOfPath([NSString stringWithFormat:@"/%@/%@", UQFileRoot, path]);
}

+ (BOOL)parseURL:(NSURL *)url typeName:(NSString **)typeName name:(NSString **)name path:(NSString **)path {
    if (typeName) *typeName = nil;
    if (name) *name = nil;
    if (path) *path = nil;
    if (![url.scheme.lowercaseString isEqualToString:UQScheme]) return NO;
    NSString *full = url.path;
    if (![full hasPrefix:@"/"]) return NO;
    NSRange slash = [full rangeOfString:@"/" options:0 range:NSMakeRange(1, full.length - 1)];
    if (slash.location == NSNotFound || NSMaxRange(slash) >= full.length) return NO;
    NSString *root = [full substringWithRange:NSMakeRange(1, slash.location - 1)];
    NSString *rest = [full substringFromIndex:NSMaxRange(slash)];
    if ([root isEqualToString:UQFileRoot]) {
        if (path) *path = rest;
    } else {
        if (typeName) *typeName = root;
        if (name) *name = rest;
    }
    return YES;
}

// ---------------------------------------------------------------------------
// MARK: - Reading and writing (UDFileSystemProvider)
// ---------------------------------------------------------------------------

/// A file's text as an editor has it, its line ends \n.
static NSString *UQEditorText(NSString *text) {
    NSString *lf = [text stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
    return [lf stringByReplacingOccurrencesOfString:@"\r" withString:@"\n"];
}

- (nullable idDeclBase *)_declOfType:(NSString *)typeName name:(NSString *)name error:(NSError **)error {
    idDeclManager *decls = _workspace.declManager;
    declType_t type = [decls declTypeFromName:typeName];
    idDeclBase *decl = (int)type >= 0 && (int)type < [decls numDeclTypes] ? [decls declByName:name type:type forceParse:YES error:error] : nil;
    if (!decl && error && !*error) *error = UQError([NSString stringWithFormat:@"There is no %@ %@.", typeName, name]);
    return decl;
}

/// Whether @a path is a Jedi Academy ICARUS script's source (scripts/…/*.txt).
- (BOOL)_isScriptSource:(NSString *)path {
    return _workspace.game == UDGameTypeJediAcademy && [UDIcarusScript isSourcePath:path];
}

/// Whether @a path is a Jedi Academy compiled ICARUS script (*.IBI).
- (BOOL)_isCompiledScript:(NSString *)path {
    return _workspace.game == UDGameTypeJediAcademy && [UDIcarusScript isCompiledPath:path];
}

- (UDIcarusCompilation *)compileScriptText:(NSString *)text atPath:(NSString *)path error:(NSError **)error {
    NSData *source = [text dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES];
    UDIcarusCompilation *compilation = [UDIcarusScript compileText:source];
    if (compilation.data) {
        NSString *compiled = [UDIcarusScript compiledPathOfSource:path];
        if ([_workspace.fileSystem writeFile:compiled buffer:compilation.data.bytes size:(int)compilation.data.length
                                    basePath:nil error:error] < 0) {
            return nil;
        }
    }
    return compilation;
}

- (NSData *)contentsOfURL:(NSURL *)url error:(NSError **)error {
    NSString *typeName, *name, *path;
    if (![UQProject parseURL:url typeName:&typeName name:&name path:&path]) {
        if (error) *error = UQError([NSString stringWithFormat:@"%@ is no Quarry URL.", url.absoluteString]);
        return nil;
    }
    if (!_workspace) {
        if (error) *error = _startupError ?: UQError(@"The game hasn't started yet.");
        return nil;
    }
    if (path) {
        void *buffer = NULL;
        NSError *failure = nil;
        int length = [_workspace.fileSystem readFile:path buffer:&buffer timestamp:NULL error:&failure];
        if (length < 0 || failure) {
            if (error) *error = failure ?: UQError([NSString stringWithFormat:@"There is no %@ in the game.", path]);
            return nil;
        }
        // a compiled ICARUS script: the source UDIcarus makes of it
        if ([self _isCompiledScript:path]) {
            NSData *compiled = [NSData dataWithBytes:buffer length:(NSUInteger)length];
            if (buffer) [_workspace.fileSystem freeFile:buffer error:nil];
            NSString *problem = nil;
            NSString *source = [UDIcarusScript sourceOfData:compiled problem:&problem];
            if (!source) {
                if (error) *error = UQError([NSString stringWithFormat:@"%@ can't be opened. %@", path.lastPathComponent, problem]);
                return nil;
            }
            return [source dataUsingEncoding:NSUTF8StringEncoding];
        }
        NSString *text = length ? [[NSString alloc] initWithBytes:buffer length:(NSUInteger)length encoding:NSUTF8StringEncoding] : @"";
        if (buffer) [_workspace.fileSystem freeFile:buffer error:nil];
        // one line ending in the editor; the file's own (Doom 3's \r\n) when it is saved
        if ([text rangeOfString:@"\r\n"].location != NSNotFound) [_crlfPaths addObject:path.lowercaseString];
        else [_crlfPaths removeObject:path.lowercaseString];
        return [UQEditorText(text ?: @"") dataUsingEncoding:NSUTF8StringEncoding];
    }
    idDeclBase *decl = [self _declOfType:typeName name:name error:error];
    if (!decl) return nil;
    NSMutableData *text = [NSMutableData data];
    [decl text:text];
    NSString *string = [[NSString alloc] initWithData:text encoding:NSUTF8StringEncoding] ?: @"";
    NSString *key = [url.path lowercaseString];
    if ([string rangeOfString:@"\r\n"].location != NSNotFound) [_crlfPaths addObject:key];
    else [_crlfPaths removeObject:key];
    return [UQEditorText(string) dataUsingEncoding:NSUTF8StringEncoding];
}

- (BOOL)writeContents:(NSData *)data toURL:(NSURL *)url error:(NSError **)error {
    NSString *typeName, *name, *path;
    if (![UQProject parseURL:url typeName:&typeName name:&name path:&path] || !_workspace) {
        if (error) *error = _startupError ?: UQError([NSString stringWithFormat:@"%@ can't be saved.", url.absoluteString]);
        return NO;
    }
    if (path && [self _isCompiledScript:path]) {
        // a compiled script is saved as IBIze compiles its source, or not at all
        NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
        NSData *source = [text dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES];
        UDIcarusCompilation *compilation = [UDIcarusScript compileText:source];
        if (!compilation.data) {
            UDConfigProblem *problem = compilation.problems.firstObject;
            if (error) *error = UQError([NSString stringWithFormat:@"%@ doesn't compile: line %d: %@", path.lastPathComponent,
                                         problem ? [problem lineIn:source] : 0, problem.message ?: @"IBIze stops"]);
            return NO;
        }
        return [_workspace.fileSystem writeFile:path buffer:compilation.data.bytes size:(int)compilation.data.length
                                       basePath:nil error:error] >= 0;
    }
    if (path) {
        // into the savepath, the mod's folder (the paks are never written), with its own line ending
        if ([_crlfPaths containsObject:path.lowercaseString]) {
            NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
            data = [[text stringByReplacingOccurrencesOfString:@"\n" withString:@"\r\n"] dataUsingEncoding:NSUTF8StringEncoding];
        }
        if ([_workspace.fileSystem writeFile:path buffer:data.bytes size:(int)data.length basePath:nil error:error] < 0) return NO;
        // a script's source: its .IBI beside it, where it compiles (its
        // problems are the language server's)
        if ([self _isScriptSource:path]) {
            NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
            if (![self compileScriptText:text atPath:path error:error]) return NO;
        }
        return YES;
    }
    idDeclBase *decl = [self _declOfType:typeName name:name error:error];
    if (!decl) return NO;
    if ([_crlfPaths containsObject:[url.path lowercaseString]]) {
        NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
        data = [[text stringByReplacingOccurrencesOfString:@"\n" withString:@"\r\n"] dataUsingEncoding:NSUTF8StringEncoding];
    }
    [decl setText:[data mutableCopy]];
    if (![decl replaceSourceFileText:error]) return NO;
    [decl invalidate];
    return YES;
}

- (NSString *)languageModeOfURL:(NSURL *)url {
    NSString *typeName, *path;
    [UQProject parseURL:url typeName:&typeName name:NULL path:&path];
    NSString *extension = path.pathExtension.lowercaseString;
    // RTCW's maps' .ai and .script are its own (UDWolfScripts), its other
    // .script (animations/*.script) none of a mode's; elsewhere .script is idScript
    if (path && _workspace.game == UDGameTypeRTCW && ([extension isEqualToString:@"ai"] || [extension isEqualToString:@"script"])) {
        return [UDWolfScriptLanguage languageOfPath:path] ? @"wolfscript" : @"plaintext";
    }
    if ([extension isEqualToString:@"script"]) return @"idscript";
    // Jedi Academy's effects (UDEffects), its ext_data and siege files
    // (UDExtData), its ICARUS scripts (UDIcarus)
    if ([extension isEqualToString:@"efx"]) return @"efx";
    if (path && _workspace.game == UDGameTypeJediAcademy && [UDExtSource isSourcePath:path]) return @"extdata";
    if (path && ([self _isScriptSource:path] || [self _isCompiledScript:path])) return @"icarus";
    if (path) return [[UDLanguageModeRegistry sharedRegistry] modeForFileURL:[NSURL fileURLWithPath:path]].identifier;
    if (!typeName) return @"iddecl";
    return [UDBaseEditorViewController languageForDeclType:[_workspace.declManager declTypeFromName:typeName]];
}

- (NSString *)displayNameOfURL:(NSURL *)url {
    NSString *typeName, *name, *path;
    [UQProject parseURL:url typeName:&typeName name:&name path:&path];
    return path ? path.lastPathComponent : name.lastPathComponent ?: url.lastPathComponent;
}

// ---------------------------------------------------------------------------
// MARK: - The tree (UDTreeDataProvider)
// ---------------------------------------------------------------------------

+ (NSArray<NSArray<NSString *> *> *)listedFilesOfGame:(UDGameType)game {
    switch (game) {
        case UDGameTypeQuake3:
            // Team Arena's menus, a player model's animation.cfg and skins, the arenas
            return @[ @[ @"ui", @".menu" ], @[ @"models/players", @".cfg", @"animation.cfg" ], @[ @"models/players", @".skin" ],
                      @[ @"scripts", @".arena" ], @[ @"scripts", @".txt", @"arenas.txt" ] ];
        case UDGameTypeRTCW:
            // the menus (single player's, multiplayer's), a map's AI
            // characters' and entities' scripts
            return @[ @[ @"ui", @".menu" ], @[ @"ui_mp", @".menu" ], @[ @"maps", @".ai" ], @[ @"maps", @".script" ] ];
        case UDGameTypeJediAcademy:
            // the menus (multiplayer's in ui/jamp), the effects, ext_data's
            // NPCs, sabers, vehicles and their weapons, single player's
            // weapons and items, the siege classes, teams and maps, and the
            // ICARUS scripts (their sources, and those compiled alone)
            return @[ @[ @"ui", @".menu" ], @[ @"effects", @".efx" ],
                      @[ @"ext_data/npcs", @".npc" ], @[ @"ext_data/sabers", @".sab" ],
                      @[ @"ext_data/vehicles", @".veh" ], @[ @"ext_data/vehicles/weapons", @".vwp" ],
                      @[ @"ext_data", @".dat", @"weapons.dat" ], @[ @"ext_data", @".dat", @"items.dat" ],
                      @[ @"ext_data/Siege/Classes", @".scl" ], @[ @"ext_data/Siege/Teams", @".team" ],
                      @[ @"maps", @".siege" ], @[ @"scripts", @".txt" ], @[ @"scripts", @".ibi" ] ];
        default:
            return @[ @[ @"script", @".script" ], @[ @"guis", @".gui" ] ];
    }
}

- (void)_readTree {
    [_tree deleteAllItems];
    idDeclManager *decls = _workspace.declManager;
    for (int i = 0; i < [decls numDeclTypes]; i++) {
        declType_t type = (declType_t)i;
        NSString *typeName = [decls declNameFromType:type];
        NSMutableArray<idDeclBase *> *found = [NSMutableArray array];
        for (idDeclBase *decl in [decls declsOfType:type forceParse:NO]) [found addObject:decl];
        [found sortUsingComparator:^NSComparisonResult(idDeclBase *a, idDeclBase *b) {
            return [[a name] caseInsensitiveCompare:[b name]];
        }];
        for (idDeclBase *decl in found) {
            NSString *path = [[typeName stringByAppendingString:@"/"] stringByAppendingString:decl.name];
            path = [[path stringByReplacingOccurrencesOfString:@"\\" withString:@"/"]
                       stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            [_tree addDeclToTree:path type:type declName:decl.name];
        }
    }
    for (NSArray *kind in [UQProject listedFilesOfGame:_workspace.game]) {
        idFileList *files = [_workspace.fileSystem listFilesTree:kind[0] extension:kind[1] sorted:YES inGameDir:nil error:nil];
        for (int i = 0; i < [files numFiles]; i++) {
            NSString *path = [[files fileByIndex:i] stringByReplacingOccurrencesOfString:@"\\" withString:@"/"];
            if (kind.count > 2 && [path.lastPathComponent caseInsensitiveCompare:kind[2]] != NSOrderedSame) continue;
            [_tree addFileToTree:path];
        }
        [_workspace.fileSystem freeFileList:files];
    }
    [self _applyFilter];
}

- (NSArray<UDWorkspaceItem *> *)itemsContainingText:(NSString *)query {
    NSMutableArray *found = [NSMutableArray array];
    if (!_workspace || !query.length) return found;
    UDGameWorkspace *workspace = _workspace;
    [UDDeclTreeWalker walkLeavesInTree:_tree usingBlock:^(UDWorkspaceItem *node, BOOL *stop) {
        if ([node matchesTextSearch:query inWorkspace:workspace]) [found addObject:node];
    }];
    return found;
}

- (NSURL *)URLOfItem:(UDWorkspaceItem *)node {
    if (node.kind == UDWorkspaceItemKindDecl) {
        UDDeclItem *decl = (UDDeclItem *)node;
        return [UQProject URLOfDeclType:[_workspace.declManager declNameFromType:decl.type] name:decl.declName];
    }
    return node.kind == UDWorkspaceItemKindFile ? [UQProject URLOfGamePath:node.path] : nil;
}

- (void)reloadTree {
    if (!_workspace) return;
    [self _readTree];
    [_treeView refresh];
}

/// What matches the filter (Quarry's: idStr_Filter's wildcards over a name).
- (void)_applyFilter {
    if (!_filter.length) {
        _shown = nil;
        return;
    }
    NSString *pattern = [_filter containsString:@"*"] || [_filter containsString:@"?"] ? _filter
                                                                                         : [NSString stringWithFormat:@"*%@*", _filter];
    _shown = [[UDPathTree alloc] init];
    [UDDeclTreeWalker filterTree:_tree intoTree:_shown withBlock:^BOOL(UDWorkspaceItem *node) {
        return idStr_Filter(pattern.UTF8String, node.name.UTF8String, NO);
    }];
}

- (NSArray *)treeView:(UDTreeViewController *)treeView childrenOfElement:(id)element {
    if (!element) {
        if (_startupError) return @[ _startupError ];
        if (!_workspace) return @[ @"Opening…" ];
        return [(_shown ?: _tree) topLevelNodes];
    }
    return [element isKindOfClass:[UDWorkspaceItem class]] ? [(UDWorkspaceItem *)element children] : @[];
}

- (UDTreeItem *)treeView:(UDTreeViewController *)treeView itemForElement:(id)element {
    if ([element isKindOfClass:[NSError class]]) {
        UDTreeItem *item = [UDTreeItem itemWithLabel:@"Not started"];
        item.toolTip = [(NSError *)element localizedDescription];
        item.detail = [(NSError *)element localizedDescription];
        return item;
    }
    if (![element isKindOfClass:[UDWorkspaceItem class]]) return [UDTreeItem itemWithLabel:[element description]];
    UDWorkspaceItem *node = element;
    UDTreeItem *item = [UDTreeItem itemWithLabel:node.name];
    if (node.kind == UDWorkspaceItemKindGroup) {
        item.collapsibleState = _shown ? UDTreeItemCollapsibleStateExpanded : UDTreeItemCollapsibleStateCollapsed;
        return item;
    }
    item.resourceURL = [self URLOfItem:node];
    item.toolTip = item.resourceURL.absoluteString;
    item.action = @selector(openResource:);
    return item;
}

- (id)treeView:(UDTreeViewController *)treeView parentOfElement:(id)element {
    UDWorkspaceItem *parent = [element isKindOfClass:[UDWorkspaceItem class]] ? [(UDWorkspaceItem *)element parent] : nil;
    return parent == (_shown ?: _tree).root ? nil : parent;
}

- (void)treeView:(UDTreeViewController *)treeView filterDidChange:(NSString *)filter {
    _filter = [filter copy] ?: @"";
    [self _applyFilter];
    [treeView refresh];
}

@end
