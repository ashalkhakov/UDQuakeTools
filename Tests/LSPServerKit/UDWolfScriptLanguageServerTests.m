//
//  UDWolfScriptLanguageServerTests.m
//  UDQuakeToolsTests
//
//  udscript-lsp --language rtcw: Return to Castle Wolfenstein's .ai and
//  .script, over original scripts of a made-up map.
//

#import <XCTest/XCTest.h>
#import "UDWolfScriptLanguageServer.h"
#import "UDGameWorkspace.h"

@interface UDWolfScriptLanguageServerTests : XCTestCase
@property (nonatomic, strong) UDWolfScriptLanguageServer *server;
@property (nonatomic, assign) NSInteger nextID;
@property (nonatomic, copy) NSString *rootDir;
@property (nonatomic, strong) UDGameWorkspace *workspace;
@end

static NSString *const UDTowerAIText =
    @"// the tower's guards\n"                            // 0
    @"player\n"                                           // 1
    @"{\n"                                                // 2
    @"\tspawn\n"                                          // 3
    @"\t{\n"                                              // 4
    @"\t\ttrigger guard1 wake\n"                          // 5
    @"\t}\n"                                              // 6
    @"}\n"                                                // 7
    @"\n"                                                 // 8
    @"guard1\n"                                           // 9
    @"{\n"                                                // 10
    @"\tattributes\n"                                     // 11
    @"\t{\n"                                              // 12
    @"\t\taim_skill 0.5\n"                                // 13
    @"\t\t\n"                                             // 14
    @"\t}\n"                                              // 15
    @"\ttrigger wake\n"                                   // 16
    @"\t{\n"                                              // 17
    @"\t\twait 2\n"                                       // 18
    @"\t\t\n"                                             // 19
    @"\t}\n"                                              // 20
    @"}\n";                                               // 21

static NSString *const UDTowerScriptText =
    @"lift\n"                                             // 0
    @"{\n"                                                // 1
    @"\ttrigger up\n"                                     // 2
    @"\t{\n"                                              // 3
    @"\t\ttrigger guard1 wake\n"                          // 4
    @"\t}\n"                                              // 5
    @"}\n";                                               // 6

@implementation UDWolfScriptLanguageServerTests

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
        @"uri": [UDWolfScriptLanguageServer URIForPath:path], @"languageId": @"wolfscript", @"version": @1, @"text": text } }];
}

- (NSDictionary *)at:(NSString *)path line:(NSInteger)line character:(NSInteger)character {
    return @{ @"textDocument": @{ @"uri": [UDWolfScriptLanguageServer URIForPath:path] },
              @"position": @{ @"line": @(line), @"character": @(character) } };
}

- (NSArray<NSString *> *)labelsAt:(NSString *)path line:(NSInteger)line character:(NSInteger)character {
    NSDictionary *result = [self request:@"textDocument/completion" params:[self at:path line:line character:character]];
    return [result[@"items"] valueForKey:@"label"];
}

- (void)startWithTheTower {
    self.server = [[UDWolfScriptLanguageServer alloc] initWithFileSystem:nil];
    NSDictionary *result = [self request:@"initialize" params:@{}];
    XCTAssertEqualObjects(result[@"capabilities"][@"definitionProvider"], @YES);
    [self open:@"maps/tower.ai" text:UDTowerAIText];
    [self open:@"maps/tower.script" text:UDTowerScriptText];
}

- (void)testCompletionOffersWhatTheParserTakesThere {
    [self startWithTheTower];

    NSArray<NSString *> *events = [self labelsAt:@"maps/tower.ai" line:3 character:1];
    XCTAssertTrue([events containsObject:@"spawn"]);
    XCTAssertTrue([events containsObject:@"statechange"]);
    XCTAssertTrue([events containsObject:@"attributes"], @"an AI's block takes its attributes");
    XCTAssertFalse([events containsObject:@"wait"]);

    NSArray<NSString *> *actions = [self labelsAt:@"maps/tower.ai" line:19 character:2];
    XCTAssertTrue([actions containsObject:@"wait"]);
    XCTAssertFalse([actions containsObject:@"spawn"]);
    NSDictionary *result = [self request:@"textDocument/completion" params:[self at:@"maps/tower.ai" line:19 character:2]];
    NSDictionary *wait = [result[@"items"] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"label == 'wait'"]].firstObject;
    XCTAssertEqualObjects(wait[@"detail"], @"wait <duration/FOREVER> [moverange] [facetarget]");

    XCTAssertTrue([[self labelsAt:@"maps/tower.ai" line:14 character:2] containsObject:@"AIM_SKILL"]);

    // trigger <name> <event>: the map's blocks, in its .ai and .script; that block's trigger events
    NSArray<NSString *> *names = [self labelsAt:@"maps/tower.ai" line:5 character:10];
    XCTAssertEqualObjects([NSSet setWithArray:names], ([NSSet setWithObjects:@"player", @"guard1", @"lift", nil]));
    XCTAssertEqualObjects([self labelsAt:@"maps/tower.ai" line:5 character:17], @[ @"wake" ]);

    // the entities' actions differ: no AI attributes there
    NSArray<NSString *> *entityEvents = [self labelsAt:@"maps/tower.script" line:2 character:1];
    XCTAssertTrue([entityEvents containsObject:@"trigger"]);
    XCTAssertFalse([entityEvents containsObject:@"attributes"]);
    XCTAssertEqualObjects([self labelsAt:@"maps/tower.script" line:0 character:0], @[], @"a block's name is the map's");
}

- (void)testHoverShowsAnEventsOrActionsSyntax {
    [self startWithTheTower];
    NSDictionary *hover = [self request:@"textDocument/hover" params:[self at:@"maps/tower.ai" line:18 character:3]];
    XCTAssertTrue([hover[@"contents"][@"value"] hasPrefix:@"wait <duration/FOREVER>"], @"%@", hover);
    hover = [self request:@"textDocument/hover" params:[self at:@"maps/tower.ai" line:16 character:2]];
    XCTAssertTrue([hover[@"contents"][@"value"] containsString:@"something has triggered us"], @"%@", hover);
    XCTAssertEqualObjects([self request:@"textDocument/hover" params:[self at:@"maps/tower.ai" line:18 character:7]],
                          [NSNull null], @"a parameter");
    XCTAssertEqualObjects([self request:@"textDocument/hover" params:[self at:@"maps/tower.ai" line:13 character:3]],
                          [NSNull null], @"an attribute is no action");
}

- (void)testATriggerGoesToItsBlocksTriggerEvent {
    [self startWithTheTower];
    NSArray *locations = [self request:@"textDocument/definition" params:[self at:@"maps/tower.ai" line:5 character:18]];
    XCTAssertEqual(locations.count, 1u);
    XCTAssertEqualObjects(locations[0][@"uri"], @"quarry:/file/maps/tower.ai");
    XCTAssertEqualObjects(locations[0][@"range"][@"start"], (@{ @"line": @16, @"character": @1 }));

    locations = [self request:@"textDocument/definition" params:[self at:@"maps/tower.ai" line:5 character:12]];
    XCTAssertEqualObjects(locations[0][@"range"][@"start"], (@{ @"line": @9, @"character": @0 }));

    // from the entities' script, to the AI's
    locations = [self request:@"textDocument/definition" params:[self at:@"maps/tower.script" line:4 character:18]];
    XCTAssertEqual(locations.count, 1u);
    XCTAssertEqualObjects(locations[0][@"uri"], @"quarry:/file/maps/tower.ai");
    XCTAssertEqualObjects(locations[0][@"range"][@"start"], (@{ @"line": @16, @"character": @1 }));

    XCTAssertEqualObjects([self request:@"textDocument/definition" params:[self at:@"maps/tower.ai" line:18 character:3]],
                          [NSNull null], @"wait goes nowhere");
}

/// The notifications the server wrote to @a output.
static NSArray<NSDictionary *> *UDNotifications(FILE *output) {
    rewind(output);
    NSMutableArray *messages = [NSMutableArray array];
    NSData *body;
    while ((body = [UDJSONRPCConnection readMessageFromFile:output]) != nil) {
        [messages addObject:[NSJSONSerialization JSONObjectWithData:body options:0 error:NULL]];
    }
    return messages;
}

- (void)testWhatTheGameStopsAtIsADiagnostic {
    self.server = [[UDWolfScriptLanguageServer alloc] initWithFileSystem:nil];
    [self request:@"initialize" params:@{}];
    FILE *output = tmpfile();
    self.server.connection.output = output;

    [self open:@"maps/broken.script" text:@"lift\n{\n\tfly away\n\t{\n\t}\n}\n"];
    NSArray<NSDictionary *> *messages = UDNotifications(output);
    XCTAssertEqual(messages.count, 1u);
    XCTAssertEqualObjects(messages[0][@"method"], @"textDocument/publishDiagnostics");
    XCTAssertEqualObjects(messages[0][@"params"][@"uri"], @"quarry:/file/maps/broken.script");
    NSArray *diagnostics = messages[0][@"params"][@"diagnostics"];
    XCTAssertEqual(diagnostics.count, 1u);
    XCTAssertEqualObjects(diagnostics[0][@"severity"], @1);
    XCTAssertTrue([diagnostics[0][@"message"] containsString:@"unknown event: fly"], @"%@", diagnostics[0]);
    XCTAssertEqualObjects(diagnostics[0][@"range"], (@{ @"start": @{ @"line": @2, @"character": @1 },
                                                         @"end": @{ @"line": @2, @"character": @4 } }));

    // closed: they are taken away
    fclose(output);
    output = tmpfile();
    self.server.connection.output = output;
    [self notify:@"textDocument/didClose" params:@{ @"textDocument": @{ @"uri": @"quarry:/file/maps/broken.script" } }];
    messages = UDNotifications(output);
    XCTAssertEqual(messages.count, 1u);
    XCTAssertEqualObjects(messages[0][@"params"][@"diagnostics"], @[]);
    self.server.connection.output = NULL;
    fclose(output);
}

- (void)testTheOtherScriptComesFromTheFileSystemAndItsChanges {
    self.rootDir = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    NSString *maps = [self.rootDir stringByAppendingPathComponent:@"base/maps"];
    [[NSFileManager defaultManager] createDirectoryAtPath:maps withIntermediateDirectories:YES attributes:nil error:NULL];
    [UDTowerAIText writeToFile:[maps stringByAppendingPathComponent:@"tower.ai"] atomically:YES encoding:NSUTF8StringEncoding error:NULL];

    self.workspace = [[UDGameWorkspace alloc] initWithDictionary:@{ @"fs_basepath": self.rootDir, @"fs_savepath": self.rootDir,
                                                                    @"fs_cdpath": self.rootDir, @"fs_game": @"base" }
                                                   rootDirectory:self.rootDir];
    XCTAssertTrue([self.workspace startup:NULL]);
    self.server = [[UDWolfScriptLanguageServer alloc] initWithFileSystem:self.workspace.fileSystem];
    [self request:@"initialize" params:@{}];
    [self open:@"maps/tower.script" text:UDTowerScriptText];

    NSArray *locations = [self request:@"textDocument/definition" params:[self at:@"maps/tower.script" line:4 character:18]];
    XCTAssertEqual(locations.count, 1u);
    XCTAssertEqualObjects(locations[0][@"range"][@"start"], (@{ @"line": @16, @"character": @1 }));

    // The workspace writes tower.ai: the event moves.
    [[@"\n" stringByAppendingString:UDTowerAIText] writeToFile:[maps stringByAppendingPathComponent:@"tower.ai"]
                                                    atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    [self notify:@"workspace/didChangeWatchedFiles" params:@{ @"changes": @[
        @{ @"uri": [UDWolfScriptLanguageServer URIForPath:@"maps/tower.ai"], @"type": @2 } ] }];
    locations = [self request:@"textDocument/definition" params:[self at:@"maps/tower.script" line:4 character:18]];
    XCTAssertEqualObjects(locations[0][@"range"][@"start"], (@{ @"line": @17, @"character": @1 }));
}

@end
