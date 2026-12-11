/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusSource.m — not IBIze's: an .IBI's blocks written as the source
 * IBIze compiles to them. Each block is the statement Interpreter.cpp
 * writes it for, its members the values it reads (a number, a string, an
 * identifier, a vector, get, random, tag), so the source compiles to the
 * same bytes: a number is written as the tokenizer reads it to the same
 * float, a string's line breaks as the # IBIze turns into them.
 */

#import "UDIcarusScript.h"
#import "UDIcarusTokenizer.h"

/// The type keywords IBIze reads (m_typeKeywords), by number.
static NSString *UDTypeName(int type) {
    switch (type) {
        case UDIcarusTYPE_ANGLES: return @"ANGLES";
        case UDIcarusTYPE_ORIGIN: return @"ORIGIN";
        case UDIcarusTYPE_INSERT: return @"INSERT";
        case UDIcarusTYPE_FLUSH: return @"FLUSH";
        case UDIcarusTK_FLOAT: return @"FLOAT";
        case UDIcarusTK_INT: return @"INT";
        case UDIcarusTK_VECTOR: return @"VECTOR";
        case UDIcarusTK_STRING: return @"STRING";
        case UDIcarusTYPE_PAN: return @"PAN";
        case UDIcarusTYPE_ZOOM: return @"ZOOM";
        case UDIcarusTYPE_MOVE: return @"MOVE";
        case UDIcarusTYPE_FADE: return @"FADE";
        case UDIcarusTYPE_PATH: return @"PATH";
        case UDIcarusTYPE_ENABLE: return @"ENABLE";
        case UDIcarusTYPE_DISABLE: return @"DISABLE";
        case UDIcarusTYPE_SHAKE: return @"SHAKE";
        case UDIcarusTYPE_ROLL: return @"ROLL";
        case UDIcarusTYPE_TRACK: return @"TRACK";
        case UDIcarusTYPE_FOLLOW: return @"FOLLOW";
        case UDIcarusTYPE_DISTANCE: return @"DISTANCE";
        default: return nil;
    }
}

/// A statement's name, by its block's ID (m_IDKeywords, as BehavEd writes them).
static NSString *UDStatementName(int blockID) {
    switch (blockID) {
        case UDIcarusID_AFFECT: return @"affect";
        case UDIcarusID_SOUND: return @"sound";
        case UDIcarusID_MOVE: return @"move";
        case UDIcarusID_ROTATE: return @"rotate";
        case UDIcarusID_WAIT: return @"wait";
        case UDIcarusID_SET: return @"set";
        case UDIcarusID_LOOP: return @"loop";
        case UDIcarusID_PRINT: return @"print";
        case UDIcarusID_USE: return @"use";
        case UDIcarusID_FLUSH: return @"flush";
        case UDIcarusID_RUN: return @"run";
        case UDIcarusID_KILL: return @"kill";
        case UDIcarusID_REMOVE: return @"remove";
        case UDIcarusID_CAMERA: return @"camera";
        case UDIcarusID_IF: return @"if";
        case UDIcarusID_ELSE: return @"else";
        case UDIcarusID_TASK: return @"task";
        case UDIcarusID_DO: return @"do";
        case UDIcarusID_DECLARE: return @"declare";
        case UDIcarusID_FREE: return @"free";
        case UDIcarusID_SIGNAL: return @"signal";
        case UDIcarusID_WAITSIGNAL: return @"waitsignal";
        case UDIcarusID_PLAY: return @"play";
        default: return nil;
    }
}

static BOOL UDSameFloat(float a, float b) {
    return memcmp(&a, &b, sizeof a) == 0;
}

/// The decimal @a text (digits, a point, digits) with @a delta added to its
/// last digit, carried, in @a out; NO where it would go below 0.
static BOOL UDStepLastDigit(const char *text, int delta, char *out, size_t size) {
    size_t length = strlen(text);
    if (length + 2 > size) return NO;
    memcpy(out + 1, text, length + 1);
    out[0] = '0';
    for (long i = (long)length; delta != 0 && i >= 0; i--) {
        char *c = &out[i];
        if (*c == '.') continue;
        int digit = *c - '0' + delta;
        delta = digit >= 0 ? digit / 10 : -((9 - digit) / 10);
        *c = (char)('0' + (digit - delta * 10));
    }
    if (delta != 0) return NO;
    // the leading 0 kept only before the point
    if (out[0] == '0' && out[1] != '.') memmove(out, out + 1, length + 1);
    return YES;
}

/// @a value as the tokenizer reads it to the same float: a whole number as
/// an integer, else the fewest decimals HandleFloat sums to it.
static NSString *UDIcarusNumberText(float value) {
    if (value == 0.0f) return signbit(value) ? @"-0.0" : @"0";
    if (value == floorf(value) && fabsf(value) < 2147483647.0f && UDSameFloat((float)(int)value, value)) {
        return [NSString stringWithFormat:@"%d", (int)value];
    }
    float magnitude = fabsf(value);
    NSString *sign = value < 0 ? @"-" : @"";
    for (int precision = 1; precision <= 20; precision++) {
        char rounded[128];
        snprintf(rounded, sizeof rounded, "%.*f", precision, (double)magnitude);
        // HandleFloat's sum, a digit at a time, can miss the rounded
        // decimal's float by some steps (a few tens): its neighbours in the
        // last digit too, the nearest first
        for (int step = 0; step <= 100; step++) {
            char text[130];
            int delta = (step + 1) / 2 * (step % 2 ? 1 : -1);
            if (!UDStepLastDigit(rounded, delta, text, sizeof text)) continue;
            if (!UDSameFloat(UDIcarusFloatOfDigits(text), magnitude)) continue;
            // its trailing zeros off, a digit after the point kept
            size_t length = strlen(text);
            while (length > 2 && text[length - 1] == '0' && text[length - 2] != '.') text[--length] = 0;
            return [sign stringByAppendingString:@(text)];
        }
    }
    return [NSString stringWithFormat:@"%@%.9g", sign, (double)magnitude];
}

/// A string as it is written: quoted, its line breaks the # IBIze makes
/// them of, a backslash as its escape.
static NSString *UDStringText(NSString *value) {
    NSMutableString *text = [NSMutableString stringWithString:@"\""];
    for (NSUInteger i = 0; i < value.length; i++) {
        unichar c = [value characterAtIndex:i];
        if (c == '\n') [text appendString:@"#"];
        else if (c == '\\') [text appendString:@"\\\\"];
        else [text appendFormat:@"%C", c];
    }
    [text appendString:@"\""];
    return text;
}

/// The value at @a index of @a members, and the index after it; nil where
/// it is none IBIze writes.
static NSString *UDValueText(NSArray<UDIcarusMember *> *members, NSUInteger *index) {
    if (*index >= members.count) return nil;
    UDIcarusMember *member = members[(*index)++];
    switch (member.memberID) {
        case UDIcarusTK_FLOAT:
            return UDIcarusNumberText(member.floatValue);
        case UDIcarusTK_STRING:
            return UDStringText(member.stringValue);
        case UDIcarusTK_IDENTIFIER:
            return member.stringValue;
        case UDIcarusTK_VECTOR: {
            NSMutableArray<NSString *> *parts = [NSMutableArray array];
            for (int i = 0; i < 3; i++) {
                NSString *part = UDValueText(members, index);
                if (part == nil) return nil;
                [parts addObject:part];
            }
            return [NSString stringWithFormat:@"< %@ >", [parts componentsJoinedByString:@" "]];
        }
        case UDIcarusID_GET: {
            if (*index >= members.count || members[*index].memberID != UDIcarusTK_FLOAT) return nil;
            NSString *type = UDTypeName((int)members[(*index)++].floatValue);
            NSString *name = UDValueText(members, index);
            if (type == nil || name == nil) return nil;
            return [NSString stringWithFormat:@"get( %@, %@ )", type, name];
        }
        case UDIcarusID_RANDOM: {
            NSString *low = UDValueText(members, index);
            NSString *high = UDValueText(members, index);
            if (low == nil || high == nil) return nil;
            return [NSString stringWithFormat:@"random( %@, %@ )", low, high];
        }
        case UDIcarusID_TAG: {
            NSString *name = UDValueText(members, index);
            if (name == nil || *index >= members.count || members[*index].memberID != UDIcarusTK_FLOAT) return nil;
            NSString *type = UDTypeName((int)members[(*index)++].floatValue);
            if (type == nil) return nil;
            return [NSString stringWithFormat:@"tag( %@, %@ )", name, type];
        }
        case UDIcarusTK_EQUALS: return @"=";
        case UDIcarusTK_GREATER_THAN: return @">";
        case UDIcarusTK_LESS_THAN: return @"<";
        case UDIcarusTK_NOT: return @"!";
        default:
            return nil;
    }
}

/// The type keyword at @a index (a TK_FLOAT member holding it).
static NSString *UDTypeText(NSArray<UDIcarusMember *> *members, NSUInteger *index) {
    if (*index >= members.count || members[*index].memberID != UDIcarusTK_FLOAT) return nil;
    return UDTypeName((int)members[(*index)++].floatValue);
}

@implementation UDIcarusScript (UDIcarusSource)

+ (NSString *)sourceOfData:(NSData *)data problem:(NSString **)problem {
    NSArray<UDIcarusBlock *> *blocks = [UDIcarusBlockStream blocksOfData:data problem:problem];
    return blocks ? [self sourceOfBlocks:blocks problem:problem] : nil;
}

/// The statement of @a block, its values joined; nil for none IBIze writes.
+ (NSString *)_statementOf:(UDIcarusBlock *)block {
    NSArray<UDIcarusMember *> *members = block.members;
    NSUInteger index = 0;
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    NSString *name = UDStatementName(block.blockID);
    switch (block.blockID) {
        case UDIcarusID_AFFECT: {
            NSString *target = UDValueText(members, &index);
            NSString *type = UDTypeText(members, &index);
            if (target == nil || type == nil) return nil;
            [values addObjectsFromArray:@[ target, type ]];
            break;
        }
        case UDIcarusID_CAMERA:
        case UDIcarusID_DECLARE: {
            NSString *type = UDTypeText(members, &index);
            if (type == nil) return nil;
            [values addObject:type];
            break;
        }
        case UDIcarusTYPE_VARIABLE: {
            NSString *type = UDTypeText(members, &index);
            if (type == nil || index >= members.count) return nil;
            return [NSString stringWithFormat:@"%@ %@", type.lowercaseString, UDStringText(members[index].stringValue)];
        }
        case UDIcarusID_ELSE:
            return members.count == 0 ? @"else" : nil;
        default:
            if (name == nil) return nil;
            break;
    }
    while (index < members.count) {
        NSString *value = UDValueText(members, &index);
        if (value == nil) return nil;
        [values addObject:value];
    }
    if (block.blockID == UDIcarusID_IF) {
        // its two values and the evaluator between them
        return values.count == 3 ? [NSString stringWithFormat:@"if ( %@ %@ %@ )", values[0], values[1], values[2]] : nil;
    }
    return [NSString stringWithFormat:@"%@ ( %@ )", name, [values componentsJoinedByString:@", "]];
}

static BOOL UDOpensBlock(int blockID) {
    return blockID == UDIcarusID_AFFECT || blockID == UDIcarusID_TASK || blockID == UDIcarusID_LOOP
        || blockID == UDIcarusID_IF || blockID == UDIcarusID_ELSE;
}

+ (NSString *)sourceOfBlocks:(NSArray<UDIcarusBlock *> *)blocks problem:(NSString **)problem {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    // the lines of the braces opened and not yet closed
    NSMutableArray<NSNumber *> *open = [NSMutableArray array];
    NSUInteger depth = 0;
    NSString *(^indent)(NSUInteger) = ^NSString *(NSUInteger level) {
        return [@"" stringByPaddingToLength:level withString:@"\t" startingAtIndex:0];
    };
    for (NSUInteger i = 0; i < blocks.count; i++) {
        UDIcarusBlock *block = blocks[i];
        if (block.blockID == UDIcarusID_BLOCK_END) {
            if (open.count > 0) {
                [open removeLastObject];
                depth = depth > 0 ? depth - 1 : 0;
            } else {
                // a brace closed that none of the statements opened: one
                // opened before them all
                [lines insertObject:@"{" atIndex:0];
            }
            [lines addObject:[indent(depth) stringByAppendingString:@"}"]];
            continue;
        }
        // do and the wait for it: dowait
        if (block.blockID == UDIcarusID_DO && i + 1 < blocks.count && blocks[i + 1].blockID == UDIcarusID_WAIT
            && block.members.count == 1 && blocks[i + 1].members.count == 1
            && block.members[0].memberID == UDIcarusTK_STRING && blocks[i + 1].members[0].memberID == UDIcarusTK_STRING
            && [block.members[0].data isEqualToData:blocks[i + 1].members[0].data]) {
            [lines addObject:[NSString stringWithFormat:@"%@dowait ( %@ );", indent(depth), UDStringText(block.members[0].stringValue)]];
            i++;
            continue;
        }
        NSString *statement = [self _statementOf:block];
        if (statement == nil) {
            if (problem) *problem = [NSString stringWithFormat:@"Block %lu (ID %d) is none IBIze writes.", (unsigned long)i + 1, block.blockID];
            return nil;
        }
        if (UDOpensBlock(block.blockID)) {
            [lines addObject:[indent(depth) stringByAppendingString:statement]];
            [open addObject:@(lines.count)];
            [lines addObject:[indent(depth) stringByAppendingString:@"{"]];
            depth++;
        } else {
            [lines addObject:[NSString stringWithFormat:@"%@%@;", indent(depth), statement]];
        }
    }
    // the braces never closed: not written, as IBIze would refuse them
    for (NSNumber *line in open.reverseObjectEnumerator) [lines removeObjectAtIndex:line.unsignedIntegerValue];
    return lines.count ? [[lines componentsJoinedByString:@"\n"] stringByAppendingString:@"\n"] : @"";
}

+ (BOOL)isSourcePath:(NSString *)path {
    NSString *lower = [path.lowercaseString stringByReplacingOccurrencesOfString:@"\\" withString:@"/"];
    return [lower hasPrefix:@"scripts/"] && [lower.pathExtension isEqualToString:@"txt"];
}

+ (BOOL)isCompiledPath:(NSString *)path {
    return [path.pathExtension.lowercaseString isEqualToString:@"ibi"];
}

+ (NSString *)compiledPathOfSource:(NSString *)source {
    return [source.stringByDeletingPathExtension stringByAppendingPathExtension:@"IBI"];
}

@end
