/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDGenericParser2.m — GetToken, CGPValue::Parse and CGPGroup::Parse, as
 * GenericParser2.cpp has them, with each token's place noted.
 */

#import "UDGenericParser2.h"

#define MAX_TOKEN_SIZE 1024

// ---------------------------------------------------------------------------
// MARK: - GetToken
// ---------------------------------------------------------------------------

/// Where the reading is: the text (0-terminated) and how far it has come;
/// NULL once it has met the 0 (GetToken's *text = 0).
typedef struct {
    const char *base;
    const char *pointer;
} UDGPReader;

/// GetToken: the token's text (empty at the end), and its bytes in the text.
static NSString *UDGPGetToken(UDGPReader *r, BOOL allowLineBreaks, BOOL readUntilEOL, NSRange *range) {
    char token[MAX_TOKEN_SIZE + 1];
    const char *pointer = r->pointer;
    int length = 0;
    int c = 0;
    BOOL foundLineBreak;

    *range = NSMakeRange(pointer ? (NSUInteger)(pointer - r->base) : 0, 0);
    if (!pointer) {
        return @"";
    }

    while (1) {
        foundLineBreak = NO;
        while (1) {
            c = (unsigned char)*pointer;
            if (c > ' ') {
                break;
            }
            if (!c) {
                r->pointer = NULL;
                *range = NSMakeRange((NSUInteger)(pointer - r->base), 0);
                return @"";
            }
            if (c == '\n') {
                foundLineBreak = YES;
            }
            pointer++;
        }
        if (foundLineBreak && !allowLineBreaks) {
            r->pointer = pointer;
            *range = NSMakeRange((NSUInteger)(pointer - r->base), 0);
            return @"";
        }

        c = (unsigned char)*pointer;

        // skip single line comment
        if (c == '/' && pointer[1] == '/') {
            pointer += 2;
            while (*pointer && *pointer != '\n') {
                pointer++;
            }
        }
        // skip multi line comments
        else if (c == '/' && pointer[1] == '*') {
            pointer += 2;
            while (*pointer && (*pointer != '*' || pointer[1] != '/')) {
                pointer++;
            }
            if (*pointer) {
                pointer += 2;
            }
        } else {    // found the start of a token
            break;
        }
    }

    const char *start = pointer;
    const char *end;
    if (c == '\"') {    // handle a string
        pointer++;
        while (1) {
            c = (unsigned char)*pointer++;
            if (c == '\"') {
                break;
            } else if (!c) {
                pointer--;      // the 0 is not past (its token ends before it)
                break;
            } else if (length < MAX_TOKEN_SIZE) {
                token[length++] = (char)c;
            }
        }
        end = pointer;
        if (!*pointer && c == 0) {
            // GetToken reads past the 0 here; the next token is the end anyway
        }
    } else if (readUntilEOL) {
        // absorb all characters until EOL
        const char *last = pointer;
        while (c != '\n' && c != '\r') {
            if (c == '/' && (pointer[1] == '/' || pointer[1] == '*')) {
                break;
            }
            if (!c) {
                break;      // the buffer's 0 (the engine would read past it)
            }
            if (length < MAX_TOKEN_SIZE) {
                token[length++] = (char)c;
            }
            pointer++;
            c = (unsigned char)*pointer;
        }
        // remove trailing white space
        last = pointer;
        while (length && (unsigned char)token[length - 1] < ' ') {
            length--;
            last--;
        }
        end = last;
    } else {
        while (c > ' ') {
            if (length < MAX_TOKEN_SIZE) {
                token[length++] = (char)c;
            }
            pointer++;
            c = (unsigned char)*pointer;
        }
        end = pointer;
    }

    if (length > 0 && token[0] == '\"') {  // remove start quote
        length--;
        memmove(token, token + 1, (size_t)length);
        if (length && token[length - 1] == '\"') {    // remove end quote
            length--;
        }
    }

    if (length >= MAX_TOKEN_SIZE) {
        length = 0;
    }
    r->pointer = pointer;
    *range = NSMakeRange((NSUInteger)(start - r->base), (NSUInteger)(end - start));
    return [[NSString alloc] initWithBytes:token length:(NSUInteger)length encoding:NSISOLatin1StringEncoding] ?: @"";
}

// ---------------------------------------------------------------------------
// MARK: - Values
// ---------------------------------------------------------------------------

@interface UDGPValue ()
@property (nonatomic, strong) UDConfigToken *name;
@property (nonatomic, strong) NSMutableArray<UDConfigToken *> *mutableValues;
@property (nonatomic, strong, nullable) UDConfigToken *open;
@property (nonatomic, strong, nullable) UDConfigToken *close;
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

/// CGPValue::Parse: the list's lines, to its "]".
- (BOOL)parse:(UDGPReader *)r {
    while (1) {
        NSRange range;
        NSString *token = UDGPGetToken(r, YES, YES, &range);
        if (token.length == 0) {    // end of data - error!
            return NO;
        } else if ([token caseInsensitiveCompare:@"]"] == NSOrderedSame) {    // ending brace for this list
            _close = [[UDConfigToken alloc] initWithText:token range:range];
            break;
        }
        [_mutableValues addObject:[[UDConfigToken alloc] initWithText:token range:range]];
    }
    return YES;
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
    NSData *bytes = UDConfigTextBytes(text);
    UDGPReader reader = { .base = bytes.bytes, .pointer = bytes.bytes };
    UDGPGroup *top = [[self alloc] init];
    top.textEnd = text.length;
    BOOL done = [top parse:&reader];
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

/// CGPGroup::Parse: pairs and groups, to its "}" (the top level's, to the end).
- (BOOL)parse:(UDGPReader *)r {
    while (1) {
        NSRange range;
        NSString *token = UDGPGetToken(r, YES, NO, &range);

        if (token.length == 0) {    // end of data - error!
            return _parent == nil;
        } else if ([token caseInsensitiveCompare:@"}"] == NSOrderedSame) {    // ending brace for this group
            _close = [[UDConfigToken alloc] initWithText:token range:range];
            break;
        }

        UDConfigToken *lastToken = [[UDConfigToken alloc] initWithText:token range:range];

        // read ahead to see what we are doing
        token = UDGPGetToken(r, YES, YES, &range);
        if ([token caseInsensitiveCompare:@"{"] == NSOrderedSame) {    // new sub group
            UDGPGroup *newSubGroup = [[UDGPGroup alloc] init];
            newSubGroup.name = lastToken;
            newSubGroup.open = [[UDConfigToken alloc] initWithText:token range:range];
            newSubGroup.parent = self;
            newSubGroup.textEnd = _textEnd;
            [_mutableSubGroups addObject:newSubGroup];
            if (![newSubGroup parse:r]) {
                return NO;
            }
        } else if ([token caseInsensitiveCompare:@"["] == NSOrderedSame) {    // new pair list
            UDGPValue *newPair = [[UDGPValue alloc] init];
            newPair.name = lastToken;
            newPair.mutableValues = [NSMutableArray array];
            newPair.open = [[UDConfigToken alloc] initWithText:token range:range];
            [_mutablePairs addObject:newPair];
            if (![newPair parse:r]) {
                return NO;
            }
        } else {    // new pair
            UDGPValue *newPair = [[UDGPValue alloc] init];
            newPair.name = lastToken;
            newPair.mutableValues = [NSMutableArray array];
            // CGPValue(name, value): the token is never NULL, so even an
            // empty one (the text's end) is its value
            [newPair.mutableValues addObject:[[UDConfigToken alloc] initWithText:token range:range]];
            [_mutablePairs addObject:newPair];
        }
    }
    return YES;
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
        // the white space and comments before a token (GetToken's)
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

        // the token from i (GetToken's): a string, a word, or the rest of a line
        NSUInteger start = i, end, textStart = i, textEnd;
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
