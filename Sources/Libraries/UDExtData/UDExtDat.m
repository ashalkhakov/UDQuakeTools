/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtDat.m — a block of single player's weapons.dat or items.dat: its
 * keys read until its '}', each value checked against the key's longest
 * value, table or range; the block named by the key that says what it is.
 */

#import "UDExtFileReading.h"

@implementation UDExtBlockReader (UDExtDat)

/// Whether @a value is one of @a names (case ignored).
static BOOL UDIsOneOf(NSString *value, NSArray<NSString *> *names) {
    for (NSString *name in names) {
        if ([name caseInsensitiveCompare:value] == NSOrderedSame) return YES;
    }
    return NO;
}

/// A word's value of @a key: no longer than its longest, one of its names.
- (void)_checkWord:(UDConfigToken *)value ofKey:(UDConfigToken *)keyToken key:(UDExtKey *)key {
    UDExtBlockBuilder *block = self.builder;
    int longest = key.row ? key.row->maxLength : -1;
    NSData *bytes = [value.text dataUsingEncoding:NSISOLatin1StringEncoding];
    if (longest >= 0 && bytes.length > (NSUInteger)longest) {
        [block addWarning:[NSString stringWithFormat:@"%@: '%@' is longer than %d characters", keyToken.text, value.text,
                           longest] at:value.range.location];
    }
    if (key.names != nil && !UDIsOneOf(value.text, key.names)) {
        [block addWarning:[NSString stringWithFormat:@"%@: '%@' is not one of its names", keyToken.text, value.text]
                       at:value.range.location];
    }
}

/// @a key's values, read in its mode.
- (NSArray<UDConfigToken *> *)_valuesOf:(UDConfigToken *)keyToken key:(UDExtKey *)key {
    UDExtReadMode mode = [key readModeIn:UDExtGameSinglePlayer];
    UDExtCheck range = key.row ? key.row->range : (UDExtCheck){ UDExtCheckNone, 0, 0 };
    NSMutableArray<UDConfigToken *> *values = [NSMutableArray array];
    switch (mode) {
        case UDExtReadInts3:
            // the first number missing ends the key
            for (int i = 0; i < 3; i++) {
                UDConfigToken *value = [self valueOf:keyToken mode:UDExtReadIntOrSkip];
                if (value == nil) break;
                [values addObject:value];
            }
            break;
        case UDExtReadFloats3OrSkip:
            // each number missing or out of range is said, and the next read
            for (int i = 0; i < 3; i++) {
                UDConfigToken *value = [self valueOf:keyToken mode:UDExtReadFloatOrSkip];
                if (value == nil) continue;
                [values addObject:value];
                [self checkValue:value ofKey:keyToken mode:UDExtReadFloat check:range];
            }
            break;
        default: {
            UDConfigToken *value = [self valueOf:keyToken mode:mode];
            if (value == nil) break;
            [values addObject:value];
            if (mode == UDExtReadWord) {
                [self _checkWord:value ofKey:keyToken key:key];
                UDExtBlockBuilder *block = self.builder;
                if (key.row && key.row->namesBlock && block.blockName.length == 0) block.blockName = value.text;
            } else {
                [self checkValue:value ofKey:keyToken mode:mode check:range];
            }
            break;
        }
    }
    return values;
}

- (BOOL)readDatBlock {
    UDExtTokenizer *tokens = self.tokenizer;
    UDExtBlockBuilder *block = self.builder;
    BOOL items = self.kind == UDExtKindItems;
    NSString *file = items ? @"items.dat" : @"weapons.dat";
    for (;;) {
        UDConfigToken *keyToken = [tokens tokenWithLineBreaks];
        if (keyToken == nil) {
            // the game would read on for ever
            [block addError:[NSString stringWithFormat:@"%@: the file ends before the block's closing '}'", file]
                         at:block.openToken.range.location];
            return NO;
        }
        if ([keyToken.text isEqualToString:@"}"]) {
            block.closeToken = keyToken;
            block.valid = YES;
            return YES;
        }
        UDExtKey *key = UDExtIsToken(keyToken) ? [self keyNamed:keyToken.text] : nil;
        if (key == nil) {
            [block addWarning:[NSString stringWithFormat:@"unknown %@ key '%@'", file, keyToken.text]
                           at:keyToken.range.location];
            [block addEntryOfKeyToken:keyToken values:@[] key:nil];
            // weapons.dat reads its value as a key
            if (items) [tokens skipLine];
            continue;
        }
        [block addEntryOfKeyToken:keyToken values:[self _valuesOf:keyToken key:key] key:key];
    }
}

@end
