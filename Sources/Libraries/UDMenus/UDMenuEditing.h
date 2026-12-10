/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuEditing.h — not in the engine: a menu file edited a keyword at a
 * time. An edit changes the keyword's tokens in the file's text and
 * nothing else of it (its spacing, its comments, its #defines as written);
 * the window it is of reads the keyword again through its keyword table
 * (Menu_Parse's, Item_Parse's), from a source that has the file's
 * #include and #define lines before it, so a value that names a macro
 * (ITEM_TYPE_BUTTON) reads as the file's does. The places recorded of the
 * file's windows and keywords move with each edit.
 *
 * The text is the file's as the display read it: Latin-1, a byte to a
 * character (UDMenuPlayer gives the display its text so), so a range of
 * its bytes is the same range of the text's characters.
 */

#import "UDMenuDisplay.h"
#import "UDTextEdit.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDMenuKeyword (UDMenuEditing)
/// Its value as @a text has it: what follows the keyword, to its end.
- (NSString *)valueInText:(NSData *)text;

/// A value's words: split at white space, a quoted string one word (its
/// quotes kept), a braced block one word.
+ (NSArray<NSString *> *)wordsOfValue:(NSString *)value;
/// @a string as the value of a keyword that reads a string: quoted (a
/// word the precompiler would read as a macro's name stays a string).
+ (NSString *)valueOfString:(NSString *)string;
/// A string's value as it is written, its quotes taken off.
+ (NSString *)stringOfValue:(NSString *)value;
/// A script's or a list's value, "{ … }", of what goes between its braces.
+ (NSString *)valueOfBlock:(NSString *)contents;
/// What is between a value's braces, trimmed; the value where it has none.
+ (NSString *)blockOfValue:(NSString *)value;
@end

@interface UDMenuWindow (UDMenuEditing)

/// Its name, as its "name" keyword gave it; nil for none.
@property (nonatomic, readonly, nullable) NSString *windowName;

/// The keyword of @a keyword's name (case ignored) the file has for it,
/// the last there is (the one the engine's value came from); nil for none.
- (nullable UDMenuKeyword *)keywordNamed:(NSString *)keyword;

/// The edit of @a text that makes @a keyword's value @a value (empty for a
/// keyword that takes none: decoration): its value's tokens replaced; or,
/// where it has none, a line of it after its last keyword (a menu's
/// before its items), as that line is indented.
- (UDTextEdit *)editSettingKeyword:(NSString *)keyword value:(NSString *)value inText:(NSData *)text;
/// The edit of @a text that takes @a keyword's line out; nil where it has
/// none.
- (nullable UDTextEdit *)editRemovingKeyword:(NSString *)keyword inText:(NSData *)text;

/// Whether @a edit's keyword, in @a text (the text after it), reads (its
/// table's method succeeds on all of what the edit wrote), tried on a
/// window of its kind made for it; the error the parse printed in
/// @a problem where it does not.
- (BOOL)canReadEdit:(UDTextEdit *)edit inText:(NSData *)text display:(UDMenuDisplay *)display
            problem:(NSString *_Nullable *_Nullable)problem;
/// @a edit's keyword read from @a text (the text after it) into this
/// window, its record there made or moved; the window placed again
/// (Menu_PostParse, Item_UpdatePosition). NO where it does not read.
- (BOOL)readEdit:(UDTextEdit *)edit inText:(NSData *)text display:(UDMenuDisplay *)display;

/// Its range and its keywords' after @a edit of the text.
- (void)followEdit:(UDTextEdit *)edit;

/// Its "itemDef { … }" or "menuDef { … }" as @a text has it, its lines as
/// if its first were not indented (what Copy takes).
- (nullable NSString *)textIn:(NSData *)text;
/// The edit of @a text taking its lines out.
- (nullable UDTextEdit *)editRemovingInText:(NSData *)text;

/// The rect its "rect" keyword gives: a menu's, an item's in its menu.
@property (nonatomic, readonly) UDMenuRect keywordRect;
/// Its rect on the screen.
@property (nonatomic, readonly) UDMenuRect screenRect;
/// Whether the canvas may move and size it: not a full screen menu.
@property (nonatomic, readonly) BOOL canMoveAndSize;
/// Its "rect" made @a rect (not in the text: a drag's), and placed again.
- (void)moveToKeywordRect:(UDMenuRect)rect;

@end

@interface UDMenu (UDMenuItemEditing)
/// The edit of @a text adding @a itemText ("itemDef { … }", one or more,
/// its lines as if its first were not indented) after the menu's last item
/// (or its last keyword), indented as that one is.
- (UDTextEdit *)editAddingItemText:(NSString *)itemText inText:(NSData *)text;
/// Not in the engine: a new item's "itemDef { … }" (a button's look, a
/// rect of its own), named "item<N>", a name none of its items has.
- (NSString *)textOfNewItem;
/// Not in the engine: a new item of @a type (menudef.h's), its type written
/// as @a typeWord (its name or its number), with what that type shows by
/// (a text, a list's rows, a model's view), named as textOfNewItem's.
- (NSString *)textOfNewItemOfType:(int)type word:(NSString *)typeWord;
@end

@interface UDMenuItem (UDMenuItemEditing)
/// Its type (menudef.h's ITEM_TYPE_s), its menu, its text as read.
@property (nonatomic, readonly) int itemType;
@property (nonatomic, readonly, nullable) UDMenu *menu;
@property (nonatomic, readonly, nullable) NSString *itemText;
@end

@interface UDMenuDisplay (UDMenuEditing)

/// The places recorded of @a file's windows and keywords after @a edit of
/// its text.
- (void)followEdit:(UDTextEdit *)edit ofFile:(NSString *)file;

/// @a window read again from @a text, a new window in its place (where a
/// keyword taken out leaves the engine's default, which only a new one
/// has); a menu reopened if it was open. The new window, nil where it no
/// longer reads.
- (nullable UDMenuWindow *)rereadWindow:(UDMenuWindow *)window fromText:(NSData *)text;

/// The items @a edit (adding item text) wrote, read from @a text (the text
/// after it) as Menu_Parse reads an itemDef, for @a menu, not yet in it;
/// nil where any does not read (or is not an itemDef, or the menu would
/// have too many).
- (nullable NSArray<UDMenuItem *> *)itemsOfEdit:(UDTextEdit *)edit inText:(NSData *)text menu:(UDMenu *)menu;
/// @a item made @a menu's, at @a index, placed in it.
- (void)insertItem:(UDMenuItem *)item intoMenu:(UDMenu *)menu atIndex:(NSUInteger)index;
/// @a item taken out of its menu (and what holds it: the capture, the
/// field edited, the bind item): before the edit taking its lines out is
/// followed (its record in the menu's keywords is found where it is).
- (void)removeItem:(UDMenuItem *)item;

/// Not in the engine: a new menu's "menuDef { … }" (a filled panel, a
/// rect of its own), named "menu<N>", a name none of the display's has.
- (NSString *)textOfNewMenu;
/// The edit of @a text (@a file's) adding @a menuText ("menuDef { … }", its
/// lines as if its first were not indented) after the file's last menu,
/// indented as it is (in the file's braces, where it has none).
- (UDTextEdit *)editAddingMenuText:(NSString *)menuText toFile:(NSString *)file inText:(NSData *)text;
/// The menu @a edit (adding menu text) wrote, read from @a text (the text
/// after it) as Menu_New reads one (Menu_PostParse), not yet the
/// display's; nil where it does not read (or is not one menuDef, or the
/// display would have too many).
- (nullable UDMenu *)menuOfEdit:(UDTextEdit *)edit inText:(NSData *)text file:(NSString *)file;
/// @a menu made the display's, @a index among @a file's menus.
- (void)insertMenu:(UDMenu *)menu atIndex:(NSUInteger)index ofFile:(NSString *)file;
/// @a menu taken out of the display (closed, and what holds its items):
/// before the edit taking its lines out is followed.
- (void)removeMenu:(UDMenu *)menu;

/// Where @a window is among its file's: its menu's index among the file's
/// menus, then its index among the menu's items (for an item).
- (nullable NSArray<NSNumber *> *)pathOfWindow:(UDMenuWindow *)window;
- (nullable UDMenuWindow *)windowAtPath:(NSArray<NSNumber *> *)path ofFile:(NSString *)file;

@end

NS_ASSUME_NONNULL_END
