/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusText.m — an ICARUS script's text as its tokens make it.
 */

#import "UDIcarusText.h"
#import "UDIcarusLanguage.h"

@interface UDIcarusArgument ()
@property (nonatomic, readwrite) NSRange range;
@property (nonatomic, readwrite, nullable) UDIcarusToken *token;
@end

@implementation UDIcarusArgument

- (BOOL)isString {
    return _token.type == UDIcarusTK_STRING;
}

- (NSString *)text {
    return _token.text;
}

@end

@interface UDIcarusCall ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite) NSRange nameRange;
@property (nonatomic, readwrite) NSRange parenthesisRange;
@property (nonatomic, readwrite, weak, nullable) UDIcarusCall *parent;
@property (nonatomic) NSMutableArray<UDIcarusArgument *> *mutableArguments;
/// Where a vector being read started, NSNotFound for none.
@property (nonatomic) NSUInteger vectorStart;
@end

@implementation UDIcarusCall

- (instancetype)init {
    if ((self = [super init])) {
        _mutableArguments = [NSMutableArray array];
        _vectorStart = NSNotFound;
    }
    return self;
}

- (NSArray<UDIcarusArgument *> *)arguments {
    return _mutableArguments;
}

- (NSString *)stringArgument:(NSUInteger)index {
    if (index >= _mutableArguments.count || !_mutableArguments[index].string) return nil;
    return _mutableArguments[index].text;
}

- (void)addArgumentWithRange:(NSRange)range token:(UDIcarusToken *)token {
    UDIcarusArgument *argument = [[UDIcarusArgument alloc] init];
    argument.range = range;
    argument.token = token;
    [_mutableArguments addObject:argument];
}

@end

@interface UDIcarusPlace ()
@property (nonatomic, readwrite) UDIcarusPlaceKind kind;
@property (nonatomic, readwrite) NSRange range;
@property (nonatomic, readwrite, copy) NSString *text;
@property (nonatomic, readwrite, nullable) UDIcarusCall *call;
@property (nonatomic, readwrite) NSUInteger argument;
@property (nonatomic, readwrite, getter=isString) BOOL string;
@end

@implementation UDIcarusPlace
@end

@implementation UDIcarusText {
    UDIcarusCompilation *_compilation;
    NSArray<UDConfigProblem *> *_problems;
}

+ (instancetype)textOfData:(NSData *)data {
    return [[self alloc] initWithData:data];
}

- (instancetype)initWithData:(NSData *)data {
    if (!(self = [super init])) return nil;
    _data = [data copy];
    _tokens = [UDIcarusScript tokensOfText:_data];
    _calls = [self readCalls];
    return self;
}

/// The calls the tokens make: a name and '(' open one, ')' closes it, and
/// what is between is its arguments (commas the tokenizer drops).
- (NSArray<UDIcarusCall *> *)readCalls {
    NSMutableArray<UDIcarusCall *> *calls = [NSMutableArray array];
    NSMutableArray<UDIcarusCall *> *open = [NSMutableArray array];
    UDIcarusToken *name = nil;
    NSUInteger count = _tokens.count;
    for (NSUInteger i = 0; i < count; i++) {
        UDIcarusToken *token = _tokens[i];
        UDIcarusCall *top = open.lastObject;
        switch (token.type) {
            case UDIcarusTK_EOL:
                continue;
            case UDIcarusTK_OPEN_PARENTHESIS: {
                UDIcarusCall *call = [[UDIcarusCall alloc] init];
                call.name = name.text ?: @"";
                call.nameRange = name ? name.range : NSMakeRange(token.range.location, 0);
                call.parenthesisRange = NSMakeRange(token.range.location, _data.length - token.range.location);
                call.parent = top;
                [calls addObject:call];
                [open addObject:call];
                name = nil;
                continue;
            }
            case UDIcarusTK_CLOSED_PARENTHESIS:
                name = nil;
                if (top == nil) continue;
                [open removeLastObject];
                top.parenthesisRange = NSMakeRange(top.parenthesisRange.location, NSMaxRange(token.range) - top.parenthesisRange.location);
                if (top.parent != nil && top.parent.vectorStart == NSNotFound) {
                    [top.parent addArgumentWithRange:NSMakeRange(top.nameRange.location,
                                                                 NSMaxRange(token.range) - top.nameRange.location)
                                               token:nil];
                }
                continue;
            case UDIcarusTK_VECTOR_START:
            case UDIcarusTK_VECTOR_END:
                name = nil;
                // if's operator (GetEvaluator takes < and > for less and greater)
                if (top != nil && top.vectorStart == NSNotFound && top.arguments.count == 1
                    && [top.name caseInsensitiveCompare:@"if"] == NSOrderedSame) {
                    [top addArgumentWithRange:token.range token:token];
                    continue;
                }
                if (token.type == UDIcarusTK_VECTOR_START) {
                    top.vectorStart = token.range.location;
                    continue;
                }
                if (top != nil && top.vectorStart != NSNotFound) {
                    [top addArgumentWithRange:NSMakeRange(top.vectorStart, NSMaxRange(token.range) - top.vectorStart) token:nil];
                    top.vectorStart = NSNotFound;
                }
                continue;
            case UDIcarusTK_BLOCK_START:
            case UDIcarusTK_BLOCK_END:
                name = nil;
                continue;
            default:
                break;
        }
        // a word the next token is '(' after names a call
        if (token.type == UDIcarusTK_IDENTIFIER) {
            NSUInteger next = i + 1;
            while (next < count && _tokens[next].type == UDIcarusTK_EOL) next++;
            if (next < count && _tokens[next].type == UDIcarusTK_OPEN_PARENTHESIS) {
                name = token;
                continue;
            }
        }
        name = nil;
        if (top != nil && top.vectorStart == NSNotFound) [top addArgumentWithRange:token.range token:token];
    }
    return calls;
}

- (UDIcarusCompilation *)compilation {
    if (_compilation == nil) _compilation = [UDIcarusScript compileText:_data];
    return _compilation;
}

#pragma mark - Places

/// Whether @a location is in a string its line does not close (being
/// written: the tokenizer would read on to the next line's quote).
static BOOL UDInOpenString(NSData *data, NSUInteger location) {
    const unsigned char *bytes = data.bytes;
    NSUInteger start = MIN(location, data.length);
    while (start > 0 && bytes[start - 1] != '\n') start--;
    BOOL inside = NO;
    for (NSUInteger i = start; i < location && i < data.length; i++) {
        if (inside && bytes[i] == '\\') {
            i++;
        } else if (bytes[i] == '"') {
            inside = !inside;
        } else if (!inside && bytes[i] == '/' && i + 1 < data.length && bytes[i + 1] == '/') {
            return NO;
        }
    }
    if (!inside) return NO;
    for (NSUInteger i = location; i < data.length && bytes[i] != '\n'; i++) {
        if (bytes[i] == '\\') i++;
        else if (bytes[i] == '"') return NO;
    }
    return YES;
}

- (UDIcarusPlace *)placeAt:(NSUInteger)location {
    if (UDInOpenString(_data, location)) {
        // its quote closed where it is being written: the tokens before it
        // are the same
        NSMutableData *closed = [_data mutableCopy];
        [closed replaceBytesInRange:NSMakeRange(location, 0) withBytes:"\"" length:1];
        return [[UDIcarusText textOfData:closed] placeAt:location];
    }
    UDIcarusPlace *place = [[UDIcarusPlace alloc] init];
    place.range = NSMakeRange(location, 0);
    place.text = @"";

    UDIcarusToken *at = nil;
    for (UDIcarusToken *token in _tokens) {
        if (token.type == UDIcarusTK_EOL) continue;
        NSRange range = token.range;
        BOOL inside = token.type == UDIcarusTK_STRING
            ? range.location < location && location < NSMaxRange(range)
            : range.location <= location && location <= NSMaxRange(range) && token.type == UDIcarusTK_IDENTIFIER;
        if (!inside && token.type != UDIcarusTK_STRING && token.type != UDIcarusTK_IDENTIFIER) {
            inside = range.location <= location && location < NSMaxRange(range);
        }
        if (inside) at = token;
    }
    UDIcarusCall *call = nil;
    for (UDIcarusCall *candidate in _calls) {
        NSRange range = candidate.parenthesisRange;
        if (NSEqualRanges(candidate.nameRange, at.range) && at != nil) {
            place.kind = UDIcarusPlaceCommand;
            place.call = candidate;
            place.range = at.range;
            place.text = at.text;
            return place;
        }
        BOOL closed = NSMaxRange(range) <= _data.length && range.length > 0
            && ((const unsigned char *)_data.bytes)[NSMaxRange(range) - 1] == ')';
        if (range.location < location && (closed ? location < NSMaxRange(range) : location <= NSMaxRange(range))) {
            call = candidate;
        }
    }
    if (call == nil) {
        if (at != nil && at.type != UDIcarusTK_IDENTIFIER) return place;
        place.kind = UDIcarusPlaceCommand;
        if (at != nil) {
            place.range = at.range;
            place.text = at.text;
        }
        return place;
    }
    place.kind = UDIcarusPlaceArgument;
    place.call = call;
    NSUInteger index = 0;
    for (UDIcarusArgument *argument in call.arguments) {
        if (at != nil && argument.token == at) break;
        if (NSMaxRange(argument.range) > location) break;
        index++;
    }
    place.argument = index;
    if (at != nil && (at.type == UDIcarusTK_STRING || at.type == UDIcarusTK_IDENTIFIER
                      || at.type == UDIcarusTK_INT || at.type == UDIcarusTK_FLOAT)) {
        place.string = at.type == UDIcarusTK_STRING;
        place.range = place.string ? NSMakeRange(at.range.location + 1, at.range.length >= 2 ? at.range.length - 2 : 0)
                                   : at.range;
        place.text = at.text;
    }
    return place;
}

- (NSArray<UDIcarusArgument *> *)stringArguments:(NSUInteger)index ofCalls:(NSString *)name {
    NSMutableArray<UDIcarusArgument *> *arguments = [NSMutableArray array];
    for (UDIcarusCall *call in _calls) {
        if ([call.name caseInsensitiveCompare:name] != NSOrderedSame || index >= call.arguments.count) continue;
        if (call.arguments[index].string) [arguments addObject:call.arguments[index]];
    }
    return arguments;
}

- (UDIcarusSetKey *)setKeyOfCall:(UDIcarusCall *)call {
    UDIcarusLanguage *language = [UDIcarusLanguage language];
    NSUInteger index = [language keyArgumentOfCommand:call.name];
    if (index == NSNotFound) return nil;
    NSString *name = [call stringArgument:index];
    return name ? [language setKeyNamed:name] : nil;
}

#pragma mark - What a place's argument is

- (BOOL)isKeyAt:(UDIcarusPlace *)place {
    return place.kind == UDIcarusPlaceArgument && place.call != nil
        && [[UDIcarusLanguage language] keyArgumentOfCommand:place.call.name] == place.argument;
}

- (UDIcarusSetKey *)keyAt:(UDIcarusPlace *)place {
    return [self isKeyAt:place] ? [self setKeyOfCall:place.call] : nil;
}

- (UDIcarusSetKey *)keyOfValueAt:(UDIcarusPlace *)place {
    if (place.kind != UDIcarusPlaceArgument || place.call == nil || place.argument != 1
        || [place.call.name caseInsensitiveCompare:@"set"] != NSOrderedSame) return nil;
    return [self setKeyOfCall:place.call];
}

- (BOOL)namesScriptAt:(UDIcarusPlace *)place {
    if (place.kind != UDIcarusPlaceArgument || place.call == nil) return NO;
    if ([[UDIcarusLanguage language] argument:place.argument ofCommandNamesScript:place.call.name]) return YES;
    return [self keyOfValueAt:place].namesScript;
}

- (NSString *)makerOfNameAt:(UDIcarusPlace *)place {
    if (place.kind != UDIcarusPlaceArgument || place.call == nil) return nil;
    NSUInteger argument = 0;
    return [[UDIcarusLanguage language] makerOfArgument:place.argument ofCommand:place.call.name makerArgument:&argument];
}

- (NSArray<UDIcarusArgument *> *)madeNamesAt:(UDIcarusPlace *)place {
    if (place.kind != UDIcarusPlaceArgument || place.call == nil) return @[];
    NSUInteger argument = 0;
    NSString *maker = [[UDIcarusLanguage language] makerOfArgument:place.argument ofCommand:place.call.name
                                                     makerArgument:&argument];
    return maker ? [self stringArguments:argument ofCalls:maker] : @[];
}

#pragma mark - Problems

- (NSArray<UDConfigProblem *> *)problems {
    if (_problems != nil) return _problems;
    NSMutableArray<UDConfigProblem *> *problems = [self.compilation.problems mutableCopy];
    UDIcarusLanguage *language = [UDIcarusLanguage language];
    for (UDIcarusCall *call in _calls) {
        if ([call.name caseInsensitiveCompare:@"set"] != NSOrderedSame) continue;
        NSString *name = [call stringArgument:0];
        if (name == nil) continue;
        NSUInteger at = call.arguments[0].range.location + 1;
        UDIcarusSetKey *key = [language setKeyNamed:name];
        // another name is a variable's, which any script may declare (the
        // game's variables are all scripts')
        if ((key == nil || key.games == 0) && name.length > 4
            && [[name substringToIndex:4] caseInsensitiveCompare:@"SET_"] == NSOrderedSame) {
            NSString *message = [NSString stringWithFormat:
                @"\"%@\" is no key either game handles: it sets the variable of that name", name];
            [problems addObject:[[UDConfigProblem alloc] initWithMessage:message location:at error:NO]];
            continue;
        }
        NSString *value = [call stringArgument:1];
        // the levels are read as numbers (atoi)
        if (key.valueNames == nil || value == nil || [key.table isEqualToString:@"FORCE_LEVELS"]
            || [key.table isEqualToString:@"SABER_STYLES"]) {
            continue;
        }
        BOOL found = NO;
        for (NSString *known in key.valueNames) {
            if ([known caseInsensitiveCompare:value] == NSOrderedSame) found = YES;
        }
        if (found) continue;
        NSString *message;
        if ([key.table isEqualToString:@"BOOL_TYPES"]) {
            message = [NSString stringWithFormat:@"\"%@\" is not true: %@ takes it as false", value, key.name];
        } else if ([key.table isEqualToString:@"LEAN_TYPES"]) {
            message = [NSString stringWithFormat:@"\"%@\" is neither right nor left: %@ stops leaning", value, key.name];
        } else {
            message = [NSString stringWithFormat:@"\"%@\" is none of %@'s names: the game does not find it", value, key.table];
        }
        [problems addObject:[[UDConfigProblem alloc] initWithMessage:message
                                                            location:call.arguments[1].range.location + 1 error:NO]];
    }
    [UDConfigProblem sortStably:problems];
    _problems = problems;
    return _problems;
}

@end
