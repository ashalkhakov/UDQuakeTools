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
#import "UDConfigText.h"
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

/// A pop-up's item standing for a word as the file has it, not one of its own.
static const NSInteger UDValueAsWritten = -1000;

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
        [self setKeyword:@"rect" value:window.rectValue ofWindow:window named:name problem:NULL];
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

/// An edit the display made (and followed) made in the text, the text the
/// player's from now on.
- (void)_applyEdit:(UDTextEdit *)edit {
    [self applyTextEdit:edit];
    [self.player keepText:self.currentText];
}

- (BOOL)_setKeyword:(NSString *)keyword value:(NSString *)value path:(NSArray<NSNumber *> *)path
              named:(NSString *)name problem:(NSString **)problem {
    UDMenuDisplay *display = self.player.display;
    UDMenuWindow *window = [display windowAtPath:path ofFile:self.item.path];
    if (window == nil) return NO;
    NSData *text = UDLatin1Data(self.currentText);
    NSString *before = [window valueOfKeyword:keyword inText:text];
    UDTextEdit *edit = nil;
    UDMenuWindow *reread = nil;
    if (![display setKeyword:keyword ofWindow:window toValue:value inText:text edit:&edit replacement:&reread problem:problem]) {
        return NO;
    }
    if (edit == nil) return YES;    // as it is
    [self _applyEdit:edit];
    if (reread) {
        [self.canvas replace:window with:reread];
        if (window == (UDMenuWindow *)self.canvas.menu) self.canvas.menu = (UDMenu *)reread;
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
    NSUInteger index = menu.items.count;
    NSArray<UDMenuItem *> *items = nil;
    UDTextEdit *edit = [display addItemText:itemText toMenu:menu inText:UDLatin1Data(self.currentText) items:&items];
    if (edit == nil) return NO;

    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager beginUndoGrouping];
    [self _applyEdit:edit];
    for (NSUInteger i = 0; i < items.count; i++) {
        [undoManager registerUndoWithTarget:self selector:@selector(_undoAddingItem:)
                                     object:@{ UDChangePath: [menuPath arrayByAddingObject:@(index + i)], UDChangeName: name }];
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
    NSUInteger keywordStart = item.sourceRange.location;
    UDTextEdit *edit = [display removeWindow:item inText:text];
    if (edit == nil) return;
    NSDictionary *change = @{
        UDItemMenuPath: [path subarrayWithRange:NSMakeRange(0, path.count - 1)],
        UDItemIndex: path.lastObject,
        UDItemLocation: @(edit.range.location),
        UDItemText: UDLatin1String(text, edit.range),
        UDItemKeywordOffset: @(keywordStart - edit.range.location),
        UDChangeName: name,
    };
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
    NSUInteger index = [change[UDItemIndex] unsignedIntegerValue];
    UDMenuItem *item = nil;
    UDTextEdit *edit = [display insertItemLines:change[UDItemText] at:[change[UDItemLocation] unsignedIntegerValue]
                                  keywordOffset:[change[UDItemKeywordOffset] unsignedIntegerValue]
                                       intoMenu:menu atIndex:index inText:UDLatin1Data(self.currentText) item:&item];
    if (edit == nil) return;
    [self _applyEdit:edit];

    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager registerUndoWithTarget:self selector:@selector(_undoAddingItem:)
                                 object:@{ UDChangePath: [menuPath arrayByAddingObject:@(index)], UDChangeName: change[UDChangeName] }];
    [undoManager setActionName:change[UDChangeName]];
    if (menu == self.canvas.menu) [self.canvas select:[self.canvas.selection arrayByAddingObject:item]];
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
        NSString *title = [dialect shortNameOfItemType:type];
        if (title == nil) continue;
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
    if (menu == nil || ![self _addItemsText:[menu textOfNewItemOfType:(int)tag inText:UDLatin1Data(self.currentText) display:self.player.display]
                                       named:@"New Item"]) NSBeep();
}

/// A new menu after the file's last, one edit, opened and chosen; NO,
/// nothing changed, where it does not read (or the display has its most).
- (BOOL)_addMenu {
    UDMenuDisplay *display = self.player.display;
    NSString *file = self.item.path;
    NSUInteger index = [display menusOfFile:file].count;
    UDMenu *menu = nil;
    UDTextEdit *edit = [display addMenuToFile:file inText:UDLatin1Data(self.currentText) menu:&menu];
    if (edit == nil) return NO;
    NSUndoManager *undoManager = self.document.undoManager;
    [self _applyEdit:edit];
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
    NSUInteger keywordStart = menu.sourceRange.location;
    BOOL wasOpen = menu == self.canvas.menu;
    UDTextEdit *edit = [display removeWindow:menu inText:text];
    if (edit == nil) return;
    NSDictionary *change = @{
        UDItemIndex: path.firstObject,
        UDItemLocation: @(edit.range.location),
        UDItemText: UDLatin1String(text, edit.range),
        UDItemKeywordOffset: @(keywordStart - edit.range.location),
        UDChangeName: name,
    };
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
    NSUInteger index = [change[UDItemIndex] unsignedIntegerValue];
    UDMenu *menu = nil;
    UDTextEdit *edit = [display insertMenuLines:change[UDItemText] at:[change[UDItemLocation] unsignedIntegerValue]
                                  keywordOffset:[change[UDItemKeywordOffset] unsignedIntegerValue] atIndex:index
                                         ofFile:file inText:UDLatin1Data(self.currentText) menu:&menu];
    if (edit == nil) return;
    [self _applyEdit:edit];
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

- (id)outlineView:(NSOutlineView *)outlineView objectValueForTableColumn:(NSTableColumn *)column byItem:(id)item {
    BOOL isType = [column.identifier isEqualToString:@"type"];
    if ([item isKindOfClass:[UDMenu class]]) {
        UDMenu *menu = item;
        if (isType) return menu == self.canvas.menu ? @"menu, open" : @"menu";
        return menu.windowName.length ? menu.windowName : @"(no name)";
    }
    UDMenuItem *menuItem = item;
    if (isType) return menuItem.typeName;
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
    return [window valueOfKeyword:keyword inText:text];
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
            NSString *name = [dialect shortNameOfItemType:type];
            if (name == nil) continue;
            [types addItemWithTitle:name];
            types.lastItem.tag = type;
        }
        NSString *typeName = [dialect nameOfItemType:item.itemType];
        NSString *shown = item.windowName.length ? [NSString stringWithFormat:@" “%@”", item.windowName] : @"";
        self.itemTitleField.stringValue = [NSString stringWithFormat:@"%@%@", [item.typeName capitalizedString], shown];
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
    for (UDInspectorGroupView *group in column.subviews) {
        if (![group isKindOfClass:[UDInspectorGroupView class]]) continue;
        BOOL groupShown = typeName == nil || [group isShownFor:typeName];
        BOOL any = NO;
        for (UDInspectorRowView *row in group.rows) {
            BOOL shown = groupShown && [window takesKeyword:row.keyName];
            row.hidden = !shown;
            any = any || shown;
        }
        group.hidden = !any;
    }
    NSData *text = UDLatin1Data(self.currentText);
    for (UDInspectorRowView *row in [column ud_viewsOfClass:[UDInspectorRowView class]]) {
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
    for (UDInspectorValueField *field in [row ud_viewsOfClass:[UDInspectorValueField class]]) {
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
    for (UDInspectorColorWell *well in [row ud_viewsOfClass:[UDInspectorColorWell class]]) {
        double red, green, blue;
        [UDMenuKeyword getRed:&red green:&green blue:&blue ofValue:value];
        well.color = [NSColor colorWithCalibratedRed:red green:green blue:blue alpha:1];
    }
    for (UDInspectorFlagButton *button in [row ud_viewsOfClass:[UDInspectorFlagButton class]]) {
        BOOL on = [UDMenuKeyword isFlagOnInValue:value presence:[kind isEqualToString:@"presence"]];
        button.state = on ? NSControlStateValueOn : NSControlStateValueOff;
    }
    for (UDInspectorPopUpButton *popUp in [row ud_viewsOfClass:[UDInspectorPopUpButton class]]) {
        // a word it does not have (a macro's name of the file's): an item of its own
        for (NSInteger i = popUp.numberOfItems - 1; i >= 0; i--) {
            if ([popUp itemAtIndex:i].tag == UDValueAsWritten) [popUp removeItemAtIndex:i];
        }
        NSString *word = words.firstObject;
        NSMenuItem *found = nil;
        for (NSMenuItem *menuItem in popUp.itemArray) {
            if (word == nil ? menuItem.tag == 0
                            : ([[popUp wordOfItem:menuItem] caseInsensitiveCompare:word] == NSOrderedSame
                               || (UDConfigIsInteger(word) && menuItem.tag == word.integerValue))) {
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
        NSUInteger count = [kind isEqualToString:@"color"] ? 4 : [row ud_viewsOfClass:[UDInspectorValueField class]].count;
        NSArray<NSString *> *firstWords = before ? [UDMenuKeyword wordsOfValue:before] : @[];
        NSString *shown = part < firstWords.count ? [UDMenuScript stringOfWord:firstWords[part]] : @"";
        if ([typed isEqualToString:shown]) return;
        [values addObjectsFromArray:[UDMenuWindow valuesOfKeyword:keyword withWord:typed atPart:part count:count
                                                            color:[kind isEqualToString:@"color"] ofWindows:windows
                                                           inText:UDLatin1Data(self.currentText)]];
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
    NSData *text = UDLatin1Data(self.currentText);
    NSMutableArray *values = [NSMutableArray array];
    for (UDMenuWindow *window in windows) {
        [values addObject:[window valueOfColorKeyword:keyword red:color.redComponent green:color.greenComponent
                                                 blue:color.blueComponent inText:text]];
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
    NSString *word = [self.player.display wordOfName:[popUp wordOfItem:chosen] number:chosen.tag forKeyword:keyword
                                           ofWindows:windows inText:UDLatin1Data(self.currentText)];
    [self _setKeyword:keyword values:UDSame(word, windows.count) ofWindows:windows named:keyword from:popUp];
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
    for (UDInspectorValueField *candidate in [row ud_viewsOfClass:[UDInspectorValueField class]]) {
        if (candidate.part == 0) field = candidate;
    }
    NSWindow *window = self.view.window;
    if (field == nil || self.player.display == nil || window == nil || window.attachedSheet != nil) {
        NSBeep();
        return;
    }
    NSMutableArray<NSString *> *details = [NSMutableArray array];
    NSArray<NSString *> *names = [self.player.display cvarNamesWithDetails:details];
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

- (NSArray<NSString *> *)_listKeywordsOf:(UDInspectorListView *)list {
    return [list.valueKind isEqualToString:@"choices"] ? [UDMenuItem choicesKeywords] : [UDMenuItem conditionKeywords];
}

- (void)_showList:(UDInspectorListView *)list of:(UDMenuWindow *)window inText:(NSData *)text {
    NSString *rowKey = list.keyName;
    BOOL choices = [list.valueKind isEqualToString:@"choices"];
    NSArray<NSString *> *keywords = [self _listKeywordsOf:list];
    NSString *keyword = [window lastKeywordOf:keywords];
    NSMutableArray *values = keyword && [window isKindOfClass:[UDMenuItem class]]
        ? [(UDMenuItem *)window listOfKeyword:keyword inText:text] : [NSMutableArray array];
    if (keyword) self.listKeywords[rowKey] = keyword; else [self.listKeywords removeObjectForKey:rowKey];
    self.listValues[rowKey] = values;
    for (NSPopUpButton *popUp in [list ud_viewsOfClass:[NSPopUpButton class]]) {
        NSUInteger index = keyword ? [keywords indexOfObject:keyword] : NSNotFound;
        NSInteger tag = choices ? (index == NSNotFound ? 0 : (NSInteger)index) : (index == NSNotFound ? 0 : (NSInteger)index + 1);
        [popUp selectItemWithTag:tag];
    }
    BOOL editable = keyword != nil || choices;
    list.table.enabled = editable;
    for (NSButton *button in [list ud_viewsOfClass:[NSButton class]]) {
        if ([button isKindOfClass:[NSPopUpButton class]]) continue;
        button.enabled = editable;
    }
    [list.table reloadData];
}

/// The list's values written as @a keyword's (the others of its kind
/// taken out) of each chosen item, one Undo named @a name; nil @a keyword:
/// all of them taken out.
- (BOOL)_writeList:(UDInspectorListView *)list keyword:(nullable NSString *)keyword named:(NSString *)name {
    NSArray<UDMenuWindow *> *windows = [self _windowsOfView:list];
    if (windows.count == 0) return NO;
    NSUndoManager *undoManager = self.document.undoManager;
    UDMenuWindow *first = windows.firstObject;
    NSString *block = keyword && [first isKindOfClass:[UDMenuItem class]]
        ? [(UDMenuItem *)first valueOfList:self.listValues[list.keyName] ?: @[] forKeyword:keyword inText:UDLatin1Data(self.currentText)]
        : nil;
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
    NSString *keyword = tag >= 1 && tag <= 4 ? [UDMenuItem conditionKeywords][(NSUInteger)tag - 1] : nil;
    if (keyword && [self.listValues[list.keyName] count] == 0) self.listValues[list.keyName] = [@[@"1"] mutableCopy];
    [self _writeList:list keyword:keyword named:keyword ?: @"Always"];
}

- (IBAction)chooseChoicesKind:(id)sender {
    UDInspectorListView *list = (UDInspectorListView *)[UDInspectorRowView rowOfView:sender];
    if (![list isKindOfClass:[UDInspectorListView class]]) return;
    NSInteger tag = [sender selectedItem].tag;
    NSString *keyword = [UDMenuItem choicesKeywords][tag == 1 ? 1 : 0];
    if (self.listKeywords[list.keyName] == nil && [self.listValues[list.keyName] count] == 0) return;   // written with its first
    [self _writeList:list keyword:keyword named:keyword];
}

/// The keyword a list's edit writes: the one it has, else (a Multi's) the
/// pop-up's.
- (NSString *)_keywordOfList:(UDInspectorListView *)list {
    NSString *keyword = self.listKeywords[list.keyName];
    if (keyword) return keyword;
    if (![list.valueKind isEqualToString:@"choices"]) return nil;
    NSPopUpButton *popUp = [list ud_viewsOfClass:[NSPopUpButton class]].firstObject;
    return [UDMenuItem choicesKeywords][popUp.selectedItem.tag == 1 ? 1 : 0];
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
    for (UDInspectorListView *list in [self.itemColumn ud_viewsOfClass:[UDInspectorListView class]]) {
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
