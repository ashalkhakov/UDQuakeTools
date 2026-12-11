//
//  UDExtDataLanguageServer.h
//  udscript-lsp
//
//  The language server for Jedi Academy's ext_data and siege files (NPCs,
//  sabers, vehicles, vehicle weapons, weapons.dat, items.dat, siege
//  classes, teams and maps), read as each of the games that reads them
//  reads them (UDExtSource). An open file's problems, single player's and
//  multiplayer's, go out as textDocument/publishDiagnostics, with what the
//  games print looking in the other files for what it names (a vehicle's
//  weapons, a team's classes); completion offers the keys a block takes,
//  and the names a value is one of (the games' tables, or the blocks and
//  effects there are); hover gives a key's syntax and what it does, or
//  where a value's name leads; a saber's, an NPC's, a vehicle weapon's, a
//  siege class's or team's name goes to its block, an effect's to its file.
//

#import <Foundation/Foundation.h>
#import "UDGameLanguageServer.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDExtDataLanguageServer : UDGameLanguageServer

/// A server over @a fileSystem's files, or over the open documents alone.
- (instancetype)initWithFileSystem:(nullable idFileSystem *)fileSystem;

@end

NS_ASSUME_NONNULL_END
