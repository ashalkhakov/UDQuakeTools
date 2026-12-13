//
//  UDIcarusLanguageServer.h
//  udscript-lsp
//
//  The language server for Jedi Academy's ICARUS scripts: a script's source
//  (scripts/…/*.txt) or a compiled script opened as its source (*.IBI).
//  An open script's problems, what IBIze stops at and the set keys and
//  values neither game knows, go out as textDocument/publishDiagnostics;
//  completion offers the statements, set's keys and the names a key's value
//  is one of, an argument's words (affect's FLUSH, camera's commands …),
//  the scripts run names, and the tasks, variables and signals the script
//  makes; hover gives a statement's syntax, a key's value and what it does;
//  a script's name goes to its source (or its .IBI), a task's, a
//  variable's to where the script makes it.
//

#import <Foundation/Foundation.h>
#import "UDGameLanguageServer.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDIcarusLanguageServer : UDGameLanguageServer

/// A server over @a fileSystem's scripts, or over the open documents alone.
- (instancetype)initWithFileSystem:(nullable idFileSystem *)fileSystem;

@end

NS_ASSUME_NONNULL_END
