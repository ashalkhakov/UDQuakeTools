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

@interface UDMenuEditorViewController ()
@property (nonatomic, strong, readwrite, nullable) UDMenuPlayer *player;
@property (nonatomic, strong, readwrite) UDMenuCanvas *canvas;
/// The text as the file has it (the source's when the tab opened).
@property (nonatomic, copy, nullable) NSString *fileText;
/// The text the menus were last read from, and edited to since.
@property (nonatomic, copy, nullable) NSString *shownText;
/// The time the status last showed (in tenths of a second).
@property (nonatomic) int statusTenths;
/// Whether the clock ran before Design stopped it.
@property (nonatomic) BOOL playingBeforeDesign;
/// The Keywords pane's rows: the keywords' names, and the one being added.
@property (nonatomic, copy) NSArray<NSString *> *keywordRows;
@property (nonatomic, copy, nullable) NSString *pendingKeyword;
@end

@implementation UDMenuEditorViewController {
    NSArray<UDEditorPane *> *_panes;
}

@synthesize showsSource = _showsSource;

- (void)viewDidLoad {
    [super viewDidLoad];
    if (self.item == nil) return;

    [[NSBundle bundleForClass:[UDMenuEditorViewController class]] loadNibNamed:@"UDMenuViewerView" owner:self topLevelObjects:nil];
    self.keywordRows = @[];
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
    self.fileText = self.editorTextView.string;
    self.shownText = self.fileText;
    [self _run];

    // The running menus over the source, which is under them all along
    NSView *viewer = self.viewerView;
    viewer.frame = self.view.bounds;
    viewer.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self.view addSubview:viewer];
    [self _showViewer:YES];
    [self _showSelection];
}

/// The viewer, or the source under it: the one not shown hidden.
- (void)_showViewer:(BOOL)viewer {
    for (NSView *view in self.view.subviews) {
        view.hidden = (view == self.viewerView) != viewer;
    }
}

- (NSString *)currentText {
    return self.editorTextView.string ?: @"";
}

/// The menus read from the text shown, the menu open before opened again;
/// the pop-up, the Issues; the canvas on the open menu, what was selected
/// selected again where it still is.
- (void)_run {
    NSArray<NSArray<NSNumber *> *> *selected = [self _selectedPaths];
    NSString *text = self.shownText ?: @"";
    UDMenuPlayer *player = self.player;
    // the text always: the canvas's edits are of its characters
    [player loadText:text path:self.item.path menu:player.openMenuName];

    NSPopUpButton *popUp = self.menuPopUp;
    [popUp removeAllItems];
    [popUp addItemsWithTitles:player.menuNames];
    popUp.enabled = player.openMenuName != nil;
    if (player.openMenuName) [popUp selectItemWithTitle:player.openMenuName];
    self.statusTenths = -1;
    [self _showStatus];

    NSMutableArray<UDDiagnosticItem *> *items = [NSMutableArray array];
    for (NSDictionary *d in player.diagnostics) {
        [items addObject:[[UDDiagnosticItem alloc] initWithLine:[d[@"line"] integerValue] column:0
                                                        message:d[@"message"] ?: @""
                                                       severity:[d[@"error"] boolValue] ? UDDiagnosticSeverityError : UDDiagnosticSeverityWarning
                                                         source:UDMenuParseSource]];
    }
    [self.diagnosticStore setDiagnostics:items forSource:UDMenuParseSource];

    [self _designOpenMenu];
    NSMutableArray<UDMenuWindow *> *reselected = [NSMutableArray array];
    for (NSArray<NSNumber *> *path in selected) {
        UDMenuWindow *window = [player.display windowAtPath:path ofFile:self.item.path];
        if (window) [reselected addObject:window];
    }
    [self.canvas select:reselected];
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
    [self _redraw];
}

- (IBAction)restart:(id)sender {
    [self.player restart];
    [self _designOpenMenu];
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
    if (designing) [self showInspectorPaneTitled:@"Layout"];
}

#pragma mark - The canvas

- (void)canvasSelectionDidChange:(id)sender {
    self.pendingKeyword = nil;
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
        NSString *value = [NSString stringWithFormat:@"%@ %@ %@ %@", UDMenuNumberText(r.x), UDMenuNumberText(r.y),
                           UDMenuNumberText(r.w), UDMenuNumberText(r.h)];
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

/// The keyword's edit made in the text (its own undo off: this is the
/// edit), the places recorded of the file's windows moved with it, the
/// text the player's from now on.
- (void)_applyEdit:(UDMenuTextEdit *)edit {
    NSTextView *textView = self.editorTextView;
    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager disableUndoRegistration];
    [textView.textStorage replaceCharactersInRange:edit.range withString:edit.replacement];
    [undoManager enableUndoRegistration];
    [self.player.display followEdit:edit ofFile:self.item.path];
    NSString *text = self.currentText;
    self.shownText = text;
    [self.player keepText:text];
}

- (BOOL)_setKeyword:(NSString *)keyword value:(NSString *)value path:(NSArray<NSNumber *> *)path
              named:(NSString *)name problem:(NSString **)problem {
    UDMenuDisplay *display = self.player.display;
    UDMenuWindow *window = [display windowAtPath:path ofFile:self.item.path];
    if (window == nil) return NO;
    NSData *text = UDMenuTextData(self.currentText);
    UDMenuKeyword *record = [window keywordNamed:keyword];
    NSString *before = record ? [record valueInText:text] : nil;
    if ((value == nil && before == nil) || (value && before && [value isEqualToString:before])) {
        return YES;     // as it is
    }

    if (value) {
        UDMenuTextEdit *edit = [window editSettingKeyword:keyword value:value inText:text];
        NSData *after = [edit applyTo:text];
        if (![window canReadEdit:edit inText:after display:display problem:problem]) return NO;
        [self _applyEdit:edit];
        [window readEdit:edit inText:after display:display];
    } else {
        UDMenuTextEdit *edit = [window editRemovingKeyword:keyword inText:text];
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
    NSData *text = UDMenuTextData(self.currentText);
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
    NSData *text = UDMenuTextData(self.currentText);
    UDMenuTextEdit *edit = [menu editAddingItemText:itemText inText:text];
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
    NSData *text = UDMenuTextData(self.currentText);
    UDMenuTextEdit *edit = [item editRemovingInText:text];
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
    UDMenuTextEdit *edit = [[UDMenuTextEdit alloc] initWithRange:NSMakeRange(location, 0) replacement:change[UDItemText]
                                                    keywordStart:location + [change[UDItemKeywordOffset] unsignedIntegerValue]];
    NSData *after = [edit applyTo:UDMenuTextData(self.currentText)];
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

#pragma mark - The inspector

- (NSArray<UDEditorPane *> *)inspectorPanes {
    if (self.layoutView == nil) return @[];
    if (_panes == nil) {
        _panes = @[
            [UDEditorPane paneWithTitle:@"Layout" letters:@"La" red:0.42 green:0.58 blue:0.40 view:self.layoutView],
            [UDEditorPane paneWithTitle:@"Keywords" letters:@"K" red:0.62 green:0.42 blue:0.68 view:self.keywordsView],
        ];
    }
    return _panes;
}

/// The first selected window, the one the inspector shows.
- (UDMenuWindow *)_shownWindow {
    return self.canvas.selection.firstObject;
}

/// The inspector as the selection is.
- (void)_showSelection {
    UDMenuWindow *window = [self _shownWindow];
    BOOL some = window != nil;

    // Layout
    NSArray<NSTextField *> *fields = @[ self.layoutXField, self.layoutYField, self.layoutWField, self.layoutHField ];
    UDMenuRect r = some ? window.keywordRect : (UDMenuRect){ 0, 0, 0, 0 };
    float values[4] = { r.x, r.y, r.w, r.h };
    for (NSUInteger i = 0; i < fields.count; i++) {
        fields[i].stringValue = some ? UDMenuNumberText(values[i]) : @"";
        fields[i].enabled = some && window.canMoveAndSize;
    }
    self.layoutPlaceholder.hidden = some;

    // Keywords
    NSMutableArray<NSString *> *rows = [NSMutableArray array];
    for (UDMenuKeyword *record in window.keywords) {
        if ([record.keyword caseInsensitiveCompare:@"itemDef"] == NSOrderedSame) continue;
        BOOL seen = NO;
        for (NSString *row in rows) {
            if ([row caseInsensitiveCompare:record.keyword] == NSOrderedSame) seen = YES;
        }
        if (!seen) [rows addObject:record.keyword];
    }
    if (self.pendingKeyword) [rows addObject:self.pendingKeyword];
    self.keywordRows = rows;
    [self.keywordsTable reloadData];

    NSPopUpButton *add = self.addKeywordPopUp;
    while (add.numberOfItems > 1) [add removeItemAtIndex:1];     // the first, the pull-down's title
    for (NSString *keyword in [[window class] keywordNames]) {
        if ([keyword caseInsensitiveCompare:@"itemDef"] == NSOrderedSame) continue;
        [add addItemWithTitle:keyword];
    }
    add.enabled = some;
    self.removeKeywordButton.enabled = some;
}

- (IBAction)layoutChanged:(id)sender {
    UDMenuWindow *first = [self _shownWindow];
    if (first == nil) return;
    UDMenuRect shown = first.keywordRect;
    float d[4] = {
        self.layoutXField.floatValue - shown.x, self.layoutYField.floatValue - shown.y,
        self.layoutWField.floatValue - shown.w, self.layoutHField.floatValue - shown.h,
    };
    if (d[0] == 0 && d[1] == 0 && d[2] == 0 && d[3] == 0) return;
    NSString *name = (d[2] != 0 || d[3] != 0) ? @"Size" : @"Move";
    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager beginUndoGrouping];
    for (UDMenuWindow *window in self.canvas.selection) {
        if (!window.canMoveAndSize) continue;
        UDMenuRect r = window.keywordRect;
        NSString *value = [NSString stringWithFormat:@"%@ %@ %@ %@", UDMenuNumberText(r.x + d[0]), UDMenuNumberText(r.y + d[1]),
                           UDMenuNumberText(MAX(0, r.w + d[2])), UDMenuNumberText(MAX(0, r.h + d[3]))];
        [self setKeyword:@"rect" value:value ofWindow:window named:name problem:NULL];
    }
    [undoManager endUndoGrouping];
    [undoManager setActionName:name];
    [self _showSelection];
}

- (IBAction)addKeyword:(id)sender {
    NSString *keyword = self.addKeywordPopUp.titleOfSelectedItem;
    UDMenuWindow *window = [self _shownWindow];
    if (window == nil || keyword.length == 0) return;
    NSUInteger row = NSNotFound;
    for (NSUInteger i = 0; i < self.keywordRows.count && row == NSNotFound; i++) {
        if ([self.keywordRows[i] caseInsensitiveCompare:keyword] == NSOrderedSame) row = i;
    }
    if (row == NSNotFound) {
        // a row for it, its value to be typed: written once it has one
        self.pendingKeyword = keyword;
        [self _showSelection];
        row = self.keywordRows.count - 1;
    }
    NSTableView *table = self.keywordsTable;
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
    [table editColumn:[table columnWithIdentifier:@"value"] row:(NSInteger)row withEvent:nil select:YES];
}

- (IBAction)removeKeyword:(id)sender {
    NSInteger row = self.keywordsTable.selectedRow;
    UDMenuWindow *window = [self _shownWindow];
    if (window == nil || row < 0 || row >= (NSInteger)self.keywordRows.count) return;
    NSString *keyword = self.keywordRows[(NSUInteger)row];
    if (self.pendingKeyword && [keyword isEqualToString:self.pendingKeyword]) {
        self.pendingKeyword = nil;
    } else {
        [self setKeyword:keyword value:nil ofWindow:window named:[@"Remove " stringByAppendingString:keyword] problem:NULL];
    }
    [self _showSelection];
}

#pragma mark - The keywords' table

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return (NSInteger)self.keywordRows.count;
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if (row < 0 || row >= (NSInteger)self.keywordRows.count) return nil;
    NSString *keyword = self.keywordRows[(NSUInteger)row];
    if ([column.identifier isEqualToString:@"keyword"]) return keyword;
    UDMenuKeyword *record = [[self _shownWindow] keywordNamed:keyword];
    return record ? [record valueInText:UDMenuTextData(self.currentText)] : @"";
}

- (void)tableView:(NSTableView *)tableView setObjectValue:(id)object forTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if (![column.identifier isEqualToString:@"value"] || row < 0 || row >= (NSInteger)self.keywordRows.count) return;
    NSString *keyword = self.keywordRows[(NSUInteger)row];
    UDMenuWindow *window = [self _shownWindow];
    NSString *value = [[object description] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    BOOL pending = self.pendingKeyword && [keyword isEqualToString:self.pendingKeyword];
    if (window == nil || (value.length == 0 && pending)) {
        self.pendingKeyword = nil;
        [self _showSelection];
        return;
    }
    NSString *problem = nil;
    BOOL set = value.length ? [self setKeyword:keyword value:value ofWindow:window named:keyword problem:&problem]
                            : [self setKeyword:keyword value:nil ofWindow:window named:[@"Remove " stringByAppendingString:keyword] problem:&problem];
    self.keywordsProblemField.stringValue = set ? @"" : (problem ?: @"The value does not read.");
    if (!set) NSBeep();
    if (set) self.pendingKeyword = nil;
    [self _showSelection];
}

- (BOOL)tableView:(NSTableView *)tableView shouldEditTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    return [column.identifier isEqualToString:@"value"];
}

#pragma mark - The text

- (void)replaceTextUndoably:(NSString *)text {
    if ([text isEqualToString:self.currentText]) return;
    // a copy: the text view's string is its storage's, which the edit changes
    NSString *before = [self.currentText copy];
    NSTextView *textView = self.editorTextView;
    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager disableUndoRegistration];
    [textView.textStorage replaceCharactersInRange:NSMakeRange(0, textView.textStorage.length) withString:text];
    [undoManager enableUndoRegistration];
    [self forgetTextEdits];
    [undoManager registerUndoWithTarget:self selector:@selector(_restoreSourceText:) object:before];
    [undoManager setActionName:@"Edit Source"];
    [self _takeText:text];
}

- (void)reloadText:(NSString *)text {
    NSTextView *textView = self.editorTextView;
    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager disableUndoRegistration];
    [textView.textStorage replaceCharactersInRange:NSMakeRange(0, textView.textStorage.length) withString:text];
    [undoManager enableUndoRegistration];
    self.fileText = text;
    [self _takeText:text];
}

/// @a text the menus': read and run.
- (void)_takeText:(NSString *)text {
    self.shownText = text;
    [self _run];
}

/// Edit Source undone (or redone): the text before it back.
- (void)_restoreSourceText:(NSString *)text {
    NSString *current = self.shownText ?: @"";
    NSTextView *textView = self.editorTextView;
    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager disableUndoRegistration];
    [textView.textStorage replaceCharactersInRange:NSMakeRange(0, textView.textStorage.length) withString:text];
    [undoManager enableUndoRegistration];
    [self _takeText:text];
    [undoManager registerUndoWithTarget:self selector:@selector(_restoreSourceText:) object:current];
    [undoManager setActionName:@"Edit Source"];
}

#pragma mark - Editor | Source

- (void)setShowsSource:(BOOL)showsSource {
    if (showsSource == _showsSource) return;
    _showsSource = showsSource;
    [self _showViewer:!showsSource];
    if (showsSource) {
        [self.view.window makeFirstResponder:self.editorTextView];
    } else {
        NSString *text = self.currentText;
        if (![text isEqualToString:self.shownText ?: @""]) {
            // the source as edited: one edit, the text's own edits' place
            [self forgetTextEdits];
            NSUndoManager *undoManager = self.document.undoManager;
            [undoManager registerUndoWithTarget:self selector:@selector(_restoreSourceText:) object:self.shownText ?: @""];
            [undoManager setActionName:@"Edit Source"];
            [self _takeText:text];
        }
        [self.view.window makeFirstResponder:self.menuView];
    }
}

@end
