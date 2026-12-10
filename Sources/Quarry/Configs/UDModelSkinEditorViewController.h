/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDModelSkinEditorViewController.h — a Quake 3 model's .skin as a table:
 * each line's surface and shader, what the game skips (tags, surfaces past
 * its 256) noted (RE_RegisterSkin). Each edit writes its names alone, one
 * Undo. (Doom 3's skin decls are UDSkinEditorViewController's.)
 */

#import "UDStructuredTextEditorViewController.h"
#import "UDSkin.h"

NS_ASSUME_NONNULL_BEGIN

/// The tab's issues' source: what the game printed reading the skin.
extern NSString *const UDModelSkinSource;

@interface UDModelSkinEditorViewController : UDStructuredTextEditorViewController <NSTableViewDataSource, NSTableViewDelegate>

@property (weak) IBOutlet NSTableView *surfacesTable;
@property (weak) IBOutlet NSTextField *statusField;

/// The skin as read (and edited since).
@property (nonatomic, readonly, nullable) UDSkin *skin;

/// The surface at @a index's @a field made @a value, one Undo; NO, and why
/// in @a problem, where it cannot be.
- (BOOL)setField:(UDSkinField)field ofSurface:(NSUInteger)index to:(NSString *)value
         problem:(NSString *_Nullable *_Nullable)problem;

/// A line of a new surface after the last, its name being typed.
- (IBAction)addSurface:(nullable id)sender;
/// The chosen surfaces' lines taken out, one Undo.
- (IBAction)removeSurfaces:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
