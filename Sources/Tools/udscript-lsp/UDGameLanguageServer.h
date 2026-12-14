//
//  UDGameLanguageServer.h
//  udscript-lsp
//
//  What udscript-lsp's servers share: a game's file system (the one it was
//  given, or the project's whose folder "initialize" names) and its files'
//  text, open documents' over the file system's. A file is named by its
//  path in the file system, as UDCode's UDQuakeTools extension names a game
//  file ("quarry:/file/script/lamp.script"). A subclass is told when a
//  file's text changed: opened, edited, closed, or changed on disk
//  (workspace/didChangeWatchedFiles).
//

#import <Foundation/Foundation.h>
#import <LSPServerKit/UDLanguageServer.h>

@class idFileSystem, UDConfigProblem;

NS_ASSUME_NONNULL_BEGIN

/// What gives a server without a file system the project's: udscript-lsp's
/// workspace of the folder "initialize" names.
@protocol UDGameLanguageServerProjects <NSObject>
/// The file system of the project in @a folder (its .qworkspace's, its
/// workspace started); nil, none.
- (nullable idFileSystem *)fileSystemOfProjectInFolder:(NSString *)folder;
@end

@interface UDGameLanguageServer : UDLanguageServer

/// A server over @a fileSystem's files, or over the open documents alone.
- (instancetype)initWithName:(NSString *)name fileSystem:(nullable idFileSystem *)fileSystem;

/// Without a file system: what it asks for the one of the project whose
/// folder "initialize" names (its rootUri), as it comes; nil, the open
/// documents' alone.
@property (nonatomic, weak, nullable) id<UDGameLanguageServerProjects> projects;
/// The file system, once "initialize" has found it; nil, none.
@property (nonatomic, readonly, nullable) idFileSystem *fileSystem;

+ (NSString *)URIForPath:(NSString *)path;
/// The path a quarry:/file/ URI names, or nil.
+ (nullable NSString *)pathForURI:(NSString *)uri;

/// A file as it is now: as open, or in the file system; nil, neither.
- (nullable NSString *)textOfPath:(NSString *)path;
/// A file's bytes in the file system (a map, a model: what is not opened
/// as text), nil for none.
- (nullable NSData *)fileSystemDataOfPath:(NSString *)path;
/// Whether the file system has @a path, without reading it.
- (BOOL)fileSystemHasPath:(NSString *)path;
/// @a directory's files with @a extension (".script"), in the file system.
- (NSArray<NSString *> *)pathsInDirectory:(NSString *)directory extension:(NSString *)extension;

/// The LSP position of byte @a location of UTF-8 @a data.
+ (NSDictionary *)positionOfByte:(NSUInteger)location inData:(NSData *)data;
/// The LSP position of index @a index of @a text.
+ (NSDictionary *)positionOfIndex:(NSUInteger)index inText:(NSString *)text;

/// textDocument/publishDiagnostics: @a problems (at their bytes in @a path's
/// text, as UTF-8), each to the end of the word it is at, from @a source;
/// none, if @a path is not open (a closed one's are taken away).
- (void)publishProblems:(NSArray<UDConfigProblem *> *)problems ofPath:(NSString *)path source:(NSString *)source;

#pragma mark For subclasses

/// Whether this server reads @a path; workspace/didChangeWatchedFiles's
/// other paths are let be. All, unless a subclass says.
- (BOOL)readsPath:(NSString *)path;
/// @a path's text changed: opened, edited, closed, or on disk.
- (void)pathDidChange:(NSString *)path;

@end

NS_ASSUME_NONNULL_END
