/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDGenericParser2.m — the group text read as the games read it
 * (docs/specs/jka/effects.md, section c), every token kept with its place.
 */

#import "UDGenericParser2.h"
#import "UDEffectData.h"

#include <string.h>

// ---------------------------------------------------------------------------
// MARK: - Tokens
// ---------------------------------------------------------------------------

/// Where a reading is: the text (to its first 0 byte) and the next token's start.
typedef struct {
    const unsigned char *bytes;
    NSUInteger length;
    NSUInteger at;
} UDGPReader;

/// A reading of @a bytes (UDConfigTextBytes': kept by the caller while it reads).
static UDGPReader UDGPReaderOfBytes(NSData *bytes) {
    const unsigned char *base = bytes.bytes;
    // the 0 UDConfigTextBytes adds ends it, if none comes before
    return (UDGPReader){ .bytes = base, .length = strlen((const char *)base), .at = 0 };
}

static BOOL UDGPIsBlank(unsigned char c) {
    return c >= 0x01 && c <= 0x20;
}

/// Past the blanks and comments before a token.
static void UDGPSkipSpace(UDGPReader *reader) {
    const unsigned char *b = reader->bytes;
    NSUInteger n = reader->length, i = reader->at;
    while (i < n) {
        if (UDGPIsBlank(b[i])) {
            i++;
        } else if (b[i] == '/' && i + 1 < n && b[i + 1] == '/') {
            while (i < n && b[i] != 0x0A) i++;
        } else if (b[i] == '/' && i + 1 < n && b[i + 1] == '*') {
            i += 2;
            while (i + 1 < n && !(b[i] == '*' && b[i + 1] == '/')) i++;
            i = i + 1 < n ? i + 2 : n;
        } else {
            break;
        }
    }
    reader->at = i;
}

/// The next token, in value mode (the rest of the line) or name mode (a
/// word); its text empty at the end of the text, and for one too long.
static UDConfigToken *UDGPReadToken(UDGPReader *reader, BOOL valueMode) {
    UDGPSkipSpace(reader);
    const unsigned char *b = reader->bytes;
    NSUInteger n = reader->length, start = reader->at, textStart = start, textEnd, next;
    if (start >= n) return [[UDConfigToken alloc] initWithText:@"" range:NSMakeRange(n, 0)];
    if (b[start] == '"') {
        textStart = start + 1;
        textEnd = textStart;
        while (textEnd < n && b[textEnd] != '"') textEnd++;
        next = textEnd < n ? textEnd + 1 : n;
        reader->at = next;
        NSRange range = NSMakeRange(start, next - start);
        if (textEnd - textStart >= (NSUInteger)UDFxLimitTokenBytes) return [[UDConfigToken alloc] initWithText:@"" range:range];
        NSString *text = [[NSString alloc] initWithBytes:b + textStart length:textEnd - textStart encoding:NSISOLatin1StringEncoding];
        return [[UDConfigToken alloc] initWithText:text range:range];
    }
    if (!valueMode) {
        textEnd = start;
        while (textEnd < n && !UDGPIsBlank(b[textEnd])) textEnd++;
        next = textEnd;
    } else {
        textEnd = start;
        while (textEnd < n && b[textEnd] != 0x0A && b[textEnd] != 0x0D
               && !(b[textEnd] == '/' && textEnd + 1 < n && (b[textEnd + 1] == '/' || b[textEnd + 1] == '*'))) textEnd++;
        next = textEnd;
        // what is below a blank off its end; blanks kept
        while (textEnd > start && b[textEnd - 1] < 0x20) textEnd--;
    }
    reader->at = next;
    NSRange range = NSMakeRange(start, textEnd - start);
    if (range.length >= (NSUInteger)UDFxLimitTokenBytes) return [[UDConfigToken alloc] initWithText:@"" range:range];
    NSString *text = [[NSString alloc] initWithBytes:b + start length:range.length encoding:NSISOLatin1StringEncoding];
    return [[UDConfigToken alloc] initWithText:text range:range];
}


// ---------------------------------------------------------------------------
// MARK: - Values
// ---------------------------------------------------------------------------

@interface UDGPValue ()
@property (nonatomic, strong) UDConfigToken *name;
@property (nonatomic, strong) NSMutableArray<UDConfigToken *> *mutableValues;
@property (nonatomic, strong, nullable) UDConfigToken *open;
@property (nonatomic, strong, nullable) UDConfigToken *close;
- (instancetype)initWithName:(UDConfigToken *)name;
- (void)shiftBy:(NSUInteger)offset;
@end

@implementation UDGPValue

- (NSArray<UDConfigToken *> *)values {
    return _mutableValues;
}

- (NSString *)topValue {
    return _mutableValues.firstObject.text;
}

- (BOOL)isList {
    return _mutableValues.count > 1;
}

- (BOOL)isWrittenAsList {
    return _open != nil;
}

- (NSArray<NSString *> *)names {
    if (!self.isWrittenAsList) return self.topValue.length > 0 ? @[self.topValue] : @[];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (UDConfigToken *value in _mutableValues) [names addObject:value.text];
    return names;
}

- (NSArray<NSString *> *)words {
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    for (NSString *word in [self.topValue ?: @"" componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]) {
        if (word.length > 0) [words addObject:word];
    }
    return words;
}

/// @a word's index in @a words, case aside (NSNotFound: not there).
static NSUInteger UDIndexOfWord(NSArray<NSString *> *words, NSString *word) {
    for (NSUInteger i = 0; i < words.count; i++) {
        if ([words[i] caseInsensitiveCompare:word] == NSOrderedSame) return i;
    }
    return NSNotFound;
}

- (BOOL)hasWord:(NSString *)word {
    return UDIndexOfWord(self.words, word) != NSNotFound;
}

+ (NSString *)valueOfPair:(UDGPValue *)pair withWord:(NSString *)word on:(BOOL)on {
    NSMutableArray<NSString *> *words = [(pair ? pair.words : @[]) mutableCopy];
    NSUInteger index = UDIndexOfWord(words, word);
    if (on && index == NSNotFound) [words addObject:word];
    if (!on && index != NSNotFound) [words removeObjectAtIndex:index];
    return words.count > 0 ? [words componentsJoinedByString:@" "] : nil;
}

- (void)followEdit:(UDTextEdit *)edit {
    [_name followEdit:edit];
    for (UDConfigToken *value in _mutableValues) [value followEdit:edit];
    [_open followEdit:edit];
    [_close followEdit:edit];
}

/// Every token @a offset bytes on (a snippet's, read alone, put where it is written).
- (void)shiftBy:(NSUInteger)offset {
    for (UDConfigToken *token in [self tokens]) token.range = NSMakeRange(token.range.location + offset, token.range.length);
}

- (NSArray<UDConfigToken *> *)tokens {
    NSMutableArray *tokens = [NSMutableArray arrayWithObject:_name];
    [tokens addObjectsFromArray:_mutableValues];
    if (_open) [tokens addObject:_open];
    if (_close) [tokens addObject:_close];
    return tokens;
}

- (NSRange)range {
    NSUInteger end = NSMaxRange(_name.range);
    if (_mutableValues.count > 0) end = MAX(end, NSMaxRange(_mutableValues.lastObject.range));
    if (_open) end = MAX(end, NSMaxRange(_open.range));
    if (_close) end = MAX(end, NSMaxRange(_close.range));
    return NSMakeRange(_name.range.location, end - _name.range.location);
}

- (instancetype)initWithName:(UDConfigToken *)name {
    if (!(self = [super init])) return nil;
    _name = name;
    _mutableValues = [NSMutableArray array];
    return self;
}


@end

// ---------------------------------------------------------------------------
// MARK: - Groups
// ---------------------------------------------------------------------------

@interface UDGPGroup ()
@property (nonatomic, strong, nullable) UDConfigToken *name;
@property (nonatomic, strong, nullable) UDConfigToken *open;
@property (nonatomic, strong, nullable) UDConfigToken *close;
@property (nonatomic, weak, nullable) UDGPGroup *parent;
@property (nonatomic, strong) NSMutableArray<UDGPValue *> *mutablePairs;
@property (nonatomic, strong) NSMutableArray<UDGPGroup *> *mutableSubGroups;
@property (nonatomic) NSUInteger textEnd;
@end

@implementation UDGPGroup

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _mutablePairs = [NSMutableArray array];
    _mutableSubGroups = [NSMutableArray array];
    return self;
}

+ (instancetype)topLevelOfText:(NSData *)text complete:(BOOL *)complete {
    __attribute__((objc_precise_lifetime)) NSData *bytes = UDConfigTextBytes(text);
    UDGPReader reader = UDGPReaderOfBytes(bytes);
    UDGPGroup *top = [[self alloc] init];
    top.textEnd = text.length;
    BOOL done = [top readBody:&reader];
    if (complete) *complete = done;
    return top;
}

- (NSArray<UDGPValue *> *)pairs {
    return _mutablePairs;
}

- (NSArray<UDGPGroup *> *)subGroups {
    return _mutableSubGroups;
}

- (NSRange)range {
    if (!_name) return NSMakeRange(0, _textEnd);
    NSUInteger end = _close ? NSMaxRange(_close.range) : _textEnd;
    return NSMakeRange(_name.range.location, end - _name.range.location);
}

- (BOOL)holdsOnly:(UDGPValue *)pair {
    return self.subGroups.count == 0 && self.pairs.count == 1 && self.pairs.firstObject == pair;
}

- (UDGPValue *)pairNamed:(NSString *)name {
    for (UDGPValue *pair in _mutablePairs) {
        if ([pair.name.text caseInsensitiveCompare:name] == NSOrderedSame) return pair;
    }
    return nil;
}

- (void)followEdit:(UDTextEdit *)edit {
    // the top level is the whole text, whatever is written at its end
    if (!_name) _textEnd = (NSUInteger)((NSInteger)_textEnd + (NSInteger)edit.replacementLength - (NSInteger)edit.range.length);
    else if (!_close) _textEnd = [edit rangeAfter:NSMakeRange(_textEnd, 0)].location;
    [_name followEdit:edit];
    [_open followEdit:edit];
    [_close followEdit:edit];
    for (UDGPValue *pair in _mutablePairs) [pair followEdit:edit];
    for (UDGPGroup *group in _mutableSubGroups) [group followEdit:edit];
}

- (void)shiftBy:(NSUInteger)offset {
    for (UDConfigToken *token in @[ _name ?: (id)[NSNull null], _open ?: (id)[NSNull null], _close ?: (id)[NSNull null] ]) {
        if ([token isKindOfClass:[UDConfigToken class]]) token.range = NSMakeRange(token.range.location + offset, token.range.length);
    }
    if (!_close) _textEnd += offset;
    for (UDGPValue *pair in _mutablePairs) [pair shiftBy:offset];
    for (UDGPGroup *group in _mutableSubGroups) [group shiftBy:offset];
}

- (void)removePair:(UDGPValue *)pair {
    [_mutablePairs removeObjectIdenticalTo:pair];
}

- (void)removeSubGroup:(UDGPGroup *)group {
    [_mutableSubGroups removeObjectIdenticalTo:group];
}

- (void)insertBodyOfText:(NSData *)text at:(NSUInteger)location {
    UDGPGroup *body = [UDGPGroup topLevelOfText:text complete:NULL];
    NSUInteger pairIndex = 0, groupIndex = 0;
    while (pairIndex < _mutablePairs.count && _mutablePairs[pairIndex].name.range.location < location) pairIndex++;
    while (groupIndex < _mutableSubGroups.count && _mutableSubGroups[groupIndex].name.range.location < location) groupIndex++;
    for (UDGPValue *pair in body.mutablePairs) {
        [pair shiftBy:location];
        [_mutablePairs insertObject:pair atIndex:pairIndex++];
    }
    for (UDGPGroup *group in body.mutableSubGroups) {
        [group shiftBy:location];
        group.parent = self;
        [_mutableSubGroups insertObject:group atIndex:groupIndex++];
    }
}

- (UDGPGroup *)groupHolding:(NSUInteger)location {
    for (UDGPGroup *group in _mutableSubGroups) {
        NSRange range = group.range;
        if (location >= range.location && location < NSMaxRange(range)) return [group groupHolding:location];
    }
    return self;
}

- (NSArray<NSNumber *> *)indexPath {
    UDGPGroup *parent = _parent;
    if (parent == nil) return @[];
    NSUInteger index = [parent.subGroups indexOfObjectIdenticalTo:self];
    return [parent.indexPath arrayByAddingObject:@(index)];
}

- (UDGPGroup *)groupAtIndexPath:(NSArray<NSNumber *> *)indexPath {
    UDGPGroup *group = self;
    for (NSNumber *index in indexPath) {
        NSArray<UDGPGroup *> *groups = group.subGroups;
        if (index.unsignedIntegerValue >= groups.count) return nil;
        group = groups[index.unsignedIntegerValue];
    }
    return group;
}


/// The entries of its body read from @a reader, to its "}" or the end: YES
/// when the reading ends as the text says (a "}" closing it, or the end of
/// the text at the top level), NO when a group or list is left open.
- (BOOL)readBody:(UDGPReader *)reader {
    while (1) {
        UDConfigToken *name = UDGPReadToken(reader, NO);
        if (name.text.length == 0) {
            if (_name == nil) return YES;
            _textEnd = reader->at;
            return NO;
        }
        if ([name.text isEqualToString:@"}"]) {
            if (_name != nil) _close = name;
            return YES;
        }
        UDConfigToken *value = UDGPReadToken(reader, YES);
        if ([value.text isEqualToString:@"{"]) {
            UDGPGroup *group = [[UDGPGroup alloc] init];
            group.name = name;
            group.open = value;
            group.parent = self;
            [_mutableSubGroups addObject:group];
            if (![group readBody:reader]) {
                if (_name != nil) _textEnd = reader->at;
                return NO;
            }
        } else if ([value.text isEqualToString:@"["]) {
            UDGPValue *pair = [[UDGPValue alloc] initWithName:name];
            pair.open = value;
            [_mutablePairs addObject:pair];
            while (1) {
                UDConfigToken *line = UDGPReadToken(reader, YES);
                if (line.text.length == 0) {
                    if (_name != nil) _textEnd = reader->at;
                    return NO;
                }
                if ([line.text isEqualToString:@"]"]) {
                    pair.close = line;
                    break;
                }
                [pair.mutableValues addObject:line];
            }
        } else {
            UDGPValue *pair = [[UDGPValue alloc] initWithName:name];
            [pair.mutableValues addObject:value];
            [_mutablePairs addObject:pair];
        }
    }
}


@end

// ---------------------------------------------------------------------------
// MARK: - A place
// ---------------------------------------------------------------------------

@interface UDGPPlace ()
@property (nonatomic) UDGPPlaceKind kind;
@property (nonatomic, strong) NSArray<NSString *> *groups;
@property (nonatomic, copy, nullable) NSString *pairName;
@property (nonatomic) NSRange range;
@property (nonatomic, copy) NSString *text;
@end

@implementation UDGPPlace

+ (instancetype)placeAt:(NSUInteger)location inText:(NSString *)text {
    NSUInteger length = text.length;
    location = MIN(location, length);
    unichar *buffer = malloc((length + 1) * sizeof(unichar));
    [text getCharacters:buffer range:NSMakeRange(0, length)];
    buffer[length] = 0;

    UDGPPlace *place = [[self alloc] init];
    NSMutableArray<NSString *> *groups = [NSMutableArray array];
    UDGPPlaceKind state = UDGPPlaceName;      // what the next token is
    NSString *pairName = nil;
    NSUInteger i = 0;
    while (1) {
        // the blanks and comments before a token
        BOOL inComment = NO;
        while (i < length) {
            unichar c = buffer[i];
            if (c <= ' ') {
                i++;
            } else if (c == '/' && buffer[i + 1] == '/') {
                NSUInteger start = i;
                while (i < length && buffer[i] != '\n') i++;
                if (location > start && location <= i) { inComment = YES; break; }
            } else if (c == '/' && buffer[i + 1] == '*') {
                NSUInteger start = i;
                i += 2;
                while (i < length && !(buffer[i] == '*' && buffer[i + 1] == '/')) i++;
                BOOL closed = i < length;
                if (closed) i += 2;
                if (location > start && (location < i || (!closed && location <= i))) { inComment = YES; break; }
            } else {
                break;
            }
        }
        if (inComment) {
            place.kind = UDGPPlaceComment;
            place.range = NSMakeRange(location, 0);
            break;
        }
        if (i > location || i >= length) {
            // between tokens: the next one's place (a token starting at it is its own)
            place.kind = state;
            place.range = NSMakeRange(location, 0);
            break;
        }

        // the token from i: a quoted one, a word, or the rest of a line
        NSUInteger end, textStart = i, textEnd;
        if (buffer[i] == '"') {
            end = i + 1;
            while (end < length && buffer[end] != '"') end++;
            textStart = i + 1;
            textEnd = end;
            if (end < length) end++;
        } else if (state == UDGPPlaceName) {
            end = i;
            while (end < length && buffer[end] > ' ') end++;
            textEnd = end;
        } else {
            end = i;
            while (end < length && buffer[end] != '\n' && buffer[end] != '\r'
                   && !(buffer[end] == '/' && (buffer[end + 1] == '/' || buffer[end + 1] == '*'))) end++;
            while (end > i && buffer[end - 1] < ' ') end--;     // what is below a blank off its end
            textEnd = end;
        }
        NSString *token = [NSString stringWithCharacters:buffer + textStart length:textEnd - textStart];
        if (location <= end) {
            place.kind = state;
            place.range = NSMakeRange(textStart, textEnd - textStart);
            place.text = token;
            break;
        }

        switch (state) {
            case UDGPPlaceName:
                if ([token isEqualToString:@"}"]) {
                    if (groups.count > 0) [groups removeLastObject];
                } else {
                    pairName = token;
                    state = UDGPPlaceValue;
                }
                break;
            case UDGPPlaceValue:
                if ([token isEqualToString:@"{"]) {
                    [groups addObject:pairName];
                    state = UDGPPlaceName;
                } else if ([token isEqualToString:@"["]) {
                    state = UDGPPlaceListValue;
                } else {
                    state = UDGPPlaceName;
                }
                break;
            default:
                if ([token isEqualToString:@"]"]) state = UDGPPlaceName;
                break;
        }
        i = end;
    }
    free(buffer);
    place.groups = groups;
    place.pairName = place.kind == UDGPPlaceValue || place.kind == UDGPPlaceListValue ? pairName : nil;
    if (place.text == nil) place.text = @"";
    return place;
}

@end
