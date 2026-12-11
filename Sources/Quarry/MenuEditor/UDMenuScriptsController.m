/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuScriptsController.m — the Scripts pane: events, statements,
 * arguments; each change the event keyword's (UDMenuScript's text with
 * the statement changed), through the editor.
 */

#import "UDMenuScriptsController.h"
#import "UDMenuScriptCommands.h"
#import "UDMenuEditing.h"
#import "UDMenuDisplay.h"
#import "UDMenu.h"
#import "UDMenuItem.h"
#import "UDReferencePicker.h"

static NSPasteboardType const UDMenuStatementType = @"org.udquaketools.menu-statement";
/// The argument rows the pane has.
static const NSInteger UDArgumentRows = 7;

@interface UDMenuScriptsController ()
@property (nonatomic, weak, readwrite, nullable) UDMenuWindow *window;
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *windowPath;
@property (nonatomic, copy, readwrite, nullable) NSString *eventKeyword;
@property (nonatomic, strong, readwrite, nullable) UDMenuScript *script;
@property (nonatomic, copy) NSArray<NSString *> *events;
@property (nonatomic, strong, readwrite, nullable) UDReferencePicker *referencePicker;
/// The dialect and module the add menus were filled for.
@property (nonatomic, strong, nullable) UDMenuDialect *commandsDialect;
@property (nonatomic) NSInteger commandsModule;
/// What the argument rows show: the chosen statement's command (nil: one
/// neither has), where its arguments start, the row of words past them.
@property (nonatomic, strong, nullable) UDMenuScriptCommand *command;
@property (nonatomic) NSUInteger argumentStart;
@property (nonatomic) NSInteger moreRow;
@property (nonatomic) NSInteger pickedRow;
@property (nonatomic) BOOL filling;
@end

@implementation UDMenuScriptsController

- (instancetype)init {
    self = [super init];
    if (self) {
        _events = @[];
        _commandsModule = -1;
        _moreRow = -1;
    }
    return self;
}

- (void)awakeFromNib {
    [super awakeFromNib];
    [self.statementsTable registerForDraggedTypes:@[UDMenuStatementType]];
    [self showWindow:nil];
}

- (UDMenuDialect *)_dialect {
    return self.display.dialect ?: [UDMenuDialect teamArena];
}

#pragma mark - What is shown

- (void)showWindow:(UDMenuWindow *)window {
    NSArray<NSNumber *> *path = window ? [self.display pathOfWindow:window] : nil;
    BOOL same = window != nil && path != nil && [path isEqualToArray:self.windowPath ?: @[]];
    NSInteger statementRow = same ? self.statementsTable.selectedRow : -1;
    self.window = window;
    self.windowPath = path;
    if (!same) {
        self.eventKeyword = nil;
        self.problemField.stringValue = @"";
    }
    [self _fillCommands];

    BOOL shown = window != nil;
    self.noneField.hidden = shown;
    for (NSView *view in self.noneField.superview.subviews) {
        if (view != self.noneField && view != self.problemField) view.hidden = !shown;
    }
    if (!shown) {
        self.events = @[];
        self.script = nil;
        [self.eventsTable reloadData];
        [self.statementsTable reloadData];
        return;
    }
    BOOL isMenu = [window isKindOfClass:[UDMenu class]];
    NSString *name = window.windowName.length ? [NSString stringWithFormat:@" “%@”", window.windowName] : @"";
    self.titleField.stringValue = [NSString stringWithFormat:@"Scripts of %@%@", isMenu ? @"Menu" : @"Item", name];

    // its events: those it has, in the dialect's order; the others to add
    UDMenuDialect *dialect = [self _dialect];
    NSArray<NSString *> *keywords = isMenu ? dialect.menuScriptKeywords : dialect.itemScriptKeywords;
    NSMutableArray<NSString *> *events = [NSMutableArray array];
    NSPopUpButton *add = self.addEventPopUp;
    while (add.numberOfItems > 1) [add removeItemAtIndex:1];
    for (NSString *keyword in keywords) {
        if ([self.editor valueOfKeyword:keyword ofWindow:window]) {
            [events addObject:keyword];
        } else {
            [add addItemWithTitle:keyword];
            add.lastItem.representedObject = keyword;
        }
    }
    add.enabled = add.numberOfItems > 1;
    self.events = events;
    if (self.eventKeyword == nil || ![events containsObject:self.eventKeyword]) self.eventKeyword = events.firstObject;

    self.filling = YES;
    [self.eventsTable reloadData];
    NSUInteger eventRow = self.eventKeyword ? [events indexOfObject:self.eventKeyword] : NSNotFound;
    if (eventRow != NSNotFound) {
        [self.eventsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:eventRow] byExtendingSelection:NO];
    } else {
        [self.eventsTable deselectAll:nil];
    }
    self.filling = NO;
    self.removeEventButton.enabled = self.eventKeyword != nil;
    [self _fillEvent:statementRow];
}

/// The add-statement menu: the menu system's commands, then the game's
/// (its UI module's: none for the HUD's menus).
- (void)_fillCommands {
    UDMenuDialect *dialect = [self _dialect];
    NSInteger module = self.display ? (NSInteger)self.display.module : (NSInteger)UDMenuModuleUI;
    if (dialect == self.commandsDialect && module == self.commandsModule) return;
    self.commandsDialect = dialect;
    self.commandsModule = module;
    NSPopUpButton *add = self.addStatementPopUp;
    while (add.numberOfItems > 1) [add removeItemAtIndex:1];
    NSMenu *menu = add.menu;
    for (UDMenuScriptCommand *command in dialect.menuScriptCommands) {
        NSMenuItem *item = [menu addItemWithTitle:command.name action:NULL keyEquivalent:@""];
        item.representedObject = @[command.name];
        item.toolTip = [NSString stringWithFormat:@"%@: %@", command.syntax, command.summary];
    }
    if (module == UDMenuModuleUI && dialect.gameScriptCommands.count) {
        [menu addItem:[NSMenuItem separatorItem]];
        NSMenuItem *games = [menu addItemWithTitle:@"The Game’s" action:NULL keyEquivalent:@""];
        NSMenu *submenu = [[NSMenu alloc] initWithTitle:@"The Game’s"];
        for (UDMenuScriptCommand *command in dialect.gameScriptCommands) {
            NSMenuItem *item = [submenu addItemWithTitle:command.name action:@selector(addStatement:) keyEquivalent:@""];
            item.target = self;
            item.representedObject = @[dialect.gameScriptWord, command.name];
            item.toolTip = [NSString stringWithFormat:@"%@ %@: the game’s own (its UI module’s)", dialect.gameScriptWord, command.syntax];
        }
        games.submenu = submenu;
    }
}

/// The chosen event's statements, the one at @a row chosen (if there is one).
- (void)_fillEvent:(NSInteger)row {
    NSString *value = self.eventKeyword ? [self.editor valueOfKeyword:self.eventKeyword ofWindow:self.window] : nil;
    self.script = value ? [[UDMenuScript alloc] initWithText:value dialect:[self _dialect]] : nil;
    self.addStatementPopUp.enabled = self.script != nil;
    self.filling = YES;
    [self.statementsTable reloadData];
    NSInteger count = (NSInteger)self.script.statements.count;
    if (row >= 0 && count > 0) {
        NSInteger chosen = MIN(row, count - 1);
        [self.statementsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)chosen] byExtendingSelection:NO];
        [self.statementsTable scrollRowToVisible:chosen];
    } else {
        [self.statementsTable deselectAll:nil];
    }
    self.filling = NO;
    [self _fillStatement];
}

- (UDMenuScriptStatement *)_chosenStatement {
    NSInteger row = self.statementsTable.selectedRow;
    NSArray<UDMenuScriptStatement *> *statements = self.script.statements;
    return row >= 0 && row < (NSInteger)statements.count ? statements[(NSUInteger)row] : nil;
}

#pragma mark - The chosen statement's arguments

- (NSTextField *)argumentField:(NSInteger)n {
    NSView *view = [self.argumentsView viewWithTag:n];
    return [view isKindOfClass:[NSTextField class]] ? (NSTextField *)view : nil;
}

- (NSTextField *)argumentLabel:(NSInteger)n {
    NSView *view = [self.argumentsView viewWithTag:100 + n];
    return [view isKindOfClass:[NSTextField class]] ? (NSTextField *)view : nil;
}

- (NSButton *)argumentPick:(NSInteger)n {
    NSView *view = [self.argumentsView viewWithTag:200 + n];
    return [view isKindOfClass:[NSButton class]] ? (NSButton *)view : nil;
}

/// What a field of @a kind shows when empty.
static NSString *UDPlaceholderOf(UDMenuScriptArgument *argument) {
    switch (argument.kind) {
        case UDMenuArgumentItem: return @"item or group";
        case UDMenuArgumentMenu: return @"menu";
        case UDMenuArgumentCvar: return @"cvar";
        case UDMenuArgumentValue: return @"value";
        case UDMenuArgumentText: return @"text";
        case UDMenuArgumentCommand: return @"console command";
        case UDMenuArgumentSound: return @"sound/…";
        case UDMenuArgumentShader: return @"shader";
        case UDMenuArgumentColor: return @"r g b a";
        case UDMenuArgumentRect: return @"x y w h";
        case UDMenuArgumentColorName: return @"backcolor";
        case UDMenuArgumentNumber: return argument.wordCount > 1 ? @"numbers" : @"number";
        case UDMenuArgumentWord: return @"word";
    }
    return @"";
}

/// Whether @a kind's word is picked from a list (or a colour panel).
static BOOL UDIsPicked(UDMenuArgumentKind kind) {
    switch (kind) {
        case UDMenuArgumentItem: case UDMenuArgumentMenu: case UDMenuArgumentCvar: case UDMenuArgumentSound:
        case UDMenuArgumentShader: case UDMenuArgumentColor: case UDMenuArgumentColorName:
            return YES;
        default:
            return NO;
    }
}

/// Whether a new word of @a kind is quoted (as the games' files write them).
static BOOL UDIsQuoted(UDMenuArgumentKind kind) {
    return kind == UDMenuArgumentText || kind == UDMenuArgumentCommand || kind == UDMenuArgumentSound;
}

- (void)_showRow:(NSInteger)n label:(NSString *)label value:(NSString *)value placeholder:(NSString *)placeholder
            tip:(NSString *)tip picked:(BOOL)picked {
    NSTextField *labelField = [self argumentLabel:n], *field = [self argumentField:n];
    labelField.stringValue = label;
    labelField.hidden = NO;
    field.stringValue = value;
    field.placeholderString = placeholder;
    field.toolTip = tip;
    field.hidden = NO;
    [self argumentPick:n].hidden = !picked;
}

- (void)_fillStatement {
    UDMenuScriptStatement *statement = [self _chosenStatement];
    self.removeStatementButton.enabled = statement != nil;
    for (NSInteger n = 1; n <= UDArgumentRows; n++) {
        [self argumentLabel:n].hidden = YES;
        [self argumentField:n].hidden = YES;
        [self argumentPick:n].hidden = YES;
    }
    self.moreRow = -1;
    self.command = nil;
    if (statement == nil) {
        self.helpField.stringValue = self.script == nil ? @"Choose an event, or add one with +."
                                   : self.script.statements.count ? @"Choose a statement to edit it." : @"Add a command with +.";
        return;
    }
    UDMenuDialect *dialect = [self _dialect];
    NSUInteger start = 1;
    UDMenuScriptCommand *command = [dialect commandOfStatement:statement argumentStart:&start];
    self.command = command;
    self.argumentStart = command ? start : 1;
    NSArray<NSString *> *words = statement.words;
    NSInteger n = 1;
    NSUInteger at = self.argumentStart;
    if (command == nil) {
        self.helpField.stringValue = [NSString stringWithFormat:@"%@: neither the menu system’s nor the game’s; "
                                      @"the game is given it as it is.", [UDMenuScript stringOfWord:words[0]]];
    } else {
        NSString *who = command.games ? [NSString stringWithFormat:@"%@ ", dialect.gameScriptWord] : @"";
        self.helpField.stringValue = [NSString stringWithFormat:@"%@%@ — %@", who, command.syntax, command.summary];
        UDMenuCvar *cvar = nil;
        for (UDMenuScriptArgument *argument in command.arguments) {
            if (n > UDArgumentRows) break;
            NSMutableArray<NSString *> *own = [NSMutableArray array];
            for (NSUInteger k = 0; k < argument.wordCount && at < words.count; k++, at++) {
                [own addObject:[UDMenuScript stringOfWord:words[at]]];
            }
            NSString *value = [own componentsJoinedByString:@" "];
            NSString *tip = [NSString stringWithFormat:@"%@: %@%@", argument.name, UDPlaceholderOf(argument),
                             argument.optional ? @" (it does without)" : @""];
            if (argument.kind == UDMenuArgumentCvar) {
                cvar = [dialect cvarNamed:value];
                if (cvar) tip = [NSString stringWithFormat:@"%@ — registered by the %@, default “%@”", tip, cvar.module, cvar.defaultValue];
            }
            if (argument.kind == UDMenuArgumentValue && cvar) {
                tip = [NSString stringWithFormat:@"%@ — %@’s default is “%@”", tip, cvar.name, cvar.defaultValue];
            }
            [self _showRow:n label:[argument.name stringByAppendingString:@":"] value:value placeholder:UDPlaceholderOf(argument)
                       tip:tip picked:UDIsPicked(argument.kind)];
            n++;
        }
    }
    if (at < words.count && n <= UDArgumentRows) {
        // the words past its arguments (all of them, for a command neither has)
        NSArray<NSString *> *rest = [words subarrayWithRange:NSMakeRange(at, words.count - at)];
        [self _showRow:n label:command ? @"More:" : @"Words:" value:[rest componentsJoinedByString:@" "]
           placeholder:@"words" tip:@"Its words as the script has them (quotes kept)" picked:NO];
        self.moreRow = n;
    } else if (command == nil && n <= UDArgumentRows) {
        [self _showRow:n label:@"Words:" value:@"" placeholder:@"words" tip:@"Its words as the script has them (quotes kept)" picked:NO];
        self.moreRow = n;
    }
}

/// The chosen statement's words as its fields have them.
- (NSArray<NSString *> *)_wordsOfFields {
    UDMenuScriptStatement *statement = [self _chosenStatement];
    NSArray<NSString *> *before = statement.words;
    NSMutableArray<NSString *> *words = [[before subarrayWithRange:NSMakeRange(0, MIN(self.argumentStart, before.count))] mutableCopy];
    NSUInteger at = self.argumentStart;
    NSInteger n = 1;
    NSMutableArray<NSString *> *pending = [NSMutableArray array];     // empty ones, written if one after is not
    NSCharacterSet *spaces = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    for (UDMenuScriptArgument *argument in self.command.arguments) {
        if (n > UDArgumentRows) break;
        NSString *typed = [[self argumentField:n].stringValue stringByTrimmingCharactersInSet:spaces];
        NSString *original = at < before.count ? before[at] : nil;
        at += argument.wordCount;
        n++;
        if (typed.length == 0) {
            [pending addObject:@"\"\""];
            continue;
        }
        [words addObjectsFromArray:pending];
        [pending removeAllObjects];
        if (argument.wordCount == 1) {
            BOOL quoted = original ? [original hasPrefix:@"\""] : UDIsQuoted(argument.kind);
            [words addObject:[UDMenuScript wordOfString:typed quoted:quoted]];
        } else {
            for (NSString *word in [typed componentsSeparatedByCharactersInSet:spaces]) {
                if (word.length) [words addObject:word];
            }
        }
    }
    if (self.moreRow > 0) {
        NSString *rest = [self argumentField:self.moreRow].stringValue;
        NSArray<NSString *> *more = [UDMenuKeyword wordsOfValue:rest];
        if (more.count) {
            [words addObjectsFromArray:pending];
            [words addObjectsFromArray:more];
        }
    }
    return words;
}

- (IBAction)argumentEdited:(id)sender {
    UDMenuScriptStatement *statement = [self _chosenStatement];
    if (statement == nil || self.filling) return;
    NSArray<NSString *> *words = [self _wordsOfFields];
    if (words.count == 0 || [words isEqualToArray:statement.words]) return;
    NSUInteger index = (NSUInteger)self.statementsTable.selectedRow;
    [self _apply:[self.script textReplacingStatementAtIndex:index withWords:words] named:@"Edit Statement" choose:(NSInteger)index];
}

#pragma mark - Edits

/// The event's script made @a text, one Undo named @a name; the statement
/// at @a row chosen then.
- (BOOL)_apply:(NSString *)text named:(NSString *)name choose:(NSInteger)row {
    UDMenuWindow *window = self.window;
    NSString *keyword = self.eventKeyword;
    if (window == nil || keyword == nil) return NO;
    return [self _set:keyword value:text named:name choose:row];
}

- (BOOL)_set:(NSString *)keyword value:(NSString *)value named:(NSString *)name choose:(NSInteger)row {
    NSString *problem = nil;
    UDMenuWindow *window = self.window;
    BOOL set = [self.editor scriptsController:self setKeyword:keyword value:value ofWindow:window named:name problem:&problem];
    self.problemField.stringValue = set ? @"" : (problem ?: [NSString stringWithFormat:@"The script of %@ does not read.", keyword]);
    if (!set) {
        NSBeep();
        return NO;
    }
    // the editor showed the window again (maybe as another object, where a
    // keyword was taken out); the row chosen
    if (row >= 0) [self _fillEvent:row];
    return YES;
}

- (IBAction)addEvent:(id)sender {
    NSMenuItem *item = [sender isKindOfClass:[NSMenuItem class]] ? sender : self.addEventPopUp.selectedItem;
    NSString *keyword = item.representedObject;
    if (self.window == nil || ![keyword isKindOfClass:[NSString class]]) {
        NSBeep();
        return;
    }
    NSString *before = self.eventKeyword;
    self.eventKeyword = keyword;
    if (![self _set:keyword value:@"{ }" named:[NSString stringWithFormat:@"Add %@", keyword] choose:-1]) {
        self.eventKeyword = before;
        return;
    }
    [self showWindow:self.window];
}

- (IBAction)removeEvent:(id)sender {
    NSString *keyword = self.eventKeyword;
    if (self.window == nil || keyword == nil) {
        NSBeep();
        return;
    }
    [self _set:keyword value:nil named:[NSString stringWithFormat:@"Delete %@", keyword] choose:-1];
}

- (IBAction)addStatement:(id)sender {
    NSMenuItem *item = [sender isKindOfClass:[NSMenuItem class]] ? sender : self.addStatementPopUp.selectedItem;
    NSArray<NSString *> *words = item.representedObject;
    if (self.script == nil || ![words isKindOfClass:[NSArray class]] || words.count == 0) {
        NSBeep();
        return;
    }
    NSInteger row = self.statementsTable.selectedRow;
    NSUInteger index = row >= 0 ? (NSUInteger)row + 1 : self.script.statements.count;
    [self _apply:[self.script textInsertingWords:words atIndex:index] named:@"Add Statement" choose:(NSInteger)index];
}

- (IBAction)removeStatement:(id)sender {
    NSInteger row = self.statementsTable.selectedRow;
    if (self.script == nil || row < 0) {
        NSBeep();
        return;
    }
    [self _apply:[self.script textRemovingStatementAtIndex:(NSUInteger)row] named:@"Delete Statement" choose:row - 1];
}

- (BOOL)moveStatementAtIndex:(NSUInteger)from toIndex:(NSUInteger)to {
    NSUInteger count = self.script.statements.count;
    if (from >= count || to > count || from == to) return NO;
    return [self _apply:[self.script textMovingStatementAtIndex:from toIndex:to] named:@"Move Statement" choose:(NSInteger)to];
}

#pragma mark - The tables

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    if (tableView == self.eventsTable) return (NSInteger)self.events.count;
    if (tableView == self.statementsTable) return (NSInteger)self.script.statements.count;
    return 0;
}

/// @a statement's words from @a start, as strings.
static NSString *UDWordsFrom(UDMenuScriptStatement *statement, NSUInteger start) {
    NSArray<NSString *> *words = statement.words;
    if (start >= words.count) return @"";
    return [[words subarrayWithRange:NSMakeRange(start, words.count - start)] componentsJoinedByString:@" "];
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    NSString *identifier = column.identifier;
    if (tableView == self.eventsTable) {
        if (row < 0 || row >= (NSInteger)self.events.count) return @"";
        NSString *keyword = self.events[(NSUInteger)row];
        if ([identifier isEqualToString:@"event"]) return keyword;
        NSString *value = [self.editor valueOfKeyword:keyword ofWindow:self.window];
        UDMenuScript *script = [[UDMenuScript alloc] initWithText:value ?: @"" dialect:[self _dialect]];
        NSMutableArray<NSString *> *said = [NSMutableArray array];
        for (UDMenuScriptStatement *statement in script.statements) [said addObject:UDWordsFrom(statement, 0)];
        return said.count ? [said componentsJoinedByString:@"; "] : @"(nothing)";
    }
    NSArray<UDMenuScriptStatement *> *statements = self.script.statements;
    if (row < 0 || row >= (NSInteger)statements.count) return @"";
    UDMenuScriptStatement *statement = statements[(NSUInteger)row];
    NSUInteger start = 1;
    UDMenuScriptCommand *command = [[self _dialect] commandOfStatement:statement argumentStart:&start];
    if ([identifier isEqualToString:@"command"]) return command ? command.name : [UDMenuScript stringOfWord:statement.words[0]];
    return UDWordsFrom(statement, command ? start : 1);
}

- (NSString *)tableView:(NSTableView *)tableView toolTipForCell:(NSCell *)cell rect:(NSRectPointer)rect
            tableColumn:(NSTableColumn *)column row:(NSInteger)row mouseLocation:(NSPoint)mouseLocation {
    if (tableView != self.statementsTable || row < 0 || row >= (NSInteger)self.script.statements.count) return nil;
    UDMenuScriptStatement *statement = self.script.statements[(NSUInteger)row];
    UDMenuScriptCommand *command = [[self _dialect] commandOfStatement:statement argumentStart:NULL];
    return command ? [NSString stringWithFormat:@"%@ — %@", command.syntax, command.summary] : UDWordsFrom(statement, 0);
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    if (self.filling) return;
    if (notification.object == self.eventsTable) {
        NSInteger row = self.eventsTable.selectedRow;
        self.eventKeyword = row >= 0 && row < (NSInteger)self.events.count ? self.events[(NSUInteger)row] : nil;
        self.removeEventButton.enabled = self.eventKeyword != nil;
        [self _fillEvent:-1];
    } else if (notification.object == self.statementsTable) {
        [self _fillStatement];
    }
}

#pragma mark - Dragging a statement to another place

- (BOOL)tableView:(NSTableView *)tableView writeRowsWithIndexes:(NSIndexSet *)rows toPasteboard:(NSPasteboard *)pasteboard {
    if (tableView != self.statementsTable || rows.count != 1) return NO;
    [pasteboard declareTypes:@[UDMenuStatementType] owner:nil];
    [pasteboard setString:[NSString stringWithFormat:@"%lu", (unsigned long)rows.firstIndex] forType:UDMenuStatementType];
    return YES;
}

- (NSDragOperation)tableView:(NSTableView *)tableView validateDrop:(id<NSDraggingInfo>)info proposedRow:(NSInteger)row
       proposedDropOperation:(NSTableViewDropOperation)operation {
    if (tableView != self.statementsTable || [info draggingSource] != tableView) return NSDragOperationNone;
    if ([[info draggingPasteboard] stringForType:UDMenuStatementType] == nil) return NSDragOperationNone;
    if (operation == NSTableViewDropOn) [tableView setDropRow:row dropOperation:NSTableViewDropAbove];
    return NSDragOperationMove;
}

- (BOOL)tableView:(NSTableView *)tableView acceptDrop:(id<NSDraggingInfo>)info row:(NSInteger)row
    dropOperation:(NSTableViewDropOperation)operation {
    NSString *from = [[info draggingPasteboard] stringForType:UDMenuStatementType];
    if (from == nil || row < 0) return NO;
    NSUInteger index = (NSUInteger)from.integerValue;
    // above row: among the others, one fewer before it where it came from above
    NSUInteger to = (NSUInteger)row > index ? (NSUInteger)row - 1 : (NSUInteger)row;
    return [self moveStatementAtIndex:index toIndex:to];
}

#pragma mark - Pickers

+ (NSArray<NSString *> *)cvarNamesOfDisplay:(UDMenuDisplay *)display details:(NSMutableArray<NSString *> *)details {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    UDMenuDialect *dialect = display.dialect ?: [UDMenuDialect teamArena];
    for (UDMenuCvar *cvar in dialect.cvars) {
        [names addObject:cvar.name];
        [details addObject:[NSString stringWithFormat:@"%@, default “%@”", cvar.module, cvar.defaultValue]];
    }
    NSDictionary<NSString *, NSString *> *named = [display cvarsNamedInMenus];
    for (NSString *name in [named.allKeys sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)]) {
        if ([dialect cvarNamed:name]) continue;
        [names addObject:name];
        [details addObject:[NSString stringWithFormat:@"named in %@", named[name]]];
    }
    return names;
}

/// The menu the window is (or is in).
- (UDMenu *)_menu {
    UDMenuWindow *window = self.window;
    return [window isKindOfClass:[UDMenu class]] ? (UDMenu *)window : [(UDMenuItem *)window menu];
}

- (IBAction)pickArgument:(id)sender {
    NSInteger n = [sender tag] - 200;
    NSArray<UDMenuScriptArgument *> *arguments = self.command.arguments;
    NSWindow *sheetWindow = self.statementsTable.window;
    if (n < 1 || n > (NSInteger)arguments.count || [self argumentField:n] == nil) {
        NSBeep();
        return;
    }
    UDMenuScriptArgument *argument = arguments[(NSUInteger)n - 1];
    self.pickedRow = n;
    if (argument.kind == UDMenuArgumentColor) {
        NSArray<NSString *> *words = [[self argumentField:n].stringValue componentsSeparatedByString:@" "];
        CGFloat rgb[3] = { 1, 1, 1 };
        for (NSUInteger i = 0; i < 3 && i < words.count; i++) rgb[i] = words[i].doubleValue;
        NSColorPanel *panel = [NSColorPanel sharedColorPanel];
        panel.target = nil;
        panel.color = [NSColor colorWithCalibratedRed:rgb[0] green:rgb[1] blue:rgb[2] alpha:1];
        panel.target = self;
        panel.action = @selector(_colorPicked:);
        [panel orderFront:nil];
        return;
    }
    if (sheetWindow == nil || sheetWindow.attachedSheet != nil) {
        NSBeep();
        return;
    }
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSMutableArray<NSString *> *details = [NSMutableArray array];
    NSString *title = argument.name;
    switch (argument.kind) {
        case UDMenuArgumentItem: {
            title = @"An item, or a group of them";
            NSMutableSet<NSString *> *seen = [NSMutableSet set];
            for (UDMenuItem *item in [self _menu].items) {
                if (item->name.length && ![seen containsObject:item->name.lowercaseString]) {
                    [seen addObject:item->name.lowercaseString];
                    [names addObject:item->name];
                    [details addObject:@"item"];
                }
                if (item->group.length && ![seen containsObject:item->group.lowercaseString]) {
                    [seen addObject:item->group.lowercaseString];
                    [names addObject:item->group];
                    [details addObject:@"group"];
                }
            }
            break;
        }
        case UDMenuArgumentMenu:
            title = @"A menu";
            for (UDMenu *menu in self.display.menus) {
                if (menu->name.length == 0) continue;
                [names addObject:menu->name];
                [details addObject:menu.fileName.lastPathComponent ?: @""];
            }
            break;
        case UDMenuArgumentCvar:
            title = @"A cvar";
            [names addObjectsFromArray:[[self class] cvarNamesOfDisplay:self.display details:details]];
            break;
        case UDMenuArgumentColorName:
            title = @"Which colour";
            [names addObjectsFromArray:@[@"backcolor", @"forecolor", @"bordercolor"]];
            [details addObjectsFromArray:@[@"its background", @"its text", @"its border"]];
            break;
        case UDMenuArgumentSound:
        case UDMenuArgumentShader: {
            if (self.workspace == nil) {
                NSBeep();
                return;
            }
            BOOL sound = argument.kind == UDMenuArgumentSound;
            title = sound ? @"A sound" : @"A shader";
            UDReferenceField *field = [UDReferenceField fieldTitled:title key:@"" controller:self
                                                               kind:sound ? UDReferenceSounds : UDReferenceShaders];
            [names addObjectsFromArray:[UDReferencePicker namesFor:field workspace:self.workspace details:details]];
            break;
        }
        default:
            NSBeep();
            return;
    }
    self.referencePicker = [[UDReferencePicker alloc] initWithTitle:title names:names details:details
                                                             current:[self argumentField:n].stringValue];
    [self.referencePicker beginSheetForWindow:sheetWindow target:self action:@selector(_argumentPicked:)];
}

- (void)_argumentPicked:(UDReferencePicker *)picker {
    NSTextField *field = [self argumentField:self.pickedRow];
    if (picker.chosenName == nil || field == nil) return;
    field.stringValue = picker.chosenName;
    [self argumentEdited:field];
}

- (void)_colorPicked:(NSColorPanel *)panel {
    NSTextField *field = [self argumentField:self.pickedRow];
    if (field == nil || self.command == nil) return;
    NSColor *color = [panel.color colorUsingColorSpace:[NSColorSpace genericRGBColorSpace]];
    if (color == nil) return;
    NSArray<NSString *> *words = [field.stringValue componentsSeparatedByString:@" "];
    NSString *alpha = words.count > 3 && words[3].length ? words[3] : @"1";
    field.stringValue = [NSString stringWithFormat:@"%g %g %g %@", round(color.redComponent * 1000) / 1000,
                         round(color.greenComponent * 1000) / 1000, round(color.blueComponent * 1000) / 1000, alpha];
    [self argumentEdited:field];
}

@end
