//
//  UQExtensionTests.m
//
//  UDCode's UDQuakeTools extension: a folder's .qworkspace is a Quarry
//  project, its game started; its tree, the decls by type and name, the
//  scripts and the GUIs, filtered with Quarry's wildcards; its quarry: URLs
//  a decl's or a game file's, read through the game and saved into its
//  savepath, the game's own files left as they are. On a made-up game:
//  loose files in a base folder of the test's own.
//

#import <XCTest/XCTest.h>
#import <AppKit/AppKit.h>
#import <UDCodeKit/UDCodeKit.h>
#import "UQExtension.h"
#import "UQProject.h"
#import "UDGameWorkspace.h"
#import "UDWorkspaceItem.h"
#import "UQDeclDocument.h"
#import "UQEditorHost.h"
#import "UDDeclDocument.h"
#import "UDDeclTable.h"
#import "UDMaterialEditorViewController.h"
#import "UDTableEditorViewController.h"
#import "UQSourceDocument.h"
#import "UDGuiEditorViewController.h"
#import "UDTextFileDocument.h"
#import "UQPakDocument.h"
#import "UDArchiveDocument.h"
#import "UDArchiveEditor.h"
#import "UDArchiveEntry.h"
#import "UDArchiveBrowserController.h"
#import "UDTextPreviewController.h"
#import "UDZipWriter.h"
#import "UQCommands.h"
#import "UQRunning.h"
#import "UQFileFormat.h"
#import "UQFindViewController.h"
#import "UDWorkspaceSettingsWindowController.h"
#import "UDNewDeclWindowController.h"
#import "UDTextPromptPanel.h"
#import <objc/runtime.h>

/// A window's side, as the extension asks it: its folder (its project's), what it shows.
@interface UQTestProject : NSObject
@property (nonatomic, copy) NSURL *folderURL;
@end
@implementation UQTestProject
@end

@interface UQTestWorkbench : NSObject
@property (nonatomic, strong) UQTestProject *project;
@property (nonatomic, strong) NSMutableArray<NSURL *> *shown;
@property (nonatomic, strong, nullable) UDCodeDocument *selectedDocument;
@end
@implementation UQTestWorkbench
- (instancetype)init { if ((self = [super init])) _shown = [NSMutableArray array]; return self; }
- (void)showURL:(NSURL *)url { [_shown addObject:url]; }
@end

@interface UQExtensionTests : XCTestCase
@end

@implementation UQExtensionTests {
    NSString *_root;        // the test's own: the game (base/), the mod's savepath (save/), the project
    NSString *_project;
    UQProject *_quarry;
    NSMutableArray<UQProject *> *_told;   // the projects that said they had started
}

static NSString *const UQMaterial =
    @"textures/test/wall\n{\n\tqer_editorimage textures/test/wall.tga\n\tdiffusemap textures/test/wall.tga\n}\n\n"
    @"textures/test/floor\n{\n\tdiffusemap textures/test/floor.tga\n}\n\n"
    @"table testtable { { 0, 0.5, 1 } }\n";

- (void)write:(NSString *)text to:(NSString *)relative {
    NSString *path = [_root stringByAppendingPathComponent:relative];
    [[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    [text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
}

- (NSString *)contentsOf:(NSString *)relative {
    return [NSString stringWithContentsOfFile:[_root stringByAppendingPathComponent:relative] encoding:NSUTF8StringEncoding error:NULL];
}

- (void)setUp {
    [super setUp];
    [NSApplication sharedApplication];
    _root = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [self write:UQMaterial to:@"game/base/materials/test.mtr"];
    [self write:@"void main() {\n}\n" to:@"game/base/script/doors.script"];
    [self write:@"windowDef Desktop\n{\n\trect 0, 0, 640, 480\n}\n" to:@"game/base/guis/test.gui"];
    [[NSFileManager defaultManager] createDirectoryAtPath:[_root stringByAppendingPathComponent:@"save"]
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    NSDictionary *settings = @{
        @"fs_basepath": [_root stringByAppendingPathComponent:@"game"],
        @"fs_savepath": [_root stringByAppendingPathComponent:@"save"],
        @"fs_homepath": [_root stringByAppendingPathComponent:@"save"],
        @"fs_cdpath": @"", @"fs_game": @"base", @"fs_game_base": @"", @"gamedir": @"base",
        @"pakFileExtension": @"pk4", @"fs_debug": @NO, @"fs_restrict": @NO, @"fs_copyfiles": @0,
        @"fs_caseSensitiveOS": @YES, @"decl_show": @0, @"com_SingleDeclFile": @NO,
        @"com_singleDeclFileName": @"", @"com_singleDeclFileWriteMode": @1,
    };
    _project = [_root stringByAppendingPathComponent:@"mod"];
    [[NSFileManager defaultManager] createDirectoryAtPath:_project withIntermediateDirectories:YES attributes:nil error:NULL];
    [[NSJSONSerialization dataWithJSONObject:settings options:0 error:NULL]
        writeToFile:[_project stringByAppendingPathComponent:@"mod.qworkspace"] atomically:YES];
}

- (void)tearDown {
    _quarry = nil;
    [[NSFileManager defaultManager] removeItemAtPath:_root error:NULL];
    [super tearDown];
}

/// The project of the test's folder, its game started.
- (UQProject *)startedProject {
    return [self startedProjectOfWorkbench:nil];
}

- (UQProject *)startedProjectOfWorkbench:(id)workbench {
    _quarry = [[UQProject alloc] initWithFolder:[NSURL fileURLWithPath:_project] workbench:workbench];
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:30];
    while (!_quarry.started && [until timeIntervalSinceNow] > 0) {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    XCTAssertTrue(_quarry.started);
    XCTAssertNotNil(_quarry.workspace, @"%@", _quarry.startupError);
    return _quarry;
}

/// The labels of @a element's children in the tree.
- (NSArray<NSString *> *)labelsUnder:(id)element of:(UQProject *)project {
    NSMutableArray *labels = [NSMutableArray array];
    for (id child in [project treeView:(id)nil childrenOfElement:element]) {
        [labels addObject:[project treeView:(id)nil itemForElement:child].label];
    }
    return labels;
}

- (id)child:(NSString *)label under:(id)element of:(UQProject *)project {
    for (id child in [project treeView:(id)nil childrenOfElement:element]) {
        if ([[project treeView:(id)nil itemForElement:child].label isEqualToString:label]) return child;
    }
    return nil;
}

// ---------------------------------------------------------------------------

- (void)testAURLIsADeclsOrAGameFiles {
    NSURL *decl = [UQProject URLOfDeclType:@"material" name:@"textures/test/a wall"];
    XCTAssertEqualObjects(decl.absoluteString, @"quarry:/material/textures/test/a%20wall");
    NSString *type, *name, *path;
    XCTAssertTrue([UQProject parseURL:decl typeName:&type name:&name path:&path]);
    XCTAssertEqualObjects(type, @"material");
    XCTAssertEqualObjects(name, @"textures/test/a wall");
    XCTAssertNil(path);

    NSURL *file = [UQProject URLOfGamePath:@"script/doors.script"];
    XCTAssertEqualObjects(file.absoluteString, @"quarry:/file/script/doors.script");
    XCTAssertTrue([UQProject parseURL:file typeName:&type name:&name path:&path]);
    XCTAssertEqualObjects(path, @"script/doors.script");
    XCTAssertNil(type);

    XCTAssertFalse([UQProject parseURL:[NSURL fileURLWithPath:@"/tmp/a"] typeName:NULL name:NULL path:NULL]);
    XCTAssertFalse([UQProject parseURL:[NSURL URLWithString:@"quarry:/material"] typeName:NULL name:NULL path:NULL]);
}

- (void)testAFolderWithoutAQWorkspaceSaysSo {
    [[NSFileManager defaultManager] removeItemAtPath:[_project stringByAppendingPathComponent:@"mod.qworkspace"] error:NULL];
    UQProject *project = [[UQProject alloc] initWithFolder:[NSURL fileURLWithPath:_project] workbench:nil];
    XCTAssertNil(project.workspaceFileURL);
    XCTAssertNotNil(project.startupError);
    XCTAssertEqualObjects([self labelsUnder:nil of:project], @[ @"Not started" ]);
}

- (void)_projectDidStart:(UQProject *)project {
    [_told addObject:project];
}

- (void)testThoseWaitingForTheGameAreToldOnceItHasStarted {
    _told = [NSMutableArray array];
    _quarry = [[UQProject alloc] initWithFolder:[NSURL fileURLWithPath:_project] workbench:nil];
    [_quarry whenStartedSendAction:@selector(_projectDidStart:) to:self];
    XCTAssertFalse(_quarry.started);
    XCTAssertEqual(_told.count, 0u, @"not before it has started");
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:30];
    while (!_told.count && [until timeIntervalSinceNow] > 0) {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    XCTAssertEqualObjects(_told, @[ _quarry ]);
    XCTAssertTrue(_quarry.started);
    XCTAssertNotNil(_quarry.workspace, @"%@", _quarry.startupError);
    [_quarry whenStartedSendAction:@selector(_projectDidStart:) to:self];
    XCTAssertEqual(_told.count, 2u, @"at once when it has");
}

- (void)testTheTreeIsTheDeclsScriptsAndGUIs {
    UQProject *project = [self startedProject];
    XCTAssertEqualObjects(project.workspaceFileURL.lastPathComponent, @"mod.qworkspace");
    NSArray *top = [self labelsUnder:nil of:project];
    for (NSString *expected in @[ @"material", @"script", @"guis" ]) {
        XCTAssertTrue([top containsObject:expected], @"%@ in %@", expected, top);
    }
    id material = [self child:@"material" under:nil of:project];
    UDTreeItem *materialItem = [project treeView:(id)nil itemForElement:material];
    XCTAssertEqual(materialItem.collapsibleState, UDTreeItemCollapsibleStateCollapsed);
    XCTAssertNil(materialItem.resourceURL, @"a type opens nothing");
    id textures = [self child:@"textures" under:material of:project];
    id test = [self child:@"test" under:textures of:project];
    XCTAssertEqualObjects([self labelsUnder:test of:project], (@[ @"floor", @"wall" ]), @"by name");

    UDTreeItem *wall = [project treeView:(id)nil itemForElement:[self child:@"wall" under:test of:project]];
    XCTAssertEqualObjects(wall.resourceURL, [UQProject URLOfDeclType:@"material" name:@"textures/test/wall"]);
    XCTAssertEqualObjects(NSStringFromSelector(wall.action), @"openResource:", @"VS Code's vscode.open");
    XCTAssertEqual([project treeView:(id)nil parentOfElement:[self child:@"wall" under:test of:project]], test);
    XCTAssertNil([project treeView:(id)nil parentOfElement:material]);

    id script = [self child:@"script" under:nil of:project];
    UDTreeItem *doors = [project treeView:(id)nil itemForElement:[self child:@"doors.script" under:script of:project]];
    XCTAssertEqualObjects(doors.resourceURL, [UQProject URLOfGamePath:@"script/doors.script"]);
}

- (void)testTheFilterTakesQuarrysWildcards {
    UQProject *project = [self startedProject];
    [project treeView:(id)nil filterDidChange:@"fl*"];
    NSArray *top = [self labelsUnder:nil of:project];
    XCTAssertEqualObjects(top, @[ @"material" ], @"only what has a match");
    id test = [self child:@"test" under:[self child:@"textures" under:[self child:@"material" under:nil of:project] of:project] of:project];
    XCTAssertEqualObjects([self labelsUnder:test of:project], @[ @"floor" ]);
    // no wildcard: anywhere in the name
    [project treeView:(id)nil filterDidChange:@"oor"];
    XCTAssertTrue([[self labelsUnder:nil of:project] containsObject:@"script"], @"doors.script");
    [project treeView:(id)nil filterDidChange:@""];
    XCTAssertTrue([[self labelsUnder:nil of:project] containsObject:@"guis"]);
}

- (void)testADeclIsReadAndSavedIntoTheSavepath {
    UQProject *project = [self startedProject];
    NSURL *wall = [UQProject URLOfDeclType:@"material" name:@"textures/test/wall"];
    NSError *error = nil;
    NSData *data = [project contentsOfURL:wall error:&error];
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    XCTAssertTrue([text containsString:@"textures/test/wall.tga"], @"%@ %@", text, error);
    XCTAssertFalse([text containsString:@"floor"], @"its own text, not its file's");
    XCTAssertEqualObjects([project languageModeOfURL:wall], @"iddecl");
    XCTAssertEqualObjects([project displayNameOfURL:wall], @"wall");

    NSString *edited = [text stringByReplacingOccurrencesOfString:@"wall.tga\n}" withString:@"wall.tga\n\tspecularmap textures/test/wall_s.tga\n}"];
    XCTAssertTrue([project writeContents:[edited dataUsingEncoding:NSUTF8StringEncoding] toURL:wall error:&error], @"%@", error);
    NSString *saved = [self contentsOf:@"save/base/materials/test.mtr"];
    XCTAssertTrue([saved containsString:@"wall_s.tga"], @"into the savepath: %@", saved);
    XCTAssertTrue([saved containsString:@"textures/test/floor"], @"the file's other decls kept");
    XCTAssertEqualObjects([self contentsOf:@"game/base/materials/test.mtr"], UQMaterial, @"the game's own file left as it is");
    // read again: as saved
    NSString *again = [[NSString alloc] initWithData:[project contentsOfURL:wall error:NULL] encoding:NSUTF8StringEncoding];
    XCTAssertTrue([again containsString:@"wall_s.tga"], @"%@", again);

    XCTAssertNil([project contentsOfURL:[UQProject URLOfDeclType:@"material" name:@"textures/none"] error:&error]);
    XCTAssertNotNil(error);
}

- (void)testAGameFileIsReadAndSavedIntoTheSavepath {
    UQProject *project = [self startedProject];
    NSURL *doors = [UQProject URLOfGamePath:@"script/doors.script"];
    XCTAssertEqualObjects([project languageModeOfURL:doors], @"idscript");
    XCTAssertEqualObjects([project displayNameOfURL:doors], @"doors.script");
    NSError *error = nil;
    NSString *text = [[NSString alloc] initWithData:[project contentsOfURL:doors error:&error] encoding:NSUTF8StringEncoding];
    XCTAssertEqualObjects(text, @"void main() {\n}\n", @"%@", error);
    XCTAssertTrue([project writeContents:[@"void main() {\n\tsys.wait(1);\n}\n" dataUsingEncoding:NSUTF8StringEncoding] toURL:doors error:&error], @"%@", error);
    XCTAssertEqualObjects([self contentsOf:@"save/base/script/doors.script"], @"void main() {\n\tsys.wait(1);\n}\n");
    XCTAssertEqualObjects([self contentsOf:@"game/base/script/doors.script"], @"void main() {\n}\n");
    XCTAssertNil([project contentsOfURL:[UQProject URLOfGamePath:@"script/none.script"] error:&error]);
}

/// RTCW's maps' .ai and .script are in its mode, whose server is
/// udscript-lsp's RTCW one; its other .script is none of a mode's.
- (void)testRTCWsMapScriptsAreInTheirOwnMode {
    [self write:@"player\n{\n}\n" to:@"game/main/maps/tower.ai"];
    [self write:@"lift\n{\n}\n" to:@"game/main/maps/tower.script"];
    [self write:@"STARTANIMS\nENDANIMS\n" to:@"game/main/animations/human/wolfanim.script"];
    NSDictionary *settings = @{
        @"game": @"rtcw", @"fs_basepath": [_root stringByAppendingPathComponent:@"game"],
        @"fs_savepath": [_root stringByAppendingPathComponent:@"save"], @"fs_homepath": [_root stringByAppendingPathComponent:@"save"],
        @"fs_cdpath": @"", @"fs_game": @"", @"fs_caseSensitiveOS": @YES,
    };
    [[NSJSONSerialization dataWithJSONObject:settings options:0 error:NULL]
        writeToFile:[_project stringByAppendingPathComponent:@"mod.qworkspace"] atomically:YES];
    UQProject *project = [self startedProject];
    XCTAssertEqualObjects([project languageModeOfURL:[UQProject URLOfGamePath:@"maps/tower.ai"]], @"wolfscript");
    XCTAssertEqualObjects([project languageModeOfURL:[UQProject URLOfGamePath:@"maps/tower.script"]], @"wolfscript");
    XCTAssertEqualObjects([project languageModeOfURL:[UQProject URLOfGamePath:@"animations/human/wolfanim.script"]], @"plaintext");

    UQExtension *extension = [[UQExtension alloc] init];
    [extension extensionDidLoad:[NSBundle bundleForClass:[UQExtension class]]];
    XCTAssertNotEqual([extension languageFuncForIdentifier:@"wolfscript"], NULL);
    NSArray<NSString *> *idScript = [extension languageServerCommandForIdentifier:@"idscript"];
    NSArray<NSString *> *rtcw = @[ @"--language", @"rtcw" ];
    NSArray<NSString *> *expected = idScript ? [idScript arrayByAddingObjectsFromArray:rtcw] : nil;
    XCTAssertEqualObjects([extension languageServerCommandForIdentifier:@"wolfscript"], expected, @"udscript-lsp, serving RTCW");
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:
        [[NSBundle bundleForClass:[UQExtension class]] pathForResource:@"LanguageInfo" ofType:@"plist"]];
    NSDictionary *mode = nil;
    for (NSDictionary *each in info[@"languageModes"]) {
        if ([each[@"identifier"] isEqualToString:@"wolfscript"]) mode = each;
    }
    XCTAssertEqualObjects(mode[@"fileExtensions"], @[ @"ai" ], @"a .script is idScript's, unless the project says");
    for (NSString *key in @[ @"highlightsQueryFile", @"outlineQueryFile" ]) {
        XCTAssertNotNil([[NSBundle bundleForClass:[UQExtension class]] pathForResource:[mode[key] stringByDeletingPathExtension] ofType:@"scm"],
                        @"%@ is in the bundle", mode[key]);
    }
}

/// Jedi Academy's effect files are in their mode, whose server is
/// udscript-lsp's effects one.
- (void)testEffectFilesAreInTheirOwnMode {
    UQExtension *extension = [[UQExtension alloc] init];
    [extension extensionDidLoad:[NSBundle bundleForClass:[UQExtension class]]];
    [self write:@"Particle\n{\n}\n" to:@"game/base/effects/env/campfire.efx"];
    UQProject *project = [self startedProject];
    XCTAssertEqualObjects([project languageModeOfURL:[UQProject URLOfGamePath:@"effects/env/campfire.efx"]], @"efx");

    XCTAssertNotEqual([extension languageFuncForIdentifier:@"efx"], NULL);
    NSArray<NSString *> *idScript = [extension languageServerCommandForIdentifier:@"idscript"];
    NSArray<NSString *> *expected = idScript ? [idScript arrayByAddingObjectsFromArray:@[ @"--language", @"efx" ]] : nil;
    XCTAssertEqualObjects([extension languageServerCommandForIdentifier:@"efx"], expected, @"udscript-lsp, serving effects");
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:
        [[NSBundle bundleForClass:[UQExtension class]] pathForResource:@"LanguageInfo" ofType:@"plist"]];
    NSDictionary *mode = nil;
    for (NSDictionary *each in info[@"languageModes"]) {
        if ([each[@"identifier"] isEqualToString:@"efx"]) mode = each;
    }
    XCTAssertEqualObjects(mode[@"fileExtensions"], @[ @"efx" ]);
    for (NSString *key in @[ @"highlightsQueryFile", @"outlineQueryFile" ]) {
        XCTAssertNotNil([[NSBundle bundleForClass:[UQExtension class]] pathForResource:[mode[key] stringByDeletingPathExtension] ofType:@"scm"],
                        @"%@ is in the bundle", mode[key]);
    }
}

/// Jedi Academy's ext_data and siege files are in their mode (in a Jedi
/// Academy project), whose server is udscript-lsp's ext_data one.
- (void)testExtDataFilesAreInTheirOwnMode {
    UQExtension *extension = [[UQExtension alloc] init];
    [extension extensionDidLoad:[NSBundle bundleForClass:[UQExtension class]]];
    [self write:@"ud_guard\n{\n}\n" to:@"game/base/ext_data/npcs/ud.npc"];
    [self makeTheProjectA:@"jka"];
    UQProject *project = [self startedProject];
    for (NSString *path in @[ @"ext_data/npcs/ud.npc", @"ext_data/sabers/ud.sab", @"ext_data/vehicles/ud.veh",
                              @"ext_data/vehicles/weapons/ud.vwp", @"ext_data/weapons.dat", @"ext_data/items.dat",
                              @"ext_data/Siege/Classes/ud.scl", @"ext_data/Siege/Teams/ud.team", @"maps/mp/ud.siege" ]) {
        XCTAssertEqualObjects([project languageModeOfURL:[UQProject URLOfGamePath:path]], @"extdata", @"%@", path);
    }
    XCTAssertNotEqualObjects([project languageModeOfURL:[UQProject URLOfGamePath:@"ext_data/dms.dat"]], @"extdata",
                             @"a .dat the games do not read so");

    XCTAssertNotEqual([extension languageFuncForIdentifier:@"extdata"], NULL);
    NSArray<NSString *> *idScript = [extension languageServerCommandForIdentifier:@"idscript"];
    NSArray<NSString *> *expected = idScript ? [idScript arrayByAddingObjectsFromArray:@[ @"--language", @"extdata" ]] : nil;
    XCTAssertEqualObjects([extension languageServerCommandForIdentifier:@"extdata"], expected, @"udscript-lsp, serving ext_data");
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:
        [[NSBundle bundleForClass:[UQExtension class]] pathForResource:@"LanguageInfo" ofType:@"plist"]];
    NSDictionary *mode = nil;
    for (NSDictionary *each in info[@"languageModes"]) {
        if ([each[@"identifier"] isEqualToString:@"extdata"]) mode = each;
    }
    XCTAssertTrue([mode[@"fileExtensions"] containsObject:@"npc"], @"%@", mode);
    for (NSString *key in @[ @"highlightsQueryFile", @"outlineQueryFile" ]) {
        XCTAssertNotNil([[NSBundle bundleForClass:[UQExtension class]] pathForResource:[mode[key] stringByDeletingPathExtension] ofType:@"scm"],
                        @"%@ is in the bundle", mode[key]);
    }
}

/// Jedi Academy's ICARUS scripts: a source under scripts/ and a compiled
/// .IBI are in the icarus mode, whose server is udscript-lsp's; saving a
/// source writes its .IBI beside it, an .IBI opens as its source and is
/// saved only where that compiles; Compile Script's issues are IBIze's.
- (void)testICARUSScriptsAreInTheirOwnModeAndCompiled {
    UQExtension *extension = [[UQExtension alloc] init];
    [extension extensionDidLoad:[NSBundle bundleForClass:[UQExtension class]]];
    [self write:@"wait ( 1000 );\n" to:@"game/base/scripts/ud/first.txt"];
    [self makeTheProjectA:@"jka"];
    UQProject *project = [self startedProject];
    for (NSString *path in @[ @"scripts/ud/first.txt", @"scripts/ud/first.IBI", @"Scripts/UD/Other.ibi" ]) {
        XCTAssertEqualObjects([project languageModeOfURL:[UQProject URLOfGamePath:path]], @"icarus", @"%@", path);
    }
    XCTAssertNotEqualObjects([project languageModeOfURL:[UQProject URLOfGamePath:@"ui/ud.txt"]], @"icarus", @"not under scripts/");
    XCTAssertNotEqual([extension languageFuncForIdentifier:@"icarus"], NULL);
    NSArray<NSString *> *idScript = [extension languageServerCommandForIdentifier:@"idscript"];
    NSArray<NSString *> *expected = idScript ? [idScript arrayByAddingObjectsFromArray:@[ @"--language", @"icarus" ]] : nil;
    XCTAssertEqualObjects([extension languageServerCommandForIdentifier:@"icarus"], expected, @"udscript-lsp, serving ICARUS");
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:
        [[NSBundle bundleForClass:[UQExtension class]] pathForResource:@"LanguageInfo" ofType:@"plist"]];
    NSDictionary *mode = nil;
    for (NSDictionary *each in info[@"languageModes"]) {
        if ([each[@"identifier"] isEqualToString:@"icarus"]) mode = each;
    }
    XCTAssertEqualObjects(mode[@"lspLanguageID"], @"icarus", @"%@", mode);
    for (NSString *key in @[ @"highlightsQueryFile", @"outlineQueryFile" ]) {
        XCTAssertNotNil([[NSBundle bundleForClass:[UQExtension class]] pathForResource:[mode[key] stringByDeletingPathExtension] ofType:@"scm"],
                        @"%@ is in the bundle", mode[key]);
    }

    // a source saved: into the savepath, its .IBI beside it
    NSError *error = nil;
    NSString *source = @"wait ( 1000 );\nprint ( \"hello\" );\n";
    XCTAssertTrue([project writeContents:[source dataUsingEncoding:NSUTF8StringEncoding]
                                   toURL:[UQProject URLOfGamePath:@"scripts/ud/first.txt"] error:&error], @"%@", error);
    XCTAssertEqualObjects([self contentsOf:@"save/base/scripts/ud/first.txt"], source);
    NSData *compiled = [NSData dataWithContentsOfFile:[_root stringByAppendingPathComponent:@"save/base/scripts/ud/first.IBI"]];
    XCTAssertGreaterThan(compiled.length, 8u, @"IBIze's header and blocks");
    XCTAssertEqual(memcmp(compiled.bytes, "IBI", 4), 0);
    [project reloadTree];
    id ud = [self child:@"ud" under:[self child:@"scripts" under:nil of:project] of:project];
    NSArray *inUd = [self labelsUnder:ud of:project];
    XCTAssertTrue([inUd containsObject:@"first.txt"], @"%@", inUd);
    XCTAssertTrue([inUd containsObject:@"first.IBI"], @"%@", inUd);

    // the .IBI opened: the source made of its blocks
    NSURL *ibi = [UQProject URLOfGamePath:@"scripts/ud/first.IBI"];
    NSString *opened = [[NSString alloc] initWithData:[project contentsOfURL:ibi error:&error] encoding:NSUTF8StringEncoding];
    XCTAssertTrue([opened containsString:@"wait"] && [opened containsString:@"\"hello\""], @"%@ %@", opened, error);
    // saved where it compiles, and refused where it doesn't
    XCTAssertTrue([project writeContents:[@"wait ( 500 );\n" dataUsingEncoding:NSUTF8StringEncoding] toURL:ibi error:&error], @"%@", error);
    NSData *recompiled = [NSData dataWithContentsOfFile:[_root stringByAppendingPathComponent:@"save/base/scripts/ud/first.IBI"]];
    XCTAssertNotEqualObjects(recompiled, compiled);
    error = nil;
    XCTAssertFalse([project writeContents:[@"wait ( 500 \n" dataUsingEncoding:NSUTF8StringEncoding] toURL:ibi error:&error]);
    XCTAssertTrue([error.localizedDescription containsString:@"doesn't compile"], @"%@", error);
    XCTAssertEqualObjects([NSData dataWithContentsOfFile:[_root stringByAppendingPathComponent:@"save/base/scripts/ud/first.IBI"]], recompiled,
                          @"left as it was");

    // Compile Script: IBIze's problems as the document's issues
    UQCommands *commands = [[UQCommands alloc] initWithProject:project extension:nil];
    NSURL *url = [UQProject URLOfGamePath:@"scripts/ud/first.txt"];
    UDCodeDocument *broken = [[UDCodeDocument alloc] initWithText:@"wait ( 500 \n" URL:url fileSystemProvider:project languageMode:nil];
    NSArray<UDDiagnosticItem *> *problems = [commands compileScriptDocument:broken error:&error];
    XCTAssertGreaterThan(problems.count, 0u, @"%@", error);
    XCTAssertEqual(problems.firstObject.severity, UDDiagnosticSeverityError);
    UDCodeDocument *good = [[UDCodeDocument alloc] initWithText:@"wait ( 500 );\n" URL:url fileSystemProvider:project languageMode:nil];
    XCTAssertEqual([commands compileScriptDocument:good error:&error].count, 0u, @"%@", error);
    // a compiled script's tab: its issues, and where it compiles the document saved
    NSString *ibiPath = [_root stringByAppendingPathComponent:@"save/base/scripts/ud/first.IBI"];
    NSData *before = [NSData dataWithContentsOfFile:ibiPath];
    UDCodeDocument *brokenIBI = [[UDCodeDocument alloc] initWithText:@"wait ( 500 \n" URL:ibi fileSystemProvider:project languageMode:nil];
    XCTAssertGreaterThan([commands compileScriptDocument:brokenIBI error:&error].count, 0u, @"%@", error);
    XCTAssertEqualObjects([NSData dataWithContentsOfFile:ibiPath], before, @"not written");
    UDCodeDocument *goodIBI = [[UDCodeDocument alloc] initWithText:@"wait ( 500 );\n" URL:ibi fileSystemProvider:project languageMode:nil];
    UDPosition end = [goodIBI.textModel getPositionAt:(NSInteger)@"wait ( 500 );\n".length];
    [goodIBI.textModel applyEdits:@[ [[UDTextModelEdit alloc] initWithRange:PTRangeMake(1, 1, end.line, end.column) text:@"wait ( 750 );\n"] ]];
    XCTAssertTrue(goodIBI.isModified);
    XCTAssertEqual([commands compileScriptDocument:goodIBI error:&error].count, 0u, @"%@", error);
    XCTAssertNotEqualObjects([NSData dataWithContentsOfFile:ibiPath], before, @"written");
    XCTAssertFalse(goodIBI.isModified, @"saved");
}

/// The project's settings rewritten for @a game, its paks pk3s.
- (void)makeTheProjectA:(NSString *)game {
    NSString *path = [_project stringByAppendingPathComponent:@"mod.qworkspace"];
    NSMutableDictionary *settings = [[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:path] options:NSJSONReadingMutableContainers error:NULL] mutableCopy];
    settings[@"game"] = game;
    settings[@"pakFileExtension"] = @"pk3";
    [[NSJSONSerialization dataWithJSONObject:settings options:0 error:NULL] writeToFile:path atomically:YES];
}

- (void)testAModsProfileSaysWhichFilesAreWhichFormat {
    // a Quake 3 mod with Doom 3's scripts and Jedi Academy's effects: its
    // profile a file of the project's, named relative to its folder
    [self write:@"Particle\n{\n}\n" to:@"game/base/effects/env/campfire.efx"];
    [self write:@"void main() {}\n" to:@"game/base/script/ud_mod.script"];
    [self write:@"menuDef\n{\n}\n" to:@"game/base/ui/main.menu"];
    NSString *profile =
        @"{ \"extends\": \"quake3\", \"name\": \"UD Mod\",\n"
         "  \"files\": [ { \"folder\": \"effects\", \"extension\": \".efx\", \"format\": \"jka.efx\" },\n"
         "              { \"folder\": \"script\", \"extension\": \".script\", \"format\": \"doom3.script\" } ] }\n";
    [profile writeToFile:[_project stringByAppendingPathComponent:@"udmod.json"] atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    [self makeTheProjectA:@"udmod.json"];
    UQProject *project = [self startedProject];
    XCTAssertNil(project.startupError, @"%@", project.startupError);
    XCTAssertEqualObjects(project.workspace.profile.displayName, @"UD Mod");
    NSArray *top = [self labelsUnder:nil of:project];
    XCTAssertTrue([top containsObject:@"effects"], @"%@", top);
    XCTAssertTrue([top containsObject:@"script"], @"%@", top);
    XCTAssertFalse([top containsObject:@"ui"], @"its files replace Quake 3's whole: %@", top);
    XCTAssertEqual([UQSourceDocument kindOfPath:@"effects/env/campfire.efx" inWorkspace:project.workspace], UQSourceKindEffect);
    XCTAssertEqual([UQSourceDocument kindOfPath:@"ui/main.menu" inWorkspace:project.workspace], UQSourceKindNone);
    XCTAssertEqualObjects([project languageModeOfURL:[UQProject URLOfGamePath:@"script/ud_mod.script"]], @"idscript");
    XCTAssertEqualObjects([project languageModeOfURL:[UQProject URLOfGamePath:@"effects/env/campfire.efx"]], @"efx");
    XCTAssertEqual(project.workspace.declManager.shaderDialect, UDGameTypeQuake3, @"Quake 3's shaders: its base's declTypes");
}

- (void)testAProfileOfAFormatQuarryHasNotIsRefused {
    [@"{ \"extends\": \"quake3\", \"name\": \"UD Mod\", \"files\": [ { \"extension\": \".cam\", \"format\": \"rtcw.camera\", \"list\": false } ] }"
        writeToFile:[_project stringByAppendingPathComponent:@"udmod.json"] atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    [self makeTheProjectA:@"udmod.json"];
    UQProject *project = [[UQProject alloc] initWithFolder:[NSURL fileURLWithPath:_project] workbench:(id)nil];
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:30];
    while (!project.workspace && !project.startupError && [until timeIntervalSinceNow] > 0) {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    XCTAssertNil(project.workspace);
    XCTAssertTrue([project.startupError.localizedDescription containsString:@"rtcw.camera"], @"%@", project.startupError);
}

- (void)testTheTreeListsEachGamesOwnFiles {
    [self write:@"Particle\n{\n}\n" to:@"game/base/effects/env/campfire.efx"];
    [self write:@"menuDef\n{\n}\n" to:@"game/base/ui/main.menu"];
    [self write:@"menuDef\n{\n}\n" to:@"game/base/ui/jamp/main.menu"];
    [self write:@"{\nmap ud_test\n}\n" to:@"game/base/scripts/ud_test.arena"];
    [self write:@"ud_guard\n{\n}\n" to:@"game/base/ext_data/npcs/ud.npc"];
    [self write:@"{\n}\n" to:@"game/base/ext_data/weapons.dat"];
    [self write:@"{\n}\n" to:@"game/base/ext_data/dms.dat"];
    [self write:@"ClassInfo\n{\n}\n" to:@"game/base/ext_data/Siege/Classes/ud.scl"];
    [self write:@"Teams\n{\n}\n" to:@"game/base/maps/ud.siege"];
    [self makeTheProjectA:@"jka"];
    UQProject *project = [self startedProject];
    NSArray *top = [self labelsUnder:nil of:project];
    XCTAssertTrue([top containsObject:@"effects"], @"%@", top);
    XCTAssertTrue([top containsObject:@"ui"], @"the menus, single player's and multiplayer's: %@", top);
    XCTAssertEqual([UQSourceDocument kindOfPath:@"ui/jamp/main.menu" inWorkspace:project.workspace], UQSourceKindMenu,
                   @"opened in the menu editor");
    XCTAssertEqual([UQSourceDocument kindOfPath:@"models/players/x/animation.cfg" inWorkspace:project.workspace],
                   UQSourceKindNone, @"a Quake 3 kind");
    XCTAssertEqualObjects([self labelsUnder:[self child:@"ui" under:nil of:project] of:project], (@[ @"jamp", @"main.menu" ]));
    XCTAssertFalse([top containsObject:@"scripts"], @"a Quake 3 kind: %@", top);
    XCTAssertFalse([top containsObject:@"script"], @"a Doom 3 kind: %@", top);
    id env = [self child:@"env" under:[self child:@"effects" under:nil of:project] of:project];
    UDTreeItem *campfire = [project treeView:(id)nil itemForElement:[self child:@"campfire.efx" under:env of:project]];
    XCTAssertEqualObjects(campfire.resourceURL, [UQProject URLOfGamePath:@"effects/env/campfire.efx"]);
    // ext_data's files the games read, and the siege maps
    XCTAssertTrue([top containsObject:@"ext_data"], @"%@", top);
    XCTAssertTrue([top containsObject:@"maps"], @"%@", top);
    id extData = [self child:@"ext_data" under:nil of:project];
    NSArray *inExtData = [self labelsUnder:extData of:project];
    for (NSString *expected in @[ @"npcs", @"Siege", @"weapons.dat" ]) {
        XCTAssertTrue([inExtData containsObject:expected], @"%@ in %@", expected, inExtData);
    }
    XCTAssertFalse([inExtData containsObject:@"dms.dat"], @"%@", inExtData);
}

- (void)testAQuake3TreeListsMenusPlayerConfigsAndArenas {
    [self write:@"menuDef\n{\n}\n" to:@"game/base/ui/main.menu"];
    [self write:@"sex m\n" to:@"game/base/models/players/hero/animation.cfg"];
    [self write:@"seta x 1\n" to:@"game/base/models/players/hero/other.cfg"];
    [self write:@"head,models/players/hero/head.tga\n" to:@"game/base/models/players/hero/head_default.skin"];
    [self write:@"{\nmap \"q3dm1\"\n}\n" to:@"game/base/scripts/arenas.txt"];
    [self write:@"notes\n" to:@"game/base/scripts/readme.txt"];
    [self makeTheProjectA:@"quake3"];
    UQProject *project = [self startedProject];
    NSArray *top = [self labelsUnder:nil of:project];
    for (NSString *expected in @[ @"ui", @"models", @"scripts" ]) {
        XCTAssertTrue([top containsObject:expected], @"%@ in %@", expected, top);
    }
    id hero = [self child:@"hero" under:[self child:@"players" under:[self child:@"models" under:nil of:project] of:project] of:project];
    XCTAssertEqualObjects([self labelsUnder:hero of:project], (@[ @"animation.cfg", @"head_default.skin" ]), @"only a model's animation.cfg");
    XCTAssertEqualObjects([self labelsUnder:[self child:@"scripts" under:nil of:project] of:project], @[ @"arenas.txt" ]);
}

- (void)testTheExtensionGivesAWindowItsProjectNavigatorAndProvider {
    UQExtension *extension = [[UQExtension alloc] init];
    [extension extensionDidLoad:[NSBundle bundleForClass:[UQExtension class]]];
    XCTAssertNotEqual([extension languageFuncForIdentifier:@"idscript"], NULL);
    XCTAssertNotEqual([extension languageFuncForIdentifier:@"iddecl"], NULL);
    XCTAssertNotEqual([extension languageFuncForIdentifier:@"idshader"], NULL);
    XCTAssertEqual([extension languageFuncForIdentifier:@"json"], NULL);
    NSString *plist = [[NSBundle bundleForClass:[UQExtension class]] pathForResource:@"LanguageInfo" ofType:@"plist"];
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:plist];
    XCTAssertEqualObjects(info[@"activationEvents"], @[ @"*" ], @"everywhere: paks; a Quarry project where a .qworkspace is");
    NSDictionary *script = nil;
    for (NSDictionary *mode in info[@"languageModes"]) {
        if ([mode[@"identifier"] isEqualToString:@"idscript"]) script = mode;
    }
    XCTAssertEqualObjects(script[@"languageServerSchemes"], (@[ @"file", @"quarry" ]), @"a script in a pak has its server");
}

// ---------------------------------------------------------------------------
// MARK: - A decl as a custom document (its model Core Data's)
// ---------------------------------------------------------------------------

/// The main queue's work done, an event's undo group closed with it.
- (void)spin {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
}

- (void)testADeclWithAnEditorIsACustomDocumentOfItsObjects {
    UQProject *project = [self startedProject];
    XCTAssertTrue([UQDeclDocument isStructuredDeclType:@"table" inWorkspace:project.workspace]);
    XCTAssertTrue([UQDeclDocument isStructuredDeclType:@"material" inWorkspace:project.workspace]);
    XCTAssertFalse([UQDeclDocument isStructuredDeclType:@"email" inWorkspace:project.workspace], @"no editor of its own: text");
    XCTAssertFalse([UQDeclDocument isStructuredDeclType:@"nonsense" inWorkspace:project.workspace]);
    NSError *error = nil;
    UQDeclDocument *table = [[UQDeclDocument alloc] initWithDeclType:@"table" name:@"testtable" inWorkspace:project.workspace error:&error];
    XCTAssertNotNil(table, @"%@", error);
    UDDeclTable *object = table.declDocument.declObject;
    XCTAssertTrue([object isKindOfClass:[UDDeclTable class]]);
    XCTAssertEqual(object.values.count, 3u);
    XCTAssertTrue([[table textOfDocument] containsString:@"testtable"], @"%@", [table textOfDocument]);
    XCTAssertFalse(table.isEdited);

    // an edit of its objects: the document edited, its text the edit's, its undo the context's
    UDCodeDocument *document = [[UDCodeDocument alloc] initWithCustomDocument:table URL:[UQProject URLOfDeclType:@"table" name:@"testtable"]
                                                           fileSystemProvider:project languageMode:nil];
    object.clamp = YES;
    [self spin];
    XCTAssertTrue(table.isEdited);
    XCTAssertTrue(document.isModified);
    XCTAssertTrue([[document.textModel getValue] containsString:@"clamp"], @"%@", [document.textModel getValue]);
    XCTAssertEqual(table.undoManager, table.declDocument.editingContext.undoManager);
    [table.undoManager undo];
    [self spin];
    XCTAssertFalse(object.clamp);
    XCTAssertFalse([[document.textModel getValue] containsString:@"clamp"]);

    // its text, typed: one edit of its objects
    NSString *text = [document.textModel getValue];
    NSRange brace = [text rangeOfString:@"{"];
    text = [text stringByReplacingCharactersInRange:brace withString:@"{ snap"];
    XCTAssertTrue([table applyText:text error:&error], @"%@", error);
    XCTAssertTrue(object.snap);

    // saved: through the decl manager, into the savepath
    XCTAssertTrue([table saveCustomDocument:&error], @"%@", error);
    XCTAssertFalse(table.isEdited);
    NSString *saved = [self contentsOf:@"save/base/materials/test.mtr"];
    XCTAssertTrue([saved containsString:@"snap"], @"%@", saved);
    XCTAssertEqualObjects([self contentsOf:@"game/base/materials/test.mtr"], UQMaterial);

    // reverted: as saved
    object.clamp = YES;
    [self spin];
    XCTAssertTrue([table revertCustomDocument:&error], @"%@", error);
    XCTAssertFalse(table.isEdited);
    XCTAssertFalse(object.clamp);
}

- (void)testTheExtensionOpensItAndHostsItsEditorWithItsPanes {
    UQProject *project = [self startedProject];
    NSError *error = nil;
    UQDeclDocument *material = [[UQDeclDocument alloc] initWithDeclType:@"material" name:@"textures/test/wall"
                                                            inWorkspace:project.workspace error:&error];
    XCTAssertNotNil(material, @"%@", error);
    UDCodeDocument *document = [[UDCodeDocument alloc] initWithCustomDocument:material
                                                                          URL:[UQProject URLOfDeclType:@"material" name:@"textures/test/wall"]
                                                           fileSystemProvider:project languageMode:nil];
    UQExtension *extension = [[UQExtension alloc] init];
    [extension extensionDidLoad:[NSBundle bundleForClass:[UQExtension class]]];
    UQEditorHost *host = (UQEditorHost *)[extension workbench:(id)nil editorForDocument:document];
    XCTAssertTrue([host isKindOfClass:[UQEditorHost class]]);
    XCTAssertTrue([host.editor isKindOfClass:[UDMaterialEditorViewController class]]);
    XCTAssertNotNil(host.view);
    XCTAssertEqual(host.view, host.editor.view, @"the editor's own view in the tab");
    XCTAssertEqual([(UDDeclEditorViewController *)host.editor document], material.declDocument, @"the custom document's model");
    NSArray *titles = [host.inspectorViewControllers valueForKey:@"title"];
    XCTAssertEqualObjects(titles, (@[ @"Material", @"Stage" ]), @"its panes, the inspector's tabs");
    for (NSViewController *pane in host.inspectorViewControllers) XCTAssertNotNil([host imageForInspectorViewController:pane]);

    // a text decl, or a plain UDCode document: not the extension's
    UDCodeDocument *text = [[UDCodeDocument alloc] initWithText:@"x" fileURL:nil];
    XCTAssertNil([extension workbench:(id)nil editorForDocument:text]);
}

// ---------------------------------------------------------------------------
// MARK: - A GUI as a custom document, its Windows on the left
// ---------------------------------------------------------------------------

- (void)testAGuiIsACustomDocumentInQuarrysGuiEditorItsWindowsOnTheLeft {
    UQProject *project = [self startedProject];
    NSError *error = nil;
    XCTAssertEqual([UQSourceDocument kindOfPath:@"guis/test.gui" inWorkspace:project.workspace], UQSourceKindGui);
    XCTAssertEqual([UQSourceDocument kindOfPath:@"script/doors.script" inWorkspace:project.workspace], UQSourceKindNone);
    XCTAssertEqual([UQSourceDocument kindOfPath:@"models/players/x/animation.cfg" inWorkspace:project.workspace], UQSourceKindNone,
                   @"a config Quarry reads is Quake 3's");
    UQSourceDocument *gui = [[UQSourceDocument alloc] initWithPath:@"guis/test.gui" kind:UQSourceKindGui inWorkspace:project.workspace error:&error];
    XCTAssertNotNil(gui, @"%@", error);
    XCTAssertTrue([[gui textOfDocument] containsString:@"windowDef Desktop"]);
    UDCodeDocument *document = [[UDCodeDocument alloc] initWithCustomDocument:gui URL:[UQProject URLOfGamePath:@"guis/test.gui"]
                                                           fileSystemProvider:project languageMode:nil];
    UQExtension *extension = [[UQExtension alloc] init];
    [extension extensionDidLoad:[NSBundle bundleForClass:[UQExtension class]]];
    UQEditorHost *host = (UQEditorHost *)[extension workbench:(id)nil editorForDocument:document];
    XCTAssertTrue([host.editor isKindOfClass:[UDGuiEditorViewController class]]);
    XCTAssertEqual((id)gui.editor, (id)host.editor);
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1000, 700) styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.contentView = host.view;

    // its Windows pane on the left of its view, in the host's split (its XIB's, connected)
    XCTAssertNotNil(host.splitView);
    XCTAssertEqual(host.splitView.subviews.count, 2u);
    XCTAssertEqual(host.splitView.subviews.firstObject, (NSView *)host.navigatorTabs);
    XCTAssertEqualObjects([host.navigatorTabs.tabViewItems valueForKey:@"label"], @[ @"Windows" ]);
    XCTAssertEqual(host.editor.view.superview, host.editorHost);
    XCTAssertFalse([[host.inspectorViewControllers valueForKey:@"title"] containsObject:@"Windows"], @"not an inspector's tab");
    XCTAssertTrue([[host.inspectorViewControllers valueForKey:@"title"] containsObject:@"Properties"]);

    // typed in its text: one Edit Source of the GUI, undone as one
    NSString *before = [gui textOfDocument];
    NSString *typed = [before stringByReplacingOccurrencesOfString:@"640, 480" withString:@"320, 240"];
    XCTAssertTrue([gui applyText:typed error:&error]);
    XCTAssertTrue([[(UDGuiEditorViewController *)host.editor currentText] containsString:@"320, 240"]);
    [self spin];
    XCTAssertTrue(gui.isEdited);
    [gui.undoManager undo];
    XCTAssertTrue([[gui textOfDocument] containsString:@"640, 480"], @"%@", [gui textOfDocument]);

    // saved into the savepath
    XCTAssertTrue([gui applyText:typed error:&error]);
    [self spin];
    XCTAssertTrue([gui saveCustomDocument:&error], @"%@", error);
    XCTAssertTrue([[self contentsOf:@"save/base/guis/test.gui"] containsString:@"320, 240"], @"%@", [self contentsOf:@"save/base/guis/test.gui"]);
    XCTAssertTrue([[self contentsOf:@"game/base/guis/test.gui"] containsString:@"640, 480"]);
    XCTAssertFalse(gui.isEdited);
    [window close];
}

// ---------------------------------------------------------------------------
// MARK: - A pak in Pak Manager's browser
// ---------------------------------------------------------------------------

- (NSURL *)writePak:(NSString *)name entries:(NSDictionary<NSString *, NSString *> *)entries {
    UDZipWriter *writer = [[UDZipWriter alloc] init];
    for (NSString *path in [entries.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        XCTAssertTrue([writer addEntryWithPath:path data:[entries[path] dataUsingEncoding:NSUTF8StringEncoding]
                                        method:UDZipCompressionMethodAutomatic modificationDate:nil error:NULL]);
    }
    NSURL *url = [NSURL fileURLWithPath:[_root stringByAppendingPathComponent:name]];
    XCTAssertTrue([writer writeToURL:url error:NULL]);
    return url;
}

- (NSArray<NSString *> *)pathsOf:(UQPakDocument *)pak {
    return [[pak.archiveDocument.editor.currentEntries valueForKey:@"path"] sortedArrayUsingSelector:@selector(compare:)];
}

- (void)testAPakIsACustomDocumentInPakManagersBrowser {
    NSURL *url = [self writePak:@"pak009.pk4" entries:@{ @"materials/a.mtr": @"a { }\n", @"script/b.script": @"void b() {}\n" }];
    XCTAssertTrue([UQPakDocument isPakURL:url]);
    XCTAssertFalse([UQPakDocument isPakURL:[NSURL fileURLWithPath:@"/tmp/a.mtr"]]);
    NSError *error = nil;
    UQPakDocument *pak = [[UQPakDocument alloc] initWithURL:url error:&error];
    XCTAssertNotNil(pak, @"%@", error);
    XCTAssertEqualObjects([self pathsOf:pak], (@[ @"materials/a.mtr", @"script/b.script" ]));
    XCTAssertFalse(pak.isEdited);
    XCTAssertFalse([pak respondsToSelector:@selector(textOfDocument)], @"no text: not shown as text");

    // the extension's, in any window; its editor Pak Manager's browser (its XIB's, connected)
    UQExtension *extension = [[UQExtension alloc] init];
    [extension extensionDidLoad:[NSBundle bundleForClass:[UQExtension class]]];
    id<UDCustomDocument> opened = [extension workbench:(id)nil openCustomDocumentAtURL:url fileSystemProvider:nil error:&error];
    XCTAssertTrue([opened isKindOfClass:[UQPakDocument class]], @"%@", error);
    UDCodeDocument *document = [[UDCodeDocument alloc] initWithCustomDocument:pak URL:url fileSystemProvider:nil languageMode:nil];
    UDArchiveBrowserController *browser = (UDArchiveBrowserController *)[extension workbench:(id)nil editorForDocument:document];
    XCTAssertTrue([browser isKindOfClass:[UDArchiveBrowserController class]]);
    XCTAssertNotNil(browser.view);
    XCTAssertNotNil(browser.browser);
    XCTAssertNotNil(browser.addButton);
    XCTAssertNotNil(browser.statusLabel);

    // an entry removed: edited, undone, removed again and saved over the file
    XCTAssertTrue([pak.archiveDocument.editor removeNodeAtPath:@"script/b.script" error:&error], @"%@", error);
    XCTAssertTrue(pak.isEdited);
    XCTAssertTrue(document.isModified, @"its tab's dot");
    XCTAssertEqual(pak.undoManager, pak.archiveDocument.editor.undoManager);
    [self spin];
    if (pak.undoManager.canUndo) {
        [pak.undoManager undo];
        XCTAssertEqualObjects([self pathsOf:pak], (@[ @"materials/a.mtr", @"script/b.script" ]));
        XCTAssertTrue([pak.archiveDocument.editor removeNodeAtPath:@"script/b.script" error:&error]);
    }
    XCTAssertTrue([pak saveCustomDocument:&error], @"%@", error);
    XCTAssertFalse(pak.isEdited);
    UQPakDocument *again = [[UQPakDocument alloc] initWithURL:url error:&error];
    XCTAssertEqualObjects([self pathsOf:again], @[ @"materials/a.mtr" ], @"saved over the file");
}

// ---------------------------------------------------------------------------
// MARK: - The Editor menu's commands
// ---------------------------------------------------------------------------

- (void)testTheEditorMenuIsTheProjectsCommandsFromTheirXIB {
    UQExtension *extension = [[UQExtension alloc] init];
    [extension extensionDidLoad:[NSBundle bundleForClass:[UQExtension class]]];
    UQTestWorkbench *workbench = [[UQTestWorkbench alloc] init];
    workbench.project = [[UQTestProject alloc] init];
    workbench.project.folderURL = [NSURL fileURLWithPath:_project];
    NSArray<NSMenuItem *> *items = [extension editorMenuItemsForWorkbench:(id)workbench];
    NSArray *titles = [[items filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"isSeparatorItem == NO"]] valueForKey:@"title"];
    for (NSString *title in @[ @"Find in Decls…", @"New Declaration…", @"New PDA…", @"New Skin…", @"Test Declaration",
                               @"Compile Script", @"Workspace Settings…", @"Zoom In", @"Show Grid" ]) {
        XCTAssertTrue([titles containsObject:title], @"%@ in %@", title, titles);
    }
    for (NSMenuItem *item in items) {
        if (item.isSeparatorItem) continue;
        XCTAssertNotEqual(item.action, (SEL)0, @"%@ connected", item.title);
        BOOL gui = [@[ @"zoomIn:", @"zoomOut:", @"zoomToFit:", @"toggleGrid:", @"toggleGridSnap:", @"toggleStatusBar:", @"showGuiEditorOptions:" ]
                       containsObject:NSStringFromSelector(item.action)];
        if (gui) XCTAssertNil(item.target, @"%@: the front editor's", item.title);
        else XCTAssertTrue([item.target isKindOfClass:[UQCommands class]], @"%@: the project's", item.title);
    }
    // the same window again: the same commands; a folder without a .qworkspace: none
    XCTAssertEqual([extension editorMenuItemsForWorkbench:(id)workbench].firstObject.target, items.firstObject.target);
    UQTestWorkbench *other = [[UQTestWorkbench alloc] init];
    other.project = [[UQTestProject alloc] init];
    other.project.folderURL = [NSURL fileURLWithPath:_root];
    XCTAssertEqualObjects([[extension editorMenuItemsForWorkbench:(id)other] valueForKey:@"title"], @[ @"New Quarry Workspace…" ], @"a folder without one: making one");
    XCTAssertNil([extension navigatorViewControllerForWorkbench:(id)other], @"no Decls where there is no Quarry project");

    // the window's game started before its folder goes: else the startup reads
    // a folder no longer there, and the next test's game waits behind it
    UQProject *project = nil;
    for (NSMenuItem *item in items) {
        if ([item.target isKindOfClass:[UQCommands class]]) project = [(UQCommands *)item.target project];
    }
    XCTAssertNotNil(project);
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:30];
    while (!project.started && [until timeIntervalSinceNow] > 0) {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    XCTAssertTrue(project.started);
}

- (void)testANewDeclIsMadeOpenedAndTestedAsTheEngineReadsIt {
    UQProject *project = [self startedProject];
    UQCommands *commands = [[UQCommands alloc] initWithProject:project extension:nil];
    NSError *error = nil;
    XCTAssertTrue([commands createDeclOfTypeName:@"skin" named:@"skins/test_new" fileName:nil error:&error], @"%@", error);
    [project reloadTree];
    id skin = [self child:@"skin" under:nil of:project];
    XCTAssertNotNil(skin, @"%@", [self labelsUnder:nil of:project]);
    XCTAssertNotNil([project contentsOfURL:[UQProject URLOfDeclType:@"skin" name:@"skins/test_new"] error:&error], @"%@", error);

    // Test Declaration: its braces, then its type's parser, as the document's issues
    NSURL *url = [UQProject URLOfDeclType:@"material" name:@"textures/test/wall"];
    UDCodeDocument *broken = [[UDCodeDocument alloc] initWithText:@"textures/test/wall\n{\n\tdiffusemap textures/test/wall.tga\n"
                                                              URL:url fileSystemProvider:project languageMode:nil];
    NSArray<UDDiagnosticItem *> *problems = [commands problemsOfDeclDocument:broken];
    XCTAssertGreaterThan(problems.count, 0u, @"an unclosed brace");
    XCTAssertEqual(problems.firstObject.severity, UDDiagnosticSeverityError);
    UDCodeDocument *good = [[UDCodeDocument alloc] initWithText:@"textures/test/wall\n{\n\tdiffusemap textures/test/wall.tga\n}\n"
                                                            URL:url fileSystemProvider:project languageMode:nil];
    NSArray *none = [[commands problemsOfDeclDocument:good] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"severity == %d", UDDiagnosticSeverityError]];
    XCTAssertEqual(none.count, 0u, @"%@", [none valueForKey:@"message"]);
}

- (void)testAHostAnswersItsEditorsCommands {
    UQProject *project = [self startedProject];
    NSError *error = nil;
    UQSourceDocument *gui = [[UQSourceDocument alloc] initWithPath:@"guis/test.gui" kind:UQSourceKindGui inWorkspace:project.workspace error:&error];
    UDCodeDocument *document = [[UDCodeDocument alloc] initWithCustomDocument:gui URL:[UQProject URLOfGamePath:@"guis/test.gui"]
                                                           fileSystemProvider:project languageMode:nil];
    UQExtension *extension = [[UQExtension alloc] init];
    [extension extensionDidLoad:[NSBundle bundleForClass:[UQExtension class]]];
    UQEditorHost *host = (UQEditorHost *)[extension workbench:(id)nil editorForDocument:document];
    (void)host.view;
    XCTAssertTrue([host respondsToSelector:@selector(zoomIn:)], @"the GUI editor's");
    XCTAssertTrue([host respondsToSelector:@selector(toggleGrid:)]);
    XCTAssertFalse([host respondsToSelector:@selector(newDecl:)]);
    XCTAssertEqual([host forwardingTargetForSelector:@selector(zoomIn:)], host.editor);
}

// ---------------------------------------------------------------------------
// MARK: - Run and debug
// ---------------------------------------------------------------------------

- (void)testItsGameRunsUnderTheScriptsDebugger {
    UQExtension *extension = [[UQExtension alloc] init];
    XCTAssertEqualObjects([extension buildSystemClasses], @[ [UQBuildSystem class] ]);
    XCTAssertEqualObjects([extension debuggerClasses], @[ [UQScriptDebugger class] ]);
    NSMutableDictionary *settings = [[UDGameWorkspace settingsInFolder:_project error:NULL] mutableCopy];
    XCTAssertNotNil(settings);
    XCTAssertNil([UDGameWorkspace settingsInFolder:_root error:NULL]);
    settings[@"gameExecutable"] = @"/games/doom3/doom3.x86";
    settings[@"gameArguments"] = @"+set developer 1";
    settings[@"tools"] = @{ @"Debugger": @{ @"port": @27980 } };
    [[NSJSONSerialization dataWithJSONObject:settings options:0 error:NULL]
        writeToFile:[_project stringByAppendingPathComponent:@"mod.qworkspace"] atomically:YES];

    XCTAssertEqualObjects([UQScriptDebugger name], @"udscript");
    XCTAssertTrue([UQScriptDebugger isAdapterCommand:@[ @"/x/udscript-dap" ]]);
    XCTAssertFalse([UQScriptDebugger isAdapterCommand:@[ @"/usr/bin/lldb-dap" ]]);
    NSDictionary *launch = [UQScriptDebugger launchArgumentsForProgram:@"/games/doom3/doom3.x86" arguments:@[ @"+set", @"developer", @"1" ]
                                                             directory:_project environment:@{}];
    XCTAssertEqualObjects(launch[@"program"], @"/games/doom3/doom3.x86");
    XCTAssertEqualObjects(launch[@"args"], (@[ @"+set", @"developer", @"1" ]));
    XCTAssertEqualObjects(launch[@"settings"][@"fs_game"], @"base", @"the game's paths, for the adapter's game paths");
    XCTAssertEqualObjects(launch[@"port"], @27980, @"the workspace's Debugger settings");
    XCTAssertEqualObjects(launch[@"settings"][@"profileFolder"], _project, @"a mod's profile file is relative to the project's folder");
}

// ---------------------------------------------------------------------------
// MARK: - File formats
// ---------------------------------------------------------------------------

- (void)testAFormatSaysWhetherItCompiles {
    XCTAssertTrue([UQFileFormat formatNamed:@"jka.icarus"].isScriptSource);
    XCTAssertFalse([UQFileFormat formatNamed:@"jka.icarus"].isCompiledScript);
    XCTAssertTrue([UQFileFormat formatNamed:@"jka.ibi"].isCompiledScript);
    XCTAssertFalse([UQFileFormat formatNamed:@"jka.ibi"].isScriptSource);
    for (NSString *name in @[ @"doom3.script", @"rtcw.script", @"jka.efx", @"text" ]) {
        UQFileFormat *format = [UQFileFormat formatNamed:name];
        XCTAssertFalse(format.isScriptSource || format.isCompiledScript, @"%@", name);
    }
    UDGameWorkspace *jka = [UDGameWorkspace workspaceWithSettings:@{ @"game": @"jka" } inFolder:nil];
    XCTAssertTrue([UQFileFormat formatOfPath:@"scripts/ud/test.txt" inWorkspace:jka].isScriptSource);
    XCTAssertTrue([UQFileFormat formatOfPath:@"scripts/ud/test.IBI" inWorkspace:jka].isCompiledScript);
}

- (void)testFindInDeclsFindsTheirTextGroupedAndOpensAMatch {
    UQTestWorkbench *workbench = [[UQTestWorkbench alloc] init];
    UQProject *project = [self startedProjectOfWorkbench:workbench];
    UQFindViewController *find = [[UQFindViewController alloc] initWithProject:project];
    XCTAssertNotNil(find.view);
    XCTAssertNotNil(find.searchField);
    XCTAssertEqual(find.outlineView.dataSource, (id)find, @"its XIB's, connected");
    XCTAssertEqualObjects(NSStringFromSelector(find.searchField.action), @"search:");
    XCTAssertEqualObjects(NSStringFromSelector(find.outlineView.doubleAction), @"openMatch:");

    find.searchField.stringValue = @"WALL.TGA";
    [find search:nil];
    XCTAssertEqualObjects(find.groupNames, @[ @"material" ], @"any case, by what they are");
    XCTAssertEqualObjects([find URLsInGroup:@"material"], @[ [UQProject URLOfDeclType:@"material" name:@"textures/test/wall"] ]);
    XCTAssertEqualObjects(find.statusField.stringValue, @"1 found");
    find.searchField.stringValue = @"main";
    [find search:nil];
    XCTAssertEqualObjects(find.groupNames, @[ @"script" ]);

    // chosen: its tab
    [find.outlineView selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    [find openMatch:nil];
    XCTAssertEqualObjects(workbench.shown, @[ [UQProject URLOfGamePath:@"script/doors.script"] ]);
}

- (void)testWorkspaceSettingsAreWrittenAndTheGameStartedAgain {
    UQProject *project = [self startedProject];
    NSMutableDictionary *settings = [project.workspace.dictionaryRepresentation mutableCopy];
    settings[@"gameArguments"] = @"+set developer 1";
    NSError *error = nil;
    XCTAssertTrue([project applySettings:settings error:&error], @"%@", error);
    XCTAssertNil(project.workspace, @"starting again");
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:30];
    while (!project.workspace && !project.startupError && [until timeIntervalSinceNow] > 0) {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    XCTAssertEqualObjects(project.workspace.gameArguments, @"+set developer 1");
    NSData *written = [NSData dataWithContentsOfFile:[_project stringByAppendingPathComponent:@"mod.qworkspace"]];
    XCTAssertEqualObjects([NSJSONSerialization JSONObjectWithData:written options:0 error:NULL][@"gameArguments"], @"+set developer 1");
    XCTAssertTrue([[self labelsUnder:nil of:project] containsObject:@"material"], @"its tree read again");

    // the dialogs' XIBs are the extension's bundle's
    NSBundle *bundle = [NSBundle bundleForClass:[UQExtension class]];
    UDWorkspaceSettingsWindowController *dialog = [UDWorkspaceSettingsWindowController alloc];
    dialog = [dialog initWithWindowNibPath:[bundle pathForResource:@"UDWorkspaceSettings" ofType:@"xib"]
                                              ?: [bundle pathForResource:@"UDWorkspaceSettings" ofType:@"nib"] owner:dialog];
    dialog.workspace = project.workspace;
    XCTAssertNotNil(dialog.window);
    XCTAssertEqualObjects([dialog.scratchWorkspace gameArguments], @"+set developer 1", @"a copy of its settings");
    [dialog.window close];
    UDNewDeclWindowController *newDecl = [[UDNewDeclWindowController alloc] initWithDeclManager:project.workspace.declManager typeName:@"skin"];
    XCTAssertNotNil(newDecl.window);
    XCTAssertEqualObjects(newDecl.fileName, @"skins/<name>.skin", @"the decl manager's folder of the type");
    XCTAssertEqualObjects([project.workspace.declManager newDeclFileNameForDeclType:DECL_TABLE name:@"t"], @"materials/t.mtr",
                          @"no folder's: DialogDeclNew's");
    [newDecl.window close];
}

- (void)testTheTextPromptLoadsAndIsConnected {
    UDTextPromptPanel *prompt = [[UDTextPromptPanel alloc] initWithTitle:@"Save As" message:@"The new name."
                                                            initialValue:@"textures/a" okButtonTitle:@"Save"];
    XCTAssertNotNil(prompt.window, @"UDTextPrompt.xib, from the extension's bundle");
    XCTAssertEqualObjects(prompt.window.title, @"Save As");
    XCTAssertEqualObjects(prompt.messageField.stringValue, @"The new name.");
    XCTAssertEqualObjects(prompt.inputField.stringValue, @"textures/a");
    XCTAssertTrue(prompt.inputField.isEditable);
    XCTAssertEqualObjects(prompt.okButton.title, @"Save");
    XCTAssertEqual(prompt.okButton.target, prompt);
    XCTAssertTrue(sel_isEqual(prompt.okButton.action, @selector(ok:)));
    NSButton *cancel = nil;
    for (NSView *view in [(NSView *)prompt.window.contentView subviews]) {
        if ([view isKindOfClass:[NSButton class]] && view != prompt.okButton) cancel = (NSButton *)view;
    }
    XCTAssertEqual(cancel.target, prompt);
    XCTAssertTrue(sel_isEqual(cancel.action, @selector(cancel:)));
    [prompt.window close];
}

- (void)testPakManagersTextPreviewLoadsAndIsConnected {
    UDTextPreviewController *preview = [[UDTextPreviewController alloc] initWithText:@"seta r_mode 4\n" title:@"q3config.cfg"];
    XCTAssertNotNil(preview.window, @"UDTextPreview.xib, from the extension's bundle");
    XCTAssertEqualObjects(preview.window.title, @"q3config.cfg");
    XCTAssertEqualObjects(preview.titleLabel.stringValue, @"Viewing: q3config.cfg");
    XCTAssertEqualObjects(preview.textView.string, @"seta r_mode 4\n");
    XCTAssertFalse(preview.textView.isEditable);
    XCTAssertTrue([preview.textView.enclosingScrollView isDescendantOf:(NSView *)preview.window.contentView]);
    NSButton *close = nil;
    for (NSView *view in [(NSView *)preview.window.contentView subviews]) {
        if ([view isKindOfClass:[NSButton class]]) close = (NSButton *)view;
    }
    XCTAssertEqualObjects(close.title, @"Close");
    XCTAssertEqual(close.target, preview);
    XCTAssertTrue(sel_isEqual(close.action, @selector(closePreview:)));
    [preview.window close];
}

@end
