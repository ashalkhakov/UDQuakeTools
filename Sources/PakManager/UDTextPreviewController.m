/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDTextPreviewController implementation.
 */

#import "UDTextPreviewController.h"

@implementation UDTextPreviewController

- (instancetype)initWithText:(NSString *)text title:(NSString *)title {
    // its XIB from the bundle it is in (UDCode's UDQuakeTools extension's), not the app's
    NSBundle *bundle = [NSBundle bundleForClass:[UDTextPreviewController class]];
    self = [super initWithWindowNibPath:[bundle pathForResource:@"UDTextPreview" ofType:@"nib"]
                                            ?: [bundle pathForResource:@"UDTextPreview" ofType:@"xib"]
                                  owner:self];
    if (self) {
        NSWindow *window = self.window;     // loads the XIB
        window.title = title;
        _titleLabel.stringValue = [NSString stringWithFormat:@"Viewing: %@", title];
        _textView.textContainer.containerSize = NSMakeSize(_textView.textContainer.containerSize.width, FLT_MAX);
        _textView.textContainer.widthTracksTextView = YES;
        _textView.string = text;
        _textView.font = [NSFont userFixedPitchFontOfSize:11];
    }
    return self;
}

- (IBAction)closePreview:(id)sender {
    [NSApp endSheet:[self window]];
    [[self window] orderOut:nil];
}

@end
