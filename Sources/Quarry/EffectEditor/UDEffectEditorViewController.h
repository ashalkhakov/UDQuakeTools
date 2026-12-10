/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectEditorViewController.h — a Jedi Academy effect file
 * (effects/…/(name).efx) as its primitives, each over the effect's time,
 * the effect playing as the game plays it (UDEffectPreview). The
 * inspector's Effect pane is the file's own key, its Primitive pane the
 * chosen primitive's, as the shader editor's: a column of titled groups,
 * each key a row of fields of its numbers (a range's min and max, a
 * vector's x, y, z), colours, ticked flags or lists of names (with a
 * picker), only those the primitive's type is made with
 * (UDEffectDialect's keysReadByType:). Each edit writes its tokens and
 * nothing else (UDEffectFile's), one Undo, and the effect plays again as
 * it now is, at the time it was at. What either game prints reading the
 * file is in the tab's Issues.
 */

#import "UDStructuredTextEditorViewController.h"
#import "UDBaseEditorViewController.h"

@class UDEffectFile, UDEffectDialect, UDEffectPreview, UDEffectTimelineView, UDEffectStageView, UDTransportController,
    UDGPGroup, UDInspectorColumnView;

NS_ASSUME_NONNULL_BEGIN

/// The tab's issues' source: what the games printed reading the file.
extern NSString *const UDEffectSource;

@interface UDEffectEditorViewController : UDStructuredTextEditorViewController
    <UDInspecting, NSTableViewDataSource, NSTableViewDelegate>

// The view (UDEffectView.xib)
@property (weak) IBOutlet NSTableView *primitivesTable;
@property (weak) IBOutlet NSPopUpButton *addPrimitivePopUp;
@property (weak) IBOutlet NSButton *removePrimitiveButton;
@property (weak) IBOutlet NSButton *duplicatePrimitiveButton;
@property (weak) IBOutlet UDEffectStageView *stageView;
@property (weak) IBOutlet NSImageView *previewImageView;
@property (weak) IBOutlet NSView *transportView;
@property (weak) IBOutlet UDEffectTimelineView *timelineView;
@property (weak) IBOutlet NSPopUpButton *dialectPopUp;
@property (weak) IBOutlet NSButton *floorButton;
@property (weak) IBOutlet NSTextField *statusField;
// The inspector's Effect pane: the file's own key (repeatDelay)
@property (strong) IBOutlet NSView *effectView;
@property (weak) IBOutlet UDInspectorColumnView *effectColumn;
@property (weak) IBOutlet NSTextField *effectSummaryField;
@property (weak) IBOutlet NSTextField *effectProblemField;
// and its Primitive pane: the chosen primitive's keys, its value groups, its flags
@property (strong) IBOutlet NSView *primitiveView;
@property (weak) IBOutlet NSScrollView *primitiveScroll;
@property (weak) IBOutlet UDInspectorColumnView *primitiveColumn;
@property (weak) IBOutlet NSTextField *primitiveTitleField;
@property (weak) IBOutlet NSTextField *primitiveSummaryField;
@property (weak) IBOutlet NSTextField *noPrimitiveField;
@property (weak) IBOutlet NSTextField *primitiveProblemField;

/// The file as read (and edited since).
@property (nonatomic, readonly, nullable) UDEffectFile *effectFile;
/// Which game's words it offers and plays (multiplayer's at first).
@property (nonatomic, readonly) UDEffectDialect *dialect;
@property (nonatomic, readonly, nullable) UDEffectPreview *preview;
@property (nonatomic, readonly, nullable) UDTransportController *transport;

/// The chosen primitive's group, nil for none (the effect's keys shown).
@property (nonatomic, readonly, nullable) UDGPGroup *selectedPrimitive;
/// The primitive at @a index chosen (-1: none).
- (void)selectPrimitiveAtIndex:(NSInteger)index;

/// @a key of @a group made @a value (a list's, its values: comma-separated),
/// one Undo; NO, and why, where it cannot be.
- (BOOL)setValue:(NSString *)value ofKey:(NSString *)key inGroup:(UDGPGroup *)group
         problem:(NSString *_Nullable *_Nullable)problem;
/// @a key of the chosen primitive (of its value group @a groupName: rgb,
/// alpha, …; nil, its own) made @a value, under the name it is written
/// with (vel for velocity); nil takes it out. The value group is added
/// for it, and taken out with its last key. One Undo.
- (BOOL)setValue:(nullable NSString *)value ofKey:(NSString *)key inValueGroup:(nullable NSString *)groupName
         problem:(NSString *_Nullable *_Nullable)problem;
/// The flag @a name in or out of @a key ("flags", "spawnFlags", a value
/// group's "flags"; materialImpact's "shellsound") of the chosen primitive
/// (its value group @a groupName), one Undo.
- (BOOL)setFlag:(NSString *)name of:(NSString *)key inValueGroup:(nullable NSString *)groupName on:(BOOL)on;
/// The names of the chosen primitive's @a key (shaders, sounds, playfx, …),
/// and them made @a names (none: the key taken out), one Undo.
- (NSArray<NSString *> *)namesOfList:(NSString *)key;
- (BOOL)setNames:(NSArray<NSString *> *)names ofList:(NSString *)key;

/// A field's number (or name) written; a well's colour; a flag ticked.
- (IBAction)changeValue:(nullable id)sender;
- (IBAction)setColorOfWell:(nullable id)sender;
- (IBAction)changeFlag:(nullable id)sender;
/// A list's: a name picked and added; the chosen one taken out; another
/// picked for the chosen one.
- (IBAction)addListItem:(nullable id)sender;
- (IBAction)removeListItem:(nullable id)sender;
- (IBAction)pickListItem:(nullable id)sender;

- (IBAction)addPrimitive:(nullable id)sender;
- (IBAction)removePrimitive:(nullable id)sender;
- (IBAction)duplicatePrimitive:(nullable id)sender;
- (IBAction)chooseDialect:(nullable id)sender;
- (IBAction)newTake:(nullable id)sender;
- (IBAction)toggleFloor:(nullable id)sender;
- (IBAction)timelineClicked:(nullable id)sender;
/// An Option-drag on the stage: the chosen primitive's origin moved with
/// it, written as it goes, one Undo when it ends.
- (IBAction)stageDragged:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
