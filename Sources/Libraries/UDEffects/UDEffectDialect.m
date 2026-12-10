/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectDialect.m — the words of FxScheduler::ParseEffect and
 * CPrimitiveTemplate::ParsePrimitive, single player's and multiplayer's,
 * in the order the game tries them.
 */

#import "UDEffectDialect.h"
#import "UDGenericParser2.h"

@interface UDEffectWord ()
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *canonicalName;
@property (nonatomic, copy) NSString *summary;
@property (nonatomic, copy) NSString *syntax;
@property (nonatomic) uint32_t value;
@end

@implementation UDEffectWord
- (NSString *)description {
    return self.name;
}

- (NSString *)placeholderValueInGroup:(NSString *)group {
    NSString *syntax = self.syntax;
    // what is written before what may be left out
    NSRange optional = [syntax rangeOfString:@" ["];
    if (optional.location != NSNotFound) syntax = [syntax substringToIndex:optional.location];
    NSRange alternative = [syntax rangeOfString:@" or "];
    if (alternative.location != NSNotFound) syntax = [syntax substringToIndex:alternative.location];
    if ([syntax rangeOfString:@"\u2026"].location != NSNotFound) return @"";       // flags: one by one
    static NSString *const numbers[] = { @"x", @"y", @"z", @"min", @"pitch", @"yaw", @"roll", @"milliseconds", @"distance" };
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    for (NSString *part in [syntax componentsSeparatedByString:@" "]) {
        if (part.length == 0) continue;
        if (![part hasPrefix:@"<"] || ![part hasSuffix:@">"]) {
            [values addObject:part];
            continue;
        }
        NSString *inside = [part substringWithRange:NSMakeRange(1, part.length - 2)];
        BOOL number = NO;
        for (size_t i = 0; i < sizeof numbers / sizeof numbers[0]; i++) number = number || [inside isEqualToString:numbers[i]];
        [values addObject:number ? @"0" : inside];
    }
    // a colour starts white: an rgb group's start and end
    if (values.count == 1 && [values[0] isEqualToString:@"0"] && group != nil && [group caseInsensitiveCompare:@"rgb"] == NSOrderedSame
        && ([self.canonicalName isEqualToString:@"start"] || [self.canonicalName isEqualToString:@"end"])) {
        return @"1 1 1";
    }
    if (values.count == 1 && [values[0] isEqualToString:@"0"] && group != nil && [group caseInsensitiveCompare:@"alpha"] == NSOrderedSame
        && [self.canonicalName isEqualToString:@"start"]) {
        return @"1";
    }
    return [values componentsJoinedByString:@" "];
}

/// The numbers' names in its syntax, those before "[" required: an rgb
/// group's start and end the colour's (the syntax's "rgb:" form).
- (NSArray<NSString *> *)_numberNamesInGroup:(NSString *)group required:(NSUInteger *)required {
    NSString *syntax = self.syntax;
    if (group != nil && [group caseInsensitiveCompare:@"rgb"] == NSOrderedSame
        && ([self.canonicalName isEqualToString:@"start"] || [self.canonicalName isEqualToString:@"end"])) {
        syntax = @"<r> <g> <b> [<r> <g> <b>]";
    }
    NSRange other = [syntax rangeOfString:@" or "];
    if (other.location != NSNotFound) syntax = [syntax substringToIndex:other.location];
    NSRange aside = [syntax rangeOfString:@" ("];
    if (aside.location != NSNotFound) syntax = [syntax substringToIndex:aside.location];
    static NSString *const numbers[] = { @"x", @"y", @"z", @"r", @"g", @"b", @"min", @"max", @"pitch", @"yaw", @"roll",
                                         @"milliseconds", @"distance" };
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSUInteger before = NSNotFound;
    for (NSString *part in [syntax componentsSeparatedByString:@" "]) {
        NSString *bare = [[part stringByReplacingOccurrencesOfString:@"[" withString:@""] stringByReplacingOccurrencesOfString:@"]" withString:@""];
        if ([part hasPrefix:@"["] && before == NSNotFound) before = names.count;
        if (bare.length == 0) continue;
        if ([bare hasPrefix:@"<"] && [bare hasSuffix:@">"]) bare = [bare substringWithRange:NSMakeRange(1, bare.length - 2)];
        BOOL number = NO;
        for (size_t i = 0; i < sizeof numbers / sizeof numbers[0]; i++) number = number || [bare isEqualToString:numbers[i]];
        // a value of something else (a name, flags) is no numbers
        if (!number) return @[];
        [names addObject:bare];
    }
    if (required) *required = before == NSNotFound ? names.count : before;
    return names;
}

- (NSUInteger)numberCountInGroup:(NSString *)group {
    return [self _numberNamesInGroup:group required:NULL].count;
}

- (NSUInteger)requiredNumberCountInGroup:(NSString *)group {
    NSUInteger required = 0;
    return [self _numberNamesInGroup:group required:&required].count > 0 ? required : 0;
}

- (NSArray<NSString *> *)numbersOfValue:(NSString *)value inGroup:(NSString *)group {
    NSUInteger count = [self numberCountInGroup:group];
    NSMutableArray<NSString *> *numbers = [NSMutableArray array];
    for (NSString *part in [value ?: @"" componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]) {
        if (part.length > 0 && numbers.count < count) [numbers addObject:part];
    }
    while (numbers.count < count) [numbers addObject:@""];
    return numbers;
}

- (NSString *)valueOfNumbers:(NSArray<NSString *> *)numbers inGroup:(NSString *)group {
    NSUInteger count = [self numberCountInGroup:group];
    NSUInteger required = [self requiredNumberCountInGroup:group];
    if (count == 0 || numbers.count < count) return nil;
    BOOL any = NO, anyOptional = NO;
    for (NSUInteger i = 0; i < count; i++) {
        BOOL given = numbers[i].length > 0;
        any = any || given;
        if (i >= required) anyOptional = anyOptional || given;
    }
    if (!any) return nil;
    NSMutableArray<NSString *> *written = [NSMutableArray array];
    for (NSUInteger i = 0; i < required; i++) [written addObject:numbers[i].length > 0 ? numbers[i] : @"0"];
    if (anyOptional && required > 0) {
        for (NSUInteger i = required; i < count; i++) {
            [written addObject:numbers[i].length > 0 ? numbers[i] : written[(i - required) % required]];
        }
    }
    return [written componentsJoinedByString:@" "];
}
@end

/// A row of a table: a word, what it is another name of (or NULL), its
/// syntax, its summary, its value, and which games know it.
typedef struct {
    const char *name;
    const char *alias;
    const char *syntax;
    const char *summary;
    uint32_t value;
    int games;          // 1 single player, 2 multiplayer, 3 both
} UDEffectRow;

enum { SP = 1, MP = 2, BOTH = 3 };

static const UDEffectRow UDTopLevelRows[] = {
    { "repeatDelay", NULL, "<milliseconds>", "How long a looping effect waits before it plays again. Read only when it is the file's first pair.", 0, BOTH },
};

static const UDEffectRow UDTypeRows[] = {
    { "particle", NULL, "", "A sprite that faces the camera.", UDEffectPrimitiveParticle, BOTH },
    { "line", NULL, "", "A line from origin to origin2, its width the size.", UDEffectPrimitiveLine, BOTH },
    { "tail", NULL, "", "A comet's tail: a sprite stretched along its velocity, its length the length group.", UDEffectPrimitiveTail, BOTH },
    { "sound", NULL, "", "Plays one of its sounds.", UDEffectPrimitiveSound, BOTH },
    { "cylinder", NULL, "", "A cylinder or cone along its normal: size is its bottom's radius, size2 its top's, length its height.", UDEffectPrimitiveCylinder, BOTH },
    { "electricity", NULL, "", "A jagged bolt from origin to origin2 (flags taper, branch, grow).", UDEffectPrimitiveElectricity, BOTH },
    { "emitter", NULL, "", "Moves as a particle does, emitting its emitfx along the way, and may carry a model.", UDEffectPrimitiveEmitter, BOTH },
    { "decal", NULL, "", "Projected onto the world where it plays.", UDEffectPrimitiveDecal, BOTH },
    { "orientedparticle", NULL, "", "A sprite that faces along the effect's direction, not the camera.", UDEffectPrimitiveOrientedParticle, BOTH },
    { "fxrunner", NULL, "", "Plays one of its playfx effects.", UDEffectPrimitiveFxRunner, BOTH },
    { "light", NULL, "", "A dynamic light: its size the radius, its rgb the colour.", UDEffectPrimitiveLight, BOTH },
    { "cameraShake", NULL, "", "Shakes the view near it: its intensity the strength, its radius the reach.", UDEffectPrimitiveCameraShake, BOTH },
    { "flash", NULL, "", "Flashes the screen in its shader and colour.", UDEffectPrimitiveScreenFlash, BOTH },
};

static const UDEffectRow UDKeyRows[] = {
    { "count", NULL, "<min> [max]", "How many of it are made each time the effect plays.", 0, BOTH },
    { "shaders", NULL, "<shader> or [ <shader> … ]", "The shaders it is drawn with, one picked at random.", 0, BOTH },
    { "shader", "shaders", "<shader> or [ <shader> … ]", "The shaders it is drawn with, one picked at random.", 0, BOTH },
    { "models", NULL, "<model> or [ <model> … ]", "The models it carries (an emitter's), one picked at random. Turns useModel on.", 0, BOTH },
    { "model", "models", "<model> or [ <model> … ]", "The models it carries (an emitter's), one picked at random. Turns useModel on.", 0, BOTH },
    { "sounds", NULL, "<sound> or [ <sound> … ]", "The sounds it plays, one picked at random.", 0, BOTH },
    { "sound", "sounds", "<sound> or [ <sound> … ]", "The sounds it plays, one picked at random.", 0, BOTH },
    { "impactfx", NULL, "<effect> or [ <effect> … ]", "Effects played where it hits something. Turns impactFx and physics on.", 0, BOTH },
    { "deathfx", NULL, "<effect> or [ <effect> … ]", "Effects played where it dies. Turns deathFx on.", 0, BOTH },
    { "emitfx", NULL, "<effect> or [ <effect> … ]", "Effects an emitter leaves behind as it moves (density, variance). Turns emitFx on.", 0, BOTH },
    { "playfx", NULL, "<effect> or [ <effect> … ]", "Effects an fxrunner plays.", 0, BOTH },
    { "life", NULL, "<min> [max]", "How long it lives, in milliseconds.", 0, BOTH },
    { "cullrange", NULL, "<distance>", "Single player: beyond this distance from the view it is not made. Multiplayer reads nothing of it.", 0, BOTH },
    { "delay", NULL, "<min> [max]", "How long after the effect starts it is made, in milliseconds.", 0, BOTH },
    { "bounce", NULL, "<min> [max]", "How much speed it keeps when it hits something (a camera shake's strength as intensity).", 0, BOTH },
    { "intensity", "bounce", "<min> [max]", "A camera shake's strength (the same value as bounce).", 0, BOTH },
    { "min", NULL, "<x> <y> <z>", "Its bounding box's least corner. Turns useBBox and physics on.", 0, BOTH },
    { "max", NULL, "<x> <y> <z>", "Its bounding box's greatest corner. Turns useBBox and physics on.", 0, BOTH },
    { "angle", NULL, "<pitch> <yaw> <roll> [<pitch> <yaw> <roll>]", "Its angles (a model's, an oriented particle's).", 0, BOTH },
    { "angles", "angle", "<pitch> <yaw> <roll> [<pitch> <yaw> <roll>]", "Its angles (a model's, an oriented particle's).", 0, BOTH },
    { "angleDelta", NULL, "<pitch> <yaw> <roll> [<pitch> <yaw> <roll>]", "How fast its angles turn, in degrees a second.", 0, BOTH },
    { "velocity", NULL, "<x> <y> <z> [<x> <y> <z>]", "Its speed when made: forward, right, up of the effect's direction unless absoluteVel.", 0, BOTH },
    { "vel", "velocity", "<x> <y> <z> [<x> <y> <z>]", "Its speed when made: forward, right, up of the effect's direction unless absoluteVel.", 0, BOTH },
    { "acceleration", NULL, "<x> <y> <z> [<x> <y> <z>]", "How its speed changes: forward, right, up unless absoluteAccel.", 0, BOTH },
    { "accel", "acceleration", "<x> <y> <z> [<x> <y> <z>]", "How its speed changes: forward, right, up unless absoluteAccel.", 0, BOTH },
    { "gravity", NULL, "<min> [max]", "Pulls it down (or up, negative).", 0, BOTH },
    { "density", NULL, "<min> [max]", "An emitter's: how far it moves between the effects it leaves.", 0, BOTH },
    { "variance", NULL, "<min> [max]", "An emitter's: how much that distance varies.", 0, BOTH },
    { "origin", NULL, "<x> <y> <z> [<x> <y> <z>]", "Where it is made: forward, right, up from where the effect plays.", 0, BOTH },
    { "origin2", NULL, "<x> <y> <z> [<x> <y> <z>]", "A line's or bolt's other end (an offset with org2isOffset).", 0, BOTH },
    { "radius", NULL, "<min> [max]", "orgOnSphere's and orgOnCylinder's radius; a camera shake's reach.", 0, BOTH },
    { "height", NULL, "<min> [max]", "orgOnCylinder's height.", 0, BOTH },
    { "wind", NULL, "<min> [max]", "Multiplayer: how much wind moves it (affectedByWind).", 0, MP },
    { "rotation", NULL, "<min> [max]", "Its sprite's turn, in degrees.", 0, BOTH },
    { "rotationDelta", NULL, "<min> [max]", "How fast its sprite turns, in degrees a second.", 0, BOTH },
    { "flags", NULL, "<flag> …", "The primitive's flags (at most seven).", 0, BOTH },
    { "flag", "flags", "<flag> …", "The primitive's flags (at most seven).", 0, BOTH },
    { "spawnFlags", NULL, "<flag> …", "How it is made (at most seven).", 0, BOTH },
    { "spawnFlag", "spawnFlags", "<flag> …", "How it is made (at most seven).", 0, BOTH },
    { "name", NULL, "<name>", "A name for the editor; the game does nothing with it.", 0, BOTH },
    { "materialImpact", NULL, "shellsound", "Multiplayer: plays the shell's sound of the surface it hits.", 0, MP },
};

static const UDEffectRow UDGroupRows[] = {
    { "rgb", NULL, "", "Its colour over its life: start, end, parm, flags.", 0, BOTH },
    { "alpha", NULL, "", "Its opacity over its life: start, end, parm, flags.", 0, BOTH },
    { "size", NULL, "", "Its size over its life (a line's width, a cylinder's bottom radius, a light's radius).", 0, BOTH },
    { "width", "size", "", "Its size over its life (a line's width, a cylinder's bottom radius, a light's radius).", 0, BOTH },
    { "size2", NULL, "", "Its second size over its life (a cylinder's top radius, a bolt's end width).", 0, BOTH },
    { "width2", "size2", "", "Its second size over its life (a cylinder's top radius, a bolt's end width).", 0, BOTH },
    { "length", NULL, "", "Its length over its life (a tail's, a cylinder's height).", 0, BOTH },
    { "height", "length", "", "Its length over its life (a tail's, a cylinder's height).", 0, BOTH },
};

static const UDEffectRow UDGroupKeyRows[] = {
    { "start", NULL, "<min> [max] (rgb: <r> <g> <b> [<r> <g> <b>])", "The value it starts with, picked between min and max.", 0, BOTH },
    { "end", NULL, "<min> [max] (rgb: <r> <g> <b> [<r> <g> <b>])", "The value it ends with, picked between min and max.", 0, BOTH },
    { "parm", NULL, "<min> [max]", "nonlinear's start (0..1 of its life), wave's frequency, clamp's end.", 0, BOTH },
    { "parms", "parm", "<min> [max]", "nonlinear's start (0..1 of its life), wave's frequency, clamp's end.", 0, BOTH },
    { "flags", NULL, "<flag> …", "How it goes from start to end (at most four).", 0, BOTH },
    { "flag", "flags", "<flag> …", "How it goes from start to end (at most four).", 0, BOTH },
};

static const UDEffectRow UDFlagRows[] = {
    { "useModel", NULL, "", "Draws its model.", UDFxAttachedModel, BOTH },
    { "useBBox", NULL, "", "Collides with its bounding box, not a point.", UDFxUseBBox, BOTH },
    { "usePhysics", NULL, "", "Moves and collides with the world.", UDFxApplyPhysics, BOTH },
    { "expensivePhysics", NULL, "", "Traces each frame, not only when it goes into the world; in multiplayer only these collide at all.", UDFxExpensivePhysics, BOTH },
    { "ghoul2Collision", NULL, "", "Collides with Ghoul2 models (and physics, expensive physics).", UDFxGhoul2Trace | UDFxApplyPhysics | UDFxExpensivePhysics, BOTH },
    { "ghoul2Decals", NULL, "", "A decal projected onto Ghoul2 models too.", UDFxGhoul2Decals, BOTH },
    { "impactKills", NULL, "", "Dies when it hits something.", UDFxKillOnImpact, BOTH },
    { "impactFx", NULL, "", "Plays its impactfx when it hits something.", UDFxImpactRunsFx, BOTH },
    { "deathFx", NULL, "", "Plays its deathfx when it dies.", UDFxDeathRunsFx, BOTH },
    { "useAlpha", NULL, "", "Fades with its alpha, not by darkening its colour.", UDFxUseAlpha, BOTH },
    { "emitFx", NULL, "", "An emitter leaves its emitfx behind.", UDFxEmitFx, BOTH },
    { "depthHack", NULL, "", "Drawn in front of what is near it.", UDFxDepthHack, BOTH },
    { "relative", NULL, "", "Multiplayer: moves with what it is played on.", UDFxRelative, MP },
    { "setShaderTime", NULL, "", "Its shader's time starts when it is made.", UDFxSetShaderTime, BOTH },
    { "paperPhysics", NULL, "", "Multiplayer, emitters: flutters as it falls.", UDFxPaperPhysics, MP },
    { "localizedFlash", NULL, "", "Multiplayer, flashes: only where it is seen.", UDFxLocalizedFlash, MP },
    { "playerView", NULL, "", "Multiplayer: drawn in the player's view.", UDFxPlayerView, MP },
};

static const UDEffectRow UDSpawnFlagRows[] = {
    { "org2fromTrace", NULL, "", "origin2 is where a trace along the direction hits.", UDFxOrg2FromTrace, BOTH },
    { "traceImpactFx", NULL, "", "Plays its impactfx where that trace hits.", UDFxTraceImpactFx, BOTH },
    { "org2isOffset", NULL, "", "origin2 is an offset from origin.", UDFxOrg2IsOffset, BOTH },
    { "cheapOrgCalc", NULL, "", "origin is in the world's axes, not the effect's.", UDFxCheapOrgCalc, BOTH },
    { "cheapOrg2Calc", NULL, "", "origin2 is in the world's axes, not the effect's.", UDFxCheapOrg2Calc, BOTH },
    { "absoluteVel", NULL, "", "velocity is in the world's axes.", UDFxVelIsAbsolute, BOTH },
    { "absoluteAccel", NULL, "", "acceleration is in the world's axes.", UDFxAccelIsAbsolute, BOTH },
    { "orgOnSphere", NULL, "", "Made on a sphere (radius) around its origin.", UDFxOrgOnSphere, BOTH },
    { "orgOnCylinder", NULL, "", "Made on a cylinder (radius, height) around its origin.", UDFxOrgOnCylinder, BOTH },
    { "axisFromSphere", NULL, "", "Moves out from the sphere's centre.", UDFxAxisFromSphere, BOTH },
    { "randrotaroundfwd", NULL, "", "Turned at random around the direction.", UDFxRandRotAroundFwd, BOTH },
    { "evenDistribution", NULL, "", "count spread evenly over the delay, not at random.", UDFxEvenDistribution, BOTH },
    { "rgbComponentInterpolation", NULL, "", "Colours picked on the line from min to max, not in the box between them.", UDFxRGBComponentInterp, BOTH },
    { "lessAttenuation", NULL, "", "Single player: its sound carries further.", UDFxSndLessAttenuation, SP },
    { "affectedByWind", NULL, "", "Multiplayer: the wind moves it (wind).", UDFxAffectedByWind, MP },
};

static const UDEffectRow UDGroupFlagRows[] = {
    { "linear", NULL, "", "From start to end evenly over its life.", UDFxLinear, BOTH },
    { "nonlinear", NULL, "", "Stays at start until parm (0..1 of its life), then goes to end.", UDFxNonLinear, BOTH },
    { "wave", NULL, "", "Waves between start and end, parm the frequency.", UDFxWave, BOTH },
    { "random", NULL, "", "A random value between start and end each frame.", UDFxRand, BOTH },
    { "clamp", NULL, "", "Goes to end until parm (0..1 of its life), then stays.", UDFxClamp, BOTH },
};

static const UDEffectRow UDMaterialImpactRows[] = {
    { "shellsound", NULL, "", "The sound of a shell landing on the surface hit.", 0, MP },
};

static NSArray<UDEffectWord *> *UDWords(const UDEffectRow *rows, size_t count, int game) {
    NSMutableArray *words = [NSMutableArray array];
    for (size_t i = 0; i < count; i++) {
        if (!(rows[i].games & game)) continue;
        UDEffectWord *word = [[UDEffectWord alloc] init];
        word.name = @(rows[i].name);
        word.canonicalName = rows[i].alias ? @(rows[i].alias) : word.name;
        word.syntax = @(rows[i].syntax);
        word.summary = @(rows[i].summary);
        word.value = rows[i].value;
        [words addObject:word];
    }
    return words;
}

#define UD_WORDS(rows, game) UDWords(rows, sizeof rows / sizeof rows[0], game)

@interface UDEffectDialect ()
@property (nonatomic) BOOL multiplayer;
@property (nonatomic, copy) NSString *displayName;
@property (nonatomic, strong) NSArray<UDEffectWord *> *topLevelKeys;
@property (nonatomic, strong) NSArray<UDEffectWord *> *primitiveTypes;
@property (nonatomic, strong) NSArray<UDEffectWord *> *primitiveKeys;
@property (nonatomic, strong) NSArray<UDEffectWord *> *primitiveGroups;
@property (nonatomic, strong) NSArray<UDEffectWord *> *groupKeys;
@property (nonatomic, strong) NSArray<UDEffectWord *> *flags;
@property (nonatomic, strong) NSArray<UDEffectWord *> *spawnFlags;
@property (nonatomic, strong) NSArray<UDEffectWord *> *groupFlags;
@property (nonatomic, strong) NSArray<UDEffectWord *> *materialImpacts;
@end

@implementation UDEffectDialect

+ (instancetype)dialectOfGame:(int)game {
    UDEffectDialect *dialect = [[self alloc] init];
    dialect.multiplayer = game == MP;
    dialect.displayName = game == MP ? @"Multiplayer" : @"Single player";
    dialect.topLevelKeys = UD_WORDS(UDTopLevelRows, game);
    dialect.primitiveTypes = UD_WORDS(UDTypeRows, game);
    dialect.primitiveKeys = UD_WORDS(UDKeyRows, game);
    dialect.primitiveGroups = UD_WORDS(UDGroupRows, game);
    dialect.groupKeys = UD_WORDS(UDGroupKeyRows, game);
    dialect.flags = UD_WORDS(UDFlagRows, game);
    dialect.spawnFlags = UD_WORDS(UDSpawnFlagRows, game);
    dialect.groupFlags = UD_WORDS(UDGroupFlagRows, game);
    dialect.materialImpacts = UD_WORDS(UDMaterialImpactRows, game);
    return dialect;
}

+ (instancetype)singlePlayer {
    static UDEffectDialect *dialect;
    if (!dialect) dialect = [self dialectOfGame:SP];
    return dialect;
}

+ (instancetype)multiplayer {
    static UDEffectDialect *dialect;
    if (!dialect) dialect = [self dialectOfGame:MP];
    return dialect;
}

+ (NSArray<UDEffectDialect *> *)allDialects {
    return @[ [self singlePlayer], [self multiplayer] ];
}

+ (UDEffectWord *)word:(NSString *)name in:(NSArray<UDEffectWord *> *)words {
    for (UDEffectWord *word in words) {
        if ([word.name caseInsensitiveCompare:name] == NSOrderedSame) return word;
    }
    return nil;
}

/// The key @a place's value is of, as its group knows it.
- (UDEffectWord *)keyOfPlace:(UDGPPlace *)place {
    if (place.pairName == nil) return nil;
    NSArray *keys = place.groups.count == 0 ? _topLevelKeys : place.groups.count == 1 ? _primitiveKeys : _groupKeys;
    return [UDEffectDialect word:place.pairName in:keys];
}

- (NSArray<UDEffectWord *> *)wordsOfGroup:(UDGPGroup *)group {
    if (group.parent == nil) {
        NSMutableArray<UDEffectWord *> *words = [NSMutableArray array];
        for (UDEffectWord *word in self.topLevelKeys) {
            if (word.value == 0) [words addObject:word];        // not a primitive's type
        }
        return words;
    }
    if (group.parent.parent == nil) return [self.primitiveKeys arrayByAddingObjectsFromArray:self.primitiveGroups];
    return self.groupKeys;
}

- (NSArray<UDEffectWord *> *)wordsAt:(UDGPPlace *)place {
    NSUInteger depth = place.groups.count;
    if (place.kind == UDGPPlaceName) {
        if (depth == 0) return [_topLevelKeys arrayByAddingObjectsFromArray:_primitiveTypes];
        if (depth == 1) return [_primitiveKeys arrayByAddingObjectsFromArray:_primitiveGroups];
        if (depth == 2) return _groupKeys;
        return @[];
    }
    if (place.kind != UDGPPlaceValue && place.kind != UDGPPlaceListValue) return @[];
    NSString *key = [self keyOfPlace:place].canonicalName;
    if ([key isEqualToString:@"flags"]) return depth == 1 ? _flags : _groupFlags;
    if ([key isEqualToString:@"spawnFlags"]) return _spawnFlags;
    if ([key isEqualToString:@"materialImpact"]) return _materialImpacts;
    return @[];
}

- (BOOL)namesEffectsAt:(UDGPPlace *)place {
    if (place.groups.count != 1) return NO;
    NSString *key = [self keyOfPlace:place].canonicalName;
    return [key isEqualToString:@"playfx"] || [key isEqualToString:@"impactfx"]
        || [key isEqualToString:@"deathfx"] || [key isEqualToString:@"emitfx"];
}

- (UDEffectPrimitiveType)typeOfGroup:(UDGPGroup *)group {
    UDEffectWord *word = group.name.text != nil ? [UDEffectDialect word:group.name.text in:_primitiveTypes] : nil;
    return word != nil ? (UDEffectPrimitiveType)word.value : UDEffectPrimitiveNone;
}

- (NSArray<NSString *> *)keysReadByType:(UDEffectPrimitiveType)type {
    if (type == UDEffectPrimitiveNone) return @[];
    // every type: the template's own (ParseEffect's count, delay), the
    // origin CreateEffect works out first (orgOnSphere's and orgOnCylinder's
    // radius and height), the flags
    NSMutableArray<NSString *> *keys = [NSMutableArray arrayWithArray:@[ @"name", @"count", @"delay", @"origin", @"radius",
                                                                       @"height", @"flags", @"spawnFlags" ]];
    if (self.readsCullRange) [keys addObject:@"cullrange"];
    BOOL moves = type == UDEffectPrimitiveParticle || type == UDEffectPrimitiveOrientedParticle
              || type == UDEffectPrimitiveTail || type == UDEffectPrimitiveEmitter;
    BOOL flash = type == UDEffectPrimitiveScreenFlash;
    // what each FX_Add… (or the sound, the runner, the shake) is given
    if (type != UDEffectPrimitiveSound && type != UDEffectPrimitiveFxRunner && type != UDEffectPrimitiveDecal) [keys addObject:@"life"];
    if (moves) {
        // the velocity, the acceleration and gravity of "the types that
        // really use velocity and acceleration"; their bounding box,
        // elasticity, and what they play dying and hitting
        [keys addObjectsFromArray:@[ @"velocity", @"acceleration", @"gravity", @"min", @"max", @"bounce", @"deathfx", @"impactfx" ]];
        if (self.isMultiplayer) [keys addObjectsFromArray:@[ @"wind", @"materialImpact" ]];
    }
    if (type == UDEffectPrimitiveLine || type == UDEffectPrimitiveElectricity) [keys addObject:@"origin2"];
    // a line's or bolt's end traced: traceImpactFx plays its impactfx (and
    // single player's FX_AddLine is given them)
    if (type == UDEffectPrimitiveLine || type == UDEffectPrimitiveElectricity) [keys addObject:@"impactfx"];
    if (type == UDEffectPrimitiveElectricity) [keys addObject:@"bounce"];                 // its chaos
    if (type == UDEffectPrimitiveParticle || type == UDEffectPrimitiveOrientedParticle) {
        [keys addObjectsFromArray:@[ @"rotation", @"rotationDelta" ]];
    }
    if (type == UDEffectPrimitiveDecal) [keys addObject:@"rotation"];
    if (type == UDEffectPrimitiveEmitter) {
        [keys addObjectsFromArray:@[ @"angle", @"angleDelta", @"density", @"variance", @"emitfx", @"models" ]];
    }
    if (type == UDEffectPrimitiveSound) [keys addObject:@"sounds"];
    if (type == UDEffectPrimitiveFxRunner) [keys addObject:@"playfx"];
    if (type == UDEffectPrimitiveCameraShake) [keys addObject:@"intensity"];               // its bounce
    // the media handle a shader's: not for a light (FX_AddLight is given none), nor those that play
    // or shake, nor an emitter's (its model)
    if (type != UDEffectPrimitiveSound && type != UDEffectPrimitiveFxRunner && type != UDEffectPrimitiveCameraShake
        && type != UDEffectPrimitiveEmitter && type != UDEffectPrimitiveLight) {
        [keys addObject:@"shaders"];
    }
    // the value groups: rgb for all but those three; each the others its FX_Add… is given
    if (type != UDEffectPrimitiveSound && type != UDEffectPrimitiveFxRunner && type != UDEffectPrimitiveCameraShake) [keys addObject:@"rgb"];
    BOOL sized = type != UDEffectPrimitiveSound && type != UDEffectPrimitiveFxRunner && type != UDEffectPrimitiveCameraShake
              && !(flash && !self.isMultiplayer);
    if (sized) [keys addObject:@"size"];
    if (sized && type != UDEffectPrimitiveLight) [keys addObject:@"alpha"];
    if (type == UDEffectPrimitiveCylinder) [keys addObject:@"size2"];
    if (type == UDEffectPrimitiveCylinder || type == UDEffectPrimitiveTail) [keys addObject:@"length"];
    // no two of a name
    NSMutableArray<NSString *> *unique = [NSMutableArray array];
    for (NSString *key in keys) if (![unique containsObject:key]) [unique addObject:key];
    return unique;
}

- (BOOL)type:(UDEffectPrimitiveType)type reads:(NSString *)key {
    for (NSString *read in [self keysReadByType:type]) {
        if ([read caseInsensitiveCompare:key] == NSOrderedSame) return YES;
    }
    return NO;
}

- (UDGPValue *)pairOfKey:(NSString *)key inGroup:(UDGPGroup *)group {
    NSArray<UDEffectWord *> *words = [self wordsOfGroup:group];
    NSString *canonical = [UDEffectDialect word:key in:words].canonicalName ?: key;
    for (UDGPValue *pair in group.pairs) {
        NSString *name = pair.name.text ?: @"";
        NSString *its = [UDEffectDialect word:name in:words].canonicalName ?: name;
        if ([its caseInsensitiveCompare:canonical] == NSOrderedSame) return pair;
    }
    return nil;
}

- (UDGPGroup *)valueGroupNamed:(NSString *)name inPrimitive:(UDGPGroup *)primitive {
    NSString *canonical = [UDEffectDialect word:name in:_primitiveGroups].canonicalName ?: name;
    for (UDGPGroup *group in primitive.subGroups) {
        NSString *its = [UDEffectDialect word:group.name.text ?: @"" in:_primitiveGroups].canonicalName;
        if (its != nil && [its caseInsensitiveCompare:canonical] == NSOrderedSame) return group;
    }
    return nil;
}

- (BOOL)readsCullRange {
    return !_multiplayer;
}

- (BOOL)elasticityAppliesPhysics {
    return _multiplayer;
}

- (float)defaultElasticity {
    return _multiplayer ? 0.1f : 0.0f;
}

- (NSUInteger)maxFileLength {
    return _multiplayer ? 65536 - 1 : 0;
}

- (NSString *)loadFailedFormat {
    return _multiplayer ? @"Effect file load failed: %@" : @"RegisterEffect: failed to load: %@";
}

/// COM_StripExtension: the name to its last '.' (after its last '/').
static NSString *UDStripExtension(NSString *name) {
    NSRange dot = [name rangeOfString:@"." options:NSBackwardsSearch];
    NSRange slash = [name rangeOfString:@"/" options:NSBackwardsSearch];
    if (dot.location == NSNotFound || (slash.location != NSNotFound && dot.location < slash.location)) return name;
    return [name substringToIndex:dot.location];
}

- (NSString *)pathOfEffectNamed:(NSString *)name {
    if (!_multiplayer) {
        // sprintf( temp, "%s/%s.efx", FX_FILE_PATH, sfile )
        return [NSString stringWithFormat:@"effects/%@.efx", UDStripExtension(name)];
    }
    // if our file doesn't have an extension, add one; every name starts from effects/
    NSString *path = [name containsString:@"."] ? name : [name stringByAppendingString:@".efx"];
    NSString *prefix = name.length >= 7 ? [name substringToIndex:7] : name;
    if (![prefix isEqualToString:@"effects"]) path = [@"effects/" stringByAppendingString:path];
    return path;
}

@end
