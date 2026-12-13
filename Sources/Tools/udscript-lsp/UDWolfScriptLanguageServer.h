//
//  UDWolfScriptLanguageServer.h
//  udscript-lsp
//
//  The language server for Return to Castle Wolfenstein's scripts: a map's
//  .ai (its AI characters') and .script (its entities'), read as the game
//  reads them (UDWolfScript). An open script's problems, what the game
//  stops at and what it says running each action in the project's world
//  (UDWolfScriptWorld: the map's entities, the sound scripts, the models'
//  animations, the game's files), go out as textDocument/publishDiagnostics;
//  completion offers the events a block takes, the actions an event's body
//  takes, for "trigger" the map's blocks and their trigger events, and for
//  each param what it can be; hover gives an event's or action's syntax and
//  a param's kind and what it names; definition goes from "trigger <name>
//  <event>" to that block's trigger event, and from what a param names to
//  its block, sound script, animation or file. Scripts are read when asked
//  for and again when they change; the map, the sound scripts and the
//  models once, until one changes.
//

#import <Foundation/Foundation.h>
#import "UDGameLanguageServer.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDWolfScriptLanguageServer : UDGameLanguageServer

/// A server over @a fileSystem's scripts, or over the open documents alone.
- (instancetype)initWithFileSystem:(nullable idFileSystem *)fileSystem;

@end

NS_ASSUME_NONNULL_END
