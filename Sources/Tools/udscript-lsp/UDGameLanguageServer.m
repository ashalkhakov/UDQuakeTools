//
//  UDGameLanguageServer.m
//  udscript-lsp
//

#import "UDGameLanguageServer.h"
#import "idFileSystem.h"

@implementation UDGameLanguageServer

- (instancetype)initWithName:(NSString *)name fileSystem:(idFileSystem *)fileSystem {
    if (!(self = [super initWithName:name])) return nil;
    _fileSystem = fileSystem;
    [self.connection setNotificationAction:@selector(didChangeWatchedFiles:) forMethod:@"workspace/didChangeWatchedFiles"];
    return self;
}

#pragma mark - URIs

+ (NSString *)URIForPath:(NSString *)path {
    NSString *escaped = [path stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
    return [@"quarry:/file/" stringByAppendingString:escaped];
}

+ (NSString *)pathForURI:(NSString *)uri {
    NSURL *url = [NSURL URLWithString:uri];
    if (![url.scheme.lowercaseString isEqualToString:@"quarry"] || ![url.path hasPrefix:@"/file/"]) return nil;
    NSString *path = [url.path substringFromIndex:@"/file/".length];
    return path.length > 0 ? path : nil;
}

#pragma mark - Texts

/// A file in the file system, or nil.
- (NSString *)fileSystemTextOfPath:(NSString *)path {
    if (_fileSystem == nil) return nil;
    void *buffer = NULL;
    int length = [_fileSystem readFile:path buffer:&buffer timestamp:NULL error:NULL];
    if (length < 0 || buffer == NULL) return nil;
    NSData *data = [NSData dataWithBytes:buffer length:(NSUInteger)length];
    [_fileSystem freeFile:buffer error:NULL];
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]
        ?: [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
}

- (NSString *)textOfPath:(NSString *)path {
    return [self openTextOfDocument:[[self class] URIForPath:path]] ?: [self fileSystemTextOfPath:path];
}

- (NSString *)textOfDocument:(NSString *)uri {
    NSString *path = [[self class] pathForURI:uri];
    return path ? [self textOfPath:path] : nil;
}

- (NSArray<NSString *> *)pathsInDirectory:(NSString *)directory extension:(NSString *)extension {
    if (_fileSystem == nil) return @[];
    idFileList *files = [_fileSystem listFilesTree:directory extension:extension sorted:YES inGameDir:@"" error:NULL];
    NSArray<NSString *> *paths = [files.list copy] ?: @[];
    [_fileSystem freeFileList:files];
    return paths;
}

#pragma mark - UDLanguageServer

/// The project's file system, when it was not given one.
- (void)serverWillInitialize {
    NSString *root = self.initializeParams[@"rootUri"];
    if (_fileSystem == nil && _fileSystemOfFolder && [root isKindOfClass:[NSString class]]) {
        NSURL *folder = [NSURL URLWithString:root];
        if (folder.isFileURL) _fileSystem = _fileSystemOfFolder(folder.path);
    }
}

- (void)documentDidChange:(NSString *)uri {
    NSString *path = [[self class] pathForURI:uri];
    if (path != nil) [self pathDidChange:path];
}

- (void)didChangeWatchedFiles:(NSDictionary *)params {
    for (NSDictionary *change in params[@"changes"]) {
        NSString *path = [[self class] pathForURI:change[@"uri"] ?: @""];
        if (path != nil && [self readsPath:path]) [self pathDidChange:path];
    }
}

#pragma mark - For subclasses

- (BOOL)readsPath:(NSString *)path {
    return YES;
}

- (void)pathDidChange:(NSString *)path {
}

@end
