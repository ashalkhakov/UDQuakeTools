#import <AppKit/AppKit.h>

@class UDGameWorkspace;

NS_ASSUME_NONNULL_BEGIN

/**
 * The workspace settings window (used both when creating a new workspace and
 * from File > Workspace Settings… on an open one), a plain window.
 *
 * All controls are BOUND (through the objectController) to a scratch
 * UDGameWorkspace built from the source workspace's dictionaryRepresentation, so
 * this controller carries no per-setting code at all — adding a setting means
 * adding a control to the xib and binding it to selection.<property>.
 *
 * The controller itself never touches the real workspace: OK only validates
 * the scratch and ends the dialog, sending its action to its target, with
 * -result saying which button ended it. The CALLER applies
 * `scratchWorkspace.dictionaryRepresentation` via
 * -[UDGameWorkspace applySettingsFromDictionary:] (and restarts the workspace if
 * it was already running).
 */
@interface UDWorkspaceSettingsWindowController : NSWindowController <NSComboBoxDataSource, NSComboBoxDelegate>

@property (strong) IBOutlet NSObjectController *objectController;
/// The game profile ("game"): the built-in ones listed (it their data
/// source), a mod's profile file typed or chosen.
@property (weak) IBOutlet NSComboBox *profileComboBox;

/** The folder a profile file's path is relative to when there is no
 *  workspace yet: the one a new workspace is made in. */
@property (nonatomic, copy, nullable) NSString *profileFolder;

/** The workspace whose settings it edits a copy of; set before or after the
 *  window loads. */
@property (nonatomic, strong, nullable) UDGameWorkspace *workspace;

/** The scratch copy being edited. Valid after the window has loaded. */
@property (nonatomic, strong, readonly, nullable) UDGameWorkspace *scratchWorkspace;

/** OK, Cancel and closing the window send @a action to @a target (with
 *  this controller). */
@property (nonatomic, weak, nullable) id target;
@property (nonatomic, nullable) SEL action;

/** How the dialog ended: NSModalResponseOK or NSModalResponseCancel. */
@property (nonatomic, readonly) NSModalResponse result;

- (IBAction)ok:(id)sender;
- (IBAction)cancel:(id)sender;

- (IBAction)selectBasePath:(id)sender;
- (IBAction)selectSavePath:(id)sender;
- (IBAction)selectHomePath:(id)sender;
- (IBAction)selectCDPath:(id)sender;
/// A mod's profile file (.json): its path relative to the project's
/// folder when it is in it.
- (IBAction)selectProfile:(id)sender;
/// The game scripts are debugged in: an application, or a program.
- (IBAction)selectGameExecutable:(id)sender;

@end

NS_ASSUME_NONNULL_END
