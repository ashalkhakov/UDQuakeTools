/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDAnimationConfig.m — CG_ParseAnimationFile (ioq3's cg_players.c), ported.
 */

#import "UDAnimationConfig.h"
#import "UDQShared.h"
#include <stdlib.h>
#include <strings.h>

/// CG_ParseAnimationFile's buffer: char text[20000].
#define UD_ANIMATION_TEXT 20000

static NSString *const UDAnimNames[UDAnim_MAX_TOTALANIMATIONS] = {
    @"BOTH_DEATH1", @"BOTH_DEAD1", @"BOTH_DEATH2", @"BOTH_DEAD2", @"BOTH_DEATH3", @"BOTH_DEAD3",
    @"TORSO_GESTURE",
    @"TORSO_ATTACK", @"TORSO_ATTACK2",
    @"TORSO_DROP", @"TORSO_RAISE",
    @"TORSO_STAND", @"TORSO_STAND2",
    @"LEGS_WALKCR", @"LEGS_WALK", @"LEGS_RUN", @"LEGS_BACK", @"LEGS_SWIM",
    @"LEGS_JUMP", @"LEGS_LAND",
    @"LEGS_JUMPB", @"LEGS_LANDB",
    @"LEGS_IDLE", @"LEGS_IDLECR",
    @"LEGS_TURN",
    @"TORSO_GETFLAG", @"TORSO_GUARDBASE", @"TORSO_PATROL", @"TORSO_FOLLOWME", @"TORSO_AFFIRMATIVE",
    @"TORSO_NEGATIVE",
    @"MAX_ANIMATIONS",
    @"LEGS_BACKCR", @"LEGS_BACKWALK", @"FLAG_RUN", @"FLAG_STAND", @"FLAG_STAND2RUN",
};

#pragma mark - The file's records

@interface UDAnimationParameter ()
@property (nonatomic, readwrite) UDConfigToken *keyword;
@property (nonatomic, readwrite) NSArray<UDConfigToken *> *values;
@end

@implementation UDAnimationParameter
- (NSString *)description {
    return [NSString stringWithFormat:@"%@ %@", self.keyword.text, [self.values valueForKey:@"text"]];
}
@end

@interface UDAnimationEntry ()
@property (nonatomic, readwrite) UDAnimNumber anim;
@property (nonatomic, readwrite) NSArray<UDConfigToken *> *tokens;
@property (nonatomic, readwrite) BOOL isGestures;
@end

@implementation UDAnimationEntry
- (UDConfigToken *)tokenOf:(UDAnimationField)field {
    return (NSUInteger)field < self.tokens.count ? self.tokens[(NSUInteger)field] : nil;
}
@end

@interface UDAnimationConfig ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite) BOOL isValid;
@property (nonatomic) NSMutableArray<UDConfigProblem *> *readProblems;
@property (nonatomic) NSMutableArray<UDConfigProblem *> *parameterProblems;
@property (nonatomic) NSMutableArray<UDAnimationParameter *> *mutableParameters;
@property (nonatomic) NSMutableArray<UDAnimationEntry *> *mutableEntries;
@property (nonatomic, readwrite) UDFootsteps footsteps;
@property (nonatomic, readwrite) UDGender gender;
@property (nonatomic, readwrite) float headOffsetX, headOffsetY, headOffsetZ;
@property (nonatomic, readwrite) BOOL fixedLegs, fixedTorso;
@end

/// COM_Parse's next token, and where it is in @a base's text (its quotes
/// with it); nil at the end ("" is the end to the engine).
static UDConfigToken *UDNextToken(UDParseSession *session, const char **text_p, const char *base, NSUInteger length) {
    char token[UD_MAX_TOKEN_CHARS];
    UD_COM_Parse(session, text_p, token);
    if (!token[0]) return nil;
    NSUInteger start = (NSUInteger)(session->tokenStart - base);
    NSUInteger end = *text_p ? MIN((NSUInteger)(*text_p - base), length) : length;
    NSString *text = [[NSString alloc] initWithCString:token encoding:NSISOLatin1StringEncoding] ?: @"";
    return [[UDConfigToken alloc] initWithText:text range:NSMakeRange(start, end - start)];
}

/// How many values the parameter @a keyword reads (-1: none of the
/// engine's).
static int UDParameterValueCount(const char *keyword) {
    if (!strcasecmp(keyword, "footsteps") || !strcasecmp(keyword, "sex")) return 1;
    if (!strcasecmp(keyword, "headoffset")) return 3;
    if (!strcasecmp(keyword, "fixedlegs") || !strcasecmp(keyword, "fixedtorso")) return 0;
    return -1;
}

@interface UDAnimationConfig ()
- (nullable UDTextEdit *)setField:(UDAnimationField)field ofAnimation:(UDAnimNumber)anim to:(NSString *)value inText:(NSData *)text problem:(NSString *_Nullable *_Nullable)problem;
- (nullable UDTextEdit *)setParameter:(NSString *)keyword values:(NSArray<NSString *> *)values inText:(NSData *)text;
- (nullable UDTextEdit *)removeParameter:(NSString *)keyword inText:(NSData *)text;
- (nullable UDTextEdit *)insertParameterLine:(NSString *)line at:(NSUInteger)location inText:(NSData *)text;
- (nullable UDTextEdit *)addTeamArenaAnimationsInText:(NSData *)text;
- (nullable UDTextEdit *)removeAnimationsFrom:(UDAnimNumber)first inText:(NSData *)text;
@end

@implementation UDAnimationConfig

+ (instancetype)configOfText:(NSData *)text name:(NSString *)name {
    UDAnimationConfig *config = [[self alloc] init];
    config.name = name;
    config.readProblems = [NSMutableArray array];
    config.parameterProblems = [NSMutableArray array];
    config.mutableParameters = [NSMutableArray array];
    config.mutableEntries = [NSMutableArray array];
    config->_text = [text copy];
    [config _read:text];
    return config;
}

+ (NSString *)wordOfGender:(UDGender)gender {
    switch (gender) {
        case UDGenderFemale: return @"f";
        case UDGenderNeuter: return @"n";
        default: return @"m";
    }
}

+ (NSString *)wordOfFootsteps:(UDFootsteps)footsteps {
    switch (footsteps) {
        case UDFootstepsBoot: return @"boot";
        case UDFootstepsFlesh: return @"flesh";
        case UDFootstepsMech: return @"mech";
        case UDFootstepsEnergy: return @"energy";
        default: return @"normal";
    }
}

- (NSArray<UDConfigProblem *> *)problems {
    return [self.readProblems arrayByAddingObjectsFromArray:self.parameterProblems];
}

- (NSArray<UDAnimationParameter *> *)parameters {
    return self.mutableParameters;
}

- (NSArray<UDAnimationEntry *> *)entries {
    return self.mutableEntries;
}

- (void)_problem:(NSString *)message at:(NSUInteger)location error:(BOOL)error {
    [self.readProblems addObject:[[UDConfigProblem alloc] initWithMessage:message location:location error:error]];
}

/*
======================
CG_ParseAnimationFile

Read a configuration file containing animation counts and rates
models/players/visor/animation.cfg, etc
======================
*/
- (void)_read:(NSData *)fileText {
	const char	*text_p, *prev;
	NSUInteger	len;
	int			i;
	UDConfigToken *token;
	UDParseSession session;

	len = fileText.length;
	if ( len >= UD_ANIMATION_TEXT - 1 ) {
		// CG_Printf( "File %s too long\n", filename );
		[self _problem:[NSString stringWithFormat:@"File %@ too long", self.name] at:0 error:YES];
		self.isValid = NO;
		return;
	}
	NSData *buffer = UDConfigTextBytes(fileText);
	const char *text = buffer.bytes;

	// parse the text
	text_p = text;
	UD_COM_BeginParseSession( &session );

	// read optional parameters
	while ( 1 ) {
		prev = text_p;	// so we can unget
		int prevLines = session.lines;
		token = UDNextToken( &session, &text_p, text, len );
		if ( !token ) {
			break;
		}
		const char *keyword = [token.text cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "";
		int count = UDParameterValueCount( keyword );
		if ( count >= 0 ) {
			UDAnimationParameter *parameter = [[UDAnimationParameter alloc] init];
			parameter.keyword = token;
			NSMutableArray *values = [NSMutableArray array];
			BOOL ended = NO;
			for ( int v = 0 ; v < count ; v++ ) {
				UDConfigToken *value = UDNextToken( &session, &text_p, text, len );
				if ( !value ) {
					ended = YES;
					break;
				}
				[values addObject:value];
			}
			parameter.values = values;
			[self.mutableParameters addObject:parameter];
			// footsteps, sex: no value, and it stops reading them (headoffset
			// goes on to the animations)
			if ( ended && strcasecmp( keyword, "headoffset" ) ) {
				break;
			}
			continue;
		}

		// if it is a number, start parsing animations
		if ( keyword[0] >= '0' && keyword[0] <= '9' ) {
			text_p = prev;	// unget the token
			session.lines = prevLines;
			break;
		}
		// Com_Printf( "unknown token '%s' in %s\n", token, filename );
		[self _problem:[NSString stringWithFormat:@"unknown token '%@' in %@", token.text, self.name]
		            at:token.range.location error:NO];
	}
	[self _applyParameters];

	// read information for each frame
	for ( i = 0 ; i < UDAnim_MAX_ANIMATIONS ; i++ ) {
		UDAnimationEntry *entry = [[UDAnimationEntry alloc] init];
		entry.anim = (UDAnimNumber)i;
		NSMutableArray *tokens = [NSMutableArray array];
		entry.tokens = tokens;

		token = UDNextToken( &session, &text_p, text, len );
		if ( !token ) {
			if( i >= UDAnim_TORSO_GETFLAG && i <= UDAnim_TORSO_NEGATIVE ) {
				entry.isGestures = YES;
				[self.mutableEntries addObject:entry];
				continue;
			}
			break;
		}
		[tokens addObject:token];
		[self.mutableEntries addObject:entry];

		int f;
		for ( f = 1 ; f < 4 ; f++ ) {
			token = UDNextToken( &session, &text_p, text, len );
			if ( !token ) {
				break;
			}
			[tokens addObject:token];
		}
		if ( f < 4 ) {
			break;
		}
	}

	if ( i != UDAnim_MAX_ANIMATIONS ) {
		// CG_Printf( "Error parsing animation file: %s\n", filename );
		[self _problem:[NSString stringWithFormat:@"Error parsing animation file: %@", self.name]
		            at:text_p ? (NSUInteger)(text_p - text) : len error:YES];
		self.isValid = NO;
		return;
	}
	self.isValid = YES;
}

/// The parameters' loop of CG_ParseAnimationFile, over the parameters as
/// they are now: their values from their defaults.
- (void)_applyParameters {
	[self.parameterProblems removeAllObjects];
	self.footsteps = UDFootstepsNormal;
	self.headOffsetX = self.headOffsetY = self.headOffsetZ = 0;
	self.gender = UDGenderMale;
	self.fixedLegs = NO;
	self.fixedTorso = NO;

	for ( UDAnimationParameter *parameter in self.mutableParameters ) {
		const char *keyword = [parameter.keyword.text cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "";
		NSArray<UDConfigToken *> *values = parameter.values;
		if ( !strcasecmp( keyword, "footsteps" ) ) {
			if ( values.count < 1 ) {
				break;
			}
			const char *token = [values[0].text cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "";
			if ( !strcasecmp( token, "default" ) || !strcasecmp( token, "normal" ) ) {
				self.footsteps = UDFootstepsNormal;
			} else if ( !strcasecmp( token, "boot" ) ) {
				self.footsteps = UDFootstepsBoot;
			} else if ( !strcasecmp( token, "flesh" ) ) {
				self.footsteps = UDFootstepsFlesh;
			} else if ( !strcasecmp( token, "mech" ) ) {
				self.footsteps = UDFootstepsMech;
			} else if ( !strcasecmp( token, "energy" ) ) {
				self.footsteps = UDFootstepsEnergy;
			} else {
				// CG_Printf( "Bad footsteps parm in %s: %s\n", filename, token );
				NSString *message = [NSString stringWithFormat:@"Bad footsteps parm in %@: %@", self.name, values[0].text];
				[self.parameterProblems addObject:[[UDConfigProblem alloc] initWithMessage:message location:values[0].range.location error:NO]];
			}
		} else if ( !strcasecmp( keyword, "headoffset" ) ) {
			float offset[3] = { self.headOffsetX, self.headOffsetY, self.headOffsetZ };
			for ( NSUInteger i = 0 ; i < values.count && i < 3 ; i++ ) {
				offset[i] = (float)atof( [values[i].text cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "" );
			}
			self.headOffsetX = offset[0];
			self.headOffsetY = offset[1];
			self.headOffsetZ = offset[2];
		} else if ( !strcasecmp( keyword, "sex" ) ) {
			if ( values.count < 1 ) {
				break;
			}
			unichar c = values[0].text.length ? [values[0].text characterAtIndex:0] : 0;
			if ( c == 'f' || c == 'F' ) {
				self.gender = UDGenderFemale;
			} else if ( c == 'n' || c == 'N' ) {
				self.gender = UDGenderNeuter;
			} else {
				self.gender = UDGenderMale;
			}
		} else if ( !strcasecmp( keyword, "fixedlegs" ) ) {
			self.fixedLegs = YES;
		} else if ( !strcasecmp( keyword, "fixedtorso" ) ) {
			self.fixedTorso = YES;
		}
	}
}

- (UDAnimationParameter *)parameterNamed:(NSString *)keyword {
    for (UDAnimationParameter *parameter in self.mutableParameters.reverseObjectEnumerator) {
        if ([parameter.keyword.text caseInsensitiveCompare:keyword] == NSOrderedSame) return parameter;
    }
    return nil;
}

#pragma mark - The animations listed

/// The animations the game makes after reading the file, listed after its own.
static const NSInteger UDMadeAnimations = UDAnim_MAX_TOTALANIMATIONS - UDAnim_MAX_ANIMATIONS - 1;

- (NSInteger)listedAnimationCount {
    return (NSInteger)self.mutableEntries.count + UDMadeAnimations;
}

- (UDAnimNumber)listedAnimationAtIndex:(NSInteger)index {
    NSInteger read = (NSInteger)self.mutableEntries.count;
    if (index < 0) return UDAnim_MAX_TOTALANIMATIONS;
    if (index < read) return self.mutableEntries[(NSUInteger)index].anim;
    if (index < read + UDMadeAnimations) return (UDAnimNumber)(UDAnim_MAX_ANIMATIONS + 1 + (index - read));
    return UDAnim_MAX_TOTALANIMATIONS;
}

- (NSInteger)indexOfListedAnimation:(UDAnimNumber)anim {
    NSInteger count = self.listedAnimationCount;
    for (NSInteger index = 0; index < count; index++) {
        if ([self listedAnimationAtIndex:index] == anim) return index;
    }
    return -1;
}

- (UDAnimationEntry *)entryOfAnimation:(UDAnimNumber)anim {
    for (UDAnimationEntry *entry in self.mutableEntries) {
        if (entry.anim == anim) return entry;
    }
    return nil;
}

+ (NSString *)nameOfAnimation:(UDAnimNumber)anim {
    return anim >= 0 && anim < UDAnim_MAX_TOTALANIMATIONS ? UDAnimNames[anim] : @"";
}

+ (NSString *)nameOfField:(UDAnimationField)field {
    switch (field) {
        case UDAnimationFieldFirstFrame: return @"First Frame";
        case UDAnimationFieldNumFrames: return @"Frames";
        case UDAnimationFieldLoopFrames: return @"Looping Frames";
        case UDAnimationFieldFPS: return @"FPS";
    }
    return @"";
}

+ (BOOL)isValue:(NSString *)value ofField:(UDAnimationField)field problem:(NSString **)problem {
    // the frames are atoi's, the frames per second atof's
    if (field == UDAnimationFieldFPS) {
        if (UDConfigIsFloat(value)) return YES;
        if (problem) *problem = [NSString stringWithFormat:@"%@ is a number.", [self nameOfField:field]];
        return NO;
    }
    if (UDConfigIsInteger(value)) return YES;
    if (problem) *problem = [NSString stringWithFormat:@"%@ is a whole number.", [self nameOfField:field]];
    return NO;
}

#pragma mark - The engine's animations

static int UDTokenInt(UDConfigToken *token) {
    return token ? atoi([token.text cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "") : 0;
}

/// The values the loop of CG_ParseAnimationFile gives animations[i], its
/// "skip" as it is when it reads it.
- (UDAnimation)_readAnimation:(int)i {
	UDAnimation animation = { 0, 0, 0, 0, 0, NO, NO };
	if ( i < 0 || (NSUInteger)i >= self.mutableEntries.count ) {
		return animation;
	}
	UDAnimationEntry *entry = self.mutableEntries[(NSUInteger)i];
	if ( entry.isGestures ) {
		animation = [self _readAnimation:UDAnim_TORSO_GESTURE];
		animation.reversed = NO;
		animation.flipflop = NO;
		return animation;
	}
	animation.firstFrame = UDTokenInt( [entry tokenOf:UDAnimationFieldFirstFrame] );
	// leg only frames are adjusted to not count the upper body only frames
	if ( i >= UDAnim_LEGS_WALKCR && i < UDAnim_TORSO_GETFLAG ) {
		// skip: LEGS_WALKCR's first frame as read, less TORSO_GESTURE's
		int skip = UDTokenInt( [self.mutableEntries[UDAnim_LEGS_WALKCR] tokenOf:UDAnimationFieldFirstFrame] )
		     - [self _readAnimation:UDAnim_TORSO_GESTURE].firstFrame;
		animation.firstFrame -= skip;
	}

	animation.numFrames = UDTokenInt( [entry tokenOf:UDAnimationFieldNumFrames] );

	animation.reversed = NO;
	animation.flipflop = NO;
	// if numFrames is negative the animation is reversed
	if (animation.numFrames < 0) {
		animation.numFrames = -animation.numFrames;
		animation.reversed = YES;
	}

	animation.loopFrames = UDTokenInt( [entry tokenOf:UDAnimationFieldLoopFrames] );

	UDConfigToken *fpsToken = [entry tokenOf:UDAnimationFieldFPS];
	float fps = fpsToken ? (float)atof( [fpsToken.text cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "" ) : 0;
	if ( fps == 0 ) {
		fps = 1;
	}
	animation.frameLerp = (int)(1000 / fps);
	animation.initialLerp = (int)(1000 / fps);
	return animation;
}

- (UDAnimation)animation:(UDAnimNumber)anim {
	UDAnimation animation = { 0, 0, 0, 0, 0, NO, NO };
	switch ( anim ) {
	// crouch backward animation
	case UDAnim_LEGS_BACKCR:
		animation = [self _readAnimation:UDAnim_LEGS_WALKCR];
		animation.reversed = YES;
		return animation;
	// walk backward animation
	case UDAnim_LEGS_BACKWALK:
		animation = [self _readAnimation:UDAnim_LEGS_WALK];
		animation.reversed = YES;
		return animation;
	// flag moving fast
	case UDAnim_FLAG_RUN:
		animation.firstFrame = 0;
		animation.numFrames = 16;
		animation.loopFrames = 16;
		animation.frameLerp = 1000 / 15;
		animation.initialLerp = 1000 / 15;
		animation.reversed = NO;
		return animation;
	// flag not moving or moving slowly
	case UDAnim_FLAG_STAND:
		animation.firstFrame = 16;
		animation.numFrames = 5;
		animation.loopFrames = 0;
		animation.frameLerp = 1000 / 20;
		animation.initialLerp = 1000 / 20;
		animation.reversed = NO;
		return animation;
	// flag speeding up
	case UDAnim_FLAG_STAND2RUN:
		animation.firstFrame = 16;
		animation.numFrames = 5;
		animation.loopFrames = 1;
		animation.frameLerp = 1000 / 15;
		animation.initialLerp = 1000 / 15;
		animation.reversed = YES;
		return animation;
	default:
		return anim < UDAnim_MAX_ANIMATIONS ? [self _readAnimation:anim] : animation;
	}
}

#pragma mark - Edits

/// Every token the config has of the text, moved as @a edit moves it.
- (void)_followEdit:(UDTextEdit *)edit except:(NSArray<UDConfigToken *> *)except {
    for (UDConfigProblem *problem in self.readProblems) {
        [problem followEdit:edit];
    }
    for (UDAnimationParameter *parameter in self.mutableParameters) {
        for (UDConfigToken *token in [@[parameter.keyword] arrayByAddingObjectsFromArray:parameter.values]) {
            if ([except indexOfObjectIdenticalTo:token] == NSNotFound) [token followEdit:edit];
        }
    }
    for (UDAnimationEntry *entry in self.mutableEntries) {
        for (UDConfigToken *token in entry.tokens) {
            if ([except indexOfObjectIdenticalTo:token] == NSNotFound) [token followEdit:edit];
        }
    }
}

/// The tokens @a text, from @a location, as COM_Parse reads them there.
static NSArray<UDConfigToken *> *UDTokensAt(NSData *text, NSUInteger location, NSUInteger length) {
    NSData *buffer = UDConfigTextBytes(text);
    const char *base = buffer.bytes;
    const char *p = base + location;
    UDParseSession session;
    UD_COM_BeginParseSession(&session);
    NSMutableArray *tokens = [NSMutableArray array];
    UDConfigToken *token;
    while (p && (NSUInteger)(p - base) < location + length && (token = UDNextToken(&session, &p, base, text.length))) {
        if (NSMaxRange(token.range) > location + length) break;
        [tokens addObject:token];
    }
    return tokens;
}

- (UDTextEdit *)setField:(UDAnimationField)field ofAnimation:(UDAnimNumber)anim to:(NSString *)value
                  inText:(NSData *)text problem:(NSString **)problem {
    UDAnimationEntry *entry = anim >= 0 && (NSUInteger)anim < self.mutableEntries.count ? self.mutableEntries[(NSUInteger)anim] : nil;
    UDConfigToken *token = [entry tokenOf:field];
    if (token == nil) {
        if (problem) *problem = [NSString stringWithFormat:@"The file has no such value of %@.", [UDAnimationConfig nameOfAnimation:anim]];
        return nil;
    }
    if (!UDConfigIsWord(value)) {
        if (problem) *problem = @"A value is one word.";
        return nil;
    }
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:token.range replacement:value tokenStart:token.range.location];
    [self _followEdit:edit except:@[token]];
    token.text = value;
    token.range = NSMakeRange(token.range.location, edit.replacementLength);
    return edit;
}

- (UDTextEdit *)setParameter:(NSString *)keyword values:(NSArray<NSString *> *)values inText:(NSData *)text {
    for (NSString *value in values) {
        if (!UDConfigIsWord(value)) return nil;
    }
    UDAnimationParameter *parameter = [self parameterNamed:keyword];
    if (parameter && parameter.values.count == values.count) {
        if (values.count == 0) return nil;      // as it is
        // its values' tokens, one space between them
        NSRange first = parameter.values.firstObject.range, last = parameter.values.lastObject.range;
        NSRange range = NSMakeRange(first.location, NSMaxRange(last) - first.location);
        NSString *replacement = [values componentsJoinedByString:@" "];
        UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:range replacement:replacement tokenStart:range.location];
        [self _followEdit:edit except:parameter.values];
        NSMutableArray *tokens = [NSMutableArray array];
        NSUInteger at = range.location;
        for (NSString *value in values) {
            NSUInteger length = UDLatin1Data(value).length;
            [tokens addObject:[[UDConfigToken alloc] initWithText:value range:NSMakeRange(at, length)]];
            at += length + 1;
        }
        parameter.values = tokens;
        [self _applyParameters];
        return edit;
    }

    // a line of it: after the last parameter, or before the animations
    NSString *line = [[@[keyword] arrayByAddingObjectsFromArray:values] componentsJoinedByString:@" "];
    UDConfigToken *lastParameterToken = self.mutableParameters.lastObject.values.lastObject ?: self.mutableParameters.lastObject.keyword;
    UDConfigToken *firstAnimation = self.mutableEntries.firstObject.tokens.firstObject;
    NSUInteger at;
    NSString *replacement;
    if (lastParameterToken) {
        at = UDConfigLineEnd(text, NSMaxRange(lastParameterToken.range));
        replacement = [NSString stringWithFormat:@"\n%@%@", UDConfigIndentAt(text, lastParameterToken.range.location), line];
    } else if (firstAnimation) {
        NSString *indent = UDConfigIndentAt(text, firstAnimation.range.location);
        at = firstAnimation.range.location - UDLatin1Data(indent).length;
        replacement = [NSString stringWithFormat:@"%@%@\n", indent, line];
    } else {
        at = text.length;
        replacement = [NSString stringWithFormat:@"%@%@\n", text.length && ((const char *)text.bytes)[text.length - 1] != '\n' ? @"\n" : @"", line];
    }
    return [self insertParameterLine:replacement at:at inText:text];
}

- (UDTextEdit *)insertParameterLine:(NSString *)line at:(NSUInteger)location inText:(NSData *)text {
    if (location > text.length) return nil;
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(location, 0) replacement:line tokenStart:location];
    NSArray<UDConfigToken *> *tokens = UDTokensAt([edit applyTo:text], location, edit.replacementLength);
    const char *keyword = tokens.count ? [tokens[0].text cStringUsingEncoding:NSISOLatin1StringEncoding] : NULL;
    if (keyword == NULL || UDParameterValueCount(keyword) < 0) return nil;
    [self _followEdit:edit except:@[]];
    UDAnimationParameter *parameter = [[UDAnimationParameter alloc] init];
    parameter.keyword = tokens[0];
    parameter.values = [tokens subarrayWithRange:NSMakeRange(1, MIN(tokens.count - 1, (NSUInteger)UDParameterValueCount(keyword)))];
    NSUInteger index = self.mutableParameters.count;
    for (NSUInteger i = 0; i < self.mutableParameters.count; i++) {
        if (self.mutableParameters[i].keyword.range.location > location) {
            index = i;
            break;
        }
    }
    [self.mutableParameters insertObject:parameter atIndex:index];
    [self _applyParameters];
    return edit;
}

- (UDTextEdit *)removeParameter:(NSString *)keyword inText:(NSData *)text {
    UDAnimationParameter *parameter = [self parameterNamed:keyword];
    if (parameter == nil) return nil;
    NSRange tokens = NSUnionRange(parameter.keyword.range, (parameter.values.lastObject ?: parameter.keyword).range);
    NSRange lines = UDConfigLinesOf(text, tokens);
    // its lines, where nothing else is on them; else its tokens alone
    BOOL alone = YES;
    for (UDAnimationParameter *other in self.mutableParameters) {
        if (other != parameter && NSLocationInRange(other.keyword.range.location, lines)) alone = NO;
    }
    for (UDAnimationEntry *entry in self.mutableEntries) {
        for (UDConfigToken *token in entry.tokens) {
            if (NSLocationInRange(token.range.location, lines)) alone = NO;
        }
    }
    NSRange range = alone ? lines : tokens;
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:range replacement:@"" tokenStart:NSNotFound];
    [self.mutableParameters removeObjectIdenticalTo:parameter];
    [self _followEdit:edit except:@[]];
    [self _applyParameters];
    return edit;
}

- (UDAnimNumber)firstGestures {
    for (UDAnimationEntry *entry in self.mutableEntries) {
        if (entry.isGestures) return entry.anim;
    }
    return UDAnim_MAX_ANIMATIONS;
}

- (UDTextEdit *)addTeamArenaAnimationsInText:(NSData *)text {
    UDAnimNumber first = self.firstGestures;
    if (!self.isValid || first == UDAnim_MAX_ANIMATIONS) return nil;
    UDAnimationEntry *gesture = self.mutableEntries[UDAnim_TORSO_GESTURE];
    UDConfigToken *last = self.mutableEntries[(NSUInteger)first - 1].tokens.lastObject;
    NSUInteger at = UDConfigLineEnd(text, NSMaxRange(last.range));
    NSString *indent = UDConfigIndentAt(text, self.mutableEntries[(NSUInteger)first - 1].tokens.firstObject.range.location);
    NSMutableString *lines = [NSMutableString string];
    NSMutableArray<NSArray<NSValue *> *> *places = [NSMutableArray array];
    for (int i = first; i < UDAnim_MAX_ANIMATIONS; i++) {
        [lines appendFormat:@"\n%@", indent];
        NSMutableArray *ranges = [NSMutableArray array];
        for (UDConfigToken *token in gesture.tokens) {
            if (ranges.count) [lines appendString:@"\t"];
            NSUInteger start = at + UDLatin1Data(lines).length;
            [lines appendString:token.text];
            [ranges addObject:[NSValue valueWithRange:NSMakeRange(start, UDLatin1Data(token.text).length)]];
        }
        [lines appendFormat:@"\t\t// %@", [UDAnimationConfig nameOfAnimation:(UDAnimNumber)i]];
        [places addObject:ranges];
    }
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(at, 0) replacement:lines tokenStart:at + 1];
    [self _followEdit:edit except:@[]];
    for (int i = first; i < UDAnim_MAX_ANIMATIONS; i++) {
        UDAnimationEntry *entry = self.mutableEntries[(NSUInteger)i];
        NSMutableArray *tokens = [NSMutableArray array];
        NSArray<NSValue *> *ranges = places[(NSUInteger)(i - first)];
        for (NSUInteger t = 0; t < ranges.count; t++) {
            [tokens addObject:[[UDConfigToken alloc] initWithText:gesture.tokens[t].text range:ranges[t].rangeValue]];
        }
        entry.tokens = tokens;
        entry.isGestures = NO;
    }
    return edit;
}

- (UDTextEdit *)removeAnimationsFrom:(UDAnimNumber)first inText:(NSData *)text {
    if (first < UDAnim_TORSO_GETFLAG || first > UDAnim_TORSO_NEGATIVE || (NSUInteger)first >= self.mutableEntries.count) return nil;
    NSArray<UDAnimationEntry *> *removed = [self.mutableEntries subarrayWithRange:NSMakeRange((NSUInteger)first, UDAnim_MAX_ANIMATIONS - first)];
    UDConfigToken *start = removed.firstObject.tokens.firstObject, *end = nil;
    for (UDAnimationEntry *entry in removed) {
        if (entry.tokens.lastObject) end = entry.tokens.lastObject;
    }
    if (start == nil || end == nil) return nil;
    NSRange range = UDConfigLinesOf(text, NSUnionRange(start.range, end.range));
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:range replacement:@"" tokenStart:NSNotFound];
    for (UDAnimationEntry *entry in removed) {
        entry.tokens = @[];
        entry.isGestures = YES;
    }
    [self _followEdit:edit except:@[]];
    return edit;
}


#pragma mark - Its edits, made to its text

/// @a edit (nil: none) made to its text.
- (nullable UDTextEdit *)_made:(nullable UDTextEdit *)edit {
    if (edit) _text = [[edit applyTo:_text] copy];
    return edit;
}

- (UDTextEdit *)setField:(UDAnimationField)field ofAnimation:(UDAnimNumber)anim to:(NSString *)value problem:(NSString **)problem {
    return [self _made:[self setField:field ofAnimation:anim to:value inText:_text problem:problem]];
}

- (UDTextEdit *)setParameter:(NSString *)keyword values:(NSArray<NSString *> *)values {
    return [self _made:[self setParameter:keyword values:values inText:_text]];
}

- (UDTextEdit *)removeParameter:(NSString *)keyword {
    return [self _made:[self removeParameter:keyword inText:_text]];
}

- (NSArray<UDTextEdit *> *)removeParameters:(NSString *)keyword removed:(NSArray<NSString *> **)removed {
    NSMutableArray<UDTextEdit *> *edits = [NSMutableArray array];
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    while ([self parameterNamed:keyword]) {
        NSData *before = _text;
        UDTextEdit *edit = [self removeParameter:keyword];
        if (edit == nil) break;
        [edits addObject:edit];
        [texts addObject:UDLatin1String(before, edit.range)];
    }
    if (removed) *removed = texts;
    return edits;
}

- (UDTextEdit *)insertParameterLine:(NSString *)line at:(NSUInteger)location {
    return [self _made:[self insertParameterLine:line at:location inText:_text]];
}

- (UDTextEdit *)addTeamArenaAnimations {
    return [self _made:[self addTeamArenaAnimationsInText:_text]];
}

- (UDTextEdit *)removeAnimationsFrom:(UDAnimNumber)first {
    return [self _made:[self removeAnimationsFrom:first inText:_text]];
}

@end
