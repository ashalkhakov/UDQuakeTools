/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtSource.m
 */

#import "UDExtSource.h"
#import "UDExtFileReading.h"

@interface UDExtPlace ()
@property (nonatomic, readwrite) UDExtPlaceKind kind;
@property (nonatomic, readwrite) NSRange range;
@property (nonatomic, readwrite, copy) NSString *text;
@property (nonatomic, readwrite) NSArray<UDExtKey *> *keys;
@property (nonatomic, readwrite, nullable) UDExtKey *key;
@property (nonatomic, readwrite) NSUInteger valueIndex;
@property (nonatomic, readwrite) UDExtValueKind valueKind;
@property (nonatomic, readwrite, copy) NSString *blockName;
@end

@implementation UDExtPlace

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _text = @"";
    _keys = @[];
    _blockName = @"";
    _valueKind = UDExtValueString;
    return self;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<place %ld %@ '%@' key %@ value %lu>", (long)_kind, NSStringFromRange(_range), _text,
                                      _key.name, (unsigned long)_valueIndex];
}

@end

@interface UDExtSection ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite) NSUInteger depth;
@property (nonatomic, readwrite) NSArray<UDExtEntry *> *rows;
@property (nonatomic, readwrite) NSArray<UDExtKey *> *keys;
@property (nonatomic, readwrite) BOOL isValid;
@end

@implementation UDExtSection

- (NSString *)description {
    return [NSString stringWithFormat:@"<section '%@' %lu rows>", _name, (unsigned long)_rows.count];
}

- (UDExtKey *)keyNamed:(NSString *)name {
    for (UDExtKey *key in _keys) {
        if ([key.name caseInsensitiveCompare:name] == NSOrderedSame) return key;
    }
    return nil;
}

- (BOOL)hasRowOfKeyNamed:(NSString *)name {
    for (UDExtEntry *row in _rows) {
        if ([row.keyToken.text caseInsensitiveCompare:name] == NSOrderedSame) return YES;
    }
    return NO;
}

@end

@implementation UDExtSource {
    NSArray<UDConfigProblem *> *_problems;
    /// Where it looks for what it names (UDExtBlocks), nil for nowhere.
    __weak id<UDExtBlocks> _blocks;
}

+ (BOOL)isSourcePath:(NSString *)path {
    return [UDExtFile kindOfPath:path] != UDExtKindNone || [UDSiegeFile kindOfPath:path] != UDSiegeKindNone;
}

+ (instancetype)sourceOfText:(NSData *)text path:(NSString *)path {
    return [self sourceOfText:text path:path blocks:nil];
}

+ (instancetype)sourceOfText:(NSData *)text path:(NSString *)path blocks:(id<UDExtBlocks>)blocks {
    UDExtKind kind = [UDExtFile kindOfPath:path];
    UDSiegeKind siegeKind = [UDSiegeFile kindOfPath:path];
    if (kind == UDExtKindNone && siegeKind == UDSiegeKindNone) return nil;
    UDExtSource *source = [[self alloc] init];
    source->_path = [path copy];
    source->_text = [text copy];
    source->_kind = kind;
    source->_siegeKind = siegeKind;
    NSString *name = path.lastPathComponent;
    if (kind != UDExtKindNone) {
        source->_games = [UDExtFile gamesOfKind:kind];
        if (source->_games & UDExtGameSinglePlayer) {
            source->_singlePlayer = [UDExtFile fileOfText:text kind:kind game:UDExtGameSinglePlayer name:name];
        }
        if (source->_games & UDExtGameMultiplayer) {
            source->_multiplayer = [UDExtFile fileOfText:text kind:kind game:UDExtGameMultiplayer name:name];
        }
    } else {
        source->_games = UDExtGameMultiplayer;
        source->_siege = [UDSiegeFile fileOfText:text kind:siegeKind name:name];
    }
    source->_blocks = blocks;
    [source _readProblems];
    return source;
}

/// Its problems, as its reads have them now.
- (void)_readProblems {
    id<UDExtBlocks> blocks = _blocks;
    if (_siege != nil) {
        _problems = [self _siegeProblemsWithBlocks:blocks];
        return;
    }
    NSArray<UDConfigProblem *> *singlePlayer = [self _problemsOf:_singlePlayer blocks:blocks];
    NSArray<UDConfigProblem *> *multiplayer = [self _problemsOf:_multiplayer blocks:blocks];
    _problems = [UDConfigProblem problemsOfSinglePlayer:singlePlayer multiplayer:multiplayer];
    // a kind one game reads is that game's: its messages are not marked
    if (_games != UDExtGameBoth) _problems = singlePlayer.count ? singlePlayer : multiplayer;
}

/// @a file's problems, and a problem for each vehicle weapon its vehicles
/// name that no block of @a blocks is (both games look them up alike).
- (NSArray<UDConfigProblem *> *)_problemsOf:(UDExtFile *)file blocks:(id<UDExtBlocks>)blocks {
    if (file == nil) return @[];
    if (blocks == nil || file.kind != UDExtKindVehicle) return file.problems;
    NSMutableArray<UDConfigProblem *> *problems = [file.problems mutableCopy];
    for (UDExtBlock *block in file.blocks) {
        for (UDExtEntry *entry in block.entries) {
            if (entry.key.valueKind != UDExtValueVehicleWeapon || entry.valueTokens.count == 0) continue;
            NSString *name = entry.value;
            if (name.length == 0 || [blocks hasBlockNamed:name namedBy:UDExtValueVehicleWeapon]) continue;
            [problems addObject:[[UDConfigProblem alloc] initWithMessage:[NSString stringWithFormat:@"there is no vehicle weapon named '%@' in ext_data/vehicles/weapons", name]
                                                                location:entry.valueTokens[0].range.location error:YES]];
        }
    }
    [UDConfigProblem sortStably:problems];
    return problems;
}

/// The siege file's problems, and a warning for each class a team lists
/// (class1, class2 … up to the first missing) that no class file names.
- (NSArray<UDConfigProblem *> *)_siegeProblemsWithBlocks:(id<UDExtBlocks>)blocks {
    if (blocks == nil || _siegeKind != UDSiegeKindTeam || !_siege.isRead) return _siege.problems;
    NSMutableArray<UDConfigProblem *> *problems = [_siege.problems mutableCopy];
    UDSiegeGroup *classes = [_siege.file groupNamed:@"Classes"];
    for (int i = 1; classes != nil; i++) {
        UDSiegePair *pair = [classes pairNamed:[NSString stringWithFormat:@"class%d", i]];
        if (pair == nil || pair.valueToken == nil) break;
        if ([blocks hasBlockNamed:pair.value namedBy:UDExtValueSiegeClass]) continue;
        [problems addObject:[[UDConfigProblem alloc] initWithMessage:[NSString stringWithFormat:@"there is no siege class named '%@' in ext_data/Siege/Classes", pair.value]
                                                            location:pair.valueToken.range.location error:NO]];
    }
    [UDConfigProblem sortStably:problems];
    return problems;
}

- (UDExtFile *)file {
    return _singlePlayer ?: _multiplayer;
}

- (NSArray<UDConfigProblem *> *)problems {
    return _problems;
}

#pragma mark - Blocks

/// A siege class's or team's name pair (ClassInfo's name, the team's name).
- (UDSiegePair *)_siegeNamePair {
    if (_siegeKind == UDSiegeKindClass) return [[_siege.file groupNamed:@"ClassInfo"] pairNamed:@"name"];
    if (_siegeKind == UDSiegeKindTeam) return [_siege.file pairNamed:@"name"];
    return nil;
}

- (NSArray<NSString *> *)blockNames {
    if (_siege != nil) {
        UDSiegePair *pair = [self _siegeNamePair];
        return pair.value.length > 0 ? @[ pair.value ] : @[];
    }
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (UDExtBlock *block in self.file.blocks) {
        if (block.name.length > 0) [names addObject:block.name];
    }
    return names;
}

- (NSRange)rangeOfBlockNamed:(NSString *)name {
    if (_siege != nil) {
        UDSiegePair *pair = [self _siegeNamePair];
        if (pair.valueToken && [pair.value caseInsensitiveCompare:name] == NSOrderedSame) return pair.valueToken.range;
        return NSMakeRange(NSNotFound, 0);
    }
    UDExtBlock *block = [self.file blockNamed:name];
    return block ? block.nameToken.range : NSMakeRange(NSNotFound, 0);
}

+ (BOOL)folder:(NSString **)folder extension:(NSString **)extension ofBlocksNamedBy:(UDExtValueKind)valueKind {
    NSString *where = nil, *ending = nil;
    switch (valueKind) {
        case UDExtValueNPC: where = @"ext_data/npcs"; ending = @".npc"; break;
        case UDExtValueSaber: where = @"ext_data/sabers"; ending = @".sab"; break;
        case UDExtValueVehicleWeapon: where = @"ext_data/vehicles/weapons"; ending = @".vwp"; break;
        case UDExtValueSiegeClass: where = @"ext_data/Siege/Classes"; ending = @".scl"; break;
        case UDExtValueSiegeTeam: where = @"ext_data/Siege/Teams"; ending = @".team"; break;
        default: return NO;
    }
    if (folder) *folder = where;
    if (extension) *extension = ending;
    return YES;
}

#pragma mark - Places

static BOOL UDIsBlank(unsigned char c) {
    return c <= ' ';
}

/// Whether @a location is in a comment between tokens ("//" to the line's
/// end, "/*" to "*/"); a quoted string is not a comment.
static BOOL UDInComment(const unsigned char *c, NSUInteger length, NSUInteger location) {
    NSUInteger i = 0;
    while (i < length && i < location) {
        if (c[i] == '"') {
            i++;
            while (i < length && c[i] != '"' && c[i] != '\n') i++;
            if (i < length && c[i] == '"') i++;
            continue;
        }
        if (c[i] == '/' && i + 1 < length && c[i + 1] == '/') {
            while (i < length && c[i] != '\n') i++;
            if (location <= i) return YES;
            continue;
        }
        if (c[i] == '/' && i + 1 < length && c[i + 1] == '*') {
            NSUInteger start = i;
            i += 2;
            while (i + 1 < length && !(c[i] == '*' && c[i + 1] == '/')) i++;
            i = MIN(length, i + 2);
            if (location > start && location < i) return YES;
            continue;
        }
        i++;
    }
    return NO;
}

/// The word (what is not blank) around @a location.
static NSRange UDWordAround(const unsigned char *c, NSUInteger length, NSUInteger location) {
    NSUInteger from = MIN(location, length), to = from;
    while (from > 0 && !UDIsBlank(c[from - 1]) && c[from - 1] != '{' && c[from - 1] != '}') from--;
    while (to < length && !UDIsBlank(c[to]) && c[to] != '{' && c[to] != '}') to++;
    return NSMakeRange(from, to - from);
}

static BOOL UDTokenHas(UDConfigToken *token, NSUInteger location) {
    return token != nil && location >= token.range.location && location <= NSMaxRange(token.range);
}

/// Where the line @a location is on starts.
static NSUInteger UDLineStart(const unsigned char *c, NSUInteger location) {
    while (location > 0 && c[location - 1] != '\n') location--;
    return location;
}

- (NSString *)_textOfRange:(NSRange)range {
    NSString *text = [[NSString alloc] initWithBytes:(const char *)_text.bytes + range.location length:range.length
                                            encoding:NSISOLatin1StringEncoding] ?: @"";
    if (text.length >= 2 && [text hasPrefix:@"\""] && [text hasSuffix:@"\""]) text = [text substringWithRange:NSMakeRange(1, text.length - 2)];
    else if ([text hasPrefix:@"\""]) text = [text substringFromIndex:1];
    return text;
}

/// @a place at a value of @a key: its @a index'th, @a token's (or the word
/// at @a location).
- (void)_place:(UDExtPlace *)place value:(NSUInteger)index ofKey:(UDExtKey *)key
         token:(UDConfigToken *)token at:(NSUInteger)location {
    const unsigned char *c = _text.bytes;
    place.kind = UDExtPlaceValue;
    place.key = key;
    place.keys = key ? @[ key ] : @[];
    place.valueIndex = index;
    place.valueKind = key ? [key valueKindOfPart:index] : UDExtValueString;
    place.range = token ? token.range : UDWordAround(c, _text.length, location);
    place.text = token ? token.text : [self _textOfRange:place.range];
}

/// The keys of @a kind each game that reads it reads, each once: single
/// player's first.
- (NSArray<UDExtKey *> *)_keys {
    NSMutableArray<UDExtKey *> *keys = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (UDExtKey *key in [UDExtFile keysOfKind:_kind game:_games]) {
        if ([seen containsObject:key.name.lowercaseString]) continue;
        [seen addObject:key.name.lowercaseString];
        [keys addObject:key];
    }
    return keys;
}

- (UDExtPlace *)placeAt:(NSUInteger)location {
    UDExtPlace *place = [[UDExtPlace alloc] init];
    const unsigned char *c = _text.bytes;
    NSUInteger length = _text.length;
    location = MIN(location, length);
    place.range = NSMakeRange(location, 0);
    if (UDInComment(c, length, location)) {
        place.kind = UDExtPlaceComment;
        return place;
    }
    if (_siege != nil) [self _place:place inSiegeAt:location];
    else [self _place:place inFileAt:location];
    return place;
}

/// In an ext_data file: the block it is in, and in it the entry its line has.
- (void)_place:(UDExtPlace *)place inFileAt:(NSUInteger)location {
    const unsigned char *c = _text.bytes;
    NSUInteger length = _text.length;
    for (UDExtBlock *block in self.file.blocks) {
        if (location < block.range.location || location > NSMaxRange(block.range)) continue;
        place.blockName = block.name;
        BOOL named = block.openToken == nil || block.nameToken.range.location != block.openToken.range.location;
        if (named && UDTokenHas(block.nameToken, location)) {
            place.kind = UDExtPlaceBlockName;
            place.range = block.nameToken.range;
            place.text = block.nameToken.text;
            return;
        }
        if (block.openToken == nil || location < NSMaxRange(block.openToken.range)) return;
        if (block.closeToken != nil && location >= block.closeToken.range.location) return;
        NSUInteger lineStart = UDLineStart(c, location);
        UDExtEntry *onLine = nil;
        for (UDExtEntry *entry in block.entries) {
            NSUInteger at = entry.keyToken.range.location;
            if (at >= lineStart && at <= location) onLine = entry;
        }
        if (onLine != nil && !UDTokenHas(onLine.keyToken, location)) {
            NSUInteger index = 0;
            UDConfigToken *at = nil;
            for (UDConfigToken *token in onLine.valueTokens) {
                if (UDTokenHas(token, location)) { at = token; break; }
                if (NSMaxRange(token.range) < location) index++;
            }
            [self _place:place value:index ofKey:onLine.key token:at at:location];
            return;
        }
        place.kind = UDExtPlaceKey;
        place.keys = [self _keys];
        place.key = onLine.key;
        place.range = onLine ? onLine.keyToken.range : UDWordAround(c, length, location);
        place.text = onLine ? onLine.keyToken.text : [self _textOfRange:place.range];
        return;
    }
}

/// The innermost group of @a group's that @a location is between the
/// braces of.
static UDSiegeGroup *UDSiegeGroupAt(UDSiegeGroup *group, NSUInteger location) {
    for (UDSiegeGroup *inner in group.groups) {
        if (inner.openToken == nil || location < NSMaxRange(inner.openToken.range)) continue;
        if (inner.closeToken != nil && location > inner.closeToken.range.location) continue;
        if (inner.closeToken == nil && location > NSMaxRange(inner.range)) continue;
        return UDSiegeGroupAt(inner, location);
    }
    return group;
}

/// A group's name, any group's of @a group's at @a location.
static UDSiegeGroup *UDSiegeGroupNamedAt(UDSiegeGroup *group, NSUInteger location) {
    for (UDSiegeGroup *inner in group.groups) {
        if (UDTokenHas(inner.nameToken, location)) return inner;
        UDSiegeGroup *found = UDSiegeGroupNamedAt(inner, location);
        if (found) return found;
    }
    return nil;
}

/// In a siege file: the group it is in, and in it the pair at it (or whose
/// key its line has).
- (void)_place:(UDExtPlace *)place inSiegeAt:(NSUInteger)location {
    const unsigned char *c = _text.bytes;
    UDSiegeGroup *named = UDSiegeGroupNamedAt(_siege.file, location);
    if (named != nil) {
        place.kind = UDExtPlaceBlockName;
        place.range = named.nameToken.range;
        place.text = named.name;
        place.blockName = named.name;
        return;
    }
    UDSiegeGroup *group = UDSiegeGroupAt(_siege.file, location);
    place.blockName = group.name;
    NSUInteger lineStart = UDLineStart(c, location);
    UDSiegePair *onLine = nil;
    for (UDSiegePair *pair in group.pairs) {
        if (UDTokenHas(pair.valueToken, location) && !UDTokenHas(pair.keyToken, location)) {
            [self _place:place value:0 ofKey:pair.key token:pair.valueToken at:location];
            place.text = pair.value;
            return;
        }
        NSUInteger at = pair.keyToken.range.location;
        if (at >= lineStart && at <= location) onLine = pair;
    }
    if (onLine != nil && !UDTokenHas(onLine.keyToken, location)) {
        [self _place:place value:0 ofKey:onLine.key token:nil at:location];
        return;
    }
    place.kind = UDExtPlaceKey;
    place.keys = [UDSiegeFile keysOfRole:group.role kind:_siegeKind];
    place.key = onLine.key;
    place.range = onLine ? onLine.keyToken.range : UDWordAround(c, _text.length, location);
    place.text = onLine ? onLine.keyToken.text : [self _textOfRange:place.range];
}


- (NSArray<NSString *> *)defaultValuesOfKey:(UDExtKey *)key {
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    for (NSUInteger part = 0; part < key.partCount; part++) {
        UDExtValueKind kind = [key valueKindOfPart:part];
        NSString *name = [self namesOfPart:part ofKey:key].firstObject;
        if (kind == UDExtValueRGBA || kind == UDExtValueTriple) name = @"0";
        else if (kind == UDExtValueVector) name = @"0 0 0";
        [values addObject:name ?: (kind == UDExtValueString || kind >= UDExtValueVehicleType ? key.name : @"0")];
    }
    return values;
}

- (NSArray<NSString *> *)namesOfPart:(NSUInteger)part ofKey:(UDExtKey *)key {
    if (key == nil) return @[];
    if (_kind == UDExtKindNone) return key.names ?: @[];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    const UDExtGame games[] = { UDExtGameSinglePlayer, UDExtGameMultiplayer };
    for (size_t i = 0; i < 2; i++) {
        if (!(_games & games[i])) continue;
        // each game's own key: its own table (TEAM_, NPCTEAM_)
        UDExtKey *own = [UDExtFile keyNamed:key.name ofKind:_kind game:games[i]];
        if (own == nil) continue;
        for (NSString *name in own.names ?: [UDExtFile namesOfValueKind:[own valueKindOfPart:part] game:games[i]] ?: @[]) {
            if (![names containsObject:name]) [names addObject:name];
        }
    }
    return names;
}

#pragma mark - Sections

/// A siege file's groups as its sections are: the file's own (where it has
/// pairs), then each group, those in it after it.
- (NSArray<UDSiegeGroup *> *)_siegeGroups:(NSMutableArray<NSNumber *> *)depths {
    NSMutableArray<UDSiegeGroup *> *groups = [NSMutableArray array];
    if (_siege.file.pairs.count > 0) {
        [groups addObject:_siege.file];
        [depths addObject:@0];
    }
    __block void (^walk)(UDSiegeGroup *, NSUInteger);
    void (^visit)(UDSiegeGroup *, NSUInteger) = ^(UDSiegeGroup *group, NSUInteger depth) {
        for (UDSiegeGroup *inner in group.groups) {
            [groups addObject:inner];
            [depths addObject:@(depth)];
            walk(inner, depth + 1);
        }
    };
    walk = visit;
    visit(_siege.file, 0);
    walk = nil;
    return groups;
}

static NSArray<UDExtEntry *> *UDRowsOfGroup(UDSiegeGroup *group) {
    NSMutableArray<UDExtEntry *> *rows = [NSMutableArray array];
    for (UDSiegePair *pair in group.pairs) {
        [rows addObject:[[UDExtEntry alloc] initWithKeyToken:pair.keyToken
                                                 valueTokens:pair.valueToken ? @[ pair.valueToken ] : @[]
                                                         key:pair.key]];
    }
    return rows;
}

- (NSArray<UDExtSection *> *)sections {
    NSMutableArray<UDExtSection *> *sections = [NSMutableArray array];
    if (_siege != nil) {
        NSMutableArray<NSNumber *> *depths = [NSMutableArray array];
        NSArray<UDSiegeGroup *> *groups = [self _siegeGroups:depths];
        for (NSUInteger i = 0; i < groups.count; i++) {
            UDExtSection *section = [[UDExtSection alloc] init];
            section.name = groups[i].name ?: @"";
            section.depth = depths[i].unsignedIntegerValue;
            section.rows = UDRowsOfGroup(groups[i]);
            section.keys = [UDSiegeFile keysOfRole:groups[i].role kind:_siegeKind];
            section.isValid = _siege.isRead;
            [sections addObject:section];
        }
        return sections;
    }
    NSArray<UDExtKey *> *keys = [self _keys];
    for (UDExtBlock *block in self.file.blocks) {
        UDExtSection *section = [[UDExtSection alloc] init];
        section.name = block.name ?: @"";
        section.rows = block.entries;
        section.keys = keys;
        section.isValid = block.isValid;
        [sections addObject:section];
    }
    return sections;
}

#pragma mark - Edits

+ (NSString *)tokenTextOf:(NSString *)value {
    if (value.length == 0 || [value isEqualToString:@"{"] || [value isEqualToString:@"}"]) return nil;
    if ([value rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"\"\n\r"]].location != NSNotFound) {
        return nil;
    }
    return UDConfigIsWord(value) ? value : [NSString stringWithFormat:@"\"%@\"", value];
}

/// The section's block (an ext_data file's) or group (a siege file's), its
/// rows, and its braces; NO for none.
- (BOOL)_section:(NSUInteger)index block:(UDExtBlock **)block group:(UDSiegeGroup **)group
            rows:(NSArray<UDExtEntry *> **)rows open:(UDConfigToken **)open close:(UDConfigToken **)close {
    if (_siege != nil) {
        NSArray<UDSiegeGroup *> *groups = [self _siegeGroups:[NSMutableArray array]];
        if (index >= groups.count) return NO;
        if (group) *group = groups[index];
        if (rows) *rows = UDRowsOfGroup(groups[index]);
        if (open) *open = groups[index].openToken;
        if (close) *close = groups[index].closeToken;
        return YES;
    }
    NSArray<UDExtBlock *> *blocks = self.file.blocks;
    if (index >= blocks.count) return NO;
    if (block) *block = blocks[index];
    if (rows) *rows = blocks[index].entries;
    if (open) *open = blocks[index].openToken;
    if (close) *close = blocks[index].closeToken;
    return YES;
}

/// The block of @a file whose name (or '{') is at @a location, its index;
/// NSNotFound for none.
static NSUInteger UDIndexOfBlockAt(UDExtFile *file, NSUInteger location) {
    NSArray<UDExtBlock *> *blocks = file.blocks;
    for (NSUInteger i = 0; i < blocks.count; i++) {
        if (blocks[i].nameToken.range.location == location) return i;
    }
    return NSNotFound;
}

/// @a edit made: the text after it, each game's file kept a fresh read of
/// it (the block named at @a location read again; NSNotFound, none), or the
/// siege file read again; the problems read.
- (UDTextEdit *)_made:(UDTextEdit *)edit rereadingBlockAt:(NSUInteger)location {
    _text = [edit applyTo:_text];
    if (_siege != nil) {
        _siege = [UDSiegeFile fileOfText:_text kind:_siegeKind name:_path.lastPathComponent];
    } else {
        for (UDExtFile *file in [self _files]) {
            NSUInteger index = location == NSNotFound ? NSNotFound : UDIndexOfBlockAt(file, location);
            if (location != NSNotFound && index == NSNotFound) {
                // this game walked the blocks otherwise: all of it read again
                [self _rereadFile:file];
                continue;
            }
            [file followEdit:edit text:_text rereading:index];
        }
    }
    [self _readProblems];
    return edit;
}

- (NSArray<UDExtFile *> *)_files {
    NSMutableArray<UDExtFile *> *files = [NSMutableArray array];
    if (_singlePlayer) [files addObject:_singlePlayer];
    if (_multiplayer) [files addObject:_multiplayer];
    return files;
}

- (void)_rereadFile:(UDExtFile *)file {
    UDExtFile *read = [UDExtFile fileOfText:_text kind:_kind game:file.game name:_path.lastPathComponent];
    if (file == _singlePlayer) _singlePlayer = read;
    else _multiplayer = read;
}

/// Where the section's name (or '{') is: the block whose edit it is.
- (NSUInteger)_locationOfBlock:(UDExtBlock *)block {
    return block ? block.nameToken.range.location : NSNotFound;
}

- (BOOL)takesValuePart:(NSUInteger)part ofRow:(NSUInteger)rowIndex inSection:(NSUInteger)section {
    NSArray<UDExtEntry *> *rows = nil;
    if (![self _section:section block:NULL group:NULL rows:&rows open:NULL close:NULL] || rowIndex >= rows.count) return NO;
    UDExtEntry *row = rows[rowIndex];
    NSUInteger parts = _siege != nil ? 1 : MAX(row.key.partCount, row.valueTokens.count);
    return part < parts && part <= row.valueTokens.count;
}

- (UDTextEdit *)setValue:(NSString *)value part:(NSUInteger)part ofRow:(NSUInteger)rowIndex
               inSection:(NSUInteger)section problem:(NSString **)problem {
    UDExtBlock *block = nil;
    NSArray<UDExtEntry *> *rows = nil;
    if (![self _section:section block:&block group:NULL rows:&rows open:NULL close:NULL] || rowIndex >= rows.count) {
        if (problem) *problem = @"The file has no such key.";
        return nil;
    }
    NSString *written = [UDExtSource tokenTextOf:value];
    if (written == nil) {
        if (problem) *problem = @"A value is one token: no quote or line break in it, not a lone brace, not nothing.";
        return nil;
    }
    UDExtEntry *row = rows[rowIndex];
    NSArray<UDConfigToken *> *values = row.valueTokens;
    if (row.key && ![row.key takesValue:value part:part problem:problem]) return nil;
    if (_siege != nil && part > 0) {
        if (problem) *problem = @"A siege key has one value.";
        return nil;
    }
    UDTextEdit *edit;
    if (part < values.count) {
        UDConfigToken *token = values[part];
        edit = [[UDTextEdit alloc] initWithRange:token.range replacement:written tokenStart:token.range.location];
    } else if (part == values.count) {
        NSUInteger at = NSMaxRange((values.lastObject ?: row.keyToken).range);
        edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(at, 0) replacement:[@" " stringByAppendingString:written]
                                      tokenStart:at + 1];
    } else {
        if (problem) *problem = @"The values before it are to be written first.";
        return nil;
    }
    return [self _made:edit rereadingBlockAt:[self _locationOfBlock:block]];
}

- (UDTextEdit *)setKey:(NSString *)key ofRow:(NSUInteger)rowIndex inSection:(NSUInteger)section problem:(NSString **)problem {
    UDExtBlock *block = nil;
    NSArray<UDExtEntry *> *rows = nil;
    if (![self _section:section block:&block group:NULL rows:&rows open:NULL close:NULL] || rowIndex >= rows.count) {
        if (problem) *problem = @"The file has no such key.";
        return nil;
    }
    if (!UDConfigIsWord(key) || [key isEqualToString:@"{"] || [key isEqualToString:@"}"]) {
        if (problem) *problem = @"A key is one word.";
        return nil;
    }
    UDConfigToken *token = rows[rowIndex].keyToken;
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:token.range replacement:key tokenStart:token.range.location];
    return [self _made:edit rereadingBlockAt:[self _locationOfBlock:block]];
}

/// The end of the row's last token.
static NSUInteger UDRowEnd(UDExtEntry *row) {
    return NSMaxRange((row.valueTokens.lastObject ?: row.keyToken).range);
}

- (UDTextEdit *)addRow:(NSString *)key values:(NSArray<NSString *> *)values toSection:(NSUInteger)section
               problem:(NSString **)problem {
    UDExtBlock *block = nil;
    NSArray<UDExtEntry *> *rows = nil;
    UDConfigToken *open = nil, *close = nil;
    if (![self _section:section block:&block group:NULL rows:&rows open:&open close:&close]) {
        if (problem) *problem = @"The file has no such block.";
        return nil;
    }
    NSMutableArray<NSString *> *written = [NSMutableArray arrayWithObject:key];
    if (!UDConfigIsWord(key) || [key isEqualToString:@"{"] || [key isEqualToString:@"}"]) {
        if (problem) *problem = @"A key is one word.";
        return nil;
    }
    for (NSString *value in values) {
        NSString *token = [UDExtSource tokenTextOf:value];
        if (token == nil) {
            if (problem) *problem = @"A value is one token: no quote or line break in it, not a lone brace, not nothing.";
            return nil;
        }
        [written addObject:token];
    }
    // after the last row's line (before a brace on it), or the '{'
    NSUInteger after = rows.count ? UDRowEnd(rows.lastObject) : open ? NSMaxRange(open.range) : _text.length;
    NSUInteger at = UDConfigLineEnd(_text, after);
    if (close != nil && close.range.location >= after && close.range.location < at) at = close.range.location;
    NSString *indent = rows.count ? UDConfigIndentAt(_text, rows.lastObject.keyToken.range.location)
                                  : [UDConfigIndentAt(_text, open ? open.range.location : 0) stringByAppendingString:@"\t"];
    NSString *line = [written componentsJoinedByString:@"\t"];
    NSString *replacement = [NSString stringWithFormat:@"\n%@%@", indent, line];
    if (close != nil && at == close.range.location) replacement = [replacement stringByAppendingString:@"\n"];
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(at, 0) replacement:replacement
                                              tokenStart:at + 1 + indent.length];
    return [self _made:edit rereadingBlockAt:[self _locationOfBlock:block]];
}

- (UDTextEdit *)removeRow:(NSUInteger)rowIndex ofSection:(NSUInteger)section {
    UDExtBlock *block = nil;
    NSArray<UDExtEntry *> *rows = nil;
    UDConfigToken *open = nil, *close = nil;
    if (![self _section:section block:&block group:NULL rows:&rows open:&open close:&close] || rowIndex >= rows.count) return nil;
    UDExtEntry *row = rows[rowIndex];
    NSRange tokens = NSMakeRange(row.keyToken.range.location, UDRowEnd(row) - row.keyToken.range.location);
    NSRange lines = UDConfigLinesOf(_text, tokens);
    // a brace (or another row) on its line: its tokens alone, and the blanks before them
    BOOL alone = YES;
    for (UDConfigToken *token in @[ open ?: (id)[NSNull null], close ?: (id)[NSNull null], block.nameToken ?: (id)[NSNull null] ]) {
        if ([token isKindOfClass:[UDConfigToken class]] && NSIntersectionRange(lines, token.range).length > 0) alone = NO;
    }
    for (UDExtEntry *other in rows) {
        if (other != row && NSIntersectionRange(lines, other.keyToken.range).length > 0) alone = NO;
    }
    if (!alone) {
        const unsigned char *c = _text.bytes;
        NSUInteger from = tokens.location;
        while (from > 0 && (c[from - 1] == ' ' || c[from - 1] == '\t')) from--;
        lines = NSMakeRange(from, NSMaxRange(tokens) - from);
    }
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:lines replacement:@"" tokenStart:NSNotFound];
    return [self _made:edit rereadingBlockAt:[self _locationOfBlock:block]];
}

- (UDTextEdit *)replaceText:(NSString *)text inRange:(NSRange)range {
    if (NSMaxRange(range) > _text.length) return nil;
    NSUInteger blockAt = NSNotFound;
    for (UDExtBlock *block in self.file.blocks) {
        if (range.location > block.range.location && NSMaxRange(range) <= NSMaxRange(block.range)) {
            blockAt = block.nameToken.range.location;
        }
    }
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:range replacement:text tokenStart:range.location];
    if (_siege == nil && blockAt == NSNotFound) {
        _text = [edit applyTo:_text];
        for (UDExtFile *file in [self _files]) [self _rereadFile:file];
        [self _readProblems];
        return edit;
    }
    return [self _made:edit rereadingBlockAt:blockAt];
}

- (UDTextEdit *)addBlockNamed:(NSString *)name problem:(NSString **)problem {
    if (_siege != nil) {
        if (problem) *problem = @"A siege file's groups are the game's to ask for.";
        return nil;
    }
    BOOL unnamed = _kind == UDExtKindWeapons || _kind == UDExtKindItems;
    if (!unnamed && (!UDConfigIsWord(name) || [name isEqualToString:@"{"] || [name isEqualToString:@"}"])) {
        if (problem) *problem = @"A block's name is one word.";
        return nil;
    }
    const unsigned char *c = _text.bytes;
    NSString *before = _text.length && c[_text.length - 1] != '\n' ? @"\n" : @"";
    NSString *body = unnamed ? @"{\n}\n" : [NSString stringWithFormat:@"%@\n{\n}\n", name];
    NSUInteger at = _text.length, location = at + before.length;
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(at, 0) replacement:[before stringByAppendingString:body]
                                              tokenStart:location];
    return [self _madeBlock:edit at:location section:self.file.blocks.count];
}

/// @a edit made, which wrote a block at @a location: read as the block at
/// @a section of each game's file.
- (UDTextEdit *)_madeBlock:(UDTextEdit *)edit at:(NSUInteger)location section:(NSUInteger)section {
    _text = [edit applyTo:_text];
    for (UDExtFile *file in [self _files]) {
        [file followEdit:edit text:_text insertingBlockAt:location index:section];
    }
    [self _readProblems];
    return edit;
}

- (UDTextEdit *)removeBlock:(NSUInteger)section {
    UDExtBlock *block = nil;
    if (_siege != nil || ![self _section:section block:&block group:NULL rows:NULL open:NULL close:NULL]) return nil;
    NSRange lines = UDConfigLinesOf(_text, block.range);
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:lines replacement:@"" tokenStart:NSNotFound];
    NSUInteger location = block.nameToken.range.location;
    _text = [edit applyTo:_text];
    for (UDExtFile *file in [self _files]) {
        NSUInteger index = UDIndexOfBlockAt(file, location);
        if (index == NSNotFound) [self _rereadFile:file];
        else [file followEdit:edit text:_text removingBlock:index];
    }
    [self _readProblems];
    return edit;
}

- (UDTextEdit *)insertBlockText:(NSString *)text at:(NSUInteger)location section:(NSUInteger)section {
    if (_siege != nil || location > _text.length) return nil;
    NSData *bytes = UDLatin1Data(text);
    const unsigned char *c = bytes.bytes;
    NSUInteger skip = 0;
    while (skip < bytes.length && c[skip] <= ' ') skip++;
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(location, 0) replacement:text tokenStart:location + skip];
    return [self _madeBlock:edit at:location + skip section:section];
}

@end
