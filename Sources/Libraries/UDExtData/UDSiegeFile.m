/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDSiegeFile.m — a siege file as multiplayer asks for what is in it: two
 * scans of a text, one finding a group by its name, one a key's value, each
 * from the text's start (docs/specs/jka/extdata.md, "Siege files"). The
 * file's structure is what the value scan passes over; its problems what
 * the game's questions run into, the first failure stopping it.
 */

#import "UDSiegeFile.h"
#import "UDExtFileReading.h"


#pragma mark - What the scans say

/// The game's questions' messages, and whether it has stopped.
@interface UDSiegeScan : NSObject
@property (nonatomic, readonly) NSMutableArray<UDConfigProblem *> *problems;
@property (nonatomic, readonly, getter=isStopped) BOOL stopped;
/// An error that stops the game (said only when it has not stopped).
- (void)stopWith:(NSString *)message at:(NSUInteger)location;
/// An error the game goes on after.
- (void)addError:(NSString *)message at:(NSUInteger)location;
- (void)addWarning:(NSString *)message at:(NSUInteger)location;
@end

@implementation UDSiegeScan

- (instancetype)init {
    self = [super init];
    if (self) _problems = [NSMutableArray array];
    return self;
}

- (void)stopWith:(NSString *)message at:(NSUInteger)location {
    if (_stopped) return;
    _stopped = YES;
    [self addError:message at:location];
}

- (void)addError:(NSString *)message at:(NSUInteger)location {
    [_problems addObject:[[UDConfigProblem alloc] initWithMessage:message location:location error:YES]];
}

- (void)addWarning:(NSString *)message at:(NSUInteger)location {
    [_problems addObject:[[UDConfigProblem alloc] initWithMessage:message location:location error:NO]];
}

@end

#pragma mark - The buffer

@class UDSiegeWalk;

/// A group found by its name: its name's bytes, its braces (close
/// NSNotFound where it has none), indices in the text scanned.
typedef struct {
    NSUInteger nameStart, nameEnd, open, close;
} UDSiegeFound;

/// A value read: its bytes (from its opening quote to after its closing
/// one), and what the game takes of them (between the quotes).
typedef struct {
    NSUInteger start, end, textStart, textEnd;
} UDSiegeValueSpan;

/// What the game scans: its bytes (a 0 after them) and where in the file
/// each one is (a group's text has its tabs made spaces, its braces gone).
@interface UDSiegeBuffer : NSObject {
@public
    char *s;
    NSUInteger *at;
    NSUInteger length;
}
- (instancetype)initWithLength:(NSUInteger)count;
- (BOOL)_word:(NSString *)word is:(NSString *)name;
- (BOOL)_commentAt:(NSUInteger)i;
- (NSUInteger)_closeOf:(NSUInteger)open;
/// Where in the file byte @a i is (its end's for its 0).
- (NSUInteger)locationOf:(NSUInteger)i;
/// A group's text: the bytes from @a from to @a to, tabs made spaces.
- (UDSiegeBuffer *)groupTextFrom:(NSUInteger)from to:(NSUInteger)to;
/// The group named @a name (case ignored), as the game looks for it; NO for
/// none, or a failure (said to @a scan).
- (BOOL)findGroupNamed:(NSString *)name scan:(UDSiegeScan *)scan found:(UDSiegeFound *)found;
- (NSString *)stringFrom:(NSUInteger)from to:(NSUInteger)to;
/// The value after a key whose end is at @a i: YES where one is read. With
/// @a scan, a failure is said to it (and there is no value); without, a
/// value the text ends in is what was read of it.
- (BOOL)_valueAt:(NSUInteger)i key:(NSString *)key scan:(nullable UDSiegeScan *)scan span:(UDSiegeValueSpan *)span;
@end

@interface UDSiegeBuffer (UDSiegeValueScan)
/// The value of @a key, as the game looks for it; nil for none, or a
/// failure (said to @a scan).
- (nullable NSString *)valueOf:(NSString *)key scan:(UDSiegeScan *)scan;
/// The text's groups and pairs, as the value scan passes over them.
- (void)walkInto:(UDSiegeWalk *)walk;
/// The value scan: for @a key (with @a scan, into @a span), or over the
/// whole text for @a walk.
- (BOOL)_scanFor:(nullable NSString *)key scan:(nullable UDSiegeScan *)scan walk:(nullable UDSiegeWalk *)walk
            span:(UDSiegeValueSpan *)span;
@end

static BOOL UDS_IsLine(char c) {
    return c == '\n' || c == '\r';
}

@implementation UDSiegeBuffer

- (instancetype)initWithLength:(NSUInteger)count {
    self = [super init];
    if (self) {
        s = calloc(count + 1, 1);
        at = calloc(count + 1, sizeof(NSUInteger));
        length = count;
    }
    return self;
}

- (void)dealloc {
    free(s);
    free(at);
}

- (NSUInteger)locationOf:(NSUInteger)i {
    return at[MIN(i, length)];
}

- (UDSiegeBuffer *)groupTextFrom:(NSUInteger)from to:(NSUInteger)to {
    UDSiegeBuffer *out = [[UDSiegeBuffer alloc] initWithLength:to - from];
    for (NSUInteger i = from, j = 0; i < to; i++, j++) {
        out->s[j] = s[i] == '\t' ? ' ' : s[i];
        out->at[j] = at[i];
    }
    out->at[to - from] = [self locationOf:to];
    return out;
}

- (NSString *)stringFrom:(NSUInteger)from to:(NSUInteger)to {
    return [[NSString alloc] initWithBytes:s + from length:to - from encoding:NSISOLatin1StringEncoding] ?: @"";
}

- (BOOL)_commentAt:(NSUInteger)i {
    return i + 1 < length && s[i] == '/' && s[i + 1] == '/';
}

/// The '}' matching the '{' at @a open, NSNotFound for none.
- (NSUInteger)_closeOf:(NSUInteger)open {
    NSInteger depth = 0;
    for (NSUInteger i = open; i < length; i++) {
        if (s[i] == '{') depth++;
        else if (s[i] == '}' && --depth == 0) return i;
    }
    return NSNotFound;
}

- (BOOL)_word:(NSString *)word is:(NSString *)name {
    return name.length > 0 && [word caseInsensitiveCompare:name] == NSOrderedSame;
}

#pragma mark Finding a group

- (BOOL)findGroupNamed:(NSString *)name scan:(UDSiegeScan *)scan found:(UDSiegeFound *)found {
    if (scan.isStopped) return NO;
    NSUInteger i = 0;
    while (i < length) {
        char c = s[i];
        if (c == ' ' || c == '\t' || UDS_IsLine(c) || c == '}') {
            i++;
            continue;
        }
        if ([self _commentAt:i]) {
            // to the line's end, or a tab
            while (i < length && !UDS_IsLine(s[i]) && s[i] != '\t') i++;
            continue;
        }
        if (c == '{') {
            NSUInteger close = [self _closeOf:i];
            if (close == NSNotFound) {
                [scan stopWith:[NSString stringWithFormat:@"a '{' is never closed (looking for group '%@')", name]
                            at:[self locationOf:length]];
                return NO;
            }
            i = close + 1;
            continue;
        }
        NSUInteger start = i;
        while (i < length && s[i] != ' ' && s[i] != '\t' && !UDS_IsLine(s[i]) && s[i] != '{' && ![self _commentAt:i]) i++;
        NSUInteger end = i;
        if ([self _commentAt:i]) {
            while (i < length && !UDS_IsLine(s[i])) i++;
            while (i < length && UDS_IsLine(s[i])) i++;
        }
        if (i >= length) {
            [scan stopWith:[NSString stringWithFormat:@"the file ends while looking for group '%@'", name]
                        at:[self locationOf:length]];
            return NO;
        }
        while (i < length && (s[i] == ' ' || s[i] == '\t' || UDS_IsLine(s[i]))) i++;
        if (i < length && s[i] == '{') {
            NSUInteger close = [self _closeOf:i];
            if ([self _word:[self stringFrom:start to:end] is:name]) {
                if (close == NSNotFound) {
                    [scan stopWith:[NSString stringWithFormat:@"group '%@' has no closing '}'", name] at:[self locationOf:i]];
                    return NO;
                }
                *found = (UDSiegeFound){ start, end, i, close };
                return YES;
            }
            if (close == NSNotFound) {
                [scan stopWith:[NSString stringWithFormat:@"a '{' is never closed (looking for group '%@')", name]
                            at:[self locationOf:length]];
                return NO;
            }
            // and one byte more after its '}'
            i = close + 2;
            continue;
        }
        while (i < length && !UDS_IsLine(s[i])) i++;
    }
    return NO;
}

#pragma mark Finding a value

- (BOOL)_valueAt:(NSUInteger)i key:(NSString *)key scan:(UDSiegeScan *)scan span:(UDSiegeValueSpan *)span {
    while (i < length && (s[i] == ' ' || s[i] == '\t' || UDS_IsLine(s[i]))) i++;
    if (i >= length) {
        [scan stopWith:[NSString stringWithFormat:@"the file ends before the value of '%@'", key] at:[self locationOf:length]];
        return NO;
    }
    NSUInteger start = i;
    if (s[i] == '"') {
        i++;
        while (i < length && s[i] != '"') i++;
        if (i >= length) {
            if (scan) {
                [scan stopWith:[NSString stringWithFormat:@"the value of '%@' has no closing quote", key]
                            at:[self locationOf:start]];
                return NO;
            }
            *span = (UDSiegeValueSpan){ start, length, start + 1, length };
            return YES;
        }
        *span = (UDSiegeValueSpan){ start, i + 1, start + 1, i };
        return YES;
    }
    // a tab does not end it
    while (i < length && s[i] != ' ' && !UDS_IsLine(s[i]) && ![self _commentAt:i]) i++;
    if (i >= length && scan) {
        [scan stopWith:[NSString stringWithFormat:@"the value of '%@' runs to the end of the file: end its line", key]
                    at:[self locationOf:start]];
        return NO;
    }
    *span = (UDSiegeValueSpan){ start, i, start, i };
    return YES;
}

@end

#pragma mark - The model

@interface UDSiegePair ()
@property (nonatomic, readwrite) UDConfigToken *keyToken;
@property (nonatomic, readwrite, nullable) UDConfigToken *valueToken;
@property (nonatomic, readwrite, copy) NSString *value;
@property (nonatomic, readwrite, nullable) UDExtKey *key;
@end

@implementation UDSiegePair

- (NSString *)description {
    return [NSString stringWithFormat:@"%@ %@", self.keyToken.text, self.value];
}

@end

@interface UDSiegeGroup ()
@property (nonatomic, readwrite, nullable) UDConfigToken *nameToken;
@property (nonatomic, readwrite) UDSiegeRole role;
@property (nonatomic, readwrite, nullable) UDConfigToken *openToken;
@property (nonatomic, readwrite, nullable) UDConfigToken *closeToken;
@property (nonatomic, readwrite) NSArray<UDSiegePair *> *pairs;
@property (nonatomic, readwrite) NSArray<UDSiegeGroup *> *groups;
@property (nonatomic, readwrite) NSRange range;
@end

@implementation UDSiegeGroup

- (NSString *)name {
    return self.nameToken.text ?: @"";
}

- (UDSiegePair *)pairNamed:(NSString *)key {
    for (UDSiegePair *pair in self.pairs) {
        if ([pair.keyToken.text caseInsensitiveCompare:key] == NSOrderedSame) return pair;
    }
    return nil;
}

- (UDSiegeGroup *)groupNamed:(NSString *)name {
    for (UDSiegeGroup *group in self.groups) {
        if ([group.name caseInsensitiveCompare:name] == NSOrderedSame) return group;
    }
    return nil;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@ %@ %@", self.name, self.pairs, self.groups];
}

@end

/// A text's groups and pairs as the value scan passes over them: each word
/// it compares that is not in the last pair's value a pair (with the value
/// the game would read for it), each word before a '{' a group.
@interface UDSiegeWalk : NSObject
- (instancetype)initWithText:(NSString *)text;
@property (nonatomic, readonly) NSMutableArray<UDSiegePair *> *pairs;
@property (nonatomic, readonly) NSMutableArray<UDSiegeGroup *> *groups;
/// The word from @a start to @a end of @a buffer, a key.
- (void)key:(NSUInteger)start end:(NSUInteger)end in:(UDSiegeBuffer *)buffer;
/// The word from @a start to @a end of @a buffer, a group's name; its
/// braces at @a open and @a close (NSNotFound for none).
- (void)group:(NSUInteger)start end:(NSUInteger)end open:(NSUInteger)open close:(NSUInteger)close in:(UDSiegeBuffer *)buffer;
/// The group of what was walked.
- (UDSiegeGroup *)group;
@end

static UDConfigToken *UDS_Token(NSString *text, NSUInteger start, NSUInteger end) {
    NSRange range = NSMakeRange(start, end - start);
    return [[UDConfigToken alloc] initWithText:[text substringWithRange:range] range:range];
}

@implementation UDSiegeWalk {
    NSString *_text;
    /// Where the last pair's value ends: a word before it is in the value
    /// (on a line after its key's), not a key.
    NSUInteger _valueEnd;
}

- (instancetype)initWithText:(NSString *)text {
    if (!(self = [super init])) return nil;
    _text = text;
    _pairs = [NSMutableArray array];
    _groups = [NSMutableArray array];
    return self;
}

- (void)group:(NSUInteger)start end:(NSUInteger)end open:(NSUInteger)open close:(NSUInteger)close in:(UDSiegeBuffer *)buffer {
    NSUInteger last = close == NSNotFound ? buffer->length : close;
    UDSiegeWalk *inner = [[UDSiegeWalk alloc] initWithText:_text];
    [[buffer groupTextFrom:open + 1 to:last] walkInto:inner];
    UDSiegeGroup *group = [inner group];
    group.nameToken = UDS_Token(_text, [buffer locationOf:start], [buffer locationOf:end]);
    group.openToken = UDS_Token(_text, [buffer locationOf:open], [buffer locationOf:open] + 1);
    if (close != NSNotFound) group.closeToken = UDS_Token(_text, [buffer locationOf:close], [buffer locationOf:close] + 1);
    NSUInteger stop = close != NSNotFound ? [buffer locationOf:close] + 1 : _text.length;
    group.range = NSMakeRange(group.nameToken.range.location, stop - group.nameToken.range.location);
    [_groups addObject:group];
}

- (void)key:(NSUInteger)start end:(NSUInteger)end in:(UDSiegeBuffer *)buffer {
    if ([buffer locationOf:start] < _valueEnd) return;
    UDSiegePair *pair = [[UDSiegePair alloc] init];
    pair.keyToken = UDS_Token(_text, [buffer locationOf:start], [buffer locationOf:end]);
    UDSiegeValueSpan span;
    if ([buffer _valueAt:end key:pair.keyToken.text scan:nil span:&span]) {
        pair.value = [buffer stringFrom:span.textStart to:span.textEnd];
        pair.valueToken = UDS_Token(_text, [buffer locationOf:span.start], [buffer locationOf:span.end]);
        _valueEnd = NSMaxRange(pair.valueToken.range);
    } else {
        pair.value = @"";
    }
    [_pairs addObject:pair];
}

- (UDSiegeGroup *)group {
    UDSiegeGroup *group = [[UDSiegeGroup alloc] init];
    group.pairs = _pairs;
    group.groups = _groups;
    group.role = UDSiegeRoleOther;
    return group;
}

@end

@implementation UDSiegeBuffer (UDSiegeValueScan)

- (NSString *)valueOf:(NSString *)key scan:(UDSiegeScan *)scan {
    if (scan.isStopped) return nil;
    UDSiegeValueSpan span;
    if (![self _scanFor:key scan:scan walk:nil span:&span]) return nil;
    return [self stringFrom:span.textStart to:span.textEnd];
}

- (void)walkInto:(UDSiegeWalk *)walk {
    UDSiegeValueSpan span;
    [self _scanFor:nil scan:nil walk:walk span:&span];
}


- (BOOL)_scanFor:(NSString *)key scan:(UDSiegeScan *)scan walk:(UDSiegeWalk *)walk span:(UDSiegeValueSpan *)span {
    NSUInteger i = 0;
    while (i < length) {
        char c = s[i];
        // a tab is not passed over: it starts a word of no bytes
        if (c == ' ' || UDS_IsLine(c) || c == '{' || c == '}') {
            i++;
            continue;
        }
        if ([self _commentAt:i]) {
            while (i < length && !UDS_IsLine(s[i])) i++;
            continue;
        }
        NSUInteger start = i;
        while (i < length && s[i] != ' ' && s[i] != '\t' && !UDS_IsLine(s[i]) && ![self _commentAt:i]) i++;
        NSUInteger end = i, next = i;
        while (next < length && (s[next] == ' ' || UDS_IsLine(s[next]))) next++;
        if (next < length && s[next] == '{') {
            NSUInteger close = [self _closeOf:next];
            [walk group:start end:end open:next close:close in:self];
            i = close == NSNotFound ? length : close + 1;
            continue;
        }
        if ([self _commentAt:end]) {
            if (scan) {
                [scan stopWith:[NSString stringWithFormat:@"a comment where a value should be (looking for '%@')", key]
                            at:[self locationOf:end]];
                return NO;
            }
            // the structure goes on past it, at the next line
        } else if (end > start) {
            if (key != nil && [self _word:[self stringFrom:start to:end] is:key]) {
                return [self _valueAt:end key:key scan:scan span:span];
            }
            [walk key:start end:end in:self];
        }
        // the rest of the line, its value with it
        while (i < length && s[i] != '\n') i++;
    }
    return NO;
}

@end

#pragma mark - The keys

/// Whether @a name is @a prefix and a number from 1 (class1, Objective2 …).
static BOOL UDS_Numbered(NSString *name, NSString *prefix) {
    if (name.length <= prefix.length || ![name.lowercaseString hasPrefix:prefix.lowercaseString]) return NO;
    NSString *number = [name substringFromIndex:prefix.length];
    return [number rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound
        && number.intValue >= 1;
}

#pragma mark - The file

@implementation UDSiegeFile

+ (UDSiegeKind)kindOfPath:(NSString *)path {
    NSString *lower = path.lowercaseString;
    NSString *extension = lower.pathExtension;
    NSString *folder = lower.stringByDeletingLastPathComponent;
    if ([extension isEqualToString:@"scl"] && [folder hasSuffix:@"siege/classes"]) return UDSiegeKindClass;
    if ([extension isEqualToString:@"team"] && [folder hasSuffix:@"siege/teams"]) return UDSiegeKindTeam;
    // maps/<mapname>.siege, the map's name with its folders (mp/siege_hoth)
    if ([extension isEqualToString:@"siege"] && ([lower hasPrefix:@"maps/"] || [lower containsString:@"/maps/"])) return UDSiegeKindMap;
    return UDSiegeKindNone;
}

+ (NSArray<UDExtKey *> *)keysOfRole:(UDSiegeRole)role kind:(UDSiegeKind)kind {
    static NSDictionary<NSNumber *, NSArray<UDExtKey *> *> *all;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary<NSNumber *, NSMutableArray<UDExtKey *> *> *keys = [NSMutableDictionary dictionary];
        size_t count = 0;
        const UDExtSiegeKeyRow *rows = UDExtSiegeKeys(&count);
        for (size_t i = 0; i < count; i++) {
            NSNumber *index = @(rows[i].file * 16 + rows[i].role);
            if (keys[index] == nil) keys[index] = [NSMutableArray array];
            [keys[index] addObject:UDExtMakeKey(@(rows[i].name), @[@(rows[i].kind)], @(rows[i].summary),
                                                UDExtGameMultiplayer, UDExtNamesOfTable(rows[i].table))];
        }
        all = [keys copy];
    });
    return all[@(kind * 16 + role)] ?: @[];
}

/// The key @a name is in a group of @a role, nil for none.
+ (nullable UDExtKey *)_keyNamed:(NSString *)name role:(UDSiegeRole)role kind:(UDSiegeKind)kind {
    for (UDExtKey *key in [self keysOfRole:role kind:kind]) {
        if ([key.name caseInsensitiveCompare:name] == NSOrderedSame) return key;
        if (role == UDSiegeRoleTeamClasses && UDS_Numbered(name, key.name)) return key;
    }
    return nil;
}

+ (instancetype)fileOfText:(NSData *)text kind:(UDSiegeKind)kind name:(NSString *)name {
    UDSiegeFile *file = [[self alloc] init];
    file->_kind = kind;
    file->_name = [name copy];
    file->_text = [text copy];
    [file _readText];
    return file;
}

/// The whole text as the game has it.
- (UDSiegeBuffer *)_buffer {
    NSUInteger length = self.text.length;
    UDSiegeBuffer *buffer = [[UDSiegeBuffer alloc] initWithLength:length];
    memcpy(buffer->s, self.text.bytes, length);
    for (NSUInteger i = 0; i <= length; i++) buffer->at[i] = i;
    // what the game reads ends at a 0 in it
    buffer->length = strlen(buffer->s);
    return buffer;
}

- (void)_readText {
    NSString *text = [[NSString alloc] initWithData:self.text encoding:NSISOLatin1StringEncoding] ?: @"";
    UDSiegeBuffer *buffer = [self _buffer];
    UDSiegeWalk *walk = [[UDSiegeWalk alloc] initWithText:text];
    [buffer walkInto:walk];
    _file = [walk group];
    _file.role = UDSiegeRoleFile;
    _file.range = NSMakeRange(0, self.text.length);
    UDSiegeScan *scan = [[UDSiegeScan alloc] init];
    int limit = self.kind == UDSiegeKindClass ? UDExtSiegeClassFileBytes
              : self.kind == UDSiegeKindTeam ? UDExtSiegeTeamFileBytes : UDExtSiegeMapFileBytes;
    _read = self.text.length < (NSUInteger)limit;
    if (_read) {
        switch (self.kind) {
            case UDSiegeKindClass: [self _askClass:buffer scan:scan]; break;
            case UDSiegeKindTeam: [self _askTeam:buffer scan:scan]; break;
            case UDSiegeKindMap: [self _askMap:buffer scan:scan]; break;
            case UDSiegeKindNone: break;
        }
    }
    _problems = [scan.problems copy];
    [self _giveRoles];
}

#pragma mark What the game asks

/// The text of the group named @a name in @a text; nil for none.
static UDSiegeBuffer *UDS_GroupText(UDSiegeBuffer *text, NSString *name, UDSiegeScan *scan, UDSiegeFound *found) {
    UDSiegeFound where;
    if (![text findGroupNamed:name scan:scan found:&where]) return nil;
    if (found) *found = where;
    return [text groupTextFrom:where.open + 1 to:where.close];
}

- (void)_askClass:(UDSiegeBuffer *)file scan:(UDSiegeScan *)scan {
    [file valueOf:@"description" scan:scan];
    UDSiegeFound found;
    UDSiegeBuffer *info = UDS_GroupText(file, @"ClassInfo", scan, &found);
    UDSiegeBuffer *text = info ?: file;
    NSUInteger start = info ? [file locationOf:found.open + 1] : 0;
    NSString *name = [text valueOf:@"name" scan:scan];
    if (name == nil) [scan stopWith:@"a siege class needs a name" at:start];
    for (NSString *key in @[ @"model", @"skin", @"saber1", @"saber2", @"saberstyle", @"sabercolor", @"saber2color" ]) {
        [text valueOf:key scan:scan];
    }
    if ([text valueOf:@"weapons" scan:scan] == nil) [scan stopWith:@"a siege class needs weapons" at:start];
    for (NSString *key in @[ @"forcepowers", @"classflags", @"maxhealth", @"starthealth", @"maxarmor", @"startarmor", @"speed" ]) {
        [text valueOf:key scan:scan];
    }
    if ([text valueOf:@"uishader" scan:scan] == nil) [scan stopWith:@"a siege class needs a uishader" at:start];
    if ([text valueOf:@"class_shader" scan:scan] == nil && !scan.isStopped) {
        [scan addError:[NSString stringWithFormat:@"siege class '%@' has no class_shader", name ?: @""] at:start];
    }
    [text valueOf:@"holdables" scan:scan];
    [text valueOf:@"powerups" scan:scan];
}

- (void)_askTeam:(UDSiegeBuffer *)file scan:(UDSiegeScan *)scan {
    if ([file valueOf:@"name" scan:scan] == nil) [scan stopWith:@"a siege team needs a name" at:0];
    [file valueOf:@"FriendlyShader" scan:scan];
    UDSiegeBuffer *classes = UDS_GroupText(file, @"Classes", scan, NULL);
    int count = 0;
    while (classes != nil && count < UDExtSiegeClassesPerTeam
           && [classes valueOf:[NSString stringWithFormat:@"class%d", count + 1] scan:scan] != nil) {
        count++;
    }
    if (count == 0) [scan stopWith:@"a siege team needs a class: class1 in its Classes group" at:0];
}

/// A team's questions, asked of its group's text.
- (void)_askTeamOf:(UDSiegeBuffer *)team scan:(UDSiegeScan *)scan timed:(BOOL *)timed {
    [team valueOf:@"TeamIcon" scan:scan];
    [team valueOf:@"RequiredObjectives" scan:scan];
    NSString *value = [team valueOf:@"Timed" scan:scan];
    if (timed) *timed = value != nil && atoi([value cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "") != 0;
    [team valueOf:@"attackers" scan:scan];
}

- (void)_askMap:(UDSiegeBuffer *)file scan:(UDSiegeScan *)scan {
    [file valueOf:@"preround_state" scan:scan];
    UDSiegeBuffer *teams = UDS_GroupText(file, @"Teams", scan, NULL);
    if (teams == nil) [scan stopWith:@"a siege map needs a Teams group" at:0];
    NSString *team1 = [teams valueOf:@"team1" scan:scan] ?: @"";
    NSString *team2 = [teams valueOf:@"team2" scan:scan] ?: @"";
    // the second team is asked first
    BOOL secondTimed = NO;
    UDSiegeBuffer *second = UDS_GroupText(file, team2, scan, NULL);
    if (second) [self _askTeamOf:second scan:scan timed:&secondTimed];
    UDSiegeFound found;
    UDSiegeBuffer *first = UDS_GroupText(file, team1, scan, &found);
    if (first) {
        [first valueOf:@"TeamIcon" scan:scan];
        [first valueOf:@"RequiredObjectives" scan:scan];
        if ([first valueOf:@"Timed" scan:scan] != nil && secondTimed) {
            [scan addWarning:[NSString stringWithFormat:@"only one team may be Timed: '%@' already is", team2]
                          at:[file locationOf:found.nameStart]];
        }
        [first valueOf:@"attackers" scan:scan];
    }
    for (UDSiegeBuffer *team in @[ first ?: (id)[NSNull null], second ?: (id)[NSNull null] ]) {
        if (![team isKindOfClass:[UDSiegeBuffer class]]) continue;
        [team valueOf:@"UseTeam" scan:scan];
        for (int i = 1; UDS_GroupText(team, [NSString stringWithFormat:@"Objective%d", i], scan, NULL) != nil; i++) {
        }
    }
}

#pragma mark Roles

/// Each group's role, each pair's key.
- (void)_giveRoles {
    NSString *team1 = nil, *team2 = nil;
    for (UDSiegeGroup *group in self.file.groups) {
        if (self.kind == UDSiegeKindClass && [group.name caseInsensitiveCompare:@"ClassInfo"] == NSOrderedSame) {
            group.role = UDSiegeRoleClassInfo;
        } else if (self.kind == UDSiegeKindTeam && [group.name caseInsensitiveCompare:@"Classes"] == NSOrderedSame) {
            group.role = UDSiegeRoleTeamClasses;
        } else if (self.kind == UDSiegeKindMap && [group.name caseInsensitiveCompare:@"Teams"] == NSOrderedSame) {
            group.role = UDSiegeRoleMapTeams;
            if (team1 == nil && team2 == nil) {
                team1 = [group pairNamed:@"team1"].value ?: @"";
                team2 = [group pairNamed:@"team2"].value ?: @"";
            }
        }
    }
    for (UDSiegeGroup *group in self.file.groups) {
        if (self.kind == UDSiegeKindMap && group.role == UDSiegeRoleOther
            && ((team1.length && [group.name caseInsensitiveCompare:team1] == NSOrderedSame)
                || (team2.length && [group.name caseInsensitiveCompare:team2] == NSOrderedSame))) {
            group.role = UDSiegeRoleMapTeam;
            for (UDSiegeGroup *objective in group.groups) {
                if (UDS_Numbered(objective.name, @"Objective")) objective.role = UDSiegeRoleObjective;
            }
        }
    }
    [self _giveKeysIn:self.file];
}

- (void)_giveKeysIn:(UDSiegeGroup *)group {
    for (UDSiegePair *pair in group.pairs) {
        pair.key = [UDSiegeFile _keyNamed:pair.keyToken.text role:group.role kind:self.kind];
    }
    for (UDSiegeGroup *inner in group.groups) [self _giveKeysIn:inner];
}

@end
