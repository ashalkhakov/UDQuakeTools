/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDInspectorViews.h — the views of a typed inspector (the effect
 * editor's, UDEffectView.xib; the menu editor's, UDMenuViewerView.xib): a
 * scrolled column of titled groups, each a column of rows, each row a
 * key's (its label and its controls), the controls saying which of the
 * key's numbers, colours or words they show. What is written where is
 * said in the XIB (user-defined runtime attributes), the editor reading it
 * from them; which rows are shown is the editor's to say (the effect's
 * primitive type, the menu's dialect and item type).
 */

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// A column of views, the shown ones stacked from its top, as tall as they
/// are: tile after showing or hiding one. Flipped, as a column is read.
@interface UDInspectorColumnView : NSView
/// Stacks the shown subviews in their order (a column among them tiled
/// first) and makes itself as tall as they are.
- (void)tile;
@end

/// A group of rows: its title and separator (a row of no key, shown with
/// it), its rows, a little room under them. A value group's (rgb, alpha,
/// …) has its name: its rows are its keys'.
@interface UDInspectorGroupView : UDInspectorColumnView
/// The value group its rows are of; nil (or empty) for the primitive's
/// own keys.
@property (nonatomic, copy, nullable) NSString *groupName;
/// The cases it is shown in, comma-separated, as its editor names them
/// (the menu editor's: the item types, ITEM_TYPE_LISTBOX, …); nil, all.
@property (nonatomic, copy, nullable) NSString *shownFor;
/// Whether @a name is one of shownFor's (case ignored); YES where it has none.
- (BOOL)isShownFor:(nullable NSString *)name;
/// Its rows of a key (the subviews that are rows, and have one).
@property (nonatomic, readonly) NSArray *rows;
@end

/// A key's row: a label and the controls for its value. Shown when the
/// chosen primitive's type reads its key (a value group's rows: when the
/// group is shown).
@interface UDInspectorRowView : NSView
/// The key it is of, as the dialect's keysReadByType: names it (the
/// menu editor's: the keyword, as its table names it).
@property (nonatomic, copy, nullable) NSString *keyName;
/// How its value is read and written, where its controls do not say
/// (the menu editor's: text, raw, numbers, color, presence, bool,
/// choice, script).
@property (nonatomic, copy, nullable) NSString *valueKind;
/// The group view it is in (nil, none), and that group's value group.
@property (nonatomic, readonly, nullable) UDInspectorGroupView *group;
/// The row holding @a view (a control in it), or nil.
+ (nullable UDInspectorRowView *)rowOfView:(NSView *)view;
@end

/// A row of a key whose value is names (shaders, sounds, effects): its
/// table, a name a row, and the buttons that add, take out and pick them.
@interface UDInspectorListView : UDInspectorRowView
@property (nonatomic, weak, nullable) IBOutlet NSTableView *table;
@end

/// One of its row's key's numbers (UDEffectWord's numbersOfValue:), its
/// part (its tag); for a key of no numbers (a name), the whole value.
@interface UDInspectorValueField : NSTextField
@property (nonatomic, readonly) NSInteger part;
/// Its placeholder as the XIB gives it ("max"), shown when nothing stands
/// in for it (a range's max shows its min).
@property (nonatomic, copy, readonly) NSString *basePlaceholder;
/// Its tool tip as the XIB gives it (what it is), before the editor adds
/// to it (what its value is).
@property (nonatomic, copy, readonly) NSString *baseToolTip;
@property (nonatomic, readonly, nullable) UDInspectorRowView *row;
@end

/// A colour of its row's key (an rgb group's start or end): part (its tag)
/// 0 its least, 1 its greatest, picked between.
@interface UDInspectorColorWell : NSColorWell
@property (nonatomic, readonly) NSInteger part;
@property (nonatomic, readonly, nullable) UDInspectorRowView *row;
@end

/// The words its row's key's value is one of: its items' titles the words
/// (after the start they share, its word prefix), their tags their numbers.
@interface UDInspectorPopUpButton : NSPopUpButton
@property (nonatomic, readonly, nullable) UDInspectorRowView *row;
/// What each word starts with, left out of the titles (WINDOW_STYLE_).
@property (nonatomic, copy, nullable) NSString *wordPrefix;
/// The word of @a item: its title after the prefix.
- (NSString *)wordOfItem:(NSMenuItem *)item;
@end

/// A word of its row's key's (a flag of flags or spawnFlags, materialImpact's
/// shellsound), ticked when the value has it.
@interface UDInspectorFlagButton : NSButton
@property (nonatomic, copy, nullable) NSString *flagName;
@property (nonatomic, readonly, nullable) UDInspectorRowView *row;
@end

@interface NSView (UDInspectorViews)
/// The views under it (itself among them) of @a viewClass, in order.
- (NSArray *)ud_viewsOfClass:(Class)viewClass;
@end

NS_ASSUME_NONNULL_END
