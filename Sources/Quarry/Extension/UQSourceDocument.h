/*---------------------------------------------------------------------------------------------
 *  UQSourceDocument.h
 *
 *  A game file Quarry edits through a view of what it says, in UDCode as a
 *  custom document (UDCodeKit's UDCustomDocument): its model Quarry's, a
 *  UDTextFileDocument its editor edits (the source, and the view's edits,
 *  which are its text), undone by that document's undo manager, saved
 *  through the game's file system into the savepath. Its text (Open as
 *  Text) is the file's as it is now; typed there, it is one Edit Source.
 *
 *  Its kinds: a GUI (guis/…/*.gui), the GUI editor's; and in a Quake 3
 *  project, a Team Arena menu file (ui/…/*.menu: its menus running, the
 *  menu editor's), a player model's animation.cfg, a .skin, and an arena
 *  file (scripts/arenas.txt, scripts/<name>.arena), each its config
 *  editor's; in a Jedi Academy project, an effect file (effects/…/*.efx),
 *  the effect editor's.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>
#import <UDCodeKit/UDCodeKit.h>

@class UDGameWorkspace, UDTextFileDocument, UDFileItem;

NS_ASSUME_NONNULL_BEGIN

/// What edits the document's text: its kind's editor.
@protocol UQSourceDocumentEditor <NSObject>
/// The text as it is now.
@property (nonatomic, readonly) NSString *currentText;
/// @a text the document's, one edit the undo manager undoes.
- (void)replaceTextUndoably:(NSString *)text;
/// @a text the document's (reverted), not an edit.
- (void)reloadText:(NSString *)text;
@end

/// What a source document is.
typedef NS_ENUM(NSInteger, UQSourceKind) {
    UQSourceKindNone,
    UQSourceKindGui,
    UQSourceKindMenu,
    UQSourceKindAnimationConfig,
    UQSourceKindSkin,
    UQSourceKindArenas,
    UQSourceKindEffect,
    UQSourceKindExtData,
};

@interface UQSourceDocument : NSObject <UDCustomDocument>

/// What the file at @a path (the game's) in @a workspace is to Quarry:
/// a GUI (any game's); a menu file, an animation.cfg, a skin or an arena
/// file (Quake 3's, whose menus and configs Quarry reads); an effect file
/// (Jedi Academy's); or none of them.
+ (UQSourceKind)kindOfPath:(NSString *)path inWorkspace:(UDGameWorkspace *)workspace;

/// The file at @a path in @a workspace's game, of @a kind, read; nil and why.
- (nullable instancetype)initWithPath:(NSString *)path kind:(UQSourceKind)kind inWorkspace:(UDGameWorkspace *)workspace
                                error:(NSError *_Nullable *_Nullable)error;

@property (nonatomic, readonly) UDGameWorkspace *workspace;
@property (nonatomic, readonly) UDTextFileDocument *textDocument;
@property (nonatomic, readonly) UDFileItem *item;
@property (nonatomic, readonly) UQSourceKind kind;
/// Its editor, once it has one: what its text is now.
@property (nonatomic, weak, nullable) id<UQSourceDocumentEditor> editor;

@end

NS_ASSUME_NONNULL_END
