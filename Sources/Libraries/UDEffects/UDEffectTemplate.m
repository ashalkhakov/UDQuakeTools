/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectTemplate.m — an effect read as one game reads it
 * (docs/specs/jka/effects.md, section d): its repeat delay, its
 * primitives' values, flags, media and effects, and the problems of the
 * reading at their places (section g's wordings).
 */

#import "UDEffectTemplate.h"
#import "UDEffectData.h"
#include <stdlib.h>

@class UDPrimitiveTemplate;

/// What a primitive's reading asks of the effect being read.
@interface UDEffectTemplate ()
- (void)print:(NSString *)message at:(nullable UDConfigToken *)token;
- (void)ignored:(UDGPValue *)pair because:(NSString *)why;
/// Whether the game finds the effect @a name (a value of @a pair, at
/// @a token); the problems where it does not.
- (BOOL)findsEffectNamed:(NSString *)name of:(UDGPValue *)pair at:(UDConfigToken *)token;
@end

/// The bytes the reading takes for blanks.
static NSCharacterSet *UDBlanks(void) {
    static NSCharacterSet *blanks;
    if (blanks == nil) blanks = [NSCharacterSet characterSetWithRange:NSMakeRange(1, 0x20)];
    return blanks;
}

/// Up to @a max numbers at the start of @a text, each as C's %f reads one,
/// blanks between them; how many were read.
static int UDScanNumbers(NSString *text, float *numbers, int max) {
    const char *at = [text cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "";
    int count = 0;
    while (count < max) {
        char *end = NULL;
        float number = strtof(at, &end);
        if (end == at) break;
        numbers[count++] = number;
        at = end;
    }
    return count;
}

/// @a text as a whole number: blanks, a sign, digits; 0 when none.
static int UDWholeNumber(NSString *_Nullable text) {
    long number = strtol([text cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "", NULL, 10);
    return (int)MAX(MIN(number, (long)INT_MAX), (long)INT_MIN);
}

/// The blank-separated words of @a token, each with its place in the text.
static NSArray<UDConfigToken *> *UDWordsOf(UDConfigToken *token) {
    NSMutableArray<UDConfigToken *> *words = [NSMutableArray array];
    NSString *text = token.text;
    // a quoted token's text starts after its quote
    NSUInteger base = token.range.location + (token.range.length > text.length ? 1 : 0);
    NSUInteger i = 0, length = text.length;
    while (i < length) {
        while (i < length && [text characterAtIndex:i] <= 0x20) i++;
        NSUInteger start = i;
        while (i < length && [text characterAtIndex:i] > 0x20) i++;
        if (i > start) {
            [words addObject:[[UDConfigToken alloc] initWithText:[text substringWithRange:NSMakeRange(start, i - start)]
                                                           range:NSMakeRange(base + start, i - start)]];
        }
    }
    return words;
}

@interface UDPrimitiveTemplate ()
- (instancetype)initWithGroup:(UDGPGroup *)group type:(UDEffectPrimitiveType)type dialect:(UDEffectDialect *)dialect;
/// Its group read as @a effect's game reads it, the problems to @a effect.
- (void)readFor:(UDEffectTemplate *)effect;
@end

@interface UDEffectTemplate ()
/// Every primitive read, by its group (those past the 24th too).
@property (nonatomic, strong) NSMapTable<UDGPGroup *, UDPrimitiveTemplate *> *primitivesByGroup;
/// The effect files found in this reading.
@property (nonatomic, strong) NSMutableSet<NSString *> *foundPaths;
@end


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

/// A primitive of @a type with the game's defaults (section d).
- (instancetype)initWithGroup:(UDGPGroup *)group type:(UDEffectPrimitiveType)type dialect:(UDEffectDialect *)dialect {
    if (!(self = [super init])) return nil;
    _group = group;
    _type = type;
    _name = @"";
    _life = UDRange(UDFxDefaultLife, UDFxDefaultLife);
    _spawnCount = UDRange(UDFxDefaultSpawnCount, UDFxDefaultSpawnCount);
    _spawnDelay = UDRange(UDFxDefaultSpawnDelay, UDFxDefaultSpawnDelay);
    _radius = UDRange(UDFxDefaultRadius, UDFxDefaultRadius);
    _height = UDRange(UDFxDefaultHeight, UDFxDefaultHeight);
    float wind = dialect.isMultiplayer ? UDFxDefaultWindModifierMP : UDFxDefaultWindModifierSP;
    _windModifier = UDRange(wind, wind);
    _redStart = _greenStart = _blueStart = UDRange(UDFxDefaultRgbStart, UDFxDefaultRgbStart);
    _redEnd = _greenEnd = _blueEnd = UDRange(UDFxDefaultRgbEnd, UDFxDefaultRgbEnd);
    _alphaStart = UDRange(UDFxDefaultAlphaStart, UDFxDefaultAlphaStart);
    _alphaEnd = UDRange(UDFxDefaultAlphaEnd, UDFxDefaultAlphaEnd);
    _sizeStart = UDRange(UDFxDefaultSizeStart, UDFxDefaultSizeStart);
    _sizeEnd = UDRange(UDFxDefaultSizeEnd, UDFxDefaultSizeEnd);
    _size2Start = UDRange(UDFxDefaultSize2Start, UDFxDefaultSize2Start);
    _size2End = UDRange(UDFxDefaultSize2End, UDFxDefaultSize2End);
    _lengthStart = UDRange(UDFxDefaultLengthStart, UDFxDefaultLengthStart);
    _lengthEnd = UDRange(UDFxDefaultLengthEnd, UDFxDefaultLengthEnd);
    _rgbParm = _alphaParm = _sizeParm = _size2Parm = _lengthParm = UDRange(UDFxDefaultParms, UDFxDefaultParms);
    _variance = UDRange(UDFxDefaultVariance, UDFxDefaultVariance);
    _density = UDRange(UDFxDefaultDensity, UDFxDefaultDensity);
    _elasticity = UDRange(dialect.defaultElasticity, dialect.defaultElasticity);
    // everything else (origins, motion, angles, rotation, the box, flags) is 0
    _mutableShaders = [NSMutableArray array];
    _mutableModels = [NSMutableArray array];
    _mutableSounds = [NSMutableArray array];
    _mutableMedia = [NSMutableArray array];
    _mutableImpactFx = [NSMutableArray array];
    _mutableDeathFx = [NSMutableArray array];
    _mutableEmitterFx = [NSMutableArray array];
    _mutablePlayFx = [NSMutableArray array];
    return self;
}

/// Where a key read as a range goes.
- (nullable UDFxRange *)rangeOfField:(UDEffectField)field {
    switch (field) {
        case UDEffectFieldSpawnCount: return &_spawnCount;
        case UDEffectFieldLife: return &_life;
        case UDEffectFieldSpawnDelay: return &_spawnDelay;
        case UDEffectFieldElasticity: return &_elasticity;
        case UDEffectFieldGravity: return &_gravity;
        case UDEffectFieldDensity: return &_density;
        case UDEffectFieldVariance: return &_variance;
        case UDEffectFieldRadius: return &_radius;
        case UDEffectFieldHeight: return &_height;
        case UDEffectFieldWindModifier: return &_windModifier;
        case UDEffectFieldRotation: return &_rotation;
        case UDEffectFieldRotationDelta: return &_rotationDelta;
        default: return NULL;
    }
}

/// Where a key read as a vector goes: its x, y, z (pitch, yaw, roll).
- (BOOL)axes:(UDFxRange *_Nonnull *_Nonnull)axes ofField:(UDEffectField)field {
    switch (field) {
        case UDEffectFieldOrigin1: axes[0] = &_origin1X; axes[1] = &_origin1Y; axes[2] = &_origin1Z; return YES;
        case UDEffectFieldOrigin2: axes[0] = &_origin2X; axes[1] = &_origin2Y; axes[2] = &_origin2Z; return YES;
        case UDEffectFieldVel: axes[0] = &_velX; axes[1] = &_velY; axes[2] = &_velZ; return YES;
        case UDEffectFieldAccel: axes[0] = &_accelX; axes[1] = &_accelY; axes[2] = &_accelZ; return YES;
        case UDEffectFieldAngle: axes[0] = &_angle1; axes[1] = &_angle2; axes[2] = &_angle3; return YES;
        case UDEffectFieldAngleDelta: axes[0] = &_angle1Delta; axes[1] = &_angle2Delta; axes[2] = &_angle3Delta; return YES;
        default: return NO;
    }
}

/// Where a value group's start, end and parm go (@a group its canonical name).
- (BOOL)start:(UDFxRange *_Nonnull *_Nonnull)start end:(UDFxRange *_Nonnull *_Nonnull)end parm:(UDFxRange *_Nonnull *_Nonnull)parm
      ofGroup:(NSString *)group {
    if ([group isEqualToString:@"rgb"]) {
        start[0] = &_redStart; start[1] = &_greenStart; start[2] = &_blueStart;
        end[0] = &_redEnd; end[1] = &_greenEnd; end[2] = &_blueEnd;
        *parm = &_rgbParm;
    } else if ([group isEqualToString:@"alpha"]) {
        *start = &_alphaStart; *end = &_alphaEnd; *parm = &_alphaParm;
    } else if ([group isEqualToString:@"size"]) {
        *start = &_sizeStart; *end = &_sizeEnd; *parm = &_sizeParm;
    } else if ([group isEqualToString:@"size2"]) {
        *start = &_size2Start; *end = &_size2End; *parm = &_size2Parm;
    } else if ([group isEqualToString:@"length"]) {
        *start = &_lengthStart; *end = &_lengthEnd; *parm = &_lengthParm;
    } else {
        return NO;
    }
    return YES;
}

/// The list of names a media or effects key appends to.
- (nullable NSMutableArray<NSString *> *)namesOfField:(UDEffectField)field {
    switch (field) {
        case UDEffectFieldShaders: return _mutableShaders;
        case UDEffectFieldModels: return _mutableModels;
        case UDEffectFieldSounds: return _mutableSounds;
        case UDEffectFieldImpactFx: return _mutableImpactFx;
        case UDEffectFieldDeathFx: return _mutableDeathFx;
        case UDEffectFieldEmitterFx: return _mutableEmitterFx;
        case UDEffectFieldPlayFx: return _mutablePlayFx;
        default: return nil;
    }
}

// MARK: Reading

/// Its group's pairs and value groups read as @a effect's game reads them.
- (void)readFor:(UDEffectTemplate *)effect {
    for (UDGPValue *pair in _group.pairs) [self readPair:pair for:effect];
    for (UDGPGroup *group in _group.subGroups) [self readValueGroup:group for:effect];
}

/// @a pair's top value as a range: NO, and the problem, when none is read.
- (BOOL)readRange:(UDFxRange *)range of:(UDGPValue *)pair for:(UDEffectTemplate *)effect {
    NSString *value = pair.topValue;
    if (value == nil) {
        [effect print:[NSString stringWithFormat:@"%@ has no value, so the game keeps what it had", pair.name.text] at:pair.name];
        return NO;
    }
    if ([value stringByTrimmingCharactersInSet:UDBlanks()].length == 0) {
        *range = UDRange(0, 0);
        [effect print:[NSString stringWithFormat:@"%@ has an empty value: the game reads whatever its memory held (taken here as 0)",
                       pair.name.text] at:pair.name];
        return NO;
    }
    float numbers[2];
    int count = UDScanNumbers(value, numbers, 2);
    if (count == 0) {
        [effect ignored:pair because:@"is not a number"];
        return NO;
    }
    *range = count == 1 ? UDRange(numbers[0], numbers[0]) : UDRange(numbers[0], numbers[1]);
    return YES;
}

/// @a pair's three or six numbers: each axis's min = max, or the mins then
/// the maxes. NO, and the problem, otherwise.
- (BOOL)readVector:(UDFxRange *_Nonnull *_Nonnull)axes of:(UDGPValue *)pair for:(UDEffectTemplate *)effect {
    NSString *value = pair.topValue;
    if (value == nil) {
        [effect print:[NSString stringWithFormat:@"%@ has no value, so the game keeps what it had", pair.name.text] at:pair.name];
        return NO;
    }
    float numbers[6];
    int count = UDScanNumbers(value, numbers, 6);
    if (count != 3 && count != 6) {
        [effect ignored:pair because:@"must be three numbers or six"];
        return NO;
    }
    for (int i = 0; i < 3; i++) *axes[i] = count == 3 ? UDRange(numbers[i], numbers[i]) : UDRange(numbers[i], numbers[i + 3]);
    return YES;
}

/// A box's corner: three numbers, or the last three of six.
- (BOOL)readCorner:(float *)corner of:(UDGPValue *)pair for:(UDEffectTemplate *)effect {
    UDFxRange x, y, z;
    UDFxRange *axes[3] = { &x, &y, &z };
    if (![self readVector:axes of:pair for:effect]) return NO;
    corner[0] = x.max;
    corner[1] = y.max;
    corner[2] = z.max;
    return YES;
}

/// The names a media or effects key gives: a list's lines, or its one value.
static NSArray<UDConfigToken *> *UDNamesOf(UDGPValue *pair) {
    if (pair.isWrittenAsList) return pair.values;
    UDConfigToken *value = pair.values.firstObject;
    return value.text.length > 0 ? @[ value ] : @[];
}

/// Flag words of @a pair ORed into @a bits: at most @a max, each the
/// dialect's (@a words) or the other game's (@a others).
- (void)readFlags:(UDGPValue *)pair into:(uint32_t *)bits words:(NSArray<UDEffectWord *> *)words
           others:(NSArray<UDEffectWord *> *)others for:(UDEffectTemplate *)effect {
    if (pair.topValue == nil) return;
    NSArray<UDConfigToken *> *flagWords = UDWordsOf(pair.values[0]);
    NSUInteger max = (NSUInteger)UDFxLimitMaxFlags;
    NSString *other = effect.dialect.isMultiplayer ? @"single player" : @"multiplayer";
    for (NSUInteger i = 0; i < flagWords.count; i++) {
        UDConfigToken *flagWord = flagWords[i];
        if (i == max) {
            [effect print:[NSString stringWithFormat:@"%@: only its first %lu flags are read", pair.name.text, (unsigned long)max]
                       at:flagWord];
            break;
        }
        UDEffectWord *word = [UDEffectDialect word:flagWord.text in:words];
        if (word != nil) {
            *bits |= word.value;
        } else if ([UDEffectDialect word:flagWord.text in:others] != nil) {
            [effect print:[NSString stringWithFormat:@"%@: only %@ knows '%@'", pair.name.text, other, flagWord.text] at:flagWord];
        } else {
            [effect print:[NSString stringWithFormat:@"%@: '%@' is not one of its flags", pair.name.text, flagWord.text] at:flagWord];
        }
    }
}

/// A value group's flags: the bits the game takes of them, shifted by @a shift.
- (void)readGroupFlags:(UDGPValue *)pair shift:(uint32_t)shift for:(UDEffectTemplate *)effect {
    if (pair.topValue == nil) return;
    NSArray<UDConfigToken *> *flagWords = UDWordsOf(pair.values[0]);
    NSUInteger max = (NSUInteger)UDFxLimitMaxGroupFlags, read = MIN(flagWords.count, max);
    uint32_t bits = 0;
    BOOL unknown = NO;
    for (NSUInteger i = 0; i < flagWords.count; i++) {
        UDConfigToken *flagWord = flagWords[i];
        if (i == max) {
            [effect print:[NSString stringWithFormat:@"%@: only its first %lu flags are read", pair.name.text, (unsigned long)max]
                       at:flagWord];
            break;
        }
        UDEffectWord *word = [UDEffectDialect word:flagWord.text in:effect.dialect.groupFlags];
        if (word != nil) {
            bits |= word.value;
        } else {
            unknown = YES;
            [effect print:[NSString stringWithFormat:@"%@: '%@' is not one of its flags", pair.name.text, flagWord.text] at:flagWord];
        }
    }
    // single player drops them all for one unknown; multiplayer only when it read four
    BOOL dropped = unknown && (!effect.dialect.isMultiplayer || read >= max);
    if (dropped) {
        [effect print:[NSString stringWithFormat:@"%@: an unknown flag makes the game drop all of this group's flags", pair.name.text]
                   at:pair.name];
        return;
    }
    _flags |= bits << shift;
}

- (void)readPair:(UDGPValue *)pair for:(UDEffectTemplate *)effect {
    UDEffectDialect *dialect = effect.dialect;
    UDEffectWord *key = [UDEffectDialect word:pair.name.text in:dialect.primitiveKeys];
    if (key == nil) {
        [effect print:[NSString stringWithFormat:@"unknown primitive key '%@'", pair.name.text] at:pair.name];
        return;
    }
    switch (key.read) {
        case UDEffectReadRange:
        case UDEffectReadWind: {
            UDFxRange *range = [self rangeOfField:key.field];
            if (range) [self readRange:range of:pair for:effect];
            break;
        }
        case UDEffectReadElasticity:
            if ([self readRange:&_elasticity of:pair for:effect] && dialect.elasticityAppliesPhysics) _flags |= UDFxApplyPhysics;
            break;
        case UDEffectReadVector: {
            UDFxRange *axes[3];
            if ([self axes:axes ofField:key.field]) [self readVector:axes of:pair for:effect];
            break;
        }
        case UDEffectReadBox: {
            float corner[3];
            if ([self readCorner:corner of:pair for:effect]) {
                if (key.field == UDEffectFieldMin) { _minX = corner[0]; _minY = corner[1]; _minZ = corner[2]; }
                else { _maxX = corner[0]; _maxY = corner[1]; _maxZ = corner[2]; }
                _flags |= UDFxUseBBox | UDFxApplyPhysics;
            }
            break;
        }
        case UDEffectReadCullRange:
            if (dialect.readsCullRange && pair.topValue != nil) {
                int distance = UDWholeNumber(pair.topValue);
                _cullRange = (int)MIN((long long)distance * distance, (long long)INT_MAX);
            }
            break;
        case UDEffectReadFlags: {
            BOOL spawn = key.field == UDEffectFieldSpawnFlags;
            [self readFlags:pair into:spawn ? &_spawnFlags : &_flags words:spawn ? dialect.spawnFlags : dialect.flags
                     others:spawn ? dialect.otherDialect.spawnFlags : dialect.otherDialect.flags for:effect];
            break;
        }
        case UDEffectReadMedia: {
            NSArray<UDConfigToken *> *names = UDNamesOf(pair);
            if (names.count == 0) {
                [effect print:[NSString stringWithFormat:@"%@ lists nothing", pair.name.text] at:pair.name];
                break;
            }
            for (UDConfigToken *name in names) {
                [[self namesOfField:key.field] addObject:name.text];
                [_mutableMedia addObject:name.text];
            }
            if (key.field == UDEffectFieldModels) _flags |= UDFxAttachedModel;
            break;
        }
        case UDEffectReadEffects: {
            NSArray<UDConfigToken *> *names = UDNamesOf(pair);
            if (names.count == 0) {
                [effect print:[NSString stringWithFormat:@"%@ lists nothing", pair.name.text] at:pair.name];
                break;
            }
            BOOL all = YES;
            for (UDConfigToken *name in names) {
                if (![effect findsEffectNamed:name.text of:pair at:name]) {
                    all = NO;
                    break;
                }
                [[self namesOfField:key.field] addObject:name.text];
            }
            if (!all) break;
            if (key.field == UDEffectFieldImpactFx) _flags |= UDFxImpactRunsFx | UDFxApplyPhysics;
            else if (key.field == UDEffectFieldDeathFx) _flags |= UDFxDeathRunsFx;
            else if (key.field == UDEffectFieldEmitterFx) _flags |= UDFxEmitFx;
            break;
        }
        case UDEffectReadMaterialImpact: {
            UDEffectWord *impact = pair.topValue ? [UDEffectDialect word:pair.topValue in:dialect.materialImpacts] : nil;
            _materialImpact = impact ? (int)impact.value : 0;
            if (impact == nil) {
                [effect print:[NSString stringWithFormat:@"materialImpact: '%@' is not a material impact (only shellsound)",
                               pair.topValue ?: @""] at:pair.values.firstObject ?: pair.name];
            }
            break;
        }
        case UDEffectReadName:
            _name = pair.topValue ?: @"";
            break;
        default:
            break;
    }
}

- (void)readValueGroup:(UDGPGroup *)group for:(UDEffectTemplate *)effect {
    UDEffectDialect *dialect = effect.dialect;
    UDEffectWord *word = group.name.text ? [UDEffectDialect word:group.name.text in:dialect.primitiveGroups] : nil;
    UDFxRange *start[3] = { NULL, NULL, NULL }, *end[3] = { NULL, NULL, NULL }, *parm = NULL;
    if (word == nil || ![self start:start end:end parm:&parm ofGroup:word.canonicalName]) {
        [effect print:[NSString stringWithFormat:@"unknown value group '%@' in a primitive", group.name.text] at:group.name];
        return;
    }
    BOOL rgb = [word.canonicalName isEqualToString:@"rgb"];
    for (UDGPValue *pair in group.pairs) {
        UDEffectWord *key = [UDEffectDialect word:pair.name.text in:dialect.groupKeys];
        if (key == nil) {
            [effect print:[NSString stringWithFormat:@"unknown key '%@' in a %@ group", pair.name.text, word.canonicalName] at:pair.name];
            continue;
        }
        switch (key.read) {
            case UDEffectReadRgbOrRange: {
                UDFxRange **into = [key.canonicalName isEqualToString:@"start"] ? start : end;
                if (rgb) [self readVector:into of:pair for:effect];
                else [self readRange:into[0] of:pair for:effect];
                break;
            }
            case UDEffectReadRange:
                [self readRange:parm of:pair for:effect];
                break;
            case UDEffectReadGroupFlags:
                [self readGroupFlags:pair shift:word.value for:effect];
                break;
            default:
                break;
        }
    }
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
    [UDConfigProblem sortStably:problems];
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

/// A value the game turns down, keeping what it had: at its first value.
- (void)ignored:(UDGPValue *)pair because:(NSString *)why {
    UDConfigToken *at = pair.values.firstObject ?: pair.name;
    [self print:[NSString stringWithFormat:@"%@: '%@' %@, so the game keeps what it had", pair.name.text, pair.topValue ?: @"", why]
             at:at];
}

+ (instancetype)templateOfTopLevel:(UDGPGroup *)top dialect:(UDEffectDialect *)dialect files:(id<UDEffectFiles>)files {
    UDEffectTemplate *effect = [[self alloc] init];
    effect.dialect = dialect;
    effect.files = files;
    effect.mutablePrimitives = [NSMutableArray array];
    effect.effectProblems = [NSMutableArray array];
    effect.groupProblems = [NSMapTable strongToStrongObjectsMapTable];
    effect.topLevel = top;
    [effect readEffect:top changedGroups:nil];
    return effect;
}

- (void)updateWithChangedGroups:(NSArray<UDGPGroup *> *)changed {
    [self readEffect:_topLevel changedGroups:changed];
}

- (void)followEdit:(UDTextEdit *)edit {
    for (UDConfigProblem *problem in _effectProblems) [problem followEdit:edit];
    for (UDGPGroup *group in _groupProblems) {
        for (UDConfigProblem *problem in [_groupProblems objectForKey:group]) [problem followEdit:edit];
    }
}

- (BOOL)findsEffectNamed:(NSString *)name of:(UDGPValue *)pair at:(UDConfigToken *)token {
    NSString *path = [_dialect pathOfEffectNamed:name];
    if (_files == nil || [_foundPaths containsObject:path]) return YES;
    long length = [_files lengthOfEffectFileAtPath:path];
    NSUInteger max = _dialect.maxFileLength;
    if (length < 0) {
        [self print:[NSString stringWithFormat:_dialect.loadFailedFormat, path] at:token];
    } else if (length == 0) {
        [self print:[NSString stringWithFormat:@"the effect file %@ is empty", path] at:token];
    } else if (max > 0 && (NSUInteger)length >= max) {
        [self print:[NSString stringWithFormat:@"multiplayer cannot load %@: an effect file must be under %lu bytes", path,
                     (unsigned long)max] at:token];
    } else {
        [_foundPaths addObject:path];
        return YES;
    }
    NSString *key = pair.name.text;
    BOOL plays = [[UDEffectDialect word:key in:_dialect.primitiveKeys].canonicalName isEqualToString:@"playfx"];
    [self print:[NSString stringWithFormat:plays ? @"%@ stops at this missing effect: the effects after it are not read"
                 : @"%@ stops at this missing effect: the effects after it are not read and its flags are not set", key]
             at:token];
    return NO;
}

/// The effect read from @a top: its repeat delay, its primitives (those of
/// groups not in @a changed kept as they were; all read when it is nil).
- (void)readEffect:(UDGPGroup *)top changedGroups:(nullable NSArray<UDGPGroup *> *)changed {
    UDGPValue *first = top.pairs.firstObject;
    _repeatDelay = first && [first.name.text caseInsensitiveCompare:@"repeatDelay"] == NSOrderedSame ? UDWholeNumber(first.topValue) : 0;
    [_effectProblems removeAllObjects];
    _foundPaths = [NSMutableSet set];
    NSMapTable<UDGPGroup *, UDPrimitiveTemplate *> *oldPrimitives = _primitivesByGroup;
    NSMapTable<UDGPGroup *, NSMutableArray<UDConfigProblem *> *> *oldProblems = _groupProblems;
    _primitivesByGroup = [NSMapTable strongToStrongObjectsMapTable];
    _groupProblems = [NSMapTable strongToStrongObjectsMapTable];
    [_mutablePrimitives removeAllObjects];
    for (UDGPGroup *group in top.subGroups) {
        UDEffectWord *type = group.name.text ? [UDEffectDialect word:group.name.text in:_dialect.primitiveTypes] : nil;
        if (type == nil) continue;
        UDPrimitiveTemplate *primitive = changed ? [oldPrimitives objectForKey:group] : nil;
        NSMutableArray<UDConfigProblem *> *problems = [oldProblems objectForKey:group];
        if (primitive == nil || problems == nil || primitive.type != (UDEffectPrimitiveType)type.value
            || [changed indexOfObjectIdenticalTo:group] != NSNotFound) {
            problems = [NSMutableArray array];
            primitive = [[UDPrimitiveTemplate alloc] initWithGroup:group type:(UDEffectPrimitiveType)type.value dialect:_dialect];
            _printing = problems;
            [primitive readFor:self];
            _printing = nil;
        }
        [_primitivesByGroup setObject:primitive forKey:group];
        [_groupProblems setObject:problems forKey:group];
        if (_mutablePrimitives.count < (NSUInteger)UDFxLimitMaxPrimitives) {
            [_mutablePrimitives addObject:primitive];
        } else {
            [self print:[NSString stringWithFormat:@"only the first %d primitives are made; this one is left out", UDFxLimitMaxPrimitives]
                     at:group.name];
        }
    }
}


@end
