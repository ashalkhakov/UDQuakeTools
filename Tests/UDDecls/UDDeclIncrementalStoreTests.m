/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDDeclIncrementalStoreTests.m
 *
 * Exercises the Core Data decl editing stack end to end: managed objects are
 * fetched from a workspace-backed context, mutated, and saved — and every
 * test asserts against the decl file actually written to disk. PDAs cover
 * the child-decl relationship fixup (pda_email/pda_audio/pda_video lines),
 * particles cover the transient structured `stages` attribute.
 */

#import <XCTest/XCTest.h>
#ifdef GNUSTEP
#import <AppKit/AppKit.h>
#endif
#import <CoreData/CoreData.h>

#import "UDGameWorkspace.h"
#import "idDeclManager.h"
#import "UDDeclManagedObjects.h"
#import "UDDeclIncrementalStore.h"
#import "UDDeclTextChecker.h"
#import "UDMaterialParser.h"
#import "UDImageProgram.h"
#import "UDSourceTokens.h"
#import "UDParticleModel.h"
#import "UDSoftwareRenderer.h"
#import "UDFXModel.h"
#import "UDARBProgram.h"
#import "UDDeclReferences.h"

@interface UDDeclIncrementalStoreTests : XCTestCase <UDDeclWorld>
@property (nonatomic, strong) NSString *rootDir;
@property (nonatomic, strong) NSString *fullGameDirPath;
@property (nonatomic, strong) UDGameWorkspace *workspace;
@property (nonatomic, strong) NSManagedObjectContext *context;
@end

static NSString *const UDMaterialFixture =
    @"table glowTable { { 0, 1 } }\n"
     "table sinTable { { 0, 1, 0, -1 } }\n"
     "table cosTable { { 1, 0, -1, 0 } }\n"
     "\n"
     "textures/test/wall\n"
     "{\n"
     "\t// a wall\n"
     "\tqer_editorimage\ttextures/test/wall_ed\n"
     "\tdescription \"A wall\"\n"
     "\tmetal\n"
     "\n"
     "\tdiffusemap\ttextures/test/wall_d\n"
     "\t{\n"
     "\t\tblend\tadd\n"
     "\t\tmap\ttextures/test/glow\n"
     "\t\trgb\tglowTable[ time ]\n"
     "\t\tscroll\ttime, 0\n"
     "\t\tscroll\t0, time\n"
     "\t}\n"
     "\ttwoSided\n"
     "}\n";

@implementation UDDeclIncrementalStoreTests

- (void)setUp {
    [super setUp];

    // A unique root per test keeps runs independent of each other.
    self.rootDir = [NSTemporaryDirectory() stringByAppendingPathComponent:
                    [NSString stringWithFormat:@"UDDeclStoreTests-%@", [NSUUID UUID].UUIDString]];
    NSString *gameDir = @"base";
    self.fullGameDirPath = [self.rootDir stringByAppendingPathComponent:gameDir];

    NSFileManager *fileManager = [NSFileManager defaultManager];
    [fileManager createDirectoryAtPath:[self.fullGameDirPath stringByAppendingPathComponent:@"newpdas"]
           withIntermediateDirectories:YES attributes:nil error:nil];
    [fileManager createDirectoryAtPath:[self.fullGameDirPath stringByAppendingPathComponent:@"particles"]
           withIntermediateDirectories:YES attributes:nil error:nil];
    [fileManager createDirectoryAtPath:[self.fullGameDirPath stringByAppendingPathComponent:@"materials"]
           withIntermediateDirectories:YES attributes:nil error:nil];
    [self writeGameFile:@"materials/test.mtr" contents:UDMaterialFixture];

    NSString *pdaFixture =
        @"pda test/pda1 {\n"
         "\tname \"Test PDA\"\n"
         "\tfullname \"Testy McTest\"\n"
         "\ticon \"icon1\"\n"
         "\tid \"1234-AB\"\n"
         "\tpost \"Tester\"\n"
         "\ttitle \"PDA Title\"\n"
         "\tsecurity \"none\"\n"
         "\tpda_email test/email1\n"
         "\tpda_audio test/audio1\n"
         "\tpda_video test/video1\n"
         "}\n"
         "\n"
         "email test/email1 {\n"
         "\tsubject \"Hello\"\n"
         "\tto \"you\"\n"
         "\tfrom \"me\"\n"
         "\tdate \"3/11/2145\"\n"
         "\ttext {\n"
         "\t\t\"line one\"\n"
         "\t}\n"
         "\timage \"pic\"\n"
         "}\n"
         "\n"
         "audio test/audio1 {\n"
         "\tname \"Audio One\"\n"
         "\taudio \"sound/test.wav\"\n"
         "\tinfo \"info text\"\n"
         "\tpreview \"prev\"\n"
         "}\n"
         "\n"
         "video test/video1 {\n"
         "\tname \"Video One\"\n"
         "\tpreview \"p\"\n"
         "\tvideo \"video/test.roq\"\n"
         "\tinfo \"i\"\n"
         "\taudio \"sound/v.wav\"\n"
         "}\n"
         "\n"
         // Real game data routinely omits optional fields (no date, no
         // image); regression coverage for the NSNull-in-attribute crash.
         "email test/email_sparse {\n"
         "\tsubject \"Sparse\"\n"
         "\tto \"a\"\n"
         "\tfrom \"b\"\n"
         "\ttext {\n"
         "\t\t\"x\"\n"
         "\t}\n"
         "}\n";
    [self writeGameFile:@"newpdas/test.pda" contents:pdaFixture];
    // A PDA naming an email no file defines.
    [self writeGameFile:@"newpdas/dangling.pda"
               contents:@"pda test/dangling {\n\tname \"Dangling\"\n\tpda_email test/no_such_email\n}\n"];

    NSString *particleFixture =
        @"particle testfx {\n"
         "\tdepthHack\t1\n"
         "\t{\n"
         "\t\tcount\t\t\t\t10\n"
         "\t\tmaterial\t\t\ttextures/particles/dust\n"
         "\t\ttime\t\t\t\t2.000\n"
         "\t\tcycles\t\t\t\t0.000\n"
         "\t\tbunching\t\t\t1.000\n"
         "\t\tdistribution\t\trect 4.000 4.000 0.000 \n"
         "\t\tdirection\t\t\tcone \"90.000\" \n"
         "\t\torientation\t\t\tview \n"
         "\t\tspeed\t\t\t\t \"150.000\" \n"
         "\t\tsize\t\t\t\t \"4.000\" \n"
         "\t\taspect\t\t\t\t \"1.000\" \n"
         "\t\trandomDistribution\t\t\t\t1\n"
         "\t\tboundsExpansion\t\t\t\t0.000\n"
         "\t\tfadeIn\t\t\t\t0.100\n"
         "\t\tfadeOut\t\t\t\t0.250\n"
         "\t\tfadeIndex\t\t\t\t0.000\n"
         "\t\tcolor \t\t\t\t1.000 1.000 1.000 1.000\n"
         "\t\tfadeColor \t\t\t0.000 0.000 0.000 0.000\n"
         "\t\toffset \t\t\t\t0.000 0.000 0.000\n"
         "\t\tgravity \t\t\t1.000\n"
         "\t}\n"
         "}\n";
    [self writeGameFile:@"particles/test.prt" contents:particleFixture];

    // A sound shader using most of what ParseShader reads.
    [fileManager createDirectoryAtPath:[self.fullGameDirPath stringByAppendingPathComponent:@"sound"]
           withIntermediateDirectories:YES attributes:nil error:nil];
    [self writeGameFile:@"sound/test.sndshd" contents:
        @"test_door {\n"
         "\tdescription \"Door opening\"\n"
         "\tminDistance 2\n"
         "\tmaxDistance 30\n"
         "\tvolume -4\n"
         "\tshakes\n"
         "\treverb 1, 2\n"
         "\tno_dups\n"
         "\tmask_left\n"
         "\tleadin sound/test/door_start.wav\n"
         "\tsound\\test\\door1.wav\n"
         "\tsound/test/door2.ogg\n"
         "}\n"
         "\n"
         "test_hum {\n"
         "\tsound/test/hum.wav\n"
         "}\n"];

    // An entityDef inheriting from one that inherits in turn.
    [fileManager createDirectoryAtPath:[self.fullGameDirPath stringByAppendingPathComponent:@"def"]
           withIntermediateDirectories:YES attributes:nil error:nil];
    [self writeGameFile:@"def/test.def" contents:
        @"entityDef test_base {\n"
         "\t\"editor_usage\"\t\t\"Something that stands.\"\n"
         "\t\"editor_var health\"\t\"How much it takes.\"\n"
         "\t\"editor_bool solid\"\t\"Whether it blocks.\"\n"
         "\t\"health\"\t\t\"100\"\n"
         "\t\"solid\"\t\t\t\"1\"\n"
         "}\n"
         "\n"
         "entityDef test_crate {\n"
         "\t\"inherit\"\t\t\"test_base\"\n"
         "\t\"health\"\t\t\"50\"\n"
         "\t\"model\"\t\t\t\"models/test/crate.lwo\"\n"
         "}\n"
         "\n"
         "entityDef test_small_crate {\n"
         "\t\"inherit\"\t\t\"test_crate\"\n"
         "\t\"model\"\t\t\t\"models/test/small_crate.lwo\"\n"
         "}\n"];

    NSDictionary *dict = @{
        @"fs_basepath": self.rootDir,
        @"fs_savepath": self.rootDir,
        @"fs_cdpath": self.rootDir,
        @"fs_game": gameDir,
        @"fs_debug": @"0",
        @"fs_restrict": @"0",
        @"fs_copyfiles": @"0",
        @"fs_caseSensitiveOS": @"1",
    };
    self.workspace = [[UDGameWorkspace alloc] initWithDictionary:dict rootDirectory:self.rootDir];

    NSError *error = nil;
    XCTAssertTrue([self.workspace startup:&error], @"workspace startup failed: %@", error);

    // Editing contexts are per-document now: each one comes fresh off the
    // workspace's shared store coordinator.
    self.context = [self.workspace newDeclEditingContextWithError:&error];
    XCTAssertNotNil(self.context, @"the decl editing context (model, coordinator, store) must come up: %@", error);
}

- (void)tearDown {
    [self.workspace shutdown];
    self.workspace = nil;
    self.context = nil;
    [[NSFileManager defaultManager] removeItemAtPath:self.rootDir error:nil];
    [super tearDown];
}

#pragma mark - Helpers

- (void)writeGameFile:(NSString *)relativePath contents:(NSString *)contents {
    NSString *path = [self.fullGameDirPath stringByAppendingPathComponent:relativePath];
    XCTAssertTrue([contents writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil],
                  @"could not write fixture %@", relativePath);
}

- (NSString *)contentsOfGameFile:(NSString *)relativePath {
    NSString *path = [self.fullGameDirPath stringByAppendingPathComponent:relativePath];
    NSString *contents = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    XCTAssertNotNil(contents, @"could not read %@", relativePath);
    return contents ?: @"";
}

- (__kindof UDDeclBase *)declWithTypeName:(NSString *)typeName name:(NSString *)name {
    NSError *error = nil;
    UDDeclBase *object = [UDDeclBase ud_declWithTypeName:typeName name:name inContext:self.context error:&error];
    XCTAssertNil(error);
    return object;
}

- (UDDeclFile *)declFileNamed:(NSString *)fileName {
    NSFetchRequest *request = [NSFetchRequest fetchRequestWithEntityName:@"DeclFile"];
    request.predicate = [NSPredicate predicateWithFormat:@"fileName ==[c] %@", fileName];
    NSArray *results = [self.context executeFetchRequest:request error:nil];
    return results.firstObject;
}

- (BOOL)saveContext {
    NSError *error = nil;
    BOOL saved = [self.context save:&error];
    XCTAssertTrue(saved, @"context save failed: %@", error);
    return saved;
}

#pragma mark - Fetching

- (void)testFetchPDAWithRelationships {
    UDDeclPDA *pda = [self declWithTypeName:@"pda" name:@"test/pda1"];
    XCTAssertNotNil(pda);
    XCTAssertEqualObjects(pda.pdaName, @"Test PDA");
    XCTAssertEqualObjects(pda.fullName, @"Testy McTest");
    XCTAssertEqualObjects(pda.ident, @"1234-AB");

    XCTAssertEqual(pda.emails.count, (NSUInteger)1);
    XCTAssertEqual(pda.audios.count, (NSUInteger)1);
    XCTAssertEqual(pda.videos.count, (NSUInteger)1);

    UDDeclEmail *email = pda.emails.anyObject;
    XCTAssertEqualObjects(email.name, @"test/email1");
    XCTAssertEqualObjects(email.subject, @"Hello");
    XCTAssertEqualObjects(email.from, @"me");
    XCTAssertEqualObjects(email.body, @"line one");
}

/// A child decl another names but no file defines: its name, and nothing
/// else — not a fault that cannot be fulfilled (Apple's Core Data raises on
/// one) — and the reference can be taken off and saved.
- (void)testAChildNoFileDefinesHasOnlyItsName {
    UDDeclPDA *pda = [self declWithTypeName:@"pda" name:@"test/dangling"];
    XCTAssertNotNil(pda);
    XCTAssertEqual(pda.emails.count, (NSUInteger)1);
    UDDeclEmail *missing = nil;
    for (UDDeclEmail *email in pda.emails) {
        if ([email.name isEqualToString:@"test/no_such_email"]) missing = email;
    }
    XCTAssertNotNil(missing, @"%@", [pda.emails valueForKey:@"name"]);
    XCTAssertNil(missing.subject);

    [[pda mutableSetValueForKey:@"emails"] removeObject:missing];
    NSError *error = nil;
    XCTAssertTrue([self.context save:&error], @"%@", error);
    NSString *written = [NSString stringWithContentsOfFile:[self.fullGameDirPath stringByAppendingPathComponent:@"newpdas/dangling.pda"]
                                                  encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertFalse([written containsString:@"no_such_email"], @"%@", written);
    XCTAssertTrue([written containsString:@"Dangling"], @"the rest of the PDA stays:\n%@", written);
}

- (void)testFetchParticleStages {
    UDDeclParticle *particle = [self declWithTypeName:@"particle" name:@"testfx"];
    XCTAssertNotNil(particle);
    XCTAssertEqualWithAccuracy(particle.depthHack, 1.0f, 0.0001f);

    XCTAssertEqual(particle.stages.count, (NSUInteger)1);
    UDParticleStage *stage = particle.stages.firstObject;
    XCTAssertEqual(stage.totalParticles, 10);
    XCTAssertEqualObjects(stage.material, @"textures/particles/dust");
    XCTAssertEqualWithAccuracy(stage.particleLife, 2.0f, 0.0001f);
    XCTAssertEqualWithAccuracy(stage.speedFrom, 150.0f, 0.0001f);
    XCTAssertEqualWithAccuracy(stage.gravity, 1.0f, 0.0001f);
    XCTAssertTrue(stage.randomDistribution);
}

#pragma mark - Update

- (void)testUpdatePDAFieldWritesToDisk {
    UDDeclPDA *pda = [self declWithTypeName:@"pda" name:@"test/pda1"];
    pda.post = @"Chief Tester";
    [self saveContext];

    NSString *onDisk = [self contentsOfGameFile:@"newpdas/test.pda"];
    XCTAssertTrue([onDisk containsString:@"post \"Chief Tester\""]);
    // The relationship fixup must survive an attribute edit.
    XCTAssertTrue([onDisk containsString:@"pda_email \"test/email1\""]);
    XCTAssertTrue([onDisk containsString:@"pda_audio \"test/audio1\""]);
    XCTAssertTrue([onDisk containsString:@"pda_video \"test/video1\""]);
}

// Decls parsed from real game data often lack optional fields entirely. The
// store must materialize those attributes as nil (omitted from the incremental
// store node) — NOT as NSNull, which used to sit in the row cache until the
// first save's validateForUpdate: crashed with -[NSNull length].
- (void)testUpdateDeclWithMissingOptionalFieldsSaves {
    UDDeclEmail *email = [self declWithTypeName:@"email" name:@"test/email_sparse"];
    XCTAssertNotNil(email);
    XCTAssertNil(email.image, @"a missing field must come back as nil, not NSNull");
    XCTAssertNil(email.date, @"a missing field must come back as nil, not NSNull");

    email.subject = @"Sparse Edited";
    [self saveContext]; // must not throw in validation

    NSString *onDisk = [self contentsOfGameFile:@"newpdas/test.pda"];
    XCTAssertTrue([onDisk containsString:@"subject \"Sparse Edited\""]);
}

- (void)testUpdateParticleStageWritesToDisk {
    UDDeclParticle *particle = [self declWithTypeName:@"particle" name:@"testfx"];
    UDParticleStage *stage = particle.stages.firstObject;
    XCTAssertNotNil(stage);

    stage.gravity = 2.5f;
    stage.totalParticles = 42;
    // Transient structured attribute: replace the array wholesale so the
    // object registers as changed.
    particle.stages = @[stage];
    [self saveContext];

    NSString *onDisk = [self contentsOfGameFile:@"particles/test.prt"];
    XCTAssertTrue([onDisk containsString:@"count\t\t\t\t42"]);
    XCTAssertTrue([onDisk containsString:@"2.500"]);
    XCTAssertTrue([onDisk containsString:@"particle testfx {"]);
}

#pragma mark - Rename

- (void)testRenamePDAWritesToDisk {
    UDDeclPDA *pda = [self declWithTypeName:@"pda" name:@"test/pda1"];
    pda.name = @"test/pda2";
    [self saveContext];

    NSString *onDisk = [self contentsOfGameFile:@"newpdas/test.pda"];
    XCTAssertTrue([onDisk containsString:@"pda test/pda2 {"]);
    XCTAssertFalse([onDisk containsString:@"pda test/pda1 {"]);

    XCTAssertNotNil([self declWithTypeName:@"pda" name:@"test/pda2"]);
}

- (void)testRenameParticleWritesToDisk {
    UDDeclParticle *particle = [self declWithTypeName:@"particle" name:@"testfx"];
    particle.name = @"renamedfx";
    [self saveContext];

    NSString *onDisk = [self contentsOfGameFile:@"particles/test.prt"];
    XCTAssertTrue([onDisk containsString:@"particle renamedfx {"]);
    XCTAssertFalse([onDisk containsString:@"particle testfx {"]);
}

#pragma mark - Create

- (void)testCreateEmailAndAttachToPDAWritesToDisk {
    UDDeclPDA *pda = [self declWithTypeName:@"pda" name:@"test/pda1"];

    UDDeclEmail *email = [NSEntityDescription insertNewObjectForEntityForName:@"DeclEmail"
                                                       inManagedObjectContext:self.context];
    email.name = @"test/email2";
    email.subject = @"Second";
    email.to = @"someone";
    email.from = @"someone else";
    email.date = @"4/1/2146";
    email.body = @"second body";
    email.sourceFile = pda.sourceFile; // same .pda file as the pda itself
    email.pda = pda;
    [self saveContext];

    NSString *onDisk = [self contentsOfGameFile:@"newpdas/test.pda"];
    XCTAssertTrue([onDisk containsString:@"email test/email2 {"]);
    XCTAssertTrue([onDisk containsString:@"subject \"Second\""]);
    XCTAssertTrue([onDisk containsString:@"pda_email \"test/email2\""]);
    // The pre-existing reference must still be there too.
    XCTAssertTrue([onDisk containsString:@"pda_email \"test/email1\""]);
}

- (void)testCreateParticleWritesToDisk {
    UDDeclParticle *particle = [NSEntityDescription insertNewObjectForEntityForName:@"DeclParticle"
                                                             inManagedObjectContext:self.context];
    particle.name = @"newfx";
    particle.stages = @[[[UDParticleStage alloc] init]];
    particle.sourceFile = [self declFileNamed:@"particles/test.prt"];
    XCTAssertNotNil(particle.sourceFile);
    [self saveContext];

    NSString *onDisk = [self contentsOfGameFile:@"particles/test.prt"];
    XCTAssertTrue([onDisk containsString:@"particle newfx {"]);
    XCTAssertTrue([onDisk containsString:@"material\t\t\t_default"]);
    // The fixture particle must survive alongside the new one.
    XCTAssertTrue([onDisk containsString:@"particle testfx {"]);
}

- (void)testCreateWithoutNameFailsValidation {
    UDDeclEmail *email = [NSEntityDescription insertNewObjectForEntityForName:@"DeclEmail"
                                                       inManagedObjectContext:self.context];
    email.subject = @"nameless";

    NSError *error = nil;
    XCTAssertFalse([self.context save:&error], @"a decl without a name must fail validation");
    XCTAssertNotNil(error);
    [self.context deleteObject:email]; // clean up so tearDown's save-free teardown is quiet
}

#pragma mark - Detach / delete

- (void)testDetachEmailKeepsDeclOnDisk {
    UDDeclPDA *pda = [self declWithTypeName:@"pda" name:@"test/pda1"];
    UDDeclEmail *email = pda.emails.anyObject;
    XCTAssertNotNil(email);

    email.pda = nil; // detach only; the email decl itself stays
    [self saveContext];

    NSString *onDisk = [self contentsOfGameFile:@"newpdas/test.pda"];
    XCTAssertFalse([onDisk containsString:@"pda_email"]);
    XCTAssertTrue([onDisk containsString:@"email test/email1 {"]);
}

- (void)testDeleteEmailRemovesDeclFromDisk {
    UDDeclPDA *pda = [self declWithTypeName:@"pda" name:@"test/pda1"];
    UDDeclEmail *email = pda.emails.anyObject;
    XCTAssertNotNil(email);

    [self.context deleteObject:email];
    [self saveContext];

    NSString *onDisk = [self contentsOfGameFile:@"newpdas/test.pda"];
    XCTAssertFalse([onDisk containsString:@"email test/email1 {"]);
    // Deleting the email nullified the inverse, so the pda's reference line
    // must be gone as well.
    XCTAssertFalse([onDisk containsString:@"pda_email \"test/email1\""]);
}

- (void)testDeleteParticleRemovesDeclFromDisk {
    UDDeclParticle *particle = [self declWithTypeName:@"particle" name:@"testfx"];
    [self.context deleteObject:particle];
    [self saveContext];

    NSString *onDisk = [self contentsOfGameFile:@"particles/test.prt"];
    XCTAssertFalse([onDisk containsString:@"particle testfx {"]);
}

#pragma mark - Per-document context isolation (Save vs Save All)

// Two contexts over the same coordinator model the VSCode buffers: saving
// one document must write ONLY its changes to disk, leaving the other
// document's unsaved edits alone (and invisible on disk) until it is saved
// itself.
- (void)testSavingOneContextDoesNotSaveTheOther {
    NSError *error = nil;
    NSManagedObjectContext *otherContext = [self.workspace newDeclEditingContextWithError:&error];
    XCTAssertNotNil(otherContext, @"second editing context must come up: %@", error);
    XCTAssertNotEqual(otherContext, self.context);

    // Document 1 edits the PDA; document 2 edits the particle.
    UDDeclPDA *pda = [self declWithTypeName:@"pda" name:@"test/pda1"];
    pda.post = @"Chief Tester";

    UDDeclParticle *particle = [UDDeclBase ud_declWithTypeName:@"particle" name:@"testfx"
                                                       inContext:otherContext error:&error];
    XCTAssertNotNil(particle);
    UDParticleStage *stage = particle.stages.firstObject;
    stage.totalParticles = 42;
    particle.stages = @[stage];

    // Save document 1 only.
    [self saveContext];

    NSString *pdaOnDisk = [self contentsOfGameFile:@"newpdas/test.pda"];
    NSString *prtOnDisk = [self contentsOfGameFile:@"particles/test.prt"];
    XCTAssertTrue([pdaOnDisk containsString:@"post \"Chief Tester\""],
                  @"the saved document's change must hit the disk");
    XCTAssertFalse([prtOnDisk containsString:@"count\t\t\t\t42"],
                   @"the OTHER document's unsaved change must NOT hit the disk");
    XCTAssertTrue(otherContext.hasChanges, @"the other document must still be dirty");

    // Now save document 2 (this is what Save All does for every dirty tab).
    XCTAssertTrue([otherContext save:&error], @"second context save failed: %@", error);
    prtOnDisk = [self contentsOfGameFile:@"particles/test.prt"];
    XCTAssertTrue([prtOnDisk containsString:@"count\t\t\t\t42"]);

    // And document 1's earlier save must not have been clobbered.
    XCTAssertTrue([[self contentsOfGameFile:@"newpdas/test.pda"] containsString:@"post \"Chief Tester\""]);
}

#pragma mark - Undo

- (void)testUndoRevertsUnsavedEdit {
    UDDeclPDA *pda = [self declWithTypeName:@"pda" name:@"test/pda1"];
    XCTAssertEqualObjects(pda.post, @"Tester");

    pda.post = @"Mistake";
    [self.context processPendingChanges];
    XCTAssertNotNil(self.context.undoManager);
    XCTAssertTrue(self.context.undoManager.canUndo);

    [self.context.undoManager undo];
    XCTAssertEqualObjects(pda.post, @"Tester");
}

- (void)testUndoAfterSaveRevertsAndResaves {
    UDDeclPDA *pda = [self declWithTypeName:@"pda" name:@"test/pda1"];
    pda.post = @"Chief Tester";
    [self.context processPendingChanges];
    [self saveContext];

    [self.context.undoManager undo];
    XCTAssertEqualObjects(pda.post, @"Tester");
    [self saveContext];

    NSString *onDisk = [self contentsOfGameFile:@"newpdas/test.pda"];
    XCTAssertTrue([onDisk containsString:@"post \"Tester\""]);
    XCTAssertFalse([onDisk containsString:@"post \"Chief Tester\""]);
}

#pragma mark - A decl object's text, both ways

- (void)testADeclsTextHasItsUnsavedEdits {
    UDDeclPDA *pda = [self declWithTypeName:@"pda" name:@"test/pda1"];
    pda.title = @"Unsaved Title";
    NSError *error = nil;
    NSString *text = [[NSString alloc] initWithData:[pda ud_currentText:&error] encoding:NSUTF8StringEncoding];
    XCTAssertTrue([text containsString:@"Unsaved Title"], @"%@ %@", text, error);
    XCTAssertTrue([text containsString:@"test/email1"], @"its children too: %@", text);
}

- (void)testTextReadIntoADeclIsOneEditOfItsContext {
    UDDeclPDA *pda = [self declWithTypeName:@"pda" name:@"test/pda1"];
    NSManagedObject *email = pda.emails.anyObject;
    NSString *text = [[NSString alloc] initWithData:[pda ud_currentText:NULL] encoding:NSUTF8StringEncoding];
    text = [text stringByReplacingOccurrencesOfString:@"PDA Title" withString:@"Read Title"];
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        if (![line containsString:@"pda_audio"]) [lines addObject:line];
    }

    [self.context.undoManager beginUndoGrouping];
    NSError *error = nil;
    XCTAssertTrue([pda ud_applyText:[[lines componentsJoinedByString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding] error:&error], @"%@", error);
    [self.context processPendingChanges];
    [self.context.undoManager endUndoGrouping];
    XCTAssertEqualObjects(pda.title, @"Read Title");
    XCTAssertEqual(pda.audios.count, 0U, @"the child it no longer names is taken off");
    XCTAssertEqualObjects(pda.emails.anyObject, email, @"the one it still names is the same object");
    XCTAssertTrue(self.context.hasChanges);

    [self.context.undoManager undo];
    XCTAssertEqualObjects(pda.title, @"PDA Title", @"one undo takes it back");
    XCTAssertEqual(pda.audios.count, 1U);
}

#pragma mark - entityDefs

- (void)testAnEntityDefsPairsAreItsOwnInOrder {
    UDDeclEntityDef *crate = [self declWithTypeName:@"entityDef" name:@"test_crate"];
    XCTAssertEqualObjects([crate.keyValues valueForKey:@"key"], (@[@"inherit", @"health", @"model"]));
    XCTAssertEqualObjects(crate.inherit, @"test_base");
}

- (void)testWhatItInheritsIsResolvedAsTheEngineDoes {
    UDDeclEntityDef *small = [self declWithTypeName:@"entityDef" name:@"test_small_crate"];
    NSArray<NSString *> *unknown = nil;
    NSArray<UDInheritedKeyValue *> *inherited = [small ud_inheritedKeyValuesUnknown:&unknown];
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    NSMutableDictionary *from = [NSMutableDictionary dictionary];
    for (UDInheritedKeyValue *pair in inherited) {
        values[pair.key] = pair.value;
        from[pair.key] = pair.from;
    }
    XCTAssertNil(values[@"model"], @"its own model is not inherited");
    XCTAssertEqualObjects(values[@"health"], @"50", @"the parent's, over the grandparent's");
    XCTAssertEqualObjects(from[@"health"], @"test_crate");
    XCTAssertEqualObjects(values[@"solid"], @"1");
    XCTAssertEqualObjects(from[@"solid"], @"test_base", @"from where it is set");
    XCTAssertEqual(unknown.count, 0U);

    XCTAssertEqualObjects([small ud_helpForKey:@"health"], @"How much it takes.", @"editor_var, inherited");
    XCTAssertEqualObjects([small ud_helpForKey:@"solid"], @"Whether it blocks.", @"editor_bool");
    XCTAssertNil([small ud_helpForKey:@"model"]);
    XCTAssertEqualObjects([small ud_usage], @"Something that stands.");

    small.inherit = @"test_nothing";
    [small ud_inheritedKeyValuesUnknown:&unknown];
    XCTAssertEqualObjects(unknown, (@[@"test_nothing"]), @"an entityDef no file defines");
}

- (void)testAnEditedEntityDefIsWrittenAsTheEditorWroteIt {
    UDDeclEntityDef *crate = [self declWithTypeName:@"entityDef" name:@"test_crate"];
    NSMutableArray *pairs = [crate.keyValues mutableCopy];
    [pairs addObject:[UDEntityKeyValue keyValueWithKey:@"mass" value:@"20"]];
    crate.keyValues = pairs;
    crate.keyValues[1].value = @"75";
    crate.inherit = nil;
    XCTAssertTrue([self saveContext]);

    NSString *text = [self contentsOfGameFile:@"def/test.def"];
    XCTAssertTrue([text containsString:@"entityDef test_crate\n{\n\"health\"\t\t\t\"75\"\n\"model\"\t\t\t\"models/test/crate.lwo\"\n\"mass\"\t\t\t\"20\"\n}"], @"%@", text);
    XCTAssertTrue([text containsString:@"entityDef test_small_crate {"], @"the others as they were: %@", text);
}

- (void)testAKeyIsAQuotableString {
    UDEntityKeyValue *pair = [UDEntityKeyValue keyValueWithKey:@"model" value:@""];
    id value = @"";
    XCTAssertFalse([pair validateValue:&value forKey:@"key" error:NULL], @"not empty");
    value = @"say \"hi\"";
    XCTAssertFalse([pair validateValue:&value forKey:@"value" error:NULL], @"no quote in it");
    value = @"";
    XCTAssertTrue([pair validateValue:&value forKey:@"value" error:NULL], @"a value may be empty");
}

#pragma mark - Sound shaders

- (void)testASoundShaderIsReadAsParseShaderReadsIt {
    UDDeclSound *door = [self declWithTypeName:@"sound" name:@"test_door"];
    XCTAssertEqualObjects(door.soundDescription, @"Door opening");
    XCTAssertEqualObjects(door.minDistance, @2);
    XCTAssertEqualObjects(door.maxDistance, @30);
    XCTAssertEqualObjects(door.volume, @-4);
    XCTAssertEqualObjects(door.shakes, @1, @"a bare shakes is 1");
    XCTAssertNil(door.soundClass, @"what it does not set is unset");
    XCTAssertEqualObjects(door.reverb, @"1, 2");
    XCTAssertTrue(door.noDups);
    XCTAssertTrue(door.maskLeft);
    XCTAssertFalse(door.looping);
    XCTAssertEqualObjects([door.leadins valueForKey:@"path"], (@[@"sound/test/door_start.wav"]));
    XCTAssertEqualObjects([door.samples valueForKey:@"path"], (@[@"sound/test/door1.wav", @"sound/test/door2.ogg"]),
                          @"backslashes to slashes");
}

- (void)testAnEditedSoundShaderIsWrittenBack {
    UDDeclSound *hum = [self declWithTypeName:@"sound" name:@"test_hum"];
    hum.looping = YES;
    hum.volume = @-10;
    NSMutableArray *samples = [hum.samples mutableCopy];
    [samples addObject:[UDSoundSample sampleWithPath:@"sound/test/hum2.wav"]];
    hum.samples = samples;
    XCTAssertTrue([self saveContext]);

    NSString *text = [self contentsOfGameFile:@"sound/test.sndshd"];
    XCTAssertTrue([text containsString:@"sound test_hum\n{\n\tvolume\t\t-10\n\tlooping\n\tsound/test/hum.wav\n\tsound/test/hum2.wav\n}"], @"%@", text);
    XCTAssertTrue([text containsString:@"test_door {"], @"the others as they were: %@", text);

    UDDeclSound *door = [self declWithTypeName:@"sound" name:@"test_door"];
    door.looping = YES;
    XCTAssertTrue([self saveContext]);
    text = [self contentsOfGameFile:@"sound/test.sndshd"];
    XCTAssertTrue([text containsString:@"\treverb\t\t\t1, 2\n"], @"what the engine no longer reads is kept: %@", text);
    XCTAssertTrue([text containsString:@"\tleadin sound/test/door_start.wav\n"], @"%@", text);
}

- (void)testWhatParseShaderGivesUpOnIsAProblem {
    NSArray<UDDeclTextProblem *> *problems = [UDDeclSound ud_problemsParsingText:@"{\n\tminDistance 1\n\twobble\n}\n" name:@"test" fileSystem:nil];
    XCTAssertEqual(problems.count, 1U);
    XCTAssertEqual(problems.firstObject.line, 3);
    XCTAssertTrue([problems.firstObject.message containsString:@"unknown token 'wobble'"], @"%@", problems.firstObject.message);
}

#pragma mark - FX

- (void)testAnFXIsReadAsParseSingleFXActionReadsItAndWrittenBackTheSame {
    NSString *text =
        @"fx fx/test_burst\n{\n"
         "\tbindto \"muzzle\"\n"
         "\t{\n\t\tname \"flash\"\n\t\tdelay 0\n\t\tduration 0.05\n\t\trestart 0\n"
         "\t\tlight \"lights/test_flash\", 1, 0.5, 0, 240\n\t\tnoshadows\n\t}\n"
         "\t{\n\t\tdelay 0.1\n\t\tduration 2\n\t\tuseLight \"flash\"\n\t\tfadeOut 0.5\n\t}\n"
         "\t{\n\t\trandom 0.1, 0.4\n\t\tduration 1\n\t\tparticle \"test_sparks.prt\"\n"
         "\t\toffset 0, 0, -16\n\t\taxis 0, 0, 1\n\t\tparticleTrackVelocity\n\t}\n"
         "\t{\n\t\tduration 0.5\n\t\tshake 0.5, 2, 300, 1, 0.1\n\t\tignoreMaster\n\t}\n"
         "\t{\n\t\tsound \"test_boom\"\n\t}\n"
         "}";
    NSArray<UDDeclTextProblem *> *problems = [UDDeclFX ud_problemsParsingText:text name:@"fx/test_burst" fileSystem:nil];
    XCTAssertEqual(problems.count, 0U, @"%@", problems);

    NSDictionary *values = [UDDeclFX ud_parseValuesFromText:[text dataUsingEncoding:NSUTF8StringEncoding]
                                                       name:@"fx/test_burst" fileName:nil lineNum:1 fileSystem:nil error:NULL];
    XCTAssertEqualObjects(values[@"bindTo"], @"muzzle");
    NSArray<UDFXAction *> *actions = values[@"actions"];
    XCTAssertEqual(actions.count, 5U);
    XCTAssertEqualObjects(actions[0].kind, @"light");
    XCTAssertEqualObjects(actions[0].data, @"lights/test_flash");
    XCTAssertEqualObjects(actions[0].lightColor, @"1 0.5 0");
    XCTAssertEqualObjects(actions[0].lightRadius, @240);
    XCTAssertEqualObjects(actions[0].delay, @0, @"a delay written is kept, 0 or not");
    XCTAssertTrue(actions[0].noshadows);
    XCTAssertEqualObjects(actions[1].kind, @"uselight");
    XCTAssertEqualObjects(actions[1].data, @"flash");
    XCTAssertNil(actions[1].restart, @"one not written is not set");
    XCTAssertEqualObjects(actions[2].random2, @0.4f);
    XCTAssertNil(actions[2].delay, @"random leaves no delay");
    XCTAssertEqualObjects(actions[2].offset, @"0 0 -16");
    XCTAssertEqualObjects(actions[3].shakeDistance, @300);
    XCTAssertTrue(actions[3].shakeFalloff);
    XCTAssertEqualObjects(actions[4].kind, @"sound");

    NSData *written = [UDDeclFX ud_textByUnparsingName:@"fx/test_burst" values:values error:NULL];
    NSDictionary *again = [UDDeclFX ud_parseValuesFromText:written name:@"fx/test_burst" fileName:nil lineNum:1 fileSystem:nil error:NULL];
    NSArray<NSString *> *keys = [UDFXAction ud_valueKeys];
    for (NSUInteger i = 0; i < actions.count; i++) {
        XCTAssertEqualObjects([again[@"actions"][i] dictionaryWithValuesForKeys:keys], [actions[i] dictionaryWithValuesForKeys:keys],
                              @"action %lu written and read back the same:\n%@", (unsigned long)i,
                              [[NSString alloc] initWithData:written encoding:NSUTF8StringEncoding]);
    }
    XCTAssertEqualObjects(again[@"bindTo"], @"muzzle");
}

#pragma mark - Articulated figures

- (void)testAnArticulatedFigureIsReadAsIdDeclAFParseReadsIt {
    NSString *text =
        @"articulatedFigure test_crate {\n"
         "settings {\n\tmodel \"test_crate\"\n\tfriction 0.02, 0.03, 0.7, 0.4\n\ttotalMass 80\n\tcontents corpse, body\n}\n"
         "body \"lid\" {\n\tjoint \"lid\"\n\tmod both\n\tmodel bone( joint( \"lid\" ), bonedir( \"lid\", \"hinge\" ), 4 )\n"
         "\torigin -bonecenter( \"lid\", \"hinge\" )\n\tdensity 0.3\n}\n"
         "body \"crate\" {\n\tjoint \"origin\"\n\tmodel cylinder( ( -8, -8, 0 ), ( 8, 8, 16 ), 6 )\n\tangles ( 0, 90, 0 )\n\tclipMask solid\n}\n"
         "ballAndSocketJoint \"hinge\" {\n\tbody1 \"lid\"\n\tbody2 \"crate\"\n\tanchor joint( \"hinge\" )\n"
         "\tpyramidLimit ( 0, 0, 1 ), 30, 40, 50, ( 1, 0, 0 )\n}\n"
         "spring \"strap\" {\n\tbody1 \"lid\"\n\tbody2 \"world\"\n\tanchor1 ( 0, 0, 8 )\n\tanchor2 ( 0, 0, 32 )\n\tstretch 50\n\tmaxLength 40\n}\n"
         "}";
    XCTAssertEqual([UDDeclAF ud_problemsParsingText:text name:@"test_crate" fileSystem:nil].count, 0U);
    NSDictionary *values = [UDDeclAF ud_parseValuesFromText:[text dataUsingEncoding:NSUTF8StringEncoding]
                                                       name:@"test_crate" fileName:nil lineNum:1 fileSystem:nil error:NULL];
    XCTAssertEqualObjects(values[@"model"], @"test_crate");
    XCTAssertEqualObjects(values[@"defaultConstraintFriction"], @0.4f);
    XCTAssertEqualObjects(values[@"contents"], @"body, corpse", @"as ContentsToString writes it");
    XCTAssertEqualObjects(values[@"noMoveTime"], @1.0f, @"FreeData's, unset");

    NSArray<UDAFBody *> *bodies = values[@"bodies"];
    XCTAssertEqualObjects([bodies valueForKey:@"name"], (@[@"crate", @"lid"]), @"the body on the origin first");
    XCTAssertEqualObjects(bodies[0].modelType, @"cylinder");
    XCTAssertEqual(bodies[0].numSides, 6);
    XCTAssertEqualObjects(bodies[0].v2, @"( 8, 8, 16 )");
    XCTAssertEqualObjects(bodies[0].linearFriction == 0.02f ? @YES : @NO, @YES, @"SetDefault's: the figure's friction");
    XCTAssertEqualObjects(bodies[0].clipMask, @"solid");
    XCTAssertEqualObjects(bodies[1].jointMod, @"both");
    XCTAssertEqualObjects(bodies[1].v1, @"joint( \"lid\" )");
    XCTAssertEqualObjects(bodies[1].v2, @"bonedir( \"lid\", \"hinge\" )");
    XCTAssertEqualObjects(bodies[1].origin, @"-bonecenter( \"lid\", \"hinge\" )");
    XCTAssertEqual(bodies[1].width, 4.0f);

    NSArray<UDAFConstraint *> *constraints = values[@"constraints"];
    XCTAssertEqualObjects(constraints[0].type, @"ballAndSocketJoint");
    XCTAssertEqualObjects(constraints[0].limit, @"pyramid");
    XCTAssertEqual(constraints[0].limitAngle3, 50.0f);
    XCTAssertEqualObjects(constraints[0].shaft1, @"( 1, 0, 0 )");
    XCTAssertEqual(constraints[0].friction, 0.5f, @"the parser's own default");
    XCTAssertEqualObjects(constraints[1].type, @"spring");
    XCTAssertEqual(constraints[1].maxLength, 40.0f);

    NSString *written = [[NSString alloc] initWithData:[UDDeclAF ud_textByUnparsingName:@"test_crate" values:values error:NULL]
                                              encoding:NSUTF8StringEncoding];
    XCTAssertTrue([written containsString:@"\tmodel bone( joint( \"lid\" ), bonedir( \"lid\", \"hinge\" ), 4.000000 )\n"], @"%@", written);
    XCTAssertTrue([written containsString:@"\tangles ( 0.000000, 90.000000, 0.000000 )\n"], @"%@", written);
    XCTAssertTrue([written containsString:@"\tpyramidLimit ( 0.000000, 0.000000, 1.000000 ), 30.000000, 40.000000, 50.000000, ( 1.000000, 0.000000, 0.000000 )\n"], @"%@", written);
    XCTAssertTrue([written containsString:@"\tcontents body, corpse\n"], @"%@", written);
}

- (void)testAVectorAndContentsAreValidatedAsTheEngineReadsThem {
    XCTAssertEqualObjects([UDDeclAF ud_normalizedVector:@"(1,2,3)"], @"( 1, 2, 3 )");
    XCTAssertEqualObjects([UDDeclAF ud_normalizedVector:@"bonecenter(\"a\", \"b\")"], @"bonecenter( \"a\", \"b\" )");
    XCTAssertNil([UDDeclAF ud_normalizedVector:@"elbow"], @"not a vector");
    XCTAssertEqualObjects([UDDeclAF ud_normalizedContents:@"monsterclip solid"], @"solid, monsterclip");
    XCTAssertEqualObjects([UDDeclAF ud_normalizedContents:@""], @"none");
}

- (void)testABodyRenamedOrDeletedTakesItsConstraintsWithIt {
    [[NSFileManager defaultManager] createDirectoryAtPath:[self.fullGameDirPath stringByAppendingPathComponent:@"af"]
                              withIntermediateDirectories:YES attributes:nil error:nil];
    [self writeGameFile:@"af/test.af" contents:
        @"articulatedFigure test_pair {\n"
         "body \"a\" {\n\tjoint \"origin\"\n\tmodel box( ( -1, -1, -1 ), ( 1, 1, 1 ) )\n}\n"
         "body \"b\" {\n\tjoint \"b\"\n\tmodel box( ( -1, -1, -1 ), ( 1, 1, 1 ) )\n}\n"
         "fixed \"ab\" {\n\tbody1 \"a\"\n\tbody2 \"b\"\n}\n"
         "fixed \"aw\" {\n\tbody1 \"a\"\n\tbody2 \"world\"\n}\n"
         "}\n"];
    [self.workspace shutdown];
    XCTAssertTrue([self.workspace startup:NULL]);
    self.context = [self.workspace newDeclEditingContextWithError:NULL];
    UDDeclAF *figure = [self declWithTypeName:@"articulatedFigure" name:@"test_pair"];

    // A binding's rename of a body: RenameBody's.
    [figure.bodies[1] setValue:@"lid" forKey:@"name"];
    XCTAssertEqualObjects([figure.bodies valueForKey:@"name"], (@[@"a", @"lid"]));
    XCTAssertEqualObjects(figure.constraints[0].body2, @"lid", @"the constraint on it renamed too");

    [figure ud_deleteBodyNamed:@"A"];
    XCTAssertEqualObjects([figure.bodies valueForKey:@"name"], (@[@"lid"]));
    XCTAssertEqual(figure.constraints.count, 0U, @"DeleteBody takes the constraints on it off");

    [figure ud_newBodyNamed:@"base"];
    XCTAssertEqualObjects(figure.bodies.lastObject.name, @"base");
    XCTAssertEqualObjects(figure.bodies.lastObject.contents, @"corpse", @"SetDefault: the figure's contents");
    [figure ud_newConstraintNamed:@"hold"];
    XCTAssertEqualObjects(figure.constraints.lastObject.body1, @"lid", @"SetDefault: the first body");
    XCTAssertEqualObjects(figure.constraints.lastObject.type, @"universalJoint");

    // a new one's name: the first of its stem's numbers none has
    [figure ud_newBodyNamed:@"BODY1"];
    [figure ud_newBody];
    XCTAssertEqualObjects(figure.bodies.lastObject.name, @"body2", @"case ignored");
    [figure ud_newConstraint];
    XCTAssertEqualObjects(figure.constraints.lastObject.name, @"constraint1");
}

#pragma mark - Materials

- (UDDeclMaterial *)fetchWall {
    return [self declWithTypeName:@"material" name:@"textures/test/wall"];
}

- (void)testAMaterialIsKeptAsItsTokens {
    UDDeclMaterial *wall = [self fetchWall];
    NSString *body = [UDMaterialFixture substringFromIndex:[UDMaterialFixture rangeOfString:@"textures/test/wall\n"].location +
                                                           @"textures/test/wall\n".length];
    body = [body stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    XCTAssertEqualObjects(wall.tokens.text, body, @"every token with what is before it");
    XCTAssertEqualObjects(wall.tokens.tokens[1].leading, @"\n\t// a wall\n\t", @"comments and all");
    XCTAssertEqual(wall.stages.count, 2U);
    XCTAssertEqualObjects(wall.stages[0].shortcut, @"diffusemap");
    XCTAssertEqualObjects(wall.stages[0].text, @"diffusemap\ttextures/test/wall_d");
    XCTAssertNil(wall.stages[1].shortcut);

    XCTAssertEqualObjects([wall valueForKey:@"materialDescription"], @"A wall", @"the token the parse keeps");
    XCTAssertEqualObjects([wall valueForKey:@"qerEditorImage"], @"textures/test/wall_ed");
    XCTAssertEqualObjects([wall valueForKey:@"surfaceType"], @"metal");
    XCTAssertEqualObjects([wall valueForKey:@"twoSided"], @YES);
    XCTAssertEqualObjects([wall valueForKey:@"noShadows"], @NO);
    XCTAssertEqualObjects([wall.stages[0] valueForKey:@"blend"], @"diffusemap", @"the stage ParseMaterial makes of it");
    XCTAssertEqualObjects([wall.stages[0] valueForKey:@"map"], @"textures/test/wall_d");
    XCTAssertEqualObjects([wall.stages[1] valueForKey:@"blend"], @"add");
    XCTAssertEqualObjects([wall.stages[1] valueForKey:@"rgb"], @"glowTable[ time ]");
    XCTAssertEqualObjects([wall.stages[1] valueForKey:@"scroll"], @"time, 0", @"its first");

    // Written as it was read.
    NSData *written = [UDDeclMaterial ud_textByUnparsingName:wall.name values:@{@"tokens": wall.tokens} error:NULL];
    XCTAssertEqualObjects([[NSString alloc] initWithData:written encoding:NSUTF8StringEncoding], body);
}

- (void)testEditingAMaterialEditsItsLines {
    UDDeclMaterial *wall = [self fetchWall];
    [wall setValue:@"A metal wall" forKey:@"materialDescription"];
    [wall setValue:@NO forKey:@"twoSided"];
    [wall setValue:@YES forKey:@"noShadows"];
    [wall setValue:@"stone" forKey:@"surfaceType"];
    [wall.stages[1] setValue:@"textures/test/glow2" forKey:@"map"];
    [wall.stages[1] setValue:@"1, time" forKey:@"scroll"];
    [wall.stages[1] setValue:@"linear" forKey:@"filter"];
    [wall.stages[0] setValue:@"textures/test/wall_d2" forKey:@"map"];
    [self saveContext];

    NSString *onDisk = [self contentsOfGameFile:@"materials/test.mtr"];
    XCTAssertTrue([onDisk containsString:
        @"textures/test/wall\n"
         "{\n"
         "\t// a wall\n"
         "\tqer_editorimage\ttextures/test/wall_ed\n"
         "\tdescription\t\"A metal wall\"\n"
         "\tstone\n"
         "\tnoShadows\n"
         "\n"
         "\tdiffusemap\ttextures/test/wall_d2\n"
         "\t{\n"
         "\t\tblend\tadd\n"
         "\t\tmap\ttextures/test/glow2\n"
         "\t\trgb\tglowTable[ time ]\n"
         "\t\tscroll\t1, time\n"
         "\t\tscroll\t0, time\n"
         "\t\tlinear\n"
         "\t}\n"
         "}\n"], @"the header as it was, the rest as edited:\n%@", onDisk);
    XCTAssertTrue([onDisk hasPrefix:@"table glowTable"], @"the tables before it untouched");

    // A shortcut stage that is no longer one is written as a stage.
    UDDeclMaterial *again = [self declWithTypeName:@"material" name:@"textures/test/wall"];
    [again.stages[0] setValue:@YES forKey:@"nopicmip"];
    [self saveContext];
    onDisk = [self contentsOfGameFile:@"materials/test.mtr"];
    XCTAssertTrue([onDisk containsString:@"\t{\n\t\tblend\tdiffusemap\n\t\tmap\ttextures/test/wall_d2\n\t\tnopicmip\n\t}\n"], @"%@", onDisk);
}

- (NSArray<NSString *> *)materialProblems:(NSString *)text {
    UDMaterialParser *parser = [[UDMaterialParser alloc] initWithText:text name:@"textures/test/x" declManager:self.workspace.declManager];
    return [parser.problems valueForKey:@"message"];
}

- (void)testIdMaterialParseSaysWhatTheEngineSays {
    [self fetchWall];
    NSString *wallText = [UDMaterialFixture substringFromIndex:[UDMaterialFixture rangeOfString:@"textures/test/wall"].location];
    XCTAssertEqualObjects([self materialProblems:wallText], @[], @"its tables are there");
    XCTAssertEqualObjects([self materialProblems:@"x {\n\t{\n\t\tblend\tGL_ONE, GL_WRONG\n\t\tmap\ta\n\t}\n}"],
                          @[@"unknown blend mode 'GL_WRONG' in material 'textures/test/x'"]);
    XCTAssertEqualObjects([self materialProblems:@"x {\n\twobble\n}"],
                          @[@"unknown general material parameter 'wobble' in 'textures/test/x'"]);
    XCTAssertEqualObjects([self materialProblems:@"x {\n\t{\n\t\tblend\tadd\n\t}\n}"],
                          @[@"material 'textures/test/x' had stage with no image"]);
    XCTAssertEqualObjects([self materialProblems:@"x {\n\t{\n\t\tmap\ta\n\t\trgb\tnoTable[ time ]\n\t}\n}"],
                          @[@"Bad term 'noTable'"]);
    XCTAssertEqualObjects([self materialProblems:@"x {\n\t{\n\t\tmap\ta\n\t\trotate\ttime\n\t}\n}"], @[],
                          @"sinTable and cosTable are there");
    XCTAssertEqualObjects([self materialProblems:@"x {\n\t{\n\t\tmap\ta\n\t\tfrobnicate\n\t}\n}"],
                          @[@"unknown token 'frobnicate' in material 'textures/test/x'"]);

    UDMaterialParser *parser = [[UDMaterialParser alloc] initWithText:@"x {\n\t{\n\t\tblend\tadd\n\t}\n}" name:@"x"
                                                          declManager:self.workspace.declManager];
    XCTAssertEqual(parser.problems.firstObject.line, 4, @"common->Warning's at the line the parse is on");
    XCTAssertFalse(parser.defaulted, @"a stage without an image is not a defaulted material");
    XCTAssertTrue([[UDMaterialParser alloc] initWithText:@"x {\n\twobble\n}" name:@"x" declManager:nil].defaulted);

    // The stages as the engine orders them: AddImplicitStages' _flat bump,
    // then SortInteractionStages (ambient, bump, diffuse).
    parser = [[UDMaterialParser alloc] initWithText:wallText name:@"textures/test/wall" declManager:self.workspace.declManager];
    XCTAssertEqualObjects([parser.stages valueForKey:@"imageName"], (@[@"textures/test/glow", @"_flat", @"textures/test/wall_d"]));
    XCTAssertEqualObjects([parser.stages valueForKey:@"textIndex"], (@[@1, @-1, @0]));
    XCTAssertEqualObjects(parser.desc, @"A wall");
    XCTAssertEqual(parser.surfaceFlags & 15, 1, @"SURFTYPE_METAL");

    // EvaluateRegisters: rgb glowTable[ time ], idDeclTable::TableLookup's.
    int red = parser.stages[0].colorRegisters[0];
    const float *at = [parser registersAtTime:0.25f].bytes;
    XCTAssertEqualWithAccuracy(at[red], 0.5f, 1e-5, @"halfway from 0 to 1");
    at = [parser registersAtTime:0.5f].bytes;
    XCTAssertEqualWithAccuracy(at[red], 1.0f, 1e-5);
}

- (void)testAMaterialTheParseGivesUpOnIsKeptAsItIs {
    NSString *text = @"textures/test/broken\n{\n\tqer_editorimage\ta\n\twobble 1 2\n\t{\n\t\tmap\tb\n\t}\n}";
    NSDictionary *values = [UDDeclMaterial ud_parseValuesFromText:[text dataUsingEncoding:NSUTF8StringEncoding] name:@"textures/test/broken"
                                                         fileName:nil lineNum:1 fileSystem:self.workspace.fileSystem error:NULL];
    NSString *body = [text substringFromIndex:[text rangeOfString:@"{"].location];
    XCTAssertEqualObjects([values[@"tokens"] text], body);
    NSData *written = [UDDeclMaterial ud_textByUnparsingName:@"" values:values error:NULL];
    XCTAssertEqualObjects([[NSString alloc] initWithData:written encoding:NSUTF8StringEncoding], body);
}

#pragma mark - Images

/// An uncompressed TGA of @a width × @a height, bottom row first as a TGA
/// has it, each pixel's BGR(A) from @a pixel.
- (void)writeTGA:(NSString *)relativePath width:(int)width height:(int)height bits:(int)bits
           pixel:(void (^)(int x, int y, uint8_t *bgra))pixel {
    NSMutableData *data = [NSMutableData dataWithLength:18];
    uint8_t *header = data.mutableBytes;
    header[2] = 2;
    header[12] = width & 0xff; header[13] = width >> 8;
    header[14] = height & 0xff; header[15] = height >> 8;
    header[16] = bits;
    for (int y = height - 1; y >= 0; y--) {
        for (int x = 0; x < width; x++) {
            uint8_t bgra[4] = { 0, 0, 0, 255 };
            pixel(x, y, bgra);
            [data appendBytes:bgra length:bits / 8];
        }
    }
    NSString *path = [self.fullGameDirPath stringByAppendingPathComponent:relativePath];
    [[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent
                              withIntermediateDirectories:YES attributes:nil error:nil];
    XCTAssertTrue([data writeToFile:path atomically:YES]);
}

- (void)testImagesLoadAsTheRendererLoadsThem {
    // A red top row over a blue one.
    [self writeTGA:@"textures/test/rows.tga" width:4 height:2 bits:24 pixel:^(int x, int y, uint8_t *bgra) {
        bgra[y == 0 ? 2 : 0] = 255;
    }];
    idFileSystem *fileSystem = self.workspace.fileSystem;
    NSString *problem = nil;
    UDImage *rows = [UDImageProgram imageNamed:@"textures/test/rows.tga" fileSystem:fileSystem problem:&problem];
    XCTAssertNotNil(rows, @"%@", problem);
    XCTAssertEqual(rows.width, 4);
    XCTAssertEqual(rows.height, 2);
    const uint8_t *pixels = rows.pixels.bytes;
    XCTAssertEqual(pixels[0], 255, @"the top row first, red");
    XCTAssertEqual(pixels[2], 0);
    XCTAssertEqual(pixels[4 * 4 + 2], 255, @"then the blue one");
    XCTAssertEqual(pixels[3], 255, @"24 bits: opaque");

    // Not a power of two: resampled, rounded down (image_roundDown).
    [self writeTGA:@"textures/test/odd.tga" width:3 height:3 bits:32 pixel:^(int x, int y, uint8_t *bgra) {}];
    UDImage *odd = [UDImageProgram imageNamed:@"textures/test/odd" fileSystem:fileSystem problem:NULL];
    XCTAssertEqual(odd.width, 2);
    XCTAssertEqual(odd.height, 2);

    // An image program: a flat height map is a normal map straight out.
    [self writeTGA:@"textures/test/flat.tga" width:4 height:4 bits:24 pixel:^(int x, int y, uint8_t *bgra) {
        bgra[0] = bgra[1] = bgra[2] = 100;
    }];
    UDImage *normals = [UDImageProgram imageNamed:@"heightmap( textures/test/flat, 4 )" fileSystem:fileSystem problem:&problem];
    XCTAssertNotNil(normals, @"%@", problem);
    pixels = normals.pixels.bytes;
    XCTAssertEqual(pixels[0], 128);
    XCTAssertEqual(pixels[1], 128);
    XCTAssertEqual(pixels[2], 254, @"( 0, 0, 1 ) * 127 + 128, NormalizeFast's");
    UDImage *inverted = [UDImageProgram imageNamed:@"invertColor( textures/test/rows )" fileSystem:fileSystem problem:NULL];
    XCTAssertEqual(((const uint8_t *)inverted.pixels.bytes)[0], 0, @"red inverted");

    // What is not there; what is only precompressed; the built-in ones.
    XCTAssertNil([UDImageProgram imageNamed:@"textures/test/none" fileSystem:fileSystem problem:&problem]);
    XCTAssertEqualObjects(problem, @"Couldn't load image: textures/test/none");
    XCTAssertFalse([UDImageProgram imageExistsNamed:@"addnormals( textures/test/rows, textures/test/none )" fileSystem:fileSystem]);
    XCTAssertTrue([UDImageProgram imageExistsNamed:@"addnormals( textures/test/rows, textures/test/flat )" fileSystem:fileSystem]);
    [self writeGameFile:@"textures/test/pre.tga" contents:@""];
    [[NSFileManager defaultManager] removeItemAtPath:[self.fullGameDirPath stringByAppendingPathComponent:@"textures/test/pre.tga"] error:NULL];
    [[NSFileManager defaultManager] createDirectoryAtPath:[self.fullGameDirPath stringByAppendingPathComponent:@"dds/textures/test"]
                              withIntermediateDirectories:YES attributes:nil error:nil];
    [self writeGameFile:@"dds/textures/test/pre.dds" contents:@"DDS "];
    XCTAssertTrue([UDImageProgram imageExistsNamed:@"textures/test/pre" fileSystem:fileSystem], @"ImageProgramStringToCompressedFileName's");
    XCTAssertTrue([UDImageProgram imageExistsNamed:@"_flat" fileSystem:fileSystem]);
    XCTAssertEqual([UDImageProgram imageNamed:@"_white" fileSystem:fileSystem problem:NULL].width, 16);
}

#pragma mark - The particle preview

/// A stage straight up: cone 0, speed 100, life 1, no gravity, all at once.
- (UDParticleStage *)upwardStageWithMaterial:(NSString *)material {
    UDParticleStage *stage = [[UDParticleStage alloc] init];
    stage.material = material;
    stage.totalParticles = 8;
    stage.particleLife = 1;
    stage.spawnBunching = 0;
    stage.distributionType = 0;
    stage.distributionParms = @"0 0 0 0";
    stage.directionType = 0;
    stage.directionParms = @"0 0 0 0";
    stage.speedFrom = stage.speedTo = 100;
    stage.sizeFrom = stage.sizeTo = 4;
    stage.aspectFrom = stage.aspectTo = 1;
    stage.gravity = 0;
    stage.color = @"1 1 1 1";
    stage.fadeColor = @"0 0 0 0";
    stage.fadeInFraction = 0;
    stage.fadeOutFraction = 0;
    stage.initialAngle = 1;
    return stage;
}

- (void)testAParticleSystemsQuadsAreTheEngines {
    UDParticleModel *model = [[UDParticleModel alloc] initWithStages:@[[self upwardStageWithMaterial:@"_white"]] declManager:self.workspace.declManager];
    const float axis[3][3] = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } };
    NSArray<UDParticleSurface *> *surfaces = [model surfacesAtTime:500 viewAxis:axis];
    XCTAssertEqual(surfaces.count, 1U);
    XCTAssertEqual(surfaces[0].numVerts, 8 * 4, @"every particle a quad");
    // speed.Integrate( 0.5 ) * particleLife: ( 100 + 0.5 * 0 * 0.5 ) * 0.5 = 50 up
    for (int i = 0; i < surfaces[0].numVerts; i++) {
        XCTAssertEqualWithAccuracy(surfaces[0].verts[i].xyz[2], 50.0f, 5.66f, @"vert %d: the centre, and a 4 × 4 quad turned by its angle", i);
        XCTAssertEqualWithAccuracy(surfaces[0].verts[i].xyz[0], 0.0f, 1e-3, @"facing the view: in its left-up plane");
    }
    XCTAssertEqual(surfaces[0].verts[0].color[3], 255);
    XCTAssertEqual([model surfacesAtTime:1200 viewAxis:axis][0].numVerts, 8 * 4, @"the next cycle");

    float bounds[6];
    [model getBounds:bounds];
    XCTAssertEqualWithAccuracy(bounds[5], 100.0f + 4 + 8, 0.5f, @"GetStageBounds: the highest origin, the size, and 8");
}

- (void)testTheSoftwareRendererDrawsAsTheAmbientPassDoes {
    UDParticleModel *model = [[UDParticleModel alloc] initWithStages:@[[self upwardStageWithMaterial:@"_white"]] declManager:self.workspace.declManager];
    const float axis[3][3] = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } };
    UDSoftwareRenderer *renderer = [[UDSoftwareRenderer alloc] initWithWidth:64 height:64 declManager:self.workspace.declManager
                                                                  fileSystem:self.workspace.fileSystem];
    const float origin[3] = { -50, 0, 50 };
    [renderer setViewOrigin:origin axis:axis fovX:90];
    const float black[4] = { 0, 0, 0, 1 };
    [renderer clearToColor:black];
    [renderer drawSurfaces:[model surfacesAtTime:500 viewAxis:axis] time:0.5f];
    UDImage *image = [renderer image];
    const uint8_t *pixels = image.pixels.bytes;
    const uint8_t *center = pixels + (32 * 64 + 32) * 4;
    XCTAssertEqual(center[0], 255, @"SetDefaultText's material: _white, blended, colored");
    XCTAssertEqual(center[1], 255);
    XCTAssertEqual(pixels[0], 0, @"the clear color beyond it");
}

#pragma mark - The FX preview

- (UDFXAction *)fxAction:(NSString *)kind data:(NSString *)data {
    UDFXAction *action = [[UDFXAction alloc] init];
    action.kind = kind;
    action.data = data;
    return action;
}

- (void)testAnFXPlaysAsIdEntityFxRunsIt {
    UDFXAction *smoke = [self fxAction:@"particle" data:@"testfx.prt"];
    smoke.duration = @1;
    UDFXAction *lamp = [self fxAction:@"light" data:@"lights/test"];
    lamp.name = @"lamp";
    lamp.delay = @0.5;
    lamp.duration = @1;
    lamp.fadeOut = @1;
    lamp.lightColor = @"1 0.5 0";
    lamp.lightRadius = @64;
    UDFXAction *again = [self fxAction:@"uselight" data:@"lamp"];
    again.delay = @0.2;
    again.duration = @0.1;
    UDFXModel *fx = [[UDFXModel alloc] initWithActions:@[smoke, lamp, again] declManager:self.workspace.declManager];
    XCTAssertEqual(fx.duration, 1500, @"Duration: the latest delay + duration");

    NSArray<UDFXActionState *> *states = [fx statesAtTime:250];
    XCTAssertTrue(states[0].running);
    XCTAssertTrue(states[0].hasModel);
    XCTAssertEqual(states[0].spawnTime, 0);
    XCTAssertFalse(states[1].running, @"delayed");
    XCTAssertTrue(states[1].hasLight, @"the uselight, at 0.2, added its sibling's light");
    XCTAssertEqualWithAccuracy(states[1].shaderParms[0], 1.0f, 1e-5, @"the lamp's color, the uselight's: its sibling's");

    states = [fx statesAtTime:1000];
    XCTAssertTrue(states[0].running, @"the last frame, 992: 0.992 of its second");
    XCTAssertTrue(states[1].running);
    // the last frame at or before 1000 is 992: ( 992 - 500 ) / 1000 of a fade out
    XCTAssertEqualWithAccuracy(states[1].shaderParms[0], 1.0f * (1 - 0.492f), 1e-4, @"ApplyFade's");
    XCTAssertEqualWithAccuracy(states[1].shaderParms[1], 0.5f * (1 - 0.492f), 1e-4);

    states = [fx statesAtTime:1050];
    XCTAssertFalse(states[0].running, @"its second is over");
    XCTAssertTrue(states[0].hasModel, @"its model there till the FX's clean-up");

    states = [fx statesAtTime:1600];
    XCTAssertFalse(states[0].hasModel, @"Event_ClearFx at its Duration");
    XCTAssertFalse(states[1].hasLight);

    // Its particle system: testfx, where its offset puts it.
    const float axis[3][3] = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } };
    NSArray<UDParticleSurface *> *here = [fx surfacesAtTime:250 viewAxis:axis];
    XCTAssertEqual(here.count, 1U);
    XCTAssertGreaterThan(here[0].numVerts, 0);
    smoke.offset = @"0 0 100";
    UDFXModel *raised = [[UDFXModel alloc] initWithActions:@[smoke, lamp, again] declManager:self.workspace.declManager];
    NSArray<UDParticleSurface *> *there = [raised surfacesAtTime:250 viewAxis:axis];
    XCTAssertEqual(there[0].numVerts, here[0].numVerts);
    for (int v = 0; v < here[0].numVerts; v++) {
        XCTAssertEqualWithAccuracy(there[0].verts[v].xyz[2] - here[0].verts[v].xyz[2], 100.0f, 1e-3);
    }
}

#pragma mark - The lit pass

static UDVec4 UDTestTexture(void *context, int unit, BOOL cube, UDVec4 coord) {
    UDVec4 out = { { coord.v[0], coord.v[1], unit, cube ? 1 : 0 } };
    return out;
}

- (void)testAnARBProgramRunsAsTheSpecificationHasIt {
    NSString *file =
        @"!!ARBvp1.0 OPTION ARB_position_invariant ;\n"
         "TEMP R0;\n"
         "PARAM half = { 0.5, 0.25, 2, 4 };\n"
         "DP3 R0, vertex.attrib[8], half;   # a comment\n"
         "MOV result.texcoord[0].xy, R0;\n"
         "MAD result.texcoord[1], vertex.attrib[8].yxzw, half, -program.env[3];\n"
         "RSQ result.texcoord[2].x, half.w;\n"
         "END\n"
         "!!ARBfp1.0\n"
         "TEMP C;\n"
         "TXP C, fragment.texcoord[0], texture[5], 2D;\n"
         "ADD_SAT result.color, C, fragment.color.x;\n"
         "END\n";
    NSError *error = nil;
    UDARBProgram *vp = [UDARBProgram programFromFileText:file vertex:YES error:&error];
    XCTAssertNotNil(vp, @"%@", error);
    vp.env[3] = (UDVec4){ { 1, 1, 1, 1 } };
    UDARBState state;
    memset(&state, 0, sizeof(state));
    state.attrib[8] = (UDVec4){ { 2, 4, 0, 1 } };
    [vp run:&state texture:NULL context:NULL];
    XCTAssertEqualWithAccuracy(state.texcoord[0].v[0], 2 * 0.5f + 4 * 0.25f, 1e-6, @"DP3, to all four");
    XCTAssertEqualWithAccuracy(state.texcoord[0].v[1], 2.0f, 1e-6);
    XCTAssertEqual(state.texcoord[0].v[2], 0.0f, @"the write mask: .xy only");
    XCTAssertEqualWithAccuracy(state.texcoord[1].v[0], 4 * 0.5f - 1, 1e-6, @"a swizzle, a negation");
    XCTAssertEqualWithAccuracy(state.texcoord[1].v[1], 2 * 0.25f - 1, 1e-6);
    XCTAssertEqualWithAccuracy(state.texcoord[2].v[0], 0.5f, 1e-6, @"RSQ of 4");

    UDARBProgram *fp = [UDARBProgram programFromFileText:file vertex:NO error:&error];
    XCTAssertNotNil(fp, @"%@", error);
    memset(&state, 0, sizeof(state));
    state.texcoord[0] = (UDVec4){ { 1, 0.5, 0, 2 } };
    state.color = (UDVec4){ { 0.25, 0, 0, 0 } };
    [fp run:&state texture:UDTestTexture context:NULL];
    XCTAssertEqualWithAccuracy(state.resultColor.v[0], 0.5f + 0.25f, 1e-6, @"TXP divides by q; ADD of a scalar");
    XCTAssertEqualWithAccuracy(state.resultColor.v[2], 1.0f, 1e-6, @"_SAT: unit 5 clamped");

    XCTAssertNil([UDARBProgram programFromFileText:@"!!ARBfp1.0\nLRP result.color, a, b, c;\nEND" vertex:NO error:&error]);
    XCTAssertEqualObjects(error.localizedDescription, @"unsupported instruction: LRP");
}

/// The lit pass's parts, with a program of our own in place of the game's
/// interaction.vfp: the diffuse image, by the diffuse color.
- (void)testTheLitPassHandsTheEngineItsParametersAndImages {
    const float axis[3][3] = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } };
    UDDrawVert quad[4];
    memset(quad, 0, sizeof(quad));
    const float ys[4] = { 32, -32, 32, -32 }, zs[4] = { 32, 32, -32, -32 };
    for (int k = 0; k < 4; k++) {
        quad[k].xyz[1] = ys[k];
        quad[k].xyz[2] = zs[k];
        quad[k].normal[0] = -1;
        quad[k].color[0] = quad[k].color[1] = quad[k].color[2] = quad[k].color[3] = 255;
    }
    float parms[12] = { 1, 1, 1, 1 };
    UDParticleSurface *square = [UDParticleSurface surfaceWithMaterial:@"test/lit" verts:quad numVerts:4 shaderParms:parms];
    UDPointLight *light = [[UDPointLight alloc] init];
    light.material = @"test/light";
    light.origin[0] = -20;
    const float black[4] = { 0, 0, 0, 1 }, origin[3] = { -40, 0, 0 };

    UDSoftwareRenderer *renderer = [[UDSoftwareRenderer alloc] initWithWidth:32 height:32 declManager:self.workspace.declManager
                                                                  fileSystem:self.workspace.fileSystem];
    [renderer setViewOrigin:origin axis:axis fovX:90];
    [renderer setMaterialText:@"{ diffusemap _white }" forName:@"test/lit"];
    [renderer setMaterialText:@"{ lightFalloffImage _white { map _white zeroclamp colored } }" forName:@"test/light"];
    [renderer clearToColor:black];
    [renderer drawInteractionsOfSurfaces:@[square] light:light time:0];
    XCTAssertEqualObjects(renderer.interactionProblem, @"glprogs/interaction.vfp: File not found", @"no program, nothing lit");
    XCTAssertEqual(((const uint8_t *)[renderer image].pixels.bytes)[(16 * 32 + 16) * 4], 0);

    [[NSFileManager defaultManager] createDirectoryAtPath:[self.fullGameDirPath stringByAppendingPathComponent:@"glprogs"]
                              withIntermediateDirectories:YES attributes:nil error:nil];
    [self writeGameFile:@"glprogs/interaction.vfp" contents:
        @"!!ARBvp1.0 OPTION ARB_position_invariant ;\n"
         "MOV result.texcoord[4], vertex.attrib[8];\n"
         "END\n"
         "!!ARBfp1.0\n"
         "TEMP D;\n"
         "TEX D, fragment.texcoord[4], texture[4], 2D;\n"
         "MUL result.color, D, program.env[0];\n"
         "END\n"];
    renderer = [[UDSoftwareRenderer alloc] initWithWidth:32 height:32 declManager:self.workspace.declManager
                                              fileSystem:self.workspace.fileSystem];
    [renderer setViewOrigin:origin axis:axis fovX:90];
    [renderer setMaterialText:@"{ diffusemap _white }" forName:@"test/lit"];
    [renderer setMaterialText:@"{ lightFalloffImage _white { map _white zeroclamp colored } }" forName:@"test/light"];
    light.shaderParms[0] = 0.25f;           // SHADERPARM_RED: its color, by the light scale, 2
    light.shaderParms[1] = 0;
    light.shaderParms[2] = 0.5f;
    [renderer clearToColor:black];
    [renderer drawInteractionsOfSurfaces:@[square] light:light time:0];
    XCTAssertNil(renderer.interactionProblem);
    const uint8_t *center = (const uint8_t *)[renderer image].pixels.bytes + (16 * 32 + 16) * 4;
    XCTAssertEqual(center[0], 128, @"_white × the diffuse color: the light's 0.25 × r_lightScale 2");
    XCTAssertEqual(center[1], 0);
    XCTAssertEqual(center[2], 255);
}

#pragma mark - What a decl answers (its references, its rules)

// The test is the world its decls' references are looked up in: the
// workspace's decls and files, and no modelDef meshes.
- (idDeclManager *)declManager { return self.workspace.declManager; }
- (idFileSystem *)fileSystem { return self.workspace.fileSystem; }
- (NSArray<NSString *> *)jointNamesOfModelDef:(NSString *)name { return nil; }
- (NSString *)meshOfModelDef:(NSString *)name { return nil; }

/// A decl of @a className new in the context (not saved).
- (id)insertDeclOfClass:(Class)declClass {
    for (NSEntityDescription *entity in self.context.persistentStoreCoordinator.managedObjectModel.entities) {
        if ([entity.managedObjectClassName isEqualToString:NSStringFromClass(declClass)]) {
            return [NSEntityDescription insertNewObjectForEntityForName:entity.name inManagedObjectContext:self.context];
        }
    }
    XCTFail(@"no entity of %@", declClass);
    return nil;
}

- (void)testADeclAnswersWhatItNamesThatTheGameHasNot {
    UDDeclPDA *dangling = [self declWithTypeName:@"pda" name:@"test/dangling"];
    NSArray<UDDeclReferenceProblem *> *problems = [dangling ud_referenceProblemsIn:self];
    XCTAssertEqual(problems.count, 1U, @"%@", [problems valueForKey:@"message"]);
    XCTAssertTrue([problems.firstObject.message containsString:@"test/no_such_email"], @"%@", problems.firstObject.message);
    XCTAssertTrue(problems.firstObject.isError);
    XCTAssertNotNil(problems.firstObject.object, @"the child it is of");

    UDDeclSound *door = [self declWithTypeName:@"sound" name:@"test_door"];
    NSArray<NSString *> *messages = [[door ud_referenceProblemsIn:self] valueForKey:@"message"];
    XCTAssertTrue([messages containsObject:@"Couldn't load sound 'sound/test/door2.ogg' using default"], @"%@", messages);

    XCTAssertEqual([[self declWithTypeName:@"entityDef" name:@"test_small_crate"] ud_referenceProblemsIn:self].count, 0U,
                   @"what it inherits is there");
    XCTAssertEqual([[self declWithTypeName:@"email" name:@"test/email_sparse"] ud_referenceProblemsIn:self].count, 0U,
                   @"a decl that names nothing");

    XCTAssertTrue([UDDeclMaterial ud_existsNamed:@"_default" in:self], @"the engine's own");
    XCTAssertTrue([UDDeclMaterial ud_existsNamed:@"textures/test/wall" in:self]);
    XCTAssertFalse([UDDeclMaterial ud_existsNamed:@"textures/test/nowhere" in:self]);
}

- (void)testATablesValuesAreAddedAndTakenOutByIt {
    UDDeclTable *table = [self insertDeclOfClass:[UDDeclTable class]];
    table.values = @[[UDTableValue valueWithNumber:0.5f]];
    XCTAssertFalse([table ud_canRemoveValueAtIndex:0], @"the last one left stays");
    XCTAssertFalse([table ud_removeValueAtIndex:0]);
    XCTAssertEqual([table ud_addValueAtIndex:1], 1U);
    XCTAssertEqualObjects([table.values valueForKey:@"number"], (@[@0.5, @0.5]), @"a copy of the one before");
    XCTAssertEqual([table ud_addValueAtIndex:9], NSNotFound);
    XCTAssertTrue([table ud_removeValueAtIndex:0]);
    XCTAssertEqual(table.values.count, 1U);
    [self.context deleteObject:table];
}

- (void)testAnFXsActionsAreAddedMovedAndNamedByIt {
    UDDeclFX *fx = [self insertDeclOfClass:[UDDeclFX class]];
    XCTAssertEqual([fx ud_addNewActionAtIndex:0], 0U);
    XCTAssertEqual([fx ud_addNewActionAtIndex:1], 1U);
    XCTAssertEqual([fx ud_addNewActionAtIndex:2], 2U);
    XCTAssertEqual([fx ud_addNewActionAtIndex:fx.actions.count + 1], NSNotFound);
    NSMutableArray<UDFXAction *> *actions = [NSMutableArray array];
    NSArray<NSString *> *kinds = @[@"light", @"model", @"uselight"];
    for (NSUInteger i = 0; i < 3; i++) {
        UDFXAction *action = [[UDFXAction alloc] init];
        action.kind = kinds[i];
        action.name = [NSString stringWithFormat:@"a%lu", (unsigned long)i];
        [actions addObject:action];
    }
    fx.actions = actions;
    UDFXAction *last = fx.actions[2];
    NSMutableArray<NSString *> *kindsOut = [NSMutableArray array];
    XCTAssertEqualObjects([fx ud_namesOfActionsBefore:last kinds:@[@"light"] kindsOut:kindsOut], @[@"a0"]);
    XCTAssertEqualObjects(kindsOut, @[@"light"]);
    XCTAssertEqualObjects([fx ud_namesOfActionsBefore:fx.actions[0] kinds:nil kindsOut:nil], (@[@"a1", @"a2"]), @"all but it");

    declType_t type = DECL_MAX_TYPES;
    NSString *used = nil;
    XCTAssertEqual([last ud_dataNamesDeclType:&type usedKind:&used], UDFXActionDataEarlierAction);
    XCTAssertEqualObjects(used, @"light");
    XCTAssertEqual([fx.actions[0] ud_dataNamesDeclType:NULL usedKind:NULL], UDFXActionDataMaterial);

    XCTAssertEqual([fx ud_moveActionAtIndex:2 toRow:0], 0U);
    XCTAssertEqualObjects([fx.actions valueForKey:@"name"], (@[@"a2", @"a0", @"a1"]));
    XCTAssertEqual([fx ud_moveActionAtIndex:0 toRow:1], NSNotFound, @"where it is");
    XCTAssertTrue([fx ud_removeActionAtIndex:0]);
    XCTAssertFalse([fx ud_removeActionAtIndex:5]);
    [self.context deleteObject:fx];
}

- (void)testASpawnArgsTypeIsTheEditorsOrItsNamesOrItsValues {
    UDSpawnArgNames names = UDSpawnArgNamesDecl;
    int declType = -1;
    XCTAssertEqual([UDDeclEntityDef ud_typeOfKey:@"_color" value:@"1 0 0" editorType:nil names:NULL declType:NULL], UDSpawnArgColor);
    XCTAssertEqual([UDDeclEntityDef ud_typeOfKey:@"snd_open" value:@"door_open" editorType:nil names:&names declType:&declType],
                   UDSpawnArgReference);
    XCTAssertEqual(declType, (int)DECL_SOUND);
    XCTAssertEqual([UDDeclEntityDef ud_typeOfKey:@"origin" value:@"1 2 3" editorType:nil names:NULL declType:NULL], UDSpawnArgVector);
    XCTAssertEqual([UDDeclEntityDef ud_typeOfKey:@"health" value:@"50" editorType:nil names:NULL declType:NULL], UDSpawnArgNumber);
    XCTAssertEqual([UDDeclEntityDef ud_typeOfKey:@"count" value:@"5" editorType:@"int" names:NULL declType:NULL], UDSpawnArgInteger,
                   @"the editor_* key's type first");

    XCTAssertTrue([UDDeclEntityDef ud_isNumber:@" 2.5 " integer:NO]);
    XCTAssertFalse([UDDeclEntityDef ud_isNumber:@"2.5" integer:YES]);
    XCTAssertEqualObjects([UDDeclEntityDef ud_numbersOfValue:@"1  2 3" count:3], (@[@"1", @"2", @"3"]));
    XCTAssertNil([UDDeclEntityDef ud_numbersOfValue:@"1 2" count:3]);
    XCTAssertEqualObjects([UDDeclEntityDef ud_colorValueOfRed:1 green:0.5 blue:0.25], @"1 0.5 0.25");
}

- (void)testAMaterialsStagesAndExpressionsAreItsOwn {
    UDDeclMaterial *wall = [self declWithTypeName:@"material" name:@"textures/test/wall"];
    NSUInteger before = wall.stages.count;
    XCTAssertEqual([wall ud_addStage], before);
    XCTAssertEqual(wall.stages.count, before + 1);
    XCTAssertEqual([wall ud_addLightingStage:UDMaterialLightingDiffuse], before + 1);
    XCTAssertEqual(wall.stages.count, before + 2);
    XCTAssertEqual([wall ud_moveStageAtIndex:before + 1 toRow:0], 0U, @"a drop above the first");
    XCTAssertEqual([wall ud_moveStageAtIndex:0 toRow:0], NSNotFound, @"where it is");

    XCTAssertEqualObjects([UDDeclMaterial ud_expressionKeywordOfKey:@"condition"], @"if");
    XCTAssertNil([UDDeclMaterial ud_expressionKeywordOfKey:@"map"]);
    XCTAssertEqual([UDDeclMaterial ud_expressionKeys].count, 15U);
    XCTAssertEqualObjects([UDDeclMaterial ud_expressionKeys].lastObject, @"condition");
    XCTAssertEqualObjects([UDDeclMaterial ud_expressionKeywordOfKey:@"centerScale"], @"centerScale");
    XCTAssertNil([UDDeclMaterial ud_problemWithExpression:@"time * 2" ofKey:@"condition" declManager:self.workspace.declManager]);
    XCTAssertNotNil([UDDeclMaterial ud_problemWithExpression:@"time *" ofKey:@"condition" declManager:self.workspace.declManager]);
    [self.context rollback];
}

@end
