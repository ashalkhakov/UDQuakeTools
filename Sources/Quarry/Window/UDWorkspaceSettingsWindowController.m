#import "UDWorkspaceSettingsWindowController.h"
#import "UDGameWorkspace.h"
#import "UDGameProfile.h"

@interface UDWorkspaceSettingsWindowController ()
@property (nonatomic, strong, readwrite) UDGameWorkspace *scratchWorkspace;
@end

@implementation UDWorkspaceSettingsWindowController

#pragma mark - Scratch workspace

// The workspace may be set before OR after the window loads, so the scratch
// is (re)built from whichever event comes last.
- (void)_rebuildScratchWorkspace {
    if (self.objectController == nil) {
        return; // window not loaded yet; windowDidLoad will call again
    }

    UDGameWorkspace *source = self.workspace;

    NSMutableDictionary *settings = [(source != nil ? source.dictionaryRepresentation : @{}) mutableCopy];
    NSString *folder = source.profileFolder ?: self.profileFolder;
    if (folder) settings[@"profileFolder"] = folder;
    NSString *rootDir = source.rootDirectory ?: @"";
    self.scratchWorkspace = [[UDGameWorkspace alloc] initWithDictionary:settings rootDirectory:rootDir];
    self.objectController.content = self.scratchWorkspace;
}

- (void)windowDidLoad {
    [super windowDidLoad];
    [self _keepWindowWhenClosed];
    [self _rebuildScratchWorkspace];
}

- (void)setWorkspace:(UDGameWorkspace *)workspace {
    _workspace = workspace;
    [self _rebuildScratchWorkspace];
}

- (void)setProfileFolder:(NSString *)profileFolder {
    _profileFolder = [profileFolder copy];
    [self _rebuildScratchWorkspace];
}

#pragma mark - The profiles listed (NSComboBoxDataSource)

- (NSInteger)numberOfItemsInComboBox:(NSComboBox *)comboBox {
    return (NSInteger)[UDGameProfile builtInProfiles].count;
}

- (id)comboBox:(NSComboBox *)comboBox objectValueForItemAtIndex:(NSInteger)index {
    NSArray<UDGameProfile *> *profiles = [UDGameProfile builtInProfiles];
    return index >= 0 && index < (NSInteger)profiles.count ? profiles[(NSUInteger)index].identifier : @"";
}

- (NSUInteger)comboBox:(NSComboBox *)comboBox indexOfItemWithStringValue:(NSString *)string {
    NSUInteger index = [[[UDGameProfile builtInProfiles] valueForKey:@"identifier"] indexOfObject:string];
    return index;
}

- (nullable NSString *)comboBox:(NSComboBox *)comboBox completedString:(NSString *)string {
    for (UDGameProfile *profile in [UDGameProfile builtInProfiles]) {
        if (string.length > 0 && [profile.identifier hasPrefix:string]) return profile.identifier;
    }
    return nil;
}

/// One picked from the list: the scratch's at once (the binding takes the
/// field's text only when editing ends).
- (void)comboBoxSelectionDidChange:(NSNotification *)notification {
    NSInteger index = self.profileComboBox.indexOfSelectedItem;
    NSArray<UDGameProfile *> *profiles = [UDGameProfile builtInProfiles];
    if (index >= 0 && index < (NSInteger)profiles.count) self.scratchWorkspace.profileName = profiles[(NSUInteger)index].identifier;
}

// GNUstep's NSWindowController has a document's window released when it
// closes (Cocoa's does not), freeing it under this controller, which owns
// it: closing the settings and letting the controller go later crashed.
- (void)_keepWindowWhenClosed {
    if (self.isWindowLoaded) self.window.releasedWhenClosed = NO;
}

#pragma mark - OK / Cancel

- (IBAction)ok:(id)sender {
    // Commit any in-flight field editing into the scratch object first.
    if (![self.window makeFirstResponder:nil]) {
        [self.window endEditingFor:nil];
    }
    [self.objectController commitEditing];

    if (![self _validateScratch]) {
        return; // keep the dialog up so the user can fix it
    }

    [self _finishWithResult:NSModalResponseOK];
}

- (IBAction)cancel:(id)sender {
    [self.objectController discardEditing];
    [self _finishWithResult:NSModalResponseCancel];
}

- (void)_finishWithResult:(NSModalResponse)result {
    _result = result;
    id target = self.target;
    self.target = nil;          // once: closing the window below is no cancel
    [[NSNotificationCenter defaultCenter] removeObserver:self name:NSWindowWillCloseNotification object:self.window];
    [self.window orderOut:nil];
    [NSApp sendAction:self.action to:target from:self];
}

- (void)setTarget:(id)target {
    _target = target;
    if (target != nil) {
        // A plain window's close button is its Cancel.
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_windowWillClose:)
                                                     name:NSWindowWillCloseNotification object:self.window];
    }
}

- (void)_windowWillClose:(NSNotification *)notification {
    if (self.target != nil) [self cancel:nil];
}

- (BOOL)_validateScratch {
    UDGameWorkspace *scratch = self.scratchWorkspace;
    NSString *basepath = scratch.fs_basepath;
    NSString *game = scratch.fs_game;

    if (scratch.profileError != nil) {
        [self _showValidationAlert:@"The game profile does not load."
                              text:scratch.profileError.localizedDescription];
        return NO;
    }

    if (basepath.length == 0) {
        [self _showValidationAlert:@"Game folder required"
                              text:@"Please select the game's installation directory."];
        return NO;
    }

    if (game.length == 0) {
        [self _showValidationAlert:@"Mod folder required"
                              text:@"Please select the mod directory (e.g. base)."];
        return NO;
    }

    NSString *gamedir = scratch.gamedir.length > 0 ? scratch.gamedir : @"base";
    NSString *basePathWithGameDir = [basepath stringByAppendingPathComponent:gamedir];
    if (![[NSFileManager defaultManager] fileExistsAtPath:basePathWithGameDir]) {
        [self _showValidationAlert:[NSString stringWithFormat:@"The selected folder should contain at least the '%@' directory.", gamedir]
                              text:@"Please select the game's installation directory."];
        return NO;
    }

    if (![game isEqualToString:gamedir] &&
        ![[NSFileManager defaultManager] fileExistsAtPath:[basepath stringByAppendingPathComponent:game]]) {
        [self _showValidationAlert:@"The selected folder should contain the mod directory."
                              text:@"Please select the mod directory."];
        return NO;
    }

    return YES;
}

- (void)_showValidationAlert:(NSString *)message text:(NSString *)informativeText {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = message;
    alert.informativeText = informativeText;
    [alert addButtonWithTitle:@"OK"];
#if defined(__APPLE__)
    [alert beginSheetModalForWindow:self.window completionHandler:nil];
#else
    // GNUstep: NSAlert's sheet path (-beginSheetModalForWindow:…) frees the
    // alert panel with DESTROY(_window) after the modal ends. The Eau theme
    // swizzles _setupPanel and installs its panel WITHOUT the +1 ownership
    // GNUstep's teardown expects, so the sheet path double-releases the panel
    // → use-after-free → segfault at the next autorelease-pool drain (this
    // was the "crashes shortly after the tree appears" Linux crash). The
    // theme fully covers -runModal, which is therefore safe — and GNUstep
    // renders sheets as modal panels anyway, so nothing is lost visually.
    [alert runModal];
#endif
}

#pragma mark - Path pickers

// The pickers write straight into the scratch workspace via KVC; the bound
// text fields update themselves.
- (void)_chooseDirectoryForSettingKey:(NSString *)key title:(NSString *)title message:(NSString *)message {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseFiles = NO;
    panel.canChooseDirectories = YES;
    panel.allowsMultipleSelection = NO;
    panel.canCreateDirectories = NO;
    panel.title = title;
    panel.message = message;
    panel.prompt = @"Select";

    NSString *current = [self.scratchWorkspace valueForKey:key];
    panel.directoryURL = [NSURL fileURLWithPath:current.length > 0 ? current : NSHomeDirectory()];

    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        if (result == NSModalResponseOK) {
            NSURL *url = panel.URLs.firstObject;
            if (url != nil) {
                [self.scratchWorkspace setValue:url.path forKey:key];
            }
        }
    }];
}

- (IBAction)selectBasePath:(id)sender {
    [self _chooseDirectoryForSettingKey:@"fs_basepath"
                                  title:@"Select Doom 3 Folder"
                                message:@"Choose the main Doom 3 installation directory (the one that contains base/, d3xp/, etc.)"];
}

- (IBAction)selectSavePath:(id)sender {
    [self _chooseDirectoryForSettingKey:@"fs_savepath"
                                  title:@"Select Save Path"
                                message:@"Choose the directory modified decl files are written to (fs_savepath)."];
}

- (IBAction)selectHomePath:(id)sender {
    [self _chooseDirectoryForSettingKey:@"fs_homepath"
                                  title:@"Select Home Path"
                                message:@"Choose the per-user game data directory (fs_homepath)."];
}

- (IBAction)selectCDPath:(id)sender {
    [self _chooseDirectoryForSettingKey:@"fs_cdpath"
                                  title:@"Select CD Path"
                                message:@"Choose the secondary read-only data directory (fs_cdpath)."];
}

- (IBAction)selectProfile:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseFiles = YES;
    panel.canChooseDirectories = NO;
    panel.allowsMultipleSelection = NO;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    panel.allowedFileTypes = @[ @"json" ];      // GNUstep has no allowedContentTypes
#pragma clang diagnostic pop
    panel.title = @"Select the Game Profile";
    panel.message = @"Choose the mod's game profile (.json): its decls, and which of its files are in which format.";
    panel.prompt = @"Select";
    NSString *folder = self.scratchWorkspace.profileFolder;
    panel.directoryURL = [NSURL fileURLWithPath:folder.length > 0 ? folder : NSHomeDirectory()];
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        NSURL *url = panel.URLs.firstObject;
        if (result != NSModalResponseOK || url == nil) return;
        self.scratchWorkspace.profileName = [self _profileNameOfPath:url.path];
    }];
}

/// @a path as "game" names it: relative to the project's folder when it is
/// in it, else whole.
- (NSString *)_profileNameOfPath:(NSString *)path {
    NSString *folder = self.scratchWorkspace.profileFolder.stringByStandardizingPath;
    NSString *file = path.stringByStandardizingPath;
    if (folder.length > 0 && [file hasPrefix:[folder stringByAppendingString:@"/"]]) return [file substringFromIndex:folder.length + 1];
    return file;
}

- (IBAction)selectGameExecutable:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseFiles = YES;
    panel.canChooseDirectories = NO;
    panel.allowsMultipleSelection = NO;
    panel.title = @"Select the Game";
    panel.message = @"Choose the game the scripts are debugged in (dhewm3, or its application).";
    panel.prompt = @"Select";
    NSString *current = self.scratchWorkspace.gameExecutable;
    panel.directoryURL = [NSURL fileURLWithPath:current.length > 0 ? current.stringByDeletingLastPathComponent : NSHomeDirectory()];
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        NSURL *url = panel.URLs.firstObject;
        if (result == NSModalResponseOK && url != nil) self.scratchWorkspace.gameExecutable = url.path;
    }];
}

@end
