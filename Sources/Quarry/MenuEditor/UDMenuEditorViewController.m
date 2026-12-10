/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuEditorViewController.m
 */

#import "UDMenuEditorViewController.h"
#import "UDMenuPlayer.h"
#import "UDMenuView.h"
#import "UDWorkspaceItem.h"
#import "UDTextFileDocument.h"
#import <UDCodeKit/UDDiagnosticStore.h>

static UDDiagnosticSource const UDMenuParseSource = @"menu";

@interface UDMenuEditorViewController ()
@property (nonatomic, strong, readwrite, nullable) UDMenuPlayer *player;
/// The text as the file has it (the source's when the tab opened).
@property (nonatomic, copy, nullable) NSString *fileText;
/// The text the menus were last read from.
@property (nonatomic, copy, nullable) NSString *shownText;
/// The time the status last showed (in tenths of a second).
@property (nonatomic) int statusTenths;
@end

@implementation UDMenuEditorViewController

@synthesize showsSource = _showsSource;

- (void)viewDidLoad {
    [super viewDidLoad];
    if (self.item == nil) return;

    [[NSBundle bundleForClass:[UDMenuEditorViewController class]] loadNibNamed:@"UDMenuViewerView" owner:self topLevelObjects:nil];
    self.player = [[UDMenuPlayer alloc] initWithWorkspace:self.workspace];
    self.player.target = self;
    self.player.action = @selector(playerDidDrawFrame:);
    self.menuView.player = self.player;
    self.fileText = self.editorTextView.string;
    self.shownText = self.fileText;
    [self _run];

    // The running menus over the source, which is under them all along
    NSView *viewer = self.viewerView;
    viewer.frame = self.view.bounds;
    viewer.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self.view addSubview:viewer];
    [self _showViewer:YES];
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

/// The menus read from the text shown (the file's own where it is the
/// file's), the menu open before opened again; the pop-up, the Issues.
- (void)_run {
    NSString *text = self.shownText ?: @"";
    UDMenuPlayer *player = self.player;
    [player loadText:[text isEqualToString:self.fileText ?: @""] ? nil : text path:self.item.path menu:player.openMenuName];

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

#pragma mark - Actions

- (IBAction)chooseMenu:(id)sender {
    NSString *name = self.menuPopUp.titleOfSelectedItem;
    if (name.length) [self.player openMenuNamed:name];
}

- (IBAction)restart:(id)sender {
    [self.player restart];
    self.statusTenths = -1;
    [self _showStatus];
}

- (IBAction)togglePlaying:(id)sender {
    self.player.playing = !self.player.playing;
    self.playButton.title = self.player.playing ? @"Pause" : @"Run";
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
