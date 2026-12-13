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
/// A colour value's red, green and blue: its first three words as numbers,
/// 0 for one it lacks (or one that is no number: a macro's name).
+ (void)getRed:(double *)red green:(double *)green blue:(double *)blue ofValue:(nullable NSString *)value;
/// Whether a flag keyword whose value is @a value (nil: not written) is on:
/// one that is by being written (@a presence: decoration) when it is; any
/// other when its first word is a number other than 0.
+ (BOOL)isFlagOnInValue:(nullable NSString *)value presence:(BOOL)presence;
@end

@interface UDMenuWindow (UDMenuEditing)

/// Its name, as its "name" keyword gave it; nil for none.
@property (nonatomic, readonly, nullable) NSString *windowName;

/// The dialect it was read in (a menu's, an item's).
@property (nonatomic, readonly) UDMenuDialect *windowDialect;
/// Whether its keyword table (its dialect's, its kind's) has @a keyword,
/// case ignored: whether an inspector shows a row of it.
- (BOOL)takesKeyword:(NSString *)keyword;
/// The value its @a keyword has in @a text: the last one's (the one the
/// engine's value came from); nil where it has none.
- (nullable NSString *)valueOfKeyword:(NSString *)keyword inText:(NSData *)text;
/// The keywords of its kind that hold scripts, in its dialect's order.
@property (nonatomic, readonly) NSArray<NSString *> *scriptKeywords;
/// Of @a keywords, the one it has last (the one the game keeps: each sets
/// what the others set anew); nil for none.
- (nullable NSString *)lastKeywordOf:(NSArray<NSString *> *)keywords;
/// Its keywordRect as its "rect" keyword's value ("x y w h").
@property (nonatomic, readonly) NSString *rectValue;

/// Its @a keyword's value with its word at @a part made @a word (a quoted
/// one, cvarFloat's cvar, quoted still): its first @a count words written,
/// those it lacks 0 (a colour's alpha, its fourth, 1); nil where all are
/// empty (the keyword taken out).
- (nullable NSString *)valueOfKeyword:(NSString *)keyword withWord:(NSString *)word atPart:(NSUInteger)part
                                count:(NSUInteger)count color:(BOOL)color inText:(NSData *)text;
/// Its @a keyword's value with its number at @a part moved by @a delta (a
/// rect's size, its third and fourth, never below 0), as above.
- (nullable NSString *)valueOfKeyword:(NSString *)keyword movingPart:(NSUInteger)part by:(double)delta
                                count:(NSUInteger)count color:(BOOL)color inText:(NSData *)text;
/// Each of @a windows' @a keyword values (NSNull where it is taken out)
/// with its word at @a part made @a word, as the method above makes it; but
/// where they are several and it is their rect and @a word a number, each
/// moved or sized by as much as the first is (keeping their places to one
/// another).
+ (NSArray *)valuesOfKeyword:(NSString *)keyword withWord:(NSString *)word atPart:(NSUInteger)part
                       count:(NSUInteger)count color:(BOOL)color ofWindows:(NSArray<UDMenuWindow *> *)windows
                      inText:(NSData *)text;
/// Its colour @a keyword's value of @a red, @a green and @a blue (each to a
/// thousandth), its alpha as it has it (1 where it has none).
- (NSString *)valueOfColorKeyword:(NSString *)keyword red:(double)red green:(double)green blue:(double)blue
                           inText:(NSData *)text;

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
/// Not in the engine: a new item of @a type, its type written as the game
/// reads it from @a text: its name where the dialect reads names, or where
/// the file defines it (menudef.h, the precompiler's), else its number.
- (NSString *)textOfNewItemOfType:(int)type inText:(NSData *)text display:(UDMenuDisplay *)display;
/// Its items' names and groups, each once (case ignored), in order, what
/// each is ("item", "group") in @a kinds: what a script's item argument
/// may name.
- (NSArray<NSString *> *)namesOfItemsAndGroups:(NSMutableArray<NSString *> *)kinds;
@end

@interface UDMenuItem (UDMenuItemEditing)
/// Its type (menudef.h's ITEM_TYPE_s), its menu, its text as read.
@property (nonatomic, readonly) int itemType;
@property (nonatomic, readonly, nullable) UDMenu *menu;
@property (nonatomic, readonly, nullable) NSString *itemText;
/// Its type as an outline shows it: its dialect's short name, lower case
/// ("button"), or its number where the dialect has none.
@property (nonatomic, readonly) NSString *typeName;

/// The keywords of its cvar test, enableCvar … hideCvar (the one read last
/// counts), and of a Multi's choices, cvarStrList and cvarFloatList.
+ (NSArray<NSString *> *)conditionKeywords;
+ (NSArray<NSString *> *)choicesKeywords;
/// @a keyword's list (a condition's, a Multi's choices) as @a text has it,
/// the ',' and ';' between its words left out (as ItemParse_cvarStrList
/// and the cvar tests read them): a choices keyword's (name, value) pairs,
/// each a mutable array of two strings; a condition's strings. Mutable.
- (NSMutableArray *)listOfKeyword:(NSString *)keyword inText:(NSData *)text;
/// @a list (as listOfKeyword:inText: gives it) as @a keyword's value, laid
/// out as the value it has in @a text (a choice a line, where it has
/// lines), its words quoted as the game reads them (a name always, but a
/// StringEd key; a cvarFloatList's values not).
- (NSString *)valueOfList:(NSArray *)list forKeyword:(NSString *)keyword inText:(NSData *)text;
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

// An edit as a whole: the edit of the text made (the caller applies it to
// the text it holds), the display following it: its places moved, what it
// wrote read into its windows, its menus and items taken in and out.

/// @a window's @a keyword made @a value (nil: taken out) in @a text (its
/// file's): the edit in @a edit (nil where nothing changes: the value as it
/// is, or a keyword taken out it has none of), the file's places moved
/// with it, the keyword read again into the window; a keyword taken out,
/// the window read again (a new one in its place, in @a replacement, nil
/// where it stays: the engine's default only a new one has). NO, nothing
/// changed, where the value does not read (why in @a problem).
- (BOOL)setKeyword:(NSString *)keyword ofWindow:(UDMenuWindow *)window toValue:(nullable NSString *)value
            inText:(NSData *)text edit:(UDTextEdit *_Nullable *_Nonnull)edit
       replacement:(UDMenuWindow *_Nullable *_Nullable)replacement problem:(NSString *_Nullable *_Nullable)problem;
/// What a word of @a keyword chosen by name (a pop-up's: @a name, or its
/// @a number) is written as in each of @a windows: its name where the
/// dialect reads names, or where the precompiler reads the file and the
/// name reads for every one of them (the file defines it), else its number.
- (NSString *)wordOfName:(NSString *)name number:(NSInteger)number forKeyword:(NSString *)keyword
               ofWindows:(NSArray<UDMenuWindow *> *)windows inText:(NSData *)text;

/// @a itemText ("itemDef { … }", one or more) added after @a menu's last
/// item: the edit, the items read and made the menu's last (in @a items);
/// nil, nothing changed, where it does not read as items.
- (nullable UDTextEdit *)addItemText:(NSString *)itemText toMenu:(UDMenu *)menu inText:(NSData *)text
                               items:(NSArray<UDMenuItem *> *_Nullable *_Nullable)items;
/// @a window (an item, or a menu with its items) taken out of @a text and
/// the display: the edit; nil where it has no lines in it.
- (nullable UDTextEdit *)removeWindow:(UDMenuWindow *)window inText:(NSData *)text;
/// @a lines (an item's, as a removal took them out, its itemDef @a offset
/// into them) put back at @a location, read, made @a menu's item at
/// @a index (in @a item): the edit; nil, nothing changed, where they do
/// not read as one item.
- (nullable UDTextEdit *)insertItemLines:(NSString *)lines at:(NSUInteger)location keywordOffset:(NSUInteger)offset
                                intoMenu:(UDMenu *)menu atIndex:(NSUInteger)index inText:(NSData *)text
                                    item:(UDMenuItem *_Nullable *_Nullable)item;
/// A new menu (textOfNewMenu) after @a file's last: the edit, the menu
/// read and made the display's (in @a menu); nil, nothing changed, where it
/// does not read (or the display has its most).
- (nullable UDTextEdit *)addMenuToFile:(NSString *)file inText:(NSData *)text menu:(UDMenu *_Nullable *_Nullable)menu;
/// @a lines (a menu's, as a removal took them out, its menuDef @a offset
/// into them) put back at @a location, read, made @a file's menu at
/// @a index (in @a menu): the edit; nil, nothing changed, where they do
/// not read as one menu.
- (nullable UDTextEdit *)insertMenuLines:(NSString *)lines at:(NSUInteger)location keywordOffset:(NSUInteger)offset
                                 atIndex:(NSUInteger)index ofFile:(NSString *)file inText:(NSData *)text
                                    menu:(UDMenu *_Nullable *_Nullable)menu;

/// The names of @a file's menus (those that have one), in order.
- (NSArray<NSString *> *)menuNamesOfFile:(NSString *)file;
/// What it printed of @a file, from its problem at @a index on.
- (NSArray<UDMenuProblem *> *)problemsOfFile:(NSString *)file from:(NSUInteger)index;

/// Not in the engine: the display @a file's menus run in, of those of
/// @a dialects' lists (each loaded by its module as the game does: the
/// configs executed, the list's menus loaded): the first list that loads
/// a menu of it, its path in @a list; the first list's display, @a list
/// nil, for a file in none (nil for no list at all).
+ (nullable UDMenuDisplay *)displayOfFile:(NSString *)file dialects:(NSArray<UDMenuDialect *> *)dialects
                               fileSystem:(nullable id<idFileSystemReading>)fileSystem
                                     list:(NSString *_Nullable *_Nullable)list;

/// Where @a window is among its file's: its menu's index among the file's
/// menus, then its index among the menu's items (for an item).
- (nullable NSArray<NSNumber *> *)pathOfWindow:(UDMenuWindow *)window;
- (nullable UDMenuWindow *)windowAtPath:(NSArray<NSNumber *> *)path ofFile:(NSString *)file;

@end

NS_ASSUME_NONNULL_END
