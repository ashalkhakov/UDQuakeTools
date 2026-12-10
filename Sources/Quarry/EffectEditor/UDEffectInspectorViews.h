/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectInspectorViews.h — the views of the effect editor's inspector
 * (UDEffectView.xib): a column of groups, each a column of rows, each row
 * a key's (its label and its controls), the controls saying which of the
 * key's numbers, colours or words they show. What is written where is
 * said in the XIB (user-defined runtime attributes), the editor reading it
 * from them; which rows a primitive shows is its type's (UDEffectDialect's
 * keysReadByType:).
 */

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// A column of views, the shown ones stacked from its top, as tall as they
/// are: tile after showing or hiding one. Flipped, as a column is read.
@interface UDEffectColumnView : NSView
/// Stacks the shown subviews in their order (a column among them tiled
/// first) and makes itself as tall as they are.
- (void)tile;
@end

/// A group of rows: its title and separator (a row of no key, shown with
/// it), its rows, a little room under them. A value group's (rgb, alpha,
/// …) has its name: its rows are its keys'.
@interface UDEffectGroupView : UDEffectColumnView
/// The value group its rows are of; nil (or empty) for the primitive's
/// own keys.
@property (nonatomic, copy, nullable) NSString *groupName;
/// Its rows of a key (the subviews that are rows, and have one).
@property (nonatomic, readonly) NSArray *rows;
@end

/// A key's row: a label and the controls for its value. Shown when the
/// chosen primitive's type reads its key (a value group's rows: when the
/// group is shown).
@interface UDEffectRowView : NSView
/// The key it is of, as the dialect's keysReadByType: names it.
@property (nonatomic, copy, nullable) NSString *keyName;
/// The group view it is in (nil, none), and that group's value group.
@property (nonatomic, readonly, nullable) UDEffectGroupView *group;
/// The row holding @a view (a control in it), or nil.
+ (nullable UDEffectRowView *)rowOfView:(NSView *)view;
@end

/// A row of a key whose value is names (shaders, sounds, effects): its
/// table, a name a row, and the buttons that add, take out and pick them.
@interface UDEffectListView : UDEffectRowView
@property (nonatomic, weak, nullable) IBOutlet NSTableView *table;
@end

/// One of its row's key's numbers (UDEffectWord's numbersOfValue:), its
/// part (its tag); for a key of no numbers (a name), the whole value.
@interface UDEffectValueField : NSTextField
@property (nonatomic, readonly) NSInteger part;
/// Its placeholder as the XIB gives it ("max"), shown when nothing stands
/// in for it (a range's max shows its min).
@property (nonatomic, copy, readonly) NSString *basePlaceholder;
@property (nonatomic, readonly, nullable) UDEffectRowView *row;
@end

/// A colour of its row's key (an rgb group's start or end): part (its tag)
/// 0 its least, 1 its greatest, picked between.
@interface UDEffectColorWell : NSColorWell
@property (nonatomic, readonly) NSInteger part;
@property (nonatomic, readonly, nullable) UDEffectRowView *row;
@end

/// A word of its row's key's (a flag of flags or spawnFlags, materialImpact's
/// shellsound), ticked when the value has it.
@interface UDEffectFlagButton : NSButton
@property (nonatomic, copy, nullable) NSString *flagName;
@property (nonatomic, readonly, nullable) UDEffectRowView *row;
@end

/// The views under @a view (itself among them) of @a viewClass, in order.
NSArray *UDEffectViewsOfClass(NSView *view, Class viewClass);

NS_ASSUME_NONNULL_END
