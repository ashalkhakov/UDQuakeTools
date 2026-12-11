/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuScriptCommands.m — the commands' arguments, as each Script_*
 * reads them (UDMenuScripting.m, ported from ui_shared.c) and as each
 * game's UI_RunMenuScript reads its own (UDMenuGameTables.inc, generated
 * from the games' sources); the cvars the games register (the same); a
 * script's statements and their edits.
 */

#import "UDMenuScriptCommands.h"
#import "UDMenu.h"
#import "UDMenuItem.h"
#import "UDMenuEditing.h"

/// UDMenuGameTables.inc's entries.
typedef struct {
    const char *name;
    const char *arguments;
    UDMenuDialects dialects;
} UDMenuGameScript;

typedef struct {
    const char *name;
    const char *defaultValue;
    const char *module;
    UDMenuDialects dialects;
} UDMenuGameCvar;

#include "UDMenuGameTables.inc"

/// commandList's commands: their arguments as their Script_* reads them
/// (name:kind, ? where it does without), and what they do.
static const struct {
    const char *name;
    const char *arguments;
    const char *summary;
} UDMenuCommandSignatures[] = {
    { "fadein", "item:item", "Fades the items of this name or group in." },
    { "fadeout", "item:item", "Fades the items of this name or group out." },
    { "show", "item:item", "Shows the items of this name or group." },
    { "hide", "item:item", "Hides the items of this name or group." },
    { "setcolor", "which:colorname color:color", "Sets a colour of the item running the script." },
    { "open", "menu:menu", "Opens a menu (and gives it the focus)." },
    { "conditionalopen", "cvar:cvar menu1:menu menu2:menu", "Opens the first menu where the cvar is not 0, else the second." },
    { "close", "menu:menu", "Closes a menu (Jedi Academy: all of them, for all)." },
    { "setasset", "asset:shader", "Read, but the game does nothing with it." },
    { "setbackground", "shader:shader", "Sets the background shader of the item running the script." },
    { "setitemcolor", "item:item which:colorname color:color", "Sets a colour of the items of this name or group." },
    { "setteamcolor", "", "Sets the background of the item running the script to the team's colour." },
    { "setfocus", "item:item", "Gives an item of the menu the focus (its onFocus run)." },
    { "setplayermodel", "model:word", "Sets the player's model (team_model; Jedi Academy: model)." },
    { "setplayerhead", "head:word", "Sets the player's head (team_headmodel)." },
    { "transition", "item:item rectFrom:rect rectTo:rect time:number amount:number", "Moves and sizes items from one rect to another." },
    { "setcvar", "cvar:cvar value:value", "Sets a cvar to a value." },
    { "exec", "command:command", "Runs a console command." },
    { "play", "sound:sound", "Plays a sound." },
    { "playlooped", "sound:sound", "Plays a sound over and over, as the menu's music." },
    { "orbit", "item:item x:number y:number cx:number cy:number time:number", "Moves items in a circle about a centre." },
    { "clipboard", "", "Shows the clipboard's text." },
    { "showpage", "page:number", "Turns the notebook's pages by as many." },
    { "addlistitem", "item:item value:value name:text", "Adds a row to a list." },
    { "clearcvar", "cvar:cvar", "Empties a cvar." },
    { "checkautoupdate", "", "Asks whether there is an update." },
    { "getautoupdate", "", "Gets the update." },
    { "setitemrectcvar", "item:item cvar:cvar", "Sets an item's rect from a cvar's four numbers." },
    { "setitembackground", "item:item shader:shader", "Sets an item's background shader." },
    { "setitemtext", "item:item text:text", "Sets an item's text." },
    { "setitemcolorcvar", "item:item which:colorname cvar:cvar", "Sets a colour of the items from a cvar's four numbers." },
    { "setitemrect", "item:item rect:rect", "Sets an item's rect." },
    { "setcvartocvar", "cvar:cvar from:cvar", "Sets a cvar to another's value." },
    { "scale", "item:item scale:number", "Scales the items of this name or group." },
    { "disable", "item:item disabled:number", "Disables (1) or enables (0) the items of this name or group." },
    { "defer", "reason:word warningMenu:menu?", "Stops the script where the game says (VideoSetup, RulesBackout); rundeferred runs the rest." },
    { "rundeferred", "", "Runs what defer put off." },
    { "transition2", "item:item rectTo:rect time:number amount:number", "Moves and sizes items from where they are to a rect." },
    { "activate", "menu:menu item:item", "Makes an item of a menu active (no longer WINDOW_INACTIVE)." },
    { "openGoToMenu", "", "Opens the menu the game last asked for." },
    { "playVoice", "sound:sound", "Plays a voice's sound." },
    { "stopVoice", "", "Stops the voice playing." },
    { "setitemflag", "item:item flag:word", "Adds a flag to an item." },
    { "showMenu", "menu:menu", "Shows a menu without opening it." },
    { "delay", "time:number", "Waits as many milliseconds before the rest of the script." },
    { "transition3", "item:item mins:numbers3 maxs:numbers3 fov:numbers2 time:number amount:number", "Moves a model item's bounds and field of view." },
    { "incrementfeeder", "", "Chooses the next row of the item's list." },
    { "decrementfeeder", "", "Chooses the row before in the item's list." },
    { NULL, NULL, NULL }
};

@interface UDMenuScriptArgument ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite) UDMenuArgumentKind kind;
@property (nonatomic, readwrite) NSUInteger wordCount;
@property (nonatomic, readwrite, getter=isOptional) BOOL optional;
@end

@implementation UDMenuScriptArgument

- (BOOL)isWrittenQuoted {
    UDMenuArgumentKind kind = self.kind;
    return kind == UDMenuArgumentText || kind == UDMenuArgumentCommand || kind == UDMenuArgumentSound;
}

/// "name:kind" (a ? after: optional).
+ (instancetype)argumentOfSignature:(NSString *)signature {
    UDMenuScriptArgument *argument = [[self alloc] init];
    NSArray<NSString *> *parts = [signature componentsSeparatedByString:@":"];
    NSString *kind = parts.count > 1 ? parts[1] : @"word";
    if ([kind hasSuffix:@"?"]) {
        argument.optional = YES;
        kind = [kind substringToIndex:kind.length - 1];
    }
    argument.name = parts[0];
    argument.wordCount = 1;
    static NSDictionary<NSString *, NSNumber *> *kinds;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        kinds = @{ @"word": @(UDMenuArgumentWord), @"number": @(UDMenuArgumentNumber), @"item": @(UDMenuArgumentItem),
                   @"menu": @(UDMenuArgumentMenu), @"cvar": @(UDMenuArgumentCvar), @"value": @(UDMenuArgumentValue),
                   @"text": @(UDMenuArgumentText), @"command": @(UDMenuArgumentCommand), @"sound": @(UDMenuArgumentSound),
                   @"shader": @(UDMenuArgumentShader), @"color": @(UDMenuArgumentColor), @"rect": @(UDMenuArgumentRect),
                   @"colorname": @(UDMenuArgumentColorName) };
    });
    if ([kind hasPrefix:@"numbers"]) {
        argument.kind = UDMenuArgumentNumber;
        argument.wordCount = (NSUInteger)MAX(1, [kind substringFromIndex:7].integerValue);
    } else {
        argument.kind = (UDMenuArgumentKind)(kinds[kind] ?: @(UDMenuArgumentWord)).integerValue;
        if (argument.kind == UDMenuArgumentColor || argument.kind == UDMenuArgumentRect) argument.wordCount = 4;
    }
    return argument;
}

- (NSString *)description {
    return self.name;
}

@end

@interface UDMenuScriptCommand ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite, copy) NSArray<UDMenuScriptArgument *> *arguments;
@property (nonatomic, readwrite, copy) NSString *summary;
@property (nonatomic, readwrite, getter=isGames) BOOL games;
@end

@implementation UDMenuScriptCommand

+ (instancetype)commandNamed:(NSString *)name arguments:(const char *)signature summary:(NSString *)summary games:(BOOL)games {
    UDMenuScriptCommand *command = [[self alloc] init];
    command.name = name;
    command.summary = summary;
    command.games = games;
    NSMutableArray<UDMenuScriptArgument *> *arguments = [NSMutableArray array];
    for (NSString *part in [@(signature ?: "") componentsSeparatedByString:@" "]) {
        if (part.length) [arguments addObject:[UDMenuScriptArgument argumentOfSignature:part]];
    }
    command.arguments = arguments;
    return command;
}

- (NSString *)syntax {
    NSMutableArray<NSString *> *words = [NSMutableArray arrayWithObject:self.name];
    for (UDMenuScriptArgument *argument in self.arguments) {
        [words addObject:argument.optional ? [NSString stringWithFormat:@"[%@]", argument.name] : argument.name];
    }
    return [words componentsJoinedByString:@" "];
}

- (NSString *)description {
    return self.syntax;
}

@end

@interface UDMenuCvar ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite, copy) NSString *defaultValue;
@property (nonatomic, readwrite, copy) NSString *module;
@end

@implementation UDMenuCvar
- (NSString *)description {
    return [NSString stringWithFormat:@"%@ \"%@\" (%@)", self.name, self.defaultValue, self.module];
}
@end

#pragma mark - Statements

@interface UDMenuScriptStatement ()
@property (nonatomic, readwrite, copy) NSArray<NSString *> *words;
@property (nonatomic, readwrite) NSRange range;
@property (nonatomic, readwrite) BOOL ended;
/// To its ';''s end (its range, where none follows).
@property (nonatomic) NSUInteger endWithSeparator;
@end

@implementation UDMenuScriptStatement
- (NSString *)description {
    return [self.words componentsJoinedByString:@" "];
}

- (NSArray<NSString *> *)valuesOfArguments:(NSArray<UDMenuScriptArgument *> *)arguments from:(NSUInteger)start
                                     limit:(NSUInteger)limit end:(NSUInteger *)end {
    NSArray<NSString *> *words = self.words;
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    NSUInteger at = start;
    for (UDMenuScriptArgument *argument in arguments) {
        if (values.count >= limit) break;
        NSMutableArray<NSString *> *own = [NSMutableArray array];
        for (NSUInteger k = 0; k < argument.wordCount && at < words.count; k++, at++) {
            [own addObject:[UDMenuScript stringOfWord:words[at]]];
        }
        [values addObject:[own componentsJoinedByString:@" "]];
    }
    if (end) *end = at;
    return values;
}

- (NSArray<NSString *> *)wordsWithArguments:(NSArray<UDMenuScriptArgument *> *)arguments from:(NSUInteger)start
                                     values:(NSArray<NSString *> *)values more:(NSString *)more {
    NSArray<NSString *> *before = self.words;
    NSMutableArray<NSString *> *words = [[before subarrayWithRange:NSMakeRange(0, MIN(start, before.count))] mutableCopy];
    NSUInteger at = start;
    NSMutableArray<NSString *> *pending = [NSMutableArray array];     // empty ones, written if one after is not
    NSCharacterSet *spaces = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    for (NSUInteger n = 0; n < arguments.count && n < values.count; n++) {
        UDMenuScriptArgument *argument = arguments[n];
        NSString *typed = [values[n] stringByTrimmingCharactersInSet:spaces];
        NSString *original = at < before.count ? before[at] : nil;
        at += argument.wordCount;
        if (typed.length == 0) {
            [pending addObject:@"\"\""];
            continue;
        }
        [words addObjectsFromArray:pending];
        [pending removeAllObjects];
        if (argument.wordCount == 1) {
            BOOL quoted = original ? [original hasPrefix:@"\""] : argument.writtenQuoted;
            [words addObject:[UDMenuScript wordOfString:typed quoted:quoted]];
        } else {
            for (NSString *word in [typed componentsSeparatedByCharactersInSet:spaces]) {
                if (word.length) [words addObject:word];
            }
        }
    }
    NSArray<NSString *> *rest = more ? [UDMenuKeyword wordsOfValue:more] : @[];
    if (rest.count) {
        [words addObjectsFromArray:pending];
        [words addObjectsFromArray:rest];
    }
    return words;
}

@end

static BOOL UDIsSpace(unichar c) {
    return c == ' ' || c == '\t' || c == '\n' || c == '\r';
}

@interface UDMenuScript ()
@property (nonatomic, readwrite, copy) NSString *text;
@property (nonatomic, readwrite, copy) NSArray<UDMenuScriptStatement *> *statements;
@property (nonatomic, strong) UDMenuDialect *dialect;
/// Inside the braces: from after '{' to before '}'.
@property (nonatomic) NSRange inside;
@end

@implementation UDMenuScript

- (instancetype)initWithText:(NSString *)text dialect:(UDMenuDialect *)dialect {
    self = [super init];
    if (self) {
        _text = [text copy] ?: @"";
        _dialect = dialect;
        [self _read];
    }
    return self;
}

- (void)_read {
    NSString *text = self.text;
    NSUInteger length = text.length;
    NSUInteger open = 0;
    while (open < length && UDIsSpace([text characterAtIndex:open])) open++;
    NSUInteger start = (open < length && [text characterAtIndex:open] == '{') ? open + 1 : 0;
    NSUInteger end = length;
    NSRange close = [text rangeOfString:@"}" options:NSBackwardsSearch];
    if (start > 0 && close.location != NSNotFound && close.location >= start) end = close.location;
    self.inside = NSMakeRange(start, end - start);

    BOOL separates = self.dialect.readsWithPrecompiler;
    NSMutableArray<UDMenuScriptStatement *> *statements = [NSMutableArray array];
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    NSUInteger first = NSNotFound, last = 0;
    NSUInteger at = start;
    while (at < end) {
        unichar c = [text characterAtIndex:at];
        if (UDIsSpace(c)) {
            at++;
            continue;
        }
        if (c == '/' && at + 1 < end && [text characterAtIndex:at + 1] == '/') {
            while (at < end && [text characterAtIndex:at] != '\n') at++;
            continue;
        }
        if (c == '/' && at + 1 < end && [text characterAtIndex:at + 1] == '*') {
            NSRange closing = [text rangeOfString:@"*/" options:0 range:NSMakeRange(at + 2, end - at - 2)];
            at = closing.location == NSNotFound ? end : NSMaxRange(closing);
            continue;
        }
        BOOL separator = c == ';' && (separates || at + 1 >= end || UDIsSpace([text characterAtIndex:at + 1]));
        if (separator) {
            if (words.count) {
                UDMenuScriptStatement *statement = [[UDMenuScriptStatement alloc] init];
                statement.words = words;
                statement.range = NSMakeRange(first, last - first);
                statement.ended = YES;
                statement.endWithSeparator = at + 1;
                [statements addObject:statement];
                words = [NSMutableArray array];
                first = NSNotFound;
            }
            at++;
            continue;
        }
        NSUInteger wordStart = at;
        if (c == '"') {
            NSRange quote = [text rangeOfString:@"\"" options:0 range:NSMakeRange(at + 1, end - at - 1)];
            at = quote.location == NSNotFound ? end : NSMaxRange(quote);
        } else {
            while (at < end) {
                unichar d = [text characterAtIndex:at];
                if (UDIsSpace(d) || (separates && (d == ';' || d == '"'))) break;
                at++;
            }
        }
        [words addObject:[text substringWithRange:NSMakeRange(wordStart, at - wordStart)]];
        if (first == NSNotFound) first = wordStart;
        last = at;
    }
    if (words.count) {
        UDMenuScriptStatement *statement = [[UDMenuScriptStatement alloc] init];
        statement.words = words;
        statement.range = NSMakeRange(first, last - first);
        statement.endWithSeparator = last;
        [statements addObject:statement];
    }
    self.statements = statements;
}

/// The whitespace just before @a location (back to a word, a brace, a ';').
- (NSUInteger)_spaceStartBefore:(NSUInteger)location {
    NSUInteger at = location;
    while (at > self.inside.location && UDIsSpace([self.text characterAtIndex:at - 1])) at--;
    return at;
}

- (NSString *)_spaceBefore:(NSUInteger)location {
    NSUInteger from = [self _spaceStartBefore:location];
    NSString *space = [self.text substringWithRange:NSMakeRange(from, location - from)];
    return space.length ? space : @" ";
}

- (NSString *)_replacing:(NSRange)range with:(NSString *)replacement {
    return [self.text stringByReplacingCharactersInRange:range withString:replacement];
}

- (NSString *)textReplacingStatementAtIndex:(NSUInteger)index withWords:(NSArray<NSString *> *)words {
    if (index >= self.statements.count) return self.text;
    return [self _replacing:self.statements[index].range with:[words componentsJoinedByString:@" "]];
}

- (NSString *)textInsertingWords:(NSArray<NSString *> *)words atIndex:(NSUInteger)index {
    NSString *joined = [words componentsJoinedByString:@" "];
    NSArray<UDMenuScriptStatement *> *statements = self.statements;
    if (self.inside.location == 0) {
        // not a block: made one
        return [NSString stringWithFormat:@"{ %@ }", joined];
    }
    if (statements.count == 0) {
        NSString *inside = [self.text substringWithRange:self.inside];
        NSRange newline = [inside rangeOfString:@"\n" options:NSBackwardsSearch];
        if (newline.location != NSNotFound) {
            // a step in from the closing brace's line
            NSString *indent = [inside substringFromIndex:NSMaxRange(newline)];
            return [self _replacing:self.inside with:[NSString stringWithFormat:@"\n%@\t%@\n%@", indent, joined, indent]];
        }
        return [self _replacing:self.inside with:[NSString stringWithFormat:@" %@ ", joined]];
    }
    if (index < statements.count) {
        UDMenuScriptStatement *before = statements[index];
        NSString *space = [self _spaceBefore:before.range.location];
        if (index == 0 && ![space containsString:@"\n"]) space = @" ";
        return [self _replacing:NSMakeRange(before.range.location, 0)
                           with:[NSString stringWithFormat:@"%@ ;%@", joined, space]];
    }
    UDMenuScriptStatement *last = statements.lastObject;
    NSString *space = [self _spaceBefore:last.range.location];
    if (last.ended) {
        return [self _replacing:NSMakeRange(last.endWithSeparator, 0) with:[NSString stringWithFormat:@"%@%@ ;", space, joined]];
    }
    return [self _replacing:NSMakeRange(NSMaxRange(last.range), 0) with:[NSString stringWithFormat:@" ;%@%@", space, joined]];
}

- (NSString *)textRemovingStatementAtIndex:(NSUInteger)index {
    NSArray<UDMenuScriptStatement *> *statements = self.statements;
    if (index >= statements.count) return self.text;
    UDMenuScriptStatement *statement = statements[index];
    if (index + 1 < statements.count) {
        // to the next one's start: the layout before it stays
        NSUInteger next = statements[index + 1].range.location;
        return [self _replacing:NSMakeRange(statement.range.location, next - statement.range.location) with:@""];
    }
    // the last: with the space before it (the brace's line stays as it is);
    // unended, the ';' that ended the one before it too
    NSUInteger from = [self _spaceStartBefore:statement.range.location];
    NSString *removed = [self _replacing:NSMakeRange(from, statement.endWithSeparator - from) with:@""];
    UDMenuScriptStatement *previous = index > 0 ? statements[index - 1] : nil;
    if (!statement.ended && previous.ended) {
        NSUInteger end = NSMaxRange(previous.range);
        removed = [removed stringByReplacingCharactersInRange:NSMakeRange(end, previous.endWithSeparator - end) withString:@""];
    }
    if (statements.count == 1) {
        UDMenuScript *empty = [[UDMenuScript alloc] initWithText:removed dialect:self.dialect];
        NSString *inside = [removed substringWithRange:empty.inside];
        if (![inside containsString:@"\n"] && empty.inside.location > 0) {
            return [removed stringByReplacingCharactersInRange:empty.inside withString:@" "];
        }
    }
    return removed;
}

- (NSString *)textMovingStatementAtIndex:(NSUInteger)from toIndex:(NSUInteger)to {
    if (from >= self.statements.count || from == to) return self.text;
    NSArray<NSString *> *words = self.statements[from].words;
    UDMenuScript *without = [[UDMenuScript alloc] initWithText:[self textRemovingStatementAtIndex:from] dialect:self.dialect];
    return [without textInsertingWords:words atIndex:MIN(to, without.statements.count)];
}

+ (NSString *)wordOfString:(NSString *)string quoted:(BOOL)quoted {
    NSString *plain = [string stringByReplacingOccurrencesOfString:@"\"" withString:@""];
    BOOL must = plain.length == 0;
    for (NSUInteger i = 0; i < plain.length && !must; i++) {
        unichar c = [plain characterAtIndex:i];
        must = UDIsSpace(c) || c == ';' || c == '{' || c == '}';
    }
    return (must || quoted) ? [NSString stringWithFormat:@"\"%@\"", plain] : plain;
}

+ (NSString *)stringOfWord:(NSString *)word {
    if (word.length >= 2 && [word hasPrefix:@"\""] && [word hasSuffix:@"\""]) {
        return [word substringWithRange:NSMakeRange(1, word.length - 2)];
    }
    if ([word hasPrefix:@"\""]) return [word substringFromIndex:1];
    return word;
}

@end

#pragma mark - The dialect's

/// What a dialect's lists are made of once, by its bit.
@interface UDMenuScriptTables : NSObject
@property (nonatomic, copy) NSArray<UDMenuScriptCommand *> *menuCommands;
@property (nonatomic, copy) NSArray<UDMenuScriptCommand *> *gameCommands;
@property (nonatomic, copy) NSDictionary<NSString *, UDMenuScriptCommand *> *menuByName, *gameByName;
@property (nonatomic, copy) NSArray<UDMenuCvar *> *cvars;
@property (nonatomic, copy) NSDictionary<NSString *, UDMenuCvar *> *cvarByName;
@end

@implementation UDMenuScriptTables
@end

static NSSortDescriptor *UDByName(void) {
    return [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES selector:@selector(caseInsensitiveCompare:)];
}

static NSArray<NSString *> *UDPresent(NSArray<NSString *> *names, NSArray<NSString *> *keywords) {
    NSMutableArray<NSString *> *present = [NSMutableArray array];
    for (NSString *keyword in keywords) {
        for (NSString *name in names) {
            if ([name caseInsensitiveCompare:keyword] == NSOrderedSame) {
                [present addObject:keyword];
                break;
            }
        }
    }
    return present;
}

@implementation UDMenuDialect (UDMenuScriptCommands)

- (UDMenuScriptTables *)_scriptTables {
    static NSMutableDictionary<NSNumber *, UDMenuScriptTables *> *all;
    @synchronized ([UDMenuScriptTables class]) {
        if (all == nil) all = [NSMutableDictionary dictionary];
        UDMenuScriptTables *tables = all[@(self.bit)];
        if (tables) return tables;
        tables = [[UDMenuScriptTables alloc] init];

        NSMutableArray<UDMenuScriptCommand *> *menu = [NSMutableArray array];
        NSMutableDictionary<NSString *, UDMenuScriptCommand *> *menuByName = [NSMutableDictionary dictionary];
        for (NSString *name in self.scriptCommands) {
            const char *arguments = "", *summary = "";
            for (int i = 0; UDMenuCommandSignatures[i].name; i++) {
                if (strcasecmp(UDMenuCommandSignatures[i].name, name.UTF8String) == 0) {
                    arguments = UDMenuCommandSignatures[i].arguments;
                    summary = UDMenuCommandSignatures[i].summary;
                    break;
                }
            }
            UDMenuScriptCommand *command = [UDMenuScriptCommand commandNamed:name arguments:arguments summary:@(summary) games:NO];
            [menu addObject:command];
            menuByName[name.lowercaseString] = command;
        }
        tables.menuCommands = menu;
        tables.menuByName = menuByName;

        NSMutableArray<UDMenuScriptCommand *> *game = [NSMutableArray array];
        NSMutableDictionary<NSString *, UDMenuScriptCommand *> *gameByName = [NSMutableDictionary dictionary];
        for (int i = 0; UDMenuGameScripts[i].name; i++) {
            if (!(UDMenuGameScripts[i].dialects & self.bit)) continue;
            NSString *name = @(UDMenuGameScripts[i].name);
            if (gameByName[name.lowercaseString]) continue;
            UDMenuScriptCommand *command = [UDMenuScriptCommand commandNamed:name arguments:UDMenuGameScripts[i].arguments
                                                                    summary:@"The game's own (its UI module's)." games:YES];
            [game addObject:command];
            gameByName[name.lowercaseString] = command;
        }
        [game sortUsingDescriptors:@[UDByName()]];
        tables.gameCommands = game;
        tables.gameByName = gameByName;

        NSMutableArray<UDMenuCvar *> *cvars = [NSMutableArray array];
        NSMutableDictionary<NSString *, UDMenuCvar *> *cvarByName = [NSMutableDictionary dictionary];
        for (int i = 0; UDMenuGameCvars[i].name; i++) {
            if (!(UDMenuGameCvars[i].dialects & self.bit)) continue;
            UDMenuCvar *cvar = [[UDMenuCvar alloc] init];
            cvar.name = @(UDMenuGameCvars[i].name);
            cvar.defaultValue = [[NSString alloc] initWithBytes:UDMenuGameCvars[i].defaultValue
                                                         length:strlen(UDMenuGameCvars[i].defaultValue)
                                                       encoding:NSISOLatin1StringEncoding] ?: @"";
            cvar.module = @(UDMenuGameCvars[i].module);
            if (cvarByName[cvar.name.lowercaseString]) continue;
            [cvars addObject:cvar];
            cvarByName[cvar.name.lowercaseString] = cvar;
        }
        [cvars sortUsingDescriptors:@[UDByName()]];
        tables.cvars = cvars;
        tables.cvarByName = cvarByName;
        all[@(self.bit)] = tables;
        return tables;
    }
}

- (NSArray<UDMenuScriptCommand *> *)menuScriptCommands {
    return [self _scriptTables].menuCommands;
}

- (NSArray<UDMenuScriptCommand *> *)gameScriptCommands {
    return [self _scriptTables].gameCommands;
}

- (NSString *)gameScriptWord {
    return @"uiScript";
}

- (UDMenuScriptCommand *)menuScriptCommandNamed:(NSString *)name {
    return [self _scriptTables].menuByName[name.lowercaseString];
}

- (UDMenuScriptCommand *)gameScriptCommandNamed:(NSString *)name {
    return [self _scriptTables].gameByName[name.lowercaseString];
}

- (UDMenuScriptCommand *)commandOfStatement:(UDMenuScriptStatement *)statement argumentStart:(NSUInteger *)start {
    NSArray<NSString *> *words = statement.words;
    if (words.count == 0) return nil;
    // Item_RunScript's String_Parse: a quoted command is its string
    UDMenuScriptCommand *command = [self menuScriptCommandNamed:[UDMenuScript stringOfWord:words[0]]];
    if (command) {
        if (start) *start = 1;
        return command;
    }
    if (words.count > 1) {
        command = [self gameScriptCommandNamed:[UDMenuScript stringOfWord:words[1]]];
        if (command) {
            if (start) *start = 2;
            return command;
        }
    }
    return nil;
}

- (NSArray<NSString *> *)menuScriptKeywords {
    return UDPresent(self.menuKeywords, @[ @"onOpen", @"onClose", @"onESC", @"onAccept", @"onROQDone" ]);
}

- (NSArray<NSString *> *)itemScriptKeywords {
    return UDPresent(self.itemKeywords, @[ @"action", @"accept", @"onFocus", @"leaveFocus", @"mouseEnter", @"mouseExit",
                                           @"mouseEnterText", @"mouseExitText", @"selectNext", @"selectPrev", @"doubleclick" ]);
}

- (NSArray<UDMenuCvar *> *)cvars {
    return [self _scriptTables].cvars;
}

- (UDMenuCvar *)cvarNamed:(NSString *)name {
    return [self _scriptTables].cvarByName[name.lowercaseString];
}

@end

@implementation UDMenuDisplay (UDMenuScriptCommands)

/// @a name noted as named at @a place, where it was not before.
static void UDNoteCvar(NSMutableDictionary<NSString *, NSString *> *cvars, NSMutableSet<NSString *> *seen,
                       NSString *name, NSString *place) {
    name = [UDMenuScript stringOfWord:name ?: @""];
    if (name.length == 0 || [name hasPrefix:@"*"] || [seen containsObject:name.lowercaseString]) return;
    [seen addObject:name.lowercaseString];
    cvars[name] = place;
}

/// The cvars @a script's statements name.
static void UDNoteScriptCvars(NSMutableDictionary<NSString *, NSString *> *cvars, NSMutableSet<NSString *> *seen,
                              NSString *script, UDMenuDialect *dialect, NSString *place) {
    if (script.length == 0) return;
    // the script as it runs: its braces off, its ';' words of their own
    UDMenuScript *read = [[UDMenuScript alloc] initWithText:[NSString stringWithFormat:@"{ %@ }", script] dialect:dialect];
    for (UDMenuScriptStatement *statement in read.statements) {
        NSUInteger start = 0;
        UDMenuScriptCommand *command = [dialect commandOfStatement:statement argumentStart:&start];
        NSUInteger at = start;
        for (UDMenuScriptArgument *argument in command.arguments) {
            if (argument.kind == UDMenuArgumentCvar && at < statement.words.count) {
                UDNoteCvar(cvars, seen, statement.words[at], place);
            }
            at += argument.wordCount;
        }
    }
}

- (NSDictionary<NSString *, NSString *> *)cvarsNamedInMenus {
    NSMutableDictionary<NSString *, NSString *> *cvars = [NSMutableDictionary dictionary];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    UDMenuDialect *dialect = self.dialect;
    for (UDMenu *menu in self.menus) {
        NSString *menuName = menu->name.length ? menu->name : @"a menu";
        for (NSString *script in @[ menu->onOpen ?: @"", menu->onClose ?: @"", menu->onESC ?: @"", menu->onAccept ?: @"",
                                    menu->onROQDone ?: @"" ]) {
            UDNoteScriptCvars(cvars, seen, script, dialect, menuName);
        }
        for (UDMenuItem *item in menu.items) {
            NSString *place = [NSString stringWithFormat:@"%@, item %@", menuName, item->name.length ? item->name : @"(no name)"];
            UDNoteCvar(cvars, seen, item->cvar, place);
            UDNoteCvar(cvars, seen, item->cvarTest, place);
            NSMutableArray<NSString *> *scripts = [NSMutableArray arrayWithObjects:item->action ?: @"", item->onFocus ?: @"",
                                                   item->leaveFocus ?: @"", item->mouseEnter ?: @"", item->mouseExit ?: @"",
                                                   item->mouseEnterText ?: @"", item->mouseExitText ?: @"", item->accept ?: @"",
                                                   item->selectionNext ?: @"", item->selectionPrev ?: @"", nil];
            if ([item->typeData isKindOfClass:[UDMenuListBox class]]) {
                [scripts addObject:((UDMenuListBox *)item->typeData)->doubleClick ?: @""];
            }
            for (NSString *script in scripts) UDNoteScriptCvars(cvars, seen, script, dialect, place);
        }
    }
    return cvars;
}

- (NSArray<NSString *> *)cvarNamesWithDetails:(NSMutableArray<NSString *> *)details {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    UDMenuDialect *dialect = self.dialect ?: [UDMenuDialect teamArena];
    for (UDMenuCvar *cvar in dialect.cvars) {
        [names addObject:cvar.name];
        [details addObject:[NSString stringWithFormat:@"%@, default “%@”", cvar.module, cvar.defaultValue]];
    }
    NSDictionary<NSString *, NSString *> *named = [self cvarsNamedInMenus];
    for (NSString *name in [named.allKeys sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)]) {
        if ([dialect cvarNamed:name]) continue;
        [names addObject:name];
        [details addObject:[NSString stringWithFormat:@"named in %@", named[name]]];
    }
    return names;
}

- (NSArray<NSString *> *)menuNamesWithFiles:(NSMutableArray<NSString *> *)files {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (UDMenu *menu in self.menus) {
        if (menu->name.length == 0) continue;
        [names addObject:menu->name];
        [files addObject:menu.fileName.lastPathComponent ?: @""];
    }
    return names;
}

@end
