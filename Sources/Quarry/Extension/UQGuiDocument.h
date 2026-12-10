/*---------------------------------------------------------------------------------------------
 *  UQGuiDocument.h
 *
 *  A GUI (guis/…/*.gui), in UDCode as a custom document (UDCodeKit's
 *  UDCustomDocument): its model Quarry's, a UDTextFileDocument the GUI
 *  editor edits — its source, and its canvas, whose edits are its text once
 *  saved (or shown) — undone by that document's undo manager, saved through
 *  the game's file system into the savepath. Its text (Open as Text) is the
 *  GUI's as it is now, the canvas's edits in it; typed there, it is one Edit
 *  Source of the GUI.
 *
 *  Team Arena's menu files (ui/…/*.menu, in a Quake 3 project) are GUIs of
 *  the same kind: their source, and their menus running (Quarry's menu
 *  editor).
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>
#import <UDCodeKit/UDCodeKit.h>

@class UDGameWorkspace, UDTextFileDocument, UDFileItem;

NS_ASSUME_NONNULL_BEGIN

/// What edits the document's text: a GUI's editor, a menu file's.
@protocol UQGuiDocumentEditor <NSObject>
/// The text as it is now.
@property (nonatomic, readonly) NSString *currentText;
/// @a text the document's, one edit the undo manager undoes.
- (void)replaceTextUndoably:(NSString *)text;
/// @a text the document's (reverted), not an edit.
- (void)reloadText:(NSString *)text;
@end

@interface UQGuiDocument : NSObject <UDCustomDocument>

/// Whether @a path (the game's) is a GUI's.
+ (BOOL)isGuiPath:(NSString *)path;
/// Whether @a path (the game's) is a menu file's: Team Arena's, in a game
/// whose menus Quarry runs (Quake 3).
+ (BOOL)isMenuPath:(NSString *)path inWorkspace:(UDGameWorkspace *)workspace;

/// The GUI at @a path in @a workspace's game, read; nil and why.
- (nullable instancetype)initWithPath:(NSString *)path inWorkspace:(UDGameWorkspace *)workspace
                                error:(NSError *_Nullable *_Nullable)error;

@property (nonatomic, readonly) UDGameWorkspace *workspace;
@property (nonatomic, readonly) UDTextFileDocument *textDocument;
@property (nonatomic, readonly) UDFileItem *item;
/// Whether it is a menu file (else a GUI).
@property (nonatomic, readonly) BOOL isMenu;
/// Its editor, once it has one: what its text is now.
@property (nonatomic, weak, nullable) id<UQGuiDocumentEditor> editor;

@end

NS_ASSUME_NONNULL_END
