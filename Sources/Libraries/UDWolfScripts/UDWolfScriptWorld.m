/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfScriptWorld.m — what a script's actions find when they run, and
 * what the game says running them (iortcw's ai_cast_script_actions.c and
 * g_script_actions.c, as wolf-script-actions.json has their params);
 * BG_AnimParseAnimConfig (bg_animation.c) ported for the animations.
 */

#import "UDWolfScriptWorld.h"
#import "UDQShared.h"
#include <strings.h>

#pragma mark - wolfanim.cfg

static NSData *UDWolfBytes(NSString *text) {
    return [text dataUsingEncoding:NSUTF8StringEncoding] ?: [text dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES];
}

static NSString *UDWolfString(const char *bytes) {
    return [NSString stringWithUTF8String:bytes] ?: [[NSString alloc] initWithCString:bytes encoding:NSISOLatin1StringEncoding];
}


@interface UDWolfAnimationConfig ()
@property (nonatomic, readwrite) int version;
@property (nonatomic, readwrite) NSMutableArray<NSString *> *mutableNames;
/// Each name's first byte, by its name (the first of a name).
@property (nonatomic) NSMutableDictionary<NSString *, NSNumber *> *nameLocations;
@property (nonatomic, readwrite, copy, nullable) NSString *problem;
@end

@implementation UDWolfAnimationConfig

- (NSArray<NSString *> *)names {
    return self.mutableNames;
}

+ (NSString *)pathOfModel:(NSString *)model {
    return [NSString stringWithFormat:@"models/players/%@/wolfanim.cfg", model];
}

- (NSUInteger)locationOfAnimationNamed:(NSString *)name {
    NSNumber *location = self.nameLocations[name.lowercaseString];
    return location ? location.unsignedIntegerValue : NSNotFound;
}

+ (instancetype)configOfText:(NSData *)text {
    UDWolfAnimationConfig *config = [[UDWolfAnimationConfig alloc] init];
    config.mutableNames = [NSMutableArray array];
    config.nameLocations = [NSMutableDictionary dictionary];
    NSMutableData *terminated = [text mutableCopy];
    [terminated appendBytes:"" length:1];
    const char *text_p = terminated.bytes;
    char token[UD_MAX_TOKEN_CHARS];
    UDParseSession session;
    UD_COM_BeginParseSession(&session);

    // read optional parameters
    while ( 1 ) {
        UD_COM_Parse( &session, &text_p, token );
        if ( !token[0] ) {
            break;
        }
        if ( !strcasecmp( token, "footsteps" ) ) {
            UD_COM_Parse( &session, &text_p, token );
            if ( !token[0] ) {
                break;
            }
            if ( strcasecmp( token, "default" ) && strcasecmp( token, "normal" ) && strcasecmp( token, "boot" )
                 && strcasecmp( token, "flesh" ) && strcasecmp( token, "mech" ) && strcasecmp( token, "energy" ) ) {
                config.problem = [NSString stringWithFormat:@"Bad footsteps parm '%s'", token];
                return config;
            }
            continue;
        } else if ( !strcasecmp( token, "headoffset" ) ) {
            for ( int i = 0 ; i < 3 ; i++ ) {
                UD_COM_Parse( &session, &text_p, token );
                if ( !token[0] ) {
                    break;
                }
            }
            continue;
        } else if ( !strcasecmp( token, "sex" ) ) {
            UD_COM_Parse( &session, &text_p, token );
            if ( !token[0] ) {
                break;
            }
            continue;
        } else if ( !strcasecmp( token, "version" ) ) {
            UD_COM_Parse( &session, &text_p, token );
            if ( !token[0] ) {
                break;
            }
            config.version = atoi( token );
            continue;
        } else if ( !strcasecmp( token, "skeletal" ) ) {
            continue;
        }

        if ( config.version < 2 ) {
            // if it is a number, start parsing animations: an old model's are animStrings'
            if ( token[0] >= '0' && token[0] <= '9' ) {
                return config;
            }
        }

        // STARTANIMS marks the start of the animations
        if ( !strcasecmp( token, "STARTANIMS" ) ) {
            break;
        }
        config.problem = [NSString stringWithFormat:@"unknown token '%s'", token];
        return config;
    }
    if ( config.version < 2 ) {
        return config;
    }

    // read information for each frame: a name, then on its line firstFrame
    // numFrames loopFrames fps moveSpeed [animBlend [priority]]
    while ( 1 ) {
        UD_COM_Parse( &session, &text_p, token );
        if ( !token[0] ) {
            break;
        }
        if ( !strcasecmp( token, "ENDANIMS" ) ) {   // end of animations
            break;
        }
        char name[64];      // animation_t's name[MAX_QPATH]
        snprintf( name, sizeof( name ), "%s", token );    // Q_strncpyz
        for ( char *c = name; *c; c++ ) *c = (char)tolower( (unsigned char)*c );
        [config.mutableNames addObject:UDWolfString(name)];
        if ( !config.nameLocations[UDWolfString(name)] && session.tokenStart ) {
            config.nameLocations[UDWolfString(name)] = @( (NSUInteger)( session.tokenStart - (const char *)terminated.bytes ) );
        }
        for ( int field = 0; field < 5; field++ ) {
            UD_COM_ParseExtIn( &session, &text_p, NO, token );
            if ( !token[0] ) {
                // RTCW's COM_GetCurrentParseLine is com_lines: the line the parse has reached
                config.problem = field < 2 || field == 4
                    ? @"end of file without ENDANIMS"
                    : [NSString stringWithFormat:@"end of file without ENDANIMS: line %d", session.lines + 1];
                return config;
            }
        }
        // animation blending, priority: on the same line, if there
        for ( int optional = 0; optional < 2; optional++ ) {
            const char *old = text_p;
            UDParseSession oldSession = session;
            UD_COM_ParseExtIn( &session, &text_p, NO, token );
            if ( !token[0] ) {
                text_p = old;
                session = oldSession;
            }
        }
    }
    return config;
}

@end

#pragma mark - The world

@interface UDWolfScriptWorld ()
@property (nonatomic, readwrite, nullable) id<UDWolfGameFiles> files;
@property (nonatomic, readwrite, nullable) UDWolfMap *map;
@property (nonatomic, readwrite, nullable) UDWolfSoundScripts *soundScripts;
@property (nonatomic, readwrite, nullable) UDWolfScript *aiScript;
@property (nonatomic) NSMutableDictionary<NSString *, id> *animationConfigs;
@property (nonatomic) NSMutableDictionary<NSString *, NSNumber *> *fileExists;
@property (nonatomic, nullable) NSArray<NSString *> *cachedCastNames;
@end

@implementation UDWolfScriptWorld

- (instancetype)initWithFiles:(id<UDWolfGameFiles>)files map:(UDWolfMap *)map
                 soundScripts:(UDWolfSoundScripts *)soundScripts aiScript:(UDWolfScript *)aiScript {
    if ((self = [super init])) {
        _files = files;
        _map = map;
        _soundScripts = soundScripts;
        _aiScript = aiScript;
        _animationConfigs = [NSMutableDictionary dictionary];
        _fileExists = [NSMutableDictionary dictionary];
    }
    return self;
}

- (NSArray<NSString *> *)castNames {
    if (self.cachedCastNames) return self.cachedCastNames;
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    if (self.map) {
        // the characters are the ai_* entities spawned: clients with their ainame
        NSArray<NSString *> *classes = [UDWolfScriptLanguage AIScripts].characterClasses;
        for (UDWolfMapEntity *entity in self.map.entities) {
            NSString *name = [entity valueOfField:@"ainame"];
            if (name && [classes containsObject:entity.classname] && ![names containsObject:name]) [names addObject:name];
        }
    } else if (self.aiScript) {
        for (UDWolfScriptBlock *block in self.aiScript.blocks) {
            if (block.read && ![block.name.text isEqualToString:@"player"]) [names addObject:block.name.text];
        }
    } else {
        return nil;
    }
    [names addObject:@"player"];    // ClientSpawn: ent->aiName = "player"
    self.cachedCastNames = names;
    return names;
}

- (BOOL)hasCastNamed:(NSString *)name {
    NSArray<NSString *> *names = self.castNames;
    return names == nil || [names containsObject:name];
}

- (BOOL)runsBlockNamed:(NSString *)name language:(UDWolfScriptLanguage *)language {
    if (!self.map) return YES;
    if (language.kind == UDWolfScriptKindAI) {
        for (NSString *cast in self.castNames) {
            if ([cast caseInsensitiveCompare:name] == NSOrderedSame) return YES;
        }
        return NO;
    }
    return [self.map entitiesWithField:@"scriptname" named:name].count > 0;
}

- (BOOL)hasEntityWithField:(NSString *)field named:(NSString *)name classname:(NSString *)classname {
    if (!self.map) return YES;
    for (UDWolfMapEntity *entity in [self.map entitiesWithField:field named:name]) {
        if (classname == nil || [entity.classname isEqualToString:classname]) return YES;
    }
    return NO;
}

- (BOOL)hasFile:(NSString *)path {
    if (!self.files) return YES;
    // the file system's names are found with case ignored, "\\" a "/" (FS_HashFileName, FS_FilenameCompare)
    path = [path stringByReplacingOccurrencesOfString:@"\\" withString:@"/"];
    NSString *key = path.lowercaseString;
    NSNumber *known = self.fileExists[key];
    if (known == nil) {
        known = @([self.files respondsToSelector:@selector(wolfHasFile:)] ? [self.files wolfHasFile:path]
                                                                          : [self.files wolfContentsOfFile:path] != nil);
        self.fileExists[key] = known;
    }
    return known.boolValue;
}

- (BOOL)hasSoundFile:(NSString *)path {
    for (NSString *file in [UDWolfSoundScripts pathsOfSoundFile:path]) {
        if ([self hasFile:file]) return YES;
    }
    return NO;
}

- (BOOL)hasValue:(NSString *)value namedBy:(UDWolfScriptParam *)param {
    NSArray<NSString *> *fields = param.entityFields;
    if (!param.namesCharacter && fields.count == 0) return YES;
    if (param.namesCharacter && [self hasCastNamed:value]) return YES;
    for (NSString *field in fields) {
        if ([self hasEntityWithField:field named:value classname:param.classname]) return YES;
    }
    return NO;
}

- (NSString *)modelOfCast:(NSString *)ainame language:(UDWolfScriptLanguage *)language {
    if (!self.map) return nil;
    // AICast_ScriptLoad finds a character's block by its aiName, case ignored
    for (UDWolfMapEntity *entity in [self.map entitiesWithField:@"ainame" named:ainame]) {
        NSString *defaultSkin = [language defaultSkinOfCharacterClass:entity.classname];
        if (!defaultSkin) continue;
        NSString *skin = [entity valueOfField:@"skin"];
        if (skin.length == 0) skin = defaultSkin;
        // ClientUserinfoChanged: the model's name ends at its "/" (or "\")
        NSRange slash = [skin rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/\\"]];
        return slash.location == NSNotFound ? skin : [skin substringToIndex:slash.location];
    }
    return nil;
}

- (UDWolfAnimationConfig *)animationsOfModel:(NSString *)model {
    if (!self.files) return nil;
    NSString *key = model.lowercaseString;
    id config = self.animationConfigs[key];
    if (config == nil) {
        NSData *text = [self.files wolfContentsOfFile:[UDWolfAnimationConfig pathOfModel:model]];
        config = text ? [UDWolfAnimationConfig configOfText:text] : [NSNull null];
        self.animationConfigs[key] = config;
    }
    return config == [NSNull null] ? nil : config;
}

@end

#pragma mark - The params as an action reads them

/// Q_strcat into @a buffer of @a size bytes (Q_strncpyz: as much as fits, a NUL after it).
static BOOL UDWolfStrcat(char *buffer, size_t size, const char *source) {
    size_t used = strlen(buffer);
    size_t room = size - used - 1;
    size_t length = strlen(source);
    memcpy(buffer + used, source, MIN(length, room));
    buffer[used + MIN(length, room)] = 0;
    return length > room;
}

@implementation UDWolfScriptAction (UDWorld)

- (NSString *)paramsTextIn:(UDWolfScriptLanguage *)language cut:(BOOL *)cut {
    size_t size = language.maxParamsLength + 1;
    char *params = calloc(size, 1);
    BOOL cutHere = NO;
    for (UDConfigToken *param in self.params) {
        NSData *bytes = UDWolfBytes(param.text);
        char token[UD_MAX_TOKEN_CHARS];
        size_t length = MIN(bytes.length, sizeof token - 1);
        memcpy(token, bytes.bytes, length);
        token[length] = 0;
        // "if ( strlen( params ) ) Q_strcat( params, sizeof( params ), " " );", the token, quoted where it has a blank
        if (strlen(params)) cutHere |= UDWolfStrcat(params, size, " ");
        BOOL quoted = strrchr(token, ' ') != NULL;
        if (quoted) cutHere |= UDWolfStrcat(params, size, "\"");
        cutHere |= UDWolfStrcat(params, size, token);
        if (quoted) cutHere |= UDWolfStrcat(params, size, "\"");
    }
    NSString *text = UDWolfString(params);
    free(params);
    if (cut) *cut = cutHere;
    return text;
}

- (NSArray<NSString *> *)paramsReadIn:(UDWolfScriptLanguage *)language {
    NSData *bytes = UDWolfBytes([self paramsTextIn:language cut:NULL]);
    NSMutableData *terminated = [bytes mutableCopy];
    [terminated appendBytes:"" length:1];
    const char *pString = terminated.bytes;
    NSMutableArray<NSString *> *tokens = [NSMutableArray array];
    char token[UD_MAX_TOKEN_CHARS];
    while (1) {
        UD_COM_ParseExt(&pString, NO, token);
        if (!token[0]) break;
        [tokens addObject:UDWolfString(token)];
    }
    return tokens;
}

@end

#pragma mark - What the game says

/// One check of an action: what it knows to say where.
@interface UDWolfActionCheck : NSObject
@property (nonatomic) UDWolfScriptWorld *world;
@property (nonatomic) UDWolfScript *script;
@property (nonatomic) UDWolfScriptBlock *block;
@property (nonatomic) UDWolfScriptAction *action;
@property (nonatomic) NSMutableArray<UDConfigProblem *> *problems;
@end

/// @a message as the game prints it: its "%s" the value (a second one
/// @a other), its "%i" @a number, its blank lines one blank.
static NSString *UDWolfFilled(NSString *message, NSString *value, NSString *other, NSNumber *number) {
    NSMutableString *text = [message mutableCopy];
    NSRange first = [text rangeOfString:@"%s"];
    if (first.location != NSNotFound) {
        [text replaceCharactersInRange:first withString:value ?: @""];
        NSRange second = [text rangeOfString:@"%s" options:0 range:NSMakeRange(first.location + value.length, text.length - first.location - value.length)];
        if (second.location != NSNotFound) [text replaceCharactersInRange:second withString:other ?: @""];
    }
    [text replaceOccurrencesOfString:@"%i" withString:number ? number.stringValue : @"" options:0 range:NSMakeRange(0, text.length)];
    while ([text rangeOfString:@"\n\n"].location != NSNotFound) {
        [text replaceOccurrencesOfString:@"\n\n" withString:@"\n" options:0 range:NSMakeRange(0, text.length)];
    }
    [text replaceOccurrencesOfString:@"\n" withString:@" " options:0 range:NSMakeRange(0, text.length)];
    return text;
}

@implementation UDWolfActionCheck

- (void)say:(NSString *)message at:(NSUInteger)location {
    for (UDConfigProblem *problem in self.problems) {
        if (problem.location == location && [problem.message isEqualToString:message]) return;
    }
    [self.problems addObject:[[UDConfigProblem alloc] initWithMessage:message location:location error:NO]];
}

/// The game's own message: "When this runs, the game stops: …" for a
/// G_Error, "When this runs, the game prints: …" for a G_Printf; a sentence
/// of ours (the spec's "The game …") as it is.
- (void)engine:(NSString *)message fatal:(BOOL)fatal value:(NSString *)value other:(NSString *)other at:(NSUInteger)location {
    [self engine:message fatal:fatal value:value other:other number:nil at:location];
}

- (void)engine:(NSString *)message fatal:(BOOL)fatal value:(NSString *)value other:(NSString *)other number:(NSNumber *)number at:(NSUInteger)location {
    NSString *text = UDWolfFilled(message, value, other, number);
    if ([text hasPrefix:@"The game "]) {
        [self say:text at:location];
    } else {
        [self say:[NSString stringWithFormat:fatal ? @"When this runs, the game stops: %@" : @"When this runs, the game prints: %@", text] at:location];
    }
}

- (void)unknown:(UDWolfScriptParam *)param value:(NSString *)value at:(NSUInteger)location ours:(NSString *)ours {
    if (param.unknownMessage) {
        // a range's message names its maximum ("outside range (0 - %i)")
        [self engine:param.unknownMessage fatal:param.unknownIsFatal value:value other:nil number:param.maximum at:location];
    } else {
        [self say:ours at:location];
    }
}

- (UDWolfScriptLanguage *)language {
    return self.script.language;
}

- (void)run {
    UDWolfScriptAction *action = self.action;
    UDWolfScriptWord *word = action.word;
    UDWolfScriptLanguage *language = self.language;
    NSUInteger at = action.name.range.location;

    if (word.failure) {
        [self engine:word.failure fatal:YES value:nil other:nil at:at];
        return;
    }
    BOOL cut = NO;
    NSString *paramsText = [action paramsTextIn:language cut:&cut];
    if (cut) {
        UDConfigToken *last = action.params.lastObject;
        [self say:[NSString stringWithFormat:@"The game keeps only the first %lu characters of an action's params, and reads \"%@\".",
                   (unsigned long)language.maxParamsLength, paramsText] at:last ? last.range.location : at];
    }
    // giveweapon's first token is registered as the script is read (RegisterItem( BG_FindItem2( token ) ))
    if (language.kind == UDWolfScriptKindAI && [word.name isEqualToString:@"giveweapon"]
        && action.params.count && ![language itemNamed:action.params[0].text]) {
        [self say:@"When the script is read, the game stops: RegisterItem: NULL" at:action.params[0].range.location];
    }

    NSArray<UDWolfScriptParam *> *params = word.params;
    if (params.count == 0) return;
    NSArray<NSString *> *tokens = [action paramsReadIn:language];

    // the value of a rest param (a name, a text, a number) is the whole buffer
    UDWolfScriptParam *first = params.firstObject;
    if (first.rest && first.kind != UDWolfScriptParamWord) {
        NSUInteger location = action.params.count ? action.params[0].range.location : at;
        if (paramsText.length == 0) {
            [self missing:first after:nil at:at];
        } else {
            [self check:first value:paramsText previous:nil at:location];
        }
        return;
    }

    NSArray *assigned = [word paramsOfTokens:tokens];
    NSMutableSet<UDWolfScriptParam *> *given = [NSMutableSet set];
    for (NSUInteger i = 0; i < tokens.count; i++) {
        id param = assigned[i];
        NSUInteger location = i < action.params.count ? action.params[i].range.location : action.params.lastObject.range.location;
        if (param == [NSNull null]) continue;
        [given addObject:param];
        [self check:param value:tokens[i] previous:i ? tokens[i - 1] : nil at:location];
    }
    for (UDWolfScriptParam *param in params) {
        if (!param.optional && ![given containsObject:param]) {
            [self missing:param after:tokens.lastObject at:at];
            break;      // the function stops at the first it misses
        }
    }
}

/// @a param not given, the last token read @a last (its message's "%s": "accum %s requires a parameter").
- (void)missing:(UDWolfScriptParam *)param after:(NSString *)last at:(NSUInteger)location {
    if (param.missingMessage) {
        [self engine:param.missingMessage fatal:param.missingIsFatal value:last ?: @"" other:nil at:location];
    } else if (param.numeric) {
        [self say:[NSString stringWithFormat:@"No %@ is given: the game reads it as 0.", param.name] at:location];
    }
}

- (void)check:(UDWolfScriptParam *)param value:(NSString *)value previous:(NSString *)previous at:(NSUInteger)location {
    UDWolfScriptWorld *world = self.world;
    UDWolfScriptLanguage *language = self.language;
    if ([param hasWord:value]) return;
    switch (param.kind) {
        case UDWolfScriptParamWord:
            if (param.words.count == 0) return;
            if (param.ignoredWhenUnknown || !param.unknownMessage) {
                [self say:[NSString stringWithFormat:@"The game ignores \"%@\": %@ is %@.", value, param.name,
                           [param.words componentsJoinedByString:@", "]] at:location];
            } else {
                [self engine:param.unknownMessage fatal:param.unknownIsFatal value:value other:nil at:location];
            }
            return;
        case UDWolfScriptParamInt:
        case UDWolfScriptParamFloat:
        case UDWolfScriptParamDuration:
        case UDWolfScriptParamAccum: {
            if (![UDWolfScriptParam tokenIsNumber:value]) {
                [self say:[NSString stringWithFormat:@"\"%@\" is no number: the game reads %@ as 0.", value, param.name] at:location];
                value = @"0";
            }
            double number = value.doubleValue;
            if (param.kind != UDWolfScriptParamFloat) number = (double)value.intValue;
            if ((param.minimum && number < param.minimum.doubleValue) || (param.maximum && number > param.maximum.doubleValue)) {
                NSString *range = param.minimum && param.maximum
                    ? [NSString stringWithFormat:@"from %@ to %@", param.minimum, param.maximum]
                    : param.minimum ? [NSString stringWithFormat:@"at least %@", param.minimum]
                                    : [NSString stringWithFormat:@"at most %@", param.maximum];
                [self unknown:param value:value at:location ours:[NSString stringWithFormat:@"%@ is %@.", param.name, range]];
            }
            return;
        }
        case UDWolfScriptParamMarker:
        case UDWolfScriptParamCast:
        case UDWolfScriptParamTarget:
        case UDWolfScriptParamScripted:
        case UDWolfScriptParamAttached: {
            if ([world hasValue:value namedBy:param]) return;
            NSString *ours = param.kind == UDWolfScriptParamMarker ? @"No entity's targetname is \"%@\"."
                : param.kind == UDWolfScriptParamCast ? @"No AI character's ainame is \"%@\" (case counts)."
                : param.kind == UDWolfScriptParamTarget ? @"No entity's targetname or AI character's ainame is \"%@\"."
                : param.kind == UDWolfScriptParamScripted ? @"No AI character's ainame or entity's scriptname is \"%@\"."
                : @"No entity's targetname or scriptname is \"%@\".";
            // AICast_ScriptAction_Trigger prints the whole params, not the name
            if (param.kind == UDWolfScriptParamScripted && language.kind == UDWolfScriptKindAI) {
                value = [self.action paramsTextIn:language cut:NULL];
            }
            [self unknown:param value:value at:location ours:[NSString stringWithFormat:ours, value]];
            return;
        }
        case UDWolfScriptParamTrigger:
            [self checkTrigger:value of:previous at:location];
            return;
        case UDWolfScriptParamItem:
            if (![language itemNamed:value]) {
                [self unknown:param value:value at:location ours:[NSString stringWithFormat:@"No item is named \"%@\".", value]];
            }
            return;
        case UDWolfScriptParamSound:
            if ([UDWolfSoundScripts nameIsFile:value]) {
                if (![world hasFile:value]) [self say:[NSString stringWithFormat:@"The game has no file \"%@\": nothing plays.", value] at:location];
            } else if (world.soundScripts && ![world.soundScripts soundNamed:value]) {
                [self say:[NSString stringWithFormat:@"No sound script has a sound named \"%@\": nothing plays.", value] at:location];
            }
            return;
        case UDWolfScriptParamMusic:
            if (![world hasSoundFile:value]) [self say:[NSString stringWithFormat:@"The game has no file \"%@\": nothing plays.", value] at:location];
            return;
        case UDWolfScriptParamCamera: {
            NSString *path = [param pathsOfValue:value].firstObject;
            if (![world hasFile:path]) {
                NSString *name = [path substringFromIndex:@"cameras/".length];
                [self say:[NSString stringWithFormat:@"When this runs, the game prints: Unable to load camera %@", name] at:location];
            }
            return;
        }
        case UDWolfScriptParamAnimation: {
            NSString *model = [world modelOfCast:self.block.name.text language:language];
            UDWolfAnimationConfig *config = model ? [world animationsOfModel:model] : nil;
            if (config.version > 1 && ![config.names containsObject:value.lowercaseString] && param.unknownMessage) {
                // BG_AnimationIndexForString: "unknown index '%s' for model '%s'"
                [self engine:param.unknownMessage fatal:param.unknownIsFatal value:value.lowercaseString other:model at:location];
            }
            return;
        }
        case UDWolfScriptParamAnimValue: {
            NSArray<NSString *> *values = previous ? [language valuesOfAnimCondition:previous] : nil;
            if (values == nil) return;
            for (NSString *one in values) {
                if ([one caseInsensitiveCompare:value] == NSOrderedSame) return;
            }
            [self unknown:param value:value at:location
                     ours:[NSString stringWithFormat:@"%@ is none of %@'s values.", value, previous]];
            return;
        }
        case UDWolfScriptParamAttribute:
            for (NSString *attribute in language.attributes) {
                if ([attribute caseInsensitiveCompare:value] == NSOrderedSame) return;
            }
            [self say:[NSString stringWithFormat:@"The game ignores \"%@\": no attribute has this name.", value] at:location];
            return;
        case UDWolfScriptParamMap: {
            NSString *path = [param pathsOfValue:value].firstObject;
            if (![world hasFile:path]) [self say:[NSString stringWithFormat:@"The game has no map %@.", path] at:location];
            return;
        }
        case UDWolfScriptParamScriptFile: {
            NSString *path = [param pathsOfValue:value].firstObject;
            if (![world hasFile:path]) [self say:[NSString stringWithFormat:@"The game has no %@.", path] at:location];
            return;
        }
        default:
            return;
    }
}

/// trigger's identifier: the event "trigger <identifier>" of the block it
/// names, where that block is in this script; nothing happens without one.
- (void)checkTrigger:(NSString *)identifier of:(NSString *)name at:(NSUInteger)location {
    if (!name) return;
    UDWolfScriptBlock *block = [self.script blockNamed:name];
    if (!block || ![self.world runsBlockNamed:block.name.text language:self.language]) return;
    if (![self.script eventOfBlock:block named:@"trigger" params:identifier]) {
        [self say:[NSString stringWithFormat:@"%@ has no event \"trigger %@\": nothing happens.", block.name.text, identifier] at:location];
    }
}

@end

@implementation UDWolfScript (UDWorld)

- (NSArray<UDConfigProblem *> *)problemsInWorld:(UDWolfScriptWorld *)world {
    UDWolfActionCheck *check = [[UDWolfActionCheck alloc] init];
    check.world = world;
    check.script = self;
    check.problems = [NSMutableArray array];
    for (UDWolfScriptBlock *block in self.blocks) {
        if (!block.read) continue;
        // the game reads a block for its owner only: a character (AICast_ScriptLoad,
        // its aiName) or an entity (G_Script_ScriptLoad, its scriptName), case ignored
        if (![world runsBlockNamed:block.name.text language:self.language]) {
            [check say:[NSString stringWithFormat:self.language.kind == UDWolfScriptKindAI
                            ? @"No AI character of the map is named \"%@\": the game never runs this."
                            : @"No entity of the map has the scriptname \"%@\": the game never runs this.", block.name.text]
                    at:block.name.range.location];
            continue;
        }
        check.block = block;
        for (UDWolfScriptEvent *event in block.events) {
            for (UDWolfScriptAction *action in event.actions) {
                check.action = action;
                [check run];
            }
        }
    }
    [UDConfigProblem sortStably:check.problems];
    return check.problems;
}

@end
