/*---------------------------------------------------------------------------------------------
 *  UQFileFormat.m
 *--------------------------------------------------------------------------------------------*/

#import "UQFileFormat.h"
#import "UDGameWorkspace.h"
#import "UDExtSource.h"
#import "UDIcarusScript.h"
#import "UDWolfScriptLanguage.h"

/// Which paths a format takes: any its entry matches, or those its code's
/// rule takes.
typedef NS_ENUM(NSInteger, UQPathRule) {
    UQPathRuleAny,
    UQPathRuleExtData,          // UDExtSource's: ext_data's files and the siege files the games read
    UQPathRuleIcarusSource,     // UDIcarusScript's: scripts/…/*.txt
    UQPathRuleIcarusCompiled,   // UDIcarusScript's: *.IBI
    UQPathRuleWolfScript,       // UDWolfScriptLanguage's: *.ai, maps/…/*.script
};

@implementation UQFileFormat {
    UQPathRule _rule;
}

- (instancetype)initWithName:(NSString *)name languageMode:(NSString *)languageMode
                  sourceKind:(UQSourceKind)sourceKind rule:(UQPathRule)rule {
    if (!(self = [super init])) return nil;
    _name = [name copy];
    _languageMode = [languageMode copy];
    _sourceKind = sourceKind;
    _rule = rule;
    return self;
}

static UQFileFormat *UQFormat(NSString *name, NSString *mode, UQSourceKind kind, UQPathRule rule) {
    return [[UQFileFormat alloc] initWithName:name languageMode:mode sourceKind:kind rule:rule];
}

+ (NSArray<UQFileFormat *> *)allFormats {
    static NSArray<UQFileFormat *> *formats = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        formats = @[
            // a text file, in no mode of its own (RTCW's animations/*.script)
            UQFormat(@"text", @"plaintext", UQSourceKindNone, UQPathRuleAny),
            // Doom 3's scripts (udscript-lsp) and GUIs (the GUI editor)
            UQFormat(@"doom3.script", @"idscript", UQSourceKindNone, UQPathRuleAny),
            UQFormat(@"doom3.gui", nil, UQSourceKindGui, UQPathRuleAny),
            // the menus, each game's dialect (UDMenuDialect): the menu editor
            UQFormat(@"quake3.menu", nil, UQSourceKindMenu, UQPathRuleAny),
            UQFormat(@"rtcw.menu", nil, UQSourceKindMenu, UQPathRuleAny),
            UQFormat(@"rtcw.mpmenu", nil, UQSourceKindMenu, UQPathRuleAny),
            UQFormat(@"jka.menu", nil, UQSourceKindMenu, UQPathRuleAny),
            UQFormat(@"jka.mpmenu", nil, UQSourceKindMenu, UQPathRuleAny),
            // Quake 3's configs (UDConfigs): their editors
            UQFormat(@"quake3.animation", nil, UQSourceKindAnimationConfig, UQPathRuleAny),
            UQFormat(@"quake3.skin", nil, UQSourceKindSkin, UQPathRuleAny),
            UQFormat(@"quake3.arenas", nil, UQSourceKindArenas, UQPathRuleAny),
            // RTCW's scripts (UDWolfScripts): a map's AI and entity scripts
            UQFormat(@"rtcw.ai", @"wolfscript", UQSourceKindNone, UQPathRuleWolfScript),
            UQFormat(@"rtcw.script", @"wolfscript", UQSourceKindNone, UQPathRuleWolfScript),
            // Jedi Academy's effects (UDEffects), ext_data and siege files
            // (UDExtData), ICARUS scripts (UDIcarus)
            UQFormat(@"jka.efx", @"efx", UQSourceKindEffect, UQPathRuleAny),
            UQFormat(@"jka.extdata", @"extdata", UQSourceKindExtData, UQPathRuleExtData),
            UQFormat(@"jka.icarus", @"icarus", UQSourceKindNone, UQPathRuleIcarusSource),
            UQFormat(@"jka.ibi", @"icarus", UQSourceKindNone, UQPathRuleIcarusCompiled),
        ];
    });
    return formats;
}

+ (nullable UQFileFormat *)formatNamed:(NSString *)name {
    for (UQFileFormat *format in [self allFormats]) {
        if ([format.name isEqualToString:name]) return format;
    }
    return nil;
}

+ (nullable UQFileFormat *)formatOfPath:(NSString *)path inWorkspace:(UDGameWorkspace *)workspace {
    for (UDGameFileEntry *entry in [workspace.profile fileEntriesOfPath:path]) {
        UQFileFormat *format = [self formatNamed:entry.format];
        if ([format takesPath:path]) return format;
    }
    return nil;
}

+ (nullable NSError *)checkFormatsOfWorkspace:(UDGameWorkspace *)workspace {
    NSMutableArray<NSString *> *unknown = [NSMutableArray array];
    for (NSString *name in workspace.profile.fileFormats) {
        if ([self formatNamed:name] == nil) [unknown addObject:name];
    }
    if (unknown.count == 0) return nil;
    NSString *message = [NSString stringWithFormat:@"The game profile %@ names files in %@, which Quarry has no format of (it has %@).",
                         workspace.profile.identifier, [unknown componentsJoinedByString:@", "],
                         [[[self allFormats] valueForKey:@"name"] componentsJoinedByString:@", "]];
    return [NSError errorWithDomain:UDGameProfileErrorDomain code:2 userInfo:@{NSLocalizedDescriptionKey: message}];
}

- (BOOL)takesPath:(NSString *)path {
    switch (_rule) {
        case UQPathRuleAny: return YES;
        case UQPathRuleExtData: return [UDExtSource isSourcePath:path];
        case UQPathRuleIcarusSource: return [UDIcarusScript isSourcePath:path];
        case UQPathRuleIcarusCompiled: return [UDIcarusScript isCompiledPath:path];
        case UQPathRuleWolfScript: return [UDWolfScriptLanguage languageOfPath:path] != nil;
    }
    return NO;
}

- (BOOL)isScriptSource {
    return _rule == UQPathRuleIcarusSource;
}

- (BOOL)isCompiledScript {
    return _rule == UQPathRuleIcarusCompiled;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<UQFileFormat %@>", _name];
}

@end
