/*---------------------------------------------------------------------------------------------
 *  UQSourceDocument.m
 *--------------------------------------------------------------------------------------------*/

#import "UQSourceDocument.h"
#import "UDTextFileDocument.h"
#import "UDFileItem.h"
#import "UDGameWorkspace.h"
#import "UDExtSource.h"

static NSURL *UQUnusedURL(void) {
    return [NSURL URLWithString:@"http://localhost/unused.txt"];
}

@implementation UQSourceDocument

+ (UQSourceKind)kindOfPath:(NSString *)path inWorkspace:(UDGameWorkspace *)workspace {
    NSString *extension = path.pathExtension;
    if ([extension caseInsensitiveCompare:@"gui"] == NSOrderedSame) return UQSourceKindGui;
    // CFxScheduler::RegisterEffect's effects/…/(name).efx
    if (workspace.game == UDGameTypeJediAcademy && [extension caseInsensitiveCompare:@"efx"] == NSOrderedSame) return UQSourceKindEffect;
    // the menus: Team Arena's, RTCW's, Jedi Academy's (UDMenuDialect)
    if ((workspace.game == UDGameTypeQuake3 || workspace.game == UDGameTypeRTCW || workspace.game == UDGameTypeJediAcademy)
        && [extension caseInsensitiveCompare:@"menu"] == NSOrderedSame) return UQSourceKindMenu;
    // Jedi Academy's ext_data and siege files, as the games read them (UDExtSource)
    if (workspace.game == UDGameTypeJediAcademy && [UDExtSource isSourcePath:path]) return UQSourceKindExtData;
    if (workspace.game != UDGameTypeQuake3) return UQSourceKindNone;
    // CG_ParseAnimationFile's models/players/<model>/animation.cfg
    if ([path.lastPathComponent caseInsensitiveCompare:@"animation.cfg"] == NSOrderedSame) return UQSourceKindAnimationConfig;
    // RE_RegisterSkin's
    if ([extension caseInsensitiveCompare:@"skin"] == NSOrderedSame) return UQSourceKindSkin;
    // UI_LoadArenas'
    if ([path caseInsensitiveCompare:@"scripts/arenas.txt"] == NSOrderedSame
        || [extension caseInsensitiveCompare:@"arena"] == NSOrderedSame) return UQSourceKindArenas;
    return UQSourceKindNone;
}

- (instancetype)initWithPath:(NSString *)path kind:(UQSourceKind)kind inWorkspace:(UDGameWorkspace *)workspace error:(NSError **)error {
    if (!(self = [super init])) return nil;
    _workspace = workspace;
    _kind = kind;
    _textDocument = [[UDTextFileDocument alloc] initWithPath:path inWorkspace:workspace error:error];
    if (!_textDocument || ![_textDocument readFromURL:UQUnusedURL() ofType:@"" error:error]) return nil;
    _item = [[UDFileItem alloc] initWithPath:path];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    NSUndoManager *undo = _textDocument.undoManager;
    // its edits (an undo group closing), their undo and redo, a save
    for (NSNotificationName name in @[ NSUndoManagerWillCloseUndoGroupNotification, NSUndoManagerDidUndoChangeNotification,
                                       NSUndoManagerDidRedoChangeNotification ]) {
        [center addObserver:self selector:@selector(_didChange:) name:name object:undo];
    }
    [center addObserver:self selector:@selector(_didChange:) name:UDBaseDocumentEditedStateDidChangeNotification object:_textDocument];
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)_didChange:(NSNotification *)note {
    [[NSNotificationCenter defaultCenter] postNotificationName:UDCustomDocumentDidChangeNotification object:self];
}

// ---------------------------------------------------------------------------
// MARK: - UDCustomDocument
// ---------------------------------------------------------------------------

- (NSUndoManager *)undoManager {
    return _textDocument.undoManager;
}

- (BOOL)isEdited {
    return _textDocument.isDocumentEdited;
}

- (BOOL)saveCustomDocument:(NSError **)error {
    return [_textDocument ud_save:error];
}

- (BOOL)revertCustomDocument:(NSError **)error {
    if (![_textDocument readFromURL:UQUnusedURL() ofType:@"" error:error]) return NO;
    [_editor reloadText:_textDocument.textContent ?: @""];
    [_textDocument.undoManager removeAllActions];
    [_textDocument updateChangeCount:NSChangeCleared];
    return YES;
}

- (NSString *)textOfDocument {
    return _editor ? _editor.currentText : _textDocument.textContent ?: @"";
}

- (BOOL)applyText:(NSString *)text error:(NSError **)error {
    if (_editor) {
        [_editor replaceTextUndoably:text];
    } else {
        _textDocument.textContent = text;
        [_textDocument updateChangeCount:NSChangeDone];
    }
    return YES;
}

@end
