/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDTextPreviewController — NSWindowController for a simple, read-only
 * text preview sheet (UDTextPreview.xib).
 */

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface UDTextPreviewController : NSWindowController

@property (nonatomic, strong) IBOutlet NSTextView *textView;
@property (nonatomic, weak) IBOutlet NSTextField *titleLabel;

- (instancetype)initWithText:(NSString *)text title:(NSString *)title;

- (IBAction)closePreview:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
