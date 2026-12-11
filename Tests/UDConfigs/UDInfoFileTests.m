/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDInfoFileTests.m — an arena file as UI_ParseInfos reads it: each block
 * an info string (the newest pair first, a key's last value its value, a
 * value its line lacks "<NULL>", a value Info_SetValueForKey refuses not
 * set), what it prints; and its edits: a key's or a value's token, a
 * pair's line, a block's lines, each as a fresh read of the text after it
 * has it.
 */

#import <XCTest/XCTest.h>
#import "UDInfoFile.h"

static NSString *const UDArenasText =
    @"// original arenas\n"
    @"{\n"
    @"map\t\t\"udm1\"\n"
    @"longname\t\"The Test Hall\"\n"
    @"fraglimit\t15\n"
    @"type\t\t\"ffa tourney\"\n"
    @"}\n"
    @"\n"
    @"{\n"
    @"\tmap udm2\n"
    @"\tbots\n"
    @"\tLongName \"Second\" // the second\n"
    @"}\n";

static NSData *UDData(NSString *text) {
    return [text dataUsingEncoding:NSISOLatin1StringEncoding];
}

static NSString *UDString(NSData *data) {
    return [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
}

@interface UDInfoFileTests : XCTestCase
@end

@implementation UDInfoFileTests

- (void)assertFile:(UDInfoFile *)file reads:(NSData *)text {
    XCTAssertEqualObjects(file.text, text, @"its text, each edit made to it");
    UDInfoFile *fresh = [UDInfoFile infoFileOfText:text name:file.name];
    XCTAssertEqualObjects([file.infos valueForKey:@"infoString"], [fresh.infos valueForKey:@"infoString"]);
    XCTAssertEqual(file.infos.count, fresh.infos.count);
    for (NSUInteger i = 0; i < file.infos.count && i < fresh.infos.count; i++) {
        UDInfo *a = file.infos[i], *b = fresh.infos[i];
        XCTAssertTrue(NSEqualRanges(a.open.range, b.open.range));
        XCTAssertTrue(NSEqualRanges(a.close.range, b.close.range));
        XCTAssertEqual(a.pairs.count, b.pairs.count);
        for (NSUInteger p = 0; p < a.pairs.count && p < b.pairs.count; p++) {
            XCTAssertEqualObjects(a.pairs[p].description, b.pairs[p].description);
            XCTAssertTrue(NSEqualRanges(a.pairs[p].key.range, b.pairs[p].key.range), @"%@", a.pairs[p]);
            XCTAssertTrue(NSEqualRanges(a.pairs[p].value.range, b.pairs[p].value.range), @"%@", a.pairs[p]);
        }
    }
    XCTAssertEqualObjects([file.problems valueForKey:@"description"], [fresh.problems valueForKey:@"description"]);
}

- (void)testItsBlocks {
    UDInfoFile *file = [UDInfoFile infoFileOfText:UDData(UDArenasText) name:@"scripts/arenas.txt"];
    XCTAssertEqual(file.infos.count, 2u);
    XCTAssertEqual(file.problems.count, 0u, @"%@", file.problems);
    UDInfo *first = file.infos[0];
    XCTAssertEqualObjects(first.infoString, @"\\type\\ffa tourney\\fraglimit\\15\\longname\\The Test Hall\\map\\udm1", @"the newest first");
    XCTAssertEqualObjects([first infoValueForKey:@"LONGNAME"], @"The Test Hall", @"case ignored");
    XCTAssertEqualObjects([first infoValueForKey:@"bots"], @"");
    UDInfo *second = file.infos[1];
    XCTAssertNil(second.pairs[1].value, @"bots: its line has no value");
    XCTAssertEqualObjects(second.pairs[1].valueText, @"<NULL>");
    XCTAssertEqualObjects([second infoValueForKey:@"bots"], @"<NULL>");
    XCTAssertEqualObjects([second infoValueForKey:@"longname"], @"Second");
}

- (void)testWhatTheEnginePrints {
    UDInfoFile *file = [UDInfoFile infoFileOfText:UDData(@"{ map a;b }\nmap\n") name:@"x.arena"];
    NSArray *messages = [file.problems valueForKey:@"message"];
    XCTAssertTrue([messages containsObject:@"Can't use keys or values with a ';': map = a;b"], @"%@", messages);
    XCTAssertTrue([messages containsObject:@"Missing { in info file"], @"%@", messages);
    XCTAssertEqualObjects(file.infos[0].infoString, @"");

    UDInfoFile *open = [UDInfoFile infoFileOfText:UDData(@"{ map a\n") name:@"y.arena"];
    XCTAssertEqualObjects([open.problems valueForKey:@"message"], (@[@"Unexpected end of info file"]));
    XCTAssertEqual(open.infos.count, 1u, @"its block taken all the same");
    XCTAssertNil(open.infos[0].close);

    NSMutableString *big = [NSMutableString string];
    while (big.length < UD_MAX_ARENAS_TEXT) [big appendString:@"{ map x }\n"];
    UDInfoFile *large = [UDInfoFile infoFileOfText:UDData(big) name:@"z.arena"];
    XCTAssertEqual(large.infos.count, 0u);
    XCTAssertTrue([large.problems.firstObject.message hasPrefix:@"file too large: z.arena"]);
}

- (void)testAKeyOrAValueIsItsTokenAlone {
    NSData *text = UDData(UDArenasText);
    UDInfoFile *file = [UDInfoFile infoFileOfText:text name:@"a.txt"];
    NSString *problem = nil;
    UDTextEdit *edit = [file setField:UDInfoFieldValue ofPair:1 info:0 to:@"A New Name" problem:&problem];
    XCTAssertNotNil(edit, @"%@", problem);
    text = [edit applyTo:text];
    XCTAssertEqualObjects(UDString(text), [UDArenasText stringByReplacingOccurrencesOfString:@"\"The Test Hall\"" withString:@"\"A New Name\""]);
    XCTAssertEqualObjects([file.infos[0] infoValueForKey:@"longname"], @"A New Name");
    [self assertFile:file reads:text];

    edit = [file setField:UDInfoFieldValue ofPair:0 info:1 to:@"udm3" problem:&problem];
    text = [edit applyTo:text];
    XCTAssertTrue([UDString(text) containsString:@"\tmap udm3\n"]);
    [self assertFile:file reads:text];

    // a value its line lacks: after its key
    edit = [file setField:UDInfoFieldValue ofPair:1 info:1 to:@"\"sarge\"" problem:&problem];
    XCTAssertNil(edit, @"a quote in it");
    edit = [file setField:UDInfoFieldValue ofPair:1 info:1 to:@"sarge grunt" problem:&problem];
    text = [edit applyTo:text];
    XCTAssertTrue([UDString(text) containsString:@"\tbots \"sarge grunt\"\n"]);
    XCTAssertEqualObjects([file.infos[1] infoValueForKey:@"bots"], @"sarge grunt");
    [self assertFile:file reads:text];

    edit = [file setField:UDInfoFieldKey ofPair:2 info:1 to:@"longname" problem:&problem];
    text = [edit applyTo:text];
    XCTAssertTrue([UDString(text) containsString:@"\tlongname \"Second\" // the second\n"]);
    [self assertFile:file reads:text];
}

- (void)testPairsAndBlocksAreAddedTakenOutAndPutBack {
    NSData *text = UDData(UDArenasText);
    UDInfoFile *file = [UDInfoFile infoFileOfText:text name:@"a.txt"];

    UDTextEdit *edit = [file addPair:@"timelimit" value:@"20" toInfo:0 problem:NULL];
    NSData *added = [edit applyTo:text];
    XCTAssertTrue([UDString(added) containsString:@"type\t\t\"ffa tourney\"\ntimelimit 20\n}\n"], @"%@", UDString(added));
    XCTAssertEqualObjects([file.infos[0] infoValueForKey:@"timelimit"], @"20");
    [self assertFile:file reads:added];

    // the second's pair, taken out, put back
    edit = [file removePair:2 ofInfo:1];
    NSString *removed = UDLatin1String(added, edit.range);
    NSData *without = [edit applyTo:added];
    XCTAssertFalse([UDString(without) containsString:@"Second"]);
    XCTAssertEqualObjects([file.infos[1] infoValueForKey:@"longname"], @"");
    [self assertFile:file reads:without];
    edit = [file insertPairText:removed at:edit.range.location pair:2 info:1];
    XCTAssertEqualObjects([edit applyTo:without], added);
    [self assertFile:file reads:added];

    // a block, added; the first, taken out and put back
    edit = [file addInfoWithPairs:@[@[@"map", @"udm4"], @[@"longname", @"The Fourth"]] problem:NULL];
    NSData *four = [edit applyTo:added];
    XCTAssertTrue([UDString(four) hasSuffix:@"// the second\n}\n{\n\tmap udm4\n\tlongname \"The Fourth\"\n}\n"], @"%@", UDString(four));
    XCTAssertEqual(file.infos.count, 3u);
    [self assertFile:file reads:four];

    edit = [file removeInfo:0];
    removed = UDLatin1String(four, edit.range);
    NSData *less = [edit applyTo:four];
    XCTAssertEqual(file.infos.count, 2u);
    XCTAssertEqualObjects([file.infos[0] infoValueForKey:@"map"], @"udm2");
    [self assertFile:file reads:less];
    edit = [file insertInfoText:removed at:edit.range.location info:0];
    XCTAssertEqualObjects([edit applyTo:less], four);
    [self assertFile:file reads:four];

    // a file of none
    NSData *empty = [NSData data];
    UDInfoFile *none = [UDInfoFile infoFileOfText:empty name:@"e.arena"];
    NSData *one = [[none addInfoWithPairs:@[@[@"map", @"x"]] problem:NULL] applyTo:empty];
    XCTAssertEqualObjects(UDString(one), @"{\n\tmap x\n}\n");
    [self assertFile:none reads:one];
}

- (void)testAValueALineLacksIsAddedAndTakenOut {
    NSData *text = [@"{\n\tmap udm1\n\tbots // none yet\n}\n" dataUsingEncoding:NSISOLatin1StringEncoding];
    UDInfoFile *file = [UDInfoFile infoFileOfText:text name:@"t.arena"];
    XCTAssertEqualObjects([file.infos[0] infoValueForKey:@"bots"], @"<NULL>");
    UDTextEdit *edit = [file setField:UDInfoFieldValue ofPair:1 info:0 to:@"sarge" problem:NULL];
    NSData *set = [edit applyTo:text];
    XCTAssertEqualObjects(UDString(set), @"{\n\tmap udm1\n\tbots sarge // none yet\n}\n");
    [self assertFile:file reads:set];
    edit = [file removeValueOfPair:1 info:0];
    XCTAssertEqualObjects([edit applyTo:set], text);
    XCTAssertEqualObjects([file.infos[0] infoValueForKey:@"bots"], @"<NULL>");
    [self assertFile:file reads:text];
    XCTAssertNil([file removeValueOfPair:1 info:0], @"it has none");
}

- (void)testATokenIsWhatTheGameReadsAndSets {
    XCTAssertEqualObjects([UDInfoFile tokenTextOf:@"udm1"], @"udm1");
    XCTAssertEqualObjects([UDInfoFile tokenTextOf:@"The First"], @"\"The First\"");
    // Info_SetValueForKey refuses these; a line break ends a token
    for (NSString *value in @[ @"", @"a\"b", @"a\\b", @"a;b", @"a\nb" ]) {
        XCTAssertNil([UDInfoFile tokenTextOf:value], @"%@", value);
    }
}

- (void)testANumberAsTheGameReadsItAll {
    XCTAssertTrue(UDConfigIsInteger(@"-12"));
    XCTAssertFalse(UDConfigIsInteger(@"1.5"));
    XCTAssertFalse(UDConfigIsInteger(@" 1"), @"all of it, nothing skipped");
    XCTAssertTrue(UDConfigIsFloat(@"1.5"));
    XCTAssertFalse(UDConfigIsFloat(@"1.5x"));
}

- (void)testALevelshotAndANewArena {
    UDInfoFile *file = [UDInfoFile infoFileOfText:UDData(@"{ map q3dm1 longname \"Arena\" }\n{ longname x }\n") name:@"a.arena"];
    XCTAssertEqualObjects(file.infos[0].levelshotName, @"levelshots/q3dm1");
    XCTAssertNil(file.infos[1].levelshotName, @"no map");
    NSArray<NSArray<NSString *> *> *pairs = [UDInfoFile pairsOfNewArena];
    XCTAssertEqualObjects(pairs[0], (@[@"map", @"mapname"]));
    XCTAssertEqual(pairs.count, 3u);
}

@end
