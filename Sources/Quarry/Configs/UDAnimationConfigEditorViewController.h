/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDAnimationConfigEditorViewController.h — a player model's animation.cfg
 * (Quake 3, Team Arena) as tables: its parameters (sex, footsteps,
 * headoffset, fixedlegs, fixedtorso) and its animations' frames, each beside
 * what the game makes of it (CG_ParseAnimationFile). Each edit writes its
 * tokens alone, one Undo.
 */

#import "UDStructuredTextEditorViewController.h"
#import "UDAnimationConfig.h"

NS_ASSUME_NONNULL_BEGIN

/// The tab's issues' source: what the game printed reading the file.
extern NSString *const UDAnimationConfigSource;

@interface UDAnimationConfigEditorViewController : UDStructuredTextEditorViewController <NSTableViewDataSource, NSTableViewDelegate>

@property (weak) IBOutlet NSPopUpButton *genderPopUp;
@property (weak) IBOutlet NSPopUpButton *footstepsPopUp;
@property (weak) IBOutlet NSTextField *headOffsetXField;
@property (weak) IBOutlet NSTextField *headOffsetYField;
@property (weak) IBOutlet NSTextField *headOffsetZField;
@property (weak) IBOutlet NSButton *fixedLegsButton;
@property (weak) IBOutlet NSButton *fixedTorsoButton;
@property (weak) IBOutlet NSTableView *animationsTable;
@property (weak) IBOutlet NSButton *teamArenaButton;
@property (weak) IBOutlet NSTextField *statusField;

/// The file as read (and edited since).
@property (nonatomic, readonly, nullable) UDAnimationConfig *config;

/// The table's row of @a anim (the file's animations, then the ones the
/// game makes after reading), -1 for none.
- (NSInteger)rowOfAnimation:(UDAnimNumber)anim;

/// @a anim's @a field made @a value (a number as the config reads it), one Undo; NO, and
/// why in @a problem, where it cannot be.
- (BOOL)setField:(UDAnimationField)field ofAnimation:(UDAnimNumber)anim to:(NSString *)value
         problem:(NSString *_Nullable *_Nullable)problem;

/// The popup's: sex, as its tag's letter (m, f, n).
- (IBAction)setGender:(nullable id)sender;
/// The popup's: footsteps, its tag's (normal, boot, flesh, mech, energy).
- (IBAction)setFootsteps:(nullable id)sender;
/// The fields': headoffset, their three numbers.
- (IBAction)setHeadOffset:(nullable id)sender;
/// A checkbox's (tag 0 fixedlegs, 1 fixedtorso): its line added, or each
/// of them taken out.
- (IBAction)setFixed:(nullable id)sender;
/// The lines of Team Arena's animations the file stops before, as
/// TORSO_GESTURE's.
- (IBAction)addTeamArenaAnimations:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
