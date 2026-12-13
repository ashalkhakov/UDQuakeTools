/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusLanguage.m — ICARUS' words. The set keys and their value tables
 * are Data/icarus.json's, compiled in as UDIcarusTables.inc
 * (Scripts/gen-icarus-tables.py).
 */

#import "UDIcarusLanguage.h"

typedef struct UDIcarusSetKeyRow {
    const char *name;
    char kind;
    const char *table;
    const char *defaultValue;
    const char *files;
    const char *summary;
    const char *section;
    unsigned games;
} UDIcarusSetKeyRow;

typedef struct UDIcarusValueTableRow {
    const char *name;
    const char *const *names;
} UDIcarusValueTableRow;

#include "UDIcarusTables.inc"

static NSString *UDNonEmpty(const char *string) {
    return string && *string ? @(string) : nil;
}

@interface UDIcarusCommand ()
- (instancetype)initWithName:(NSString *)name syntax:(NSString *)syntax summary:(NSString *)summary value:(BOOL)value;
@end

@implementation UDIcarusCommand

- (instancetype)initWithName:(NSString *)name syntax:(NSString *)syntax summary:(NSString *)summary value:(BOOL)value {
    if ((self = [super init])) {
        _name = [name copy];
        _syntax = [syntax copy];
        _summary = [summary copy];
        _value = value;
    }
    return self;
}

@end

@interface UDIcarusSetKey ()
- (instancetype)initWithRow:(const UDIcarusSetKeyRow *)row values:(nullable NSArray<NSString *> *)values;
@end

@implementation UDIcarusSetKey

- (instancetype)initWithRow:(const UDIcarusSetKeyRow *)row values:(NSArray<NSString *> *)values {
    if ((self = [super init])) {
        _name = @(row->name);
        _kind = (unichar)row->kind;
        _table = UDNonEmpty(row->table);
        _defaultValue = UDNonEmpty(row->defaultValue);
        _files = UDNonEmpty(row->files);
        _summary = @(row->summary);
        _section = @(row->section);
        _games = row->games;
        _valueNames = values;
    }
    return self;
}

- (NSString *)valueDescription {
    switch (_kind) {
        case 's': return _files ? [NSString stringWithFormat:@"a string: a file (%@)", _files] : @"a string";
        case 'd': return @"an integer";
        case 'f': return @"a number";
        case 'v': return @"a vector, \"x y z\"";
        case 't': {
            if (_valueNames.count > 0 && _valueNames.count <= 6) {
                return [NSString stringWithFormat:@"%@ (%@)", [_valueNames componentsJoinedByString:@", "], _table];
            }
            return _table ? [NSString stringWithFormat:@"a name of %@", _table] : @"a name";
        }
        default: return @"nothing said";
    }
}

- (BOOL)namesScript {
    return [_files hasPrefix:@"scripts/"];
}

- (NSString *)filesFolder {
    if (_files.length == 0 || self.namesScript) return nil;
    return _files.stringByDeletingLastPathComponent;
}

- (NSString *)filesExtension {
    NSString *extension = _files.pathExtension;
    return [extension isEqualToString:@"*"] || extension.length == 0 ? @"" : [@"." stringByAppendingString:extension];
}

- (NSString *)documentation {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    [parts addObject:[NSString stringWithFormat:@"%@: %@", _name, self.valueDescription]];
    if (_summary.length) [parts addObject:_summary];
    if (_defaultValue.length) [parts addObject:[NSString stringWithFormat:@"BehavEd offers \"%@\".", _defaultValue]];
    if (_games == UDIcarusGameSinglePlayer) [parts addObject:@"Single player only."];
    else if (_games == UDIcarusGameMultiplayer) [parts addObject:@"Multiplayer only."];
    else if (_games == 0) [parts addObject:@"Neither game handles it: it sets the variable of that name."];
    return [parts componentsJoinedByString:@"\n\n"];
}

@end

#pragma mark - The commands

typedef struct UDIcarusCommandRow {
    NSString *__unsafe_unretained name;
    NSString *__unsafe_unretained syntax;
    NSString *__unsafe_unretained summary;
    BOOL value;
} UDIcarusCommandRow;

// the statements, then the value functions
static const UDIcarusCommandRow UDCommandRows[] = {
    { @"affect", @"affect ( \"name\", FLUSH|INSERT ) { … }",
      @"Runs the block on the entity of that script name. FLUSH drops what the entity was running first; INSERT runs the block before it.", NO },
    { @"camera", @"camera ( COMMAND, … )", @"Moves or changes the camera; its arguments are the command's.", NO },
    { @"declare", @"declare ( FLOAT|VECTOR|STRING, \"name\" )", @"Makes a variable of that name, for set and get.", NO },
    { @"do", @"do ( \"task\" )", @"Starts the task of that name and goes on at once.", NO },
    { @"dowait", @"dowait ( \"task\" )", @"Starts the task of that name and waits until it is done (a do and a wait).", NO },
    { @"else", @"else { … }", @"The block run where the if before it is false.", NO },
    { @"flush", @"flush ( )", @"Drops everything the entity has pending.", NO },
    { @"free", @"free ( \"name\" )", @"Takes away the variable of that name.", NO },
    { @"if", @"if ( value =|!|<|> value ) { … }", @"Runs the block where the comparison holds (! is not equal).", NO },
    { @"kill", @"kill ( \"name\" )", @"Kills the entity of that script name.", NO },
    { @"loop", @"loop ( count ) { … }", @"Runs the block that many times; -1 for ever.", NO },
    { @"move", @"move ( <x y z>|tag( … ), [<pitch yaw roll>,] duration )",
      @"Moves the entity (a mover) to the place, turning it to the angles where given, over the milliseconds.", NO },
    { @"play", @"play ( \"PLAY_ROFF\", \"file\" )", @"Plays a ROFF file on the entity.", NO },
    { @"print", @"print ( \"text\" )", @"Prints the text on the screen; # starts a new line.", NO },
    { @"rem", @"rem ( \"comment\" )", @"A comment: compiles to nothing.", NO },
    { @"remove", @"remove ( \"name\" )", @"Removes the entity of that script name.", NO },
    { @"rotate", @"rotate ( <pitch yaw roll>|tag( … ), duration )", @"Turns the entity to the angles over the milliseconds.", NO },
    { @"run", @"run ( \"script\" )", @"Runs scripts/<script>.IBI on the entity.", NO },
    { @"set", @"set ( \"SET_…\"|\"variable\", value )",
      @"Sets one of the entity's keys, or a variable; a name the game does not know sets the variable of that name.", NO },
    { @"signal", @"signal ( \"name\" )", @"Raises the signal of that name, for waitsignal.", NO },
    { @"sound", @"sound ( CHANNEL, \"file\" )", @"Plays the sound on the entity, on the channel.", NO },
    { @"task", @"task ( \"name\" ) { … }", @"Names the block a task, for do and dowait.", NO },
    { @"use", @"use ( \"name\" )", @"Uses the entity of that script name, as a trigger would.", NO },
    { @"wait", @"wait ( milliseconds|\"task\" )", @"Waits for the milliseconds, or until the task of that name is done.", NO },
    { @"waitsignal", @"waitsignal ( \"name\" )", @"Waits until the signal of that name is raised.", NO },
    { @"get", @"get ( FLOAT|VECTOR|STRING, \"SET_…\"|\"variable\" )", @"The value of one of the entity's keys, or of a variable.", YES },
    { @"random", @"random ( low, high )", @"A number from low to high.", YES },
    { @"tag", @"tag ( \"name\", ORIGIN|ANGLES )", @"The origin or the angles of the ref_tag of that name.", YES },
};

#pragma mark - The arguments' words

typedef struct UDIcarusWordRow {
    NSString *__unsafe_unretained command;
    NSUInteger argument;
    NSString *__unsafe_unretained word;
    NSString *__unsafe_unretained summary;
} UDIcarusWordRow;

static const UDIcarusWordRow UDWordRows[] = {
    { @"affect", 1, @"FLUSH", @"Drops what the entity was running, then runs the block." },
    { @"affect", 1, @"INSERT", @"Runs the block before what the entity was running." },
    { @"declare", 0, @"FLOAT", @"A number." },
    { @"declare", 0, @"VECTOR", @"Three numbers." },
    { @"declare", 0, @"STRING", @"A string." },
    { @"get", 0, @"FLOAT", @"A number." },
    { @"get", 0, @"VECTOR", @"Three numbers." },
    { @"get", 0, @"STRING", @"A string." },
    { @"tag", 1, @"ORIGIN", @"The ref_tag's origin." },
    { @"tag", 1, @"ANGLES", @"The ref_tag's angles." },
    { @"camera", 0, @"PAN", @"camera ( PAN, <angles>, <directions>, duration ): turns the camera to the angles, each the way its direction says." },
    { @"camera", 0, @"ZOOM", @"camera ( ZOOM, fov, duration ): zooms the camera." },
    { @"camera", 0, @"MOVE", @"camera ( MOVE, <origin>, duration ): moves the camera." },
    { @"camera", 0, @"FADE", @"camera ( FADE, <r g b>, alpha, <r g b>, alpha, duration ): fades the screen from one colour to the other." },
    { @"camera", 0, @"PATH", @"camera ( PATH, \"roff\" ): moves the camera along a ROFF." },
    { @"camera", 0, @"ENABLE", @"camera ( ENABLE ): the view is the camera's." },
    { @"camera", 0, @"DISABLE", @"camera ( DISABLE ): the view is the player's again." },
    { @"camera", 0, @"SHAKE", @"camera ( SHAKE, intensity, duration ): shakes the camera." },
    { @"camera", 0, @"ROLL", @"camera ( ROLL, angle, duration ): rolls the camera." },
    { @"camera", 0, @"TRACK", @"camera ( TRACK, \"targetname\", speed, initial lerp ): moves the camera along a track of path corners." },
    { @"camera", 0, @"FOLLOW", @"camera ( FOLLOW, \"camera group\", speed, initial lerp ): keeps the camera on a camera group." },
    { @"camera", 0, @"DISTANCE", @"camera ( DISTANCE, distance, initial lerp ): the distance it follows at." },
    { @"sound", 0, @"CHAN_AUTO", @"An ordinary sound: any channel the game does not tell apart plays as one." },
    { @"sound", 0, @"CHAN_VOICE", @"A voice: the entity's lips move, the subtitle shows." },
    { @"sound", 0, @"CHAN_VOICE_ATTEN", @"A voice heard nearer by." },
    { @"sound", 0, @"CHAN_VOICE_GLOBAL", @"A voice everyone hears, wherever they are." },
    { @"sound", 0, @"CHAN_ANNOUNCER", @"Heard by everyone, wherever they are." },
    { @"play", 0, @"PLAY_ROFF", @"A ROFF file (scripts/*.rof)." },
};

@implementation UDIcarusLanguage {
    NSArray<UDIcarusCommand *> *_commands;
    NSDictionary<NSString *, UDIcarusCommand *> *_commandsByName;
    NSArray<UDIcarusSetKey *> *_setKeys;
    NSDictionary<NSString *, UDIcarusSetKey *> *_setKeysByName;
}

+ (UDIcarusLanguage *)language {
    static UDIcarusLanguage *language;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ language = [[UDIcarusLanguage alloc] init]; });
    return language;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    NSMutableArray *commands = [NSMutableArray array];
    NSMutableDictionary *commandsByName = [NSMutableDictionary dictionary];
    for (size_t i = 0; i < sizeof UDCommandRows / sizeof UDCommandRows[0]; i++) {
        const UDIcarusCommandRow *row = &UDCommandRows[i];
        UDIcarusCommand *command = [[UDIcarusCommand alloc] initWithName:row->name syntax:row->syntax summary:row->summary
                                                                   value:row->value];
        [commands addObject:command];
        commandsByName[row->name.lowercaseString] = command;
    }
    _commands = commands;
    _commandsByName = commandsByName;

    NSMutableDictionary<NSString *, NSArray<NSString *> *> *tables = [NSMutableDictionary dictionary];
    for (size_t i = 0; i < sizeof UDIcarusValueTables / sizeof UDIcarusValueTables[0]; i++) {
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        for (const char *const *name = UDIcarusValueTables[i].names; *name; name++) [names addObject:@(*name)];
        tables[@(UDIcarusValueTables[i].name)] = names;
    }
    NSMutableArray *keys = [NSMutableArray array];
    NSMutableDictionary *keysByName = [NSMutableDictionary dictionary];
    for (size_t i = 0; i < sizeof UDIcarusSetKeyTable / sizeof UDIcarusSetKeyTable[0]; i++) {
        const UDIcarusSetKeyRow *row = &UDIcarusSetKeyTable[i];
        NSArray *values = row->kind == 't' && row->table ? tables[@(row->table)] : nil;
        UDIcarusSetKey *key = [[UDIcarusSetKey alloc] initWithRow:row values:values];
        [keys addObject:key];
        keysByName[key.name.lowercaseString] = key;
    }
    _setKeys = keys;
    _setKeysByName = keysByName;
    return self;
}

- (NSArray<UDIcarusCommand *> *)commands {
    return _commands;
}

- (UDIcarusCommand *)commandNamed:(NSString *)name {
    return _commandsByName[name.lowercaseString];
}

- (NSArray<UDIcarusSetKey *> *)setKeys {
    return _setKeys;
}

- (UDIcarusSetKey *)setKeyNamed:(NSString *)name {
    return _setKeysByName[name.lowercaseString];
}

- (NSArray<NSString *> *)wordsOfArgument:(NSUInteger)index ofCommand:(NSString *)command {
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    for (size_t i = 0; i < sizeof UDWordRows / sizeof UDWordRows[0]; i++) {
        if (UDWordRows[i].argument == index && [UDWordRows[i].command caseInsensitiveCompare:command] == NSOrderedSame) {
            [words addObject:UDWordRows[i].word];
        }
    }
    return words.count ? words : nil;
}

- (NSString *)summaryOfWord:(NSString *)word ofCommand:(NSString *)command {
    for (size_t i = 0; i < sizeof UDWordRows / sizeof UDWordRows[0]; i++) {
        if ([UDWordRows[i].command caseInsensitiveCompare:command] == NSOrderedSame
            && [UDWordRows[i].word caseInsensitiveCompare:word] == NSOrderedSame) {
            return UDWordRows[i].summary;
        }
    }
    return nil;
}

#pragma mark - Arguments

/// Whether @a command is @a name (case ignored, as the compiler finds it).
static BOOL UDIs(NSString *command, NSString *name) {
    return [command caseInsensitiveCompare:name] == NSOrderedSame;
}

- (NSUInteger)keyArgumentOfCommand:(NSString *)command {
    if (UDIs(command, @"set")) return 0;
    if (UDIs(command, @"get")) return 1;
    return NSNotFound;
}

- (BOOL)argument:(NSUInteger)index ofCommandNamesScript:(NSString *)command {
    return UDIs(command, @"run") && index == 0;
}

- (NSString *)makerOfArgument:(NSUInteger)index ofCommand:(NSString *)command makerArgument:(NSUInteger *)makerArgument {
    *makerArgument = 0;
    if ((UDIs(command, @"do") || UDIs(command, @"dowait") || UDIs(command, @"wait")) && index == 0) return @"task";
    if (UDIs(command, @"waitsignal") && index == 0) return @"signal";
    if ((UDIs(command, @"set") && index == 0) || (UDIs(command, @"get") && index == 1) || (UDIs(command, @"free") && index == 0)) {
        *makerArgument = 1;
        return @"declare";
    }
    return nil;
}

- (BOOL)commandTakesValueFunctions:(NSString *)command {
    for (NSString *name in @[ @"affect", @"camera", @"sound", @"declare", @"tag" ]) {
        if (UDIs(command, name)) return NO;
    }
    return YES;
}

- (NSString *)filesFolderOfArgument:(NSUInteger)index ofCommand:(NSString *)command {
    return UDIs(command, @"sound") && index == 1 ? @"sound" : nil;
}

#pragma mark - Scripts

/// scripts/ before @a name, unless it starts with it (as the game runs a
/// script: a name already "scripts…" is kept).
static NSString *UDScriptPath(NSString *name) {
    NSString *path = [name stringByReplacingOccurrencesOfString:@"\\" withString:@"/"];
    if (path.length >= 7 && [[path substringToIndex:7] caseInsensitiveCompare:@"scripts"] == NSOrderedSame) return path;
    return [@"scripts/" stringByAppendingString:path];
}

+ (NSString *)compiledPathOfScriptNamed:(NSString *)name {
    return [UDScriptPath(name) stringByAppendingString:@".IBI"];
}

+ (NSString *)sourcePathOfScriptNamed:(NSString *)name {
    return [UDScriptPath(name) stringByAppendingString:@".txt"];
}

+ (NSArray<NSString *> *)pathsOfScriptNamed:(NSString *)name {
    return @[ [self sourcePathOfScriptNamed:name], [self compiledPathOfScriptNamed:name] ];
}

+ (NSString *)scriptsFolder {
    return @"scripts";
}

+ (NSArray<NSString *> *)scriptFileExtensions {
    return @[ @".txt", @".IBI", @".ibi" ];
}

+ (NSString *)scriptNameOfPath:(NSString *)path {
    NSString *slashed = [path stringByReplacingOccurrencesOfString:@"\\" withString:@"/"];
    if (slashed.length <= 8 || [[slashed substringToIndex:8] caseInsensitiveCompare:@"scripts/"] != NSOrderedSame) return nil;
    return [slashed substringFromIndex:8].stringByDeletingPathExtension;
}

@end
