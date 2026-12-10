/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfScriptLanguage.m
 */

#import "UDWolfScriptLanguage.h"
#import "UDWolfScriptTables.inc"

@interface UDWolfScriptWord ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite, copy, nullable) NSString *syntax;
@property (nonatomic, readwrite, copy, nullable) NSString *summary;
@property (nonatomic, readwrite) NSInteger index;
@end

@implementation UDWolfScriptWord

- (NSString *)description {
    return self.syntax ?: self.name;
}

@end

/// A table's words, in its order.
static NSArray<UDWolfScriptWord *> *UDWordsOf(const UDWolfScriptRow *rows, size_t count) {
    NSMutableArray<UDWolfScriptWord *> *words = [NSMutableArray arrayWithCapacity:count];
    for (size_t i = 0; i < count; i++) {
        UDWolfScriptWord *word = [[UDWolfScriptWord alloc] init];
        word.name = rows[i].name;
        word.syntax = rows[i].syntax.length ? rows[i].syntax : nil;
        word.summary = rows[i].summary.length ? rows[i].summary : nil;
        word.index = (NSInteger)i;
        [words addObject:word];
    }
    return words;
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
@end

@implementation UDWolfScriptLanguage

+ (instancetype)AIScripts {
    static UDWolfScriptLanguage *language;
    if (language == nil) {
        language = [[UDWolfScriptLanguage alloc] init];
        language.kind = UDWolfScriptKindAI;
        language.parserName = @"AICast_ScriptParse";
        language.displayName = @"AI script";
        language.events = UDWordsOf(UDAIEvents, UDAIEventsCount);
        language.actions = UDWordsOf(UDAIActions, UDAIActionsCount);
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
            language.events = mp ? UDWordsOf(UDEntityEventsMP, UDEntityEventsMPCount) : UDWordsOf(UDEntityEventsSP, UDEntityEventsSPCount);
            language.actions = mp ? UDWordsOf(UDEntityActionsMP, UDEntityActionsMPCount) : UDWordsOf(UDEntityActionsSP, UDEntityActionsSPCount);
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

- (UDWolfScriptWord *)eventNamed:(NSString *)name {
    return UDWordNamed(self.events, name);
}

- (UDWolfScriptWord *)actionNamed:(NSString *)name {
    return UDWordNamed(self.actions, name);
}

- (int)maxEvents {
    return 64;      // MAX_SCRIPT_EVENTS, in ai_cast_script.c and g_script.c alike
}

- (int)maxStackItems {
    return 64;      // AICAST_MAX_SCRIPT_STACK_ITEMS (ai_cast.h), G_MAX_SCRIPT_STACK_ITEMS (g_local.h)
}

@end
