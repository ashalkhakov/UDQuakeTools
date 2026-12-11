//
//  UDScriptLanguageServer.h
//  udscript-lsp
//
//  The language server for a mod's scripts. It answers
//  textDocument/definition from a UDScriptIndex of every .script the file
//  system has, completion and hover from it and from the events
//  doom_events.script declares. Open documents' text overrides the file
//  system's; workspace/didChangeWatchedFiles says when the file system's
//  changed. The file system and the texts are UDGameLanguageServer's; the
//  protocol is LSPServerKit's.
//

#import <Foundation/Foundation.h>
#import "UDGameLanguageServer.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDScriptLanguageServer : UDGameLanguageServer

/// A server over @a fileSystem's scripts, or over the open documents alone.
- (instancetype)initWithFileSystem:(nullable idFileSystem *)fileSystem;

@end

NS_ASSUME_NONNULL_END
