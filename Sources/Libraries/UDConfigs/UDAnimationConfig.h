/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDAnimationConfig.h — a player model's animation.cfg
 * (models/players/<model>/animation.cfg), as Quake 3's cgame reads it
 * (ioq3's CG_ParseAnimationFile): its optional parameters (footsteps,
 * headoffset, sex, fixedlegs, fixedtorso), then each animation's first
 * frame, frame count (negative: played reversed), looping frames and
 * frames per second, in animNumber_t's order (bg_public.h); Team Arena's
 * six gestures, where the file stops before them, its TORSO_GESTURE's.
 *
 * Not in the engine: the tokens as the file has them, and the edits that
 * change a value's token, or add or take out a line, and nothing else
 * (UDConfigText). Each edit is made to the config as it makes it, which
 * reads what changed again: a value its token, the parameters their lines.
 */

#import <Foundation/Foundation.h>
#import "UDConfigText.h"

NS_ASSUME_NONNULL_BEGIN

/// animNumber_t (bg_public.h).
typedef NS_ENUM(int, UDAnimNumber) {
    UDAnim_BOTH_DEATH1, UDAnim_BOTH_DEAD1, UDAnim_BOTH_DEATH2, UDAnim_BOTH_DEAD2, UDAnim_BOTH_DEATH3, UDAnim_BOTH_DEAD3,
    UDAnim_TORSO_GESTURE,
    UDAnim_TORSO_ATTACK, UDAnim_TORSO_ATTACK2,
    UDAnim_TORSO_DROP, UDAnim_TORSO_RAISE,
    UDAnim_TORSO_STAND, UDAnim_TORSO_STAND2,
    UDAnim_LEGS_WALKCR, UDAnim_LEGS_WALK, UDAnim_LEGS_RUN, UDAnim_LEGS_BACK, UDAnim_LEGS_SWIM,
    UDAnim_LEGS_JUMP, UDAnim_LEGS_LAND,
    UDAnim_LEGS_JUMPB, UDAnim_LEGS_LANDB,
    UDAnim_LEGS_IDLE, UDAnim_LEGS_IDLECR,
    UDAnim_LEGS_TURN,
    UDAnim_TORSO_GETFLAG, UDAnim_TORSO_GUARDBASE, UDAnim_TORSO_PATROL, UDAnim_TORSO_FOLLOWME, UDAnim_TORSO_AFFIRMATIVE,
    UDAnim_TORSO_NEGATIVE,
    UDAnim_MAX_ANIMATIONS,
    UDAnim_LEGS_BACKCR, UDAnim_LEGS_BACKWALK, UDAnim_FLAG_RUN, UDAnim_FLAG_STAND, UDAnim_FLAG_STAND2RUN,
    UDAnim_MAX_TOTALANIMATIONS
};

/// footstep_t's that a file names (cg_local.h).
typedef NS_ENUM(int, UDFootsteps) {
    UDFootstepsNormal, UDFootstepsBoot, UDFootstepsFlesh, UDFootstepsMech, UDFootstepsEnergy,
};

/// gender_t (bg_public.h).
typedef NS_ENUM(int, UDGender) { UDGenderMale, UDGenderFemale, UDGenderNeuter };

/// animation_t (bg_public.h).
typedef struct UDAnimation {
    int firstFrame;
    int numFrames;
    int loopFrames;     // 0 to numFrames
    int frameLerp;      // msec between frames
    int initialLerp;    // msec to get to first frame
    BOOL reversed;      // true if animation is reversed
    BOOL flipflop;      // true if animation should flipflop back to base
} UDAnimation;

/// An animation's values as the file writes them.
typedef NS_ENUM(NSInteger, UDAnimationField) {
    UDAnimationFieldFirstFrame, UDAnimationFieldNumFrames, UDAnimationFieldLoopFrames, UDAnimationFieldFPS,
};

/// A parameter as the file has it: its keyword's token and its values'.
@interface UDAnimationParameter : NSObject
@property (nonatomic, readonly) UDConfigToken *keyword;
@property (nonatomic, readonly) NSArray<UDConfigToken *> *values;
@end

/// An animation's line as the file has it: its values' tokens (as many as
/// were read: fewer where the file ends in it); none for one of Team
/// Arena's six taken from TORSO_GESTURE.
@interface UDAnimationEntry : NSObject
@property (nonatomic, readonly) UDAnimNumber anim;
@property (nonatomic, readonly) NSArray<UDConfigToken *> *tokens;
/// Whether the file stops before it, and it is TORSO_GESTURE's.
@property (nonatomic, readonly) BOOL isGestures;
/// @a field's token, nil for none.
- (nullable UDConfigToken *)tokenOf:(UDAnimationField)field;
@end

@interface UDAnimationConfig : NSObject

/// CG_ParseAnimationFile: @a text (the file named @a name) read.
+ (instancetype)configOfText:(NSData *)text name:(NSString *)name;

@property (nonatomic, readonly, copy) NSString *name;
/// Its text as it is now: the one it was read from, each edit made to it.
@property (nonatomic, readonly, copy) NSData *text;
/// Whether the engine takes it (CG_ParseAnimationFile's qtrue): each of
/// the animations read, the file no longer than its buffer.
@property (nonatomic, readonly) BOOL isValid;
/// What the engine printed reading it.
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;

/// The parameters as the file has them, in order (an unknown token is not
/// one).
@property (nonatomic, readonly) NSArray<UDAnimationParameter *> *parameters;
/// What they make (their defaults where it has none; the last of each).
@property (nonatomic, readonly) UDFootsteps footsteps;
@property (nonatomic, readonly) UDGender gender;
@property (nonatomic, readonly) float headOffsetX, headOffsetY, headOffsetZ;
@property (nonatomic, readonly) BOOL fixedLegs, fixedTorso;
/// The word a parameter writes @a gender as ("sex": m, f, n) and
/// @a footsteps as ("footsteps": normal, boot, flesh, mech, energy), as
/// CG_ParseAnimationFile reads them.
+ (NSString *)wordOfGender:(UDGender)gender;
+ (NSString *)wordOfFootsteps:(UDFootsteps)footsteps;
/// The last parameter of @a keyword's name (case ignored), nil for none.
- (nullable UDAnimationParameter *)parameterNamed:(NSString *)keyword;

/// The animations read, in order (up to MAX_ANIMATIONS).
@property (nonatomic, readonly) NSArray<UDAnimationEntry *> *entries;
/// The animations an editor lists: the file's own, in order, then those
/// the game makes after reading it (LEGS_BACKCR to FLAG_STAND2RUN).
@property (nonatomic, readonly) NSInteger listedAnimationCount;
/// The listed animation at @a index, UDAnim_MAX_TOTALANIMATIONS for none.
- (UDAnimNumber)listedAnimationAtIndex:(NSInteger)index;
/// Where @a anim is listed, -1 for nowhere.
- (NSInteger)indexOfListedAnimation:(UDAnimNumber)anim;
/// @a anim's line as the file has it, nil where it has none.
- (nullable UDAnimationEntry *)entryOfAnimation:(UDAnimNumber)anim;

/// animNumber_t's name of @a anim ("LEGS_WALK"); empty for none.
+ (NSString *)nameOfAnimation:(UDAnimNumber)anim;
/// @a field's name as a person knows it ("First Frame", "FPS").
+ (NSString *)nameOfField:(UDAnimationField)field;
/// Whether CG_ParseAnimationFile reads all of @a value as @a field: a
/// whole number (atoi), the frames per second a number (atof); why not in
/// @a problem.
+ (BOOL)isValue:(NSString *)value ofField:(UDAnimationField)field problem:(NSString *_Nullable *_Nullable)problem;

/// The engine's animation_t of @a anim (one up to MAX_TOTALANIMATIONS: the
/// ones it makes after reading too), the file's values made it as
/// CG_ParseAnimationFile makes them: the legs' first frames less the torso's
/// frames before them, a negative count reversed, the frame time 1000 / fps.
- (UDAnimation)animation:(UDAnimNumber)anim;

/// The edit that makes @a anim's @a field @a value (its token's text), made
/// to the config; nil, nothing changed and why in @a problem, where the
/// file has no such token or @a value is not one word.
- (nullable UDTextEdit *)setField:(UDAnimationField)field ofAnimation:(UDAnimNumber)anim to:(NSString *)value problem:(NSString *_Nullable *_Nullable)problem;

/// The edit that makes the parameter @a keyword's values @a values: its
/// last one's tokens replaced; where it has none (or not as many values), a
/// line of it after the last parameter (or before the animations), as
/// that line is indented. Made to the config; nil where a value is not one
/// word.
- (nullable UDTextEdit *)setParameter:(NSString *)keyword values:(NSArray<NSString *> *)values;
/// The edit that takes the last parameter of @a keyword's line out, made
/// to the config; nil where it has none.
- (nullable UDTextEdit *)removeParameter:(NSString *)keyword;
/// The edits that take each line of @a keyword out (the game takes any
/// one: fixedlegs, fixedtorso), the last first, each made to the config in
/// turn; @a removed gets each one's text, to put back with
/// insertParameterLine:at: (the last edit's first). None where it has none.
- (NSArray<UDTextEdit *> *)removeParameters:(NSString *)keyword removed:(NSArray<NSString *> *_Nullable *_Nullable)removed;
/// The edit that adds @a line (a parameter's: its keyword, its values)
/// at @a location, as removeParameter: took it out: its own line again.
- (nullable UDTextEdit *)insertParameterLine:(NSString *)line at:(NSUInteger)location;

/// The first of Team Arena's six animations the file stops before
/// (TORSO_GESTURE's), UDAnim_MAX_ANIMATIONS where it has them all.
@property (nonatomic, readonly) UDAnimNumber firstGestures;
/// Lines of TORSO_GESTURE's values for those, after the last animation
/// (each named in a comment), made to the config; nil where it has them
/// all, or the file is not one the engine takes.
- (nullable UDTextEdit *)addTeamArenaAnimations;
/// The lines of Team Arena's animations from @a first (one of the six) to
/// the last taken out, those TORSO_GESTURE's again; nil where the file has
/// none of them.
- (nullable UDTextEdit *)removeAnimationsFrom:(UDAnimNumber)first;

@end

NS_ASSUME_NONNULL_END
