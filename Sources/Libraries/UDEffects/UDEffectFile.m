/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectFile.m
 */

#import "UDEffectFile.h"

@interface UDEffectFile ()
@property (nonatomic, strong) NSData *text;
@property (nonatomic, strong) UDGPGroup *topLevel;
@property (nonatomic) BOOL complete;
@property (nonatomic, strong) UDEffectTemplate *singlePlayer;
@property (nonatomic, strong) UDEffectTemplate *multiplayer;
@property (nonatomic, strong) NSArray<UDConfigProblem *> *problems;
@end

@implementation UDEffectFile

+ (instancetype)fileOfText:(NSData *)text files:(id<UDEffectFiles>)files {
    UDEffectFile *file = [[self alloc] init];
    file.text = [text copy];
    BOOL complete = NO;
    file.topLevel = [UDGPGroup topLevelOfText:text complete:&complete];
    file.complete = complete;
    file.singlePlayer = [UDEffectTemplate templateOfTopLevel:file.topLevel dialect:[UDEffectDialect singlePlayer] files:files];
    file.multiplayer = [UDEffectTemplate templateOfTopLevel:file.topLevel dialect:[UDEffectDialect multiplayer] files:files];
    [file mergeProblems];
    return file;
}

- (UDEffectTemplate *)templateOfDialect:(UDEffectDialect *)dialect {
    return dialect.isMultiplayer ? _multiplayer : _singlePlayer;
}

static NSString *UDProblemKey(UDConfigProblem *problem) {
    return [NSString stringWithFormat:@"%lu %@", (unsigned long)problem.location, problem.message];
}

/// The two games' problems, one where both have it: at one place, single
/// player's own first, then multiplayer's, then both's.
- (void)mergeProblems {
    NSMutableSet<NSString *> *multiplayers = [NSMutableSet set];
    for (UDConfigProblem *problem in _multiplayer.problems) [multiplayers addObject:UDProblemKey(problem)];
    NSMutableSet<NSString *> *singles = [NSMutableSet set];
    for (UDConfigProblem *problem in _singlePlayer.problems) [singles addObject:UDProblemKey(problem)];

    NSMutableArray<UDConfigProblem *> *singleOnly = [NSMutableArray array], *multiOnly = [NSMutableArray array];
    NSMutableArray<UDConfigProblem *> *both = [NSMutableArray array];
    for (UDConfigProblem *problem in _singlePlayer.problems) {
        if ([multiplayers containsObject:UDProblemKey(problem)]) {
            [both addObject:problem];
        } else {
            [singleOnly addObject:[[UDConfigProblem alloc] initWithMessage:[@"Single player: " stringByAppendingString:problem.message]
                                                                  location:problem.location error:problem.isError]];
        }
    }
    for (UDConfigProblem *problem in _multiplayer.problems) {
        if ([singles containsObject:UDProblemKey(problem)]) continue;
        [multiOnly addObject:[[UDConfigProblem alloc] initWithMessage:[@"Multiplayer: " stringByAppendingString:problem.message]
                                                             location:problem.location error:problem.isError]];
    }
    if (!_complete) {
        UDGPGroup *open = [self openGroupIn:_topLevel];
        NSUInteger at = open.name ? open.name.range.location : _text.length;
        [both addObject:[[UDConfigProblem alloc] initWithMessage:
            @"This is never closed: the game reads what comes before it, and nothing from here on." location:at error:NO]];
    }
    NSMutableArray<UDConfigProblem *> *problems = [NSMutableArray array];
    [problems addObjectsFromArray:singleOnly];
    [problems addObjectsFromArray:multiOnly];
    [problems addObjectsFromArray:both];
    UDSortProblemsStably(problems);
    _problems = problems;
}

/// The group (or list's pair) the text ends in.
- (UDGPGroup *)openGroupIn:(UDGPGroup *)group {
    UDGPGroup *last = group.subGroups.lastObject;
    if (last && !last.close) return [self openGroupIn:last];
    return group;
}

- (UDGPGroup *)groupAt:(NSUInteger)location {
    UDGPGroup *group = _topLevel;
    BOOL deeper = YES;
    while (deeper) {
        deeper = NO;
        for (UDGPGroup *sub in group.subGroups) {
            NSRange range = sub.range;
            if (location >= range.location && location <= NSMaxRange(range)) {
                group = sub;
                deeper = YES;
                break;
            }
        }
    }
    return group;
}

- (UDGPValue *)pairAt:(NSUInteger)location {
    for (UDGPValue *pair in [self groupAt:location].pairs) {
        NSRange range = pair.range;
        if (location >= range.location && location <= NSMaxRange(range)) return pair;
    }
    return nil;
}

// ---------------------------------------------------------------------------
// MARK: - Editing
// ---------------------------------------------------------------------------

+ (BOOL)isValue:(NSString *)value {
    if (value.length == 0) return NO;
    if ([value rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet]].location != NSNotFound) return NO;
    if ([value rangeOfString:@"//"].location != NSNotFound || [value rangeOfString:@"/*"].location != NSNotFound) return NO;
    unichar first = [value characterAtIndex:0];
    if (first <= ' ' || first == '"') return NO;
    // what GetToken would take for a group's or list's brace
    NSString *trimmed = [value stringByTrimmingCharactersInSet:[NSCharacterSet controlCharacterSet]];
    for (NSString *brace in @[ @"{", @"}", @"[", @"]" ]) {
        if ([trimmed isEqualToString:brace]) return NO;
    }
    return YES;
}

/// A name GetToken reads as one word.
static BOOL UDIsName(NSString *name) {
    if (name.length == 0) return NO;
    for (NSUInteger i = 0; i < name.length; i++) {
        unichar c = [name characterAtIndex:i];
        if (c <= ' ' || c == '"') return NO;
    }
    return ![name isEqualToString:@"}"] && ![name hasPrefix:@"//"] && ![name hasPrefix:@"/*"];
}

/// The primitive's group @a group is in (or is); nil for the top level.
- (nullable UDGPGroup *)primitiveGroupOf:(UDGPGroup *)group {
    UDGPGroup *primitive = nil;
    for (UDGPGroup *g = group; g != nil && g != _topLevel; g = g.parent) primitive = g;
    return primitive;
}

/// @a edit made: the text, every token and problem moved; @a removed (a
/// pair or group the edit took out) out of the tree; what the edit writes,
/// if @a writes, read in @a group; the primitive's group it is in read
/// again by both games.
- (UDTextEdit *)make:(UDTextEdit *)edit inGroup:(UDGPGroup *)group removing:(nullable id)removed writes:(BOOL)writes {
    if ([removed isKindOfClass:[UDGPValue class]]) [group removePair:removed];
    else if ([removed isKindOfClass:[UDGPGroup class]]) [group removeSubGroup:removed];
    [_topLevel followEdit:edit];
    [_singlePlayer followEdit:edit];
    [_multiplayer followEdit:edit];
    _text = [edit applyTo:_text];
    if (writes) [group insertBodyOfText:UDLatin1Data(edit.replacement) at:edit.range.location];
    UDGPGroup *primitive = [self primitiveGroupOf:group];
    NSMutableArray *changed = [NSMutableArray array];
    if (primitive) [changed addObject:primitive];
    if (primitive == nil && writes) {
        // primitives added: their groups, read
        NSRange written = NSMakeRange(edit.range.location, edit.replacementLength);
        for (UDGPGroup *added in _topLevel.subGroups) {
            if (NSLocationInRange(added.name.range.location, written)) [changed addObject:added];
        }
    }
    [_singlePlayer updateWithChangedGroups:changed];
    [_multiplayer updateWithChangedGroups:changed];
    [self mergeProblems];
    return edit;
}

/// Where a line goes at @a group's end, and the blanks it starts with.
- (NSUInteger)endOfGroup:(UDGPGroup *)group indent:(NSString **)indent prefix:(NSString **)prefix {
    if (group == _topLevel || group.close == nil) {
        // the text's end, on a line of its own
        NSUInteger at = group == _topLevel ? _text.length : NSMaxRange(group.range);
        BOOL broken = at > 0 && ((const char *)_text.bytes)[at - 1] != '\n';
        *indent = group == _topLevel ? @"" : [UDConfigIndentAt(_text, group.name.range.location) stringByAppendingString:@"\t"];
        *prefix = broken ? @"\n" : @"";
        return at;
    }
    NSUInteger close = group.close.range.location;
    NSString *closeIndent = UDConfigIndentAt(_text, close);
    NSUInteger lineStart = close;
    const char *bytes = _text.bytes;
    while (lineStart > 0 && bytes[lineStart - 1] != '\n') lineStart--;
    *indent = [UDConfigIndentAt(_text, group.name.range.location) stringByAppendingString:@"\t"];
    if (lineStart + closeIndent.length == close) {
        // the brace on a line of its own: before that line
        *prefix = @"";
        return lineStart;
    }
    // after what is before the brace on its line
    *prefix = @"\n";
    return close;
}

/// @a lines (each without its line break) at @a group's end.
- (UDTextEdit *)addLines:(NSArray<NSString *> *)lines toGroup:(UDGPGroup *)group {
    NSString *indent, *prefix;
    NSUInteger at = [self endOfGroup:group indent:&indent prefix:&prefix];
    NSMutableString *text = [prefix mutableCopy];
    for (NSString *line in lines) [text appendFormat:@"%@%@\n", line.length ? indent : @"", line];
    if (group != _topLevel && group.close != nil && [prefix isEqualToString:@"\n"]) {
        [text appendString:UDConfigIndentAt(_text, group.name.range.location)];
    }
    // what is read starts at the first line's first token
    NSUInteger start = at + prefix.length + indent.length;
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(at, 0) replacement:text tokenStart:start];
    return [self make:edit inGroup:group removing:nil writes:YES];
}

/// The lines of a list: its name, "[", a value a line, "]".
static NSArray<NSString *> *UDListLines(NSString *key, NSArray<NSString *> *values) {
    NSMutableArray *lines = [NSMutableArray arrayWithObjects:key, @"[", nil];
    for (NSString *value in values) [lines addObject:[@"\t" stringByAppendingString:value]];
    [lines addObject:@"]"];
    return lines;
}

- (UDTextEdit *)setValue:(NSString *)value ofKey:(NSString *)key inGroup:(UDGPGroup *)group problem:(NSString **)problem {
    if (!UDIsName(key) || ![UDEffectFile isValue:value]) {
        if (problem) *problem = @"A value is written on one line, without a comment, a quote or a lone brace.";
        return nil;
    }
    UDGPValue *pair = [group pairNamed:key];
    if (pair == nil) return [self addLines:@[ [NSString stringWithFormat:@"%@ %@", key, value] ] toGroup:group];
    if (pair.open == nil && pair.values.count == 1) {
        // its value written over: one token
        UDConfigToken *token = pair.values[0];
        if ([token.text isEqualToString:value]) return [[UDTextEdit alloc] initWithRange:NSMakeRange(token.range.location, 0)
                                                                            replacement:@"" tokenStart:token.range.location];
        UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:token.range replacement:value tokenStart:token.range.location];
        token.text = value;     // its range follows the edit as one holding it does: the new value's
        return [self make:edit inGroup:group removing:nil writes:NO];
    }
    // a list (or a pair the text ends in): the pair written over
    NSString *text = [NSString stringWithFormat:@"%@ %@", pair.name.text, value];
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:pair.range replacement:text tokenStart:pair.range.location];
    return [self make:edit inGroup:group removing:pair writes:YES];
}

- (UDTextEdit *)setValues:(NSArray<NSString *> *)values ofKey:(NSString *)key inGroup:(UDGPGroup *)group problem:(NSString **)problem {
    if (!UDIsName(key)) {
        if (problem) *problem = @"A name is one word.";
        return nil;
    }
    for (NSString *value in values) {
        if (![UDEffectFile isValue:value]) {
            if (problem) *problem = @"A value is written on one line, without a comment, a quote or a lone brace.";
            return nil;
        }
    }
    UDGPValue *pair = [group pairNamed:key];
    if (pair == nil) return [self addLines:UDListLines(key, values) toGroup:group];
    // the pair written over: its lines from its name, indented as it is
    NSString *indent = UDConfigIndentAt(_text, pair.name.range.location);
    NSArray<NSString *> *lines = UDListLines(pair.name.text, values);
    NSMutableString *text = [NSMutableString stringWithString:lines[0]];
    for (NSUInteger i = 1; i < lines.count; i++) [text appendFormat:@"\n%@%@", indent, lines[i]];
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:pair.range replacement:text tokenStart:pair.range.location];
    return [self make:edit inGroup:group removing:pair writes:YES];
}

- (UDTextEdit *)removeKey:(NSString *)key inGroup:(UDGPGroup *)group {
    UDGPValue *pair = [group pairNamed:key];
    if (pair == nil) return nil;
    NSRange lines = UDConfigLinesOf(_text, pair.range);
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:lines replacement:@"" tokenStart:NSNotFound];
    return [self make:edit inGroup:group removing:pair writes:NO];
}

- (UDTextEdit *)addGroupNamed:(NSString *)name toGroup:(UDGPGroup *)group problem:(NSString **)problem {
    if (!UDIsName(name)) {
        if (problem) *problem = @"A name is one word.";
        return nil;
    }
    return [self addLines:@[ name, @"{", @"}" ] toGroup:group];
}

- (UDTextEdit *)removeGroup:(UDGPGroup *)group {
    UDGPGroup *parent = group.parent ?: _topLevel;
    NSRange lines = UDConfigLinesOf(_text, group.range);
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:lines replacement:@"" tokenStart:NSNotFound];
    return [self make:edit inGroup:parent removing:group writes:NO];
}

- (UDTextEdit *)duplicateGroup:(UDGPGroup *)group {
    UDGPGroup *parent = group.parent ?: _topLevel;
    NSRange lines = UDConfigLinesOf(_text, group.range);
    NSString *copy = UDLatin1String(_text, lines);
    // after them: they hold the line break before them (the file's first line's after them)
    return [self insertText:copy at:NSMaxRange(lines) inGroup:parent];
}

- (UDTextEdit *)insertText:(NSString *)text at:(NSUInteger)location inGroup:(UDGPGroup *)group {
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(location, 0) replacement:text tokenStart:location];
    return [self make:edit inGroup:group removing:nil writes:YES];
}

@end
