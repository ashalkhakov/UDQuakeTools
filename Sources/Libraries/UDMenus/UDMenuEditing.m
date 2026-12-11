/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuEditing.m
 */

#import "UDMenuEditing.h"
#import "UDMenuScripting.h"
#import "UDMenuScriptCommands.h"
#import "UDMenuConsole.h"
#include <strings.h>

static BOOL UDIsBlank(char c) {
    return c == ' ' || c == '\t' || c == '\r';
}

#pragma mark - A keyword

@implementation UDMenuKeyword (UDMenuEditing)

- (NSString *)valueInText:(NSData *)text {
    NSRange range = self.range;
    NSUInteger keywordLength = UDLatin1Data(self.keyword).length;
    if (NSMaxRange(range) > text.length || range.length < keywordLength) return @"";
    NSData *value = [text subdataWithRange:NSMakeRange(range.location + keywordLength, range.length - keywordLength)];
    NSString *string = [[NSString alloc] initWithData:value encoding:NSISOLatin1StringEncoding] ?: @"";
    return [string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

+ (NSArray<NSString *> *)wordsOfValue:(NSString *)value {
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    NSUInteger length = value.length, i = 0;
    while (i < length) {
        unichar c = [value characterAtIndex:i];
        if ([[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:c]) {
            i++;
            continue;
        }
        NSUInteger start = i;
        if (c == '"') {
            i++;
            while (i < length && [value characterAtIndex:i] != '"') i++;
            if (i < length) i++;
        } else if (c == '{') {
            int depth = 0;
            for (; i < length; i++) {
                unichar d = [value characterAtIndex:i];
                if (d == '{') depth++;
                if (d == '}' && --depth == 0) {
                    i++;
                    break;
                }
            }
        } else {
            while (i < length && ![[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:[value characterAtIndex:i]]) i++;
        }
        [words addObject:[value substringWithRange:NSMakeRange(start, i - start)]];
    }
    return words;
}

+ (NSString *)valueOfString:(NSString *)string {
    return [NSString stringWithFormat:@"\"%@\"", string];
}

+ (NSString *)stringOfValue:(NSString *)value {
    NSString *trimmed = [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length >= 2 && [trimmed hasPrefix:@"\""] && [trimmed hasSuffix:@"\""]) {
        return [trimmed substringWithRange:NSMakeRange(1, trimmed.length - 2)];
    }
    return trimmed;
}

+ (NSString *)valueOfBlock:(NSString *)contents {
    NSString *trimmed = [contents stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return trimmed.length ? [NSString stringWithFormat:@"{ %@ }", trimmed] : @"{ }";
}

+ (NSString *)blockOfValue:(NSString *)value {
    NSString *trimmed = [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([trimmed hasPrefix:@"{"] && [trimmed hasSuffix:@"}"]) {
        trimmed = [trimmed substringWithRange:NSMakeRange(1, trimmed.length - 2)];
    }
    return [trimmed stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

+ (void)getRed:(double *)red green:(double *)green blue:(double *)blue ofValue:(NSString *)value {
    NSArray<NSString *> *words = value ? [self wordsOfValue:value] : @[];
    double rgb[3] = { 0, 0, 0 };
    for (NSUInteger i = 0; i < 3 && i < words.count; i++) rgb[i] = words[i].doubleValue;
    *red = rgb[0];
    *green = rgb[1];
    *blue = rgb[2];
}

+ (BOOL)isFlagOnInValue:(NSString *)value presence:(BOOL)presence {
    if (value == nil) return NO;
    if (presence) return YES;
    NSArray<NSString *> *words = [self wordsOfValue:value];
    return words.count > 0 && words[0].doubleValue != 0;
}

@end

#pragma mark - A window

/// A source of @a text's bytes in @a range, read where they are: what is
/// before them blank (its lines kept), but for the file's #include and
/// #define lines (and their continuations), which the precompiler reads
/// first; nothing after them.
static UDMenuSource *UDSourceOfRange(NSData *text, NSRange range, NSString *name, UDMenuDisplay *display) {
    const char *bytes = text.bytes;
    NSMutableData *data = [NSMutableData dataWithLength:NSMaxRange(range)];
    char *out = data.mutableBytes;
    NSUInteger i = 0;
    BOOL directive = NO, continued = NO;
    while (i < range.location) {
        // a line's start: a directive's, or one continuing it
        NSUInteger first = i;
        while (first < range.location && UDIsBlank(bytes[first])) first++;
        directive = continued || (first < range.location && bytes[first] == '#');
        NSUInteger end = i;
        while (end < range.location && bytes[end] != '\n') end++;
        for (NSUInteger j = i; j < end; j++) {
            out[j] = directive ? bytes[j] : ' ';
        }
        continued = directive && end > i && bytes[end - 1] == '\\';
        if (end < range.location) out[end] = '\n';
        i = end + 1;
    }
    memcpy(out + range.location, bytes + range.location, range.length);
    UDMenuSource *src = [[UDMenuSource alloc] initWithText:data name:name fileSystem:display.fileSystem
                                                   dialect:display.dialect module:display.module];
    src.problems = [NSMutableArray array];
    return src;
}

/// The indentation of the line @a position is on.
static NSString *UDIndentAt(NSData *text, NSUInteger position) {
    const char *bytes = text.bytes;
    NSUInteger start = MIN(position, text.length);
    while (start > 0 && bytes[start - 1] != '\n') start--;
    NSUInteger end = start;
    while (end < text.length && (bytes[end] == ' ' || bytes[end] == '\t')) end++;
    return [[NSString alloc] initWithBytes:bytes + start length:end - start encoding:NSISOLatin1StringEncoding] ?: @"";
}

@interface UDMenuWindow (UDMenuEditingKinds)
/// A window of its kind to try a keyword on: an item of its type.
- (UDMenuWindow *)_scratchWindowIn:(UDMenuDisplay *)display;
/// Placed again after a keyword read (Menu_PostParse, Item_UpdatePosition).
- (void)_placeAfterEdit;
- (NSUInteger)_lineAfterKeywords:(BOOL)items inText:(NSData *)text indent:(NSString **)indent;
@end

@implementation UDMenuWindow (UDMenuEditing)

- (NSString *)windowName {
    return name;
}

- (NSString *)textIn:(NSData *)text {
    NSRange range = self.sourceRange;
    if (range.location == NSNotFound || NSMaxRange(range) > text.length) return nil;
    NSString *own = [[NSString alloc] initWithData:[text subdataWithRange:range] encoding:NSISOLatin1StringEncoding] ?: @"";
    // its lines as if its own line were not indented
    NSString *indent = UDIndentAt(text, range.location);
    if (indent.length == 0) return own;
    return [own stringByReplacingOccurrencesOfString:[@"\n" stringByAppendingString:indent] withString:@"\n"];
}

- (UDTextEdit *)editRemovingInText:(NSData *)text {
    NSRange range = self.sourceRange;
    if (range.location == NSNotFound || NSMaxRange(range) > text.length) return nil;
    return [[UDTextEdit alloc] initWithRange:UDLinesFrom(text, range.location, NSMaxRange(range)) replacement:@""
                                    tokenStart:NSNotFound];
}


- (UDMenuDialect *)windowDialect {
    return [UDMenuDialect teamArena];
}

- (BOOL)takesKeyword:(NSString *)keyword {
    if (keyword.length == 0) return NO;
    return [[self class] parserForKeyword:keyword.UTF8String dialect:self.windowDialect] != NULL;
}

- (NSString *)valueOfKeyword:(NSString *)keyword inText:(NSData *)text {
    UDMenuKeyword *record = [self keywordNamed:keyword];
    return record ? [record valueInText:text] : nil;
}

- (NSArray<NSString *> *)scriptKeywords {
    return self.windowDialect.itemScriptKeywords;
}

- (NSString *)lastKeywordOf:(NSArray<NSString *> *)keywords {
    for (UDMenuKeyword *record in self.keywords.reverseObjectEnumerator) {
        for (NSString *keyword in keywords) {
            if ([record.keyword caseInsensitiveCompare:keyword] == NSOrderedSame) return keyword;
        }
    }
    return nil;
}

- (NSString *)rectValue {
    UDMenuRect r = self.keywordRect;
    return [NSString stringWithFormat:@"%@ %@ %@ %@", UDNumberText(r.x), UDNumberText(r.y), UDNumberText(r.w), UDNumberText(r.h)];
}

/// @a words (made @a count long, part + 1 at least) written as a value: an
/// empty word 0 (a colour's alpha 1); nil where all are empty.
static NSString *UDValueOfWords(NSMutableArray<NSString *> *words, NSUInteger count, BOOL color) {
    BOOL empty = YES;
    for (NSString *word in words) empty = empty && word.length == 0;
    if (empty) return nil;
    for (NSUInteger i = 0; i < words.count; i++) {
        if (words[i].length == 0) words[i] = color && i == 3 ? @"1" : @"0";
    }
    return [words componentsJoinedByString:@" "];
}

- (NSMutableArray<NSString *> *)_wordsOfKeyword:(NSString *)keyword count:(NSUInteger)count inText:(NSData *)text {
    NSString *own = [self valueOfKeyword:keyword inText:text];
    NSMutableArray<NSString *> *words = [(own ? [UDMenuKeyword wordsOfValue:own] : @[]) mutableCopy];
    while (words.count < count) [words addObject:@""];
    return words;
}

- (NSString *)valueOfKeyword:(NSString *)keyword withWord:(NSString *)word atPart:(NSUInteger)part
                       count:(NSUInteger)count color:(BOOL)color inText:(NSData *)text {
    NSMutableArray<NSString *> *words = [self _wordsOfKeyword:keyword count:MAX(count, part + 1) inText:text];
    // a quoted word (cvarFloat's cvar) stays quoted
    words[part] = [words[part] hasPrefix:@"\""] ? [UDMenuScript wordOfString:word quoted:YES] : word;
    return UDValueOfWords(words, count, color);
}

/// Whether all of @a word reads as a number, as atof reads it (UDConfigs'
/// UDConfigIsFloat, which this library does not see).
static BOOL UDMenuWordIsNumber(NSString *word) {
    NSScanner *scanner = [NSScanner scannerWithString:word];
    scanner.charactersToBeSkipped = nil;
    float number;
    return [scanner scanFloat:&number] && scanner.isAtEnd;
}

+ (NSArray *)valuesOfKeyword:(NSString *)keyword withWord:(NSString *)word atPart:(NSUInteger)part
                       count:(NSUInteger)count color:(BOOL)color ofWindows:(NSArray<UDMenuWindow *> *)windows
                      inText:(NSData *)text {
    BOOL byAsMuch = windows.count > 1 && [keyword caseInsensitiveCompare:@"rect"] == NSOrderedSame && UDMenuWordIsNumber(word);
    double delta = 0;
    if (byAsMuch) {
        NSString *first = [windows.firstObject valueOfKeyword:keyword inText:text];
        NSArray<NSString *> *firstWords = first ? [UDMenuKeyword wordsOfValue:first] : @[];
        NSString *shown = part < firstWords.count ? [UDMenuScript stringOfWord:firstWords[part]] : @"";
        delta = word.doubleValue - shown.doubleValue;
    }
    NSMutableArray *values = [NSMutableArray array];
    for (UDMenuWindow *window in windows) {
        NSString *value = byAsMuch
            ? [window valueOfKeyword:keyword movingPart:part by:delta count:count color:color inText:text]
            : [window valueOfKeyword:keyword withWord:word atPart:part count:count color:color inText:text];
        [values addObject:value ?: [NSNull null]];
    }
    return values;
}

- (NSString *)valueOfKeyword:(NSString *)keyword movingPart:(NSUInteger)part by:(double)delta
                       count:(NSUInteger)count color:(BOOL)color inText:(NSData *)text {
    NSMutableArray<NSString *> *words = [self _wordsOfKeyword:keyword count:MAX(count, part + 1) inText:text];
    double value = words[part].doubleValue + delta;
    if (part >= 2) value = MAX(0, value);
    words[part] = UDNumberText((float)value);
    return UDValueOfWords(words, count, color);
}

- (NSString *)valueOfColorKeyword:(NSString *)keyword red:(double)red green:(double)green blue:(double)blue
                           inText:(NSData *)text {
    NSString *own = [self valueOfKeyword:keyword inText:text];
    NSArray<NSString *> *words = own ? [UDMenuKeyword wordsOfValue:own] : @[];
    NSString *alpha = words.count > 3 ? words[3] : @"1";
    return [NSString stringWithFormat:@"%@ %@ %@ %@", UDNumberText(roundf((float)red * 1000) / 1000 + 0.0f),
            UDNumberText(roundf((float)green * 1000) / 1000 + 0.0f),
            UDNumberText(roundf((float)blue * 1000) / 1000 + 0.0f), alpha];
}

- (UDMenuKeyword *)keywordNamed:(NSString *)keyword {
    for (UDMenuKeyword *record in self.keywords.reverseObjectEnumerator) {
        if ([record.keyword caseInsensitiveCompare:keyword] == NSOrderedSame) {
            return record;
        }
    }
    return nil;
}

- (UDTextEdit *)editSettingKeyword:(NSString *)keyword value:(NSString *)value inText:(NSData *)text {
    UDMenuKeyword *record = [self keywordNamed:keyword];
    if (record) {
        NSUInteger keywordLength = UDLatin1Data(record.keyword).length;
        NSRange range = NSMakeRange(record.range.location + keywordLength, record.range.length - keywordLength);
        return [[UDTextEdit alloc] initWithRange:range replacement:value.length ? [@" " stringByAppendingString:value] : @""
                                        tokenStart:record.range.location];
    }
    // after the last keyword (a menu's own, not an item)
    NSString *indent = nil;
    NSUInteger at = [self _lineAfterKeywords:NO inText:text indent:&indent];
    NSString *line = value.length ? [NSString stringWithFormat:@"\n%@%@ %@", indent, keyword, value]
                                  : [NSString stringWithFormat:@"\n%@%@", indent, keyword];
    NSUInteger start = at + 1 + UDLatin1Data(indent).length;
    return [[UDTextEdit alloc] initWithRange:NSMakeRange(at, 0) replacement:line tokenStart:start];
}

/// Where a line goes after its last keyword (with @a items, its last item
/// too), and how it is indented: as that one is; after its brace, a step
/// in from its own line, where it has none.
- (NSUInteger)_lineAfterKeywords:(BOOL)items inText:(NSData *)text indent:(NSString **)indent {
    UDMenuKeyword *last = nil;
    for (UDMenuKeyword *k in self.keywords.reverseObjectEnumerator) {
        if (items || [k.keyword caseInsensitiveCompare:@"itemDef"] != NSOrderedSame) {
            last = k;
            break;
        }
    }
    if (last) {
        *indent = UDIndentAt(text, last.range.location);
        return NSMaxRange(last.range);
    }
    const char *bytes = text.bytes;
    NSUInteger at = self.sourceRange.location == NSNotFound ? 0 : self.sourceRange.location;
    while (at < text.length && bytes[at] != '{') at++;
    if (at < text.length) at++;
    *indent = [UDIndentAt(text, self.sourceRange.location) stringByAppendingString:@"\t"];
    return at;
}

/// From the line break before @a location (its indentation with it) to
/// @a end: what takes a line, or lines, out.
static NSRange UDLinesFrom(NSData *text, NSUInteger location, NSUInteger end) {
    const char *bytes = text.bytes;
    NSUInteger start = location;
    while (start > 0 && (bytes[start - 1] == ' ' || bytes[start - 1] == '\t')) start--;
    if (start > 0 && bytes[start - 1] == '\n') {
        start--;
        if (start > 0 && bytes[start - 1] == '\r') start--;
    }
    return NSMakeRange(start, end - start);
}

- (UDTextEdit *)editRemovingKeyword:(NSString *)keyword inText:(NSData *)text {
    UDMenuKeyword *record = [self keywordNamed:keyword];
    if (record == nil || NSMaxRange(record.range) > text.length) return nil;
    return [[UDTextEdit alloc] initWithRange:UDLinesFrom(text, record.range.location, NSMaxRange(record.range))
                                     replacement:@"" tokenStart:NSNotFound];
}

/// @a edit's keyword read from @a text into @a window: its keyword token,
/// its table's method, nothing after; the end of what it read.
static BOOL UDReadEdit(UDMenuWindow *window, UDTextEdit *edit, NSData *text, UDMenuDisplay *display,
                       NSUInteger *end, NSString **keywordOut, NSString **problem) {
    if (edit.tokenStart == NSNotFound) return NO;
    NSUInteger editEnd = edit.range.location + UDLatin1Data(edit.replacement).length;
    if (editEnd > text.length || edit.tokenStart > editEnd) return NO;
    UDMenuSource *src = UDSourceOfRange(text, NSMakeRange(edit.tokenStart, editEnd - edit.tokenStart),
                                        window.fileName ?: @"", display);
    // all before it blank (its directives kept): the keyword is its first token
    idToken token;
    if (![src readToken:&token]) return NO;
    NSString *keyword = @(token.text);
    SEL parse = [[window class] parserForKeyword:token.text dialect:display.dialect];
    if (parse == NULL || [keyword caseInsensitiveCompare:@"itemDef"] == NSOrderedSame) {
        if (problem) *problem = [NSString stringWithFormat:@"unknown keyword %@", keyword];
        return NO;
    }
    BOOL (*func)(id, SEL, UDMenuSource *) = (BOOL (*)(id, SEL, UDMenuSource *))[window methodForSelector:parse];
    BOOL read = func(window, parse, src);
    int tokenEnd = src.tokenEnd;
    if (read && [src readToken:&token]) {
        if (problem) *problem = [NSString stringWithFormat:@"more after the value of %@: %s", keyword, token.text];
        return NO;
    }
    if (!read) {
        UDMenuProblem *first = src.problems.firstObject;
        if (problem) *problem = first ? first.message : [NSString stringWithFormat:@"couldn't parse keyword %@", keyword];
        return NO;
    }
    if (end) *end = tokenEnd >= 0 ? (NSUInteger)tokenEnd : editEnd;
    if (keywordOut) *keywordOut = keyword;
    return YES;
}

- (BOOL)canReadEdit:(UDTextEdit *)edit inText:(NSData *)text display:(UDMenuDisplay *)display problem:(NSString **)problem {
    UDMenuWindow *scratch = [self _scratchWindowIn:display];
    scratch.fileName = self.fileName;
    return UDReadEdit(scratch, edit, text, display, NULL, NULL, problem);
}

- (BOOL)readEdit:(UDTextEdit *)edit inText:(NSData *)text display:(UDMenuDisplay *)display {
    NSUInteger end = 0;
    NSString *keyword = nil;
    if (!UDReadEdit(self, edit, text, display, &end, &keyword, NULL)) return NO;
    NSRange range = NSMakeRange(edit.tokenStart, end - edit.tokenStart);
    UDMenuKeyword *record = nil;
    for (UDMenuKeyword *k in self.keywords) {
        if (k.range.location == edit.tokenStart) record = k;
    }
    if (record) {
        record.range = range;
    } else {
        // its line: the newlines before it
        const char *bytes = text.bytes;
        NSInteger line = 1;
        for (NSUInteger i = 0; i < edit.tokenStart; i++) {
            if (bytes[i] == '\n') line++;
        }
        record = [[UDMenuKeyword alloc] initWithKeyword:keyword range:range line:line];
        // in the file's order
        NSUInteger at = self.keywords.count;
        for (NSUInteger i = 0; i < self.keywords.count; i++) {
            if (self.keywords[i].range.location > range.location) {
                at = i;
                break;
            }
        }
        [self.keywords insertObject:record atIndex:at];
    }
    [self _placeAfterEdit];
    return YES;
}

- (void)followEdit:(UDTextEdit *)edit {
    self.sourceRange = [edit rangeAfter:self.sourceRange];
    for (UDMenuKeyword *record in self.keywords) {
        record.range = [edit rangeAfter:record.range];
    }
}

- (UDMenuRect)keywordRect {
    return rect;
}

- (UDMenuRect)screenRect {
    return rect;
}

- (BOOL)canMoveAndSize {
    return YES;
}

- (void)moveToKeywordRect:(UDMenuRect)r {
    rect = r;
}

- (UDMenuWindow *)_scratchWindowIn:(UDMenuDisplay *)display {
    return [[[self class] alloc] init];
}

- (void)_placeAfterEdit {
}

@end

@interface UDMenu (UDMenuEditingKinds)
@end

@interface UDMenuItem (UDMenuEditingKinds)
@end

@implementation UDMenu (UDMenuItemEditing)

- (UDTextEdit *)editAddingItemText:(NSString *)itemText inText:(NSData *)text {
    NSString *indent = nil;
    NSUInteger at = [self _lineAfterKeywords:YES inText:text indent:&indent];
    NSString *indented = [itemText stringByReplacingOccurrencesOfString:@"\n" withString:[@"\n" stringByAppendingString:indent]];
    NSString *lines = [NSString stringWithFormat:@"\n%@%@", indent, indented];
    return [[UDTextEdit alloc] initWithRange:NSMakeRange(at, 0) replacement:lines
                                    tokenStart:at + 1 + UDLatin1Data(indent).length];
}

- (NSString *)textOfNewItemOfType:(int)itemType word:(NSString *)typeWord {
    NSString *named = [self textOfNewItem];
    NSString *itemName = [[named componentsSeparatedByString:@"\n"][1] substringFromIndex:6];
    NSMutableString *lines = [NSMutableString stringWithFormat:@"itemDef {\n\tname %@\n\ttype %@\n", itemName, typeWord];
    switch (itemType) {
        case ITEM_TYPE_LISTBOX:
            [lines appendString:@"\trect 20 20 200 150\n\tstyle 1\n\tbackcolor .1 .1 .1 1\n\tforecolor 1 1 1 1\n"
                                @"\telementwidth 180\n\telementheight 16\n\ttextscale .25\n\tborder 1\n\tbordercolor .5 .5 .5 1\n"];
            break;
        case ITEM_TYPE_MODEL:
            [lines appendString:@"\trect 20 20 120 120\n\tmodel_fovx 40\n\tmodel_fovy 40\n"];
            break;
        case ITEM_TYPE_OWNERDRAW:
            [lines appendString:@"\trect 20 20 120 30\n"];
            break;
        case ITEM_TYPE_BUTTON:
            [lines appendFormat:@"\trect 20 20 120 30\n\tstyle 1\n\tbackcolor .3 .3 .3 1\n\ttext \"%@\"\n"
                                @"\tforecolor 1 1 1 1\n\ttextscale .3\n\ttextalignx 10\n\ttextaligny 22\n", itemName];
            break;
        default:
            [lines appendFormat:@"\trect 20 20 160 30\n\ttext \"%@\"\n\tforecolor 1 1 1 1\n\ttextscale .3\n\ttextaligny 22\n", itemName];
            break;
    }
    [lines appendString:@"\tvisible 1\n}"];
    return lines;
}

- (NSString *)textOfNewItemOfType:(int)itemType inText:(NSData *)text display:(UDMenuDisplay *)display {
    UDMenuDialect *dialect = display.dialect;
    NSString *typeName = [dialect nameOfItemType:itemType];
    NSString *number = [NSString stringWithFormat:@"%d", itemType];
    if (typeName == nil) return [self textOfNewItemOfType:itemType word:number];
    NSString *named = [self textOfNewItemOfType:itemType word:typeName];
    if ([dialect readsValueByNameOfKeyword:@"type"]) return named;
    if (dialect.readsWithPrecompiler) {
        UDTextEdit *edit = [self editAddingItemText:named inText:text];
        NSArray<UDMenuItem *> *items = [display itemsOfEdit:edit inText:[edit applyTo:text] menu:self];
        if (items.count == 1 && items[0].itemType == itemType) return named;
    }
    return [self textOfNewItemOfType:itemType word:number];
}

- (NSArray<NSString *> *)namesOfItemsAndGroups:(NSMutableArray<NSString *> *)kinds {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (UDMenuItem *item in self.items) {
        if (item->name.length && ![seen containsObject:item->name.lowercaseString]) {
            [seen addObject:item->name.lowercaseString];
            [names addObject:item->name];
            [kinds addObject:@"item"];
        }
        if (item->group.length && ![seen containsObject:item->group.lowercaseString]) {
            [seen addObject:item->group.lowercaseString];
            [names addObject:item->group];
            [kinds addObject:@"group"];
        }
    }
    return names;
}

- (NSString *)textOfNewItem {
    NSString *itemName = nil;
    for (NSUInteger n = self.items.count + 1; itemName == nil; n++) {
        NSString *candidate = [NSString stringWithFormat:@"item%lu", (unsigned long)n];
        BOOL taken = NO;
        for (UDMenuItem *item in self.items) {
            NSString *other = item->name;
            if (other && [other caseInsensitiveCompare:candidate] == NSOrderedSame) taken = YES;
        }
        if (!taken) itemName = candidate;
    }
    return [NSString stringWithFormat:@"itemDef {\n\tname %@\n\trect 20 20 120 30\n\tstyle 1\n"
            @"\tbackcolor .3 .3 .3 1\n\tvisible 1\n}", itemName];
}

@end

@implementation UDMenuItem (UDMenuItemEditing)

- (NSString *)typeName {
    NSString *shortName = [self.dialect shortNameOfItemType:type];
    return shortName ? shortName.lowercaseString : [NSString stringWithFormat:@"%d", type];
}

+ (NSArray<NSString *> *)conditionKeywords {
    return @[ @"enableCvar", @"disableCvar", @"showCvar", @"hideCvar" ];
}

+ (NSArray<NSString *> *)choicesKeywords {
    return @[ @"cvarStrList", @"cvarFloatList" ];
}

/// Whether @a keyword is one of @a keywords, case ignored.
static BOOL UDIsKeywordOf(NSString *keyword, NSArray<NSString *> *keywords) {
    for (NSString *one in keywords) {
        if ([one caseInsensitiveCompare:keyword] == NSOrderedSame) return YES;
    }
    return NO;
}

- (NSMutableArray *)listOfKeyword:(NSString *)keyword inText:(NSData *)text {
    NSString *value = [self valueOfKeyword:keyword inText:text];
    NSMutableArray<NSString *> *strings = [NSMutableArray array];
    for (NSString *word in [UDMenuKeyword wordsOfValue:[UDMenuKeyword blockOfValue:value ?: @""]]) {
        if ([word isEqualToString:@","] || [word isEqualToString:@";"]) continue;
        [strings addObject:[UDMenuScript stringOfWord:word]];
    }
    if (!UDIsKeywordOf(keyword, [UDMenuItem choicesKeywords])) return strings;
    NSMutableArray *pairs = [NSMutableArray array];
    for (NSUInteger i = 0; i < strings.count; i += 2) {
        [pairs addObject:[@[strings[i], i + 1 < strings.count ? strings[i + 1] : @""] mutableCopy]];
    }
    return pairs;
}

- (NSString *)valueOfList:(NSArray *)list forKeyword:(NSString *)keyword inText:(NSData *)text {
    NSString *before = [self valueOfKeyword:keyword inText:text];
    BOOL numbers = [keyword caseInsensitiveCompare:@"cvarFloatList"] == NSOrderedSame;
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (id value in list) {
        if ([value isKindOfClass:[NSArray class]]) {
            NSString *choice = [UDMenuScript wordOfString:value[0] quoted:![value[0] hasPrefix:@"@"]];
            NSString *number = numbers && [value[1] length] ? value[1] : [UDMenuScript wordOfString:value[1] quoted:YES];
            [lines addObject:[NSString stringWithFormat:@"%@ %@", choice, number]];
        } else {
            [lines addObject:[UDMenuScript wordOfString:value quoted:YES]];
        }
    }
    // (nil before: no block yet, written on a line; a nil string's range is {0, 0})
    NSRange close = before ? [before rangeOfString:@"}" options:NSBackwardsSearch] : NSMakeRange(NSNotFound, 0);
    NSRange newline = close.location != NSNotFound ? [before rangeOfString:@"\n" options:NSBackwardsSearch
                                                                     range:NSMakeRange(0, close.location)] : NSMakeRange(NSNotFound, 0);
    if (newline.location != NSNotFound && lines.count) {
        NSString *indent = [before substringWithRange:NSMakeRange(NSMaxRange(newline), close.location - NSMaxRange(newline))];
        NSString *inner = [lines componentsJoinedByString:[NSString stringWithFormat:@"\n%@\t", indent]];
        return [NSString stringWithFormat:@"{\n%@\t%@\n%@}", indent, inner, indent];
    }
    return lines.count ? [NSString stringWithFormat:@"{ %@ }", [lines componentsJoinedByString:@" "]] : @"{ }";
}

- (int)itemType {
    return type;
}

- (UDMenu *)menu {
    return parent;
}

- (NSString *)itemText {
    return text;
}

@end

@implementation UDMenu (UDMenuEditingKinds)

- (UDMenuDialect *)windowDialect {
    return self.dialect;
}

- (NSArray<NSString *> *)scriptKeywords {
    return self.dialect.menuScriptKeywords;
}

- (UDMenuWindow *)_scratchWindowIn:(UDMenuDisplay *)display {
    return [[UDMenu alloc] initWithAssets:self.assets dialect:display.dialect];
}

- (void)_placeAfterEdit {
    [self postParse];
}

- (BOOL)canMoveAndSize {
    return !fullScreen;
}

- (void)moveToKeywordRect:(UDMenuRect)r {
    rect = r;
    [self updatePosition];
}

@end

@implementation UDMenuItem (UDMenuEditingKinds)

- (UDMenuDialect *)windowDialect {
    return self.dialect;
}

- (UDMenuWindow *)_scratchWindowIn:(UDMenuDisplay *)display {
    UDMenuItem *item = [[UDMenuItem alloc] init];
    item.dialect = display.dialect;
    item->type = type;
    [item validateTypeData];
    item->parent = parent;
    return item;
}

- (void)_placeAfterEdit {
    [self updatePosition];
}

- (UDMenuRect)keywordRect {
    return rectClient;
}

- (void)moveToKeywordRect:(UDMenuRect)r {
    rectClient = r;
    [self updatePosition];
}

@end

#pragma mark - The display

@implementation UDMenuDisplay (UDMenuEditing)

- (void)followEdit:(UDTextEdit *)edit ofFile:(NSString *)file {
    for (UDMenu *menu in [self menusOfFile:file]) {
        [menu followEdit:edit];
        for (UDMenuItem *item in menu.items) {
            [item followEdit:edit];
        }
    }
}

- (UDMenuWindow *)rereadWindow:(UDMenuWindow *)window fromText:(NSData *)text {
    NSRange range = window.sourceRange;
    if (range.location == NSNotFound || NSMaxRange(range) > text.length) return nil;
    UDMenuSource *src = UDSourceOfRange(text, range, window.fileName ?: @"", self);
    src.problems = self.problems;
    idToken token;
    if (![src readToken:&token]) return nil;      // menudef, itemDef
    int start = src.tokenStart;

    if ([window isKindOfClass:[UDMenuItem class]]) {
        UDMenuItem *old = (UDMenuItem *)window;
        UDMenu *menu = old->parent;
        NSUInteger index = [menu.items indexOfObjectIdenticalTo:old];
        if (menu == nil || index == NSNotFound) return nil;
        UDMenuItem *item = [[UDMenuItem alloc] init];
        item.dialect = self.dialect;
        item.fileName = old.fileName;
        if (![item parse:src]) return nil;
        item.sourceRange = NSMakeRange(start, src.tokenEnd - start);
        [item initControls];
        item->parent = menu;
        [item updatePosition];
        menu.items[index] = item;
        return item;
    }

    UDMenu *old = (UDMenu *)window;
    NSUInteger index = [self.menus indexOfObjectIdenticalTo:old];
    if (index == NSNotFound) return nil;
    UDMenu *menu = [[UDMenu alloc] initWithAssets:self.assets dialect:self.dialect];
    menu.fileName = old.fileName;
    if (![menu parse:src]) return nil;
    menu.sourceRange = NSMakeRange(start, src.tokenEnd - start);
    [menu postParse];
    self.menus[index] = menu;
    if (old->flags & WINDOW_VISIBLE) {
        [self activateMenu:menu];
    }
    return menu;
}

- (NSArray<UDMenuItem *> *)itemsOfEdit:(UDTextEdit *)edit inText:(NSData *)text menu:(UDMenu *)menu {
    if (edit.tokenStart == NSNotFound) return nil;
    NSUInteger end = edit.range.location + UDLatin1Data(edit.replacement).length;
    if (end > text.length || edit.tokenStart > end) return nil;
    UDMenuSource *src = UDSourceOfRange(text, NSMakeRange(edit.tokenStart, end - edit.tokenStart),
                                        menu.fileName ?: @"", self);
    NSMutableArray<UDMenuItem *> *items = [NSMutableArray array];
    idToken token;
    // MenuParse_itemDef's, for each
    while ([src readToken:&token]) {
        if (strcasecmp(token.text, "itemDef") != 0) return nil;
        if (menu.items.count + items.count >= self.dialect.maxMenuItems) return nil;
        int start = src.tokenStart;
        UDMenuItem *item = [[UDMenuItem alloc] init];
        item.dialect = self.dialect;
        item.fileName = menu.fileName;
        if (![item parse:src]) return nil;
        item.sourceRange = NSMakeRange((NSUInteger)start, (NSUInteger)(src.tokenEnd - start));
        [item initControls];
        item->parent = menu;
        [items addObject:item];
    }
    for (UDMenuProblem *problem in src.problems) {
        if (problem.isError) return nil;
    }
    return items.count ? items : nil;
}

- (void)insertItem:(UDMenuItem *)item intoMenu:(UDMenu *)menu atIndex:(NSUInteger)index {
    item->parent = menu;
    [menu.items insertObject:item atIndex:MIN(index, menu.items.count)];
    [item updatePosition];
    // the menu's record of it, in the file's order
    UDMenuKeyword *record = [[UDMenuKeyword alloc] initWithKeyword:@"itemDef" range:item.sourceRange line:0];
    NSUInteger at = menu.keywords.count;
    for (NSUInteger i = 0; i < menu.keywords.count; i++) {
        if (menu.keywords[i].range.location > item.sourceRange.location) {
            at = i;
            break;
        }
    }
    [menu.keywords insertObject:record atIndex:at];
}

- (void)removeItem:(UDMenuItem *)item {
    UDMenu *menu = item->parent;
    [menu.items removeObjectIdenticalTo:item];
    for (UDMenuKeyword *record in [menu.keywords copy]) {
        if (record.range.location == item.sourceRange.location
            && [record.keyword caseInsensitiveCompare:@"itemDef"] == NSOrderedSame) {
            [menu.keywords removeObjectIdenticalTo:record];
        }
    }
    if (self.captureItem == item) self.captureItem = nil;
    if (self.editItem == item) self.editItem = nil;
    if (self.bindItem == item) self.bindItem = nil;
}

- (NSString *)textOfNewMenu {
    NSString *menuName = nil;
    for (NSUInteger n = self.menus.count + 1; menuName == nil; n++) {
        NSString *candidate = [NSString stringWithFormat:@"menu%lu", (unsigned long)n];
        if ([self menuNamed:candidate] == nil) menuName = candidate;
    }
    return [NSString stringWithFormat:@"menuDef {\n\tname %@\n\trect 120 90 400 300\n\tstyle 1\n"
            @"\tbackcolor 0 0 0 .8\n\tborder 1\n\tbordercolor .5 .5 .5 1\n\tfocuscolor 1 .75 0 1\n\tvisible 0\n}", menuName];
}

- (UDTextEdit *)editAddingMenuText:(NSString *)menuText toFile:(NSString *)file inText:(NSData *)text {
    UDMenu *last = [self menusOfFile:file].lastObject;
    NSString *indent = nil;
    NSUInteger at;
    if (last && last.sourceRange.location != NSNotFound && NSMaxRange(last.sourceRange) <= text.length) {
        indent = UDIndentAt(text, last.sourceRange.location);
        at = NSMaxRange(last.sourceRange);
    } else {
        // before the file's last brace: in its braces, a step in
        const char *bytes = text.bytes;
        at = text.length;
        while (at > 0 && bytes[at - 1] != '}') at--;
        at = at > 0 ? at - 1 : text.length;
        while (at > 0 && (bytes[at - 1] == ' ' || bytes[at - 1] == '\t' || bytes[at - 1] == '\n' || bytes[at - 1] == '\r')) at--;
        indent = @"\t";
    }
    NSString *indented = [menuText stringByReplacingOccurrencesOfString:@"\n" withString:[@"\n" stringByAppendingString:indent]];
    NSString *lines = [NSString stringWithFormat:@"\n%@%@", indent, indented];
    return [[UDTextEdit alloc] initWithRange:NSMakeRange(at, 0) replacement:lines
                                    tokenStart:at + 1 + UDLatin1Data(indent).length];
}

- (UDMenu *)menuOfEdit:(UDTextEdit *)edit inText:(NSData *)text file:(NSString *)file {
    if (edit.tokenStart == NSNotFound) return nil;
    if ((int)self.menus.count >= self.dialect.maxMenus) return nil;
    NSUInteger end = edit.range.location + UDLatin1Data(edit.replacement).length;
    if (end > text.length || edit.tokenStart > end) return nil;
    UDMenuSource *src = UDSourceOfRange(text, NSMakeRange(edit.tokenStart, end - edit.tokenStart), file, self);
    idToken token;
    if (![src readToken:&token] || strcasecmp(token.text, "menuDef") != 0) return nil;
    int start = src.tokenStart;
    UDMenu *menu = [[UDMenu alloc] initWithAssets:self.assets dialect:self.dialect];
    menu.fileName = file;
    if (![menu parse:src]) return nil;
    menu.sourceRange = NSMakeRange((NSUInteger)start, (NSUInteger)(src.tokenEnd - start));
    if ([src readToken:&token]) return nil;     // one menu, nothing after it
    for (UDMenuProblem *problem in src.problems) {
        if (problem.isError) return nil;
    }
    [menu postParse];
    return menu;
}

- (void)insertMenu:(UDMenu *)menu atIndex:(NSUInteger)index ofFile:(NSString *)file {
    NSArray<UDMenu *> *menus = [self menusOfFile:file];
    NSUInteger place;
    if (index < menus.count) {
        place = [self.menus indexOfObjectIdenticalTo:menus[index]];
    } else if (menus.count) {
        place = [self.menus indexOfObjectIdenticalTo:menus.lastObject] + 1;
    } else {
        place = self.menus.count;
    }
    menu.fileName = file;
    [self.menus insertObject:menu atIndex:MIN(place, self.menus.count)];
}

- (void)removeMenu:(UDMenu *)menu {
    // closed as the editor takes it out: no onClose of the game's
    menu->flags &= ~(WINDOW_VISIBLE | WINDOW_HASFOCUS);
    for (UDMenuItem *item in menu.items) {
        if (self.captureItem == item) self.captureItem = nil;
        if (self.editItem == item) self.editItem = nil;
        if (self.bindItem == item) self.bindItem = nil;
    }
    [self.menus removeObjectIdenticalTo:menu];
}

- (NSArray<NSNumber *> *)pathOfWindow:(UDMenuWindow *)window {
    if (window.fileName == nil) return nil;
    NSArray<UDMenu *> *menus = [self menusOfFile:window.fileName];
    if ([window isKindOfClass:[UDMenuItem class]]) {
        UDMenuItem *item = (UDMenuItem *)window;
        UDMenu *menu = item->parent;
        NSUInteger m = [menus indexOfObjectIdenticalTo:menu];
        NSUInteger i = [menu.items indexOfObjectIdenticalTo:item];
        if (m == NSNotFound || i == NSNotFound) return nil;
        return @[@(m), @(i)];
    }
    NSUInteger m = [menus indexOfObjectIdenticalTo:(UDMenu *)window];
    return m == NSNotFound ? nil : @[@(m)];
}

- (UDMenuWindow *)windowAtPath:(NSArray<NSNumber *> *)path ofFile:(NSString *)file {
    NSArray<UDMenu *> *menus = [self menusOfFile:file];
    if (path.count == 0 || path[0].unsignedIntegerValue >= menus.count) return nil;
    UDMenu *menu = menus[path[0].unsignedIntegerValue];
    if (path.count == 1) return menu;
    NSUInteger i = path[1].unsignedIntegerValue;
    return i < menu.items.count ? menu.items[i] : nil;
}

#pragma mark - Edits as a whole

- (BOOL)setKeyword:(NSString *)keyword ofWindow:(UDMenuWindow *)window toValue:(NSString *)value
            inText:(NSData *)text edit:(UDTextEdit **)edit
       replacement:(UDMenuWindow **)replacement problem:(NSString **)problem {
    *edit = nil;
    if (replacement) *replacement = nil;
    NSString *before = [window valueOfKeyword:keyword inText:text];
    if ((value == nil && before == nil) || (value && before && [value isEqualToString:before])) return YES;    // as it is
    NSString *file = window.fileName ?: @"";
    if (value) {
        UDTextEdit *setting = [window editSettingKeyword:keyword value:value inText:text];
        NSData *after = [setting applyTo:text];
        if (![window canReadEdit:setting inText:after display:self problem:problem]) return NO;
        [self followEdit:setting ofFile:file];
        [window readEdit:setting inText:after display:self];
        *edit = setting;
        return YES;
    }
    UDTextEdit *removing = [window editRemovingKeyword:keyword inText:text];
    if (removing == nil) return YES;
    NSData *after = [removing applyTo:text];
    [self followEdit:removing ofFile:file];
    UDMenuWindow *reread = [self rereadWindow:window fromText:after];
    if (replacement) *replacement = reread;
    *edit = removing;
    return YES;
}

- (NSString *)wordOfName:(NSString *)wordName number:(NSInteger)number forKeyword:(NSString *)keyword
               ofWindows:(NSArray<UDMenuWindow *> *)windows inText:(NSData *)text {
    UDMenuDialect *dialect = self.dialect;
    if ([dialect readsValueByNameOfKeyword:keyword]) return wordName;
    if (dialect.readsWithPrecompiler) {
        BOOL readsName = YES;
        for (UDMenuWindow *window in windows) {
            UDTextEdit *edit = [window editSettingKeyword:keyword value:wordName inText:text];
            readsName = readsName && [window canReadEdit:edit inText:[edit applyTo:text] display:self problem:NULL];
        }
        if (readsName) return wordName;
    }
    return [NSString stringWithFormat:@"%ld", (long)number];
}

- (UDTextEdit *)addItemText:(NSString *)itemText toMenu:(UDMenu *)menu inText:(NSData *)text items:(NSArray<UDMenuItem *> **)itemsOut {
    UDTextEdit *edit = [menu editAddingItemText:itemText inText:text];
    NSArray<UDMenuItem *> *items = [self itemsOfEdit:edit inText:[edit applyTo:text] menu:menu];
    if (items == nil) return nil;
    [self followEdit:edit ofFile:menu.fileName ?: @""];
    NSUInteger index = menu.items.count;
    for (UDMenuItem *item in items) [self insertItem:item intoMenu:menu atIndex:index++];
    if (itemsOut) *itemsOut = items;
    return edit;
}

- (UDTextEdit *)removeWindow:(UDMenuWindow *)window inText:(NSData *)text {
    UDTextEdit *edit = [window editRemovingInText:text];
    if (edit == nil) return nil;
    NSString *file = window.fileName ?: @"";
    // out of its menu first: its record found where the text still has it
    if ([window isKindOfClass:[UDMenuItem class]]) {
        [self removeItem:(UDMenuItem *)window];
    } else {
        [self removeMenu:(UDMenu *)window];
    }
    [self followEdit:edit ofFile:file];
    return edit;
}

- (UDTextEdit *)insertItemLines:(NSString *)lines at:(NSUInteger)location keywordOffset:(NSUInteger)offset
                       intoMenu:(UDMenu *)menu atIndex:(NSUInteger)index inText:(NSData *)text item:(UDMenuItem **)itemOut {
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(location, 0) replacement:lines tokenStart:location + offset];
    NSArray<UDMenuItem *> *items = [self itemsOfEdit:edit inText:[edit applyTo:text] menu:menu];
    if (items.count != 1) return nil;
    [self followEdit:edit ofFile:menu.fileName ?: @""];
    [self insertItem:items[0] intoMenu:menu atIndex:index];
    if (itemOut) *itemOut = items[0];
    return edit;
}

- (UDTextEdit *)addMenuToFile:(NSString *)file inText:(NSData *)text menu:(UDMenu **)menuOut {
    UDTextEdit *edit = [self editAddingMenuText:[self textOfNewMenu] toFile:file inText:text];
    UDMenu *menu = [self menuOfEdit:edit inText:[edit applyTo:text] file:file];
    if (menu == nil) return nil;
    NSUInteger index = [self menusOfFile:file].count;
    [self followEdit:edit ofFile:file];
    [self insertMenu:menu atIndex:index ofFile:file];
    if (menuOut) *menuOut = menu;
    return edit;
}

- (UDTextEdit *)insertMenuLines:(NSString *)lines at:(NSUInteger)location keywordOffset:(NSUInteger)offset
                        atIndex:(NSUInteger)index ofFile:(NSString *)file inText:(NSData *)text menu:(UDMenu **)menuOut {
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(location, 0) replacement:lines tokenStart:location + offset];
    UDMenu *menu = [self menuOfEdit:edit inText:[edit applyTo:text] file:file];
    if (menu == nil) return nil;
    [self followEdit:edit ofFile:file];
    [self insertMenu:menu atIndex:index ofFile:file];
    if (menuOut) *menuOut = menu;
    return edit;
}

- (NSArray<NSString *> *)menuNamesOfFile:(NSString *)file {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (UDMenu *menu in [self menusOfFile:file]) {
        if (menu->name.length) [names addObject:menu->name];
    }
    return names;
}

- (NSArray<UDMenuProblem *> *)problemsOfFile:(NSString *)file from:(NSUInteger)index {
    NSMutableArray<UDMenuProblem *> *problems = [NSMutableArray array];
    for (NSUInteger i = index; i < self.problems.count; i++) {
        UDMenuProblem *problem = self.problems[i];
        if ([problem.file caseInsensitiveCompare:file] == NSOrderedSame) [problems addObject:problem];
    }
    return problems;
}

+ (UDMenuDisplay *)displayOfFile:(NSString *)file dialects:(NSArray<UDMenuDialect *> *)dialects
                      fileSystem:(id<idFileSystemReading>)fileSystem list:(NSString **)listOut {
    // the list it is in: the first that loads a menu of it, of the games'
    // that may read it (the UI's lists, then the cgame's: UI_LoadMenus's
    // menus.txt at start, ingame.txt in a game; CG_LoadMenus's cg_hudFiles)
    UDMenuDisplay *display = nil;
    if (listOut) *listOut = nil;
    for (UDMenuDialect *dialect in dialects) {
        for (UDMenuList *list in dialect.menuLists) {
            UDMenuDisplay *candidate = [[UDMenuDisplay alloc] initWithFileSystem:fileSystem module:list.module dialect:dialect];
            [candidate executeConfigs];       // Com_Init's, before the UI starts
            [candidate loadMenus:list.path reset:YES];
            if (display == nil) display = candidate;       // the first list's, for a file in none
            if ([candidate menusOfFile:file].count > 0) {
                if (listOut) *listOut = list.path;
                return candidate;
            }
        }
    }
    return display;
}

@end
