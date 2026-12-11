/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDDeclKeywordDecl.m — decls kept as their tokens, cut where their engine
 * parser cuts them: Doom 3's materials, idTech 3's shaders.
 */

#import "UDDeclKeywordDecl.h"
#import "UDDeclCodec.h"
#import "UDDeclIncrementalStore.h"
#import "UDEngineSettings.h"
#import "UDSourceTokens.h"
#import "idFileSystem.h"
#import "idLexer.h"
#import "idToken.h"
#import <objc/runtime.h>

#pragma mark - UDDeclTextNode

@interface UDDeclTextNode ()
@property (nonatomic) UDDeclTextKind kind;
@property (nonatomic, copy, nullable) NSString *keyword;
@property (nonatomic, copy, nullable) NSArray<UDDeclTextNode *> *children;
@property (nonatomic) BOOL closed;
// Where it is in the text's bytes, while the parse goes.
@property (nonatomic) NSInteger leadingStart;
@property (nonatomic) NSInteger start;
@property (nonatomic) NSInteger keywordEnd;
@property (nonatomic) NSInteger closingStart;
@property (nonatomic, strong, nullable) NSMutableArray<UDDeclTextNode *> *mutableChildren;
@end

@implementation UDDeclTextNode

- (NSString *)description {
    return [NSString stringWithFormat:@"<%ld %@ %@>", (long)self.kind, self.keyword ?: @"", self.kind == UDDeclTextStage ? self.children : self.value];
}

@end

#pragma mark - UDDeclTextRecorder

@interface UDDeclTextRecorder ()
@property (nonatomic, strong) NSData *textData;
@property (nonatomic, strong) NSMutableArray<UDDeclTextNode *> *bodyNodes;
@property (nonatomic, strong) NSMutableArray<NSMutableArray<UDDeclTextNode *> *> *containers;
@property (nonatomic, strong) NSMutableArray<UDDeclTextNode *> *openStages;
@property (nonatomic, strong, nullable) UDDeclTextNode *lastNode;
@property (nonatomic) NSInteger bodyClosingStart;
@property (nonatomic, readwrite) BOOL bodyClosed;
@end

@implementation UDDeclTextRecorder

- (instancetype)initWithText:(NSData *)text lexer:(idLexer *)lexer {
    self = [super init];
    if (self) {
        _textData = text ?: [NSData data];
        _lexer = lexer;
        _bodyNodes = [NSMutableArray array];
        _containers = [NSMutableArray arrayWithObject:_bodyNodes];
        _openStages = [NSMutableArray array];
    }
    return self;
}

- (NSString *)sliceFrom:(NSInteger)start to:(NSInteger)end {
    if ( start < 0 || end < start || (NSUInteger)end > self.textData.length ) {
        return @"";
    }
    NSData *bytes = [self.textData subdataWithRange:NSMakeRange((NSUInteger)start, (NSUInteger)(end - start))];
    return [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding] ?:
           [[NSString alloc] initWithData:bytes encoding:NSISOLatin1StringEncoding] ?: @"";
}

- (NSInteger)offsetOf:(const char *)pointer inLexer:(idLexer *)src {
    return pointer != NULL ? (NSInteger)( pointer - [src buffer] ) : -1;
}

- (UDDeclTextNode *)noteToken:(idToken *)token inLexer:(idLexer *)src kind:(UDDeclTextKind)kind {
    if ( src != self.lexer || self.containers.count == 0 ) {
        return nil;
    }
    UDDeclTextNode *node = [[UDDeclTextNode alloc] init];
    node.kind = kind;
    node.leadingStart = [self offsetOf:token->whiteSpaceStart_p inLexer:src];
    node.start = [self offsetOf:token->whiteSpaceEnd_p inLexer:src];
    node.keywordEnd = node.start + (NSInteger)strlen( token->text );
    node.keyword = UDTokenString( token );
    [self.containers.lastObject addObject:node];
    self.lastNode = node;
    if ( kind == UDDeclTextStage ) {
        node.mutableChildren = [NSMutableArray array];
        node.closingStart = -1;
        [self.containers addObject:node.mutableChildren];
        [self.openStages addObject:node];
    }
    return node;
}

- (void)noteClose:(idToken *)token inLexer:(idLexer *)src {
    if ( src != self.lexer || self.containers.count == 0 ) {
        return;
    }
    NSInteger closingStart = [self offsetOf:token->whiteSpaceStart_p inLexer:src];
    if ( self.openStages.count > 0 && self.containers.count > 1 ) {
        UDDeclTextNode *stage = self.openStages.lastObject;
        stage.closingStart = closingStart;
        stage.closed = YES;
        [self.openStages removeLastObject];
        [self.containers removeLastObject];
    } else {
        self.bodyClosingStart = closingStart;
        self.bodyClosed = YES;
        [self.containers removeLastObject];
    }
}

/// What each keyword node read (a value the parse keeps none of: the text
/// after its keyword, to where what follows it begins).
- (void)finishNodes:(NSArray<UDDeclTextNode *> *)nodes until:(NSInteger)end {
    for (NSUInteger i = 0; i < nodes.count; i++) {
        UDDeclTextNode *node = nodes[i];
        NSInteger next = i + 1 < nodes.count ? nodes[i + 1].leadingStart : end;
        if ( node.kind == UDDeclTextStage ) {
            NSInteger childrenEnd = node.closed ? node.closingStart : next;
            [self finishNodes:node.mutableChildren until:childrenEnd];
            node.children = node.mutableChildren;
        } else {
            if ( node.value == nil && node.kind == UDDeclTextKeyword ) {
                node.value = [[self sliceFrom:node.keywordEnd to:next]
                              stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            }
        }
        node.mutableChildren = nil;
    }
}

- (void)noteUnparsedRest {
    UDDeclTextNode *last = self.lastNode;
    if ( last == nil || self.bodyClosed ) {
        return;
    }
    // Take the keyword it was on out of the level it was at.
    NSMutableArray<NSMutableArray<UDDeclTextNode *> *> *levels = [NSMutableArray arrayWithObject:self.bodyNodes];
    for (NSUInteger i = 0; i < levels.count; i++) {
        for (UDDeclTextNode *node in levels[i]) {
            if ( node.mutableChildren != nil ) [levels addObject:node.mutableChildren];
        }
    }
    NSMutableArray<UDDeclTextNode *> *level = nil;
    for (NSMutableArray<UDDeclTextNode *> *candidate in levels) {
        if ( [candidate containsObject:last] ) level = candidate;
    }
    // The decl's text ends with its close brace.
    const char *bytes = self.textData.bytes;
    NSInteger end = (NSInteger)self.textData.length;
    while ( end > 0 && bytes[end - 1] != '}' ) end--;
    NSInteger bodyEnd = end > 0 ? end - 1 : (NSInteger)self.textData.length;

    UDDeclTextNode *rest = [[UDDeclTextNode alloc] init];
    rest.kind = UDDeclTextUnparsed;
    rest.leadingStart = last.leadingStart;
    rest.start = last.start;
    rest.keyword = last.keyword;
    rest.value = nil;
    [level removeObject:last];
    [level addObject:rest];
    self.lastNode = rest;
    // The levels it was in are left unclosed; the body's brace is the text's last.
    self.bodyClosingStart = bodyEnd;
}

- (NSArray<UDDeclTextNode *> *)bodyGivingUp:(BOOL)gaveUp {
    BOOL rested = gaveUp && !self.bodyClosed && self.lastNode != nil;
    NSInteger bodyEnd = self.bodyClosed || rested ? self.bodyClosingStart : (NSInteger)self.textData.length;
    [self finishNodes:self.bodyNodes until:bodyEnd];
    return [self.bodyNodes copy];
}

@end

#pragma mark - UDDeclKey

@interface UDDeclKey ()
@property (nonatomic, readwrite) UDDeclKeyKind kind;
@property (nonatomic, copy, readwrite) NSArray<NSString *> *keywords;
@end

@implementation UDDeclKey

+ (instancetype)keyWithKind:(UDDeclKeyKind)kind keywords:(NSArray<NSString *> *)keywords {
    UDDeclKey *key = [[self alloc] init];
    key.kind = kind;
    key.keywords = keywords;
    return key;
}

@end

#pragma mark - What the parse says is where

/// A keyword the parse read: its tokens, [start, end), and what it read.
@interface UDDeclKeywordItem : NSObject
@property (nonatomic, copy, nullable) NSString *keyword;
@property (nonatomic, copy, nullable) NSString *value;
@property (nonatomic) NSUInteger start;
@property (nonatomic) NSUInteger end;
@property (nonatomic) BOOL unparsed;
@end

@implementation UDDeclKeywordItem
@end

/// A stage: its tokens, [start, end); its close brace's (NSNotFound when the
/// parse gave up in it); its keywords; or the shortcut keyword it is.
@interface UDDeclStageRange : NSObject
@property (nonatomic) NSUInteger start;
@property (nonatomic) NSUInteger end;
@property (nonatomic) NSUInteger closeIndex;
@property (nonatomic, copy) NSArray<UDDeclKeywordItem *> *items;
@property (nonatomic, strong, nullable) UDDeclKeywordItem *shortcut;
@end

@implementation UDDeclStageRange
@end

@interface UDDeclKeywordStructure : NSObject
@property (nonatomic, copy) NSArray<UDDeclKeywordItem *> *items;
@property (nonatomic, copy) NSArray<UDDeclStageRange *> *stages;
/// The decl's close brace's token (its tokens' count when it has none).
@property (nonatomic) NSUInteger closeIndex;
@end

@implementation UDDeclKeywordStructure
@end

/// What the parse's @a body makes of @a tokens: which of them are which
/// keyword and stage; a keyword of @a shortcuts is a stage by itself.
static UDDeclKeywordStructure *UDStructureOf(UDSourceTokens *tokens, NSArray<UDDeclTextNode *> *body, NSSet<NSString *> *shortcuts) {
    NSArray<NSNumber *> *offsets = tokens.byteOffsets;
    NSMutableDictionary<NSNumber *, NSNumber *> *indexOfOffset = [NSMutableDictionary dictionary];
    for (NSUInteger i = 0; i < tokens.tokens.count; i++) indexOfOffset[offsets[i]] = @(i);
    NSUInteger count = tokens.tokens.count;
    NSUInteger closeIndex = count > 0 && [tokens.tokens.lastObject.value isEqualToString:@"}"] ? count - 1 : count;

    NSUInteger (^indexOf)(NSInteger) = ^NSUInteger(NSInteger offset) {
        NSNumber *index = indexOfOffset[@(offset)];
        return index != nil ? index.unsignedIntegerValue : NSNotFound;
    };
    NSMutableArray<UDDeclKeywordItem *> *items = [NSMutableArray array];
    NSMutableArray<UDDeclStageRange *> *stages = [NSMutableArray array];
    for (NSUInteger n = 0; n < body.count; n++) {
        UDDeclTextNode *node = body[n];
        NSUInteger start = indexOf(node.leadingStart);
        NSUInteger end = n + 1 < body.count ? indexOf(body[n + 1].leadingStart) : closeIndex;
        if (start == NSNotFound || end == NSNotFound) continue;
        if (node.kind == UDDeclTextStage) {
            UDDeclStageRange *stage = [[UDDeclStageRange alloc] init];
            stage.start = start;
            stage.closeIndex = node.closed ? indexOf(node.closingStart) : NSNotFound;
            stage.end = stage.closeIndex != NSNotFound ? stage.closeIndex + 1 : end;
            NSUInteger childrenEnd = stage.closeIndex != NSNotFound ? stage.closeIndex : end;
            NSMutableArray<UDDeclKeywordItem *> *children = [NSMutableArray array];
            for (NSUInteger c = 0; c < node.children.count; c++) {
                UDDeclTextNode *child = node.children[c];
                UDDeclKeywordItem *item = [[UDDeclKeywordItem alloc] init];
                item.keyword = child.keyword;
                item.value = child.value;
                item.unparsed = child.kind == UDDeclTextUnparsed;
                item.start = indexOf(child.leadingStart);
                item.end = c + 1 < node.children.count ? indexOf(node.children[c + 1].leadingStart) : childrenEnd;
                if (item.start != NSNotFound && item.end != NSNotFound) [children addObject:item];
            }
            stage.items = children;
            [stages addObject:stage];
            continue;
        }
        UDDeclKeywordItem *item = [[UDDeclKeywordItem alloc] init];
        item.keyword = node.keyword;
        item.value = node.value;
        item.unparsed = node.kind == UDDeclTextUnparsed;
        item.start = start;
        item.end = end;
        if (!item.unparsed && item.keyword != nil && [shortcuts containsObject:item.keyword.lowercaseString]) {
            UDDeclStageRange *stage = [[UDDeclStageRange alloc] init];
            stage.start = start;
            stage.end = end;
            stage.closeIndex = NSNotFound;
            stage.items = @[];
            stage.shortcut = item;
            [stages addObject:stage];
        } else {
            [items addObject:item];
        }
    }
    UDDeclKeywordStructure *structure = [[UDDeclKeywordStructure alloc] init];
    structure.items = items;
    structure.stages = stages;
    structure.closeIndex = closeIndex;
    return structure;
}

static BOOL UDItemIs(UDDeclKeywordItem *item, NSString *keyword) {
    return !item.unparsed && item.keyword != nil && [item.keyword caseInsensitiveCompare:keyword] == NSOrderedSame;
}

/// Whether @a item is @a key's: one of its keywords, or for a parameter
/// flag its keyword with its parameter.
static BOOL UDItemIsKeys(UDDeclKeywordItem *item, UDDeclKey *key) {
    if (key.kind == UDDeclKeyParameterFlag) {
        return UDItemIs(item, key.keywords[0]) && item.value != nil
               && [item.value caseInsensitiveCompare:key.keywords[1]] == NSOrderedSame;
    }
    for (NSString *keyword in key.keywords) {
        if (UDItemIs(item, keyword)) return YES;
    }
    return NO;
}

/// @a key's value in @a items.
static id UDKeyValue(UDDeclKey *key, NSArray<UDDeclKeywordItem *> *items) {
    switch (key.kind) {
        case UDDeclKeyValue:
        case UDDeclKeyQuotedValue:
            for (UDDeclKeywordItem *item in items) {
                if (UDItemIs(item, key.keywords[0])) return item.value ?: @"";
            }
            return nil;
        case UDDeclKeyFlag:
            for (UDDeclKeywordItem *item in items) {
                if (UDItemIs(item, key.keywords[0])) return @YES;
            }
            return @NO;
        case UDDeclKeyParameterFlag:
            for (UDDeclKeywordItem *item in items) {
                if (UDItemIsKeys(item, key)) return @YES;
            }
            return @NO;
        case UDDeclKeyOneOf:
            for (UDDeclKeywordItem *item in items) {
                for (NSString *keyword in key.keywords) {
                    if (UDItemIs(item, keyword)) return keyword;
                }
            }
            return nil;
    }
    return nil;
}

/// @a tokens with @a key set to @a value among @a items: its first
/// keyword's value tokens changed, its keyword put in (at @a insertAt, after
/// @a leading) or taken out; for a flag or a one-of, its other keywords
/// taken out. A value's later keywords are their own (a second scroll
/// multiplies the first). New tokens are read with @a flags.
static NSArray<UDSourceToken *> *UDTokensSettingKey(UDDeclKey *key, id value, NSArray<UDDeclKeywordItem *> *items,
                                                   NSArray<UDSourceToken *> *tokens, NSUInteger insertAt, NSString *leading,
                                                   int flags) {
    if (value == [NSNull null]) value = nil;
    NSString *newKeyword = nil, *newValue = nil;
    switch (key.kind) {
        case UDDeclKeyValue:
        case UDDeclKeyQuotedValue: {
            NSString *text = [[value description] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if (text.length > 0) {
                newKeyword = key.keywords[0];
                newValue = key.kind == UDDeclKeyQuotedValue ? [NSString stringWithFormat:@"\"%@\"", text] : text;
            }
            break;
        }
        case UDDeclKeyFlag:
            if ([value boolValue]) newKeyword = key.keywords[0];
            break;
        case UDDeclKeyParameterFlag:
            if ([value boolValue]) {
                newKeyword = key.keywords[0];
                newValue = key.keywords[1];
            }
            break;
        case UDDeclKeyOneOf: {
            NSString *text = [value description];
            for (NSString *keyword in key.keywords) {
                if (text != nil && [keyword caseInsensitiveCompare:text] == NSOrderedSame) newKeyword = keyword;
            }
            break;
        }
    }
    BOOL isValue = key.kind == UDDeclKeyValue || key.kind == UDDeclKeyQuotedValue;

    NSMutableArray<UDDeclKeywordItem *> *matching = [NSMutableArray array];
    for (UDDeclKeywordItem *item in items) {
        if (UDItemIsKeys(item, key)) [matching addObject:item];
    }
    NSMutableArray<UDSourceToken *> *result = [tokens mutableCopy];
    // The others first, from the back: the indexes before them stay.
    if (!isValue) {
        for (NSUInteger i = matching.count; i > 1; i--) {
            UDDeclKeywordItem *other = matching[i - 1];
            [result removeObjectsInRange:NSMakeRange(other.start, other.end - other.start)];
        }
    }
    UDDeclKeywordItem *first = matching.firstObject;
    if (first != nil) {
        if (newKeyword == nil) {
            [result removeObjectsInRange:NSMakeRange(first.start, first.end - first.start)];
        } else if (key.kind == UDDeclKeyOneOf) {
            UDSourceToken *old = result[first.start];
            if (![old.value isEqualToString:newKeyword]) {
                result[first.start] = [UDSourceToken tokenWithLeading:old.leading text:newKeyword value:newKeyword];
            }
        } else if (isValue) {
            // The keyword as written; its value's tokens new.
            NSArray<UDSourceToken *> *valueTokens = [UDSourceTokens tokensOfText:[@"\t" stringByAppendingString:newValue] flags:flags].tokens;
            NSRange old = NSMakeRange(first.start + 1, first.end - first.start - 1);
            if (![[result subarrayWithRange:old] isEqualToArray:valueTokens] && ![first.value isEqualToString:[[value description] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]]) {
                [result replaceObjectsInRange:old withObjectsFromArray:valueTokens];
            }
        }
    } else if (newKeyword != nil) {
        NSString *text = newValue != nil ? [NSString stringWithFormat:@"%@%@\t%@", leading, newKeyword, newValue]
                                         : [leading stringByAppendingString:newKeyword];
        [result replaceObjectsInRange:NSMakeRange(MIN(insertAt, result.count), 0)
                 withObjectsFromArray:[UDSourceTokens tokensOfText:text flags:flags].tokens];
    }
    return result;
}

#pragma mark - UDDeclKeywordStage

@implementation UDDeclKeywordStage

+ (instancetype)stageOfDecl:(UDDeclKeywordDecl *)decl index:(NSUInteger)index {
    UDDeclKeywordStage *stage = [[self alloc] init];
    stage->_decl = decl;
    stage->_index = index;
    return stage;
}

- (BOOL)isEqual:(id)object {
    if (![object isKindOfClass:[UDDeclKeywordStage class]]) return NO;
    UDDeclKeywordStage *other = object;
    return other.decl == self.decl && other.index == self.index;
}

- (NSUInteger)hash {
    return self.index;
}

- (NSString *)shortcut {
    return [self.decl ud_shortcutOfStage:self.index value:NULL];
}

- (NSString *)text {
    return [self.decl ud_textOfStage:self.index];
}

- (id)valueForKey:(NSString *)key {
    if ([[self.decl class] ud_stageKeys][key] != nil) return [self.decl ud_valueOfStage:self.index forKey:key];
    return [super valueForKey:key];
}

- (void)setValue:(id)value forKey:(NSString *)key {
    if ([[self.decl class] ud_stageKeys][key] != nil) {
        [self.decl ud_setValue:value ofStage:self.index forKey:key];
        return;
    }
    [super setValue:value forKey:key];
}

@end

#pragma mark - UDDeclKeywordDecl

@implementation UDDeclKeywordDecl

@dynamic tokens;

static const void *UDStructureKey = &UDStructureKey;

+ (NSDictionary<NSString *, UDDeclKey *> *)ud_declKeys {
    return @{};
}

+ (NSDictionary<NSString *, UDDeclKey *> *)ud_stageKeys {
    return @{};
}

+ (NSSet<NSString *> *)ud_shortcutKeywords {
    return [NSSet set];
}

+ (int)ud_lexerFlagsForGame:(UDGameType)game {
    return DECL_LEXER_FLAGS;
}

- (UDGameType)ud_game {
    return [self ud_store].declManager.shaderDialect;
}

/// Its text's lexer flags, its game's.
- (int)ud_lexerFlags {
    return [[self class] ud_lexerFlagsForGame:[self ud_game]];
}

/// The game whose dialect a codec's file system's shaders are in (its profile's).
static UDGameType UDGameOfFileSystem(id fileSystem) {
    return [fileSystem isKindOfClass:[idFileSystem class]]
        ? ((idFileSystem *)fileSystem).settings.profile.shaderDialect : UDGameTypeUnknown;
}

+ (NSString *)ud_keywordLeading {
    return @"\n\t";
}

+ (NSString *)ud_stageKeywordLeading {
    return @"\n\t\t";
}

+ (Class)ud_stageClass {
    return [UDDeclKeywordStage class];
}

- (NSArray<UDDeclTextNode *> *)ud_bodyOfText:(NSString *)text {
    return @[];
}

+ (NSArray<NSString *> *)ud_declValueKeys {
    return [self ud_declKeys].allKeys;
}

+ (NSArray<NSString *> *)ud_stageValueKeys {
    return [self ud_stageKeys].allKeys;
}

// Its stages and every value of it change with its tokens, however they are
// set: an undo sets them without -setTokens:.
+ (NSSet<NSString *> *)keyPathsForValuesAffectingValueForKey:(NSString *)key {
    NSSet<NSString *> *keyPaths = [super keyPathsForValuesAffectingValueForKey:key];
    if ([key isEqualToString:@"stages"] || [self ud_declKeys][key] != nil) return [keyPaths setByAddingObject:@"tokens"];
    return keyPaths;
}

- (void)awakeFromFetch {
    [super awakeFromFetch];
    [self setPrimitiveValue:UDParsedSourceText(self)[@"tokens"] forKey:@"tokens"];
}

/// What the parse makes of its tokens as they are now.
- (UDDeclKeywordStructure *)ud_structure {
    UDSourceTokens *tokens = self.tokens ?: [UDSourceTokens tokensWithTokens:@[] trailing:@""];
    NSArray *cached = objc_getAssociatedObject(self, UDStructureKey);
    if (cached != nil && cached[0] == tokens) return cached[1];
    UDDeclKeywordStructure *structure = UDStructureOf(tokens, [self ud_bodyOfText:tokens.text], [[self class] ud_shortcutKeywords]);
    objc_setAssociatedObject(self, UDStructureKey, @[tokens, structure], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return structure;
}

- (void)ud_setTokenArray:(NSArray<UDSourceToken *> *)tokens {
    UDSourceTokens *current = self.tokens;
    if ([current.tokens isEqualToArray:tokens]) return;
    self.tokens = [UDSourceTokens tokensWithTokens:tokens trailing:current.trailing ?: @""];
}

- (NSArray<UDSourceToken *> *)ud_tokensOf:(NSString *)text {
    return [UDSourceTokens tokensOfText:text flags:[self ud_lexerFlags]].tokens;
}

- (NSArray *)stages {
    NSUInteger count = [self ud_structure].stages.count;
    NSMutableArray *stages = [NSMutableArray arrayWithCapacity:count];
    Class stageClass = [[self class] ud_stageClass];
    for (NSUInteger i = 0; i < count; i++) [stages addObject:[stageClass stageOfDecl:self index:i]];
    return stages;
}

- (id)valueForKey:(NSString *)key {
    UDDeclKey *declKey = [[self class] ud_declKeys][key];
    if (declKey != nil) return UDKeyValue(declKey, [self ud_structure].items);
    return [super valueForKey:key];
}

- (void)setValue:(id)value forKey:(NSString *)key {
    UDDeclKey *declKey = [[self class] ud_declKeys][key];
    if (declKey == nil) {
        [super setValue:value forKey:key];
        return;
    }
    UDDeclKeywordStructure *structure = [self ud_structure];
    // A new keyword goes after the decl's own before its first stage, or
    // after its open brace.
    NSUInteger firstStage = structure.stages.count > 0 ? structure.stages[0].start : structure.closeIndex;
    NSUInteger insertAt = 1;
    for (UDDeclKeywordItem *item in structure.items) {
        if (item.start < firstStage && !item.unparsed) insertAt = item.end;
    }
    [self ud_setTokenArray:UDTokensSettingKey(declKey, value, structure.items, self.tokens.tokens ?: @[],
                                              insertAt, [[self class] ud_keywordLeading], [self ud_lexerFlags])];
}

#pragma mark - Stages

- (NSString *)ud_shortcutOfStage:(NSUInteger)index value:(NSString **)value {
    UDDeclKeywordStructure *structure = [self ud_structure];
    if (index >= structure.stages.count) return nil;
    UDDeclKeywordItem *shortcut = structure.stages[index].shortcut;
    if (value != NULL) *value = shortcut.value;
    return shortcut.keyword;
}

- (id)ud_valueOfStage:(NSUInteger)index forKey:(NSString *)key {
    UDDeclKeywordStructure *structure = [self ud_structure];
    if (index >= structure.stages.count) return nil;
    UDDeclStageRange *stage = structure.stages[index];
    UDDeclKey *stageKey = [[self class] ud_stageKeys][key];
    if (stage.shortcut != nil || stageKey == nil) return nil;
    return UDKeyValue(stageKey, stage.items);
}

- (void)ud_setValue:(id)value ofStage:(NSUInteger)index forKey:(NSString *)key {
    UDDeclKeywordStructure *structure = [self ud_structure];
    if (index >= structure.stages.count) return;
    UDDeclStageRange *stage = structure.stages[index];
    UDDeclKey *stageKey = [[self class] ud_stageKeys][key];
    if (stage.shortcut != nil || stageKey == nil) return;
    NSUInteger insertAt = stage.closeIndex != NSNotFound ? stage.closeIndex : stage.end;
    [self ud_setTokenArray:UDTokensSettingKey(stageKey, value, stage.items, self.tokens.tokens, insertAt,
                                              [[self class] ud_stageKeywordLeading], [self ud_lexerFlags])];
}

/// The shortcut stage @a index's value, set: its tokens after its keyword.
- (void)ud_setShortcutValue:(NSString *)value ofStage:(NSUInteger)index {
    UDDeclKeywordStructure *structure = [self ud_structure];
    if (index >= structure.stages.count || structure.stages[index].shortcut == nil) return;
    UDDeclKeywordItem *shortcut = structure.stages[index].shortcut;
    UDDeclKey *key = [UDDeclKey keyWithKind:UDDeclKeyValue keywords:@[shortcut.keyword]];
    [self ud_setTokenArray:UDTokensSettingKey(key, value, @[shortcut], self.tokens.tokens, NSNotFound, @"",
                                              [self ud_lexerFlags])];
}

- (void)ud_replaceStage:(NSUInteger)index withText:(NSString *)text {
    UDDeclKeywordStructure *structure = [self ud_structure];
    if (index >= structure.stages.count) return;
    UDDeclStageRange *stage = structure.stages[index];
    NSArray<UDSourceToken *> *tokens = self.tokens.tokens;
    NSMutableArray<UDSourceToken *> *replaced = [tokens mutableCopy];
    [replaced replaceObjectsInRange:NSMakeRange(stage.start, stage.end - stage.start)
               withObjectsFromArray:[self ud_tokensOf:[tokens[stage.start].leading stringByAppendingString:text]]];
    [self ud_setTokenArray:replaced];
}

- (NSString *)ud_textOfStage:(NSUInteger)index {
    UDDeclKeywordStructure *structure = [self ud_structure];
    if (index >= structure.stages.count) return @"";
    UDDeclStageRange *stage = structure.stages[index];
    NSMutableString *text = [NSMutableString string];
    NSArray<UDSourceToken *> *tokens = self.tokens.tokens;
    for (NSUInteger i = stage.start; i < stage.end; i++) {
        if (i > stage.start) [text appendString:tokens[i].leading];
        [text appendString:tokens[i].text];
    }
    return text;
}

- (void)ud_insertStageText:(NSString *)text atIndex:(NSUInteger)index {
    UDDeclKeywordStructure *structure = [self ud_structure];
    NSUInteger at = index < structure.stages.count ? structure.stages[index].start : structure.closeIndex;
    NSMutableArray<UDSourceToken *> *tokens = [self.tokens.tokens mutableCopy] ?: [NSMutableArray array];
    [tokens replaceObjectsInRange:NSMakeRange(MIN(at, tokens.count), 0)
             withObjectsFromArray:[self ud_tokensOf:[[[self class] ud_keywordLeading] stringByAppendingString:text]]];
    [self ud_setTokenArray:tokens];
}

- (void)ud_removeStageAtIndex:(NSUInteger)index {
    UDDeclKeywordStructure *structure = [self ud_structure];
    if (index >= structure.stages.count) return;
    UDDeclStageRange *stage = structure.stages[index];
    NSMutableArray<UDSourceToken *> *tokens = [self.tokens.tokens mutableCopy];
    [tokens removeObjectsInRange:NSMakeRange(stage.start, stage.end - stage.start)];
    [self ud_setTokenArray:tokens];
}

- (void)ud_exchangeStageAtIndex:(NSUInteger)index withStageAtIndex:(NSUInteger)otherIndex {
    UDDeclKeywordStructure *structure = [self ud_structure];
    if (index >= structure.stages.count || otherIndex >= structure.stages.count || index == otherIndex) return;
    UDDeclStageRange *a = structure.stages[MIN(index, otherIndex)];
    UDDeclStageRange *b = structure.stages[MAX(index, otherIndex)];
    NSArray<UDSourceToken *> *tokens = self.tokens.tokens;
    NSMutableArray<UDSourceToken *> *result = [NSMutableArray arrayWithCapacity:tokens.count];
    [result addObjectsFromArray:[tokens subarrayWithRange:NSMakeRange(0, a.start)]];
    [result addObjectsFromArray:[tokens subarrayWithRange:NSMakeRange(b.start, b.end - b.start)]];
    [result addObjectsFromArray:[tokens subarrayWithRange:NSMakeRange(a.end, b.start - a.end)]];
    [result addObjectsFromArray:[tokens subarrayWithRange:NSMakeRange(a.start, a.end - a.start)]];
    [result addObjectsFromArray:[tokens subarrayWithRange:NSMakeRange(b.end, tokens.count - b.end)]];
    [self ud_setTokenArray:result];
}

#pragma mark - The codec

+ (NSDictionary<NSString *, id> *)ud_tokensValuesFromText:(NSData *)data
                                                     name:(NSString *)name
                                                 fileName:(NSString *)fileName
                                                  lineNum:(int)lineNum
                                               fileSystem:(id)fileSystem
                                                    error:(NSError **)error {
    // The lexer finds the body's brace (and says what it finds wrong).
    int flags = [self ud_lexerFlagsForGame:UDGameOfFileSystem(fileSystem)];
    if (UDDeclCodecLexerWithFlags(data, name, fileName, lineNum, flags, fileSystem, error) == nil) {
        return nil;
    }
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?:
                     [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding] ?: @"";
    UDSourceTokens *all = [UDSourceTokens tokensOfText:text flags:flags];
    NSUInteger brace = NSNotFound;
    for (NSUInteger i = 0; i < all.tokens.count; i++) {
        if ([all.tokens[i].value isEqualToString:@"{"]) {
            brace = i;
            break;
        }
    }
    if (brace == NSNotFound) return nil;
    NSMutableArray<UDSourceToken *> *body = [[all.tokens subarrayWithRange:NSMakeRange(brace, all.tokens.count - brace)] mutableCopy];
    body[0] = [UDSourceToken tokenWithLeading:@"" text:body[0].text value:body[0].value];
    return @{@"tokens": [UDSourceTokens tokensWithTokens:body trailing:all.trailing]};
}

+ (NSData *)ud_textOfTokensValues:(NSDictionary<NSString *, id> *)values defaultDefinition:(NSString *)defaultDefinition {
    UDSourceTokens *tokens = values[@"tokens"];
    NSString *text = tokens != nil ? tokens.text : defaultDefinition;
    // The decl's text ends with its close brace.
    text = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}

- (NSUInteger)ud_moveStageAtIndex:(NSUInteger)index toRow:(NSUInteger)row {
    NSUInteger count = self.stages.count;
    if (index >= count || row > count) return NSNotFound;
    NSUInteger to = row > index ? row - 1 : row;
    if (to == index) return NSNotFound;
    for (NSUInteger at = index; at != to; at = to > at ? at + 1 : at - 1) {
        [self ud_exchangeStageAtIndex:at withStageAtIndex:to > at ? at + 1 : at - 1];
    }
    return to;
}

@end
