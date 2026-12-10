/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuEditing.m
 */

#import "UDMenuEditing.h"
#import "UDMenuScripting.h"
#include <strings.h>

NSData *UDMenuTextData(NSString *string) {
    return [string dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES] ?: [NSData data];
}

NSString *UDMenuNumberText(float value) {
    if (value == (float)(long)value) {
        return [NSString stringWithFormat:@"%ld", (long)value];
    }
    return [NSString stringWithFormat:@"%g", value];
}

static BOOL UDIsBlank(char c) {
    return c == ' ' || c == '\t' || c == '\r';
}

#pragma mark - The edit

@implementation UDMenuTextEdit

- (instancetype)initWithRange:(NSRange)range replacement:(NSString *)replacement keywordStart:(NSUInteger)keywordStart {
    self = [super init];
    if (self) {
        _range = range;
        _replacement = [replacement copy];
        _keywordStart = keywordStart;
    }
    return self;
}

- (NSUInteger)replacementLength {
    return UDMenuTextData(self.replacement).length;
}

- (NSData *)applyTo:(NSData *)text {
    NSMutableData *after = [text mutableCopy];
    NSData *bytes = UDMenuTextData(self.replacement);
    [after replaceBytesInRange:self.range withBytes:bytes.bytes length:bytes.length];
    return after;
}

- (NSRange)rangeAfter:(NSRange)range {
    if (range.location == NSNotFound) return range;
    NSUInteger start = self.range.location, end = NSMaxRange(self.range);
    NSInteger delta = (NSInteger)[self replacementLength] - (NSInteger)self.range.length;
    // after it: moved
    if (range.location >= end) {
        return NSMakeRange((NSUInteger)((NSInteger)range.location + delta), range.length);
    }
    // holding it: longer or shorter (a range that ends where text is
    // inserted does not hold what is inserted; one ending where text is
    // replaced does)
    BOOL holds = range.location <= start
        && (NSMaxRange(range) > end || (self.range.length > 0 && NSMaxRange(range) == end));
    if (holds) {
        return NSMakeRange(range.location, (NSUInteger)((NSInteger)range.length + delta));
    }
    return range;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<edit %@ → \"%@\">", NSStringFromRange(self.range), self.replacement];
}

@end

#pragma mark - A keyword

@implementation UDMenuKeyword (UDMenuEditing)

- (NSString *)valueInText:(NSData *)text {
    NSRange range = self.range;
    NSUInteger keywordLength = UDMenuTextData(self.keyword).length;
    if (NSMaxRange(range) > text.length || range.length < keywordLength) return @"";
    NSData *value = [text subdataWithRange:NSMakeRange(range.location + keywordLength, range.length - keywordLength)];
    NSString *string = [[NSString alloc] initWithData:value encoding:NSISOLatin1StringEncoding] ?: @"";
    return [string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

@end

#pragma mark - A window

/// A source of @a text's bytes in @a range, read where they are: what is
/// before them blank (its lines kept), but for the file's #include and
/// #define lines (and their continuations), which the precompiler reads
/// first; nothing after them.
static UDMenuSource *UDSourceOfRange(NSData *text, NSRange range, NSString *name, id<idFileSystemReading> fileSystem) {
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
    UDMenuSource *src = [[UDMenuSource alloc] initWithText:data name:name fileSystem:fileSystem];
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

- (UDMenuKeyword *)keywordNamed:(NSString *)keyword {
    for (UDMenuKeyword *record in self.keywords.reverseObjectEnumerator) {
        if ([record.keyword caseInsensitiveCompare:keyword] == NSOrderedSame) {
            return record;
        }
    }
    return nil;
}

- (UDMenuTextEdit *)editSettingKeyword:(NSString *)keyword value:(NSString *)value inText:(NSData *)text {
    UDMenuKeyword *record = [self keywordNamed:keyword];
    if (record) {
        NSUInteger keywordLength = UDMenuTextData(record.keyword).length;
        NSRange range = NSMakeRange(record.range.location + keywordLength, record.range.length - keywordLength);
        return [[UDMenuTextEdit alloc] initWithRange:range replacement:[@" " stringByAppendingString:value]
                                        keywordStart:record.range.location];
    }
    // after the last keyword (a menu's own, not an item)
    NSString *indent = nil;
    NSUInteger at = [self _lineAfterKeywords:NO inText:text indent:&indent];
    NSString *line = [NSString stringWithFormat:@"\n%@%@ %@", indent, keyword, value];
    NSUInteger start = at + 1 + UDMenuTextData(indent).length;
    return [[UDMenuTextEdit alloc] initWithRange:NSMakeRange(at, 0) replacement:line keywordStart:start];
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

- (UDMenuTextEdit *)editRemovingKeyword:(NSString *)keyword inText:(NSData *)text {
    UDMenuKeyword *record = [self keywordNamed:keyword];
    if (record == nil || NSMaxRange(record.range) > text.length) return nil;
    return [[UDMenuTextEdit alloc] initWithRange:UDLinesFrom(text, record.range.location, NSMaxRange(record.range))
                                     replacement:@"" keywordStart:NSNotFound];
}

/// @a edit's keyword read from @a text into @a window: its keyword token,
/// its table's method, nothing after; the end of what it read.
static BOOL UDReadEdit(UDMenuWindow *window, UDMenuTextEdit *edit, NSData *text, UDMenuDisplay *display,
                       NSUInteger *end, NSString **keywordOut, NSString **problem) {
    if (edit.keywordStart == NSNotFound) return NO;
    NSUInteger editEnd = edit.range.location + UDMenuTextData(edit.replacement).length;
    if (editEnd > text.length || edit.keywordStart > editEnd) return NO;
    UDMenuSource *src = UDSourceOfRange(text, NSMakeRange(edit.keywordStart, editEnd - edit.keywordStart),
                                        window.fileName ?: @"", display.fileSystem);
    // all before it blank (its directives kept): the keyword is its first token
    idToken token;
    if (![src readToken:&token]) return NO;
    NSString *keyword = @(token.text);
    SEL parse = [[window class] parseSelectorForKeyword:token.text];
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

- (BOOL)canReadEdit:(UDMenuTextEdit *)edit inText:(NSData *)text display:(UDMenuDisplay *)display problem:(NSString **)problem {
    UDMenuWindow *scratch = [self _scratchWindowIn:display];
    scratch.fileName = self.fileName;
    return UDReadEdit(scratch, edit, text, display, NULL, NULL, problem);
}

- (BOOL)readEdit:(UDMenuTextEdit *)edit inText:(NSData *)text display:(UDMenuDisplay *)display {
    NSUInteger end = 0;
    NSString *keyword = nil;
    if (!UDReadEdit(self, edit, text, display, &end, &keyword, NULL)) return NO;
    NSRange range = NSMakeRange(edit.keywordStart, end - edit.keywordStart);
    UDMenuKeyword *record = nil;
    for (UDMenuKeyword *k in self.keywords) {
        if (k.range.location == edit.keywordStart) record = k;
    }
    if (record) {
        record.range = range;
    } else {
        // its line: the newlines before it
        const char *bytes = text.bytes;
        NSInteger line = 1;
        for (NSUInteger i = 0; i < edit.keywordStart; i++) {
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

- (void)followEdit:(UDMenuTextEdit *)edit {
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

- (UDMenuTextEdit *)editAddingItemText:(NSString *)itemText inText:(NSData *)text {
    NSString *indent = nil;
    NSUInteger at = [self _lineAfterKeywords:YES inText:text indent:&indent];
    NSString *indented = [itemText stringByReplacingOccurrencesOfString:@"\n" withString:[@"\n" stringByAppendingString:indent]];
    NSString *lines = [NSString stringWithFormat:@"\n%@%@", indent, indented];
    return [[UDMenuTextEdit alloc] initWithRange:NSMakeRange(at, 0) replacement:lines
                                    keywordStart:at + 1 + UDMenuTextData(indent).length];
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

- (NSString *)textIn:(NSData *)text {
    NSRange range = self.sourceRange;
    if (range.location == NSNotFound || NSMaxRange(range) > text.length) return nil;
    NSString *own = [[NSString alloc] initWithData:[text subdataWithRange:range] encoding:NSISOLatin1StringEncoding] ?: @"";
    // its lines as if its own line were not indented
    NSString *indent = UDIndentAt(text, range.location);
    if (indent.length == 0) return own;
    return [own stringByReplacingOccurrencesOfString:[@"\n" stringByAppendingString:indent] withString:@"\n"];
}

- (UDMenuTextEdit *)editRemovingInText:(NSData *)text {
    NSRange range = self.sourceRange;
    if (range.location == NSNotFound || NSMaxRange(range) > text.length) return nil;
    return [[UDMenuTextEdit alloc] initWithRange:UDLinesFrom(text, range.location, NSMaxRange(range)) replacement:@""
                                    keywordStart:NSNotFound];
}

@end

@implementation UDMenu (UDMenuEditingKinds)

- (UDMenuWindow *)_scratchWindowIn:(UDMenuDisplay *)display {
    return [[UDMenu alloc] initWithAssets:self.assets];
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

- (void)followEdit:(UDMenuTextEdit *)edit ofFile:(NSString *)file {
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
    UDMenuSource *src = UDSourceOfRange(text, range, window.fileName ?: @"", self.fileSystem);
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
    UDMenu *menu = [[UDMenu alloc] initWithAssets:self.assets];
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

- (NSArray<UDMenuItem *> *)itemsOfEdit:(UDMenuTextEdit *)edit inText:(NSData *)text menu:(UDMenu *)menu {
    if (edit.keywordStart == NSNotFound) return nil;
    NSUInteger end = edit.range.location + UDMenuTextData(edit.replacement).length;
    if (end > text.length || edit.keywordStart > end) return nil;
    UDMenuSource *src = UDSourceOfRange(text, NSMakeRange(edit.keywordStart, end - edit.keywordStart),
                                        menu.fileName ?: @"", self.fileSystem);
    NSMutableArray<UDMenuItem *> *items = [NSMutableArray array];
    idToken token;
    // MenuParse_itemDef's, for each
    while ([src readToken:&token]) {
        if (strcasecmp(token.text, "itemDef") != 0) return nil;
        if (menu.items.count + items.count >= UD_MAX_MENUITEMS) return nil;
        int start = src.tokenStart;
        UDMenuItem *item = [[UDMenuItem alloc] init];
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
