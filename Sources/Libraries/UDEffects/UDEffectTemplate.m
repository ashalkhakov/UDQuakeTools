/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectTemplate.m — CFxScheduler::ParseEffect and CPrimitiveTemplate's
 * Parse… functions (Raven's single player code/cgame/FxTemplate.cpp,
 * multiplayer's codemp/client/FxTemplate.cpp), where they differ as the
 * dialect says. What theFxHelper.Print prints is a problem at the key it
 * is of; a value a Parse… function turns down (it returns false, and the
 * game keeps the default) is a problem too, though the game prints nothing.
 */

#import "UDEffectTemplate.h"

#define FX_MAX_EFFECT_COMPONENTS 24

void UDSortProblemsStably(NSMutableArray<UDConfigProblem *> *problems) {
    // an insertion sort: they are few, and mostly in order already
    for (NSUInteger i = 1; i < problems.count; i++) {
        UDConfigProblem *problem = problems[i];
        NSUInteger j = i;
        while (j > 0 && problems[j - 1].location > problem.location) j--;
        if (j != i) {
            [problems removeObjectAtIndex:i];
            [problems insertObject:problem atIndex:j];
        }
    }
}

static UDFxRange UDRange(float min, float max) {
    return (UDFxRange){ min, max };
}

// ---------------------------------------------------------------------------
// MARK: - The primitive
// ---------------------------------------------------------------------------

@interface UDPrimitiveTemplate () {
    @public
    UDEffectPrimitiveType _type;
    NSString *_name;
    UDFxRange _spawnDelay, _spawnCount, _life;
    int _cullRange;
    uint32_t _flags, _spawnFlags;
    float _minX, _minY, _minZ, _maxX, _maxY, _maxZ;
    UDFxRange _origin1X, _origin1Y, _origin1Z, _origin2X, _origin2Y, _origin2Z;
    UDFxRange _radius, _height, _windModifier, _rotation, _rotationDelta;
    UDFxRange _angle1, _angle2, _angle3, _angle1Delta, _angle2Delta, _angle3Delta;
    UDFxRange _velX, _velY, _velZ, _accelX, _accelY, _accelZ, _gravity, _density, _variance;
    UDFxRange _redStart, _greenStart, _blueStart, _redEnd, _greenEnd, _blueEnd, _rgbParm;
    UDFxRange _alphaStart, _alphaEnd, _alphaParm;
    UDFxRange _sizeStart, _sizeEnd, _sizeParm;
    UDFxRange _size2Start, _size2End, _size2Parm;
    UDFxRange _lengthStart, _lengthEnd, _lengthParm;
    UDFxRange _elasticity;
    int _materialImpact;
}
@property (nonatomic, strong) UDGPGroup *group;
@property (nonatomic, strong) NSMutableArray<NSString *> *mutableShaders, *mutableModels, *mutableSounds, *mutableMedia;
@property (nonatomic, strong) NSMutableArray<NSString *> *mutableImpactFx, *mutableDeathFx, *mutableEmitterFx, *mutablePlayFx;
@end

@implementation UDPrimitiveTemplate

@synthesize type = _type, name = _name, spawnDelay = _spawnDelay, spawnCount = _spawnCount, life = _life;
@synthesize cullRange = _cullRange, flags = _flags, spawnFlags = _spawnFlags;
@synthesize minX = _minX, minY = _minY, minZ = _minZ, maxX = _maxX, maxY = _maxY, maxZ = _maxZ;
@synthesize origin1X = _origin1X, origin1Y = _origin1Y, origin1Z = _origin1Z;
@synthesize origin2X = _origin2X, origin2Y = _origin2Y, origin2Z = _origin2Z;
@synthesize radius = _radius, height = _height, windModifier = _windModifier, rotation = _rotation, rotationDelta = _rotationDelta;
@synthesize angle1 = _angle1, angle2 = _angle2, angle3 = _angle3;
@synthesize angle1Delta = _angle1Delta, angle2Delta = _angle2Delta, angle3Delta = _angle3Delta;
@synthesize velX = _velX, velY = _velY, velZ = _velZ, accelX = _accelX, accelY = _accelY, accelZ = _accelZ;
@synthesize gravity = _gravity, density = _density, variance = _variance;
@synthesize redStart = _redStart, greenStart = _greenStart, blueStart = _blueStart;
@synthesize redEnd = _redEnd, greenEnd = _greenEnd, blueEnd = _blueEnd, rgbParm = _rgbParm;
@synthesize alphaStart = _alphaStart, alphaEnd = _alphaEnd, alphaParm = _alphaParm;
@synthesize sizeStart = _sizeStart, sizeEnd = _sizeEnd, sizeParm = _sizeParm;
@synthesize size2Start = _size2Start, size2End = _size2End, size2Parm = _size2Parm;
@synthesize lengthStart = _lengthStart, lengthEnd = _lengthEnd, lengthParm = _lengthParm;
@synthesize elasticity = _elasticity, materialImpact = _materialImpact;

/// CPrimitiveTemplate(): the defaults.
- (instancetype)initWithDialect:(UDEffectDialect *)dialect {
    if (!(self = [super init])) return nil;
    _name = @"";
    _elasticity = UDRange(dialect.defaultElasticity, dialect.defaultElasticity);
    _life = UDRange(50, 50);
    _spawnCount = UDRange(1, 1);
    _radius = UDRange(10, 10);
    _height = UDRange(10, 10);
    if (dialect.isMultiplayer) _windModifier = UDRange(1, 1);
    _redStart = _greenStart = _blueStart = UDRange(1, 1);
    _redEnd = _greenEnd = _blueEnd = UDRange(1, 1);
    _alphaStart = _alphaEnd = UDRange(1, 1);
    _sizeStart = _sizeEnd = UDRange(1, 1);
    _size2Start = _size2End = UDRange(1, 1);
    _lengthStart = _lengthEnd = UDRange(1, 1);
    _variance = UDRange(1, 1);
    _density = UDRange(10, 10);
    _mutableShaders = [NSMutableArray array];
    _mutableMedia = [NSMutableArray array];
    _mutableModels = [NSMutableArray array];
    _mutableSounds = [NSMutableArray array];
    _mutableImpactFx = [NSMutableArray array];
    _mutableDeathFx = [NSMutableArray array];
    _mutableEmitterFx = [NSMutableArray array];
    _mutablePlayFx = [NSMutableArray array];
    return self;
}

- (NSArray<NSString *> *)shaders { return _mutableShaders; }
- (NSArray<NSString *> *)media { return _mutableMedia; }
- (NSArray<NSString *> *)models { return _mutableModels; }
- (NSArray<NSString *> *)sounds { return _mutableSounds; }
- (NSArray<NSString *> *)impactFx { return _mutableImpactFx; }
- (NSArray<NSString *> *)deathFx { return _mutableDeathFx; }
- (NSArray<NSString *> *)emitterFx { return _mutableEmitterFx; }
- (NSArray<NSString *> *)playFx { return _mutablePlayFx; }

@end

// ---------------------------------------------------------------------------
// MARK: - Reading
// ---------------------------------------------------------------------------

@interface UDEffectTemplate ()
@property (nonatomic, strong) UDEffectDialect *dialect;
@property (nonatomic) int repeatDelay;
@property (nonatomic, strong) NSMutableArray<UDPrimitiveTemplate *> *mutablePrimitives;
/// What is printed of the effect itself (too many primitives).
@property (nonatomic, strong) NSMutableArray<UDConfigProblem *> *effectProblems;
/// What is printed of each primitive's group, by the group: read again alone after an edit.
@property (nonatomic, strong) NSMapTable<UDGPGroup *, NSMutableArray<UDConfigProblem *> *> *groupProblems;
/// Where what is printed goes now: the group's being read, or the effect's.
@property (nonatomic, strong, nullable) NSMutableArray<UDConfigProblem *> *printing;
@property (nonatomic, strong) UDGPGroup *topLevel;
@property (nonatomic, strong, nullable) id<UDEffectFiles> files;
@end

/// The value's text as the game's C string.
static const char *UDC(NSString *text) {
    return [text cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "";
}

@implementation UDEffectTemplate

- (NSArray<UDPrimitiveTemplate *> *)primitives {
    return _mutablePrimitives;
}

- (NSArray<UDConfigProblem *> *)problems {
    NSMutableArray<UDConfigProblem *> *problems = [_effectProblems mutableCopy];
    for (UDGPGroup *group in _topLevel.subGroups) {
        NSArray *own = [_groupProblems objectForKey:group];
        if (own) [problems addObjectsFromArray:own];
    }
    UDSortProblemsStably(problems);
    return problems;
}

- (UDPrimitiveTemplate *)primitiveOfGroup:(UDGPGroup *)group {
    for (UDPrimitiveTemplate *primitive in _mutablePrimitives) {
        if (primitive.group == group) return primitive;
    }
    return nil;
}

- (void)print:(NSString *)message at:(nullable UDConfigToken *)token {
    [_printing ?: _effectProblems addObject:[[UDConfigProblem alloc] initWithMessage:message location:token.range.location error:NO]];
}

/// A value a Parse… function turned down: the game prints nothing, and keeps
/// what it had.
- (void)ignored:(UDGPValue *)pair because:(NSString *)why {
    UDConfigToken *at = pair.values.firstObject ?: pair.name;
    [self print:[NSString stringWithFormat:@"%@: %@; the game ignores it.", pair.name.text, why] at:at];
}

+ (instancetype)templateOfTopLevel:(UDGPGroup *)top dialect:(UDEffectDialect *)dialect files:(id<UDEffectFiles>)files {
    UDEffectTemplate *effect = [[self alloc] init];
    effect.dialect = dialect;
    effect.files = files;
    effect.mutablePrimitives = [NSMutableArray array];
    effect.effectProblems = [NSMutableArray array];
    effect.groupProblems = [NSMapTable strongToStrongObjectsMapTable];
    effect.topLevel = top;
    [effect parseEffect:top changedGroups:nil];
    return effect;
}

- (void)updateWithChangedGroups:(NSArray<UDGPGroup *> *)changed {
    [self parseEffect:_topLevel changedGroups:changed];
}

- (void)followEdit:(UDTextEdit *)edit {
    for (UDConfigProblem *problem in _effectProblems) [problem followEdit:edit];
    for (UDGPGroup *group in _groupProblems) {
        for (UDConfigProblem *problem in [_groupProblems objectForKey:group]) [problem followEdit:edit];
    }
}

/// CFxScheduler::ParseEffect. With @a changed (an edit's groups), the
/// primitives of the other groups are kept as they were read, with what was
/// printed of them; nil, all read.
- (void)parseEffect:(UDGPGroup *)base changedGroups:(nullable NSArray<UDGPGroup *> *)changed {
    _repeatDelay = 0;
    UDGPValue *pair = base.pairs.firstObject;
    if (pair) {
        if ([pair.name.text caseInsensitiveCompare:@"repeatDelay"] == NSOrderedSame) {
            _repeatDelay = atoi(UDC(pair.topValue ?: @""));
        }
        // else unknown
    }

    NSArray<UDPrimitiveTemplate *> *before = [_mutablePrimitives copy];
    NSMapTable *problemsBefore = _groupProblems;
    [_mutablePrimitives removeAllObjects];
    [_effectProblems removeAllObjects];
    _groupProblems = [NSMapTable strongToStrongObjectsMapTable];
    for (UDGPGroup *primitiveGroup in base.subGroups) {
        UDEffectWord *type = [UDEffectDialect word:primitiveGroup.name.text in:_dialect.primitiveTypes];
        if (!type) continue;
        UDPrimitiveTemplate *prim = nil;
        BOOL edited = changed == nil || [changed indexOfObjectIdenticalTo:primitiveGroup] != NSNotFound;
        if (!edited) {
            for (UDPrimitiveTemplate *old in before) {
                if (old.group == primitiveGroup) prim = old;
            }
        }
        if (prim != nil && [problemsBefore objectForKey:primitiveGroup] != nil) {
            [_groupProblems setObject:[problemsBefore objectForKey:primitiveGroup] forKey:primitiveGroup];
        } else {
            prim = [[UDPrimitiveTemplate alloc] initWithDialect:_dialect];
            prim->_type = (UDEffectPrimitiveType)type.value;
            prim.group = primitiveGroup;
            _printing = [NSMutableArray array];
            [_groupProblems setObject:_printing forKey:primitiveGroup];
            [self parsePrimitive:prim];
            _printing = nil;
        }
        // AddPrimitiveToEffect
        if (_mutablePrimitives.count >= FX_MAX_EFFECT_COMPONENTS) {
            [self print:@"FxScheduler:  Error--too many primitives in an effect" at:primitiveGroup.name];
        } else {
            [_mutablePrimitives addObject:prim];
        }
    }
}

// ---------------------------------------------------------------------------
// MARK: - Values
// ---------------------------------------------------------------------------

/// ParseFloat: one or two numbers; one is both.
- (BOOL)parseFloat:(UDGPValue *)pair min:(float *)min max:(float *)max {
    NSString *val = pair.topValue;
    if (!val) {
        [self ignored:pair because:@"it has no value"];
        return NO;
    }
    *min = *max = 0;
    int v = sscanf(UDC(val), "%f %f", min, max);
    if (v == 0) {   // nothing was there, failure
        [self ignored:pair because:[NSString stringWithFormat:@"\"%@\" is no number", val]];
        return NO;
    } else if (v == 1) {
        *max = *min;
    } else if (v == EOF) {
        // sscanf found nothing at all: the game takes whatever was in its variables
        [self print:[NSString stringWithFormat:@"%@: no value; the game takes whatever its variables held.", pair.name.text] at:pair.name];
    }
    return YES;
}

/// ParseVector: three numbers, or six (a min and a max).
- (BOOL)parseVector:(UDGPValue *)pair min:(float *)min max:(float *)max {
    NSString *val = pair.topValue;
    if (!val) {
        [self ignored:pair because:@"it has no value"];
        return NO;
    }
    int v = sscanf(UDC(val), "%f %f %f   %f %f %f", &min[0], &min[1], &min[2], &max[0], &max[1], &max[2]);
    if (v < 3 || v == 4 || v == 5) {    // not a complete value
        [self ignored:pair because:[NSString stringWithFormat:@"\"%@\" is not three numbers or six", val]];
        return NO;
    } else if (v == 3) {
        max[0] = min[0]; max[1] = min[1]; max[2] = min[2];
    }
    return YES;
}

- (BOOL)parseRange:(UDGPValue *)pair into:(UDFxRange *)range {
    float min, max;
    if (![self parseFloat:pair min:&min max:&max]) return NO;
    *range = UDRange(min, max);
    return YES;
}

- (BOOL)parseVector:(UDGPValue *)pair x:(UDFxRange *)x y:(UDFxRange *)y z:(UDFxRange *)z {
    float min[3] = { 0, 0, 0 }, max[3] = { 0, 0, 0 };
    if (![self parseVector:pair min:min max:max]) return NO;
    *x = UDRange(min[0], max[0]);
    *y = UDRange(min[1], max[1]);
    *z = UDRange(min[2], max[2]);
    return YES;
}

/// The words of a flags value, as sscanf's "%s %s …" takes them (at most @a most).
static NSArray<NSString *> *UDFlagWords(NSString *val, NSUInteger most) {
    NSMutableArray *words = [NSMutableArray array];
    for (NSString *word in [val componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]) {
        if (word.length == 0) continue;
        if (words.count == most) break;
        [words addObject:word];
    }
    return words;
}

/// ParseFlags, ParseSpawnFlags, ParseGroupFlags: the flags' bits; a word it
/// does not know makes it fail (the others are kept, but for a group's).
- (BOOL)parseFlags:(UDGPValue *)pair words:(NSArray<UDEffectWord *> *)known most:(NSUInteger)most bits:(uint32_t *)bits {
    NSString *val = pair.topValue;
    if (!val) {
        [self ignored:pair because:@"it has no value"];
        return NO;
    }
    BOOL ok = YES;
    for (NSString *word in UDFlagWords(val, most)) {
        UDEffectWord *flag = [UDEffectDialect word:word in:known];
        if (flag) {
            *bits |= flag.value;
        } else {
            ok = NO;
            NSRange at = [val rangeOfString:word];
            UDConfigToken *token = pair.values.firstObject;
            // one the other game knows is that game's; one neither knows, no flag
            UDEffectDialect *other = _dialect.isMultiplayer ? [UDEffectDialect singlePlayer] : [UDEffectDialect multiplayer];
            NSArray<UDEffectWord *> *others = known == _dialect.flags ? other.flags
                : known == _dialect.spawnFlags ? other.spawnFlags : other.groupFlags;
            NSString *message = [UDEffectDialect word:word in:others]
                ? [NSString stringWithFormat:@"%@: %@ is %@'s only.", pair.name.text, word, other.displayName.lowercaseString]
                : [NSString stringWithFormat:@"%@: %@ is no flag.", pair.name.text, word];
            [_printing ?: _effectProblems addObject:[[UDConfigProblem alloc] initWithMessage:message
                location:token.range.location + (at.location == NSNotFound ? 0 : at.location) error:NO]];
        }
    }
    NSArray *all = UDFlagWords(val, NSUIntegerMax);
    if (all.count > most) {
        [self print:[NSString stringWithFormat:@"%@: only the first %lu are read.", pair.name.text, (unsigned long)most] at:pair.values.firstObject];
    }
    return ok;
}

- (void)parseGroupFlags:(UDGPValue *)pair shift:(int)shift of:(UDPrimitiveTemplate *)prim {
    uint32_t flags = 0;
    if ([self parseFlags:pair words:_dialect.groupFlags most:4 bits:&flags]) {
        prim->_flags |= flags << shift;
    } else {
        [self print:[NSString stringWithFormat:@"%@: none of its flags is taken, as one is not known.", pair.name.text] at:pair.name];
    }
}

// ---------------------------------------------------------------------------
// MARK: - Media and effects
// ---------------------------------------------------------------------------

/// ParseShaders, ParseSounds, ParseModels: each name of the list, or the value.
- (BOOL)parseMedia:(UDGPValue *)pair into:(NSMutableArray *)names of:(UDPrimitiveTemplate *)prim function:(NSString *)function {
    if (pair.isList) {
        for (UDConfigToken *value in pair.values) [names addObject:value.text];
        for (UDConfigToken *value in pair.values) [prim.mutableMedia addObject:value.text];
    } else if (pair.topValue) {
        [names addObject:pair.topValue];
        [prim.mutableMedia addObject:pair.topValue];
    } else {
        [self print:[NSString stringWithFormat:@"CPrimitiveTemplate::%@ called with an empty list!", function] at:pair.name];
        return NO;
    }
    return YES;
}

/// RegisterEffect, as far as finding the file: 0 when the game does not.
- (BOOL)registerEffect:(NSString *)name at:(UDConfigToken *)token {
    if (!_files) return YES;
    NSString *path = [_dialect pathOfEffectNamed:name];
    long len = [_files lengthOfEffectFileAtPath:path];
    if (len < 0) {
        [self print:[NSString stringWithFormat:_dialect.loadFailedFormat, path] at:token];
        return NO;
    }
    if (len == 0) {
        [self print:[NSString stringWithFormat:_dialect.isMultiplayer ? @"INVALID Effect file: %@" : @"RegisterEffect: INVALID file: %@", path] at:token];
        return NO;
    }
    if (_dialect.maxFileLength > 0 && (unsigned long)len >= _dialect.maxFileLength) {
        // bails out: not a particularly elegant solution, and silent
        return NO;
    }
    return YES;
}

/// ParseImpactFxStrings and the others: each effect registered; the first
/// the game does not find ends it.
- (BOOL)parseEffects:(UDGPValue *)pair into:(NSMutableArray *)names notFound:(NSString *)notFound function:(NSString *)function {
    NSArray<UDConfigToken *> *values = pair.isList ? pair.values : (pair.topValue ? @[ pair.values.firstObject ] : @[]);
    if (values.count == 0) {
        [self print:[NSString stringWithFormat:@"CPrimitiveTemplate::%@ called with an empty list!", function] at:pair.name];
        return NO;
    }
    for (UDConfigToken *value in values) {
        if (![self registerEffect:value.text at:value]) {
            [self print:notFound at:value];
            return NO;
        }
        [names addObject:value.text];
    }
    return YES;
}

// ---------------------------------------------------------------------------
// MARK: - ParsePrimitive
// ---------------------------------------------------------------------------

static BOOL UDIs(NSString *key, NSString *name) {
    return [key caseInsensitiveCompare:name] == NSOrderedSame;
}

- (void)parsePrimitive:(UDPrimitiveTemplate *)prim {
    BOOL mp = _dialect.isMultiplayer;
    for (UDGPValue *pair in prim.group.pairs) {
        NSString *key = pair.name.text;
        float min3[3] = { 0, 0, 0 }, max3[3] = { 0, 0, 0 };

        if (UDIs(key, @"count")) {
            [self parseRange:pair into:&prim->_spawnCount];
        } else if (UDIs(key, @"shaders") || UDIs(key, @"shader")) {
            [self parseMedia:pair into:prim.mutableShaders of:prim function:@"ParseShaders"];
        } else if (UDIs(key, @"models") || UDIs(key, @"model")) {
            if ([self parseMedia:pair into:prim.mutableModels of:prim function:@"ParseModels"]) prim->_flags |= UDFxAttachedModel;
        } else if (UDIs(key, @"sounds") || UDIs(key, @"sound")) {
            [self parseMedia:pair into:prim.mutableSounds of:prim function:@"ParseSounds"];
        } else if (UDIs(key, @"impactfx")) {
            if ([self parseEffects:pair into:prim.mutableImpactFx notFound:@"FxTemplate: Impact effect file not found." function:@"ParseImpactFxStrings"]) {
                prim->_flags |= UDFxImpactRunsFx | UDFxApplyPhysics;
            }
        } else if (UDIs(key, @"deathfx")) {
            if ([self parseEffects:pair into:prim.mutableDeathFx notFound:@"FxTemplate: Death effect file not found." function:@"ParseDeathFxStrings"]) {
                prim->_flags |= UDFxDeathRunsFx;
            }
        } else if (UDIs(key, @"emitfx")) {
            if ([self parseEffects:pair into:prim.mutableEmitterFx notFound:@"FxTemplate: Emitter effect file not found." function:@"ParseEmitterFxStrings"]) {
                prim->_flags |= UDFxEmitFx;
            }
        } else if (UDIs(key, @"playfx")) {
            [self parseEffects:pair into:prim.mutablePlayFx notFound:@"FxTemplate: Effect file not found." function:@"ParsePlayFxStrings"];
        } else if (UDIs(key, @"life")) {
            [self parseRange:pair into:&prim->_life];
        } else if (UDIs(key, @"cullrange")) {
            if (_dialect.readsCullRange) {
                prim->_cullRange = atoi(UDC(pair.topValue ?: @""));
                prim->_cullRange *= prim->_cullRange;     // Square
            }
        } else if (UDIs(key, @"delay")) {
            [self parseRange:pair into:&prim->_spawnDelay];
        } else if (UDIs(key, @"bounce") || UDIs(key, @"intensity")) {
            if ([self parseRange:pair into:&prim->_elasticity] && _dialect.elasticityAppliesPhysics) {
                prim->_flags |= UDFxApplyPhysics;
            }
        } else if (UDIs(key, @"min")) {
            if ([self parseVector:pair min:min3 max:min3]) {
                prim->_minX = min3[0]; prim->_minY = min3[1]; prim->_minZ = min3[2];
                prim->_flags |= UDFxUseBBox | UDFxApplyPhysics;
            }
        } else if (UDIs(key, @"max")) {
            if ([self parseVector:pair min:max3 max:max3]) {
                prim->_maxX = max3[0]; prim->_maxY = max3[1]; prim->_maxZ = max3[2];
                prim->_flags |= UDFxUseBBox | UDFxApplyPhysics;
            }
        } else if (UDIs(key, @"angle") || UDIs(key, @"angles")) {
            [self parseVector:pair x:&prim->_angle1 y:&prim->_angle2 z:&prim->_angle3];
        } else if (UDIs(key, @"angleDelta")) {
            [self parseVector:pair x:&prim->_angle1Delta y:&prim->_angle2Delta z:&prim->_angle3Delta];
        } else if (UDIs(key, @"velocity") || UDIs(key, @"vel")) {
            [self parseVector:pair x:&prim->_velX y:&prim->_velY z:&prim->_velZ];
        } else if (UDIs(key, @"acceleration") || UDIs(key, @"accel")) {
            [self parseVector:pair x:&prim->_accelX y:&prim->_accelY z:&prim->_accelZ];
        } else if (UDIs(key, @"gravity")) {
            [self parseRange:pair into:&prim->_gravity];
        } else if (UDIs(key, @"density")) {
            [self parseRange:pair into:&prim->_density];
        } else if (UDIs(key, @"variance")) {
            [self parseRange:pair into:&prim->_variance];
        } else if (UDIs(key, @"origin")) {
            [self parseVector:pair x:&prim->_origin1X y:&prim->_origin1Y z:&prim->_origin1Z];
        } else if (UDIs(key, @"origin2")) {
            [self parseVector:pair x:&prim->_origin2X y:&prim->_origin2Y z:&prim->_origin2Z];
        } else if (UDIs(key, @"radius")) {
            [self parseRange:pair into:&prim->_radius];
        } else if (UDIs(key, @"height")) {
            [self parseRange:pair into:&prim->_height];
        } else if (mp && UDIs(key, @"wind")) {
            [self parseRange:pair into:&prim->_windModifier];
        } else if (UDIs(key, @"rotation")) {
            [self parseRange:pair into:&prim->_rotation];
        } else if (UDIs(key, @"rotationDelta")) {
            [self parseRange:pair into:&prim->_rotationDelta];
        } else if (UDIs(key, @"flags") || UDIs(key, @"flag")) {
            [self parseFlags:pair words:_dialect.flags most:7 bits:&prim->_flags];
        } else if (UDIs(key, @"spawnFlags") || UDIs(key, @"spawnFlag")) {
            [self parseFlags:pair words:_dialect.spawnFlags most:7 bits:&prim->_spawnFlags];
        } else if (UDIs(key, @"name")) {
            if (pair.topValue) prim->_name = pair.topValue;
        } else if (mp && UDIs(key, @"materialImpact")) {
            if (UDIs(pair.topValue ?: @"", @"shellsound")) {
                prim->_materialImpact = 1;
            } else {
                prim->_materialImpact = 0;
                [self print:@"CPrimitiveTemplate::ParseMaterialImpact -- unknown materialImpact type!" at:pair.values.firstObject ?: pair.name];
            }
        } else {
            [self print:[NSString stringWithFormat:@"Unknown key parsing an effect primitive: %@", key] at:pair.name];
        }
    }

    // Lets chomp on the groups now
    for (UDGPGroup *subGrp in prim.group.subGroups) {
        NSString *key = subGrp.name.text;
        if (UDIs(key, @"rgb")) {
            [self parseGroup:subGrp of:prim what:@"an RGB group" start:&prim->_redStart end:&prim->_redEnd parm:&prim->_rgbParm shift:UDFxRGBShift];
        } else if (UDIs(key, @"alpha")) {
            [self parseGroup:subGrp of:prim what:@"an Alpha group" start:&prim->_alphaStart end:&prim->_alphaEnd parm:&prim->_alphaParm shift:UDFxAlphaShift];
        } else if (UDIs(key, @"size") || UDIs(key, @"width")) {
            [self parseGroup:subGrp of:prim what:@"a Size group" start:&prim->_sizeStart end:&prim->_sizeEnd parm:&prim->_sizeParm shift:UDFxSizeShift];
        } else if (UDIs(key, @"size2") || UDIs(key, @"width2")) {
            [self parseGroup:subGrp of:prim what:@"a Size2 group" start:&prim->_size2Start end:&prim->_size2End parm:&prim->_size2Parm shift:UDFxSize2Shift];
        } else if (UDIs(key, @"length") || UDIs(key, @"height")) {
            [self parseGroup:subGrp of:prim what:@"a Length group" start:&prim->_lengthStart end:&prim->_lengthEnd parm:&prim->_lengthParm shift:UDFxLengthShift];
        } else {
            [self print:[NSString stringWithFormat:@"Unknown group key parsing a particle: %@", key] at:subGrp.name];
        }
    }
}

/// ParseRGB, ParseAlpha, ParseSize, ParseSize2, ParseLength. rgb's start
/// and end are vectors (the red range's address leads its green's and blue's).
- (void)parseGroup:(UDGPGroup *)grp of:(UDPrimitiveTemplate *)prim what:(NSString *)what
             start:(UDFxRange *)start end:(UDFxRange *)end parm:(UDFxRange *)parm shift:(int)shift {
    BOOL rgb = shift == UDFxRGBShift;
    for (UDGPValue *pair in grp.pairs) {
        NSString *key = pair.name.text;
        if (UDIs(key, @"start") || UDIs(key, @"end")) {
            BOOL isStart = UDIs(key, @"start");
            if (rgb) {
                if (isStart) [self parseVector:pair x:&prim->_redStart y:&prim->_greenStart z:&prim->_blueStart];
                else [self parseVector:pair x:&prim->_redEnd y:&prim->_greenEnd z:&prim->_blueEnd];
            } else {
                [self parseRange:pair into:isStart ? start : end];
            }
        } else if (UDIs(key, @"parm") || UDIs(key, @"parms")) {
            [self parseRange:pair into:parm];
        } else if (UDIs(key, @"flags") || UDIs(key, @"flag")) {
            [self parseGroupFlags:pair shift:shift of:prim];
        } else {
            [self print:[NSString stringWithFormat:@"Unknown key parsing %@: %@", what, key] at:pair.name];
        }
    }
}

@end
