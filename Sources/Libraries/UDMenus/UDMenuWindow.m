/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuWindow.m — Window_Init and the keyword hash's lookup (ioq3's
 * code/ui/ui_shared.c), shared by the menu's and the item's tables.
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

+ (SEL)parseSelectorForKeyword:(const char *)keyword {
    return NULL;
}

+ (NSArray<NSString *> *)keywordNames {
    return @[];
}

+ (NSArray<NSString *> *)keywordNames:(const char *const (*)[2])pairs {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (int i = 0; pairs[i][0] != NULL; i++) {
        [names addObject:@(pairs[i][0])];
    }
    return names;
}

- (BOOL)parseKeyword:(const char *)keyword start:(int)start line:(int)line from:(UDMenuSource *)src
         unknownFormat:(NSString *)unknown failedFormat:(NSString *)failed {
    SEL parse = [[self class] parseSelectorForKeyword:keyword];
    if (!parse) {
        [src error:unknown, keyword];
        return YES;
    }
    BOOL (*func)(id, SEL, UDMenuSource *) = (BOOL (*)(id, SEL, UDMenuSource *))[self methodForSelector:parse];
    if (!func(self, parse, src)) {
        [src error:failed, keyword];
        return NO;
    }
    int end = src.tokenEnd;
    if (start >= 0 && end >= start) {
        NSString *name = [NSString stringWithUTF8String:keyword] ?: @"";
        [self.keywords addObject:[[UDMenuKeyword alloc] initWithKeyword:name range:NSMakeRange(start, end - start) line:line]];
    }
    return YES;
}

+ (NSDictionary<NSString *, NSString *> *)keywordTable:(const char *const (*)[2])pairs {
    NSMutableDictionary *table = [NSMutableDictionary dictionary];
    for (int i = 0; pairs[i][0]; i++) {
        table[[@(pairs[i][0]) lowercaseString]] = @(pairs[i][1]);
    }
    return table;
}

+ (SEL)selectorForKeyword:(const char *)keyword inTable:(NSDictionary<NSString *, NSString *> *)table {
    NSString *name = table[[@(keyword) lowercaseString]];
    return name ? NSSelectorFromString(name) : NULL;
}

@end
