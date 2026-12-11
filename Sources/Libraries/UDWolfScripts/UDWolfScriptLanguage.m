/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfScriptLanguage.m
 */

#import "UDWolfScriptLanguage.h"
#import "UDWolfSoundScripts.h"
#import "UDWolfScriptTables.inc"

#pragma mark - Params

static const struct { const char *name; UDWolfScriptParamKind kind; NSString *__unsafe_unretained description; } UDWolfParamKinds[] = {
    { "word", UDWolfScriptParamWord, @"one of its words" },
    { "int", UDWolfScriptParamInt, @"a whole number" },
    { "float", UDWolfScriptParamFloat, @"a number" },
    { "duration", UDWolfScriptParamDuration, @"milliseconds" },
    { "text", UDWolfScriptParamText, @"text" },
    { "tag", UDWolfScriptParamTag, @"a tag of the parent's model" },
    { "accum", UDWolfScriptParamAccum, @"an accum buffer, 0 to 7" },
    { "cvar", UDWolfScriptParamCvar, @"a cvar's name" },
    { "any", UDWolfScriptParamAny, @"a value" },
    { "marker", UDWolfScriptParamMarker, @"an entity's targetname" },
    { "cast", UDWolfScriptParamCast, @"an AI character's ainame (case counts)" },
    { "target", UDWolfScriptParamTarget, @"an entity's targetname, else an AI character's ainame" },
    { "scripted", UDWolfScriptParamScripted, @"an AI character's ainame, else an entity's scriptname" },
    { "attached", UDWolfScriptParamAttached, @"an entity's targetname, else its scriptname" },
    { "trigger", UDWolfScriptParamTrigger, @"the name of one of its trigger events" },
    { "item", UDWolfScriptParamItem, @"an item's classname or pickup name" },
    { "sound", UDWolfScriptParamSound, @"a sound script's name, or a .wav file" },
    { "music", UDWolfScriptParamMusic, @"a sound file" },
    { "camera", UDWolfScriptParamCamera, @"a camera path: cameras/<name>.camera" },
    { "animation", UDWolfScriptParamAnimation, @"an animation of the character's model" },
    { "animvalue", UDWolfScriptParamAnimValue, @"one of the condition's values" },
    { "map", UDWolfScriptParamMap, @"a map: maps/<name>.bsp" },
    { "scriptfile", UDWolfScriptParamScriptFile, @"a map's scripts: maps/<name>.ai, .script" },
    { "shader", UDWolfScriptParamShader, @"a shader's name" },
    { "attribute", UDWolfScriptParamAttribute, @"an AI attribute" },
};

static BOOL UDLooksNumeric(NSString *token);
static BOOL UDTokenFits(NSString *token, UDWolfScriptParam *param);

@interface UDWolfScriptParam ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite) UDWolfScriptParamKind kind;
@property (nonatomic, readwrite) NSArray<NSString *> *words;
@property (nonatomic, readwrite, copy, nullable) NSString *summary;
@property (nonatomic, readwrite, getter=isOptional) BOOL optional;
@property (nonatomic, readwrite, getter=isRest) BOOL rest;
@property (nonatomic, readwrite, getter=isAnywhere) BOOL anywhere;
@property (nonatomic, readwrite, copy, nullable) NSString *missingMessage;
@property (nonatomic, readwrite) BOOL missingIsFatal;
@property (nonatomic, readwrite, copy, nullable) NSString *unknownMessage;
@property (nonatomic, readwrite) BOOL unknownIsFatal;
@property (nonatomic, readwrite, getter=isIgnoredWhenUnknown) BOOL ignoredWhenUnknown;
@property (nonatomic, readwrite, nullable) NSNumber *minimum;
@property (nonatomic, readwrite, nullable) NSNumber *maximum;
@property (nonatomic, readwrite, copy, nullable) NSString *classname;
@property (nonatomic, readwrite, copy) NSString *kindDescription;
/// The action it is of (aiscriptname's file is an .ai, entityscriptname's a .script).
@property (nonatomic, copy) NSString *actionName;
@end

@implementation UDWolfScriptParam

- (BOOL)isNumeric {
    switch (self.kind) {
        case UDWolfScriptParamInt:
        case UDWolfScriptParamFloat:
        case UDWolfScriptParamDuration:
        case UDWolfScriptParamAccum:
            return YES;
        default:
            return NO;
    }
}

- (BOOL)hasWord:(NSString *)token {
    for (NSString *word in self.words) {
        if ([word caseInsensitiveCompare:token] == NSOrderedSame) return YES;
    }
    return NO;
}

- (BOOL)canBe:(NSString *)token {
    return UDTokenFits(token, self);
}

+ (BOOL)tokenIsNumber:(NSString *)token {
    return UDLooksNumeric(token);
}

- (NSString *)description {
    return [NSString stringWithFormat:self.optional ? @"[%@]" : @"<%@>", self.name];
}

#pragma mark What it names

- (BOOL)namesCharacter {
    // AICast_FindEntityForName: a cast's; a target's after G_Find's
    // targetname, a scripted's before G_Find's scriptname
    UDWolfScriptParamKind kind = self.kind;
    return kind == UDWolfScriptParamCast || kind == UDWolfScriptParamTarget || kind == UDWolfScriptParamScripted;
}

- (NSArray<NSString *> *)entityFields {
    switch (self.kind) {
        case UDWolfScriptParamMarker:
        case UDWolfScriptParamTarget:
            return @[ @"targetname" ];
        case UDWolfScriptParamScripted:
            return @[ @"scriptname" ];
        case UDWolfScriptParamAttached:
            return @[ @"targetname", @"scriptname" ];
        default:
            return @[];
    }
}

- (BOOL)namesBlock {
    UDWolfScriptParamKind kind = self.kind;
    return kind == UDWolfScriptParamCast || kind == UDWolfScriptParamTarget || kind == UDWolfScriptParamScripted
        || kind == UDWolfScriptParamAttached;
}

/// The extension of the map's script a scriptfile param names.
- (NSString *)scriptFileExtension {
    return [self.actionName isEqualToString:@"aiscriptname"] ? @"ai" : @"script";
}

- (NSArray<NSString *> *)pathsOfValue:(NSString *)value {
    switch (self.kind) {
        case UDWolfScriptParamSound:
            return [UDWolfSoundScripts nameIsFile:value] ? @[ value ] : @[];
        case UDWolfScriptParamMusic:
            return [UDWolfSoundScripts pathsOfSoundFile:value];
        case UDWolfScriptParamCamera:
            // CG_StartCamera: cameras/<name, its extension stripped>.camera
            return @[ [NSString stringWithFormat:@"cameras/%@.camera", value.stringByDeletingPathExtension] ];
        case UDWolfScriptParamMap:
            return @[ [NSString stringWithFormat:@"maps/%@.bsp", value] ];
        case UDWolfScriptParamScriptFile:
            return @[ [NSString stringWithFormat:@"maps/%@.%@", value, self.scriptFileExtension] ];
        default:
            return @[];
    }
}

- (NSString *)filesFolder {
    switch (self.kind) {
        case UDWolfScriptParamMusic: return @"sound/music";
        case UDWolfScriptParamCamera: return @"cameras";
        case UDWolfScriptParamMap:
        case UDWolfScriptParamScriptFile: return @"maps";
        default: return nil;
    }
}

- (NSArray<NSString *> *)filesExtensions {
    switch (self.kind) {
        case UDWolfScriptParamMusic: return @[ @"" ];
        case UDWolfScriptParamCamera: return @[ @".camera" ];
        case UDWolfScriptParamMap: return @[ @".bsp" ];
        case UDWolfScriptParamScriptFile: return @[ [@"." stringByAppendingString:self.scriptFileExtension] ];
        default: return @[];
    }
}

- (NSString *)valueOfFile:(NSString *)path {
    if (self.kind == UDWolfScriptParamMusic) return path;
    return path.lastPathComponent.stringByDeletingPathExtension;
}

@end

/// Whether @a token can be read as a number (atoi, atof: a sign, a digit, a point).
static BOOL UDLooksNumeric(NSString *token) {
    if (token.length == 0) return NO;
    unichar c = [token characterAtIndex:0];
    if ((c == '-' || c == '+' || c == '.') && token.length > 1) c = [token characterAtIndex:1];
    return c >= '0' && c <= '9';
}

/// Whether @a token can be @a param: a number for a number's param, one of
/// a word param's words; anything for another.
static BOOL UDTokenFits(NSString *token, UDWolfScriptParam *param) {
    if ([param hasWord:token]) return YES;
    if (param.numeric) return UDLooksNumeric(token);
    if (param.kind == UDWolfScriptParamWord) return param.words.count == 0;
    return YES;
}

/// A table's param rows of @a action, in order.
static NSArray<UDWolfScriptParam *> *UDParamsOf(NSString *action, const UDWolfParamRow *rows, size_t count) {
    NSMutableArray<UDWolfScriptParam *> *params = [NSMutableArray array];
    for (size_t i = 0; i < count; i++) {
        const UDWolfParamRow *row = &rows[i];
        if (![row->action isEqualToString:action]) continue;
        UDWolfScriptParam *param = [[UDWolfScriptParam alloc] init];
        param.name = row->name;
        param.actionName = action;
        for (size_t k = 0; k < sizeof UDWolfParamKinds / sizeof UDWolfParamKinds[0]; k++) {
            if (strcmp(row->kind.UTF8String, UDWolfParamKinds[k].name) == 0) {
                param.kind = UDWolfParamKinds[k].kind;
                param.kindDescription = UDWolfParamKinds[k].description;
            }
        }
        param.words = row->words.length ? [row->words componentsSeparatedByString:@"|"] : @[];
        param.summary = row->note;
        param.optional = row->optional;
        param.rest = row->rest;
        param.anywhere = row->anywhere;
        param.missingMessage = row->missing;
        param.missingIsFatal = row->missingFatal;
        param.unknownMessage = row->unknown;
        param.unknownIsFatal = row->unknownFatal;
        param.ignoredWhenUnknown = row->ignored;
        param.minimum = row->hasMinimum ? @(row->minimum) : nil;
        param.maximum = row->hasMaximum ? @(row->maximum) : nil;
        param.classname = row->classname;
        [params addObject:param];
    }
    return params;
}

@interface UDWolfScriptWord ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite, copy, nullable) NSString *syntax;
@property (nonatomic, readwrite, copy, nullable) NSString *summary;
@property (nonatomic, readwrite) NSInteger index;
@property (nonatomic, readwrite) NSArray<UDWolfScriptParam *> *params;
@property (nonatomic, readwrite, copy, nullable) NSString *failure;
@end

@implementation UDWolfScriptWord

- (NSString *)description {
    return self.syntax ?: self.name;
}

- (NSArray *)paramsOfTokens:(NSArray<NSString *> *)tokens {
    NSMutableArray *result = [NSMutableArray arrayWithCapacity:tokens.count];
    for (NSUInteger i = 0; i < tokens.count; i++) [result addObject:[NSNull null]];
    // the words found anywhere after the first token (strstr( params, " nostop" ))
    NSMutableIndexSet *placed = [NSMutableIndexSet indexSet];
    for (UDWolfScriptParam *param in self.params) {
        if (!param.anywhere) continue;
        for (NSUInteger i = 1; i < tokens.count; i++) {
            if ([param hasWord:tokens[i]]) {
                result[i] = param;
                [placed addIndex:i];
            }
        }
    }
    // the others in their order, an optional one passed over for a token that cannot be it
    NSUInteger p = 0;
    for (NSUInteger i = 0; i < tokens.count; i++) {
        if ([placed containsIndex:i]) continue;
        while (p < self.params.count && self.params[p].anywhere) p++;
        while (p < self.params.count && self.params[p].optional && !self.params[p].anywhere
               && !UDTokenFits(tokens[i], self.params[p])) {
            p++;
            while (p < self.params.count && self.params[p].anywhere) p++;
        }
        if (p >= self.params.count) break;
        UDWolfScriptParam *param = self.params[p];
        result[i] = param;
        // a rest param takes what is left: one value, or (a word param's) any number of words
        if (!param.rest) p++;
    }
    return result;
}

- (NSArray<UDWolfScriptParam *> *)paramsAfterTokens:(NSArray<NSString *> *)tokens {
    // where paramsOfTokens leaves off: the param it would give the next token
    NSArray *assigned = [self paramsOfTokens:tokens];
    NSUInteger p = 0;
    for (NSUInteger i = 0; i < assigned.count; i++) {
        UDWolfScriptParam *param = assigned[i];
        if (param == (id)[NSNull null] || param.anywhere) continue;
        NSUInteger at = [self.params indexOfObjectIdenticalTo:param];
        p = param.rest ? at : at + 1;
    }
    // a token past them all: nothing follows
    if (assigned.count && assigned.lastObject == (id)[NSNull null]) return @[];
    NSMutableArray<UDWolfScriptParam *> *next = [NSMutableArray array];
    // in order, an optional one perhaps passed over for the next
    for (; p < self.params.count; p++) {
        UDWolfScriptParam *param = self.params[p];
        if (param.anywhere) continue;
        [next addObject:param];
        if (!param.optional) break;
    }
    // a word found anywhere after the first token, not given yet
    for (UDWolfScriptParam *param in self.params) {
        if (param.anywhere && tokens.count > 0 && ![assigned containsObject:param]) [next addObject:param];
    }
    return next;
}

@end

@interface UDWolfItem ()
@property (nonatomic, readwrite, copy) NSString *classname;
@property (nonatomic, readwrite, copy) NSString *pickupName;
@property (nonatomic, readwrite, copy) NSString *type;
@end

@implementation UDWolfItem

- (NSString *)description {
    return self.pickupName.length ? [NSString stringWithFormat:@"%@ (%@)", self.classname, self.pickupName] : self.classname;
}

@end

/// A table's words, in its order; an action's with its params (from
/// @a params) and its failure (from @a fails).
static NSArray<UDWolfScriptWord *> *UDWordsOf(const UDWolfScriptRow *rows, size_t count,
                                              const UDWolfParamRow *_Nullable params, size_t paramCount,
                                              const UDWolfFailRow *_Nullable fails, size_t failCount) {
    NSMutableArray<UDWolfScriptWord *> *words = [NSMutableArray arrayWithCapacity:count];
    for (size_t i = 0; i < count; i++) {
        UDWolfScriptWord *word = [[UDWolfScriptWord alloc] init];
        word.name = rows[i].name;
        word.syntax = rows[i].syntax.length ? rows[i].syntax : nil;
        word.summary = rows[i].summary.length ? rows[i].summary : nil;
        word.index = (NSInteger)i;
        word.params = params ? UDParamsOf(word.name, params, paramCount) : @[];
        for (size_t f = 0; fails && f < failCount; f++) {
            if ([fails[f].action isEqualToString:word.name]) word.failure = fails[f].message;
        }
        [words addObject:word];
    }
    return words;
}

/// bg_itemlist's items.
static NSArray<UDWolfItem *> *UDItems(void) {
    static NSArray<UDWolfItem *> *items;
    if (items == nil) {
        NSMutableArray<UDWolfItem *> *list = [NSMutableArray array];
        for (size_t i = 0; i < UDWolfItemsCount; i++) {
            UDWolfItem *item = [[UDWolfItem alloc] init];
            item.classname = UDWolfItems[i].classname;
            item.pickupName = UDWolfItems[i].pickupName;
            item.type = UDWolfItems[i].type;
            [list addObject:item];
        }
        items = list;
    }
    return items;
}

/// The first of @a words named @a name, case ignored: the parsers' loops
/// over their tables (Q_strcasecmp).
static UDWolfScriptWord *UDWordNamed(NSArray<UDWolfScriptWord *> *words, NSString *name) {
    for (UDWolfScriptWord *word in words) {
        if ([word.name caseInsensitiveCompare:name] == NSOrderedSame) return word;
    }
    return nil;
}

@interface UDWolfScriptLanguage ()
@property (nonatomic, readwrite) UDWolfScriptKind kind;
@property (nonatomic, readwrite, getter=isMultiplayer) BOOL multiplayer;
@property (nonatomic, readwrite, copy) NSString *parserName;
@property (nonatomic, readwrite, copy) NSString *displayName;
@property (nonatomic, readwrite) NSArray<UDWolfScriptWord *> *events;
@property (nonatomic, readwrite) NSArray<UDWolfScriptWord *> *actions;
@property (nonatomic, readwrite) NSArray<NSString *> *attributes;
@property (nonatomic, readwrite) NSArray<NSString *> *states;
@property (nonatomic, readwrite) NSInteger stateChangeEvent;
@property (nonatomic, readwrite) NSUInteger maxParamsLength;
@end

@implementation UDWolfScriptLanguage

+ (instancetype)AIScripts {
    static UDWolfScriptLanguage *language;
    if (language == nil) {
        language = [[UDWolfScriptLanguage alloc] init];
        language.kind = UDWolfScriptKindAI;
        language.parserName = @"AICast_ScriptParse";
        language.displayName = @"AI script";
        language.events = UDWordsOf(UDAIEvents, UDAIEventsCount, NULL, 0, NULL, 0);
        language.actions = UDWordsOf(UDAIActions, UDAIActionsCount, UDAIParams, UDAIParamsCount, UDAIFails, UDAIFailsCount);
        language.maxParamsLength = 63;      // params[MAX_QPATH]
        language.attributes = [NSArray arrayWithObjects:UDAIAttributes count:UDAIAttributesCount];
        language.states = [NSArray arrayWithObjects:UDAnimStates count:UDAnimStatesCount];
        // "if ( eventNum == 13 ) { // statechange event, check params"
        language.stateChangeEvent = 13;
    }
    return language;
}

+ (instancetype)entityScriptsOfMultiplayer:(BOOL)multiplayer {
    static UDWolfScriptLanguage *languages[2];
    if (languages[0] == nil) {
        for (int mp = 0; mp < 2; mp++) {
            UDWolfScriptLanguage *language = [[UDWolfScriptLanguage alloc] init];
            language.kind = UDWolfScriptKindEntity;
            language.multiplayer = mp;
            language.parserName = @"G_Script_ScriptParse";
            language.displayName = mp ? @"multiplayer entity script" : @"entity script";
            language.events = mp ? UDWordsOf(UDEntityEventsMP, UDEntityEventsMPCount, NULL, 0, NULL, 0)
                                 : UDWordsOf(UDEntityEventsSP, UDEntityEventsSPCount, NULL, 0, NULL, 0);
            language.actions = mp ? UDWordsOf(UDEntityActionsMP, UDEntityActionsMPCount, UDEntityParamsMP, UDEntityParamsMPCount, NULL, 0)
                                  : UDWordsOf(UDEntityActionsSP, UDEntityActionsSPCount, UDEntityParamsSP, UDEntityParamsSPCount, NULL, 0);
            language.maxParamsLength = 1023;    // params[MAX_INFO_STRING]
            language.attributes = @[];
            language.states = @[];
            language.stateChangeEvent = -1;
            languages[mp] = language;
        }
    }
    return languages[multiplayer ? 1 : 0];
}

+ (instancetype)languageOfPath:(NSString *)path {
    NSString *extension = path.pathExtension.lowercaseString;
    if ([extension isEqualToString:@"ai"]) return [self AIScripts];
    if (![extension isEqualToString:@"script"]) return nil;
    NSArray<NSString *> *parts = path.lowercaseString.pathComponents;
    if (parts.count < 2 || ![parts.firstObject isEqualToString:@"maps"]) return nil;
    return [self entityScriptsOfMultiplayer:[parts.lastObject hasPrefix:@"mp_"]];
}

+ (NSArray<NSString *> *)triggeredScriptPathsOfPath:(NSString *)path {
    NSString *base = path.stringByDeletingPathExtension;
    NSString *other = [path.pathExtension caseInsensitiveCompare:@"ai"] == NSOrderedSame
        ? [base stringByAppendingPathExtension:@"script"] : [base stringByAppendingPathExtension:@"ai"];
    return @[ path, other ];
}

- (UDWolfScriptWord *)eventNamed:(NSString *)name {
    return UDWordNamed(self.events, name);
}

- (UDWolfScriptWord *)actionNamed:(NSString *)name {
    return UDWordNamed(self.actions, name);
}

- (NSArray<UDWolfItem *> *)items {
    return UDItems();
}

- (UDWolfItem *)itemNamed:(NSString *)name {
    // the actions' loop over bg_itemlist: Q_strcasecmp( name, classname ), then pickup_name
    for (UDWolfItem *item in UDItems()) {
        if ([item.classname caseInsensitiveCompare:name] == NSOrderedSame
            || (item.pickupName.length && [item.pickupName caseInsensitiveCompare:name] == NSOrderedSame)) return item;
    }
    return nil;
}

- (NSArray<NSString *> *)characterClasses {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (size_t i = 0; i < UDWolfCharactersCount; i++) [names addObject:UDWolfCharacters[i].classname];
    return names;
}

- (NSString *)defaultSkinOfCharacterClass:(NSString *)classname {
    for (size_t i = 0; i < UDWolfCharactersCount; i++) {
        if ([UDWolfCharacters[i].classname isEqualToString:classname]) return UDWolfCharacters[i].skin;
    }
    return nil;
}

- (NSArray<NSString *> *)animConditions {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (size_t i = 0; i < UDAnimConditionsCount; i++) [names addObject:UDAnimConditions[i].name];
    return names;
}

- (NSArray<NSString *> *)valuesOfAnimCondition:(NSString *)condition {
    for (size_t i = 0; i < UDAnimConditionsCount; i++) {
        if ([UDAnimConditions[i].name caseInsensitiveCompare:condition] == NSOrderedSame) {
            return UDAnimConditions[i].values ? [UDAnimConditions[i].values componentsSeparatedByString:@"|"] : nil;
        }
    }
    return nil;
}

- (int)maxEvents {
    return 64;      // MAX_SCRIPT_EVENTS, in ai_cast_script.c and g_script.c alike
}

- (int)maxStackItems {
    return 64;      // AICAST_MAX_SCRIPT_STACK_ITEMS (ai_cast.h), G_MAX_SCRIPT_STACK_ITEMS (g_local.h)
}

@end
