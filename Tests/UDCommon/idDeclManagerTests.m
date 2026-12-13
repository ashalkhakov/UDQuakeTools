#import <XCTest/XCTest.h>
#import "idFileSystem.h"
#import "UDGameWorkspace.h"
#import "idDeclManager.h"
#import "UDWorkspaceManager.h"
#import "UDGameProfile.h"

@interface idDeclManagerTests : XCTestCase
@property (nonatomic, strong) NSString *rootDir;
@property (nonatomic, strong) NSString *gameDir;
@property (nonatomic, strong) NSString *fullGameDirPath;
@property (nonatomic, strong) UDGameWorkspace *workspace;
@property (nonatomic, strong) idFileSystem *fileSystem;
@property (nonatomic, strong) idDeclManager *declManager;
/// Fixture folders a case made, removed in -tearDown (GNUstep's XCTest has
/// no -addTeardownBlock:).
@property (nonatomic, strong) NSMutableArray<NSString *> *scratchRoots;
@end

@implementation idDeclManagerTests

- (void)setUp {
    [super setUp];
    self.rootDir = NSTemporaryDirectory();
    self.gameDir = @"base";
    self.fullGameDirPath = [self.rootDir stringByAppendingPathComponent:self.gameDir];

    NSDictionary *dict = [[NSDictionary alloc] initWithObjectsAndKeys:
                          self.rootDir, @"fs_basepath",
                          self.rootDir, @"fs_savepath",
                          self.rootDir, @"fs_cdpath",
                          self.gameDir, @"fs_game",
                          @"1", @"fs_debug",
                          @"0", @"fs_restrict",
                          @"0", @"fs_copyfiles",
                          @"1", @"fs_caseSensitiveOS",
                          nil];
        
    // Create the base game directory
    [[NSFileManager defaultManager] createDirectoryAtPath:self.fullGameDirPath
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
                                                    
    // 1. Create a "materials" folder for our test decls
    NSString *materialsDir = [self.fullGameDirPath stringByAppendingPathComponent:@"materials"];
    [[NSFileManager defaultManager] createDirectoryAtPath:materialsDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
                                                    
    // 2. Write a loose .mtr file to the disk before booting the workspace
    // This allows the DeclManager to discover it during its initialization scan
    NSString *testDeclPath = [materialsDir stringByAppendingPathComponent:@"test_suite.mtr"];
    NSString *testDeclContent =
        @"material textures/test_valid { \n"
         "    noShadows \n"
         "    map _default \n"
         "} \n";

    [testDeclContent writeToFile:testDeclPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    
    // 3. Boot the subsystems
    self.workspace = [[UDGameWorkspace alloc] initWithDictionary:dict rootDirectory:self.rootDir];
    [self.workspace startup:nil];
    
    self.fileSystem = self.workspace.fileSystem;
    
    // 4. Grab the manager (Assuming it was initialized inside bootSubsystems)
    self.declManager = self.workspace.declManager;
}

- (void)tearDown {
    for (NSString *root in self.scratchRoots) {
        [[NSFileManager defaultManager] removeItemAtPath:root error:NULL];
    }
    self.scratchRoots = nil;
    // Clean up the generated materials directory
    [[NSFileManager defaultManager] removeItemAtPath:[self.fullGameDirPath stringByAppendingPathComponent:@"materials"] error:nil];
    
    self.workspace = nil;
    self.fileSystem = nil;
    self.declManager = nil;
    [super tearDown];
}

#pragma mark - Basics

- (void)testDeclDiscoveryAndParsing {
    NSError *error = nil;

    // Ask for a material that was written to 'test_suite.mtr' during setUp.
    // The manager should locate it in its scanned directory tree, allocate an idDeclBase,
    // load the text, and trigger the parse() method.
    idDeclBase *parsedMat = [self.declManager findType:DECL_MATERIAL name:@"textures/test_valid" makeDefault:NO error:&error];

    XCTAssertNil(error);
    XCTAssertNotNil(parsedMat, @"DeclManager should find and parse 'textures/test_valid' from the loose file");
    XCTAssertTrue([[parsedMat name] caseInsensitiveCompare:@"textures/test_valid"] == NSOrderedSame);
}

- (void)testMakeDefaultFallback {
    NSError *error = nil;

    // Request a material that does NOT exist, but pass makeDefault:YES (true).
    // It should return the same material (defaulted) instead of nil.
    idDeclBase *fallbackMat = [self.declManager findType:DECL_MATERIAL name:@"textures/garbage_missing" makeDefault:YES error:&error];

    XCTAssertNil(error);
    XCTAssertNotNil(fallbackMat, @"DeclManager must return a fallback decl when makeDefault is YES");
    XCTAssertTrue([[fallbackMat name] caseInsensitiveCompare:@"textures/garbage_missing"] == NSOrderedSame, @"The fallback decl should be the actual material");
}

- (void)testMakeDefaultStrict {
    NSError *error = nil;

    // Request a material that does NOT exist, and pass makeDefault:NO (false).
    // It must return nil, which the engine uses to check if optional decls exist.
    idDeclBase *missingMat = [self.declManager findType:DECL_MATERIAL name:@"textures/garbage_missing" makeDefault:NO error:&error];

    XCTAssertNil(error);
    XCTAssertNil(missingMat, @"DeclManager must return nil for missing decls when makeDefault is NO");
}

- (void)testDeclCaching {
    NSError *error = nil;
    // Requesting the same decl twice should return the exact same memory pointer,
    // proving the manager is caching them in its array/hash table and not re-parsing.
    idDeclBase *firstCall = [self.declManager findType:DECL_MATERIAL name:@"textures/test_valid" makeDefault:NO error:&error];
    XCTAssertNil(error);

    idDeclBase *secondCall = [self.declManager findType:DECL_MATERIAL name:@"textures/test_valid" makeDefault:NO error:&error];
    XCTAssertNil(error);

    XCTAssertNotNil(firstCall);
    XCTAssertEqualObjects(firstCall, secondCall, @"DeclManager must return the identical cached pointer for subsequent lookups");
}

#pragma mark - Create / rename / remove

- (void)testCreateNewDecl {
    NSString *name = @"textures/editor_created";
    NSString *fileName = @"materials/editor_created.mtr";

    idDeclBase *created = [self.declManager createNewDecl:DECL_MATERIAL
                                                 name:name
                                             fileName:fileName];

    XCTAssertNotNil(created, @"createNewDecl must return a decl");
    XCTAssertTrue([[created name] caseInsensitiveCompare:name] == NSOrderedSame);

    // Must be findable by name (hash / registry)
    NSError *error = nil;
    idDeclBase *found = [self.declManager findType:DECL_MATERIAL
                                          name:name
                                   makeDefault:NO
                                         error:&error];
    XCTAssertNil(error);
    XCTAssertNotNil(found);
    XCTAssertEqualObjects(created, found, @"Created decl must be the cached instance");

    // Must appear in type enumeration
    BOOL seen = NO;
    for (idDeclBase *d in [self.declManager declsOfType:DECL_MATERIAL]) {
        if (d == created || [[d name] caseInsensitiveCompare:name] == NSOrderedSame) {
            seen = YES;
            break;
        }
    }
    XCTAssertTrue(seen, @"Created decl must be visible in declsOfType:");
}

- (void)testCreateNewDeclDuplicateName {
    NSString *name = @"textures/dup_test";
    NSString *fileName = @"materials/dup_test.mtr";

    idDeclBase *first = [self.declManager createNewDecl:DECL_MATERIAL
                                               name:name
                                           fileName:fileName];
    XCTAssertNotNil(first);

    // Second create with same type+name: define expected policy and assert it.
    // Common policies: return existing, return nil, or replace.
    idDeclBase *second = [self.declManager createNewDecl:DECL_MATERIAL
                                                name:name
                                            fileName:fileName];

    // Prefer: refuse or return the same object — adjust if your API differs.
    XCTAssertTrue(second == nil || second == first,
                  @"Duplicate create should not insert a second registry entry");

    NSUInteger count = 0;
    for (idDeclBase *d in [self.declManager declsOfType:DECL_MATERIAL]) {
        if ([[d name] caseInsensitiveCompare:name] == NSOrderedSame)
            count++;
    }
    XCTAssertEqual(count, (NSUInteger)1, @"Only one decl may exist for a given type+name");
}

- (void)testRenameDecl {
    NSString *oldName = @"textures/rename_me";
    NSString *newName = @"textures/renamed";
    NSString *fileName = @"materials/rename_me.mtr";

    idDeclBase *created = [self.declManager createNewDecl:DECL_MATERIAL
                                                 name:oldName
                                             fileName:fileName];
    XCTAssertNotNil(created);

    BOOL ok = [self.declManager renameDecl:DECL_MATERIAL
                                  fromName:oldName
                                    toName:newName];
    XCTAssertTrue(ok, @"renameDecl should succeed for an existing decl");

    NSError *error = nil;

    idDeclBase *oldLookup = [self.declManager findType:DECL_MATERIAL
                                              name:oldName
                                       makeDefault:NO
                                             error:&error];
    XCTAssertNil(error);
    XCTAssertNil(oldLookup, @"Old name must no longer resolve");

    idDeclBase *newLookup = [self.declManager findType:DECL_MATERIAL
                                              name:newName
                                       makeDefault:NO
                                             error:&error];
    XCTAssertNil(error);
    XCTAssertNotNil(newLookup, @"New name must resolve");
    XCTAssertEqualObjects(created, newLookup, @"Rename should keep the same object identity");
    XCTAssertTrue([[newLookup name] caseInsensitiveCompare:newName] == NSOrderedSame);

    // Ordered enumeration should list new name only
    BOOL sawOld = NO, sawNew = NO;
    for (idDeclBase *d in [self.declManager declsOfType:DECL_MATERIAL]) {
        if ([[d name] caseInsensitiveCompare:oldName] == NSOrderedSame)
            sawOld = YES;
        if ([[d name] caseInsensitiveCompare:newName] == NSOrderedSame)
            sawNew = YES;
    }
    XCTAssertFalse(sawOld);
    XCTAssertTrue(sawNew);
}

- (void)testRenameDeclMissing {
    BOOL ok = [self.declManager renameDecl:DECL_MATERIAL
                                  fromName:@"textures/does_not_exist"
                                    toName:@"textures/whatever"];
    XCTAssertFalse(ok, @"Renaming a missing decl must fail");
}

- (void)testRenameDeclOntoExisting {
    NSString *a = @"textures/rename_a";
    NSString *b = @"textures/rename_b";

    XCTAssertNotNil([self.declManager createNewDecl:DECL_MATERIAL
                                               name:a
                                           fileName:@"materials/rename_a.mtr"]);
    XCTAssertNotNil([self.declManager createNewDecl:DECL_MATERIAL
                                               name:b
                                           fileName:@"materials/rename_b.mtr"]);

    BOOL ok = [self.declManager renameDecl:DECL_MATERIAL fromName:a toName:b];
    XCTAssertFalse(ok, @"Rename must not clobber an existing name");

    NSError *error = nil;
    XCTAssertNotNil([self.declManager findType:DECL_MATERIAL name:a makeDefault:NO error:&error]);
    XCTAssertNotNil([self.declManager findType:DECL_MATERIAL name:b makeDefault:NO error:&error]);
}

- (void)testRemoveDecl {
    NSString *name = @"textures/remove_me";
    NSString *fileName = @"materials/remove_me.mtr";

    idDeclBase *created = [self.declManager createNewDecl:DECL_MATERIAL
                                                 name:name
                                             fileName:fileName];
    XCTAssertNotNil(created);

    BOOL ok = [self.declManager removeDecl:DECL_MATERIAL name:name];
    XCTAssertTrue(ok);

    NSError *error = nil;
    idDeclBase *found = [self.declManager findType:DECL_MATERIAL
                                          name:name
                                   makeDefault:NO
                                         error:&error];
    XCTAssertNil(error);
    XCTAssertNil(found, @"Removed decl must not be findable");

    for (idDeclBase *d in [self.declManager declsOfType:DECL_MATERIAL]) {
        XCTAssertFalse([[d name] caseInsensitiveCompare:name] == NSOrderedSame,
                       @"Removed decl must not appear in enumeration");
    }
}

- (void)testRemoveDeclMissing {
    BOOL ok = [self.declManager removeDecl:DECL_MATERIAL name:@"textures/never_created"];
    XCTAssertFalse(ok, @"Removing a missing decl must fail");
}

- (void)testRemoveThenRecreate {
    NSString *name = @"textures/recycle";
    NSString *fileName = @"materials/recycle.mtr";

    idDeclBase *first = [self.declManager createNewDecl:DECL_MATERIAL
                                               name:name
                                           fileName:fileName];
    XCTAssertNotNil(first);
    XCTAssertTrue([self.declManager removeDecl:DECL_MATERIAL name:name]);

    idDeclBase *second = [self.declManager createNewDecl:DECL_MATERIAL
                                                name:name
                                            fileName:fileName];
    XCTAssertNotNil(second, @"Name must be reusable after remove");

    // After index removal, a new object is expected; pointer may differ
    NSError *error = nil;
    idDeclBase *found = [self.declManager findType:DECL_MATERIAL
                                          name:name
                                   makeDefault:NO
                                         error:&error];
    XCTAssertEqualObjects(second, found);
}

- (void)testCreateRenameRemoveRoundTrip {
    NSString *n1 = @"textures/round_one";
    NSString *n2 = @"textures/round_two";
    NSString *file = @"materials/round.mtr";

    idDeclBase *d = [self.declManager createNewDecl:DECL_MATERIAL name:n1 fileName:file];
    XCTAssertNotNil(d);
    XCTAssertTrue([self.declManager renameDecl:DECL_MATERIAL fromName:n1 toName:n2]);
    XCTAssertTrue([self.declManager removeDecl:DECL_MATERIAL name:n2]);

    NSError *error = nil;
    XCTAssertNil([self.declManager findType:DECL_MATERIAL name:n1 makeDefault:NO error:&error]);
    XCTAssertNil([self.declManager findType:DECL_MATERIAL name:n2 makeDefault:NO error:&error]);
}

#pragma mark - The game's decls

- (void)writeFixture:(NSString *)path contents:(NSString *)contents {
    NSString *fullPath = [self.fullGameDirPath stringByAppendingPathComponent:path];
    [[NSFileManager defaultManager] createDirectoryAtPath:[fullPath stringByDeletingLastPathComponent]
                              withIntermediateDirectories:YES attributes:nil error:nil];
    [contents writeToFile:fullPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

- (UDGameWorkspace *)startedWorkspaceWithSettings:(NSDictionary *)extra error:(NSError **)error {
    NSMutableDictionary *settings = [[self.workspace dictionaryRepresentation] mutableCopy];
    [settings addEntriesFromDictionary:extra];
    UDGameWorkspace *workspace = [[UDGameWorkspace alloc] initWithDictionary:settings rootDirectory:self.rootDir];
    return [workspace startup:error] ? workspace : nil;
}

- (void)testDoom3RegistersTheGamesDeclTypesAndFolders {
    [self writeFixture:@"def/ud_test.def" contents:
        @"entityDef ud_test_crate {\n"
         "\t\"inherit\" \"func_static\"\n"
         "\t\"model\" \"ud_test_crate\"\n"
         "}\n"
         "model ud_test_crate {\n"
         "\tmesh models/ud_test/crate.md5mesh\n"
         "}\n"
         "export ud_test {\n"
         "\toptions -prefix UD_\n"
         "}\n"
         "mapDef ud_test/yard {\n"
         "\t\"name\" \"Yard\"\n"
         "}\n"];
    [self writeFixture:@"sound/ud_test.sndshd" contents:
        @"ud_test_hum {\n\tminDistance 1\n\tmaxDistance 12\n\tsound/ud_test/hum.wav\n}\n"];
    [self writeFixture:@"fx/ud_test.fx" contents:
        @"fx fx/ud_test_spark {\n\t{\n\t\tduration 0.5\n\t\tlight \"lights/ud_test\", 1, 0.5, 0, 48\n\t}\n}\n"];
    [self writeFixture:@"af/ud_test.af" contents:
        @"articulatedFigure ud_test_crate {\n\tsettings {\n\t\tmodel \"ud_test_crate\"\n\t}\n}\n"];
    // idFileSystem::ListFiles lists the folder alone: Doom 3 never reads this.
    [self writeFixture:@"materials/nested/ud_test.mtr" contents:@"textures/ud_test_nested {\n}\n"];

    NSError *error = nil;
    UDGameWorkspace *workspace = [self startedWorkspaceWithSettings:@{} error:&error];
    for (NSString *folder in @[@"def", @"sound", @"fx", @"af", @"materials/nested"]) {
        [[NSFileManager defaultManager] removeItemAtPath:[self.fullGameDirPath stringByAppendingPathComponent:folder] error:nil];
    }
    XCTAssertNotNil(workspace, @"%@", error);
    idDeclManager *declManager = workspace.declManager;

    NSDictionary<NSString *, NSNumber *> *types = @{
        @"entityDef": @(DECL_ENTITYDEF), @"model": @(DECL_MODELDEF), @"export": @(DECL_MODELEXPORT),
        @"mapDef": @(DECL_MAPDEF), @"sound": @(DECL_SOUND), @"fx": @(DECL_FX),
        @"articulatedFigure": @(DECL_AF)
    };
    for (NSString *typeName in types) {
        XCTAssertEqual([declManager declTypeFromName:typeName], (declType_t)types[typeName].intValue, @"%@", typeName);
    }

    NSDictionary<NSString *, NSNumber *> *decls = @{
        @"ud_test_crate": @(DECL_ENTITYDEF), @"ud_test_hum": @(DECL_SOUND), @"fx/ud_test_spark": @(DECL_FX),
        @"ud_test/yard": @(DECL_MAPDEF)
    };
    for (NSString *name in decls) {
        idDeclBase *decl = [declManager findType:(declType_t)decls[name].intValue name:name makeDefault:NO error:&error];
        XCTAssertNotNil(decl, @"%@ should be read from its folder: %@", name, error);
    }
    XCTAssertNotNil([declManager findType:DECL_MODELDEF name:@"ud_test_crate" makeDefault:NO error:&error]);
    XCTAssertNotNil([declManager findType:DECL_AF name:@"ud_test_crate" makeDefault:NO error:&error]);
    // As in idDeclFile::LoadAndParse, the model exporter's decls are skipped:
    // the mapDef after it is still read.
    XCTAssertNil([declManager findType:DECL_MODELEXPORT name:@"ud_test" makeDefault:NO error:&error]);
    XCTAssertNil([declManager findType:DECL_MATERIAL name:@"textures/ud_test_nested" makeDefault:NO error:&error]);
}

- (void)testTheGameIsAWorkspaceSetting {
    XCTAssertEqual(self.workspace.game, UDGameTypeDoom3, @"a workspace that names no game is Doom 3's");
    XCTAssertEqualObjects(self.workspace.dictionaryRepresentation[@"game"], @"doom3");

    UDGameWorkspace *quake3 = [[UDGameWorkspace alloc] initWithDictionary:@{@"game": @"quake3"} rootDirectory:self.rootDir];
    XCTAssertEqual(quake3.game, UDGameTypeQuake3);
    XCTAssertEqualObjects(quake3.dictionaryRepresentation[@"game"], @"quake3");
    XCTAssertEqualObjects(quake3.gamedir, @"baseq3", @"what the settings leave out is the game's");
    XCTAssertEqualObjects(quake3.pakFileExtension, @"pk3");

    // another game takes its defaults along, and leaves what was set otherwise
    quake3.game = UDGameTypeRTCW;
    XCTAssertEqualObjects(quake3.gamedir, @"main");
    XCTAssertEqualObjects(quake3.pakFileExtension, @"pk3");
    quake3.gamedir = @"mymod";
    quake3.game = UDGameTypeDoom3;
    XCTAssertEqualObjects(quake3.gamedir, @"mymod");
    XCTAssertEqualObjects(quake3.pakFileExtension, @"pk4");
}

- (void)testAGameWithoutDeclsIsRefused {
    NSError *error = nil;
    XCTAssertNil([self startedWorkspaceWithSettings:@{@"game": @"quake2"} error:&error]);
    XCTAssertTrue([error.localizedDescription containsString:@"Quake 2"], @"%@", error);
}

#pragma mark - idTech 3's shaders

/// A fresh folder holding @a files (game path -> text) under its game
/// folders, and a started workspace of @a game over it.
- (UDGameWorkspace *)idTech3WorkspaceOfGame:(NSString *)game fsGame:(NSString *)fsGame
                                      files:(NSDictionary<NSString *, NSString *> *)files error:(NSError **)error {
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
                      [@"ud-shaders-" stringByAppendingString:[[NSUUID UUID] UUIDString]]];
    for (NSString *path in files) {
        NSString *full = [root stringByAppendingPathComponent:path];
        [[NSFileManager defaultManager] createDirectoryAtPath:[full stringByDeletingLastPathComponent]
                                  withIntermediateDirectories:YES attributes:nil error:NULL];
        [files[path] writeToFile:full atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    }
    if (self.scratchRoots == nil) self.scratchRoots = [NSMutableArray array];
    [self.scratchRoots addObject:root];
    UDGameWorkspace *workspace = [[UDGameWorkspace alloc] initWithDictionary:@{
        @"game": game, @"fs_basepath": root, @"fs_savepath": root, @"fs_cdpath": @"",
        @"fs_game": fsGame ?: @"", @"fs_caseSensitiveOS": @YES
    } rootDirectory:root];
    return [workspace startup:error] ? workspace : nil;
}

- (NSString *)textOfShader:(NSString *)name in:(UDGameWorkspace *)workspace {
    idDeclBase *decl = [workspace.declManager findType:DECL_SHADER name:name makeDefault:NO error:NULL];
    if (decl == nil) return nil;
    NSMutableData *text = [NSMutableData dataWithLength:[decl textLength] + 1];
    [decl text:text];
    return [NSString stringWithUTF8String:text.bytes];
}

- (void)testQuake3ReadsShaderNamesAsCOMParseExtDoes {
    NSError *error = nil;
    UDGameWorkspace *workspace = [self idTech3WorkspaceOfGame:@"quake3" fsGame:nil files:@{
        @"baseq3/scripts/ud_test.shader":
            @"// a shader file\n"
             "textures/ud-test/glass3\n{\n\tsurfaceparm trans\n}\n"
             "\"ud_icon/the fallen\"\n{\n\tnopicmip\n}\n"
             "textures/ud_test/commented\n{\n\t// } not the end\n\t{\n\t\tmap $lightmap\n\t}\n}\n"
             "textures/ud_test/after\n{\n\tsurfaceparm nodraw\n}\n"
             "textures/ud_test/+0monitor\n{\n\tsurfaceparm nodraw\n}\n"
             "textures/ud_test/it's\n{\n\tsurfaceparm nodraw\n}\n"
    } error:&error];
    XCTAssertNotNil(workspace, @"%@", error);
    XCTAssertNotNil([self textOfShader:@"textures/ud_test/+0monitor" in:workspace],
                    @"a word runs to the next whitespace: Quake 2's animated textures, converted");
    XCTAssertNotNil([self textOfShader:@"textures/ud_test/it's" in:workspace], @"a ' is no quote to COM_ParseExt");
    XCTAssertEqual(workspace.declManager.numDeclTypes > DECL_SHADER, YES);
    XCTAssertEqualObjects([workspace.declManager declNameFromType:DECL_SHADER], @"shader");

    XCTAssertTrue([[self textOfShader:@"textures/ud-test/glass3" in:workspace] containsString:@"trans"],
                  @"a '-' is part of a word, as in RTCW's textures/b-25/glass3");
    XCTAssertNotNil([self textOfShader:@"ud_icon/the fallen" in:workspace], @"a quoted name, as Team Arena's");
    XCTAssertTrue([[self textOfShader:@"textures/ud_test/commented" in:workspace] containsString:@"$lightmap"],
                  @"a brace in a comment does not end the shader (SkipBracedSection)");
    XCTAssertNotNil([self textOfShader:@"textures/ud_test/after" in:workspace]);
    XCTAssertNil([workspace.declManager findType:DECL_MATERIAL name:@"textures/ud_test/after" makeDefault:NO error:NULL],
                 @"Quake 3 has no Doom 3 decls");
}

- (void)testAShaderFileWithoutItsBracesIsIgnored {
    NSError *error = nil;
    UDGameWorkspace *workspace = [self idTech3WorkspaceOfGame:@"quake3" fsGame:nil files:@{
        @"baseq3/scripts/ud_good.shader": @"textures/ud_test/good\n{\n}\n",
        @"baseq3/scripts/ud_open.shader": @"textures/ud_test/fine\n{\n}\ntextures/ud_test/noopen\n\tsurfaceparm nodraw\n}\n",
        @"baseq3/scripts/ud_close.shader": @"textures/ud_test/alsofine\n{\n}\ntextures/ud_test/noclose\n{\n\tsurfaceparm nodraw\n",
    } error:&error];
    XCTAssertNotNil(workspace, @"%@", error);
    XCTAssertNotNil([self textOfShader:@"textures/ud_test/good" in:workspace]);
    XCTAssertNil([self textOfShader:@"textures/ud_test/fine" in:workspace], @"ioq3 ignores the whole file");
    XCTAssertNil([self textOfShader:@"textures/ud_test/alsofine" in:workspace], @"ioq3 ignores the whole file");
}

- (void)testTheLowestPriorityDefinitionWins {
    // FS_ListFiles lists the mod's files first; ScanAndLoadShaderFiles joins
    // them last file first and takes a name's first definition: base's. A
    // file of the same name replaces base's file altogether.
    NSError *error = nil;
    UDGameWorkspace *workspace = [self idTech3WorkspaceOfGame:@"quake3" fsGame:@"ud_mod" files:@{
        @"baseq3/scripts/ud_base.shader": @"textures/ud_test/twice\n{\n\tsurfaceparm nodraw\n}\n",
        @"ud_mod/scripts/ud_mod.shader": @"textures/ud_test/twice\n{\n\tsurfaceparm trans\n}\n",
        @"baseq3/scripts/ud_same.shader": @"textures/ud_test/replaced\n{\n\tsurfaceparm nodraw\n}\ntextures/ud_test/gone\n{\n}\n",
        @"ud_mod/scripts/ud_same.shader": @"textures/ud_test/replaced\n{\n\tsurfaceparm trans\n}\n",
    } error:&error];
    XCTAssertNotNil(workspace, @"%@", error);
    XCTAssertTrue([[self textOfShader:@"textures/ud_test/twice" in:workspace] containsString:@"nodraw"]);
    XCTAssertTrue([[self textOfShader:@"textures/ud_test/replaced" in:workspace] containsString:@"trans"]);
    XCTAssertNil([self textOfShader:@"textures/ud_test/gone" in:workspace]);
}

- (void)testEachIdTech3GameChecksItsShaderFilesItsOwnWay {
    NSError *error = nil;
    // iortcw keeps a file whose shader has no closing brace
    UDGameWorkspace *rtcw = [self idTech3WorkspaceOfGame:@"rtcw" fsGame:nil files:@{
        @"main/scripts/ud_close.shader": @"textures/ud_test/kept\n{\n}\ntextures/ud_test/noclose\n{\n\tsurfaceparm nodraw\n",
    } error:&error];
    XCTAssertNotNil(rtcw, @"%@", error);
    XCTAssertNotNil([self textOfShader:@"textures/ud_test/kept" in:rtcw]);

    // Jedi Academy: shaders/, and a line starting with '#' skipped
    UDGameWorkspace *jka = [self idTech3WorkspaceOfGame:@"jka" fsGame:nil files:@{
        @"base/shaders/ud_test.shader": @"#deprecated comment { here\ntextures/ud_test/jedi\n{\n\t# a comment\n\tsurfaceparm nodraw\n}\n",
        @"base/scripts/ud_test.shader": @"textures/ud_test/notjka\n{\n}\n",
    } error:&error];
    XCTAssertNotNil(jka, @"%@", error);
    XCTAssertTrue([[self textOfShader:@"textures/ud_test/jedi" in:jka] containsString:@"nodraw"]);
    XCTAssertNil([self textOfShader:@"textures/ud_test/notjka" in:jka]);
}

#pragma mark - Game profiles

- (void)testTheBuiltInProfilesAreTheGames {
    NSArray *identifiers = [[UDGameProfile builtInProfiles] valueForKey:@"identifier"];
    XCTAssertEqualObjects(identifiers, (@[ @"doom3", @"quake3", @"rtcw", @"jka", @"quake1", @"quake2", @"daikatana" ]),
                          @"each a JSON file of Games/, compiled in");
    for (UDGameProfile *profile in [UDGameProfile builtInProfiles]) {
        UDGame *game = [UDGame gameWithType:profile.engine];
        XCTAssertEqualObjects(game.identifier, profile.identifier, @"a built-in profile is its engine's");
        XCTAssertTrue(profile.defaultGameDirectory.length > 0 && profile.pakFileExtension.length > 0,
                      @"a built-in profile is where its game's folder and paks are");
        XCTAssertEqualObjects(profile.displayName, game.displayName, @"the engine's name is its built-in profile's");
        for (NSDictionary *declType in profile.declTypes) {
            XCTAssertTrue([[idDeclManager formatsOfDeclTypeNamed:declType[@"type"]] containsObject:declType[@"format"]], @"%@", declType);
        }
    }
    UDGameProfile *doom3 = [UDGameProfile builtInProfileWithIdentifier:@"doom3"];
    XCTAssertEqual(doom3.declTypes.count, 15u, @"idDeclManagerLocal::Init's and idGameLocal::Init's");
    XCTAssertEqual(doom3.declFolders.count, 8u);
    XCTAssertEqual([[UDGameProfile builtInProfileWithIdentifier:@"jka"] dialectOfDeclType:@"shader"], UDGameTypeJediAcademy);
    XCTAssertEqual([UDGameProfile builtInProfileWithIdentifier:@"rtcw"].shaderDialect, UDGameTypeRTCW);
    XCTAssertEqual([UDGameProfile builtInProfileWithIdentifier:@"doom3"].shaderDialect, UDGameTypeDoom3, @"no shaders: its engine");
    XCTAssertEqualObjects([UDGameProfile builtInProfileWithIdentifier:@"quake3"].defaultGameDirectory, @"baseq3");
    XCTAssertEqualObjects([UDGameProfile builtInProfileWithIdentifier:@"rtcw"].defaultGameDirectory, @"main");
    XCTAssertEqualObjects([UDGameProfile builtInProfileWithIdentifier:@"jka"].defaultGameDirectory, @"base");
    XCTAssertEqualObjects([UDGameProfile builtInProfileWithIdentifier:@"doom3"].pakFileExtension, @"pk4");
    // a profile file without "extends" or "fileSystem": its engine's built-in one's
    NSError *error = nil;
    UDGameProfile *bare = [UDGameProfile profileWithDictionary:@{ @"name": @"Bare", @"engine": @"rtcw" } identifier:@"bare.json"
                                                      inFolder:nil error:&error];
    XCTAssertNotNil(bare, @"%@", error);
    XCTAssertEqualObjects(bare.defaultGameDirectory, @"main");
    XCTAssertEqualObjects(bare.pakFileExtension, @"pk3");
    XCTAssertEqual(bare.shaderDialect, UDGameTypeRTCW, @"no shader decl type: its engine");
    XCTAssertEqual([UDGameProfile builtInProfileOfGame:UDGameTypeRTCW].engine, UDGameTypeRTCW);
}

- (void)testAProfilesAssetsSayWhereAKindsFilesAre {
    UDGameProfile *doom3 = [UDGameProfile builtInProfileWithIdentifier:@"doom3"];
    XCTAssertTrue([[doom3 assetFoldersOfKind:@"image"] containsObject:@"textures"]);
    XCTAssertTrue([[doom3 assetExtensionsOfKind:@"image"] containsObject:@".tga"]);
    XCTAssertEqualObjects([doom3 assetFoldersOfKind:@"program"], @[@"glprogs"]);
    XCTAssertEqualObjects([doom3 assetExtensionsOfKind:@"video"], @[@".roq"]);
    XCTAssertEqualObjects([doom3 assetFoldersOfKind:@"none"], @[], @"a kind it does not name: none");
    XCTAssertTrue([[[UDGameProfile builtInProfileWithIdentifier:@"jka"] assetExtensionsOfKind:@"model"] containsObject:@".glm"]);
    for (NSString *game in @[@"quake2", @"daikatana"]) {
        UDGameProfile *profile = [UDGameProfile builtInProfileWithIdentifier:game];
        XCTAssertEqualObjects([profile assetFoldersOfKind:@"image"], @[@"pics"], @"%@", game);
        XCTAssertEqualObjects([profile assetExtensionsOfKind:@"image"], (@[@".pcx", @".tga"]), @"%@", game);
        XCTAssertEqualObjects([profile assetFoldersOfKind:@"sound"], @[@"sound"], @"%@", game);
    }
    XCTAssertEqualObjects([[UDGameProfile builtInProfileWithIdentifier:@"quake2"] assetExtensionsOfKind:@"model"], @[@".md2"]);
    XCTAssertEqualObjects([[UDGameProfile builtInProfileWithIdentifier:@"daikatana"] assetExtensionsOfKind:@"model"], (@[@".dkm", @".md2"]),
                          @"Daikatana's own models, and Quake 2's");
    UDGameProfile *quake1 = [UDGameProfile builtInProfileWithIdentifier:@"quake1"];
    XCTAssertEqualObjects([quake1 assetFoldersOfKind:@"image"], @[@"gfx"]);
    XCTAssertEqualObjects([quake1 assetExtensionsOfKind:@"image"], @[@".lmp"]);
    XCTAssertEqualObjects([quake1 assetFoldersOfKind:@"model"], @[@"progs"]);
    XCTAssertEqualObjects([quake1 assetExtensionsOfKind:@"model"], @[@".mdl"]);
    XCTAssertEqualObjects([quake1 assetExtensionsOfKind:@"sound"], @[@".wav"]);

    NSError *error = nil;
    UDGameProfile *bare = [UDGameProfile profileWithDictionary:@{ @"name": @"Bare", @"engine": @"rtcw" } identifier:@"bare.json"
                                                      inFolder:nil error:&error];
    XCTAssertEqualObjects([bare assetFoldersOfKind:@"sound"],
                          [[UDGameProfile builtInProfileWithIdentifier:@"rtcw"] assetFoldersOfKind:@"sound"], @"left out: its engine's");
    NSDictionary *ownKeys = @{ @"name": @"Own", @"engine": @"quake3",
                               @"assets": @{ @"sound": @{ @"folders": @[@"sfx"], @"extensions": @[@".wav"] } } };
    UDGameProfile *own = [UDGameProfile profileWithDictionary:ownKeys identifier:@"own.json" inFolder:nil error:&error];
    XCTAssertNotNil(own, @"%@", error);
    XCTAssertEqualObjects([own assetFoldersOfKind:@"sound"], @[@"sfx"]);
    XCTAssertEqualObjects([own assetFoldersOfKind:@"image"], @[], @"its own replace the engine's whole");
    error = nil;
    NSDictionary *bad = @{ @"name": @"Bad", @"engine": @"quake3", @"assets": @{ @"sound": @{ @"folders": @"sfx" } } };
    XCTAssertNil([UDGameProfile profileWithDictionary:bad identifier:@"bad.json" inFolder:nil error:&error]);
    XCTAssertTrue([error.localizedDescription containsString:@"assets"], @"%@", error);
}

/// A workspace of @a settings over the files @a files (paths under a fresh
/// folder, the base path, which is also "profileFolder").
- (UDGameWorkspace *)workspaceOfSettings:(NSDictionary *)settings files:(NSDictionary<NSString *, NSString *> *)files
                                   error:(NSError **)error {
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
                      [@"ud-profiles-" stringByAppendingString:[[NSUUID UUID] UUIDString]]];
    for (NSString *path in files) {
        NSString *full = [root stringByAppendingPathComponent:path];
        [[NSFileManager defaultManager] createDirectoryAtPath:[full stringByDeletingLastPathComponent]
                                  withIntermediateDirectories:YES attributes:nil error:NULL];
        [files[path] writeToFile:full atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    }
    if (self.scratchRoots == nil) self.scratchRoots = [NSMutableArray array];
    [self.scratchRoots addObject:root];
    NSMutableDictionary *all = [@{ @"fs_basepath": root, @"fs_savepath": root, @"fs_cdpath": @"", @"fs_game": @"",
                                   @"fs_caseSensitiveOS": @YES, @"profileFolder": root } mutableCopy];
    [all addEntriesFromDictionary:settings];
    UDGameWorkspace *workspace = [[UDGameWorkspace alloc] initWithDictionary:all rootDirectory:root];
    return [workspace startup:error] ? workspace : nil;
}

- (void)testAModsProfileMixesTheGamesDecls {
    // a Spearmint mod with Doom 3's entity defs: Quake 3's engine and
    // shaders, Doom 3's entityDef read from def/, a file of Jedi Academy's
    NSString *profile =
        @"{ \"extends\": \"quake3\", \"name\": \"Mixed Mod\",\n"
         "  \"declTypes\": [ { \"type\": \"shader\", \"format\": \"quake3\" }, { \"type\": \"entityDef\", \"format\": \"doom3\" } ],\n"
         "  \"declFolders\": [ { \"folder\": \"scripts\", \"extension\": \".shader\", \"type\": \"shader\" },\n"
         "                     { \"folder\": \"def\", \"extension\": \".def\", \"type\": \"entityDef\" } ],\n"
         "  \"files\": [ { \"folder\": \"effects\", \"extension\": \".efx\", \"format\": \"jka.efx\" } ] }\n";
    NSError *error = nil;
    UDGameWorkspace *workspace = [self workspaceOfSettings:@{ @"game": @"profiles/mixed.json" } files:@{
        @"profiles/mixed.json": profile,
        @"baseq3/scripts/ud_test.shader": @"textures/ud_test/mixed\n{\n\tsurfaceparm nodraw\n}\n",
        @"baseq3/def/ud_test.def": @"entityDef ud_test_mixed {\n\t\"spawnclass\" \"idStaticEntity\"\n}\n",
    } error:&error];
    XCTAssertNotNil(workspace, @"%@", error);
    XCTAssertEqual(workspace.game, UDGameTypeQuake3, @"its engine, Quake 3's");
    XCTAssertEqualObjects(workspace.profile.displayName, @"Mixed Mod");
    XCTAssertEqualObjects(workspace.gamedir, @"baseq3", @"\"fileSystem\" its base's");
    XCTAssertEqualObjects(workspace.dictionaryRepresentation[@"game"], @"profiles/mixed.json", @"saved as it was named");
    XCTAssertNil(workspace.dictionaryRepresentation[@"profileFolder"], @"the project's, not saved");
    XCTAssertEqual(workspace.declManager.shaderDialect, UDGameTypeQuake3);
    XCTAssertEqual(workspace.declManager.shaderDialect, workspace.profile.shaderDialect, @"the profile's, asked");
    XCTAssertNotNil([self textOfShader:@"textures/ud_test/mixed" in:workspace]);
    XCTAssertNotNil([workspace.declManager findType:DECL_ENTITYDEF name:@"ud_test_mixed" makeDefault:NO error:NULL],
                    @"Doom 3's entity defs beside Quake 3's shaders");
    XCTAssertNil([workspace.declManager findType:DECL_MATERIAL name:@"textures/ud_test/mixed" makeDefault:NO error:NULL],
                 @"no Doom 3 decl type it does not name");
    // its keys replace its base's whole: its files are its one entry
    XCTAssertEqual(workspace.profile.files.count, 1u);
    XCTAssertEqualObjects([workspace.profile fileEntriesOfPath:@"effects/env/fire.efx"].firstObject.format, @"jka.efx");
    XCTAssertEqual([workspace.profile fileEntriesOfPath:@"ui/main.menu"].count, 0u, @"Quake 3's menus are not its");
}

- (void)testAProfilesMistakesAreSaid {
    NSDictionary *cases = @{
        @"{ \"name\": \"X\", \"engine\": \"quake9\" }": @"engine",
        @"{ \"engine\": \"quake3\" }": @"name",
        @"{ \"extends\": \"quake3\", \"name\": \"X\", \"declTypes\": [ { \"type\": \"materials\", \"format\": \"doom3\" } ], \"declFolders\": [] }": @"no decl type materials",
        @"{ \"extends\": \"quake3\", \"name\": \"X\", \"declTypes\": [ { \"type\": \"shader\", \"format\": \"doom3\" } ] }": @"no format doom3",
        @"{ \"extends\": \"loop.json\", \"name\": \"X\" }": @"extends itself",
        @"{ \"extends\": \"nowhere.json\", \"name\": \"X\" }": @"nowhere.json",
        @"{ \"extends\": \"quake3\", \"name\": \"X\", \"declFolders\": [ { \"folder\": \"def\", \"extension\": \".def\", \"type\": \"entityDef\" } ] }": @"entityDef",
        @"{ \"extends\": \"quake3\", \"name\": \"X\", \"declTypes\": [ { \"type\": \"entityDef\", \"format\": \"doom3\" } ] }": @"the folder scripts has decls of the type shader",
        @"{ \"extends\": \"quake3\", \"name\": \"X\", \"files\": [ { \"format\": \"jka.efx\" } ] }": @"no \"extension\"",
        @"not json": @"JSON",
    };
    for (NSString *text in cases) {
        NSError *error = nil;
        XCTAssertNil([self workspaceOfSettings:@{ @"game": @"loop.json" } files:@{ @"loop.json": text } error:&error], @"%@", text);
        XCTAssertTrue([error.localizedDescription containsString:cases[text]], @"%@: %@", text, error.localizedDescription);
    }
    NSError *error = nil;
    XCTAssertNil([self workspaceOfSettings:@{ @"game": @"quake9" } files:@{} error:&error]);
    XCTAssertTrue([error.localizedDescription containsString:@"built-in"], @"%@", error.localizedDescription);
}

/// The retail installs (read only): $UD_QUAKE3_PATH, $UD_RTCW_PATH,
/// $UD_JKA_PATH, defaulting to /Volumes/ExtraSSD/games; none, nothing checked.
- (void)testTheRetailShadersAreAllRead {
    NSDictionary *env = [[NSProcessInfo processInfo] environment];
    NSArray *cases = @[
        // game, install, its variable, game folder, fs_game, distinct shaders
        @[@"quake3", @"quake-iii-arena", @"UD_QUAKE3_PATH", @"baseq3", @"", @1434],
        @[@"quake3", @"quake-iii-arena", @"UD_QUAKE3_PATH", @"baseq3", @"missionpack", @2113],
        // with the "}" ui_wolf.shader ends in, which iortcw also takes for
        // a name (its check warns of it and keeps the file)
        @[@"rtcw", @"Return to Castle Wolfenstein", @"UD_RTCW_PATH", @"main", @"", @3755],
        @[@"jka", @"Jedi Academy", @"UD_JKA_PATH", @"base", @"", @3365],
    ];
    for (NSArray *c in cases) {
        NSString *install = env[c[2]] ?: [@"/Volumes/ExtraSSD/games" stringByAppendingPathComponent:c[1]];
        // the folder as the install spells it (RTCW's is "Main")
        NSString *gamedir = nil;
        for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:install error:NULL]) {
            if ([name caseInsensitiveCompare:c[3]] == NSOrderedSame) gamedir = name;
        }
        if (gamedir == nil) {
            NSLog(@"no %@ install at %@ (set %@); not checked", c[0], install, c[2]);
            continue;
        }
        NSString *save = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
        UDGameWorkspace *workspace = [[UDGameWorkspace alloc] initWithDictionary:@{
            @"game": c[0], @"gamedir": gamedir, @"fs_basepath": install, @"fs_savepath": save,
            @"fs_cdpath": @"", @"fs_game": c[4], @"fs_caseSensitiveOS": @NO
        } rootDirectory:install];
        NSError *error = nil;
        XCTAssertTrue([workspace startup:&error], @"%@: %@", c, error);
        NSUInteger count = 0;
        for (idDeclBase *decl in [workspace.declManager declsOfType:DECL_SHADER]) {
            (void)decl;
            count++;
        }
        XCTAssertEqual(count, [c[5] unsignedIntegerValue], @"%@ %@", c[0], c[4]);
        [workspace shutdown];
        [[NSFileManager defaultManager] removeItemAtPath:save error:NULL];
    }
}

@end
