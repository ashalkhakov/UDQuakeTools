/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDShaderEditorViewController.h — an idTech 3 shader's editor (Quake 3,
 * RTCW, Jedi Academy).
 */

#import "UDDeclEditorViewController.h"

@class UDDeclShader, UDShaderParser, UDShaderPreview, UDTransportController;

NS_ASSUME_NONNULL_BEGIN

/**
 * A shader's editor, in the window's three panes as the material's: in the
 * centre the shader playing as the game draws it (UDShaderPreview), with
 * its time controls, and its stages (chosen, added, taken off, dragged
 * into another order); in the inspector, a pane of the shader's keywords (its
 * surfaceparms a list of its game's) and one of the selected stage's. The
 * keywords of a game other than the shader's are not shown. Edits put a
 * keyword in, change it or take it out; the rest of the text stays as it
 * was. What its game's ParseShader says of it, an image it would not find
 * among them, is in the Issues tab. Laid out in UDShaderEditorView.xib.
 */
@interface UDShaderEditorViewController : UDDeclEditorViewController <NSTableViewDataSource, NSTableViewDelegate, UDInspecting>

@property (nonatomic, readonly, nullable) UDDeclShader *shader;
/// ParseShader of the text as it is now.
@property (nonatomic, strong, readonly, nullable) UDShaderParser *parser;

@property (strong) IBOutlet NSArrayController *stagesController;
@property (weak) IBOutlet NSTableView *stagesTable;
/// The surfaceparms its game knows, each checked when the shader has it.
@property (weak) IBOutlet NSTableView *surfaceParmsTable;
/// What the game finds for the selected stage's image, and its picture.
@property (weak) IBOutlet NSTextField *previewLabel;
@property (weak) IBOutlet NSImageView *stageImageView;
/// The preview, drawn in shaderPreviewView (or GL over it), its time
/// controls in transportView, what it does not draw in previewNotesLabel.
@property (nonatomic, strong, readonly, nullable) UDShaderPreview *preview;
@property (nonatomic, strong, readonly, nullable) UDTransportController *transport;
@property (weak) IBOutlet NSImageView *shaderPreviewView;
@property (weak) IBOutlet NSView *transportView;
@property (weak) IBOutlet NSTextField *previewNotesLabel;
/// The inspector's panes: Shader, the shader's keywords
/// (documentInspectorView), and Stage, the selected stage's (inspectorView:
/// inspectorTabs' "stage" page, or "none"), each scrolled.
@property (strong) IBOutlet NSView *documentInspectorView;
@property (strong) IBOutlet NSView *inspectorView;
@property (weak) IBOutlet NSTabView *inspectorTabs;
@property (weak) IBOutlet NSScrollView *shaderScroll;
@property (weak) IBOutlet NSScrollView *stageScroll;
/// Each game's own keywords (UDInspectorGroupViews, shown for the dialect
/// their shownFor names: the shader's, -[UDDeclShader ud_dialectName]).
@property (weak) IBOutlet NSView *rtcwShaderGroup;
@property (weak) IBOutlet NSView *jkaShaderGroup;
@property (weak) IBOutlet NSView *rtcwStageGroup;
@property (weak) IBOutlet NSView *jkaStageGroup;

/// + adds an image stage, last; - takes the selected one off.
- (IBAction)addOrRemoveStage:(nullable id)sender;
/// Adds a stage, last: an image (tag 1), the lightmap (2), the lightmap
/// filtering what is under it (3), an environment map (4).
- (IBAction)addStage:(nullable id)sender;
/// Moves the selected stage up (segment 0) or down (1).
- (IBAction)moveStage:(nullable id)sender;
/// The stage at @a index to before row @a row (a drag's drop above it),
/// selected after; NO where that is where it is.
- (BOOL)moveStageAtIndex:(NSUInteger)index toRow:(NSUInteger)row;
/// The selected stage's text to the pasteboard; a stage's text from it,
/// after the selection.
- (IBAction)copy:(nullable id)sender;
- (IBAction)paste:(nullable id)sender;

/// The Stage pane shown (a click in the list).
- (IBAction)showSelectionInspector:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
