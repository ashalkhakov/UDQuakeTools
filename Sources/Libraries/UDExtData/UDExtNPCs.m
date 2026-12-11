/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtNPCs.m — an NPC's block (.npc), read as it is when the NPC is
 * spawned: a key of the game's list read in its mode and checked; single
 * player's blade keys by their prefixes; the force powers' levels.
 */

#import "UDExtFileReading.h"

@implementation UDExtBlockReader (UDExtNPCs)

static int UDIntOf(UDConfigToken *token) {
    return atoi([token.text cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "");
}

/// Single player's blade key @a name: its prefix's row; NULL for none.
/// @a blade NO where what follows the prefix is no blade (2 to 8, or none).
static const UDExtFamilyRow *UDFamilyOf(NSString *name, BOOL *blade) {
    size_t count = 0;
    const UDExtFamilyRow *rows = UDExtSaberFamilies(&count);
    for (size_t i = 0; i < count; i++) {
        NSString *prefix = @(rows[i].prefix);
        if (name.length < prefix.length) continue;
        if ([[name substringToIndex:prefix.length] caseInsensitiveCompare:prefix] != NSOrderedSame) continue;
        NSString *rest = [name substringFromIndex:prefix.length];
        unichar digit = rest.length == 1 ? [rest characterAtIndex:0] : 0;
        *blade = rest.length == 0 || (digit >= '2' && digit <= '8');
        return &rows[i];
    }
    return NULL;
}

/// A customRGBA's value: a random tint's name, or four whole numbers.
- (NSArray<UDConfigToken *> *)_tintOf:(UDConfigToken *)keyToken {
    UDConfigToken *first = [self valueOf:keyToken mode:UDExtReadWord];
    if (first == nil) return @[];
    for (NSString *name in UDExtRandomTintNames()) {
        if ([name caseInsensitiveCompare:first.text] == NSOrderedSame) return @[ first ];
    }
    NSMutableArray<UDConfigToken *> *values = [NSMutableArray arrayWithObject:first];
    for (int i = 0; i < 3; i++) {
        UDConfigToken *value = [self valueOf:keyToken mode:UDExtReadInt];
        if (value == nil) break;
        [values addObject:value];
    }
    return values;
}

/// @a key's value read in its mode and checked.
- (NSArray<UDConfigToken *> *)_valueOf:(UDConfigToken *)keyToken key:(UDExtKey *)key mode:(UDExtReadMode)mode {
    if (mode == UDExtReadRgba) return [self _tintOf:keyToken];
    BOOL scale = mode == UDExtReadScale || mode == UDExtReadAxisScale;
    UDConfigToken *value = [self valueOf:keyToken mode:scale ? UDExtReadIntOrSkip : mode];
    if (value == nil) return @[];
    [self checkValue:value ofKey:keyToken mode:mode check:[key checkIn:self.game]];
    if (scale && self.game == UDExtGameMultiplayer) {
        int percent = UDIntOf(value);
        if (mode == UDExtReadScale && percent != 100 && percent >= 1024) {
            [self.builder addWarning:@"multiplayer cannot scale an NPC to 1024% or more" at:value.range.location];
        } else if (mode == UDExtReadAxisScale && percent != 100) {
            [self.builder addWarning:[NSString stringWithFormat:@"multiplayer ignores %@: use scale", keyToken.text]
                                  at:value.range.location];
        }
    }
    return @[ value ];
}

- (void)readNPC {
    if (![self openNamedBlock]) return;
    UDExtBlockBuilder *block = self.builder;
    BOOL singlePlayer = self.game == UDExtGameSinglePlayer;
    for (UDConfigToken *keyToken = [self nextKeyOf:@"NPC"]; keyToken != nil; keyToken = [self nextKeyOf:@"NPC"]) {
        UDExtKey *key = [self keyNamed:keyToken.text];
        UDExtReadMode mode = [key readModeIn:self.game];
        if (key != nil && mode != UDExtReadFamily) {
            [block addEntryOfKeyToken:keyToken values:[self _valueOf:keyToken key:key mode:mode] key:key];
            continue;
        }
        BOOL blade = NO;
        const UDExtFamilyRow *family = singlePlayer ? UDFamilyOf(keyToken.text, &blade) : NULL;
        if (family != NULL && !blade) {
            // nothing read for it: its value is read next, as a key
            [block addWarning:[NSString stringWithFormat:@"%@: a blade number after %s must be 2 to 8, or none",
                               keyToken.text, family->prefix] at:keyToken.range.location];
            [block addEntryOfKeyToken:keyToken values:@[] key:nil];
            continue;
        }
        if (family != NULL) {
            UDConfigToken *value = [self valueOf:keyToken mode:family->read];
            [block addEntryOfKeyToken:keyToken values:value ? @[ value ] : @[] key:key];
            continue;
        }
        [block addWarning:[NSString stringWithFormat:@"unknown NPC key '%@'", keyToken.text] at:keyToken.range.location];
        [block addEntryOfKeyToken:keyToken values:@[] key:nil];
        [self.tokenizer skipLine];
    }
}

@end
