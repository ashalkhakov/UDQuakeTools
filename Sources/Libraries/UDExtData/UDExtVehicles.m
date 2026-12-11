/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtVehicles.m — a vehicle's block (.veh), or a vehicle weapon's (.vwp):
 * a key and its value a line, the value the next token wherever it is,
 * the rest of the line ignored.
 */

#import "UDExtFileReading.h"

@implementation UDExtBlockReader (UDExtVehicles)

/// Whether @a value starts with three numbers between blanks.
static BOOL UDHasThreeNumbers(NSString *value) {
    const char *text = [value cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "";
    float x, y, z;
    return sscanf(text, "%f %f %f", &x, &y, &z) == 3;
}

- (void)readVehicle {
    UDExtTokenizer *tokens = self.tokenizer;
    UDExtBlockBuilder *block = self.builder;
    UDConfigToken *open = [tokens tokenWithLineBreaks];
    if (!UDExtIsToken(open) || ![open.text isEqualToString:@"{"]) return;
    block.openToken = open;
    NSString *what = self.kind == UDExtKindVehicle ? @"vehicle" : @"vehicle weapon";
    for (;;) {
        // what follows the '{', or a value, on its line is not read
        [tokens skipLine];
        UDConfigToken *keyToken = [tokens tokenWithLineBreaks];
        if (!UDExtIsToken(keyToken)) {
            [block addError:[NSString stringWithFormat:@"%@ '%@': the file ends before its closing '}'", what,
                             block.nameToken.text] at:block.nameToken.range.location];
            return;
        }
        if ([keyToken.text isEqualToString:@"}"]) {
            block.closeToken = keyToken;
            block.valid = YES;
            return;
        }
        UDConfigToken *value = [tokens tokenWithLineBreaks];
        UDExtKey *key = [self keyNamed:keyToken.text];
        [block addEntryOfKeyToken:keyToken values:value ? @[ value ] : @[] key:key];
        if (!UDExtIsToken(value)) {
            [block addError:[NSString stringWithFormat:@"%@ has no value", keyToken.text] at:keyToken.range.location];
        } else if (key == nil) {
            [block addError:[NSString stringWithFormat:@"unknown %@ key '%@' (with the value '%@')", what, keyToken.text,
                             value.text] at:keyToken.range.location];
        } else if (key.valueKind == UDExtValueVector && !UDHasThreeNumbers(value.text)) {
            [block addWarning:[NSString stringWithFormat:@"%@: expected three numbers (\"x y z\"), found '%@'",
                               keyToken.text, value.text] at:value.range.location];
        }
    }
}

@end
