/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuEditorViewController.m
 */

#import "UDMenuEditorViewController.h"
#import "UDMenuPlayer.h"
#import "UDMenuView.h"
#import "UDMenuCanvas.h"
#import "UDMenuDisplay.h"
#import "UDMenuEditing.h"
#import "UDMenuDefs.h"
#import "UDInspectorViews.h"
#import "UDMenuScriptCommands.h"
#import "UDReferencePicker.h"
#import "UDWorkspaceItem.h"
#import "UDTextFileDocument.h"
#import <UDCodeKit/UDDiagnosticStore.h>
#import <objc/runtime.h>

static UDDiagnosticSource const UDMenuParseSource = @"menu";

/// What an Undo of a keyword's edit does: the keyword of the window at the
/// path made the value again (NSNull: taken out again).
static NSString *const UDChangePath = @"path";
static NSString *const UDChangeKeyword = @"keyword";
static NSString *const UDChangeValue = @"value";
static NSString *const UDChangeName = @"name";

/// What an Undo of an item's removal does: its lines (as the text had
/// them) put back where they were, read, made the menu's item at the index.
static NSString *const UDItemMenuPath = @"menu";
static NSString *const UDItemIndex = @"index";
static NSString *const UDItemLocation = @"location";
static NSString *const UDItemText = @"text";
static NSString *const UDItemKeywordOffset = @"keywordOffset";

/// A keyword's index in @a keywords, case ignored.
static NSUInteger UDIndexOfKeyword(NSArray<NSString *> *keywords, NSString *keyword) {
    if (keyword.length == 0) return NSNotFound;
    for (NSUInteger i = 0; i < keywords.count; i++) {
        if ([keywords[i] caseInsensitiveCompare:keyword] == NSOrderedSame) return i;
    }
    return NSNotFound;
}

/// A word of a value as a number: 0 where it is none (a macro's name).
static double UDNumberOfWord(NSString *word) {
    return word.doubleValue;
}

/// A pop-up's item standing for a word as the file has it, not one of its own.
static const NSInteger UDValueAsWritten = -1000;

/// Whether @a word is an integer, all of it.
static BOOL UDIsInteger(NSString *word) {
    NSScanner *scanner = [NSScanner scannerWithString:word];
    NSInteger value = 0;
    return [scanner scanInteger:&value] && scanner.isAtEnd;
}

/// Whether @a text is a number as the game's atof would read all of.
static BOOL UDIsNumber(NSString *text) {
    NSScanner *scanner = [NSScanner scannerWithString:text];
    double value = 0;
    return [scanner scanDouble:&value] && scanner.isAtEnd;
}

/// @a value for each of @a windows.
static NSArray *UDSame(id value, NSUInteger count) {
    NSMutableArray *values = [NSMutableArray array];
    for (NSUInteger i = 0; i < count; i++) [values addObject:value ?: [NSNull null]];
    return values;
}

@interface UDMenuEditorViewController ()
@property (nonatomic, strong, readwrite, nullable) UDMenuPlayer *player;
@property (nonatomic, strong, readwrite) UDMenuCanvas *canvas;
/// The time the status last showed (in tenths of a second).
@property (nonatomic) int statusTenths;
/// Whether the clock ran before Design stopped it.
@property (nonatomic) BOOL playingBeforeDesign;
/// Whether the outline's choice is being made as the canvas's is (not the
/// user's choice).
@property (nonatomic) BOOL syncingOutline;
/// The menus closed in the outline by hand, by name.
@property (nonatomic, strong) NSMutableSet<NSString *> *collapsedMenus;
/// The Item's lists as the first chosen item has them, by their row's
/// keyName: the keyword written (enableCvar … hideCvar, cvarStrList or
/// cvarFloatList; absent: none), its values (a choice's: name, value).
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *listKeywords;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableArray *> *listValues;
@property (nonatomic, strong, readwrite, nullable) UDReferencePicker *cvarPicker;
@property (nonatomic, weak, nullable) UDInspectorValueField *pickingField;
@end

@implementation UDMenuEditorViewController {
    NSArray<UDEditorPane *> *_panes;
    NSArray<UDEditorPane *> *_navigatorPanes;
}

- (NSString *)viewerNibName {
    return @"UDMenuViewerView";
}

- (void)viewerDidLoad {
    self.collapsedMenus = [NSMutableSet set];
    self.listKeywords = [NSMutableDictionary dictionary];
    self.listValues = [NSMutableDictionary dictionary];
    self.scriptsController.editor = self;
    self.scriptsController.workspace = self.workspace;
    self.canvas = [[UDMenuCanvas alloc] init];
    self.canvas.target = self;
    self.canvas.action = @selector(canvasDidEdit:);
    self.canvas.selectionAction = @selector(canvasSelectionDidChange:);
    self.player = [[UDMenuPlayer alloc] initWithWorkspace:self.workspace];
    self.player.target = self;
    self.player.action = @selector(playerDidDrawFrame:);
    self.menuView.player = self.player;
    self.menuView.designTarget = self;
    self.menuView.designMenu = self.designMenu;
}

- (NSView *)viewerFirstResponder {
    return self.menuView;
}

/// The menus read from @a text and run, the menu open before opened again;
/// the pop-up, the Issues; the canvas on the open menu, what was selected
/// selected again where it still is.
- (void)readText:(NSString *)text {
    NSArray<NSArray<NSNumber *> *> *selected = [self _selectedPaths];
    UDMenuPlayer *player = self.player;
    // the text always: the canvas's edits are of its characters
    [player loadText:text path:self.item.path menu:player.openMenuName];
    self.scriptsController.display = player.display;

    [self _showMenuNames];
    [self _showAddableTypes];
    self.statusTenths = -1;
    [self _showStatus];

    [self setIssues:player.diagnostics source:UDMenuParseSource];

    [self _designOpenMenu];
    NSMutableArray<UDMenuWindow *> *reselected = [NSMutableArray array];
    for (NSArray<NSNumber *> *path in selected) {
        UDMenuWindow *window = [player.display windowAtPath:path ofFile:self.item.path];
        if (window) [reselected addObject:window];
    }
    [self.canvas select:reselected];
    [self _showSelection];
}

/// The canvas on the menu open (the HUD's first, where none is opened).
- (void)_designOpenMenu {
    UDMenuDisplay *display = self.player.display;
    NSString *name = self.player.openMenuName;
    UDMenu *menu = name ? [display menuNamed:name] : [display menusOfFile:self.item.path].firstObject;
    self.canvas.menu = menu;
}

- (NSArray<NSArray<NSNumber *> *> *)_selectedPaths {
    NSMutableArray *paths = [NSMutableArray array];
    for (UDMenuWindow *window in self.canvas.selection) {
        NSArray<NSNumber *> *path = [self.player.display pathOfWindow:window];
        if (path) [paths addObject:path];
    }
    return paths;
}

/// The list the menus came from, the time (a tenth of a second at a time).
- (void)_showStatus {
    UDMenuPlayer *player = self.player;
    int tenths = player.time / 100;
    if (tenths == self.statusTenths) return;
    self.statusTenths = tenths;
    NSString *list = player.listFile ?: @"no menu list";
    self.statusField.stringValue = [NSString stringWithFormat:@"%@ · %d.%d s", list, tenths / 10, tenths % 10];
}

- (void)playerDidDrawFrame:(id)sender {
    [self.menuView showFrame];
    [self _showStatus];
}

/// A frame drawn now, the clock where it is (it may be stopped).
- (void)_redraw {
    [self.player renderFrameAt:self.player.time];
}

#pragma mark - Actions

- (IBAction)chooseMenu:(id)sender {
    NSString *name = self.menuPopUp.titleOfSelectedItem;
    if (name.length == 0) return;
    [self.player openMenuNamed:name];
    [self _designOpenMenu];
    [self _showSelection];
    [self _redraw];
}

- (IBAction)restart:(id)sender {
    [self.player restart];
    [self _designOpenMenu];
    // its windows read again: the old ones chosen no more
    [self.canvas select:@[]];
    [self _showSelection];
    self.statusTenths = -1;
    [self _showStatus];
}

- (IBAction)togglePlaying:(id)sender {
    self.player.playing = !self.player.playing;
    [self _showPlaying];
}

- (void)_showPlaying {
    self.playButton.title = self.player.playing ? @"Pause" : @"Run";
}

- (IBAction)changeMode:(id)sender {
    self.designing = self.modeControl.selectedSegment == 1;
}

- (void)setDesigning:(BOOL)designing {
    if (designing == _designing) return;
    _designing = designing;
    [self.modeControl setSelectedSegment:designing ? 1 : 0];
    UDMenuPlayer *player = self.player;
    if (designing) {
        self.playingBeforeDesign = player.playing;
        player.playing = NO;
        [self _designOpenMenu];
        self.menuView.canvas = self.canvas;
    } else {
        [self.canvas select:@[]];
        self.menuView.canvas = nil;
        player.playing = self.playingBeforeDesign;
    }
    self.playButton.enabled = !designing;
    player.drawsCursor = !designing;
    [self _showPlaying];
    [self _redraw];
    if (designing) [self showInspectorPaneTitled:@"Item"];
}

#pragma mark - The canvas

- (void)canvasSelectionDidChange:(id)sender {
    if (self.syncingOutline) return;
    self.menuProblemField.stringValue = @"";
    self.itemProblemField.stringValue = @"";
    [self _showSelection];
}

/// A drag or a nudge: each window it changed written its "rect", one edit.
- (void)canvasDidEdit:(id)sender {
    UDMenuCanvas *canvas = self.canvas;
    NSString *name = canvas.changeSized ? @"Size" : @"Move";
    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager beginUndoGrouping];
    for (UDMenuWindow *window in canvas.changedWindows) {
        UDMenuRect r = window.keywordRect;
        NSString *value = [NSString stringWithFormat:@"%@ %@ %@ %@", UDNumberText(r.x), UDNumberText(r.y),
                           UDNumberText(r.w), UDNumberText(r.h)];
        [self setKeyword:@"rect" value:value ofWindow:window named:name problem:NULL];
    }
    [undoManager endUndoGrouping];
    [undoManager setActionName:name];
    [self _showSelection];
    [self _redraw];
}

#pragma mark - Keyword edits

- (BOOL)setKeyword:(NSString *)keyword value:(NSString *)value ofWindow:(UDMenuWindow *)window
             named:(NSString *)name problem:(NSString **)problem {
    NSArray<NSNumber *> *path = [self.player.display pathOfWindow:window];
    if (path == nil) return NO;
    return [self _setKeyword:keyword value:value path:path named:name problem:problem];
}

/// The keyword's edit made in the text, the places recorded of the file's
/// windows moved with it, the text the player's from now on.
- (void)_applyEdit:(UDTextEdit *)edit {
    [self applyTextEdit:edit];
    [self.player.display followEdit:edit ofFile:self.item.path];
    [self.player keepText:self.currentText];
}

- (BOOL)_setKeyword:(NSString *)keyword value:(NSString *)value path:(NSArray<NSNumber *> *)path
              named:(NSString *)name problem:(NSString **)problem {
    UDMenuDisplay *display = self.player.display;
    UDMenuWindow *window = [display windowAtPath:path ofFile:self.item.path];
    if (window == nil) return NO;
    NSData *text = UDLatin1Data(self.currentText);
    UDMenuKeyword *record = [window keywordNamed:keyword];
    NSString *before = record ? [record valueInText:text] : nil;
    if ((value == nil && before == nil) || (value && before && [value isEqualToString:before])) {
        return YES;     // as it is
    }

    if (value) {
        UDTextEdit *edit = [window editSettingKeyword:keyword value:value inText:text];
        NSData *after = [edit applyTo:text];
        if (![window canReadEdit:edit inText:after display:display problem:problem]) return NO;
        [self _applyEdit:edit];
        [window readEdit:edit inText:after display:display];
    } else {
        UDTextEdit *edit = [window editRemovingKeyword:keyword inText:text];
        if (edit == nil) return YES;
        NSData *after = [edit applyTo:text];
        [self _applyEdit:edit];
        UDMenuWindow *reread = [display rereadWindow:window fromText:after];
        if (reread) {
            [self.canvas replace:window with:reread];
            if (window == (UDMenuWindow *)self.canvas.menu) self.canvas.menu = (UDMenu *)reread;
        }
    }

    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager registerUndoWithTarget:self selector:@selector(_undoKeywordEdit:)
                                 object:@{ UDChangePath: path, UDChangeKeyword: keyword,
                                           UDChangeValue: before ?: (id)[NSNull null], UDChangeName: name }];
    [undoManager setActionName:name];
    [self _redraw];
    return YES;
}

/// A keyword's edit undone (or redone): its value before back.
- (void)_undoKeywordEdit:(NSDictionary *)change {
    id value = change[UDChangeValue];
    [self _setKeyword:change[UDChangeKeyword] value:value == [NSNull null] ? nil : value
                 path:change[UDChangePath] named:change[UDChangeName] problem:NULL];
    [self _showSelection];
}

#pragma mark - Items

- (NSPasteboard *)pasteboard {
    if (_pasteboard == nil) _pasteboard = [NSPasteboard generalPasteboard];
    return _pasteboard;
}

/// The selected items (not the menu), in their menu's order.
- (NSArray<UDMenuItem *> *)_selectedItems {
    UDMenu *menu = self.canvas.menu;
    NSMutableArray<UDMenuItem *> *items = [NSMutableArray array];
    for (UDMenuItem *item in menu.items) {
        if ([self.canvas.selection indexOfObjectIdenticalTo:item] != NSNotFound) [items addObject:item];
    }
    return items;
}

- (BOOL)validateDesignAction:(SEL)action {
    if (!self.designing || self.canvas.menu == nil) return NO;
    if (sel_isEqual(action, @selector(newItem:))) return YES;
    if (sel_isEqual(action, @selector(pasteItems:))) {
        return [self.pasteboard stringForType:NSPasteboardTypeString].length > 0;
    }
    if (sel_isEqual(action, @selector(cutItems:)) || sel_isEqual(action, @selector(copyItems:))
        || sel_isEqual(action, @selector(deleteItems:))) {
        return [self _selectedItems].count > 0;
    }
    return NO;
}

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem {
    SEL action = menuItem.action;
    if (sel_isEqual(action, @selector(newItem:)) || sel_isEqual(action, @selector(cutItems:))
        || sel_isEqual(action, @selector(copyItems:)) || sel_isEqual(action, @selector(pasteItems:))
        || sel_isEqual(action, @selector(deleteItems:))) {
        return [self validateDesignAction:action];
    }
    return [super validateMenuItem:menuItem];
}

- (IBAction)newItem:(id)sender {
    UDMenu *menu = self.canvas.menu;
    if (!self.designing || menu == nil) return;
    if (![self _addItemsText:[menu textOfNewItem] named:@"New Item"]) NSBeep();
}

- (IBAction)copyItems:(id)sender {
    NSData *text = UDLatin1Data(self.currentText);
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    for (UDMenuItem *item in [self _selectedItems]) {
        NSString *own = [item textIn:text];
        if (own) [texts addObject:own];
    }
    if (texts.count == 0) {
        NSBeep();
        return;
    }
    NSPasteboard *pasteboard = self.pasteboard;
    [pasteboard declareTypes:@[NSPasteboardTypeString] owner:nil];
    [pasteboard setString:[texts componentsJoinedByString:@"\n"] forType:NSPasteboardTypeString];
}

- (IBAction)cutItems:(id)sender {
    if ([self _selectedItems].count == 0) {
        NSBeep();
        return;
    }
    [self copyItems:sender];
    [self _removeItems:[self _selectedItems] named:@"Cut"];
}

- (IBAction)pasteItems:(id)sender {
    NSString *string = [self.pasteboard stringForType:NSPasteboardTypeString];
    if (!self.designing || self.canvas.menu == nil || string.length == 0
        || ![self _addItemsText:string named:@"Paste"]) {
        NSBeep();
    }
}

- (IBAction)deleteItems:(id)sender {
    NSArray<UDMenuItem *> *items = [self _selectedItems];
    if (items.count == 0) {
        NSBeep();
        return;
    }
    [self _removeItems:items named:@"Delete"];
}

/// @a itemText ("itemDef { … }", one or more) added after the open menu's
/// last item, one edit named @a name, the items selected; NO, nothing
/// changed, where it does not read as items (Menu_Parse's itemDefs).
- (BOOL)_addItemsText:(NSString *)itemText named:(NSString *)name {
    UDMenuDisplay *display = self.player.display;
    UDMenu *menu = self.canvas.menu;
    NSArray<NSNumber *> *menuPath = [display pathOfWindow:menu];
    if (menuPath == nil) return NO;
    NSData *text = UDLatin1Data(self.currentText);
    UDTextEdit *edit = [menu editAddingItemText:itemText inText:text];
    NSData *after = [edit applyTo:text];
    NSArray<UDMenuItem *> *items = [display itemsOfEdit:edit inText:after menu:menu];
    if (items == nil) return NO;

    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager beginUndoGrouping];
    [self _applyEdit:edit];
    NSUInteger index = menu.items.count;
    for (UDMenuItem *item in items) {
        [display insertItem:item intoMenu:menu atIndex:index];
        [undoManager registerUndoWithTarget:self selector:@selector(_undoAddingItem:)
                                     object:@{ UDChangePath: [menuPath arrayByAddingObject:@(index)], UDChangeName: name }];
        index++;
    }
    [undoManager endUndoGrouping];
    [undoManager setActionName:name];
    [self.canvas select:items];
    [self _showSelection];
    [self _redraw];
    return YES;
}

/// @a items taken out of the text and their menu, one edit named @a name.
- (void)_removeItems:(NSArray<UDMenuItem *> *)items named:(NSString *)name {
    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager beginUndoGrouping];
    // the last first: the places of those before it stay as recorded
    for (UDMenuItem *item in items.reverseObjectEnumerator) {
        NSArray<NSNumber *> *path = [self.player.display pathOfWindow:item];
        if (path) [self _removeItemAtPath:path named:name];
    }
    [undoManager endUndoGrouping];
    [undoManager setActionName:name];
    [self _showSelection];
    [self _redraw];
}

/// The item at @a path taken out, its Undo registered (its lines back).
- (void)_removeItemAtPath:(NSArray<NSNumber *> *)path named:(NSString *)name {
    UDMenuDisplay *display = self.player.display;
    UDMenuWindow *window = [display windowAtPath:path ofFile:self.item.path];
    if (![window isKindOfClass:[UDMenuItem class]]) return;
    UDMenuItem *item = (UDMenuItem *)window;
    NSData *text = UDLatin1Data(self.currentText);
    UDTextEdit *edit = [item editRemovingInText:text];
    if (edit == nil) return;
    NSString *lines = [[NSString alloc] initWithData:[text subdataWithRange:edit.range] encoding:NSISOLatin1StringEncoding] ?: @"";
    NSDictionary *change = @{
        UDItemMenuPath: [path subarrayWithRange:NSMakeRange(0, path.count - 1)],
        UDItemIndex: path.lastObject,
        UDItemLocation: @(edit.range.location),
        UDItemText: lines,
        UDItemKeywordOffset: @(item.sourceRange.location - edit.range.location),
        UDChangeName: name,
    };

    // out of its menu first: its record found where the text still has it
    [display removeItem:item];
    [self _applyEdit:edit];
    NSMutableArray<UDMenuWindow *> *selection = [self.canvas.selection mutableCopy];
    [selection removeObjectIdenticalTo:item];
    [self.canvas select:selection];

    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager registerUndoWithTarget:self selector:@selector(_undoRemovingItem:) object:change];
    [undoManager setActionName:name];
}

/// An item's adding undone (or its removal redone): taken out again.
- (void)_undoAddingItem:(NSDictionary *)change {
    [self _removeItemAtPath:change[UDChangePath] named:change[UDChangeName]];
    [self _showSelection];
    [self _redraw];
}

/// An item's removal undone: its lines back where they were, read, the
/// menu's item again where it was, selected.
- (void)_undoRemovingItem:(NSDictionary *)change {
    UDMenuDisplay *display = self.player.display;
    NSArray<NSNumber *> *menuPath = change[UDItemMenuPath];
    UDMenuWindow *window = [display windowAtPath:menuPath ofFile:self.item.path];
    if (![window isKindOfClass:[UDMenu class]]) return;
    UDMenu *menu = (UDMenu *)window;
    NSUInteger location = [change[UDItemLocation] unsignedIntegerValue];
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(location, 0) replacement:change[UDItemText]
                                                    tokenStart:location + [change[UDItemKeywordOffset] unsignedIntegerValue]];
    NSData *after = [edit applyTo:UDLatin1Data(self.currentText)];
    NSArray<UDMenuItem *> *items = [display itemsOfEdit:edit inText:after menu:menu];
    if (items.count != 1) return;
    [self _applyEdit:edit];
    NSUInteger index = [change[UDItemIndex] unsignedIntegerValue];
    [display insertItem:items[0] intoMenu:menu atIndex:index];

    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager registerUndoWithTarget:self selector:@selector(_undoAddingItem:)
                                 object:@{ UDChangePath: [menuPath arrayByAddingObject:@(index)], UDChangeName: change[UDChangeName] }];
    [undoManager setActionName:change[UDChangeName]];
    if (menu == self.canvas.menu) [self.canvas select:[self.canvas.selection arrayByAddingObject:items[0]]];
    [self _showSelection];
    [self _redraw];
}

#pragma mark - Menus and items added, taken out (the outline's + and -)

/// The + pull-down's types: the dialect's, after "Menu" and its separator.
- (void)_showAddableTypes {
    NSPopUpButton *popUp = self.addWindowPopUp;
    if (popUp == nil) return;
    while (popUp.numberOfItems > 3) [popUp removeItemAtIndex:3];
    UDMenuDialect *dialect = self.player.display.dialect;
    for (int type = 0; type <= ITEM_TYPE_VALIDFILEFIELD; type++) {
        NSString *name = [dialect nameOfItemType:type];
        if (name == nil) continue;
        NSString *title = [name hasPrefix:@"ITEM_TYPE_"] ? [name substringFromIndex:10] : name;
        [popUp addItemWithTitle:[NSString stringWithFormat:@"%@ Item", title.lowercaseString.capitalizedString]];
        popUp.lastItem.tag = type;
    }
}

/// The menu pop-up as the file's menus are, the open one chosen.
- (void)_showMenuNames {
    NSPopUpButton *popUp = self.menuPopUp;
    [popUp removeAllItems];
    [popUp addItemsWithTitles:self.player.menuNames];
    popUp.enabled = self.player.openMenuName != nil;
    if (self.player.openMenuName) [popUp selectItemWithTitle:self.player.openMenuName];
}

/// @a menu opened, designed, chosen.
- (void)_openAndChoose:(nullable UDMenu *)menu {
    if (menu.windowName.length) [self.player openMenuNamed:menu.windowName];
    [self _showMenuNames];
    [self _designOpenMenu];
    if (!self.designing) self.designing = YES;
    [self.canvas select:menu ? @[menu] : @[]];
    [self _showSelection];
    [self _redraw];
}

- (IBAction)addWindow:(id)sender {
    NSInteger tag = self.addWindowPopUp.selectedItem.tag;
    if ([sender isKindOfClass:[NSMenuItem class]]) tag = [(NSMenuItem *)sender tag];
    if (self.player.display == nil || self.item.path == nil) {
        NSBeep();
        return;
    }
    if (tag < 0) {
        if (![self _addMenu]) NSBeep();
        return;
    }
    if (!self.designing) self.designing = YES;
    UDMenu *menu = self.canvas.menu;
    if (menu == nil || ![self _addItemsText:[self _textOfNewItemOfType:(int)tag in:menu] named:@"New Item"]) NSBeep();
}

/// A new item of @a type for @a menu, its type written as the game reads
/// it: its name where the game reads names, or where the file defines it
/// (menudef.h, the precompiler's), else its number.
- (NSString *)_textOfNewItemOfType:(int)type in:(UDMenu *)menu {
    UDMenuDisplay *display = self.player.display;
    UDMenuDialect *dialect = display.dialect;
    NSString *name = [dialect nameOfItemType:type];
    NSString *number = [NSString stringWithFormat:@"%d", type];
    if (name == nil) return [menu textOfNewItemOfType:type word:number];
    NSString *named = [menu textOfNewItemOfType:type word:name];
    if ([dialect readsValueByNameOfKeyword:@"type"]) return named;
    if (dialect.readsWithPrecompiler) {
        NSData *text = UDLatin1Data(self.currentText);
        UDTextEdit *edit = [menu editAddingItemText:named inText:text];
        NSArray<UDMenuItem *> *items = [display itemsOfEdit:edit inText:[edit applyTo:text] menu:menu];
        if (items.count == 1 && items[0].itemType == type) return named;
    }
    return [menu textOfNewItemOfType:type word:number];
}

/// A new menu after the file's last, one edit, opened and chosen; NO,
/// nothing changed, where it does not read (or the display has its most).
- (BOOL)_addMenu {
    UDMenuDisplay *display = self.player.display;
    NSString *file = self.item.path;
    NSData *text = UDLatin1Data(self.currentText);
    UDTextEdit *edit = [display editAddingMenuText:[display textOfNewMenu] toFile:file inText:text];
    UDMenu *menu = [display menuOfEdit:edit inText:[edit applyTo:text] file:file];
    if (menu == nil) return NO;
    NSUInteger index = [display menusOfFile:file].count;
    NSUndoManager *undoManager = self.document.undoManager;
    [self _applyEdit:edit];
    [display insertMenu:menu atIndex:index ofFile:file];
    [self.player keepText:self.currentText];
    [undoManager registerUndoWithTarget:self selector:@selector(_undoAddingMenu:)
                                 object:@{ UDChangePath: @[@(index)], UDChangeName: @"New Menu" }];
    [undoManager setActionName:@"New Menu"];
    [self _openAndChoose:menu];
    return YES;
}

- (IBAction)removeWindows:(id)sender {
    NSOutlineView *outline = self.menusOutline;
    NSMutableArray<UDMenu *> *menus = [NSMutableArray array];
    NSMutableArray<UDMenuItem *> *items = [NSMutableArray array];
    NSIndexSet *rows = outline.selectedRowIndexes;
    for (NSUInteger row = rows.firstIndex; row != NSNotFound; row = [rows indexGreaterThanIndex:row]) {
        id window = [outline itemAtRow:(NSInteger)row];
        if ([window isKindOfClass:[UDMenu class]]) [menus addObject:window];
        else if ([window isKindOfClass:[UDMenuItem class]]) [items addObject:window];
    }
    // an item goes with its menu
    for (UDMenuItem *item in [items copy]) {
        if ([menus indexOfObjectIdenticalTo:item.menu] != NSNotFound) [items removeObjectIdenticalTo:item];
    }
    if (menus.count == 0 && items.count == 0) {
        NSBeep();
        return;
    }
    NSString *name = menus.count == 1 && items.count == 0 ? @"Delete Menu" : @"Delete";
    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager beginUndoGrouping];
    if (items.count) [self _removeItems:items named:name];
    // the last first: the places of those before it stay as recorded
    NSArray<UDMenu *> *ofFile = [self _menus];
    for (UDMenu *menu in ofFile.reverseObjectEnumerator) {
        if ([menus indexOfObjectIdenticalTo:menu] == NSNotFound) continue;
        NSArray<NSNumber *> *path = [self.player.display pathOfWindow:menu];
        if (path) [self _removeMenuAtPath:path named:name];
    }
    [undoManager endUndoGrouping];
    [undoManager setActionName:name];
    if (menus.count) [self _openAndChoose:nil];
}

/// The menu at @a path taken out (its lines, its items), its Undo
/// registered (its lines back); another opened where it was open.
- (void)_removeMenuAtPath:(NSArray<NSNumber *> *)path named:(NSString *)name {
    UDMenuDisplay *display = self.player.display;
    UDMenuWindow *window = [display windowAtPath:path ofFile:self.item.path];
    if (![window isKindOfClass:[UDMenu class]]) return;
    UDMenu *menu = (UDMenu *)window;
    NSData *text = UDLatin1Data(self.currentText);
    UDTextEdit *edit = [menu editRemovingInText:text];
    if (edit == nil) return;
    NSString *lines = [[NSString alloc] initWithData:[text subdataWithRange:edit.range] encoding:NSISOLatin1StringEncoding] ?: @"";
    NSDictionary *change = @{
        UDItemIndex: path.firstObject,
        UDItemLocation: @(edit.range.location),
        UDItemText: lines,
        UDItemKeywordOffset: @(menu.sourceRange.location - edit.range.location),
        UDChangeName: name,
    };
    BOOL wasOpen = menu == self.canvas.menu;
    [display removeMenu:menu];
    [self _applyEdit:edit];
    if (wasOpen) {
        NSString *other = [self _menus].firstObject.windowName;
        if (other.length) [self.player openMenuNamed:other];
        [self _designOpenMenu];
    }
    NSMutableArray<UDMenuWindow *> *selection = [NSMutableArray array];
    for (UDMenuWindow *chosen in self.canvas.selection) {
        UDMenu *of = [chosen isKindOfClass:[UDMenu class]] ? (UDMenu *)chosen : [(UDMenuItem *)chosen menu];
        if (of != menu) [selection addObject:chosen];
    }
    [self.canvas select:selection];
    [self.document.undoManager registerUndoWithTarget:self selector:@selector(_undoRemovingMenu:) object:change];
}

/// A menu's adding undone (or its removal redone): taken out again.
- (void)_undoAddingMenu:(NSDictionary *)change {
    [self _removeMenuAtPath:change[UDChangePath] named:change[UDChangeName]];
    [self.document.undoManager setActionName:change[UDChangeName]];
    [self _openAndChoose:nil];
}

/// A menu's removal undone: its lines back where they were, read, the
/// file's menu again where it was, opened and chosen.
- (void)_undoRemovingMenu:(NSDictionary *)change {
    UDMenuDisplay *display = self.player.display;
    NSString *file = self.item.path;
    NSUInteger location = [change[UDItemLocation] unsignedIntegerValue];
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(location, 0) replacement:change[UDItemText]
                                                    tokenStart:location + [change[UDItemKeywordOffset] unsignedIntegerValue]];
    UDMenu *menu = [display menuOfEdit:edit inText:[edit applyTo:UDLatin1Data(self.currentText)] file:file];
    if (menu == nil) return;
    NSUInteger index = [change[UDItemIndex] unsignedIntegerValue];
    [self _applyEdit:edit];
    [display insertMenu:menu atIndex:index ofFile:file];
    [self.player keepText:self.currentText];
    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager registerUndoWithTarget:self selector:@selector(_undoAddingMenu:)
                                 object:@{ UDChangePath: @[@(index)], UDChangeName: change[UDChangeName] }];
    [undoManager setActionName:change[UDChangeName]];
    [self _openAndChoose:menu];
}

#pragma mark - The navigator

- (NSArray<UDEditorPane *> *)navigatorPanes {
    if (self.menusView == nil) return @[];
    if (_navigatorPanes == nil) {
        _navigatorPanes = @[
            [UDEditorPane paneWithTitle:@"Menus" letters:@"M" red:0.35 green:0.60 blue:0.55 view:self.menusView],
        ];
    }
    return _navigatorPanes;
}

/// The file's menus.
- (NSArray<UDMenu *> *)_menus {
    if (self.player.display == nil || self.item.path == nil) return @[];
    return [self.player.display menusOfFile:self.item.path];
}

/// The outline again: its menus open but those closed by hand, the chosen
/// windows' rows chosen.
- (void)_reloadOutline {
    NSOutlineView *outline = self.menusOutline;
    if (outline == nil) return;
    self.syncingOutline = YES;
    [outline reloadData];
    for (UDMenu *menu in [self _menus]) {
        NSString *name = menu.windowName ?: @"";
        if (![self.collapsedMenus containsObject:name]) [outline expandItem:menu];
    }
    self.syncingOutline = NO;
    [self _showOutlineSelection];
}

/// The canvas's chosen windows' rows chosen, the first shown.
- (void)_showOutlineSelection {
    NSOutlineView *outline = self.menusOutline;
    if (outline == nil) return;
    self.syncingOutline = YES;
    NSMutableIndexSet *rows = [NSMutableIndexSet indexSet];
    for (UDMenuWindow *window in self.canvas.selection) {
        if ([window isKindOfClass:[UDMenuItem class]]) [outline expandItem:[(UDMenuItem *)window menu]];
        NSInteger row = [outline rowForItem:window];
        if (row >= 0) [rows addIndex:(NSUInteger)row];
    }
    [outline selectRowIndexes:rows byExtendingSelection:NO];
    if (rows.count > 0) [outline scrollRowToVisible:(NSInteger)rows.firstIndex];
    self.removeWindowButton.enabled = rows.count > 0;
    self.syncingOutline = NO;
}

- (NSInteger)outlineView:(NSOutlineView *)outlineView numberOfChildrenOfItem:(id)item {
    if (item == nil) return (NSInteger)[self _menus].count;
    if ([item isKindOfClass:[UDMenu class]]) return (NSInteger)[(UDMenu *)item items].count;
    return 0;
}

- (id)outlineView:(NSOutlineView *)outlineView child:(NSInteger)index ofItem:(id)item {
    NSArray *children = item == nil ? [self _menus] : [(UDMenu *)item items];
    return children[(NSUInteger)index];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView isItemExpandable:(id)item {
    return [item isKindOfClass:[UDMenu class]] && [(UDMenu *)item items].count > 0;
}

/// An item's short type: "button" for ITEM_TYPE_BUTTON.
- (NSString *)_shortTypeOf:(UDMenuItem *)item {
    NSString *name = [self.player.display.dialect nameOfItemType:item.itemType];
    if (name == nil) return [NSString stringWithFormat:@"%d", item.itemType];
    return [name hasPrefix:@"ITEM_TYPE_"] ? [name substringFromIndex:10].lowercaseString : name;
}

- (id)outlineView:(NSOutlineView *)outlineView objectValueForTableColumn:(NSTableColumn *)column byItem:(id)item {
    BOOL isType = [column.identifier isEqualToString:@"type"];
    if ([item isKindOfClass:[UDMenu class]]) {
        UDMenu *menu = item;
        if (isType) return menu == self.canvas.menu ? @"menu, open" : @"menu";
        return menu.windowName.length ? menu.windowName : @"(no name)";
    }
    UDMenuItem *menuItem = item;
    if (isType) return [self _shortTypeOf:menuItem];
    if (menuItem.windowName.length) return menuItem.windowName;
    if (menuItem.itemText.length) return [NSString stringWithFormat:@"“%@”", menuItem.itemText];
    NSUInteger index = [menuItem.menu.items indexOfObjectIdenticalTo:menuItem];
    return [NSString stringWithFormat:@"itemDef %lu", (unsigned long)index + 1];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView shouldEditTableColumn:(NSTableColumn *)column item:(id)item {
    return NO;
}

- (void)outlineViewItemDidExpand:(NSNotification *)notification {
    if (self.syncingOutline) return;
    UDMenu *menu = notification.userInfo[@"NSObject"];
    if ([menu isKindOfClass:[UDMenu class]]) [self.collapsedMenus removeObject:menu.windowName ?: @""];
}

- (void)outlineViewItemDidCollapse:(NSNotification *)notification {
    if (self.syncingOutline) return;
    UDMenu *menu = notification.userInfo[@"NSObject"];
    if ([menu isKindOfClass:[UDMenu class]]) [self.collapsedMenus addObject:menu.windowName ?: @""];
}

/// Rows chosen: their windows chosen on the canvas, in Design; the menu of
/// the first opened where another is open (its windows alone chosen).
- (void)outlineViewSelectionDidChange:(NSNotification *)notification {
    if (self.syncingOutline) return;
    NSOutlineView *outline = self.menusOutline;
    NSMutableArray<UDMenuWindow *> *chosen = [NSMutableArray array];
    NSIndexSet *rows = outline.selectedRowIndexes;
    for (NSUInteger row = rows.firstIndex; row != NSNotFound; row = [rows indexGreaterThanIndex:row]) {
        id window = [outline itemAtRow:(NSInteger)row];
        if (window) [chosen addObject:window];
    }
    if (chosen.count == 0) {
        if (self.designing) [self.canvas select:@[]];
        [self _showSelection];
        return;
    }
    UDMenuWindow *first = chosen.firstObject;
    UDMenu *menu = [first isKindOfClass:[UDMenu class]] ? (UDMenu *)first : [(UDMenuItem *)first menu];
    if (menu != self.canvas.menu && menu.windowName.length) {
        [self.player openMenuNamed:menu.windowName];
        [self.menuPopUp selectItemWithTitle:menu.windowName];
        [self _designOpenMenu];
    }
    if (!self.designing) self.designing = YES;
    NSMutableArray<UDMenuWindow *> *selection = [NSMutableArray array];
    for (UDMenuWindow *window in chosen) {
        UDMenu *of = [window isKindOfClass:[UDMenu class]] ? (UDMenu *)window : [(UDMenuItem *)window menu];
        if (of == self.canvas.menu) [selection addObject:window];
    }
    self.syncingOutline = YES;
    [self.canvas select:selection];
    self.syncingOutline = NO;
    [self _showSelection];
    [self _redraw];
}

#pragma mark - The inspector

- (NSArray<UDEditorPane *> *)inspectorPanes {
    if (self.menuInspectorView == nil) return @[];
    if (_panes == nil) {
        _panes = @[
            [UDEditorPane paneWithTitle:@"Menu" letters:@"Me" red:0.42 green:0.58 blue:0.40 view:self.menuInspectorView],
            [UDEditorPane paneWithTitle:@"Item" letters:@"It" red:0.62 green:0.42 blue:0.68 view:self.itemInspectorView],
            [UDEditorPane paneWithTitle:@"Scripts" letters:@"Sc" red:0.70 green:0.52 blue:0.30 view:self.scriptsInspectorView],
        ];
    }
    return _panes;
}

/// The chosen items, the first the one the Item pane shows.
- (NSArray<UDMenuItem *> *)_chosenItems {
    NSMutableArray<UDMenuItem *> *items = [NSMutableArray array];
    for (UDMenuWindow *window in self.canvas.selection) {
        if ([window isKindOfClass:[UDMenuItem class]]) [items addObject:(UDMenuItem *)window];
    }
    return items;
}

/// The windows an edit of a control of @a view's is of: the open menu (the
/// Menu pane's), or the chosen items (the Item pane's).
- (NSArray<UDMenuWindow *> *)_windowsOfView:(NSView *)view {
    if (self.menuColumn != nil && [view isDescendantOf:self.menuColumn]) {
        return self.canvas.menu ? @[ self.canvas.menu ] : @[];
    }
    return [self _chosenItems];
}

/// The value @a window's @a keyword has in the text; nil for none.
- (nullable NSString *)_valueOfKeyword:(NSString *)keyword ofWindow:(UDMenuWindow *)window {
    return [self _valueOfKeyword:keyword ofWindow:window inText:UDLatin1Data(self.currentText)];
}

- (NSString *)valueOfKeyword:(NSString *)keyword ofWindow:(UDMenuWindow *)window {
    return [self _valueOfKeyword:keyword ofWindow:window];
}

- (BOOL)scriptsController:(UDMenuScriptsController *)controller setKeyword:(NSString *)keyword value:(NSString *)value
                 ofWindow:(UDMenuWindow *)window named:(NSString *)name problem:(NSString **)problem {
    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager beginUndoGrouping];
    BOOL set = [self setKeyword:keyword value:value ofWindow:window named:name problem:problem];
    [undoManager endUndoGrouping];
    [undoManager setActionName:name];
    [self _showSelection];
    return set;
}

- (nullable NSString *)_valueOfKeyword:(NSString *)keyword ofWindow:(UDMenuWindow *)window inText:(NSData *)text {
    UDMenuKeyword *record = [window keywordNamed:keyword];
    return record ? [record valueInText:text] : nil;
}

/// The inspector and the outline as the canvas's choice is (the outline
/// read again: its windows' names, their items, may have changed).
- (void)_showSelection {
    [self _showInspector];
    [self _reloadOutline];
}

- (void)_showInspector {
    UDMenuDialect *dialect = self.player.display.dialect;
    UDMenu *menu = self.canvas.menu;
    self.noMenuField.hidden = menu != nil;
    self.menuScroll.hidden = menu == nil;
    if (menu) {
        self.menuTitleField.stringValue = menu.windowName.length
            ? [NSString stringWithFormat:@"Menu “%@”", menu.windowName] : @"Menu";
        NSUInteger count = menu.items.count;
        self.menuSummaryField.stringValue = [NSString stringWithFormat:@"%lu item%@; read as %@ reads it.",
                                             (unsigned long)count, count == 1 ? @"" : @"s", dialect.name ?: @"the game"];
        [self _showRowsIn:self.menuColumn of:menu typeName:nil];
    }

    NSArray<UDMenuItem *> *items = [self _chosenItems];
    UDMenuItem *item = items.firstObject;
    self.noItemField.hidden = item != nil;
    self.itemScroll.hidden = item == nil;
    if (item) {
        NSPopUpButton *types = self.itemTypePopUp;
        [types removeAllItems];
        for (int type = 0; type <= ITEM_TYPE_VALIDFILEFIELD; type++) {
            NSString *name = [dialect nameOfItemType:type];
            if (name == nil) continue;
            [types addItemWithTitle:[name hasPrefix:@"ITEM_TYPE_"] ? [name substringFromIndex:10] : name];
            types.lastItem.tag = type;
        }
        NSString *typeName = [dialect nameOfItemType:item.itemType];
        NSString *shown = item.windowName.length ? [NSString stringWithFormat:@" “%@”", item.windowName] : @"";
        self.itemTitleField.stringValue = [NSString stringWithFormat:@"%@%@", [[self _shortTypeOf:item] capitalizedString], shown];
        self.itemSummaryField.stringValue = items.count > 1
            ? [NSString stringWithFormat:@"%lu items chosen: an edit is made to each.", (unsigned long)items.count]
            : [NSString stringWithFormat:@"An item of “%@”.", item.menu.windowName ?: @"its menu"];
        [self _showRowsIn:self.itemColumn of:item typeName:typeName];
    }
    [self.scriptsController showWindow:item ?: (UDMenuWindow *)menu];
}

/// @a column's rows as @a window is: those of keywords its dialect reads
/// (in groups shown for @a typeName) shown, each control as the text has
/// its value.
- (void)_showRowsIn:(UDInspectorColumnView *)column of:(UDMenuWindow *)window typeName:(nullable NSString *)typeName {
    if (column == nil) return;
    UDMenuDialect *dialect = self.player.display.dialect;
    NSArray<NSString *> *keywords = [[window class] keywordsOfDialect:dialect];
    for (UDInspectorGroupView *group in column.subviews) {
        if (![group isKindOfClass:[UDInspectorGroupView class]]) continue;
        BOOL groupShown = typeName == nil || [group isShownFor:typeName];
        BOOL any = NO;
        for (UDInspectorRowView *row in group.rows) {
            BOOL shown = groupShown && UDIndexOfKeyword(keywords, row.keyName) != NSNotFound;
            row.hidden = !shown;
            any = any || shown;
        }
        group.hidden = !any;
    }
    NSData *text = UDLatin1Data(self.currentText);
    for (UDInspectorRowView *row in UDInspectorViewsOfClass(column, [UDInspectorRowView class])) {
        if (row.keyName.length == 0 || row.isHidden) continue;
        if ([row isKindOfClass:[UDInspectorListView class]]) {
            [self _showList:(UDInspectorListView *)row of:window inText:text];
            continue;
        }
        [self _showRow:row value:[self _valueOfKeyword:row.keyName ofWindow:window inText:text]];
    }
    [column tile];
}

/// @a row's controls as @a value (nil, not written) is.
- (void)_showRow:(UDInspectorRowView *)row value:(nullable NSString *)value {
    NSString *kind = row.valueKind;
    NSArray<NSString *> *words = value ? [UDMenuKeyword wordsOfValue:value] : @[];
    for (UDInspectorValueField *field in UDInspectorViewsOfClass(row, [UDInspectorValueField class])) {
        NSString *shown = @"";
        if ([kind isEqualToString:@"text"]) {
            shown = value ? [UDMenuKeyword stringOfValue:value] : @"";
        } else if ([kind isEqualToString:@"script"]) {
            shown = value ? [UDMenuKeyword blockOfValue:value] : @"";
        } else if ([kind isEqualToString:@"numbers"] || [kind isEqualToString:@"color"]) {
            shown = (NSUInteger)field.part < words.count ? [UDMenuScript stringOfWord:words[(NSUInteger)field.part]] : @"";
        } else {
            shown = value ?: @"";
        }
        if (![field.stringValue isEqualToString:shown]) field.stringValue = shown;
        if ([self _isCvarField:field]) field.toolTip = [self _toolTipOfCvarField:field named:shown];
    }
    for (UDInspectorColorWell *well in UDInspectorViewsOfClass(row, [UDInspectorColorWell class])) {
        CGFloat rgb[3] = { 0, 0, 0 };
        for (NSUInteger i = 0; i < 3 && i < words.count; i++) rgb[i] = UDNumberOfWord(words[i]);
        well.color = [NSColor colorWithCalibratedRed:rgb[0] green:rgb[1] blue:rgb[2] alpha:1];
    }
    for (UDInspectorFlagButton *button in UDInspectorViewsOfClass(row, [UDInspectorFlagButton class])) {
        BOOL on = [kind isEqualToString:@"presence"] ? value != nil : (value != nil && words.count > 0 && UDNumberOfWord(words[0]) != 0);
        button.state = on ? NSControlStateValueOn : NSControlStateValueOff;
    }
    for (UDInspectorPopUpButton *popUp in UDInspectorViewsOfClass(row, [UDInspectorPopUpButton class])) {
        // a word it does not have (a macro's name of the file's): an item of its own
        for (NSInteger i = popUp.numberOfItems - 1; i >= 0; i--) {
            if ([popUp itemAtIndex:i].tag == UDValueAsWritten) [popUp removeItemAtIndex:i];
        }
        NSString *word = words.firstObject;
        NSMenuItem *found = nil;
        for (NSMenuItem *menuItem in popUp.itemArray) {
            if (word == nil ? menuItem.tag == 0
                            : ([[popUp wordOfItem:menuItem] caseInsensitiveCompare:word] == NSOrderedSame
                               || (UDIsInteger(word) && menuItem.tag == word.integerValue))) {
                found = menuItem;
                break;
            }
        }
        if (found == nil && word != nil) {
            // (titled with the word whole: it is shown, never written)
            [popUp addItemWithTitle:word];
            popUp.lastItem.tag = UDValueAsWritten;
            found = popUp.lastItem;
        }
        if (found) [popUp selectItem:found];
    }
}

#pragma mark - The inspector: edits

/// @a value (nil: taken out) written as @a keyword's of each of
/// @a windows, one Undo named @a name; NO, and why in the pane's problem
/// field, at the first it does not read for.
- (BOOL)_setKeyword:(NSString *)keyword values:(NSArray *)values ofWindows:(NSArray<UDMenuWindow *> *)windows
              named:(NSString *)name from:(NSView *)control {
    NSUndoManager *undoManager = self.document.undoManager;
    NSString *problem = nil;
    BOOL set = YES;
    [undoManager beginUndoGrouping];
    for (NSUInteger i = 0; i < windows.count && set; i++) {
        id value = values[i];
        set = [self setKeyword:keyword value:value == [NSNull null] ? nil : value ofWindow:windows[i] named:name problem:&problem];
    }
    [undoManager endUndoGrouping];
    [undoManager setActionName:name];
    BOOL inMenu = self.menuColumn != nil && [control isDescendantOf:self.menuColumn];
    NSTextField *problemField = inMenu ? self.menuProblemField : self.itemProblemField;
    problemField.stringValue = set ? @"" : (problem ?: [NSString stringWithFormat:@"The value of %@ does not read.", keyword]);
    if (!set) NSBeep();
    [self _showSelection];
    return set;
}

- (IBAction)changeValue:(id)sender {
    if (![sender isKindOfClass:[UDInspectorValueField class]]) return;
    UDInspectorValueField *field = sender;
    UDInspectorRowView *row = field.row;
    NSString *keyword = row.keyName, *kind = row.valueKind;
    NSArray<UDMenuWindow *> *windows = [self _windowsOfView:field];
    if (keyword.length == 0 || windows.count == 0) return;
    NSString *typed = [field.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *before = [self _valueOfKeyword:keyword ofWindow:windows.firstObject];
    NSMutableArray *values = [NSMutableArray array];

    if ([kind isEqualToString:@"numbers"] || [kind isEqualToString:@"color"]) {
        NSUInteger part = (NSUInteger)field.part;
        NSUInteger count = [kind isEqualToString:@"color"] ? 4 : UDInspectorViewsOfClass(row, [UDInspectorValueField class]).count;
        NSArray<NSString *> *firstWords = before ? [UDMenuKeyword wordsOfValue:before] : @[];
        NSString *shown = part < firstWords.count ? [UDMenuScript stringOfWord:firstWords[part]] : @"";
        if ([typed isEqualToString:shown]) return;
        // a rect's: each moved or sized by as much as the first
        BOOL byAsMuch = windows.count > 1 && [keyword caseInsensitiveCompare:@"rect"] == NSOrderedSame && UDIsNumber(typed);
        double delta = UDNumberOfWord(typed) - UDNumberOfWord(shown);
        for (UDMenuWindow *window in windows) {
            NSString *own = [self _valueOfKeyword:keyword ofWindow:window];
            NSMutableArray<NSString *> *words = [(own ? [UDMenuKeyword wordsOfValue:own] : @[]) mutableCopy];
            while (words.count < MAX(count, part + 1)) [words addObject:@""];
            if (byAsMuch) {
                double value = UDNumberOfWord(words[part]) + delta;
                if (part >= 2) value = MAX(0, value);
                words[part] = UDNumberText((float)value);
            } else {
                // a quoted word (cvarFloat's cvar) stays quoted
                words[part] = [words[part] hasPrefix:@"\""] ? [UDMenuScript wordOfString:typed quoted:YES] : typed;
            }
            BOOL empty = YES;
            for (NSString *word in words) empty = empty && word.length == 0;
            for (NSUInteger i = 0; i < words.count; i++) {
                if (words[i].length == 0) words[i] = [kind isEqualToString:@"color"] && i == 3 ? @"1" : @"0";
            }
            [values addObject:empty ? [NSNull null] : [words componentsJoinedByString:@" "]];
        }
    } else {
        NSString *value = nil;
        if ([kind isEqualToString:@"text"]) {
            if (before && [typed isEqualToString:[UDMenuKeyword stringOfValue:before]]) return;
            value = typed.length ? [UDMenuKeyword valueOfString:typed] : nil;
        } else if ([kind isEqualToString:@"script"]) {
            if (before && [typed isEqualToString:[UDMenuKeyword blockOfValue:before]]) return;
            value = typed.length ? [UDMenuKeyword valueOfBlock:typed] : nil;
        } else {
            if (before && [typed isEqualToString:before]) return;
            value = typed.length ? typed : nil;
        }
        if (value == nil && before == nil) return;
        [values addObjectsFromArray:UDSame(value, windows.count)];
    }
    [self _setKeyword:keyword values:values ofWindows:windows named:keyword from:field];
}

- (IBAction)setColorOfWell:(id)sender {
    if (![sender isKindOfClass:[UDInspectorColorWell class]]) return;
    UDInspectorColorWell *well = sender;
    NSString *keyword = well.row.keyName;
    NSArray<UDMenuWindow *> *windows = [self _windowsOfView:well];
    NSColor *color = [well.color colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
    if (keyword.length == 0 || windows.count == 0 || color == nil) return;
    CGFloat rgb[3] = { color.redComponent, color.greenComponent, color.blueComponent };
    NSMutableArray *values = [NSMutableArray array];
    for (UDMenuWindow *window in windows) {
        NSString *own = [self _valueOfKeyword:keyword ofWindow:window];
        NSArray<NSString *> *words = own ? [UDMenuKeyword wordsOfValue:own] : @[];
        NSString *alpha = words.count > 3 ? words[3] : @"1";
        [values addObject:[NSString stringWithFormat:@"%@ %@ %@ %@", UDNumberText(roundf((float)rgb[0] * 1000) / 1000 + 0.0f),
                           UDNumberText(roundf((float)rgb[1] * 1000) / 1000 + 0.0f),
                           UDNumberText(roundf((float)rgb[2] * 1000) / 1000 + 0.0f), alpha]];
    }
    [self _setKeyword:keyword values:values ofWindows:windows named:keyword from:well];
}

- (IBAction)changeFlag:(id)sender {
    if (![sender isKindOfClass:[UDInspectorFlagButton class]]) return;
    UDInspectorFlagButton *button = sender;
    UDInspectorRowView *row = button.row;
    NSString *keyword = row.keyName;
    NSArray<UDMenuWindow *> *windows = [self _windowsOfView:button];
    if (keyword.length == 0 || windows.count == 0) return;
    BOOL on = button.state == NSControlStateValueOn;
    // a keyword of no value put in or taken out; a number's 1 or 0
    id value = [row.valueKind isEqualToString:@"presence"] ? (on ? @"" : nil) : (on ? @"1" : @"0");
    NSString *name = [NSString stringWithFormat:@"%@ %@", on ? @"Set" : @"Clear", keyword];
    [self _setKeyword:keyword values:UDSame(value, windows.count) ofWindows:windows named:name from:button];
}

- (IBAction)chooseValue:(id)sender {
    if (![sender isKindOfClass:[UDInspectorPopUpButton class]]) return;
    UDInspectorPopUpButton *popUp = sender;
    NSString *keyword = popUp.row.keyName;
    NSArray<UDMenuWindow *> *windows = [self _windowsOfView:popUp];
    NSMenuItem *chosen = popUp.selectedItem;
    if (keyword.length == 0 || windows.count == 0 || chosen == nil || chosen.tag == UDValueAsWritten) return;
    UDMenuDialect *dialect = self.player.display.dialect;
    NSString *word = [popUp wordOfItem:chosen];
    NSString *number = [NSString stringWithFormat:@"%ld", (long)chosen.tag];
    // its name where the game reads names; where the precompiler reads the
    // file, the name if the file defines it (menudef.h), else the number
    NSString *problem = nil;
    if ([dialect readsValueByNameOfKeyword:keyword]) {
        [self _setKeyword:keyword values:UDSame(word, windows.count) ofWindows:windows named:keyword from:popUp];
        return;
    }
    if (dialect.readsWithPrecompiler) {
        BOOL readsName = YES;
        for (UDMenuWindow *window in windows) {
            UDTextEdit *edit = [window editSettingKeyword:keyword value:word inText:UDLatin1Data(self.currentText)];
            NSData *after = [edit applyTo:UDLatin1Data(self.currentText)];
            readsName = readsName && [window canReadEdit:edit inText:after display:self.player.display problem:&problem];
        }
        if (readsName) {
            [self _setKeyword:keyword values:UDSame(word, windows.count) ofWindows:windows named:keyword from:popUp];
            return;
        }
    }
    [self _setKeyword:keyword values:UDSame(number, windows.count) ofWindows:windows named:keyword from:popUp];
}

#pragma mark - The Item's cvars

/// Whether @a field holds a cvar's name (a cvar row's, cvarFloat's first).
- (BOOL)_isCvarField:(UDInspectorValueField *)field {
    NSString *keyword = field.row.keyName;
    for (NSString *cvarKeyword in @[ @"cvar", @"cvarTest", @"rectcvar" ]) {
        if ([keyword caseInsensitiveCompare:cvarKeyword] == NSOrderedSame) return YES;
    }
    return [keyword caseInsensitiveCompare:@"cvarFloat"] == NSOrderedSame && field.part == 0;
}

/// A cvar field's tip: what it is, and what the cvar named is (who
/// registers it, its default), or that the game does not register it.
- (NSString *)_toolTipOfCvarField:(UDInspectorValueField *)field named:(NSString *)name {
    NSString *base = field.baseToolTip;
    if (name.length == 0) return base;
    UDMenuCvar *cvar = [self.player.display.dialect cvarNamed:name];
    NSString *what = cvar ? [NSString stringWithFormat:@"%@: registered by the %@, default “%@”.", cvar.name, cvar.module, cvar.defaultValue]
                          : [NSString stringWithFormat:@"%@: the game does not register it (a cvar of the menus’ own, or a mod’s).", name];
    return [NSString stringWithFormat:@"%@\n%@", base, what];
}

- (IBAction)pickCvar:(id)sender {
    UDInspectorRowView *row = [UDInspectorRowView rowOfView:sender];
    UDInspectorValueField *field = nil;
    for (UDInspectorValueField *candidate in UDInspectorViewsOfClass(row ?: (NSView *)[NSView new], [UDInspectorValueField class])) {
        if (candidate.part == 0) field = candidate;
    }
    NSWindow *window = self.view.window;
    if (field == nil || self.player.display == nil || window == nil || window.attachedSheet != nil) {
        NSBeep();
        return;
    }
    NSMutableArray<NSString *> *details = [NSMutableArray array];
    NSArray<NSString *> *names = [UDMenuScriptsController cvarNamesOfDisplay:self.player.display details:details];
    self.pickingField = field;
    self.cvarPicker = [[UDReferencePicker alloc] initWithTitle:@"A cvar" names:names details:details current:field.stringValue];
    [self.cvarPicker beginSheetForWindow:window target:self action:@selector(_cvarPicked:)];
}

- (void)_cvarPicked:(UDReferencePicker *)picker {
    UDInspectorValueField *field = self.pickingField;
    if (picker.chosenName == nil || field == nil) return;
    field.stringValue = picker.chosenName;
    [self changeValue:field];
}

/// What a condition's pop-up's tags stand for (0: none).
static NSArray<NSString *> *UDConditionKeywords(void) {
    return @[ @"enableCvar", @"disableCvar", @"showCvar", @"hideCvar" ];
}

static NSArray<NSString *> *UDChoicesKeywords(void) {
    return @[ @"cvarStrList", @"cvarFloatList" ];
}

/// Of @a keywords, the one @a window's text has last (the one the game
/// keeps: each sets the item's flags anew), nil for none.
static NSString *UDLastKeyword(UDMenuWindow *window, NSArray<NSString *> *keywords) {
    for (UDMenuKeyword *record in window.keywords.reverseObjectEnumerator) {
        for (NSString *keyword in keywords) {
            if ([record.keyword caseInsensitiveCompare:keyword] == NSOrderedSame) return keyword;
        }
    }
    return nil;
}

/// A block's words as strings, the ',' and ';' between them left out (as
/// ItemParse_cvarStrList and the cvar tests read them).
static NSArray<NSString *> *UDStringsOfBlock(NSString *value) {
    NSMutableArray<NSString *> *strings = [NSMutableArray array];
    for (NSString *word in [UDMenuKeyword wordsOfValue:[UDMenuKeyword blockOfValue:value ?: @""]]) {
        if ([word isEqualToString:@","] || [word isEqualToString:@";"]) continue;
        [strings addObject:[UDMenuScript stringOfWord:word]];
    }
    return strings;
}

- (NSArray<NSString *> *)_listKeywordsOf:(UDInspectorListView *)list {
    return [list.valueKind isEqualToString:@"choices"] ? UDChoicesKeywords() : UDConditionKeywords();
}

- (void)_showList:(UDInspectorListView *)list of:(UDMenuWindow *)window inText:(NSData *)text {
    NSString *rowKey = list.keyName;
    BOOL choices = [list.valueKind isEqualToString:@"choices"];
    NSArray<NSString *> *keywords = [self _listKeywordsOf:list];
    NSString *keyword = UDLastKeyword(window, keywords);
    NSArray<NSString *> *strings = keyword ? UDStringsOfBlock([self _valueOfKeyword:keyword ofWindow:window inText:text]) : @[];
    NSMutableArray *values = [NSMutableArray array];
    if (choices) {
        for (NSUInteger i = 0; i < strings.count; i += 2) {
            [values addObject:[@[strings[i], i + 1 < strings.count ? strings[i + 1] : @""] mutableCopy]];
        }
    } else {
        [values addObjectsFromArray:strings];
    }
    if (keyword) self.listKeywords[rowKey] = keyword; else [self.listKeywords removeObjectForKey:rowKey];
    self.listValues[rowKey] = values;
    for (NSPopUpButton *popUp in UDInspectorViewsOfClass(list, [NSPopUpButton class])) {
        NSUInteger index = keyword ? [keywords indexOfObject:keyword] : NSNotFound;
        NSInteger tag = choices ? (index == NSNotFound ? 0 : (NSInteger)index) : (index == NSNotFound ? 0 : (NSInteger)index + 1);
        [popUp selectItemWithTag:tag];
    }
    BOOL editable = keyword != nil || choices;
    list.table.enabled = editable;
    for (NSButton *button in UDInspectorViewsOfClass(list, [NSButton class])) {
        if ([button isKindOfClass:[NSPopUpButton class]]) continue;
        button.enabled = editable;
    }
    [list.table reloadData];
}

/// A list's values as its keyword's block, laid out as @a before is (a
/// choice a line, where it has lines), its words quoted as they were
/// (names always; a cvarFloatList's values not).
- (NSString *)_blockOfList:(UDInspectorListView *)list keyword:(NSString *)keyword before:(nullable NSString *)before {
    NSArray *values = self.listValues[list.keyName] ?: @[];
    BOOL numbers = [keyword caseInsensitiveCompare:@"cvarFloatList"] == NSOrderedSame;
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (id value in values) {
        if ([value isKindOfClass:[NSArray class]]) {
            NSString *name = [UDMenuScript wordOfString:value[0] quoted:![value[0] hasPrefix:@"@"]];
            NSString *number = numbers && [value[1] length] ? value[1] : [UDMenuScript wordOfString:value[1] quoted:YES];
            [lines addObject:[NSString stringWithFormat:@"%@ %@", name, number]];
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

/// The list's values written as @a keyword's (the others of its kind
/// taken out) of each chosen item, one Undo named @a name; nil @a keyword:
/// all of them taken out.
- (BOOL)_writeList:(UDInspectorListView *)list keyword:(nullable NSString *)keyword named:(NSString *)name {
    NSArray<UDMenuWindow *> *windows = [self _windowsOfView:list];
    if (windows.count == 0) return NO;
    NSUndoManager *undoManager = self.document.undoManager;
    NSString *before = keyword ? [self _valueOfKeyword:keyword ofWindow:windows.firstObject] : nil;
    NSString *block = keyword ? [self _blockOfList:list keyword:keyword before:before] : nil;
    BOOL set = YES;
    [undoManager beginUndoGrouping];
    for (NSString *other in [self _listKeywordsOf:list]) {
        if (keyword && [other caseInsensitiveCompare:keyword] == NSOrderedSame) continue;
        NSMutableArray<UDMenuWindow *> *having = [NSMutableArray array];
        for (UDMenuWindow *window in windows) {
            if ([self _valueOfKeyword:other ofWindow:window]) [having addObject:window];
        }
        if (having.count) set = set && [self _setKeyword:other values:UDSame([NSNull null], having.count) ofWindows:having named:name from:list];
        windows = [self _windowsOfView:list];   // a keyword taken out reads them anew
    }
    if (keyword && set) set = [self _setKeyword:keyword values:UDSame(block, windows.count) ofWindows:windows named:name from:list];
    [undoManager endUndoGrouping];
    [undoManager setActionName:name];
    [self _showSelection];
    return set;
}

- (IBAction)chooseCondition:(id)sender {
    UDInspectorListView *list = (UDInspectorListView *)[UDInspectorRowView rowOfView:sender];
    if (![list isKindOfClass:[UDInspectorListView class]]) return;
    NSInteger tag = [sender selectedItem].tag;
    NSString *keyword = tag >= 1 && tag <= 4 ? UDConditionKeywords()[(NSUInteger)tag - 1] : nil;
    if (keyword && [self.listValues[list.keyName] count] == 0) self.listValues[list.keyName] = [@[@"1"] mutableCopy];
    [self _writeList:list keyword:keyword named:keyword ?: @"Always"];
}

- (IBAction)chooseChoicesKind:(id)sender {
    UDInspectorListView *list = (UDInspectorListView *)[UDInspectorRowView rowOfView:sender];
    if (![list isKindOfClass:[UDInspectorListView class]]) return;
    NSInteger tag = [sender selectedItem].tag;
    NSString *keyword = UDChoicesKeywords()[tag == 1 ? 1 : 0];
    if (self.listKeywords[list.keyName] == nil && [self.listValues[list.keyName] count] == 0) return;   // written with its first
    [self _writeList:list keyword:keyword named:keyword];
}

/// The keyword a list's edit writes: the one it has, else (a Multi's) the
/// pop-up's.
- (NSString *)_keywordOfList:(UDInspectorListView *)list {
    NSString *keyword = self.listKeywords[list.keyName];
    if (keyword) return keyword;
    if (![list.valueKind isEqualToString:@"choices"]) return nil;
    NSPopUpButton *popUp = UDInspectorViewsOfClass(list, [NSPopUpButton class]).firstObject;
    return UDChoicesKeywords()[popUp.selectedItem.tag == 1 ? 1 : 0];
}

- (IBAction)addListValue:(id)sender {
    UDInspectorListView *list = (UDInspectorListView *)[UDInspectorRowView rowOfView:sender];
    NSString *keyword = [list isKindOfClass:[UDInspectorListView class]] ? [self _keywordOfList:list] : nil;
    if (keyword == nil) {
        NSBeep();
        return;
    }
    NSMutableArray *values = self.listValues[list.keyName] ?: [NSMutableArray array];
    self.listValues[list.keyName] = values;
    BOOL choices = [list.valueKind isEqualToString:@"choices"];
    [values addObject:choices ? [@[[NSString stringWithFormat:@"Choice %lu", (unsigned long)values.count + 1],
                                   [NSString stringWithFormat:@"%lu", (unsigned long)values.count]] mutableCopy]
                              : [NSString stringWithFormat:@"%lu", (unsigned long)values.count + 1]];
    NSInteger row = (NSInteger)values.count - 1;
    if ([self _writeList:list keyword:keyword named:choices ? @"Add Choice" : @"Add Value"]) {
        list = [self _listNamed:list.keyName];
        [list.table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
        [list.table editColumn:0 row:row withEvent:nil select:YES];
    }
}

- (IBAction)removeListValue:(id)sender {
    UDInspectorListView *list = (UDInspectorListView *)[UDInspectorRowView rowOfView:sender];
    NSString *keyword = [list isKindOfClass:[UDInspectorListView class]] ? self.listKeywords[list.keyName] : nil;
    NSMutableArray *values = keyword ? self.listValues[list.keyName] : nil;
    NSInteger row = list.table.selectedRow;
    if (values == nil || row < 0 || row >= (NSInteger)values.count) {
        NSBeep();
        return;
    }
    [values removeObjectAtIndex:(NSUInteger)row];
    [self _writeList:list keyword:keyword named:[list.valueKind isEqualToString:@"choices"] ? @"Delete Choice" : @"Delete Value"];
}

/// The Item's list row of @a keyName.
- (nullable UDInspectorListView *)_listNamed:(NSString *)keyName {
    for (UDInspectorListView *list in UDInspectorViewsOfClass(self.itemColumn ?: (NSView *)[NSView new], [UDInspectorListView class])) {
        if ([list.keyName isEqualToString:keyName]) return list;
    }
    return nil;
}

- (nullable UDInspectorListView *)_listOfTable:(NSTableView *)tableView {
    UDInspectorRowView *row = [UDInspectorRowView rowOfView:tableView];
    return [row isKindOfClass:[UDInspectorListView class]] ? (UDInspectorListView *)row : nil;
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    UDInspectorListView *list = [self _listOfTable:tableView];
    return list ? (NSInteger)[self.listValues[list.keyName] count] : 0;
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    UDInspectorListView *list = [self _listOfTable:tableView];
    NSArray *values = list ? self.listValues[list.keyName] : nil;
    if (row < 0 || row >= (NSInteger)values.count) return @"";
    id value = values[(NSUInteger)row];
    if ([value isKindOfClass:[NSArray class]]) return [column.identifier isEqualToString:@"value"] ? value[1] : value[0];
    return value;
}

- (void)tableView:(NSTableView *)tableView setObjectValue:(id)object forTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    UDInspectorListView *list = [self _listOfTable:tableView];
    NSMutableArray *values = list ? self.listValues[list.keyName] : nil;
    NSString *keyword = list ? [self _keywordOfList:list] : nil;
    NSString *typed = [[object description] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (keyword == nil || row < 0 || row >= (NSInteger)values.count) return;
    id value = values[(NSUInteger)row];
    if ([value isKindOfClass:[NSArray class]]) {
        NSUInteger part = [column.identifier isEqualToString:@"value"] ? 1 : 0;
        if ([value[part] isEqualToString:typed]) return;
        value[part] = typed;
    } else {
        if ([value isEqualToString:typed]) return;
        values[(NSUInteger)row] = typed;
    }
    [self _writeList:list keyword:keyword named:[list.valueKind isEqualToString:@"choices"] ? @"Edit Choice" : @"Edit Value"];
}

@end
