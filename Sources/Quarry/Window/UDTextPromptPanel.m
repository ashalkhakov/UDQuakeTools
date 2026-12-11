#import "UDTextPromptPanel.h"

@implementation UDTextPromptPanel

+ (NSString *)runModalPromptWithTitle:(NSString *)title
                              message:(NSString *)message
                         initialValue:(NSString *)initialValue
                        okButtonTitle:(NSString *)okButtonTitle {
    UDTextPromptPanel *prompt = [[self alloc] initWithTitle:title
                                                    message:message
                                               initialValue:initialValue
                                              okButtonTitle:okButtonTitle];
    return [prompt _runPrompt];
}

- (instancetype)initWithTitle:(NSString *)title
                      message:(NSString *)message
                 initialValue:(NSString *)initialValue
                okButtonTitle:(NSString *)okButtonTitle {
    // its XIB from the bundle it is in (UDCode's UDQuakeTools extension's), not the app's
    NSBundle *bundle = [NSBundle bundleForClass:[UDTextPromptPanel class]];
    self = [super initWithWindowNibPath:[bundle pathForResource:@"UDTextPrompt" ofType:@"nib"]
                                            ?: [bundle pathForResource:@"UDTextPrompt" ofType:@"xib"]
                                  owner:self];
    if (self) {
        NSWindow *window = self.window;     // loads the XIB
        window.title = title ?: @"";
        self.messageField.stringValue = message ?: @"";
        self.inputField.stringValue = initialValue ?: @"";
        if (okButtonTitle.length) self.okButton.title = okButtonTitle;
    }
    return self;
}

- (NSString *)_runPrompt {
    NSWindow *window = self.window;
    [window center];
    [window makeFirstResponder:self.inputField];
    [window makeKeyAndOrderFront:nil];
    NSModalResponse response = [NSApp runModalForWindow:window];
    [window orderOut:nil];
    return response == NSModalResponseOK ? self.inputField.stringValue : nil;
}

- (IBAction)ok:(id)sender {
    [NSApp stopModalWithCode:NSModalResponseOK];
}

- (IBAction)cancel:(id)sender {
    [NSApp stopModalWithCode:NSModalResponseCancel];
}

@end
