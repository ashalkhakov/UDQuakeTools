/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuTestFiles.m — the tests' file system.
 */

#import "UDMenuTestFiles.h"

/// A file of the test file system's.
@interface UDMenuTestFile : NSObject <idFileReading>
@property (nonatomic, copy) NSString *path;
@property (nonatomic, copy) NSData *data;
@end

@implementation UDMenuTestFile
- (NSString *)fullPath { return self.path; }
- (int)read:(void *)buffer length:(int)len error:(NSError **)error {
    int n = MIN(len, (int)self.data.length);
    memcpy(buffer, self.data.bytes, n);
    return n;
}
- (int)length { return (int)self.data.length; }
- (unsigned int)timestamp { return 0; }
@end

@implementation UDMenuTestFiles

- (nullable NSData *)dataOf:(NSString *)relativePath {
    id file = self.files[relativePath];
    if ([file isKindOfClass:[NSData class]]) return file;
    return [file dataUsingEncoding:NSUTF8StringEncoding];
}

- (NSString *)osPathToRelativePath:(NSString *)osPath { return osPath; }

- (int)readFile:(NSString *)relativePath buffer:(void **)buffer timestamp:(unsigned int *)timestamp error:(NSError **)error {
    NSData *data = [self dataOf:relativePath];
    if (!data) return -1;
    if (buffer) {
        char *copy = malloc(data.length + 1);
        memcpy(copy, data.bytes, data.length);
        copy[data.length] = 0;
        *buffer = copy;
    }
    return (int)data.length;
}

- (BOOL)freeFile:(void *)buffer error:(NSError **)error { free(buffer); return YES; }

- (id<idFileReading>)openFileRead:(NSString *)relativePath allowCopyFiles:(BOOL)allowCopyFiles gamedir:(NSString *)gamedir error:(NSError **)error {
    NSData *data = [self dataOf:relativePath];
    if (!data) return nil;
    UDMenuTestFile *file = [[UDMenuTestFile alloc] init];
    file.path = relativePath;
    file.data = data;
    return file;
}

- (id<idFileReading>)openExplicitFileRead:(NSString *)osPath { return nil; }
- (BOOL)closeFile:(id<idFileReading>)f error:(NSError **)error { return YES; }

@end
