/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDAnimationConfigTests.m — an animation.cfg as CG_ParseAnimationFile
 * reads it: its parameters, its animations (the legs' frames less the
 * torso's, a negative count reversed, Team Arena's six TORSO_GESTURE's
 * where it stops before them, the ones made after), what it prints; and
 * its edits: a value's token, a parameter's line, Team Arena's lines, each
 * as a fresh read of the text after it has it.
 */

#import <XCTest/XCTest.h>
#import "UDAnimationConfig.h"

@interface UDAnimationConfigTests : XCTestCase
@end

@implementation UDAnimationConfigTests

/// An original model's file: its parameters, then @a count animations (the
/// i-th: first frame i * 10, 5 frames, 0 looping, 15 fps; BOTH_DEAD1's
/// count -5), each named in a comment.
static NSString *UDAnimationText(int count) {
    NSMutableString *text = [NSMutableString stringWithString:
        @"// an original model's animations\n"
        @"sex f\n"
        @"footsteps boot\n"
        @"headoffset 0 1 -2.5\n"
        @"fixedtorso\n"
        @"\n"];
    for (int i = 0; i < count; i++) {
        [text appendFormat:@"%d\t%d\t0\t15\t\t// %@\n", i * 10, i == UDAnim_BOTH_DEAD1 ? -5 : 5, UDAnimationName((UDAnimNumber)i)];
    }
    return text;
}

static NSData *UDData(NSString *text) {
    return [text dataUsingEncoding:NSISOLatin1StringEncoding];
}

/// @a config as a fresh read of @a text has it: each token's text and place.
- (void)assertConfig:(UDAnimationConfig *)config reads:(NSData *)text {
    UDAnimationConfig *fresh = [UDAnimationConfig configOfText:text name:config.name];
    XCTAssertEqual(config.isValid, fresh.isValid);
    XCTAssertEqualObjects([config.parameters valueForKey:@"description"], [fresh.parameters valueForKey:@"description"]);
    for (NSUInteger i = 0; i < config.parameters.count && i < fresh.parameters.count; i++) {
        XCTAssertTrue(NSEqualRanges(config.parameters[i].keyword.range, fresh.parameters[i].keyword.range), @"%@", config.parameters[i]);
        XCTAssertEqualObjects([config.parameters[i].values valueForKey:@"description"], [fresh.parameters[i].values valueForKey:@"description"]);
    }
    XCTAssertEqual(config.entries.count, fresh.entries.count);
    for (NSUInteger i = 0; i < config.entries.count && i < fresh.entries.count; i++) {
        XCTAssertEqual(config.entries[i].isGestures, fresh.entries[i].isGestures, @"%@", UDAnimationName((UDAnimNumber)i));
        XCTAssertEqualObjects([config.entries[i].tokens valueForKey:@"description"], [fresh.entries[i].tokens valueForKey:@"description"],
                              @"%@", UDAnimationName((UDAnimNumber)i));
    }
    XCTAssertEqual(config.gender, fresh.gender);
    XCTAssertEqual(config.footsteps, fresh.footsteps);
    XCTAssertEqual(config.fixedLegs, fresh.fixedLegs);
    XCTAssertEqual(config.fixedTorso, fresh.fixedTorso);
    XCTAssertEqual(config.headOffsetZ, fresh.headOffsetZ);
}

- (void)testItsParametersAndAnimations {
    UDAnimationConfig *config = [UDAnimationConfig configOfText:UDData(UDAnimationText(UDAnim_MAX_ANIMATIONS)) name:@"models/players/ud/animation.cfg"];
    XCTAssertTrue(config.isValid);
    XCTAssertEqual(config.problems.count, 0u, @"%@", config.problems);
    XCTAssertEqual(config.gender, UDGenderFemale);
    XCTAssertEqual(config.footsteps, UDFootstepsBoot);
    XCTAssertEqual(config.headOffsetY, 1.0f);
    XCTAssertEqual(config.headOffsetZ, -2.5f);
    XCTAssertFalse(config.fixedLegs);
    XCTAssertTrue(config.fixedTorso);
    XCTAssertEqual(config.parameters.count, 4u);
    XCTAssertEqual(config.entries.count, (NSUInteger)UDAnim_MAX_ANIMATIONS);

    UDAnimation dead = [config animation:UDAnim_BOTH_DEAD1];
    XCTAssertEqual(dead.firstFrame, 10);
    XCTAssertEqual(dead.numFrames, 5);
    XCTAssertTrue(dead.reversed, @"a negative count: reversed");
    XCTAssertEqual(dead.frameLerp, 1000 / 15);
    // the legs' frames: less the torso's frames between TORSO_GESTURE and LEGS_WALKCR
    XCTAssertEqual([config animation:UDAnim_LEGS_WALKCR].firstFrame, 60);
    XCTAssertEqual([config animation:UDAnim_LEGS_WALK].firstFrame, 70);
    XCTAssertEqual([config animation:UDAnim_LEGS_TURN].firstFrame, 240 - 70);
    XCTAssertEqual([config animation:UDAnim_TORSO_GETFLAG].firstFrame, 250, @"Team Arena's: not the legs'");
    UDAnimation back = [config animation:UDAnim_LEGS_BACKWALK];
    XCTAssertEqual(back.firstFrame, 70);
    XCTAssertTrue(back.reversed);
    XCTAssertEqual([config animation:UDAnim_FLAG_STAND].firstFrame, 16);
    XCTAssertEqual(config.firstGestures, UDAnim_MAX_ANIMATIONS);
}

- (void)testAQuake3ModelHasTheGesturesForTeamArenas {
    UDAnimationConfig *config = [UDAnimationConfig configOfText:UDData(UDAnimationText(UDAnim_TORSO_GETFLAG)) name:@"a.cfg"];
    XCTAssertTrue(config.isValid, @"%@", config.problems);
    XCTAssertEqual(config.firstGestures, UDAnim_TORSO_GETFLAG);
    XCTAssertTrue(config.entries[UDAnim_TORSO_NEGATIVE].isGestures);
    UDAnimation gesture = [config animation:UDAnim_TORSO_GESTURE];
    UDAnimation patrol = [config animation:UDAnim_TORSO_PATROL];
    XCTAssertEqual(patrol.firstFrame, gesture.firstFrame);
    XCTAssertEqual(patrol.numFrames, gesture.numFrames);
}

- (void)testWhatTheEnginePrints {
    NSString *text = [UDAnimationText(UDAnim_LEGS_TURN) stringByReplacingOccurrencesOfString:@"footsteps boot" withString:@"footsteps hooves\nwings 2"];
    UDAnimationConfig *config = [UDAnimationConfig configOfText:UDData(text) name:@"a.cfg"];
    XCTAssertFalse(config.isValid, @"it stops before LEGS_TURN");
    NSArray *messages = [config.problems valueForKey:@"message"];
    XCTAssertTrue([messages containsObject:@"unknown token 'wings' in a.cfg"], @"%@", messages);
    XCTAssertTrue([messages containsObject:@"Bad footsteps parm in a.cfg: hooves"], @"%@", messages);
    XCTAssertTrue([messages containsObject:@"Error parsing animation file: a.cfg"], @"%@", messages);
    UDConfigProblem *wings = config.problems[[messages indexOfObject:@"unknown token 'wings' in a.cfg"]];
    XCTAssertEqual([wings lineIn:UDData(text)], 4);
    XCTAssertEqual(config.footsteps, UDFootstepsNormal);

    // a value missing from the last animation
    NSString *cut = [UDAnimationText(UDAnim_MAX_ANIMATIONS) stringByReplacingOccurrencesOfString:@"300\t5\t0\t15\t\t// TORSO_NEGATIVE\n" withString:@"300\t5\n"];
    XCTAssertFalse([UDAnimationConfig configOfText:UDData(cut) name:@"b.cfg"].isValid);
}

- (void)testAValueIsItsTokenAlone {
    NSData *text = UDData(UDAnimationText(UDAnim_MAX_ANIMATIONS));
    UDAnimationConfig *config = [UDAnimationConfig configOfText:text name:@"a.cfg"];
    NSString *problem = nil;
    UDTextEdit *edit = [config setField:UDAnimationFieldFirstFrame ofAnimation:UDAnim_TORSO_GESTURE to:@"1000" inText:text problem:&problem];
    XCTAssertNotNil(edit, @"%@", problem);
    NSData *after = [edit applyTo:text];
    NSString *expected = [UDAnimationText(UDAnim_MAX_ANIMATIONS) stringByReplacingOccurrencesOfString:@"60\t5\t0\t15\t\t// TORSO_GESTURE"
                                                                                           withString:@"1000\t5\t0\t15\t\t// TORSO_GESTURE"];
    XCTAssertEqualObjects([[NSString alloc] initWithData:after encoding:NSISOLatin1StringEncoding], expected);
    [self assertConfig:config reads:after];
    XCTAssertEqual([config animation:UDAnim_LEGS_WALK].firstFrame, 140 - (130 - 1000), @"the legs follow the torso's frames");

    XCTAssertNil([config setField:UDAnimationFieldFPS ofAnimation:UDAnim_LEGS_RUN to:@"1 5" inText:after problem:&problem], @"two words");
    XCTAssertNotNil(problem);
    XCTAssertNil([config setField:UDAnimationFieldFPS ofAnimation:UDAnim_MAX_ANIMATIONS to:@"5" inText:after problem:NULL]);
}

- (void)testParametersAreSetAddedAndTakenOut {
    NSData *text = UDData(UDAnimationText(UDAnim_MAX_ANIMATIONS));
    UDAnimationConfig *config = [UDAnimationConfig configOfText:text name:@"a.cfg"];

    UDTextEdit *edit = [config setParameter:@"headoffset" values:@[@"1", @"2", @"3"] inText:text];
    text = [edit applyTo:text];
    XCTAssertTrue([[[NSString alloc] initWithData:text encoding:NSISOLatin1StringEncoding] containsString:@"\nheadoffset 1 2 3\nfixedtorso\n"]);
    XCTAssertEqual(config.headOffsetZ, 3.0f);
    [self assertConfig:config reads:text];

    edit = [config setParameter:@"fixedlegs" values:@[] inText:text];
    text = [edit applyTo:text];
    XCTAssertTrue([[[NSString alloc] initWithData:text encoding:NSISOLatin1StringEncoding] containsString:@"\nfixedtorso\nfixedlegs\n\n0\t5"],
                  @"after the last parameter");
    XCTAssertTrue(config.fixedLegs);
    [self assertConfig:config reads:text];
    XCTAssertNil([config setParameter:@"fixedlegs" values:@[] inText:text], @"it has it");

    // taken out, and put back as it was
    NSData *before = text;
    UDAnimationParameter *sex = [config parameterNamed:@"sex"];
    XCTAssertNotNil(sex);
    edit = [config removeParameter:@"sex" inText:text];
    NSString *removed = UDLatin1String(text, edit.range);
    text = [edit applyTo:text];
    XCTAssertFalse([[[NSString alloc] initWithData:text encoding:NSISOLatin1StringEncoding] containsString:@"sex"]);
    XCTAssertEqual(config.gender, UDGenderMale, @"its default");
    [self assertConfig:config reads:text];
    edit = [config insertParameterLine:removed at:edit.range.location inText:text];
    text = [edit applyTo:text];
    XCTAssertEqualObjects(text, before);
    XCTAssertEqual(config.gender, UDGenderFemale);
    [self assertConfig:config reads:text];

    // a file with none: before the animations
    NSData *bare = UDData(@"0 1 0 10\n");
    UDAnimationConfig *plain = [UDAnimationConfig configOfText:bare name:@"c.cfg"];
    NSData *withSex = [[plain setParameter:@"sex" values:@[@"n"] inText:bare] applyTo:bare];
    XCTAssertEqualObjects([[NSString alloc] initWithData:withSex encoding:NSISOLatin1StringEncoding], @"sex n\n0 1 0 10\n");
    XCTAssertEqual(plain.gender, UDGenderNeuter);
}

- (void)testTeamArenasAnimationsAreAddedAndTakenOut {
    NSData *text = UDData(UDAnimationText(UDAnim_TORSO_GETFLAG));
    UDAnimationConfig *config = [UDAnimationConfig configOfText:text name:@"a.cfg"];
    UDTextEdit *edit = [config addTeamArenaAnimationsInText:text];
    XCTAssertNotNil(edit);
    NSData *after = [edit applyTo:text];
    NSString *afterText = [[NSString alloc] initWithData:after encoding:NSISOLatin1StringEncoding];
    XCTAssertTrue([afterText hasSuffix:@"// LEGS_TURN\n60\t5\t0\t15\t\t// TORSO_GETFLAG\n60\t5\t0\t15\t\t// TORSO_GUARDBASE\n"
                   @"60\t5\t0\t15\t\t// TORSO_PATROL\n60\t5\t0\t15\t\t// TORSO_FOLLOWME\n60\t5\t0\t15\t\t// TORSO_AFFIRMATIVE\n"
                   @"60\t5\t0\t15\t\t// TORSO_NEGATIVE\n"], @"%@", afterText);
    XCTAssertEqual(config.firstGestures, UDAnim_MAX_ANIMATIONS);
    [self assertConfig:config reads:after];
    XCTAssertNil([config addTeamArenaAnimationsInText:after], @"it has them");

    edit = [config removeAnimationsFrom:UDAnim_TORSO_GETFLAG inText:after];
    XCTAssertEqualObjects([edit applyTo:after], text);
    XCTAssertEqual(config.firstGestures, UDAnim_TORSO_GETFLAG);
    [self assertConfig:config reads:text];
}

@end
