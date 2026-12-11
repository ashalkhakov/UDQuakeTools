/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectFileTests.m — effect files read as Jedi Academy's two effects
 * systems read them, over original effects.
 */

#import <XCTest/XCTest.h>
#import "UDEffectFile.h"

/// Effects that are there: their paths and lengths.
@interface UDFakeEffectFiles : NSObject <UDEffectFiles>
@property (nonatomic, copy) NSDictionary<NSString *, NSNumber *> *lengths;
@end

@implementation UDFakeEffectFiles
- (long)lengthOfEffectFileAtPath:(NSString *)path {
    NSNumber *length = self.lengths[path];
    return length ? length.longValue : -1;
}
@end

@interface UDEffectFileTests : XCTestCase
@end

@implementation UDEffectFileTests

- (UDEffectFile *)read:(NSString *)text {
    return [UDEffectFile fileOfText:[text dataUsingEncoding:NSISOLatin1StringEncoding] files:nil];
}

- (NSArray<NSString *> *)messagesOf:(UDEffectFile *)file {
    return [file.problems valueForKey:@"message"];
}

- (void)testGroupsAndPairsAreReadAsTheGamesReadThem {
    NSString *text =
        @"repeatDelay 300\n"
        @"// a lantern's glow\n"
        @"Particle\n"
        @"{\n"
        @"\tname\tglow /* the core */\n"
        @"\tlife\t\t200 400\n"
        @"\tshaders\n"
        @"\t[\n"
        @"\t\tgfx/misc/lantern_a\n"
        @"\t\t\"gfx/misc/lantern b\"\n"
        @"\t]\n"
        @"\tcount\n"
        @"\t\t3\n"                                  // a value on the line after its name
        @"\talpha\n"
        @"\t{\n"
        @"\t\tstart 1\n"
        @"\t\tend 0\n"
        @"\t\tflags linear\n"
        @"\t}\n"
        @"}\n";
    BOOL complete = NO;
    UDGPGroup *top = [UDGPGroup topLevelOfText:[text dataUsingEncoding:NSISOLatin1StringEncoding] complete:&complete];
    XCTAssertTrue(complete);
    XCTAssertEqual(top.pairs.count, 1u);
    XCTAssertEqualObjects(top.pairs[0].topValue, @"300");
    XCTAssertEqual(top.subGroups.count, 1u);
    UDGPGroup *particle = top.subGroups[0];
    XCTAssertEqualObjects(particle.name.text, @"Particle");
    XCTAssertEqualObjects([particle.pairs valueForKeyPath:@"name.text"], (@[ @"name", @"life", @"shaders", @"count" ]));
    XCTAssertEqualObjects([particle pairNamed:@"NAME"].topValue, @"glow ", @"to the comment, the blank before it with it");
    XCTAssertEqualObjects([particle pairNamed:@"life"].topValue, @"200 400", @"the rest of the line");
    UDGPValue *shaders = [particle pairNamed:@"shaders"];
    XCTAssertTrue(shaders.isList);
    XCTAssertEqualObjects([shaders.values valueForKey:@"text"], (@[ @"gfx/misc/lantern_a", @"gfx/misc/lantern b" ]));
    XCTAssertEqualObjects([particle pairNamed:@"count"].topValue, @"3");
    // places: a value's bytes, a quoted one's with its quotes
    NSUInteger life = [text rangeOfString:@"200 400"].location;
    XCTAssertEqual([particle pairNamed:@"life"].values[0].range.location, life);
    XCTAssertEqual([particle pairNamed:@"life"].values[0].range.length, 7u);
    XCTAssertEqual(shaders.values[1].range.length, @"\"gfx/misc/lantern b\"".length);
    XCTAssertEqual(particle.subGroups[0].pairs.count, 3u);
    XCTAssertEqual(NSMaxRange(particle.range), [text rangeOfString:@"}" options:NSBackwardsSearch].location + 1);
}

- (void)testABraceWithABlankAfterItIsAValueAsTheGameReadsIt {
    // only what is below a blank is taken off a value's end: "{ " is no brace
    UDEffectFile *file = [self read:@"Particle { // the glow\n\tlife 100\n}\n"];
    XCTAssertEqual(file.topLevel.subGroups.count, 0u);
    XCTAssertEqualObjects(file.topLevel.pairs[0].topValue, @"{ ");
    XCTAssertEqual(file.singlePlayer.primitives.count, 0u, @"no primitive: the game makes none");
}

- (void)testAnUnclosedGroupKeepsWhatCameBefore {
    UDEffectFile *file = [self read:@"Particle\n{\n\tlife 100\n}\nLine\n{\n\tlife 20\n"];
    XCTAssertFalse(file.isComplete);
    XCTAssertEqual(file.singlePlayer.primitives.count, 2u, @"the line, too, as far as it goes");
    XCTAssertEqual(file.singlePlayer.primitives[1].life.min, 20.0f);
    XCTAssertTrue([[self messagesOf:file].lastObject hasPrefix:@"This is never closed"], @"%@", file.problems);
}

- (void)testAPrimitivesValuesAndTheirDefaults {
    UDEffectFile *file = [self read:
        @"Tail\n{\n"
        @"\tcount 2 5\n"
        @"\tvelocity 10 0 50 20 0 80\n"
        @"\torigin 0 0 8\n"
        @"\tflags useAlpha depthHack\n"
        @"\tspawnFlags orgOnSphere axisFromSphere\n"
        @"\trgb\n\t{\n\t\tstart 1 0.5 0 1 1 0\n\t\tend 0.2 0.2 0.2\n\t\tflags nonlinear\n\t\tparm 0.5\n\t}\n"
        @"\tlength\n\t{\n\t\tstart 30\n\t\tflags wave\n\t}\n"
        @"\tmodels chunks/rock\n"
        @"}\n"];
    XCTAssertEqualObjects([self messagesOf:file], @[]);
    UDPrimitiveTemplate *tail = file.multiplayer.primitives[0];
    XCTAssertEqual(tail.type, UDEffectPrimitiveTail);
    XCTAssertEqual(tail.spawnCount.min, 2.0f);
    XCTAssertEqual(tail.spawnCount.max, 5.0f);
    XCTAssertEqual(tail.velZ.min, 50.0f);
    XCTAssertEqual(tail.velZ.max, 80.0f);
    XCTAssertEqual(tail.origin1Z.min, 8.0f);
    XCTAssertEqual(tail.origin1Z.max, 8.0f, @"three numbers are min and max");
    XCTAssertEqual(tail.life.min, 50.0f, @"the default");
    XCTAssertEqual(tail.greenStart.max, 1.0f);
    XCTAssertEqual(tail.greenStart.min, 0.5f);
    XCTAssertEqual(tail.blueEnd.min, 0.2f);
    XCTAssertEqual(tail.rgbParm.min, 0.5f);
    XCTAssertEqual(tail.lengthStart.min, 30.0f);
    uint32_t expected = UDFxUseAlpha | UDFxDepthHack | (UDFxNonLinear << UDFxRGBShift) | (UDFxWave << UDFxLengthShift) | UDFxAttachedModel;
    XCTAssertEqual(tail.flags, expected);
    XCTAssertEqual(tail.spawnFlags, (uint32_t)(UDFxOrgOnSphere | UDFxAxisFromSphere));
    XCTAssertEqualObjects(tail.models, @[ @"chunks/rock" ]);
}

- (void)testTheTwoGamesDiffer {
    UDEffectFile *file = [self read:
        @"Particle\n{\n"
        @"\twind 0.5\n"
        @"\tbounce 0.3\n"
        @"\tcullrange 400\n"
        @"\tmaterialImpact shellsound\n"
        @"\tspawnFlags lessAttenuation\n"
        @"}\n"];
    UDPrimitiveTemplate *single = file.singlePlayer.primitives[0], *multi = file.multiplayer.primitives[0];
    XCTAssertEqual(multi.windModifier.min, 0.5f);
    XCTAssertEqual(single.windModifier.min, 0.0f);
    XCTAssertTrue(multi.flags & UDFxApplyPhysics, @"multiplayer's bounce turns physics on");
    XCTAssertFalse(single.flags & UDFxApplyPhysics);
    XCTAssertEqual(single.cullRange, 400 * 400, @"squared");
    XCTAssertEqual(multi.cullRange, 0);
    XCTAssertEqual(multi.materialImpact, 1);
    XCTAssertEqual(single.spawnFlags, (uint32_t)UDFxSndLessAttenuation);

    NSArray *messages = [self messagesOf:file];
    XCTAssertTrue([messages containsObject:@"Single player: unknown primitive key 'wind'"], @"%@", messages);
    XCTAssertTrue([messages containsObject:@"Single player: unknown primitive key 'materialImpact'"]);
    XCTAssertTrue([messages containsObject:@"Multiplayer: spawnFlags: only single player knows 'lessAttenuation'"], @"%@", messages);
    XCTAssertEqual(messages.count, 3u);
}

- (void)testWhatTheGamePrintsIsAProblemWhereItIs {
    NSString *text =
        @"Particle\n{\n"
        @"\tlifetime 20\n"
        @"\tlife many\n"
        @"\tvelocity 1 2\n"
        @"\tshaders\n\t[\n\t]\n"
        @"\tglow\n\t{\n\t}\n"
        @"\tsize\n\t{\n\t\tbegin 2\n\t\tflags linear bouncy\n\t}\n"
        @"}\n"
        @"Smoke\n{\n}\n";                           // no primitive the game knows: skipped, silently
    UDEffectFile *file = [self read:text];
    NSArray *messages = [self messagesOf:file];
    XCTAssertEqualObjects(messages, (@[
        @"unknown primitive key 'lifetime'",
        @"life: 'many' is not a number, so the game keeps what it had",
        @"velocity: '1 2' must be three numbers or six, so the game keeps what it had",
        @"shaders lists nothing",
        @"unknown value group 'glow' in a primitive",
        @"unknown key 'begin' in a size group",
        @"Single player: flags: an unknown flag makes the game drop all of this group's flags",
        @"flags: 'bouncy' is not one of its flags",
    ]));
    // where: the key's name, a value's word
    XCTAssertEqual(file.problems[0].location, [text rangeOfString:@"lifetime"].location);
    XCTAssertEqual(file.problems[1].location, [text rangeOfString:@"many"].location);
    XCTAssertEqual(file.problems[7].location, [text rangeOfString:@"bouncy"].location);
    XCTAssertEqual(file.singlePlayer.primitives.count, 1u);
    XCTAssertEqual(file.singlePlayer.primitives[0].sizeStart.min, 1.0f, @"the flags of a group with an unknown one are not taken");
    XCTAssertEqual(file.singlePlayer.primitives[0].flags, 0u);
}

- (void)testTheEffectsItNamesMustBeThere {
    UDFakeEffectFiles *files = [[UDFakeEffectFiles alloc] init];
    files.lengths = @{ @"effects/env/spark.efx": @120, @"effects/env/empty.efx": @0 };
    NSString *text =
        @"Emitter\n{\n"
        @"\temitfx env/spark\n"
        @"\timpactfx\n\t[\n\t\tenv/spark\n\t\tenv/none\n\t\tenv/spark\n\t]\n"
        @"\tdeathfx env/empty\n"
        @"}\n";
    UDEffectFile *file = [UDEffectFile fileOfText:[text dataUsingEncoding:NSISOLatin1StringEncoding] files:files];
    UDPrimitiveTemplate *emitter = file.multiplayer.primitives[0];
    XCTAssertEqualObjects(emitter.emitterFx, @[ @"env/spark" ]);
    XCTAssertEqualObjects(emitter.impactFx, @[ @"env/spark" ], @"up to the one not found");
    XCTAssertTrue(emitter.flags & UDFxEmitFx);
    XCTAssertFalse(emitter.flags & UDFxImpactRunsFx, @"the list failed");
    XCTAssertEqualObjects([self messagesOf:file], (@[
        @"there is no effect file effects/env/none.efx",
        @"impactfx stops at this missing effect: the effects after it are not read and its flags are not set",
        @"the effect file effects/env/empty.efx is empty",
        @"deathfx stops at this missing effect: the effects after it are not read and its flags are not set",
    ]));
}

- (void)testValuesTheGameKeepsOrDrops {
    UDFakeEffectFiles *files = [[UDFakeEffectFiles alloc] init];
    files.lengths = @{ @"effects/env/huge.efx": @70000 };
    NSString *text =
        @"Particle\n{\n"
        @"\tmin 1 2 3 4 5 6\n"
        @"\tlife\n\t[\n\t]\n"
        @"\tdelay \"\"\n"
        @"\tflags useAlpha depthHack useAlpha depthHack useAlpha depthHack useAlpha depthHack\n"
        @"\talpha\n\t{\n\t\tflags linear wave bogus nonlinear\n\t}\n"
        @"\tsize\n\t{\n\t\tflags linear bogus\n\t}\n"
        @"\timpactfx env/huge\n"
        @"}\n";
    UDEffectFile *file = [UDEffectFile fileOfText:[text dataUsingEncoding:NSISOLatin1StringEncoding] files:files];
    XCTAssertEqualObjects([self messagesOf:file], (@[
        @"life has no value, so the game keeps what it had",
        @"delay has an empty value: the game reads whatever its memory held (taken here as 0)",
        @"flags: only its first 7 flags are read",
        @"flags: an unknown flag makes the game drop all of this group's flags",
        @"flags: 'bogus' is not one of its flags",
        @"Single player: flags: an unknown flag makes the game drop all of this group's flags",
        @"flags: 'bogus' is not one of its flags",
        @"Multiplayer: multiplayer cannot load effects/env/huge.efx: an effect file must be under 65535 bytes",
        @"Multiplayer: impactfx stops at this missing effect: the effects after it are not read and its flags are not set",
    ]));
    XCTAssertEqual(file.problems[2].location, [text rangeOfString:@"depthHack\n"].location, @"at the first flag not read");
    UDPrimitiveTemplate *single = file.singlePlayer.primitives[0], *multi = file.multiplayer.primitives[0];
    XCTAssertEqual(single.minX, 4.0f, @"a corner of six numbers is the last three");
    XCTAssertEqual(single.minZ, 6.0f);
    XCTAssertTrue((single.flags & (UDFxUseBBox | UDFxApplyPhysics)) == (UDFxUseBBox | UDFxApplyPhysics));
    XCTAssertEqual(single.life.min, 50.0f, @"kept");
    XCTAssertEqual(single.spawnDelay.max, 0.0f);
    XCTAssertTrue(single.flags & UDFxUseAlpha);
    XCTAssertEqual(single.flags & (UDFxGenericMask << UDFxAlphaShift), 0u, @"four words, one unknown: none taken");
    XCTAssertEqual(multi.flags & (UDFxGenericMask << UDFxAlphaShift), 0u);
    XCTAssertEqual(single.flags & (UDFxGenericMask << UDFxSizeShift), 0u);
    XCTAssertEqual(multi.flags & (UDFxGenericMask << UDFxSizeShift), (uint32_t)(UDFxLinear << UDFxSizeShift),
                   @"multiplayer takes the known of fewer than four");
    XCTAssertTrue(single.flags & UDFxImpactRunsFx, @"single player reads a file that size");
    XCTAssertFalse(multi.flags & UDFxImpactRunsFx);
    XCTAssertEqualObjects(multi.impactFx, @[]);
}

- (void)testWhereEachGameLooksForAnEffect {
    UDEffectDialect *single = [UDEffectDialect singlePlayer], *multi = [UDEffectDialect multiplayer];
    XCTAssertEqualObjects([single pathOfEffectNamed:@"env/fire"], @"effects/env/fire.efx");
    XCTAssertEqualObjects([multi pathOfEffectNamed:@"env/fire"], @"effects/env/fire.efx");
    XCTAssertEqualObjects([single pathOfEffectNamed:@"env/fire.efx"], @"effects/env/fire.efx");
    XCTAssertEqualObjects([multi pathOfEffectNamed:@"effects/env/fire"], @"effects/env/fire.efx");
    XCTAssertEqualObjects([single pathOfEffectNamed:@"effects/env/fire"], @"effects/effects/env/fire.efx", @"single player always adds effects/");
}

- (void)testOnlyTheFirstPairIsARepeatDelayAndAnEffectHoldsTwentyFour {
    XCTAssertEqual([self read:@"repeatDelay 250\nParticle\n{\n}\n"].singlePlayer.repeatDelay, 250);
    XCTAssertEqual([self read:@"name x\nrepeatDelay 250\n"].multiplayer.repeatDelay, 0);
    NSMutableString *many = [NSMutableString string];
    for (int i = 0; i < 25; i++) [many appendString:@"Light\n{\n}\n"];
    UDEffectFile *file = [self read:many];
    XCTAssertEqual(file.multiplayer.primitives.count, 24u);
    XCTAssertEqualObjects([self messagesOf:file], @[ @"only the first 24 primitives are made; this one is left out" ]);
}

- (void)testWhatIsAtAPlace {
    NSString *text = @"Particle\n{\n\tlife 20\n\tsize\n\t{\n\t\tstart 4\n\t}\n}\n";
    UDEffectFile *file = [self read:text];
    XCTAssertEqualObjects([file groupAt:[text rangeOfString:@"start"].location].name.text, @"size");
    XCTAssertEqualObjects([file pairAt:[text rangeOfString:@"start"].location + 2].name.text, @"start");
    XCTAssertEqualObjects([file pairAt:[text rangeOfString:@"20"].location].name.text, @"life");
    XCTAssertEqualObjects([file groupAt:0].name.text, @"Particle", @"its name is in it");
    XCTAssertNil([file groupAt:text.length].name, @"after it: the top level");
}

#pragma mark - Places, as a text being written is read

/// The place at the "|" of @a marked (the "|" taken out).
- (UDGPPlace *)placeOf:(NSString *)marked {
    NSUInteger at = [marked rangeOfString:@"|"].location;
    return [UDGPPlace placeAt:at inText:[marked stringByReplacingOccurrencesOfString:@"|" withString:@""]];
}

- (void)testAPlaceIsReadAsTheGamesReadTheTextToIt {
    UDGPPlace *place = [self placeOf:@"repeatDelay 300\nPart|"];
    XCTAssertEqual(place.kind, UDGPPlaceName);
    XCTAssertEqualObjects(place.groups, (@[]));
    XCTAssertEqualObjects(place.text, @"Part");
    XCTAssertEqual(place.range.location, 16u);

    place = [self placeOf:@"Particle\n{\n\tli|\n}\n"];
    XCTAssertEqual(place.kind, UDGPPlaceName, @"a name being written, not the value the game would take for it");
    XCTAssertEqualObjects(place.groups, (@[ @"Particle" ]));
    XCTAssertEqualObjects(place.text, @"li");

    place = [self placeOf:@"Particle\n{\n\tflags usePhysics |\n}\n"];
    XCTAssertEqual(place.kind, UDGPPlaceValue);
    XCTAssertEqualObjects(place.pairName, @"flags");
    XCTAssertEqualObjects(place.text, @"usePhysics ", @"the line, blanks and all");

    place = [self placeOf:@"Particle\n{\n\trgb\n\t{\n\t\tflags |"];
    XCTAssertEqual(place.kind, UDGPPlaceValue);
    XCTAssertEqualObjects(place.groups, (@[ @"Particle", @"rgb" ]));
    XCTAssertEqualObjects(place.text, @"", @"between tokens");

    place = [self placeOf:@"FxRunner\n{\n\tplayfx\n\t[\n\t\tenv/fi|re\n\t]\n}\n"];
    XCTAssertEqual(place.kind, UDGPPlaceListValue);
    XCTAssertEqualObjects(place.pairName, @"playfx");
    XCTAssertEqualObjects(place.text, @"env/fire", @"the whole of the token it is in");

    place = [self placeOf:@"Line\n{\n\tsize 2\n}\n|Sound"];
    XCTAssertEqual(place.kind, UDGPPlaceName, @"out of the group: its brace closed it");
    XCTAssertEqualObjects(place.groups, (@[]));
    XCTAssertEqualObjects(place.text, @"Sound", @"a token starting at the place is its own");

    place = [self placeOf:@"Line\n{\n\trgb { |\n"];
    XCTAssertEqual(place.kind, UDGPPlaceValue, @"\"{ \" is a value, not a group");
    XCTAssertEqualObjects(place.groups, (@[ @"Line" ]));

    XCTAssertEqual([self placeOf:@"Line\n{\n\t// the co|re\n"].kind, UDGPPlaceComment);
    XCTAssertEqual([self placeOf:@"Line\n{\n\tsize 2 /* a| */\n"].kind, UDGPPlaceComment);
    XCTAssertEqual([self placeOf:@"Line\n{\n\tsize 2 /* a */ |\n"].kind, UDGPPlaceName,
                   @"what follows a value's comment is the next name");
}

- (void)testWhatMayBeWrittenAtAPlace {
    UDEffectDialect *mp = [UDEffectDialect multiplayer], *sp = [UDEffectDialect singlePlayer];
    NSArray *top = [[mp wordsAt:[self placeOf:@"|"]] valueForKey:@"name"];
    XCTAssertTrue([top containsObject:@"repeatDelay"]);
    XCTAssertTrue([top containsObject:@"Particle"] || [top containsObject:@"particle"]);
    NSArray *keys = [[mp wordsAt:[self placeOf:@"Particle\n{\n\t|"]] valueForKey:@"name"];
    XCTAssertTrue([keys containsObject:@"life"]);
    XCTAssertTrue([keys containsObject:@"rgb"], @"its groups too");
    XCTAssertTrue([keys containsObject:@"wind"]);
    XCTAssertFalse([[[sp wordsAt:[self placeOf:@"Particle\n{\n\t|"]] valueForKey:@"name"] containsObject:@"wind"],
                   @"multiplayer's alone");
    NSArray *groupKeys = [[mp wordsAt:[self placeOf:@"Particle\n{\n\tsize\n\t{\n\t\t|"]] valueForKey:@"name"];
    XCTAssertTrue([groupKeys containsObject:@"start"]);
    XCTAssertFalse([groupKeys containsObject:@"life"]);
    XCTAssertTrue([[[mp wordsAt:[self placeOf:@"Particle\n{\n\tflags usePhysics |"]] valueForKey:@"name"] containsObject:@"impactFx"]);
    XCTAssertTrue([[[mp wordsAt:[self placeOf:@"Particle\n{\n\tFLAG |"]] valueForKey:@"name"] containsObject:@"depthHack"],
                  @"its other name, case aside");
    XCTAssertTrue([[[mp wordsAt:[self placeOf:@"Particle\n{\n\talpha\n\t{\n\t\tflags |"]] valueForKey:@"name"] containsObject:@"wave"]);
    XCTAssertTrue([[[mp wordsAt:[self placeOf:@"Particle\n{\n\tspawnFlags |"]] valueForKey:@"name"] containsObject:@"orgOnSphere"]);
    XCTAssertEqual([mp wordsAt:[self placeOf:@"Particle\n{\n\tlife |"]].count, 0u);
    XCTAssertEqual([mp wordsAt:[self placeOf:@"Particle\n{\n\t// |"]].count, 0u);

    XCTAssertTrue([mp namesEffectsAt:[self placeOf:@"FxRunner\n{\n\tplayfx env/|"]]);
    XCTAssertTrue([mp namesEffectsAt:[self placeOf:@"Particle\n{\n\timpactfx\n\t[\n\t\t|"]]);
    XCTAssertFalse([mp namesEffectsAt:[self placeOf:@"Particle\n{\n\tshaders\n\t[\n\t\t|"]]);
    XCTAssertFalse([mp namesEffectsAt:[self placeOf:@"playfx |"]], @"at the top level, nothing's");
}

- (void)testWhatEitherGameKnowsAtAPlaceOnce {
    NSArray<UDEffectKnownWord *> *known = [UDEffectDialect knownWordsAt:[self placeOf:@"Particle\n{\n\t|"]];
    NSMutableSet<NSString *> *names = [NSMutableSet set];
    UDEffectKnownWord *life = nil, *wind = nil;
    for (UDEffectKnownWord *word in known) {
        XCTAssertFalse([names containsObject:word.word.name.lowercaseString], @"%@ twice", word.word.name);
        [names addObject:word.word.name.lowercaseString];
        if ([word.word.name isEqualToString:@"life"]) life = word;
        if ([word.word.name isEqualToString:@"wind"]) wind = word;
    }
    XCTAssertEqual(life.dialects.count, 2u, @"both games'");
    XCTAssertFalse([life.documentation hasSuffix:@" only."]);
    XCTAssertEqualObjects(wind.dialects, @[[UDEffectDialect multiplayer]]);
    XCTAssertTrue([wind.documentation hasSuffix:@"\n\nMultiplayer only."], @"%@", wind.documentation);
}

- (void)testTheFlagsAKeysValueTakes {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    XCTAssertEqualObjects([mp flagWordsOfKey:@"flags" inValueGroup:nil], mp.flags);
    XCTAssertEqualObjects([mp flagWordsOfKey:@"SPAWNFLAGS" inValueGroup:nil], mp.spawnFlags);
    XCTAssertEqualObjects([mp flagWordsOfKey:@"materialImpact" inValueGroup:nil], mp.materialImpacts);
    XCTAssertEqualObjects([mp flagWordsOfKey:@"flags" inValueGroup:@"alpha"], mp.groupFlags, @"a value group's");
}

#pragma mark - Edits

/// A group's pairs and groups, as text: names, values and their places.
static NSString *UDTreeOf(UDGPGroup *group) {
    NSMutableString *out = [NSMutableString stringWithFormat:@"%@%@{", group.name.text ?: @"", NSStringFromRange(group.range)];
    for (UDGPValue *pair in group.pairs) {
        [out appendFormat:@"%@%@=", pair.name.text, NSStringFromRange(pair.name.range)];
        for (UDConfigToken *value in pair.values) [out appendFormat:@"%@%@,", value.text, NSStringFromRange(value.range)];
        [out appendString:@";"];
    }
    for (UDGPGroup *sub in group.subGroups) [out appendString:UDTreeOf(sub)];
    [out appendString:@"}"];
    return out;
}

/// What a template makes of a file.
static NSString *UDTemplateOf(UDEffectTemplate *effect) {
    NSMutableString *out = [NSMutableString stringWithFormat:@"repeat %d;", effect.repeatDelay];
    for (UDPrimitiveTemplate *p in effect.primitives) {
        [out appendFormat:@"%ld life %g-%g flags %x count %g shaders %@ rgb %g %g %g size %g;", (long)p.type, p.life.min, p.life.max,
            p.flags, p.spawnCount.max, [p.shaders componentsJoinedByString:@","], p.redStart.min, p.greenStart.min, p.blueStart.min,
            p.sizeStart.min];
    }
    return out;
}

static NSArray *UDProblemsOf(UDEffectFile *file) {
    NSMutableArray *out = [NSMutableArray array];
    for (UDConfigProblem *problem in file.problems) [out addObject:[NSString stringWithFormat:@"%lu %@", (unsigned long)problem.location, problem.message]];
    return out;
}

/// The file edited is the file of its text read again.
- (void)assertReadAgain:(UDEffectFile *)file {
    UDEffectFile *again = [UDEffectFile fileOfText:file.text files:nil];
    XCTAssertEqualObjects(UDTreeOf(file.topLevel), UDTreeOf(again.topLevel));
    XCTAssertEqualObjects(UDTemplateOf(file.singlePlayer), UDTemplateOf(again.singlePlayer));
    XCTAssertEqualObjects(UDTemplateOf(file.multiplayer), UDTemplateOf(again.multiplayer));
    XCTAssertEqualObjects(UDProblemsOf(file), UDProblemsOf(again));
}

static NSString *UDTextOf(UDEffectFile *file) {
    return [[NSString alloc] initWithData:file.text encoding:NSISOLatin1StringEncoding];
}

static NSString *const UDLanternText =
    @"repeatDelay 300\n"
    @"Particle\n"
    @"{\n"
    @"\tlife\t\t200 400\n"
    @"\tshaders\n"
    @"\t[\n"
    @"\t\tgfx/misc/lantern\n"
    @"\t]\n"
    @"}\n"
    @"\n"
    @"Light\n"
    @"{\n"
    @"\tlifetime 9\n"      // a problem after the first primitive: it moves with the edits before it
    @"\tsize\n"
    @"\t{\n"
    @"\t\tstart 90\n"
    @"\t}\n"
    @"}\n";

- (void)testWhatAGroupTakesAndWhatAKeyIsWrittenWith {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    UDEffectFile *file = [self read:@"Particle\n{\n\trgb\n\t{\n\t}\n}\n"];
    UDGPGroup *primitive = file.topLevel.subGroups[0], *rgb = primitive.subGroups[0];
    NSArray *top = [[mp wordsOfGroup:file.topLevel] valueForKey:@"name"];
    XCTAssertEqualObjects(top, @[@"repeatDelay"], @"the top level's pair; the types are groups");
    NSArray *keys = [[mp wordsOfGroup:primitive] valueForKey:@"name"];
    XCTAssertTrue([keys containsObject:@"life"]);
    XCTAssertTrue([keys containsObject:@"rgb"], @"its value groups too");
    NSArray *groupKeys = [[mp wordsOfGroup:rgb] valueForKey:@"name"];
    XCTAssertTrue([groupKeys containsObject:@"start"]);
    XCTAssertFalse([groupKeys containsObject:@"life"]);

    UDEffectWord *origin = [UDEffectDialect word:@"origin" in:mp.primitiveKeys];
    XCTAssertEqualObjects([origin placeholderValueInGroup:@"particle"], @"0 0 0", @"what may be left out, left out");
    XCTAssertEqualObjects([[UDEffectDialect word:@"life" in:mp.primitiveKeys] placeholderValueInGroup:@"particle"], @"0");
    XCTAssertEqualObjects([[UDEffectDialect word:@"flags" in:mp.primitiveKeys] placeholderValueInGroup:@"particle"], @"",
                          @"flags are added one by one");
    UDEffectWord *start = [UDEffectDialect word:@"start" in:mp.groupKeys];
    XCTAssertEqualObjects([start placeholderValueInGroup:@"rgb"], @"1 1 1", @"a colour starts white");
    XCTAssertEqualObjects([start placeholderValueInGroup:@"alpha"], @"1");
    XCTAssertEqualObjects([start placeholderValueInGroup:@"size"], @"0");
    XCTAssertEqualObjects([[UDEffectDialect word:@"repeatDelay" in:mp.topLevelKeys] placeholderValueInGroup:nil], @"0");
}

- (void)testWhatEachTypeIsMadeWith {
    UDEffectDialect *mp = [UDEffectDialect multiplayer], *sp = [UDEffectDialect singlePlayer];
    // every type: its count, its delay, where it is made, its flags
    for (UDEffectWord *type in mp.primitiveTypes) {
        for (NSString *key in @[ @"count", @"delay", @"origin", @"flags", @"spawnFlags" ]) {
            XCTAssertTrue([mp type:(UDEffectPrimitiveType)type.value reads:key], @"%@ %@", type.name, key);
        }
    }
    // FX_AddParticle's arguments
    for (NSString *key in @[ @"life", @"velocity", @"acceleration", @"gravity", @"rotation", @"rotationDelta", @"min", @"bounce",
                             @"deathfx", @"impactfx", @"shaders", @"rgb", @"alpha", @"size", @"wind" ]) {
        XCTAssertTrue([mp type:UDEffectPrimitiveParticle reads:key], @"a particle's %@", key);
    }
    for (NSString *key in @[ @"origin2", @"size2", @"length", @"sounds", @"models", @"emitfx", @"playfx", @"angle" ]) {
        XCTAssertFalse([mp type:UDEffectPrimitiveParticle reads:key], @"not a particle's %@", key);
    }
    XCTAssertTrue([mp type:UDEffectPrimitiveLine reads:@"origin2"]);
    XCTAssertTrue([mp type:UDEffectPrimitiveCylinder reads:@"size2"]);
    XCTAssertTrue([mp type:UDEffectPrimitiveTail reads:@"length"]);
    XCTAssertTrue([mp type:UDEffectPrimitiveEmitter reads:@"models"]);
    XCTAssertTrue([mp type:UDEffectPrimitiveEmitter reads:@"emitfx"]);
    XCTAssertFalse([mp type:UDEffectPrimitiveEmitter reads:@"shaders"], @"an emitter's media are its models");
    XCTAssertEqualObjects([mp keysReadByType:UDEffectPrimitiveSound],
                          (@[ @"name", @"count", @"delay", @"origin", @"radius", @"height", @"flags", @"spawnFlags", @"sounds" ]));
    XCTAssertTrue([mp type:UDEffectPrimitiveFxRunner reads:@"playfx"]);
    XCTAssertFalse([mp type:UDEffectPrimitiveFxRunner reads:@"rgb"]);
    XCTAssertTrue([mp type:UDEffectPrimitiveCameraShake reads:@"intensity"]);
    XCTAssertFalse([mp type:UDEffectPrimitiveDecal reads:@"life"], @"a decal stays as long as marks do");
    XCTAssertFalse([mp type:UDEffectPrimitiveLight reads:@"alpha"]);
    XCTAssertFalse([mp type:UDEffectPrimitiveLight reads:@"shaders"], @"FX_AddLight is given no media");
    // where the games differ
    XCTAssertTrue([sp type:UDEffectPrimitiveParticle reads:@"cullrange"]);
    XCTAssertFalse([mp type:UDEffectPrimitiveParticle reads:@"cullrange"]);
    XCTAssertFalse([sp type:UDEffectPrimitiveParticle reads:@"wind"]);
    XCTAssertTrue([mp type:UDEffectPrimitiveScreenFlash reads:@"size"]);
    XCTAssertFalse([sp type:UDEffectPrimitiveScreenFlash reads:@"alpha"], @"single player's FX_AddFlash is given no size, no alpha");
    XCTAssertTrue([sp type:UDEffectPrimitiveLine reads:@"impactfx"]);
}

- (void)testAPairIsFoundUnderAnyOfItsNames {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    UDEffectFile *file = [self read:@"Particle\n{\n\tvel 1 2 3\n\tflag useAlpha\n\twidth\n\t{\n\t\tstart 2\n\t}\n}\n"];
    UDGPGroup *primitive = file.topLevel.subGroups[0];
    XCTAssertEqual([mp typeOfGroup:primitive], UDEffectPrimitiveParticle, @"the type's name, case aside");
    XCTAssertEqualObjects([mp pairOfKey:@"velocity" inGroup:primitive].name.text, @"vel");
    XCTAssertEqualObjects([mp pairOfKey:@"flags" inGroup:primitive].topValue, @"useAlpha");
    XCTAssertNil([mp pairOfKey:@"acceleration" inGroup:primitive]);
    UDGPGroup *size = [mp valueGroupNamed:@"size" inPrimitive:primitive];
    XCTAssertEqualObjects(size.name.text, @"width");
    XCTAssertEqualObjects([mp pairOfKey:@"start" inGroup:size].topValue, @"2");
    XCTAssertNil([mp valueGroupNamed:@"length" inPrimitive:primitive]);
}

- (void)testAKeysNumbersAreReadAndWritten {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    UDEffectWord *life = [UDEffectDialect word:@"life" in:mp.primitiveKeys];
    XCTAssertEqual([life numberCountInGroup:nil], 2u);
    XCTAssertEqual([life requiredNumberCountInGroup:nil], 1u);
    XCTAssertEqualObjects([life numbersOfValue:@"500" inGroup:nil], (@[ @"500", @"" ]));
    XCTAssertEqualObjects(([life valueOfNumbers:@[ @"500", @"" ] inGroup:nil]), @"500");
    XCTAssertEqualObjects(([life valueOfNumbers:@[ @"", @"900" ] inGroup:nil]), @"0 900", @"a min not given is 0");
    XCTAssertNil(([life valueOfNumbers:@[ @"", @"" ] inGroup:nil]), @"none given: none written");
    UDEffectWord *origin = [UDEffectDialect word:@"origin" in:mp.primitiveKeys];
    XCTAssertEqual([origin numberCountInGroup:nil], 6u);
    XCTAssertEqual([origin requiredNumberCountInGroup:nil], 3u);
    XCTAssertEqualObjects(([origin valueOfNumbers:@[ @"1", @"", @"3", @"", @"5", @"" ] inGroup:nil]), @"1 0 3 1 5 3",
                          @"the greatest's not given: the least's");
    XCTAssertEqual([[UDEffectDialect word:@"min" in:mp.primitiveKeys] numberCountInGroup:nil], 3u);
    XCTAssertEqual([[UDEffectDialect word:@"angle" in:mp.primitiveKeys] numberCountInGroup:nil], 6u);
    XCTAssertEqual([[UDEffectDialect word:@"cullrange" in:mp.primitiveKeys] numberCountInGroup:nil], 1u);
    XCTAssertEqual([[UDEffectDialect word:@"repeatDelay" in:mp.topLevelKeys] numberCountInGroup:nil], 1u);
    for (NSString *key in @[ @"name", @"flags", @"shaders", @"playfx", @"materialImpact" ]) {
        XCTAssertEqual([[UDEffectDialect word:key in:mp.primitiveKeys] numberCountInGroup:nil], 0u, @"%@ is no numbers", key);
    }
    UDEffectWord *start = [UDEffectDialect word:@"start" in:mp.groupKeys];
    XCTAssertEqual([start numberCountInGroup:@"rgb"], 6u, @"a colour, or two to pick between");
    XCTAssertEqual([start requiredNumberCountInGroup:@"rgb"], 3u);
    XCTAssertEqual([start numberCountInGroup:@"alpha"], 2u);
    XCTAssertEqualObjects([start numbersOfValue:@"1 0.5 0.2" inGroup:@"rgb"], (@[ @"1", @"0.5", @"0.2", @"", @"", @"" ]));
}

- (void)testAKeysNumberColourAndFlagsAreWrittenAsTheGameReadsThem {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    UDEffectWord *life = [UDEffectDialect word:@"life" in:mp.primitiveKeys];
    NSString *written = nil, *problem = nil;
    XCTAssertTrue([life valueOf:@"500" withNumber:@"900" atPart:1 inGroup:nil written:&written problem:&problem]);
    XCTAssertEqualObjects(written, @"500 900");
    XCTAssertTrue([life valueOf:@"500" withNumber:@"" atPart:0 inGroup:nil written:&written problem:NULL]);
    XCTAssertNil(written, @"none given: none written");
    XCTAssertFalse([life valueOf:@"500" withNumber:@"soon" atPart:0 inGroup:nil written:&written problem:&problem]);
    XCTAssertEqualObjects(problem, @"“soon” is not a number.");
    XCTAssertEqualObjects([life standInNumberAtPart:1 ofValue:@"500" inGroup:nil], @"500", @"a range's max: its min");
    XCTAssertNil([life standInNumberAtPart:0 ofValue:@"500" inGroup:nil]);

    UDEffectWord *start = [UDEffectDialect word:@"start" in:mp.groupKeys];
    float rgb[3];
    XCTAssertTrue([start color:rgb atPart:1 ofValue:@"1 0.5" inGroup:@"rgb"]);
    XCTAssertEqual(rgb[1], 0.5f);
    XCTAssertEqual(rgb[2], 1.0f, @"not written: white");
    const float red[3] = { 1, 0, 0 };
    XCTAssertEqualObjects([start valueOf:nil withColor:red atPart:0 inGroup:@"rgb"], @"1 0 0 1 1 1");
    XCTAssertEqualObjects([start valueOf:@"1 1 1" withColor:red atPart:0 inGroup:@"rgb"], @"1 0 0 1 1 1");
    XCTAssertEqualObjects([start valueOf:@"1 0 0 1 1 1" withColor:red atPart:1 inGroup:@"rgb"], @"1 0 0", @"one colour: three");
    XCTAssertNil([[UDEffectDialect word:@"life" in:mp.primitiveKeys] valueOf:nil withColor:red atPart:0 inGroup:nil]);

    const float change[3] = { 1, -0.04f, 0 };
    XCTAssertEqualObjects([UDEffectDialect origin:nil movedBy:change], @"1 0 0");
    XCTAssertEqualObjects([UDEffectDialect origin:@"1 2 3 4 5 6" movedBy:change], @"2 2 3 5 5 6");

    XCTAssertEqual([mp namesKindOfKey:@"shader"], UDEffectNamesShaders);
    XCTAssertEqual([mp namesKindOfKey:@"models"], UDEffectNamesModels);
    XCTAssertEqual([mp namesKindOfKey:@"sounds"], UDEffectNamesSounds);
    XCTAssertEqual([mp namesKindOfKey:@"playfx"], UDEffectNamesEffects);

    UDEffectFile *file = [self read:@"Particle\n{\n\tflags useAlpha depthHack\n\tshaders\n\t[\n\t\ta\n\t\tb\n\t]\n\trgb\n\t{\n\t\tstart 1\n\t}\n}\n"];
    UDGPGroup *primitive = file.topLevel.subGroups[0];
    UDGPValue *flags = [primitive pairNamed:@"flags"];
    XCTAssertEqualObjects(flags.words, (@[ @"useAlpha", @"depthHack" ]));
    XCTAssertTrue([flags hasWord:@"USEALPHA"]);
    XCTAssertEqualObjects([UDGPValue valueOfPair:flags withWord:@"usealpha" on:NO], @"depthHack");
    XCTAssertEqualObjects([UDGPValue valueOfPair:flags withWord:@"relative" on:YES], @"useAlpha depthHack relative");
    XCTAssertNil([UDGPValue valueOfPair:nil withWord:@"relative" on:NO]);
    XCTAssertEqualObjects([primitive pairNamed:@"shaders"].names, (@[ @"a", @"b" ]));
    XCTAssertEqual(flags.names.count, 1u, @"a value, not a list");
    UDGPGroup *rgbGroup = [mp valueGroupNamed:@"rgb" inPrimitive:primitive];
    XCTAssertTrue([rgbGroup holdsOnly:[rgbGroup pairNamed:@"start"]]);
    XCTAssertFalse([primitive holdsOnly:flags]);
}

- (void)testAValueIsWrittenOverAndTheRestMovesWithIt {
    UDEffectFile *file = [self read:UDLanternText];
    UDGPGroup *particle = file.topLevel.subGroups[0];
    UDPrimitiveTemplate *light = file.multiplayer.primitives[1];
    UDTextEdit *edit = [file setValue:@"1000" ofKey:@"life" inGroup:particle problem:NULL];
    XCTAssertNotNil(edit);
    XCTAssertEqualObjects(edit.replacement, @"1000");
    XCTAssertEqualObjects(UDTextOf(file), [UDLanternText stringByReplacingOccurrencesOfString:@"200 400" withString:@"1000"]);
    XCTAssertEqual(file.multiplayer.primitives[0].life.max, 1000.0f);
    XCTAssertEqual(file.multiplayer.primitives[1], light, @"the other primitive kept as it was read");
    XCTAssertEqual(file.problems[0].location, [UDTextOf(file) rangeOfString:@"lifetime"].location, @"its problem moved");
    [self assertReadAgain:file];

    // the top level's pair
    [file setValue:@"50" ofKey:@"repeatDelay" inGroup:file.topLevel problem:NULL];
    XCTAssertEqual(file.singlePlayer.repeatDelay, 50);
    [self assertReadAgain:file];

    NSString *problem = nil;
    XCTAssertNil([file setValue:@"{" ofKey:@"life" inGroup:particle problem:&problem], @"a lone brace is no value");
    XCTAssertNotNil(problem);
    XCTAssertNil([file setValue:@"2 // two" ofKey:@"life" inGroup:particle problem:NULL]);
}

- (void)testPairsAndListsAreAddedAndTakenOut {
    UDEffectFile *file = [self read:UDLanternText];
    UDGPGroup *particle = file.topLevel.subGroups[0];
    [file setValue:@"3" ofKey:@"count" inGroup:particle problem:NULL];
    XCTAssertTrue([UDTextOf(file) containsString:@"\t]\n\tcount 3\n}\n"], @"%@", UDTextOf(file));
    XCTAssertEqual(file.singlePlayer.primitives[0].spawnCount.max, 3.0f);
    [self assertReadAgain:file];

    [file setValues:@[ @"gfx/misc/flare", @"gfx/misc/glow" ] ofKey:@"shaders" inGroup:particle problem:NULL];
    XCTAssertTrue([UDTextOf(file) containsString:@"\tshaders\n\t[\n\t\tgfx/misc/flare\n\t\tgfx/misc/glow\n\t]\n"], @"%@", UDTextOf(file));
    [self assertReadAgain:file];
    [file setValue:@"gfx/misc/one" ofKey:@"shaders" inGroup:particle problem:NULL];
    XCTAssertTrue([UDTextOf(file) containsString:@"\tshaders gfx/misc/one\n"], @"a list made a pair");
    [self assertReadAgain:file];

    [file removeKey:@"life" inGroup:particle];
    XCTAssertFalse([UDTextOf(file) containsString:@"\tlife\t"]);
    [self assertReadAgain:file];

    // a value group, made, and its key
    UDGPGroup *light = file.topLevel.subGroups[1];
    [file addGroupNamed:@"rgb" toGroup:light problem:NULL];
    UDGPGroup *rgb = [light.subGroups filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"name.text == 'rgb'"]].firstObject;
    XCTAssertNotNil(rgb);
    [file setValue:@"1 0.5 0" ofKey:@"start" inGroup:rgb problem:NULL];
    XCTAssertTrue([UDTextOf(file) containsString:@"\t}\n\trgb\n\t{\n\t\tstart 1 0.5 0\n\t}\n}\n"], @"%@", UDTextOf(file));
    XCTAssertEqual(file.multiplayer.primitives[1].greenStart.min, 0.5f);
    [self assertReadAgain:file];
}

- (void)testPrimitivesAreAddedDuplicatedAndTakenOutAndPutBack {
    UDEffectFile *file = [self read:UDLanternText];
    [file addGroupNamed:@"Sound" toGroup:file.topLevel problem:NULL];
    XCTAssertTrue([UDTextOf(file) hasSuffix:@"}\nSound\n{\n}\n"], @"%@", UDTextOf(file));
    XCTAssertEqual(file.multiplayer.primitives.count, 3u);
    [self assertReadAgain:file];

    UDGPGroup *particle = file.topLevel.subGroups[0];
    [file duplicateGroup:particle];
    XCTAssertEqual(file.multiplayer.primitives.count, 4u);
    XCTAssertEqual(file.topLevel.subGroups.count, 4u);
    XCTAssertEqualObjects(file.topLevel.subGroups[1].name.text, @"Particle", @"after it");
    [self assertReadAgain:file];

    NSString *before = UDTextOf(file);
    UDGPGroup *light = file.topLevel.subGroups[2];
    UDTextEdit *removal = [file removeGroup:light];
    XCTAssertEqual(file.multiplayer.primitives.count, 3u);
    XCTAssertEqual(file.problems.count, 0u, @"its problem with it");
    [self assertReadAgain:file];
    NSString *removed = [before substringWithRange:removal.range];
    [file insertText:removed at:removal.range.location inGroup:file.topLevel];
    XCTAssertEqualObjects(UDTextOf(file), before, @"put back as it was");
    XCTAssertEqual(file.multiplayer.primitives.count, 4u);
    [self assertReadAgain:file];
}

- (void)testWhereEitherGameLooksAndWhatAFileIsNamed {
    XCTAssertEqualObjects([UDEffectDialect pathsOfEffectNamed:@"env/fire"], @[ @"effects/env/fire.efx" ], @"once where both look");
    XCTAssertEqualObjects([UDEffectDialect pathsOfEffectNamed:@"effects/env/fire"],
                          (@[ @"effects/effects/env/fire.efx", @"effects/env/fire.efx" ]));
    XCTAssertEqualObjects([UDEffectDialect effectNameOfPath:@"effects/env/fire.efx"], @"env/fire");
    XCTAssertEqualObjects([UDEffectDialect effectNameOfPath:@"Effects/env/fire.efx"], @"env/fire");
    XCTAssertTrue([UDEffectDialect isEffectPath:@"effects/env/FIRE.EFX"]);
    XCTAssertFalse([UDEffectDialect isEffectPath:@"effects/env/fire.txt"]);
}

@end
