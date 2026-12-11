#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

/**
 * A small reusable one-line text prompt dialog: title, explanatory message,
 * a text field, and OK/Cancel buttons, run as a modal window. Its window
 * is UDTextPrompt.xib (a plain modal window rather than an NSAlert with an
 * accessory view, which GNUstep's alerts do not lay out).
 *
 * Used by Save As… to ask for the new decl name; reusable anywhere a single
 * string needs prompting.
 */
@interface UDTextPromptPanel : NSWindowController

/**
 * Runs the prompt modally. Returns the entered string (unvalidated,
 * untrimmed — the caller decides what's acceptable), or nil on cancel.
 */
+ (nullable NSString *)runModalPromptWithTitle:(NSString *)title
                                       message:(nullable NSString *)message
                                  initialValue:(nullable NSString *)initialValue
                                 okButtonTitle:(NSString *)okButtonTitle;

/// The prompt, its window loaded and filled in, not yet run.
- (instancetype)initWithTitle:(NSString *)title
                      message:(nullable NSString *)message
                 initialValue:(nullable NSString *)initialValue
                okButtonTitle:(nullable NSString *)okButtonTitle;

@property (nonatomic, weak) IBOutlet NSTextField *messageField;
@property (nonatomic, weak) IBOutlet NSTextField *inputField;
@property (nonatomic, weak) IBOutlet NSButton *okButton;

- (IBAction)ok:(nullable id)sender;
- (IBAction)cancel:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
