//
//  UDWolfScriptLanguageServer.h
//  udscript-lsp
//
//  The language server for Return to Castle Wolfenstein's scripts: a map's
//  .ai (its AI characters') and .script (its entities'), read as the game
//  reads them (UDWolfScript). An open script's problems, what the game
//  stops at, go out as textDocument/publishDiagnostics; completion offers
//  the events a block takes and the actions an event's body takes, and, for
//  "trigger", the map's blocks and their trigger events; hover gives an
//  event's or action's syntax; "trigger <name> <event>" goes to that
//  block's trigger event, in the map's .ai or .script. Scripts are read
//  when asked for and again when they change.
//

#import <Foundation/Foundation.h>
#import "UDGameLanguageServer.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDWolfScriptLanguageServer : UDGameLanguageServer

/// A server over @a fileSystem's scripts, or over the open documents alone.
- (instancetype)initWithFileSystem:(nullable idFileSystem *)fileSystem;

@end

NS_ASSUME_NONNULL_END
