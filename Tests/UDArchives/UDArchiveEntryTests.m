#import <XCTest/XCTest.h>
#import "UDArchiveEntry.h"

@interface UDArchiveEntryTests : XCTestCase
@end

@implementation UDArchiveEntryTests

- (void)testArchiveEntry {
    UDArchiveEntry *entry = [[UDArchiveEntry alloc] initWithPath:@"/maps/e1m1.bsp/"
                                                            size:123
                                                     contentType:@"application/octet-stream"
                                                      modifiedAt:[NSDate dateWithTimeIntervalSince1970:100]
                                                          source:nil];

    XCTAssertEqualObjects(entry.path, @"maps/e1m1.bsp", @"UDArchiveEntry should normalize path");
    XCTAssertEqualObjects(entry.name, @"e1m1.bsp", @"UDArchiveEntry should expose basename");
    XCTAssertEqual(entry.size, 123ULL, @"UDArchiveEntry should expose size");
}

- (void)testPlainTextIsTheGamesTextFilesOrBytesWithoutControls {
    NSData *binary = [NSData dataWithBytes:"\x01\x02PK" length:4];
    XCTAssertTrue([UDArchiveEntry isPlainTextAtPath:@"materials/base.MTR" data:binary], @"a text file of the games', by its extension");
    XCTAssertFalse([UDArchiveEntry isPlainTextAtPath:@"textures/a.tga" data:binary]);
    XCTAssertTrue([UDArchiveEntry isPlainTextAtPath:@"readme" data:[@"a\tb\r\n" dataUsingEncoding:NSUTF8StringEncoding]]);
    XCTAssertTrue([UDArchiveEntry isPlainTextAtPath:@"empty.bin" data:[NSData data]]);
}

@end

