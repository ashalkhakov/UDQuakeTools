/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuEditing.m
 */

#import "UDMenuEditing.h"
#import "UDMenuScripting.h"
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

@end
