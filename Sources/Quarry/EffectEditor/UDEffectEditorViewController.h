/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectEditorViewController.h — a Jedi Academy effect file
 * (effects/…/(name).efx) as its primitives, each over the effect's time,
 * the effect playing as the game plays it (UDEffectPreview): a primitive's
 * keys and its value groups in the inspector, its flags ticked. Each edit
 * writes its tokens and nothing else (UDEffectFile's), one Undo, and the
 * effect plays again as it now is, at the time it was at. What either game
 * prints reading the file is in the tab's Issues.
 */

#import "UDStructuredTextEditorViewController.h"
#import "UDBaseEditorViewController.h"

@class UDEffectFile, UDEffectDialect, UDEffectPreview, UDEffectTimelineView, UDEffectStageView, UDTransportController,
    UDGPGroup;

NS_ASSUME_NONNULL_BEGIN

/// The tab's issues' source: what the games printed reading the file.
extern NSString *const UDEffectSource;

@interface UDEffectEditorViewController : UDStructuredTextEditorViewController
    <UDInspecting, NSTableViewDataSource, NSTableViewDelegate, NSOutlineViewDataSource, NSOutlineViewDelegate>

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
// The inspector's: the chosen primitive's keys (the effect's, none chosen)
@property (strong) IBOutlet NSView *keysView;
@property (weak) IBOutlet NSTextField *keysTitleField;
@property (weak) IBOutlet NSOutlineView *keysOutline;
@property (weak) IBOutlet NSPopUpButton *addKeyPopUp;
@property (weak) IBOutlet NSButton *removeKeyButton;
@property (weak) IBOutlet NSTextField *keysProblemField;
// and its flags
@property (strong) IBOutlet NSView *flagsView;
@property (weak) IBOutlet NSTableView *flagsTable;
@property (weak) IBOutlet NSTableView *spawnFlagsTable;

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
/// The flag @a name in or out of @a key ("flags", "spawnFlags") of the
/// chosen primitive, one Undo.
- (BOOL)setFlag:(NSString *)name of:(NSString *)key on:(BOOL)on;

- (IBAction)addPrimitive:(nullable id)sender;
- (IBAction)removePrimitive:(nullable id)sender;
- (IBAction)duplicatePrimitive:(nullable id)sender;
- (IBAction)addKey:(nullable id)sender;
- (IBAction)removeKey:(nullable id)sender;
- (IBAction)chooseDialect:(nullable id)sender;
- (IBAction)newTake:(nullable id)sender;
- (IBAction)toggleFloor:(nullable id)sender;
- (IBAction)timelineClicked:(nullable id)sender;
/// An Option-drag on the stage: the chosen primitive's origin moved with
/// it, written as it goes, one Undo when it ends.
- (IBAction)stageDragged:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
