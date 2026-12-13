/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDStructuredTextEditorViewController.m
 */

#import "UDStructuredTextEditorViewController.h"
#import "UDBaseDocument.h"
#import <UDCodeKit/UDDiagnosticStore.h>

NSString *const UDIssueLine = @"line";
NSString *const UDIssueMessage = @"message";
NSString *const UDIssueError = @"error";

@interface UDStructuredTextEditorViewController ()
@property (nonatomic, readwrite, copy, nullable) NSString *shownText;
@end

@implementation UDStructuredTextEditorViewController

@synthesize showsSource = _showsSource;

- (NSString *)viewerNibName {
    return @"";
}

- (void)viewDidLoad {
    [super viewDidLoad];
    if (self.item == nil) return;

    [[NSBundle bundleForClass:[UDStructuredTextEditorViewController class]] loadNibNamed:self.viewerNibName owner:self topLevelObjects:nil];
    [self viewerDidLoad];
    self.shownText = self.editorTextView.string;
    [self readText:self.shownText ?: @""];

    // the view over the source, which is under it all along
    NSView *viewer = self.viewerView;
    viewer.frame = self.view.bounds;
    viewer.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self.view addSubview:viewer];
    [self _showViewer:YES];
}

- (void)viewerDidLoad {
}

- (void)readText:(NSString *)text {
}

- (NSView *)viewerFirstResponder {
    return nil;
}

/// The view, or the source under it: the one not shown hidden.
- (void)_showViewer:(BOOL)viewer {
    for (NSView *view in self.view.subviews) {
        view.hidden = (view == self.viewerView) != viewer;
    }
}

- (NSString *)currentText {
    return self.editorTextView.string ?: @"";
}

- (NSData *)currentTextData {
    return UDLatin1Data(self.currentText);
}

- (void)applyTextEdit:(UDTextEdit *)edit {
    NSTextView *textView = self.editorTextView;
    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager disableUndoRegistration];
    [textView.textStorage replaceCharactersInRange:edit.range withString:edit.replacement];
    [undoManager enableUndoRegistration];
    self.shownText = self.currentText;
}

- (void)setIssues:(NSArray<NSDictionary *> *)issues source:(NSString *)source {
    NSMutableArray<UDDiagnosticItem *> *items = [NSMutableArray array];
    for (NSDictionary *issue in issues) {
        [items addObject:[[UDDiagnosticItem alloc] initWithLine:[issue[UDIssueLine] integerValue] column:0
                                                        message:issue[UDIssueMessage] ?: @""
                                                       severity:[issue[UDIssueError] boolValue] ? UDDiagnosticSeverityError : UDDiagnosticSeverityWarning
                                                         source:source]];
    }
    [self.diagnosticStore setDiagnostics:items forSource:source];
}

#pragma mark - The text

- (void)replaceTextUndoably:(NSString *)text {
    if ([text isEqualToString:self.currentText]) return;
    // a copy: the text view's string is its storage's, which the edit changes
    NSString *before = [self.currentText copy];
    [self _setText:text];
    [self forgetTextEdits];
    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager registerUndoWithTarget:self selector:@selector(_restoreSourceText:) object:before];
    [undoManager setActionName:@"Edit Source"];
    [self _takeText:text];
}

- (void)reloadText:(NSString *)text {
    [self _setText:text];
    [self _takeText:text];
}

/// The text view's text made @a text, not an edit of its own.
- (void)_setText:(NSString *)text {
    NSTextView *textView = self.editorTextView;
    NSUndoManager *undoManager = self.document.undoManager;
    [undoManager disableUndoRegistration];
    [textView.textStorage replaceCharactersInRange:NSMakeRange(0, textView.textStorage.length) withString:text];
    [undoManager enableUndoRegistration];
}

/// @a text the view's: read and shown.
- (void)_takeText:(NSString *)text {
    self.shownText = text;
    [self readText:text];
}

/// Edit Source undone (or redone): the text before it back.
- (void)_restoreSourceText:(NSString *)text {
    NSString *current = self.shownText ?: @"";
    [self _setText:text];
    [self _takeText:text];
    NSUndoManager *undoManager = self.document.undoManager;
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
        NSView *responder = self.viewerFirstResponder;
        if (responder) [self.view.window makeFirstResponder:responder];
    }
}

@end
