/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtFile.m — a file's blocks walked as the game finds them (each
 * kind's LoadParms: the name, SkipBracedSection), each read by its kind's
 * ParseParms (UDExtVehicles.m …).
 */

#import "UDExtFile.h"
#import "UDExtFileReading.h"
#import "UDExtReader.h"

#pragma mark - Keys

@implementation UDExtKey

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
    for (UDExtKey *key in UDExtAllKeys(kind)) {
        if ((key.games & game) && [key.name caseInsensitiveCompare:name] == NSOrderedSame) return key;
    }
    return nil;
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

/// The LoadParms' finding loop: each name, its braced section skipped; the
/// block of each read by its kind's ParseParms, as if it were wanted.
- (void)_read {
    if (self.kind == UDExtKindWeapons || self.kind == UDExtKindItems) {
        [self _readDat];
        return;
    }
    UDExtReader *walk = [self _readerOf:self.text];
    UDExtReader *reader = [self _readerOf:self.text];
    NSMutableArray<UDExtBlock *> *blocks = [NSMutableArray array];
    const char *p = walk.start;
    while ( p )
    {
        const char *token = UDX_COM_ParseExt( walk, &p, YES );
        if ( token[0] == 0 )
        {
            break;
        }
        [blocks addObject:[self _blockNamedBy:walk.lastToken reader:reader walk:walk p:&p]];
    }
    [self _setBlocks:blocks problems:reader.problems];
}

- (void)_setText:(NSData *)text {
    _text = [text copy];
}

- (UDExtReader *)_readerOf:(NSData *)text {
    UDExtReader *reader = [[UDExtReader alloc] initWithText:text parseName:@""];
    reader.singlePlayer = self.game == UDExtGameSinglePlayer;
    return reader;
}

/// The block @a nameToken names, read by @a reader as if it were wanted;
/// @a walk's *p (after the name) past its braced section.
- (UDExtBlock *)_blockNamedBy:(UDConfigToken *)nameToken reader:(UDExtReader *)reader walk:(UDExtReader *)walk
                            p:(const char **)p {
    UDExtBlockBuilder *builder = [[UDExtBlockBuilder alloc] initWithNameToken:nameToken reader:reader];
    const char *after = reader.start + NSMaxRange(nameToken.range);
    [reader beginParseSession:@""];
    [reader setLine:UDConfigLineAt(self.text, nameToken.range.location)];
    builder.valid = [self _readBlock:builder from:after];
    if ( self.game == UDExtGameSinglePlayer )
    {
        UDX_SkipBracedSectionSP( walk, p );
    }
    else
    {
        UDX_SkipBracedSection( walk, p, 0 );
    }
    NSUInteger end = *p ? [walk locationOf:*p] : self.text.length;
    return [builder blockEndingAt:end];
}

- (void)_setBlocks:(NSArray<UDExtBlock *> *)blocks problems:(NSArray<UDConfigProblem *> *)problems {
    _blocks = blocks;
    _problems = problems;
}

/// The kind's ParseParms on the block @a builder names, its '{' at @a p.
- (BOOL)_readBlock:(UDExtBlockBuilder *)builder from:(const char *)p {
    switch (self.kind) {
        case UDExtKindVehicle: return [self _readVehicle:builder from:p];
        case UDExtKindVehicleWeapon: return [self _readVehicleWeapon:builder from:p];
        case UDExtKindSaber: return [self _readSaber:builder from:p];
        case UDExtKindNPC: return [self _readNPC:builder from:p];
        default: return NO;
    }
}

@end

#pragma mark - Building blocks

@implementation UDExtBlockBuilder {
    NSMutableArray<UDExtEntry *> *_entries;
}

- (instancetype)initWithNameToken:(UDConfigToken *)nameToken reader:(UDExtReader *)reader {
    self = [super init];
    if (self) {
        _nameToken = nameToken;
        _reader = reader;
        _problemMark = reader.problems.count;
        _entries = [NSMutableArray array];
    }
    return self;
}

- (const char *)name {
    return [self.nameToken.text cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "";
}

- (NSUInteger)mark {
    return self.reader.tokens.count;
}

- (void)noteBrace:(NSUInteger)mark {
    UDConfigToken *token = [self.reader tokensSince:mark].firstObject;
    if ([token.text isEqualToString:@"{"]) self.openToken = token;
    else if ([token.text isEqualToString:@"}"]) self.closeToken = token;
}

- (void)addEntrySince:(NSUInteger)mark key:(UDExtKey *)key {
    NSArray<UDConfigToken *> *tokens = [self.reader tokensSince:mark];
    if (tokens.count == 0) return;
    [_entries addObject:[[UDExtEntry alloc] initWithKeyToken:tokens[0]
                                                 valueTokens:[tokens subarrayWithRange:NSMakeRange(1, tokens.count - 1)]
                                                         key:key]];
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
    NSArray<UDConfigProblem *> *problems = self.reader.problems;
    block.problems = [problems subarrayWithRange:NSMakeRange(self.problemMark, problems.count - self.problemMark)];
    return block;
}

@end

#pragma mark - The keys' tables

NSArray<UDExtKey *> *UDExtAllKeys(UDExtKind kind) {
    static NSDictionary<NSNumber *, NSArray<UDExtKey *> *> *all;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        all = @{
            @(UDExtKindVehicle): UDExtVehicleKeys(NO),
            @(UDExtKindVehicleWeapon): UDExtVehicleKeys(YES),
            @(UDExtKindSaber): UDExtSaberKeys(),
            @(UDExtKindNPC): UDExtNPCKeys(),
            @(UDExtKindWeapons): UDExtDatKeys(NO),
            @(UDExtKindItems): UDExtDatKeys(YES),
        };
    });
    return all[@(kind)] ?: @[];
}

UDExtKey *UDExtMakeKey(NSString *name, NSArray<NSNumber *> *valueKinds, NSString *summary, UDExtGame games,
                       NSArray<NSString *> *names) {
    return [[UDExtKey alloc] initWithName:name valueKinds:valueKinds summary:summary games:games names:names];
}
