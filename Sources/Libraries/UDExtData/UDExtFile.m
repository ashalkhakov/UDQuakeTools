/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtFile.m — the keys, the entries, the blocks and the file; the file's
 * blocks are found and read by UDExtBlockReader (UDExtBlockReader.m).
 */

#import "UDExtFile.h"
#import "UDExtFileReading.h"

#pragma mark - Keys

@interface UDExtKey (UDExtMaking)
- (instancetype)initWithName:(NSString *)name valueKinds:(NSArray<NSNumber *> *)valueKinds summary:(NSString *)summary
                       games:(UDExtGame)games names:(nullable NSArray<NSString *> *)names;
- (void)_setRow:(const UDExtKeyRow *)row;
@end

@implementation UDExtKey {
    const UDExtKeyRow *_row;
}

- (const UDExtKeyRow *)row {
    return _row;
}

- (void)_setRow:(const UDExtKeyRow *)row {
    _row = row;
}

- (instancetype)initWithName:(NSString *)name valueKinds:(NSArray<NSNumber *> *)valueKinds summary:(NSString *)summary
                       games:(UDExtGame)games names:(NSArray<NSString *> *)names {
    self = [super init];
    if (self) {
        _name = [name copy];
        _valueKinds = [valueKinds copy];
        _summary = [summary copy];
        _games = games;
        _names = [names copy];
    }
    return self;
}

- (UDExtReadMode)readModeIn:(UDExtGame)game {
    if (_row == NULL || !(_games & game)) return UDExtReadNone;
    return game == UDExtGameSinglePlayer ? _row->readSP : _row->readMP;
}

- (UDExtCheck)checkIn:(UDExtGame)game {
    if (_row == NULL) return (UDExtCheck){ UDExtCheckNone, 0, 0 };
    return game == UDExtGameSinglePlayer ? _row->checkSP : _row->checkMP;
}

- (UDExtValueKind)valueKind {
    return self.valueKinds.count ? (UDExtValueKind)self.valueKinds.firstObject.integerValue : UDExtValueIgnored;
}

- (NSString *)syntax {
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    for (NSNumber *kind in self.valueKinds) [values addObject:[UDExtKey syntaxOfValueKind:(UDExtValueKind)kind.integerValue]];
    return [values componentsJoinedByString:@" "];
}

- (NSUInteger)partCount {
    if (self.valueKind == UDExtValueTriple) return 3;
    if (self.valueKind == UDExtValueRGBA) return 4;
    return MAX(self.valueKinds.count, 1u);
}

- (UDExtValueKind)valueKindOfPart:(NSUInteger)part {
    UDExtValueKind kind = self.valueKind;
    if (kind == UDExtValueTriple) return UDExtValueFloat;
    if (kind == UDExtValueRGBA) return part == 0 ? UDExtValueRGBA : UDExtValueInt;
    NSArray<NSNumber *> *kinds = self.valueKinds;
    if (kinds.count == 0) return UDExtValueString;
    return (UDExtValueKind)(part < kinds.count ? kinds[part] : kinds.lastObject).integerValue;
}

+ (BOOL)valueKindIsList:(UDExtValueKind)kind {
    return kind == UDExtValueNameList || kind == UDExtValueForcePowerLevels || kind == UDExtValueSkins;
}

- (BOOL)takesValue:(NSString *)value part:(NSUInteger)part problem:(NSString **)problem {
    switch ([self valueKindOfPart:part]) {
        case UDExtValueInt:
        case UDExtValueBool:
            if (UDConfigIsInteger(value)) return YES;
            if (problem) *problem = @"The game reads a whole number here.";
            return NO;
        case UDExtValueFloat:
            if (UDConfigIsFloat(value)) return YES;
            if (problem) *problem = @"The game reads a number here.";
            return NO;
        default:
            return YES;
    }
}

- (NSString *)gameNoteAmong:(UDExtGame)games {
    if (self.games == UDExtGameSinglePlayer) return @"Single player only.";
    if (self.games == UDExtGameMultiplayer && games == UDExtGameBoth) return @"Multiplayer only.";
    return nil;
}

+ (NSString *)syntaxOfValueKind:(UDExtValueKind)kind {
    switch (kind) {
        case UDExtValueInt: return @"<integer>";
        case UDExtValueFloat: return @"<number>";
        case UDExtValueBool: return @"<0 or 1>";
        case UDExtValueString: return @"<text>";
        case UDExtValueVector: return @"\"<x y z>\"";
        case UDExtValueVehicleType: return @"<VH_ type>";
        case UDExtValueAnim: return @"<BOTH_ animation>";
        case UDExtValueVehicleWeapon: return @"<vehicle weapon>";
        case UDExtValueModel: return @"<model>";
        case UDExtValueEffect: return @"<effect>";
        case UDExtValueShader: return @"<shader>";
        case UDExtValueSound: return @"<sound>";
        case UDExtValueNPC: return @"<NPC>";
        case UDExtValueVehicleModel: return @"<player model>";
        case UDExtValueSkins: return @"<skin|skin…>";
        case UDExtValueBone: return @"<bone>";
        case UDExtValueSaberType: return @"<SABER_ type>";
        case UDExtValueSaberColor: return @"<colour>";
        case UDExtValueSaberStyle: return @"<style>";
        case UDExtValueSaberMove: return @"<LS_ move>";
        case UDExtValueForcePower: return @"<FP_ power>";
        case UDExtValueSkin: return @"<skin file>";
        case UDExtValueSaber: return @"<saber>";
        case UDExtValuePlayerModel: return @"<player model>";
        case UDExtValueSurfaces: return @"<surface,surface…>";
        case UDExtValueRGBA: return @"<r g b a, or random>";
        case UDExtValueTeam: return @"<team>";
        case UDExtValueClass: return @"<CLASS_ class>";
        case UDExtValueRank: return @"<rank>";
        case UDExtValueWeapon: return @"<WP_ weapon>";
        case UDExtValueMoveType: return @"<move type>";
        case UDExtValueSoundSet: return @"<sound set>";
        case UDExtValueName: return @"<name>";
        case UDExtValueTriple: return @"<x> <y> <z>";
        case UDExtValueNameList: return @"<name|name…>";
        case UDExtValueForcePowerLevels: return @"<FP_power,level|…>";
        case UDExtValueSiegeClass: return @"<siege class>";
        case UDExtValueSiegeTeam: return @"<siege team>";
        case UDExtValueIgnored: return @"<anything>";
    }
    return @"<value>";
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@ %@", self.name, self.valueKinds];
}

@end

@implementation UDExtEntry

- (instancetype)initWithKeyToken:(UDConfigToken *)keyToken valueTokens:(NSArray<UDConfigToken *> *)valueTokens key:(UDExtKey *)key {
    self = [super init];
    if (self) {
        _keyToken = keyToken;
        _valueTokens = [valueTokens copy];
        _key = key;
    }
    return self;
}

- (NSString *)value {
    return self.valueTokens.firstObject.text ?: @"";
}

- (NSString *)valueOfPart:(NSUInteger)part {
    if (part >= self.valueTokens.count) return @"";
    NSString *text = self.valueTokens[part].text;
    if (text.length >= 2 && [text hasPrefix:@"\""] && [text hasSuffix:@"\""]) return [text substringWithRange:NSMakeRange(1, text.length - 2)];
    return [text hasPrefix:@"\""] ? [text substringFromIndex:1] : text;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@ %@", self.keyToken.text, [self.valueTokens valueForKey:@"text"]];
}

@end

@implementation UDExtBlock

- (UDExtEntry *)entryNamed:(NSString *)key {
    for (UDExtEntry *entry in self.entries.reverseObjectEnumerator) {
        if ([entry.keyToken.text caseInsensitiveCompare:key] == NSOrderedSame) return entry;
    }
    return nil;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@ %@", self.name, self.entries];
}

- (void)followEdit:(UDTextEdit *)edit {
    [self.nameToken followEdit:edit];
    if (self.openToken != self.nameToken) [self.openToken followEdit:edit];
    [self.closeToken followEdit:edit];
    for (UDExtEntry *entry in self.entries) {
        [entry.keyToken followEdit:edit];
        for (UDConfigToken *token in entry.valueTokens) [token followEdit:edit];
    }
    for (UDConfigProblem *problem in self.problems) [problem followEdit:edit];
    self.range = [edit rangeAfter:self.range];
}

@end

#pragma mark - The file

@implementation UDExtFile

+ (UDExtKind)kindOfPath:(NSString *)path {
    NSString *lower = path.lowercaseString;
    NSString *extension = lower.pathExtension;
    NSString *folder = lower.stringByDeletingLastPathComponent;
    if ([extension isEqualToString:@"npc"]) return UDExtKindNPC;
    if ([extension isEqualToString:@"sab"]) return UDExtKindSaber;
    if ([extension isEqualToString:@"veh"]) return UDExtKindVehicle;
    if ([extension isEqualToString:@"vwp"]) return UDExtKindVehicleWeapon;
    // the one file of each the game reads
    if ([folder isEqualToString:@"ext_data"] || [folder hasSuffix:@"/ext_data"]) {
        if ([lower.lastPathComponent isEqualToString:@"weapons.dat"]) return UDExtKindWeapons;
        if ([lower.lastPathComponent isEqualToString:@"items.dat"]) return UDExtKindItems;
    }
    return UDExtKindNone;
}

+ (UDExtGame)gamesOfKind:(UDExtKind)kind {
    switch (kind) {
        case UDExtKindNone: return 0;
        case UDExtKindWeapons:
        case UDExtKindItems: return UDExtGameSinglePlayer;
        default: return UDExtGameBoth;
    }
}

+ (NSArray<UDExtKey *> *)keysOfKind:(UDExtKind)kind game:(UDExtGame)game {
    NSMutableArray<UDExtKey *> *keys = [NSMutableArray array];
    for (UDExtKey *key in UDExtAllKeys(kind)) {
        if (key.games & game) [keys addObject:key];
    }
    return keys;
}

+ (NSArray<NSString *> *)namesOfValueKind:(UDExtValueKind)kind game:(UDExtGame)game {
    return UDExtNamesOfValueKind(kind, game);
}

+ (UDExtKey *)keyNamed:(NSString *)name ofKind:(UDExtKind)kind game:(UDExtGame)game {
    if (game == UDExtGameSinglePlayer || game == UDExtGameMultiplayer) {
        return [self _keysByNameOfKind:kind game:game][name.lowercaseString];
    }
    for (UDExtKey *key in UDExtAllKeys(kind)) {
        if ((key.games & game) && [key.name caseInsensitiveCompare:name] == NSOrderedSame) return key;
    }
    return nil;
}

/// @a kind's keys @a game reads by their names (lower case), the first of
/// each name.
+ (NSDictionary<NSString *, UDExtKey *> *)_keysByNameOfKind:(UDExtKind)kind game:(UDExtGame)game {
    static NSMutableDictionary<NSNumber *, NSDictionary<NSString *, UDExtKey *> *> *made;
    static NSLock *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        made = [NSMutableDictionary dictionary];
        lock = [[NSLock alloc] init];
    });
    NSNumber *index = @(kind * 4 + (NSInteger)game);
    [lock lock];
    NSDictionary<NSString *, UDExtKey *> *keys = made[index];
    if (keys == nil) {
        NSMutableDictionary<NSString *, UDExtKey *> *byName = [NSMutableDictionary dictionary];
        for (UDExtKey *key in UDExtAllKeys(kind)) {
            NSString *lower = key.name.lowercaseString;
            if ((key.games & game) && byName[lower] == nil) byName[lower] = key;
        }
        keys = [byName copy];
        made[index] = keys;
    }
    [lock unlock];
    return keys;
}

+ (instancetype)fileOfText:(NSData *)text kind:(UDExtKind)kind game:(UDExtGame)game name:(NSString *)name {
    UDExtFile *file = [[self alloc] init];
    file->_kind = kind;
    file->_game = game == UDExtGameSinglePlayer ? UDExtGameSinglePlayer : UDExtGameMultiplayer;
    // a kind one game reads is read as that one reads it
    if (!([self gamesOfKind:kind] & file->_game) && [self gamesOfKind:kind] != 0) file->_game = [self gamesOfKind:kind];
    file->_name = [name copy];
    file->_text = [text copy];
    [file _read];
    return file;
}

- (UDExtBlock *)blockNamed:(NSString *)name {
    for (UDExtBlock *block in self.blocks) {
        if ([block.name caseInsensitiveCompare:name] == NSOrderedSame) return block;
    }
    return nil;
}

- (void)_read {
    UDExtBlockReader *reader = [[UDExtBlockReader alloc] initWithText:self.text kind:self.kind game:self.game];
    NSArray<UDExtBlock *> *blocks = [reader blocks];
    NSMutableArray<UDConfigProblem *> *problems = [NSMutableArray array];
    for (UDExtBlock *block in blocks) [problems addObjectsFromArray:block.problems];
    [self _setBlocks:blocks problems:problems];
}

- (void)_setText:(NSData *)text {
    _text = [text copy];
}

- (void)_setBlocks:(NSArray<UDExtBlock *> *)blocks problems:(NSArray<UDConfigProblem *> *)problems {
    _blocks = blocks;
    _problems = problems;
}

@end

#pragma mark - Building blocks

@implementation UDExtBlockBuilder {
    NSMutableArray<UDExtEntry *> *_entries;
    NSMutableArray<UDConfigProblem *> *_problems;
}

- (instancetype)initWithNameToken:(UDConfigToken *)nameToken {
    self = [super init];
    if (self) {
        _nameToken = nameToken;
        _entries = [NSMutableArray array];
        _problems = [NSMutableArray array];
    }
    return self;
}

- (void)addEntryOfKeyToken:(UDConfigToken *)keyToken values:(NSArray<UDConfigToken *> *)valueTokens key:(UDExtKey *)key {
    if (!UDExtIsToken(keyToken)) return;
    NSMutableArray<UDConfigToken *> *values = [NSMutableArray arrayWithCapacity:valueTokens.count];
    for (UDConfigToken *token in valueTokens) {
        if (UDExtIsToken(token)) [values addObject:token];
    }
    [_entries addObject:[[UDExtEntry alloc] initWithKeyToken:keyToken valueTokens:values key:key]];
}

- (void)addWarning:(NSString *)message at:(NSUInteger)location {
    [_problems addObject:[[UDConfigProblem alloc] initWithMessage:message location:location error:NO]];
}

- (void)addError:(NSString *)message at:(NSUInteger)location {
    [_problems addObject:[[UDConfigProblem alloc] initWithMessage:message location:location error:YES]];
}

- (UDExtBlock *)blockEndingAt:(NSUInteger)end {
    UDExtBlock *block = [[UDExtBlock alloc] init];
    block.nameToken = self.nameToken;
    block.name = self.blockName ?: self.nameToken.text;
    block.openToken = self.openToken;
    block.closeToken = self.closeToken;
    block.entries = [_entries copy];
    NSUInteger start = self.nameToken.range.location;
    NSUInteger stop = self.closeToken ? NSMaxRange(self.closeToken.range) : MAX(end, NSMaxRange(self.nameToken.range));
    block.range = NSMakeRange(start, stop - start);
    block.isValid = self.valid;
    block.problems = [_problems copy];
    return block;
}

@end

#pragma mark - Making keys

UDExtKey *UDExtKeyOfRow(const UDExtKeyRow *row) {
    UDExtKey *key = UDExtMakeKey(@(row->name), @[@(row->kind)], @(row->summary), row->games, UDExtNamesOfTable(row->table));
    [key _setRow:row];
    return key;
}

UDExtKey *UDExtMakeKey(NSString *name, NSArray<NSNumber *> *valueKinds, NSString *summary, UDExtGame games,
                       NSArray<NSString *> *names) {
    return [[UDExtKey alloc] initWithName:name valueKinds:valueKinds summary:summary games:games names:names];
}
