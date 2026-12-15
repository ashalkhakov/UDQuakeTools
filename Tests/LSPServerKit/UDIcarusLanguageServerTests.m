//
//  UDIcarusLanguageServerTests.m
//  UDQuakeToolsTests
//
//  udscript-lsp --language icarus: Jedi Academy's ICARUS scripts, over
//  original ones.
//

#import <XCTest/XCTest.h>
#import "UDIcarusLanguageServer.h"
#import <LSPServerKit/UDJSONRPCConnection.h>
#import "UDGameWorkspace.h"

@interface UDIcarusLanguageServerTests : XCTestCase
@property (nonatomic, strong) UDIcarusLanguageServer *server;
@property (nonatomic, assign) NSInteger nextID;
@property (nonatomic, copy) NSString *rootDir;
@property (nonatomic, strong) UDGameWorkspace *workspace;
@end

static NSString *const UDDoorText =
    @"declare ( FLOAT, \"opened\" );\n"                   // 0
    @"task ( \"walk\" )\n"                                 // 1
    @"{\n"                                                 // 2
    @"\tset ( \"SET_NAVGOAL\", \"door1\" );\n"             // 3
    @"}\n"                                                 // 4
    @"affect ( \"guard1\", FLUSH )\n"                      // 5
    @"{\n"                                                 // 6
    @"\tset ( \"SET_BEHAVIOR_STATE\", \"BS_CINEMATIC\" );\n" // 7
    @"\tdowait ( \"walk\" );\n"                            // 8
    @"\tset ( \"opened\", 1 );\n"                          // 9
    @"\tset ( \"SET_USESCRIPT\", \"ud/other\" );\n"        // 10
    @"\trun ( \"ud/other\" );\n"                           // 11
    @"\t\n"                                                // 12
    @"}\n";                                                // 13

@implementation UDIcarusLanguageServerTests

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
        @"uri": [UDIcarusLanguageServer URIForPath:path], @"languageId": @"icarus", @"version": @1, @"text": text } }];
}

- (NSDictionary *)at:(NSString *)path line:(NSInteger)line character:(NSInteger)character {
    return @{ @"textDocument": @{ @"uri": [UDIcarusLanguageServer URIForPath:path] },
              @"position": @{ @"line": @(line), @"character": @(character) } };
}

- (NSArray<NSString *> *)labelsAt:(NSString *)path line:(NSInteger)line character:(NSInteger)character {
    NSDictionary *result = [self request:@"textDocument/completion" params:[self at:path line:line character:character]];
    return [result[@"items"] valueForKey:@"label"];
}

- (NSString *)hoverAt:(NSString *)path line:(NSInteger)line character:(NSInteger)character {
    id hover = [self request:@"textDocument/hover" params:[self at:path line:line character:character]];
    return hover == [NSNull null] ? nil : hover[@"contents"][@"value"];
}

/// A project's base with @a files (paths and texts) in it, and the server over it.
- (void)startWithFiles:(NSDictionary<NSString *, NSString *> *)files {
    self.rootDir = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [[NSFileManager defaultManager] createDirectoryAtPath:[self.rootDir stringByAppendingPathComponent:@"base"]
                              withIntermediateDirectories:YES attributes:nil error:NULL];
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
    self.server = [[UDIcarusLanguageServer alloc] initWithFileSystem:self.workspace.fileSystem];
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

- (void)testCompletionOffersTheStatementsKeysAndWords {
    [self startWithFiles:@{ @"scripts/ud/other.txt": @"wait ( 10 );\n", @"scripts/ud/door.txt": UDDoorText }];
    NSString *path = @"scripts/ud/door.txt";
    [self open:path text:UDDoorText];
    // a statement where one goes
    NSArray *statements = [self labelsAt:path line:12 character:1];
    XCTAssertTrue([statements containsObject:@"affect"]);
    XCTAssertTrue([statements containsObject:@"waitsignal"]);
    XCTAssertFalse([statements containsObject:@"random"]);
    // set's keys, and the variables declared
    NSArray *keys = [self labelsAt:path line:7 character:8];
    XCTAssertTrue([keys containsObject:@"SET_BEHAVIOR_STATE"]);
    XCTAssertTrue([keys containsObject:@"opened"]);
    // a key's value: its table's names
    NSArray *states = [self labelsAt:path line:7 character:32];
    XCTAssertTrue([states containsObject:@"BS_CINEMATIC"]);
    XCTAssertTrue([states containsObject:@"BS_FLEE"]);
    // affect's second argument
    XCTAssertEqualObjects([self labelsAt:path line:5 character:20], (@[ @"FLUSH", @"INSERT" ]));
    // the tasks dowait starts
    XCTAssertEqualObjects([self labelsAt:path line:8 character:11], @[ @"walk" ]);
    // the scripts run, and a SET_…SCRIPT, names
    XCTAssertTrue([[self labelsAt:path line:11 character:8] containsObject:@"ud/other"]);
    XCTAssertTrue([[self labelsAt:path line:10 character:27] containsObject:@"ud/door"]);
}

- (void)testAStringBeingWrittenIsCompletedWhereItIs {
    [self startWithFiles:@{}];
    NSString *path = @"scripts/ud/typing.txt";
    [self open:path text:@"set ( \"SET_BEHAV\nwait ( 10 );\n"];
    NSDictionary *result = [self request:@"textDocument/completion" params:[self at:path line:0 character:16]];
    NSDictionary *item = nil;
    for (NSDictionary *candidate in result[@"items"]) {
        if ([candidate[@"label"] isEqualToString:@"SET_BEHAVIOR_STATE"]) item = candidate;
    }
    XCTAssertNotNil(item);
    XCTAssertEqualObjects(item[@"textEdit"][@"range"][@"start"], (@{ @"line": @0, @"character": @7 }));
    XCTAssertEqualObjects(item[@"textEdit"][@"range"][@"end"], (@{ @"line": @0, @"character": @16 }));
}

- (void)testHoverSaysWhatAWordIs {
    [self startWithFiles:@{ @"scripts/ud/other.txt": @"wait ( 10 );\n" }];
    NSString *path = @"scripts/ud/door.txt";
    [self open:path text:UDDoorText];
    XCTAssertTrue([[self hoverAt:path line:5 character:2] hasPrefix:@"affect ( \"name\", FLUSH|INSERT ) { … }"]);
    NSString *key = [self hoverAt:path line:7 character:12];
    XCTAssertTrue([key hasPrefix:@"SET_BEHAVIOR_STATE: a name of BSTATE_STRINGS"], @"%@", key);
    XCTAssertTrue([[self hoverAt:path line:5 character:21] containsString:@"Drops what the entity was running"]);
    XCTAssertEqualObjects([self hoverAt:path line:11 character:10], @"scripts/ud/other.txt");
}

- (void)testDefinitionGoesToTheScriptTheTaskAndTheVariable {
    [self startWithFiles:@{ @"scripts/ud/other.txt": @"wait ( 10 );\n" }];
    NSString *path = @"scripts/ud/door.txt";
    [self open:path text:UDDoorText];
    NSArray *script = [self request:@"textDocument/definition" params:[self at:path line:11 character:10]];
    XCTAssertEqualObjects([script valueForKey:@"uri"], @[ [UDIcarusLanguageServer URIForPath:@"scripts/ud/other.txt"] ]);
    NSArray *task = [self request:@"textDocument/definition" params:[self at:path line:8 character:12]];
    XCTAssertEqual(task.count, 1u);
    XCTAssertEqualObjects(task.firstObject[@"range"][@"start"], (@{ @"line": @1, @"character": @7 }));
    NSArray *variable = [self request:@"textDocument/definition" params:[self at:path line:9 character:9]];
    XCTAssertEqualObjects(variable.firstObject[@"range"][@"start"], (@{ @"line": @0, @"character": @17 }));
}

- (void)testProblemsAreWhatIBIzeStopsAtAndWhatTheGamesDoNotKnow {
    [self startWithFiles:@{}];
    NSArray *stops = [self diagnosticsOpening:@"scripts/ud/bad.txt"
                                         text:@"wait ( 10 );\nfrobnicate ( \"x\" );\n"];
    XCTAssertEqual(stops.count, 1u);
    XCTAssertEqualObjects(stops.firstObject[@"message"], @"unknown statement 'frobnicate'");
    XCTAssertEqualObjects(stops.firstObject[@"severity"], @1);
    XCTAssertEqualObjects(stops.firstObject[@"range"][@"start"][@"line"], @1);

    NSArray *unknown = [self diagnosticsOpening:@"scripts/ud/keys.txt"
                                           text:@"set ( \"SET_UD_NOTHING\", \"1\" );\nset ( \"SET_BEHAVIOR_STATE\", \"BS_UD\" );\n"];
    XCTAssertEqual(unknown.count, 2u);
    XCTAssertEqualObjects(unknown[0][@"severity"], @2);
    XCTAssertTrue([unknown[0][@"message"] hasPrefix:@"\"SET_UD_NOTHING\" is no key either game handles"]);
    XCTAssertEqualObjects(unknown[0][@"range"][@"start"], (@{ @"line": @0, @"character": @7 }));
    XCTAssertTrue([unknown[1][@"message"] hasPrefix:@"\"BS_UD\" is none of BSTATE_STRINGS's names"]);

    XCTAssertEqual([self diagnosticsOpening:@"scripts/ud/door.txt" text:UDDoorText].count, 0u);
}

@end
