/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtBlockReader.m — a file's blocks found as the game finds them, and
 * each read as if it were the one the game wants: a name, then its braced
 * section passed over; weapons.dat's and items.dat's, a '{' each. What
 * reading a value takes, shared by the kinds' readers.
 */

#import "UDExtFileReading.h"

@implementation UDExtBlockReader {
    NSData *_text;
}

- (instancetype)initWithText:(NSData *)text kind:(UDExtKind)kind game:(UDExtGame)game {
    if (!(self = [super init])) return nil;
    _text = [text copy];
    _kind = kind;
    _game = game;
    return self;
}

- (BOOL)_isDat {
    return _kind == UDExtKindWeapons || _kind == UDExtKindItems;
}

#pragma mark - The blocks

- (NSArray<UDExtBlock *> *)blocks {
    NSMutableArray<UDExtBlock *> *blocks = [NSMutableArray array];
    UDExtTokenizer *walk = [[UDExtTokenizer alloc] initWithText:_text];
    if ([self _isDat]) {
        // each '{' a block; anything else between them passed over
        for (UDConfigToken *token = [walk tokenWithLineBreaks]; token != nil; token = [walk tokenWithLineBreaks]) {
            if (![token.text isEqualToString:@"{"]) continue;
            BOOL more = YES;
            [blocks addObject:[self _datBlockOpenedBy:token more:&more]];
            if (!more) break;
            walk.position = _tokenizer.position;
        }
        return blocks;
    }
    for (;;) {
        UDConfigToken *name = [walk tokenWithLineBreaks];
        if (!UDExtIsToken(name)) break;
        NSUInteger end = [self _passOverSectionAfter:name];
        [blocks addObject:[self _blockNamedBy:name walkEnd:end]];
        walk.position = end;
    }
    return blocks;
}

- (UDExtBlock *)blockAt:(NSUInteger)location {
    UDExtTokenizer *walk = [[UDExtTokenizer alloc] initWithText:_text];
    walk.position = location;
    UDConfigToken *first = [walk tokenWithLineBreaks];
    if (first == nil) first = [[UDConfigToken alloc] initWithText:@"" range:NSMakeRange(MIN(location, walk.length), 0)];
    if ([self _isDat]) return [self _datBlockOpenedBy:first more:NULL];
    return [self _blockNamedBy:first walkEnd:[self _passOverSectionAfter:first]];
}

/// Where the walk goes on after the block @a name names: past the braced
/// section after it, counting its braces until they are back to none (one
/// token where the next is no brace), or at the end of the text.
- (NSUInteger)_passOverSectionAfter:(UDConfigToken *)name {
    UDExtTokenizer *tokens = [[UDExtTokenizer alloc] initWithText:_text];
    tokens.position = NSMaxRange(name.range);
    // single player counts a name that is itself a '{'
    NSInteger depth = _game == UDExtGameSinglePlayer && [name.text isEqualToString:@"{"] ? 1 : 0;
    for (;;) {
        UDConfigToken *token = [tokens tokenWithLineBreaks];
        if (!UDExtIsToken(token)) break;
        if ([token.text isEqualToString:@"{"]) depth++;
        else if ([token.text isEqualToString:@"}"]) depth--;
        if (depth == 0) break;
    }
    return tokens.position;
}

/// The block @a name names, read from just after it; @a end where the
/// walk's passing over its section stopped.
- (UDExtBlock *)_blockNamedBy:(UDConfigToken *)name walkEnd:(NSUInteger)end {
    _tokenizer = [[UDExtTokenizer alloc] initWithText:_text];
    _tokenizer.position = NSMaxRange(name.range);
    _builder = [[UDExtBlockBuilder alloc] initWithNameToken:name];
    switch (_kind) {
        case UDExtKindVehicle:
        case UDExtKindVehicleWeapon: [self readVehicle]; break;
        case UDExtKindSaber: [self readSaber]; break;
        case UDExtKindNPC: [self readNPC]; break;
        default: break;
    }
    return [_builder blockEndingAt:end];
}

/// weapons.dat's or items.dat's block whose '{' is @a open; @a more NO
/// where the file's reading ends with it.
- (UDExtBlock *)_datBlockOpenedBy:(UDConfigToken *)open more:(BOOL *)more {
    _tokenizer = [[UDExtTokenizer alloc] initWithText:_text];
    _tokenizer.position = NSMaxRange(open.range);
    _builder = [[UDExtBlockBuilder alloc] initWithNameToken:open];
    _builder.blockName = @"";
    _builder.openToken = open;
    BOOL goesOn = [self readDatBlock];
    if (more) *more = goesOn;
    return [_builder blockEndingAt:_tokenizer.position];
}

#pragma mark - What the kinds' readers share

- (UDExtKey *)keyNamed:(NSString *)name {
    return [UDExtFile keyNamed:name ofKind:_kind game:_game];
}

/// The '{' after a saber's or an NPC's name: NO, with a message, for none.
- (BOOL)openNamedBlock {
    UDExtBlockBuilder *block = self.builder;
    UDConfigToken *open = [self.tokenizer tokenWithLineBreaks];
    if (!UDExtIsToken(open)) {
        [block addWarning:[NSString stringWithFormat:@"%@: expected '{' after the name, found the end of the file",
                           block.nameToken.text] at:block.nameToken.range.location];
        return NO;
    }
    if (![open.text isEqualToString:@"{"]) {
        [block addWarning:[NSString stringWithFormat:@"%@: expected '{' after the name, found '%@'", block.nameToken.text,
                           open.text] at:open.range.location];
        return NO;
    }
    block.openToken = open;
    return YES;
}

/// The next key of a saber's or an NPC's block (@a what): nil at its '}'
/// (the block valid) or where the text ends first (an error).
- (UDConfigToken *)nextKeyOf:(NSString *)what {
    UDExtBlockBuilder *block = self.builder;
    UDConfigToken *keyToken = [self.tokenizer tokenWithLineBreaks];
    if (!UDExtIsToken(keyToken)) {
        [block addError:[NSString stringWithFormat:@"%@ '%@': the file ends before its closing '}'", what,
                         block.nameToken.text] at:block.nameToken.range.location];
        return nil;
    }
    if ([keyToken.text isEqualToString:@"}"]) {
        block.closeToken = keyToken;
        block.valid = YES;
        return nil;
    }
    return keyToken;
}

static BOOL UDIsIntMode(UDExtReadMode mode) {
    return mode == UDExtReadInt || mode == UDExtReadIntOrSkip || mode == UDExtReadBlades || mode == UDExtReadScale
        || mode == UDExtReadAxisScale || mode == UDExtReadInts3;
}

- (UDConfigToken *)valueOf:(UDConfigToken *)keyToken mode:(UDExtReadMode)mode {
    if (mode == UDExtReadSkipLine) {
        [_tokenizer skipLine];
        return nil;
    }
    UDConfigToken *token = [_tokenizer tokenOnLine];
    if (UDExtIsToken(token)) return token;
    if (mode == UDExtReadWord) return nil;
    NSString *what = UDIsIntMode(mode) ? @"a whole number" : @"a number";
    [_builder addWarning:[NSString stringWithFormat:@"%@: expected %@ on its line", keyToken.text, what]
                      at:keyToken.range.location];
    // the line the read has gone on to is skipped too
    if (mode != UDExtReadInt && mode != UDExtReadFloat) [_tokenizer skipLine];
    return nil;
}

/// @a value written as the game took it: a whole number, or a number.
static NSString *UDExtNumberText(double value) {
    return [NSString stringWithFormat:@"%g", value];
}

- (BOOL)checkValue:(UDConfigToken *)value ofKey:(UDConfigToken *)keyToken mode:(UDExtReadMode)mode check:(UDExtCheck)check {
    if (check.rule == UDExtCheckNone) return YES;
    const char *text = [value.text cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "";
    double number = UDIsIntMode(mode) ? (double)atoi(text) : atof(text);
    NSString *rule = nil;
    switch (check.rule) {
        case UDExtCheckAtLeast:
            if (number < check.a) rule = [NSString stringWithFormat:@"%@ or more", UDExtNumberText(check.a)];
            break;
        case UDExtCheckAbove:
            if (number <= check.a) rule = [NSString stringWithFormat:@"more than %@", UDExtNumberText(check.a)];
            break;
        case UDExtCheckFromTo:
            if (number < check.a || number > check.b) {
                rule = [NSString stringWithFormat:@"from %@ to %@", UDExtNumberText(check.a), UDExtNumberText(check.b)];
            }
            break;
        case UDExtCheckNone: break;
    }
    if (rule == nil) return YES;
    NSString *shown = UDIsIntMode(mode) ? [NSString stringWithFormat:@"%d", atoi(text)] : UDExtNumberText(number);
    [_builder addWarning:[NSString stringWithFormat:@"%@ is %@, but must be %@", keyToken.text, shown, rule]
                      at:value.range.location];
    return NO;
}

@end
