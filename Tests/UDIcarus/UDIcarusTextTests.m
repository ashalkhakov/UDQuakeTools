/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusTextTests.m — a script's calls and places, what it says the
 * games do not know, and ICARUS' words.
 */

#import <XCTest/XCTest.h>
#import "UDIcarusText.h"
#import "UDIcarusLanguage.h"

@interface UDIcarusTextTests : XCTestCase
@end

@implementation UDIcarusTextTests

/// The place at the '|' of @a marked, the text without it.
static UDIcarusPlace *UDPlace(NSString *marked) {
    NSRange bar = [marked rangeOfString:@"|"];
    NSString *text = [marked stringByReplacingCharactersInRange:bar withString:@""];
    return [[UDIcarusText textOfData:[text dataUsingEncoding:NSUTF8StringEncoding]] placeAt:bar.location];
}

- (void)testCallsAreANameAndItsArguments {
    NSData *data = [@"set ( \"SET_ORIGIN\", < 1 2 3 > );\nwait ( random( 10, 20 ) );\naffect ( \"x\", FLUSH )\n{\n}\n"
                       dataUsingEncoding:NSUTF8StringEncoding];
    NSArray<UDIcarusCall *> *calls = [UDIcarusText textOfData:data].calls;
    XCTAssertEqualObjects([calls valueForKey:@"name"], (@[ @"set", @"wait", @"random", @"affect" ]));
    XCTAssertEqual(calls[0].arguments.count, 2u);
    XCTAssertEqualObjects([calls[0] stringArgument:0], @"SET_ORIGIN");
    XCTAssertNil(calls[0].arguments[1].token);  // the vector
    XCTAssertEqual(calls[1].arguments.count, 1u);  // the random
    XCTAssertEqual(calls[2].parent, calls[1]);
    XCTAssertEqual(calls[2].arguments.count, 2u);
    XCTAssertEqualObjects(calls[3].arguments[1].text, @"FLUSH");
}

- (void)testAPlaceIsACommandOrAnArgument {
    UDIcarusPlace *start = UDPlace(@"\twait ( 10 );\n\t|");
    XCTAssertEqual(start.kind, UDIcarusPlaceCommand);
    XCTAssertEqual(start.range.length, 0u);

    UDIcarusPlace *name = UDPlace(@"aff|");
    XCTAssertEqual(name.kind, UDIcarusPlaceCommand);
    XCTAssertEqualObjects(name.text, @"aff");

    UDIcarusPlace *word = UDPlace(@"affect ( \"x\", FL| )\n{\n}\n");
    XCTAssertEqual(word.kind, UDIcarusPlaceArgument);
    XCTAssertEqualObjects(word.call.name, @"affect");
    XCTAssertEqual(word.argument, 1u);
    XCTAssertEqualObjects(word.text, @"FL");

    UDIcarusPlace *empty = UDPlace(@"set ( \"SET_ORIGIN\", < 1 2 3 >, |");
    XCTAssertEqual(empty.argument, 2u);

    UDIcarusPlace *value = UDPlace(@"set ( \"SET_BEHAVIOR_STATE\", \"BS_|\" );\n");
    XCTAssertTrue(value.string);
    XCTAssertEqual(value.argument, 1u);
    XCTAssertTrue(NSEqualRanges(value.range, NSMakeRange(29, 3)));

    UDIcarusPlace *inner = UDPlace(@"wait ( get( FLOAT, \"co|\" ) );");
    XCTAssertEqualObjects(inner.call.name, @"get");
    XCTAssertEqual(inner.argument, 1u);
}

- (void)testAStringBeingWrittenEndsWhereItIs {
    // the tokenizer would read on to the next line's quote
    UDIcarusPlace *place = UDPlace(@"set ( \"SET_BEH|\nwait ( 1 );\nprint ( \"x\" );\n");
    XCTAssertEqual(place.kind, UDIcarusPlaceArgument);
    XCTAssertTrue(place.string);
    XCTAssertEqual(place.argument, 0u);
    XCTAssertEqualObjects(place.text, @"SET_BEH");
}

- (void)testItWarnsOfWhatNeitherGameKnows {
    NSData *data = [@"declare ( FLOAT, \"count\" );\n"
                    @"set ( \"count\", 1 );\n"
                    @"set ( \"SET_UD_NOTHING\", \"x\" );\n"
                    @"set ( \"SET_BEHAVIOR_STATE\", \"BS_UD\" );\n"
                    @"set ( \"SET_UNDYING\", \"yes\" );\n"
                    @"set ( \"set_behavior_state\", \"bs_flee\" );\n" dataUsingEncoding:NSUTF8StringEncoding];
    NSArray<UDConfigProblem *> *problems = [UDIcarusText textOfData:data].problems;
    XCTAssertEqual(problems.count, 3u);
    XCTAssertEqual([problems[0] lineIn:data], 3);
    XCTAssertFalse(problems[0].error);
    XCTAssertTrue([problems[0].message hasPrefix:@"\"SET_UD_NOTHING\" is no key"]);
    XCTAssertEqual([problems[1] lineIn:data], 4);
    XCTAssertEqualObjects(problems[2].message, @"\"yes\" is not true: SET_UNDYING takes it as false");
}

- (void)testTheKeysAreTheGames {
    UDIcarusLanguage *language = [UDIcarusLanguage language];
    UDIcarusSetKey *state = [language setKeyNamed:@"set_behavior_state"];
    XCTAssertEqualObjects(state.name, @"SET_BEHAVIOR_STATE");
    XCTAssertEqual(state.kind, 't');
    XCTAssertEqualObjects(state.table, @"BSTATE_STRINGS");
    XCTAssertEqual(state.games, UDIcarusGameBoth);
    XCTAssertTrue([state.valueNames containsObject:@"BS_CINEMATIC"]);
    UDIcarusSetKey *origin = [language setKeyNamed:@"SET_ORIGIN"];
    XCTAssertEqual(origin.kind, 'v');
    XCTAssertEqualObjects(origin.defaultValue, @"0.0 0.0 0.0");
    UDIcarusSetKey *spawn = [language setKeyNamed:@"SET_SPAWNSCRIPT"];
    XCTAssertEqualObjects(spawn.files, @"scripts/*.txt");
    XCTAssertEqualObjects([language setKeyNamed:@"SET_UNDYING"].valueNames, (@[ @"true", @"false" ]));
    XCTAssertGreaterThan(language.setKeys.count, 250u);

    XCTAssertEqualObjects([language commandNamed:@"AFFECT"].name, @"affect");
    XCTAssertTrue([language commandNamed:@"random"].value);
    XCTAssertEqualObjects([language wordsOfArgument:1 ofCommand:@"affect"], (@[ @"FLUSH", @"INSERT" ]));
    XCTAssertTrue([[language wordsOfArgument:0 ofCommand:@"camera"] containsObject:@"FADE"]);
    XCTAssertNil([language wordsOfArgument:0 ofCommand:@"wait"]);
}

- (void)testScriptsAreRunByTheirNames {
    XCTAssertEqualObjects([UDIcarusLanguage compiledPathOfScriptNamed:@"ud/door"], @"scripts/ud/door.IBI");
    XCTAssertEqualObjects([UDIcarusLanguage sourcePathOfScriptNamed:@"scripts/ud/door"], @"scripts/ud/door.txt");
    XCTAssertEqualObjects([UDIcarusLanguage scriptNameOfPath:@"scripts/ud/door.txt"], @"ud/door");
    XCTAssertNil([UDIcarusLanguage scriptNameOfPath:@"maps/ud.bsp"]);
}

@end
