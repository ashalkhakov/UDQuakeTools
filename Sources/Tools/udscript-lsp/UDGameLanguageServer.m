//
//  UDGameLanguageServer.m
//  udscript-lsp
//

#import "UDGameLanguageServer.h"
#import "idFileSystem.h"
#import "UDConfigText.h"

// LSP's DiagnosticSeverity
enum { UDSeverityError = 1, UDSeverityWarning = 2 };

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
    // read from the string: GNUstep's NSURL has no path for a scheme of
    // its own on Windows
    NSString *rest = nil;
    for (NSString *prefix in @[ @"quarry:/file/", @"quarry:///file/" ]) {
        if ([uri rangeOfString:prefix options:NSCaseInsensitiveSearch | NSAnchoredSearch].location != NSNotFound) {
            rest = [uri substringFromIndex:prefix.length];
            break;
        }
    }
    NSRange end = [rest rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"?#"]];
    if (rest != nil && end.location != NSNotFound) rest = [rest substringToIndex:end.location];
    NSString *path = [rest stringByRemovingPercentEncoding];
    return path.length > 0 ? path : nil;
}

#pragma mark - Texts

- (NSData *)fileSystemDataOfPath:(NSString *)path {
    if (_fileSystem == nil) return nil;
    void *buffer = NULL;
    int length = [_fileSystem readFile:path buffer:&buffer timestamp:NULL error:NULL];
    if (length < 0 || buffer == NULL) return nil;
    NSData *data = [NSData dataWithBytes:buffer length:(NSUInteger)length];
    [_fileSystem freeFile:buffer error:NULL];
    return data;
}

- (BOOL)fileSystemHasPath:(NSString *)path {
    // "A null buffer will just return the file length without loading."
    return _fileSystem != nil && [_fileSystem readFile:path buffer:NULL timestamp:NULL error:NULL] >= 0;
}

/// A file in the file system, or nil.
- (NSString *)fileSystemTextOfPath:(NSString *)path {
    NSData *data = [self fileSystemDataOfPath:path];
    if (data == nil) return nil;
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
    id<UDGameLanguageServerProjects> projects = self.projects;
    if (_fileSystem == nil && projects != nil && [root isKindOfClass:[NSString class]]) {
        NSURL *folder = [NSURL URLWithString:root];
        if (folder.isFileURL) _fileSystem = [projects fileSystemOfProjectInFolder:folder.path];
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

#pragma mark - Positions and problems

+ (NSDictionary *)positionOfByte:(NSUInteger)location inData:(NSData *)data {
    const char *bytes = data.bytes;
    location = MIN(location, data.length);
    NSUInteger line = 0, lineStart = 0;
    for (NSUInteger i = 0; i < location; i++) {
        if (bytes[i] == '\n') { line++; lineStart = i + 1; }
    }
    NSString *prefix = [[NSString alloc] initWithBytes:bytes + lineStart length:location - lineStart encoding:NSUTF8StringEncoding];
    return @{ @"line": @(line), @"character": @(prefix.length) };
}

+ (NSDictionary *)positionOfIndex:(NSUInteger)index inText:(NSString *)text {
    index = MIN(index, text.length);
    NSUInteger line = 0, lineStart = 0;
    for (NSUInteger i = 0; i < index; i++) {
        if ([text characterAtIndex:i] == '\n') { line++; lineStart = i + 1; }
    }
    return @{ @"line": @(line), @"character": @(index - lineStart) };
}

- (void)publishProblems:(NSArray<UDConfigProblem *> *)problems ofPath:(NSString *)path source:(NSString *)source {
    NSString *uri = [[self class] URIForPath:path];
    NSMutableArray *diagnostics = [NSMutableArray array];
    if ([self openTextOfDocument:uri] != nil) {
        NSData *data = [[self textOfPath:path] dataUsingEncoding:NSUTF8StringEncoding];
        const char *bytes = data.bytes;
        for (UDConfigProblem *problem in problems) {
            NSUInteger end = problem.location;
            while (end < data.length && (unsigned char)bytes[end] > ' ') end++;
            [diagnostics addObject:@{
                @"range": @{ @"start": [[self class] positionOfByte:problem.location inData:data],
                             @"end": [[self class] positionOfByte:end inData:data] },
                @"severity": @(problem.isError ? UDSeverityError : UDSeverityWarning),
                @"source": source,
                @"message": problem.message }];
        }
    }
    [self.connection sendNotification:@"textDocument/publishDiagnostics"
                               params:@{ @"uri": uri, @"diagnostics": diagnostics }];
}

#pragma mark - For subclasses

- (BOOL)readsPath:(NSString *)path {
    return YES;
}

- (void)pathDidChange:(NSString *)path {
}

@end
