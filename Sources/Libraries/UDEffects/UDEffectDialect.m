/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectDialect.m — the words of Jedi Academy's effect files in each game,
 * built from the data compiled in (UDEffectWords.inc, from Data/effects.json;
 * docs/specs/jka/effects.md), and what a place or a group takes.
 */

#import "UDEffectDialect.h"
#import "UDEffectData.h"
#import "UDGenericParser2.h"
#import "UDTextEdit.h"
#include <math.h>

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

- (NSString *)standInNumberAtPart:(NSUInteger)part ofValue:(NSString *)value inGroup:(NSString *)group {
    NSArray<NSString *> *numbers = [self numbersOfValue:value inGroup:group];
    NSUInteger required = [self requiredNumberCountInGroup:group];
    if (part >= numbers.count || part < required || required == 0) return nil;
    NSString *least = numbers[(part - required) % required];
    return least.length > 0 ? least : nil;
}

- (BOOL)valueOf:(NSString *)value withNumber:(NSString *)number atPart:(NSUInteger)part inGroup:(NSString *)group
        written:(NSString **)written problem:(NSString **)problem {
    if (number.length > 0 && !UDConfigIsFloat(number)) {
        if (problem) *problem = [NSString stringWithFormat:@"\u201C%@\u201D is not a number.", number];
        return NO;
    }
    NSMutableArray<NSString *> *numbers = [[self numbersOfValue:value inGroup:group] mutableCopy];
    if (part >= numbers.count) {
        if (problem) *problem = [NSString stringWithFormat:@"%@ has no such number.", self.name];
        return NO;
    }
    numbers[part] = number;
    *written = [self valueOfNumbers:numbers inGroup:group];
    return YES;
}

- (BOOL)color:(float *)rgb atPart:(NSUInteger)part ofValue:(NSString *)value inGroup:(NSString *)group {
    NSArray<NSString *> *numbers = [self numbersOfValue:value inGroup:group];
    if (numbers.count < 6) return NO;
    NSUInteger at = part == 1 && numbers[3].length > 0 ? 3 : 0;
    // a colour not written is white (the template's default)
    for (NSUInteger i = 0; i < 3; i++) rgb[i] = numbers[at + i].length > 0 ? numbers[at + i].floatValue : 1;
    return YES;
}

- (NSString *)valueOf:(NSString *)value withColor:(const float *)rgb atPart:(NSUInteger)part inGroup:(NSString *)group {
    NSMutableArray<NSString *> *numbers = [[self numbersOfValue:value inGroup:group] mutableCopy];
    if (numbers.count < 6) return nil;
    // the least a colour, the greatest the least's when it is not written
    for (NSUInteger i = 0; i < 3; i++) {
        if (numbers[i].length == 0) numbers[i] = @"1";
        if (numbers[3 + i].length == 0) numbers[3 + i] = numbers[i];
    }
    NSUInteger at = part == 1 ? 3 : 0;
    for (NSUInteger i = 0; i < 3; i++) numbers[at + i] = UDNumberText(roundf(rgb[i] * 1000) / 1000 + 0.0f);
    // one colour, not a range of one: written as three
    BOOL same = [[numbers subarrayWithRange:NSMakeRange(0, 3)] isEqualToArray:[numbers subarrayWithRange:NSMakeRange(3, 3)]];
    if (same) for (NSUInteger i = 3; i < 6; i++) numbers[i] = @"";
    return [self valueOfNumbers:numbers inGroup:group];
}
@end

#include "UDEffectWords.inc"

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
        word.read = rows[i].read;
        word.field = rows[i].field;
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

@interface UDEffectKnownWord ()
@property (nonatomic, readwrite) UDEffectWord *word;
@property (nonatomic) NSMutableArray<UDEffectDialect *> *knownBy;
@end

@implementation UDEffectKnownWord

- (NSArray<UDEffectDialect *> *)dialects {
    return [self.knownBy copy];
}

- (NSString *)documentation {
    NSString *summary = self.word.summary;
    if (self.knownBy.count == 1) {
        summary = [NSString stringWithFormat:@"%@\n\n%@ only.", summary, self.knownBy[0].displayName];
    }
    return summary;
}

@end

@implementation UDEffectDialect

+ (instancetype)dialectOfGame:(int)game {
    UDEffectDialect *dialect = [[self alloc] init];
    dialect.multiplayer = game == UDEffectGameMP;
    dialect.displayName = game == UDEffectGameMP ? @"Multiplayer" : @"Single player";
    dialect.topLevelKeys = UD_WORDS(UDEffectTopLevelRows, game);
    dialect.primitiveTypes = UD_WORDS(UDEffectTypeRows, game);
    dialect.primitiveKeys = UD_WORDS(UDEffectKeyRows, game);
    dialect.primitiveGroups = UD_WORDS(UDEffectGroupRows, game);
    dialect.groupKeys = UD_WORDS(UDEffectGroupKeyRows, game);
    dialect.flags = UD_WORDS(UDEffectFlagRows, game);
    dialect.spawnFlags = UD_WORDS(UDEffectSpawnFlagRows, game);
    dialect.groupFlags = UD_WORDS(UDEffectGroupFlagRows, game);
    dialect.materialImpacts = UD_WORDS(UDEffectMaterialImpactRows, game);
    return dialect;
}

+ (instancetype)singlePlayer {
    static UDEffectDialect *dialect;
    if (!dialect) dialect = [self dialectOfGame:UDEffectGameSP];
    return dialect;
}

+ (instancetype)multiplayer {
    static UDEffectDialect *dialect;
    if (!dialect) dialect = [self dialectOfGame:UDEffectGameMP];
    return dialect;
}

+ (NSArray<UDEffectDialect *> *)allDialects {
    return @[ [self singlePlayer], [self multiplayer] ];
}

- (UDEffectDialect *)otherDialect {
    return _multiplayer ? [UDEffectDialect singlePlayer] : [UDEffectDialect multiplayer];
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

- (NSArray<UDEffectWord *> *)flagWordsOfKey:(NSString *)key inValueGroup:(NSString *)groupName {
    if (groupName != nil) return self.groupFlags;
    if ([key caseInsensitiveCompare:@"spawnFlags"] == NSOrderedSame) return self.spawnFlags;
    if ([key caseInsensitiveCompare:@"materialImpact"] == NSOrderedSame) return self.materialImpacts;
    return self.flags;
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
    // every type: its count and delay, where it is made (orgOnSphere's and
    // orgOnCylinder's radius and height), its flags
    NSMutableArray<NSString *> *keys = [NSMutableArray arrayWithArray:@[ @"name", @"count", @"delay", @"origin", @"radius",
                                                                       @"height", @"flags", @"spawnFlags" ]];
    if (self.readsCullRange) [keys addObject:@"cullrange"];
    BOOL moves = type == UDEffectPrimitiveParticle || type == UDEffectPrimitiveOrientedParticle
              || type == UDEffectPrimitiveTail || type == UDEffectPrimitiveEmitter;
    BOOL flash = type == UDEffectPrimitiveScreenFlash;
    // what each type is made with (docs/specs/jka/effects.md, section e)
    if (type != UDEffectPrimitiveSound && type != UDEffectPrimitiveFxRunner && type != UDEffectPrimitiveDecal) [keys addObject:@"life"];
    if (moves) {
        // the moving types: their motion, their box, their bounce, what
        // they play dying and hitting
        [keys addObjectsFromArray:@[ @"velocity", @"acceleration", @"gravity", @"min", @"max", @"bounce", @"deathfx", @"impactfx" ]];
        if (self.isMultiplayer) [keys addObjectsFromArray:@[ @"wind", @"materialImpact" ]];
    }
    if (type == UDEffectPrimitiveLine || type == UDEffectPrimitiveElectricity) [keys addObject:@"origin2"];
    // a line's or bolt's end traced: traceImpactFx plays its impactfx there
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
    // a shader: not a light's, nor those that play or shake, nor an
    // emitter's (its media are its models)
    if (type != UDEffectPrimitiveSound && type != UDEffectPrimitiveFxRunner && type != UDEffectPrimitiveCameraShake
        && type != UDEffectPrimitiveEmitter && type != UDEffectPrimitiveLight) {
        [keys addObject:@"shaders"];
    }
    // the value groups: rgb for all but those three; the others as each type uses them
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
    return _multiplayer ? UDFxDefaultElasticityMP : UDFxDefaultElasticitySP;
}

- (NSUInteger)maxFileLength {
    return _multiplayer ? (NSUInteger)UDFxLimitMpMaxFileBytes : 0;
}

- (NSString *)loadFailedFormat {
    return @"there is no effect file %@";
}

- (UDEffectNamesKind)namesKindOfKey:(NSString *)key {
    NSString *canonical = [UDEffectDialect word:key in:self.primitiveKeys].canonicalName ?: key;
    if ([canonical isEqualToString:@"shaders"]) return UDEffectNamesShaders;
    if ([canonical isEqualToString:@"models"]) return UDEffectNamesModels;
    if ([canonical isEqualToString:@"sounds"]) return UDEffectNamesSounds;
    return UDEffectNamesEffects;
}

+ (NSString *)origin:(NSString *)value movedBy:(const float *)change {
    NSMutableArray<NSNumber *> *numbers = [NSMutableArray array];
    for (NSString *part in [value ?: @"" componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]) {
        if (part.length > 0) [numbers addObject:@(part.floatValue)];
    }
    NSUInteger count = numbers.count >= 6 ? 6 : 3;
    while (numbers.count < count) [numbers addObject:@0];
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    for (NSUInteger i = 0; i < count; i++) {
        float moved = numbers[i].floatValue + change[i % 3];
        [values addObject:UDNumberText(roundf(moved * 10) / 10 + 0.0f)];       // + 0: no "-0"
    }
    return [values componentsJoinedByString:@" "];
}

- (NSString *)pathOfEffectNamed:(NSString *)name {
    if (!_multiplayer) {
        // the extension off (a dot after the last slash, and what follows), then always the folder
        NSRange slash = [name rangeOfString:@"/" options:NSBackwardsSearch];
        NSUInteger from = slash.location == NSNotFound ? 0 : NSMaxRange(slash);
        NSRange dot = [name rangeOfString:@"." options:NSBackwardsSearch range:NSMakeRange(from, name.length - from)];
        NSString *bare = dot.location == NSNotFound ? name : [name substringToIndex:dot.location];
        return [NSString stringWithFormat:@"%@%@%@", UDFxEffectsFolder, bare, UDFxEffectsExtension];
    }
    // the extension added when there is no dot at all; the folder unless it starts the name already
    NSString *path = [name rangeOfString:@"."].location == NSNotFound ? [name stringByAppendingString:UDFxEffectsExtension] : name;
    if (![path hasPrefix:UDFxEffectsMPPrefix]) path = [UDFxEffectsFolder stringByAppendingString:path];
    return path;
}

+ (NSArray<NSString *> *)pathsOfEffectNamed:(NSString *)name {
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    for (UDEffectDialect *dialect in [self allDialects]) {
        NSString *path = [dialect pathOfEffectNamed:name];
        if (![paths containsObject:path]) [paths addObject:path];
    }
    return paths;
}

+ (BOOL)namesEffectsAt:(UDGPPlace *)place {
    for (UDEffectDialect *dialect in [self allDialects]) {
        if ([dialect namesEffectsAt:place]) return YES;
    }
    return NO;
}

+ (NSString *)effectsFolder {
    return UDFxEffectsMPPrefix;
}

+ (NSString *)effectFileExtension {
    return UDFxEffectsExtension;
}

+ (BOOL)isEffectPath:(NSString *)path {
    return [path.pathExtension caseInsensitiveCompare:[UDFxEffectsExtension substringFromIndex:1]] == NSOrderedSame;
}

+ (NSString *)effectNameOfPath:(NSString *)path {
    NSString *name = [path.lowercaseString hasPrefix:UDFxEffectsFolder] ? [path substringFromIndex:UDFxEffectsFolder.length] : path;
    name = name.stringByDeletingPathExtension;
    return name.length ? name : nil;
}

+ (NSArray<UDEffectKnownWord *> *)knownWordsAt:(UDGPPlace *)place {
    NSMutableArray<UDEffectKnownWord *> *words = [NSMutableArray array];
    NSMutableDictionary<NSString *, UDEffectKnownWord *> *seen = [NSMutableDictionary dictionary];
    for (UDEffectDialect *dialect in [UDEffectDialect allDialects]) {
        for (UDEffectWord *word in [dialect wordsAt:place]) {
            NSString *key = word.name.lowercaseString;
            UDEffectKnownWord *known = seen[key];
            if (known == nil) {
                known = [[UDEffectKnownWord alloc] init];
                known.word = word;
                known.knownBy = [NSMutableArray array];
                seen[key] = known;
                [words addObject:known];
            }
            [known.knownBy addObject:dialect];
        }
    }
    return words;
}

@end
