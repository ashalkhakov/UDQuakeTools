//
//  UDEffectLanguageServer.h
//  udscript-lsp
//
//  The language server for Jedi Academy's effect files (effects/…/*.efx),
//  read as both of the game's effects systems read them (UDEffectFile). An
//  open file's problems, single player's and multiplayer's, go out as
//  textDocument/publishDiagnostics; completion offers what may be written
//  where the cursor is (a primitive's type, its keys and groups, a group's
//  keys, the flags a flags pair takes, the effects there are for playfx,
//  impactfx, deathfx and emitfx), each game's own marked; hover gives a
//  word's syntax and what it does, or where an effect's name leads; an
//  effect's name goes to its file, wherever either game looks for it.
//

#import <Foundation/Foundation.h>
#import "UDGameLanguageServer.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDEffectLanguageServer : UDGameLanguageServer

/// A server over @a fileSystem's effects, or over the open documents alone.
- (instancetype)initWithFileSystem:(nullable idFileSystem *)fileSystem;

@end

NS_ASSUME_NONNULL_END
