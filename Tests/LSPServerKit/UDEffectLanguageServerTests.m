//
//  UDEffectLanguageServerTests.m
//  UDQuakeToolsTests
//
//  udscript-lsp --language efx: Jedi Academy's effect files, over original
//  effects.
//

#import <XCTest/XCTest.h>
#import "UDEffectLanguageServer.h"
#import <LSPServerKit/UDJSONRPCConnection.h>
#import "UDGameWorkspace.h"

@interface UDEffectLanguageServerTests : XCTestCase
@property (nonatomic, strong) UDEffectLanguageServer *server;
@property (nonatomic, assign) NSInteger nextID;
@property (nonatomic, copy) NSString *rootDir;
@property (nonatomic, strong) UDGameWorkspace *workspace;
@end

static NSString *const UDCampfireText =
    @"repeatDelay 400\n"                                  // 0
    @"Particle\n"                                         // 1
    @"{\n"                                                // 2
    @"\tname\tembers\n"                                   // 3
    @"\tflags usePhysics \n"                              // 4
    @"\tsize\n"                                           // 5
    @"\t{\n"                                              // 6
    @"\t\tflags linear\n"                                 // 7
    @"\t}\n"                                              // 8
    @"\t\n"                                               // 9
    @"}\n"                                                // 10
    @"FxRunner\n"                                         // 11
    @"{\n"                                                // 12
    @"\tplayfx\n"                                         // 13
    @"\t[\n"                                              // 14
    @"\t\tenv/smoke\n"                                    // 15
    @"\t]\n"                                              // 16
    @"}\n"                                                // 17
    @"\n";                                                // 18

@implementation UDEffectLanguageServerTests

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
        @"uri": [UDEffectLanguageServer URIForPath:path], @"languageId": @"efx", @"version": @1, @"text": text } }];
}

- (NSDictionary *)at:(NSString *)path line:(NSInteger)line character:(NSInteger)character {
    return @{ @"textDocument": @{ @"uri": [UDEffectLanguageServer URIForPath:path] },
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
    self.server = [[UDEffectLanguageServer alloc] initWithFileSystem:self.workspace.fileSystem];
    NSDictionary *result = [self request:@"initialize" params:@{}];
    XCTAssertEqualObjects(result[@"capabilities"][@"definitionProvider"], @YES);
}

- (void)testCompletionOffersWhatEitherGameTakesThere {
    self.server = [[UDEffectLanguageServer alloc] initWithFileSystem:nil];
    [self request:@"initialize" params:@{}];
    [self open:@"effects/env/campfire.efx" text:UDCampfireText];
    NSString *path = @"effects/env/campfire.efx";

    NSArray<NSString *> *keys = [self labelsAt:path line:9 character:1];
    XCTAssertTrue([keys containsObject:@"life"]);
    XCTAssertTrue([keys containsObject:@"rgb"], @"a primitive's groups");
    XCTAssertFalse([keys containsObject:@"start"]);
    NSDictionary *wind = [[self itemsAt:path line:9 character:1]
        filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"label == 'wind'"]].firstObject;
    XCTAssertTrue([wind[@"documentation"] hasSuffix:@"Multiplayer only."], @"%@", wind);
    XCTAssertEqualObjects(wind[@"detail"], @"<min> [max]");

    NSArray<NSString *> *types = [self labelsAt:path line:18 character:0];
    XCTAssertTrue([types containsObject:@"repeatDelay"]);
    XCTAssertFalse([types containsObject:@"life"]);

    // a flags pair's flags, the word being written replaced
    NSArray<NSDictionary *> *flags = [self itemsAt:path line:4 character:18];
    XCTAssertTrue([[flags valueForKey:@"label"] containsObject:@"impactKills"]);
    XCTAssertEqualObjects(flags[0][@"textEdit"][@"range"][@"start"], (@{ @"line": @4, @"character": @18 }));
    NSArray<NSDictionary *> *partly = [self itemsAt:path line:4 character:12];
    XCTAssertEqualObjects(partly[0][@"textEdit"][@"range"],
                          (@{ @"start": @{ @"line": @4, @"character": @7 }, @"end": @{ @"line": @4, @"character": @12 } }));
    XCTAssertTrue([[self labelsAt:path line:7 character:8] containsObject:@"nonlinear"], @"a group's flags");
    XCTAssertEqualObjects([self labelsAt:path line:3 character:7], @[], @"a name's value is anything");
}

- (void)testHoverSaysWhatAWordDoes {
    self.server = [[UDEffectLanguageServer alloc] initWithFileSystem:nil];
    [self request:@"initialize" params:@{}];
    [self open:@"effects/env/campfire.efx" text:UDCampfireText];
    NSString *path = @"effects/env/campfire.efx";
    XCTAssertTrue([[self hoverAt:path line:0 character:3] hasPrefix:@"repeatDelay <milliseconds>"]);
    XCTAssertTrue([[self hoverAt:path line:4 character:2] hasPrefix:@"flags <flag>"]);
    XCTAssertTrue([[self hoverAt:path line:4 character:10] containsString:@"Moves and collides"], @"a flag");
    XCTAssertTrue([[self hoverAt:path line:15 character:4] hasPrefix:@"effects/env/smoke.efx"], @"where a name leads");
    XCTAssertNil([self hoverAt:path line:3 character:8], @"a name's value");
}

- (void)testAnEffectsNameGoesToItsFileAndAMissingOneIsAProblem {
    [self startWithFiles:@{ @"effects/env/smoke.efx": @"Particle\n{\n\tlife 900\n}\n" }];
    NSString *path = @"effects/env/campfire.efx";
    FILE *output = tmpfile();
    self.server.connection.output = output;
    [self open:path text:[UDCampfireText stringByReplacingOccurrencesOfString:@"\t]\n" withString:@"\t\tenv/ash\n\t]\n"]];

    rewind(output);
    NSData *body = [UDJSONRPCConnection readMessageFromFile:output];
    NSDictionary *published = body ? [NSJSONSerialization JSONObjectWithData:body options:0 error:NULL] : nil;
    self.server.connection.output = NULL;
    fclose(output);
    XCTAssertEqualObjects(published[@"method"], @"textDocument/publishDiagnostics");
    NSArray *messages = [published[@"params"][@"diagnostics"] valueForKey:@"message"];
    XCTAssertTrue([messages containsObject:@"there is no effect file effects/env/ash.efx"], @"%@", messages);
    XCTAssertEqual([messages filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF CONTAINS 'ash.efx'"]].count, 1u,
                   @"once, both games alike: %@", messages);
    NSDictionary *ash = [published[@"params"][@"diagnostics"]
        filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"message CONTAINS 'ash'"]].firstObject;
    XCTAssertEqualObjects(ash[@"range"][@"start"], (@{ @"line": @16, @"character": @2 }));

    NSArray *locations = [self request:@"textDocument/definition" params:[self at:path line:15 character:6]];
    XCTAssertEqual(locations.count, 1u, @"both games look in the same place");
    XCTAssertEqualObjects(locations[0][@"uri"], @"quarry:/file/effects/env/smoke.efx");
    XCTAssertEqualObjects([self request:@"textDocument/definition" params:[self at:path line:16 character:4]], @[]);
    XCTAssertEqualObjects([self request:@"textDocument/definition" params:[self at:path line:4 character:9]],
                          [NSNull null], @"a flag goes nowhere");

    XCTAssertEqualObjects([self labelsAt:path line:15 character:6], @[ @"env/smoke" ], @"the effects there are");
    XCTAssertTrue([[self hoverAt:path line:16 character:3] hasSuffix:@"(not found)"]);
}

@end
