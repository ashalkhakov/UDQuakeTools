/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtSabers.m — a saber's block (.sab): each key's value read on its line
 * as the key's read mode in the game says, nothing after it skipped.
 */

#import "UDExtFileReading.h"

@implementation UDExtBlockReader (UDExtSabers)

- (void)readSaber {
    if (![self openNamedBlock]) return;
    UDExtBlockBuilder *block = self.builder;
    for (UDConfigToken *keyToken = [self nextKeyOf:@"saber"]; keyToken != nil; keyToken = [self nextKeyOf:@"saber"]) {
        UDExtKey *key = [self keyNamed:keyToken.text];
        if (key == nil) {
            [block addWarning:[NSString stringWithFormat:@"unknown saber key '%@'", keyToken.text] at:keyToken.range.location];
            [block addEntryOfKeyToken:keyToken values:@[] key:nil];
            [self.tokenizer skipLine];
            continue;
        }
        UDExtReadMode mode = [key readModeIn:self.game];
        UDConfigToken *value = [self valueOf:keyToken mode:mode];
        [block addEntryOfKeyToken:keyToken values:value ? @[ value ] : @[] key:key];
        if (mode == UDExtReadBlades && value != nil) {
            int blades = atoi([value.text cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "");
            if (blades < 1 || blades > UDExtMaxBlades) {
                // the game stops loading: the block is not taken
                [block addError:[NSString stringWithFormat:@"numBlades must be 1 to %d, not %d: the game stops here",
                                 UDExtMaxBlades, blades] at:value.range.location];
                return;
            }
        }
    }
}

@end
