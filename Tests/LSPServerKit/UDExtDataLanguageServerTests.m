//
//  UDExtDataLanguageServerTests.m
//  UDQuakeToolsTests
//
//  udscript-lsp --language extdata: Jedi Academy's ext_data and siege
//  files, over original ones.
//

#import <XCTest/XCTest.h>
#import "UDExtDataLanguageServer.h"
#import <LSPServerKit/UDJSONRPCConnection.h>
#import "UDGameWorkspace.h"

@interface UDExtDataLanguageServerTests : XCTestCase
@property (nonatomic, strong) UDExtDataLanguageServer *server;
@property (nonatomic, assign) NSInteger nextID;
@property (nonatomic, copy) NSString *rootDir;
@property (nonatomic, strong) UDGameWorkspace *workspace;
@end

static NSString *const UDGuardText =
    @"ud_guard\n"                                         // 0
    @"{\n"                                                // 1
    @"\tplayerTeam\tTEAM_ENEMY\n"                         // 2
    @"\tsaber\tud_staff\n"                                // 3
    @"\thealth\t-5\n"                                     // 4
    @"\t\n"                                               // 5
    @"}\n";                                               // 6

static NSString *const UDSpeederText =
    @"ud_speeder\n"                                       // 0
    @"{\n"                                                // 1
    @"\tname\tud_speeder\n"                               // 2
    @"\tweap1\tud_laser\n"                                // 3
    @"\tweap2\tud_nothing\n"                              // 4
    @"\texplodeFX\tud/boom\n"                             // 5
    @"}\n";                                               // 6

@implementation UDExtDataLanguageServerTests

- (void)tearDown {
    [self.workspace shutdown];
    if (self.rootDir) [[NSFileManager defaultManager] removeItemAtPath:self.rootDir error:NULL];
    [super tearDown];
}

- (id)request:(NSString *)method params:(NSDictionary *)params {
    NSDictionary *reply = [self.server.connection replyToMessage:@{ @"jsonrpc": @"2.0", @"id": @(++self.nextID),
                                                                   @"method": method, @"params": params }];
    XCTAssertEqualObjects(reply[@"id"], @(self.nextID));
    XCTAssertNil(reply[@"error"], @"%@", reply[@"error"]);
    return reply[@"result"];
}

- (void)notify:(NSString *)method params:(NSDictionary *)params {
    NSDictionary *reply = [self.server.connection replyToMessage:@{ @"jsonrpc": @"2.0", @"method": method, @"params": params }];
    XCTAssertNil(reply);
}

- (void)open:(NSString *)path text:(NSString *)text {
    [self notify:@"textDocument/didOpen" params:@{ @"textDocument": @{
        @"uri": [UDExtDataLanguageServer URIForPath:path], @"languageId": @"extdata", @"version": @1, @"text": text } }];
}

- (NSDictionary *)at:(NSString *)path line:(NSInteger)line character:(NSInteger)character {
    return @{ @"textDocument": @{ @"uri": [UDExtDataLanguageServer URIForPath:path] },
              @"position": @{ @"line": @(line), @"character": @(character) } };
}

- (NSArray<NSDictionary *> *)itemsAt:(NSString *)path line:(NSInteger)line character:(NSInteger)character {
    NSDictionary *result = [self request:@"textDocument/completion" params:[self at:path line:line character:character]];
    return result[@"items"];
}

- (NSArray<NSString *> *)labelsAt:(NSString *)path line:(NSInteger)line character:(NSInteger)character {
    return [[self itemsAt:path line:line character:character] valueForKey:@"label"];
}

- (NSString *)hoverAt:(NSString *)path line:(NSInteger)line character:(NSInteger)character {
    id hover = [self request:@"textDocument/hover" params:[self at:path line:line character:character]];
    return hover == [NSNull null] ? nil : hover[@"contents"][@"value"];
}

/// A project's base with @a files (paths and texts) in it, and the server over it.
- (void)startWithFiles:(NSDictionary<NSString *, NSString *> *)files {
    self.rootDir = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    for (NSString *path in files) {
        NSString *full = [[self.rootDir stringByAppendingPathComponent:@"base"] stringByAppendingPathComponent:path];
        [[NSFileManager defaultManager] createDirectoryAtPath:full.stringByDeletingLastPathComponent
                                  withIntermediateDirectories:YES attributes:nil error:NULL];
        [files[path] writeToFile:full atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    }
    self.workspace = [[UDGameWorkspace alloc] initWithDictionary:@{ @"fs_basepath": self.rootDir, @"fs_savepath": self.rootDir,
                                                                    @"fs_cdpath": self.rootDir, @"fs_game": @"base" }
                                                   rootDirectory:self.rootDir];
    XCTAssertTrue([self.workspace startup:NULL]);
    self.server = [[UDExtDataLanguageServer alloc] initWithFileSystem:self.workspace.fileSystem];
    NSDictionary *result = [self request:@"initialize" params:@{}];
    XCTAssertEqualObjects(result[@"capabilities"][@"definitionProvider"], @YES);
}

/// The diagnostics published opening @a path with @a text.
- (NSArray<NSDictionary *> *)diagnosticsOpening:(NSString *)path text:(NSString *)text {
    FILE *output = tmpfile();
    self.server.connection.output = output;
    [self open:path text:text];
    rewind(output);
    NSData *body = [UDJSONRPCConnection readMessageFromFile:output];
    NSDictionary *published = body ? [NSJSONSerialization JSONObjectWithData:body options:0 error:NULL] : nil;
    self.server.connection.output = NULL;
    fclose(output);
    XCTAssertEqualObjects(published[@"method"], @"textDocument/publishDiagnostics");
    return published[@"params"][@"diagnostics"];
}

- (void)testCompletionOffersTheKeysAndTheNamesThere {
    self.server = [[UDExtDataLanguageServer alloc] initWithFileSystem:nil];
    [self request:@"initialize" params:@{}];
    NSString *path = @"ext_data/npcs/ud.npc";
    [self open:path text:UDGuardText];

    NSArray<NSDictionary *> *keys = [self itemsAt:path line:5 character:1];
    NSArray<NSString *> *labels = [keys valueForKey:@"label"];
    XCTAssertTrue([labels containsObject:@"playerTeam"]);
    XCTAssertTrue([labels containsObject:@"saber"]);
    NSDictionary *saber = [keys filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"label == 'saber'"]].firstObject;
    XCTAssertEqualObjects(saber[@"detail"], @"<saber>");

    // a key partly written: replaced from its start
    NSArray<NSDictionary *> *partly = [self itemsAt:path line:4 character:4];
    XCTAssertEqualObjects(partly[0][@"textEdit"][@"range"],
                          (@{ @"start": @{ @"line": @4, @"character": @1 }, @"end": @{ @"line": @4, @"character": @4 } }));

    // a value's names: the games' table's
    NSArray<NSString *> *teams = [self labelsAt:path line:2 character:16];
    XCTAssertTrue([teams containsObject:@"TEAM_ENEMY"], @"%@", teams);
    XCTAssertEqualObjects([self labelsAt:path line:0 character:3], @[], @"a block's name is anything");
}

- (void)testHoverSaysWhatAKeyIs {
    self.server = [[UDExtDataLanguageServer alloc] initWithFileSystem:nil];
    [self request:@"initialize" params:@{}];
    NSString *path = @"ext_data/npcs/ud.npc";
    [self open:path text:UDGuardText];
    XCTAssertTrue([[self hoverAt:path line:3 character:2] hasPrefix:@"saber <saber>"], @"%@", [self hoverAt:path line:3 character:2]);
    XCTAssertNil([self hoverAt:path line:0 character:2], @"a block's name");
}

- (void)testANamesBlockIsFoundAndAMissingOneIsAProblem {
    [self startWithFiles:@{
        @"ext_data/sabers/ud.sab": @"ud_staff\n{\n\tname\t\"UD Staff\"\n}\n",
        @"ext_data/vehicles/weapons/ud.vwp": @"ud_laser\n{\n\tname\tud_laser\n}\n",
        @"effects/ud/boom.efx": @"Particle\n{\n\tlife 900\n}\n",
    }];
    NSString *path = @"ext_data/vehicles/ud_speeder.veh";
    NSArray<NSDictionary *> *diagnostics = [self diagnosticsOpening:path text:UDSpeederText];
    NSDictionary *missing = [diagnostics filteredArrayUsingPredicate:
        [NSPredicate predicateWithFormat:@"message CONTAINS 'no vehicle weapon named'"]].firstObject;
    XCTAssertEqualObjects(missing[@"message"], @"there is no vehicle weapon named 'ud_nothing' in ext_data/vehicles/weapons", @"%@", diagnostics);
    XCTAssertEqualObjects(missing[@"severity"], @1);
    XCTAssertEqualObjects(missing[@"range"][@"start"], (@{ @"line": @4, @"character": @7 }));

    NSArray *locations = [self request:@"textDocument/definition" params:[self at:path line:3 character:9]];
    XCTAssertEqual(locations.count, 1u);
    XCTAssertEqualObjects(locations[0][@"uri"], @"quarry:/file/ext_data/vehicles/weapons/ud.vwp");
    XCTAssertEqualObjects(locations[0][@"range"][@"start"], (@{ @"line": @0, @"character": @0 }));
    XCTAssertEqualObjects([self request:@"textDocument/definition" params:[self at:path line:4 character:9]], @[]);
    XCTAssertTrue([[self hoverAt:path line:4 character:9] hasSuffix:@"(not found)"]);
    XCTAssertTrue([[self hoverAt:path line:3 character:9] hasPrefix:@"ext_data/vehicles/weapons/ud.vwp, line 1"]);
    XCTAssertEqualObjects([self labelsAt:path line:3 character:9], @[ @"ud_laser" ], @"the weapons there are");

    // an effect: its file
    locations = [self request:@"textDocument/definition" params:[self at:path line:5 character:13]];
    XCTAssertEqualObjects([locations valueForKey:@"uri"], @[ @"quarry:/file/effects/ud/boom.efx" ]);

    // an NPC's saber
    NSString *npc = @"ext_data/npcs/ud.npc";
    [self open:npc text:UDGuardText];
    locations = [self request:@"textDocument/definition" params:[self at:npc line:3 character:9]];
    XCTAssertEqualObjects([locations valueForKey:@"uri"], @[ @"quarry:/file/ext_data/sabers/ud.sab" ]);
}

- (void)testASiegeTeamsClassesAreLookedFor {
    [self startWithFiles:@{
        @"ext_data/Siege/Classes/ud_scout.scl": @"ClassInfo\n{\n\tname\t\"UD Scout\"\n\tweapons\tWP_BLASTER\n\tuishader\tgfx/ud\n}\n",
    }];
    NSString *path = @"ext_data/Siege/Teams/ud_rebels.team";
    NSString *team = @"name\t\"UD Rebels\"\nClasses\n{\n\tclass1\t\"UD Scout\"\n\tclass2\t\"UD Nobody\"\n}\n";
    NSArray<NSDictionary *> *diagnostics = [self diagnosticsOpening:path text:team];
    XCTAssertEqualObjects([diagnostics valueForKey:@"message"], @[ @"there is no siege class named 'UD Nobody' in ext_data/Siege/Classes" ]);
    NSArray *locations = [self request:@"textDocument/definition" params:[self at:path line:3 character:12]];
    XCTAssertEqualObjects([locations valueForKey:@"uri"], @[ @"quarry:/file/ext_data/Siege/Classes/ud_scout.scl" ]);
    XCTAssertEqualObjects(locations[0][@"range"][@"start"], (@{ @"line": @2, @"character": @6 }));
    NSDictionary *scout = [self itemsAt:path line:4 character:9].firstObject;
    XCTAssertEqualObjects(scout[@"label"], @"UD Scout");
}

@end
