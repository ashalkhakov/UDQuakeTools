/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuWindow.m — Window_Init (ioq3's code/ui/ui_shared.c), and a
 * keyword read with its table's method, the menu's and the item's alike.
 */

#import "UDMenuWindow.h"

@implementation UDMenuWindow

/*
Window_Init
*/
- (instancetype)init {
    self = [super init];
    if (self) {
        borderSize = 1;
        foreColor[0] = foreColor[1] = foreColor[2] = foreColor[3] = 1.0;
        cinematic = -1;
        _sourceRange = NSMakeRange(NSNotFound, 0);
        _keywords = [NSMutableArray array];
    }
    return self;
}

+ (SEL)parserForKeyword:(const char *)keyword dialect:(UDMenuDialect *)dialect {
    return NULL;
}

+ (NSArray<NSString *> *)keywordsOfDialect:(UDMenuDialect *)dialect {
    return @[];
}

- (BOOL)parseName:(UDMenuSource *)handle into:(int *)value lookUp:(SEL)lookUp warning:(NSString *)warning {
    NSString *tempStr;
    if (![handle parseString:&tempStr]) {
        return NO;
    }
    UDMenuDialect *dialect = handle.dialect;
    int (*find)(id, SEL, const char *) = (int (*)(id, SEL, const char *))[dialect methodForSelector:lookUp];
    int i = find(dialect, lookUp, tempStr.UTF8String);
    if (i < 0) {
        [handle warning:warning, tempStr];
        return YES;
    }
    *value = i;
    return YES;
}

- (BOOL)parseKeyword:(const char *)keyword start:(int)start line:(int)line from:(UDMenuSource *)src
         unknownFormat:(NSString *)unknown failedFormat:(NSString *)failed {
    // Jedi Academy single player's are PC_ParseWarning's warnings
    BOOL warns = !src.dialect.readsWithPrecompiler;
    SEL parse = [[self class] parserForKeyword:keyword dialect:src.dialect];
    if (!parse) {
        NSString *message = [NSString stringWithFormat:unknown, keyword];
        if (warns) [src warning:@"%@", message]; else [src error:@"%@", message];
        return YES;
    }
    BOOL (*func)(id, SEL, UDMenuSource *) = (BOOL (*)(id, SEL, UDMenuSource *))[self methodForSelector:parse];
    if (!func(self, parse, src)) {
        NSString *message = [NSString stringWithFormat:failed, keyword, keyword];
        if (warns) [src warning:@"%@", message]; else [src error:@"%@", message];
        return NO;
    }
    int end = src.tokenEnd;
    if (start >= 0 && end >= start) {
        NSString *name = [NSString stringWithUTF8String:keyword] ?: @"";
        [self.keywords addObject:[[UDMenuKeyword alloc] initWithKeyword:name range:NSMakeRange(start, end - start) line:line]];
    }
    return YES;
}

@end
