#import <AppKit/AppKit.h>

@class UDGameWorkspace;
@class UDWorkspaceItem;

NS_ASSUME_NONNULL_BEGIN

@class UDBaseDocument;

/// What shows an editor and its panes, and the files it asks for: Quarry's
/// workspace window, or UDCode's through the UDQuakeTools extension.
@protocol UDEditorHosting <NSObject>
@optional
- (void)showInspectorPaneTitled:(NSString *)title;
/// A game file's tab (@a path the game's), its line's range selected.
- (void)openFileAtPath:(NSString *)path line:(NSInteger)line character:(NSInteger)character length:(NSInteger)length;
@end

/**
 * Protocol / base class all editor view controllers must conform to.
 * The workspace window controller embeds -view into an NSTabViewItem.
 */
@interface UDBaseEditorViewController : NSViewController

/** The file item being edited/viewed. Set before the view is loaded. */
@property (nonatomic, strong, nullable) UDWorkspaceItem *item;
@property (nonatomic, weak) UDGameWorkspace *workspace;

/**
 * The backing document of this editor, if it has one. Subclasses that
 * declare a typed `document` property (text editor, PDA editor, image
 * viewer) are picked up automatically; editors without a document return
 * nil. This is what the Save / Save All / Save As menu plumbing talks to.
 */
@property (nonatomic, readonly, nullable) __kindof UDBaseDocument *editorDocument;

/**
 * Factory: returns the right editor view controller subclass for the given file item,
 * using the fileUTI to dispatch.
 */
+ (instancetype)editorViewControllerForWorkspaceItem:(UDWorkspaceItem *)item inWorkspace:(UDGameWorkspace *)workspace;

/// The structured editor of a decl of @a type (a declType_t), Nil for a
/// type edited as text.
+ (nullable Class)editorClassForDeclType:(int)type;

/// The language mode a decl of @a type (a declType_t) has as text: an
/// idTech 3 shader's own grammar, the decl grammar for the rest.
+ (NSString *)languageForDeclType:(int)type;

/// The inspector's pane of @a title shown, when this editor's are the
/// window's (a click on a stage shows the Stage pane): its host's, when it
/// has one, else its window controller's.
- (void)showInspectorPaneTitled:(NSString *)title;

/// What shows it and its panes, when not its window controller (UDCode's
/// window, through the UDQuakeTools extension's UQEditorHost): asked to
/// -showInspectorPaneTitled:.
@property (nonatomic, weak, nullable) id<UDEditorHosting> host;

@end

/**
 * An editor with its text beside it: Editor | Source in the workspace
 * window switches between them (a structured decl editor's, a GUI's).
 */
@protocol UDSourceRepresenting <NSObject>
/// The text in place of the editor. Setting NO may leave it up (text the
/// editor cannot take); the switch shows what it is.
@property (nonatomic) BOOL showsSource;
@end

/**
 * A tab of a side pane of the workspace window that an editor brings with
 * it: a navigator on the left (a GUI's windows), an inspector on the right
 * (a GUI's state, its log); its badge in the pane's tab bar.
 */
@interface UDEditorPane : NSObject
+ (instancetype)paneWithTitle:(NSString *)title letters:(NSString *)letters
                          red:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue view:(NSView *)view;
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSString *letters;
@property (nonatomic, readonly) CGFloat red, green, blue;
@property (nonatomic, strong, readonly) NSView *view;
/// Its tab's icon: its letters on a badge of its colour.
@property (nonatomic, readonly) NSImage *badge;
@end

/// An editor with tabs in the right pane while it is the selected one.
@protocol UDInspecting <NSObject>
@property (nonatomic, readonly) NSArray<UDEditorPane *> *inspectorPanes;
@end

/// An editor with tabs in the left pane, after the navigators that are
/// always there, while it is the selected one (Xcode's document outline).
@protocol UDNavigating <NSObject>
@property (nonatomic, readonly) NSArray<UDEditorPane *> *navigatorPanes;
@end

/**
 * GNUstep layout hardening. gnustep-gui's NSScrollView has no re-entrancy
 * guard around scroller auto-hiding: _autohideScrollers → tile → clip-view
 * setFrame: → the document view re-wraps (NSTextView height follows width)
 * → reflectScrolledClipView: → _autohideScrollers flips the scroller back —
 * an unbounded recursion (stack overflow) whenever content size sits on the
 * show/hide boundary, which the Eau theme's scroller width makes easy to
 * hit. Turning auto-hide off removes the oscillation structurally. No-op on
 * macOS, where auto-hiding is safe.
 */
@interface NSView (UDGNUstepLayoutFixes)
- (void)ud_disableScrollerAutohideRecursively;
@end

NS_ASSUME_NONNULL_END
