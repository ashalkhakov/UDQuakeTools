#import "UDArchiveEntry.h"

@implementation UDArchiveEntry

@synthesize path = _path;
@synthesize name = _name;
@synthesize size = _size;
@synthesize contentType = _contentType;
@synthesize modifiedAt = _modifiedAt;
@synthesize parent = _parent;

- (instancetype)initWithPath:(NSString *)path
                        size:(uint64_t)size
                 contentType:(NSString *)contentType
                  modifiedAt:(NSDate *)modifiedAt
                      source:(id<UDContentSource>)source {
    NSParameterAssert(path.length > 0);
    NSParameterAssert(contentType.length > 0);
    NSParameterAssert(modifiedAt != nil);

    self = [super init];
    if (!self) {
        return nil;
    }

    NSString *normalizedPath = [path stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];
    _path = [normalizedPath copy];
    _name = [_path.lastPathComponent copy];
    _size = size;
    _contentType = [contentType copy];
    _modifiedAt = [modifiedAt copy];
    _contentSource = source;

    return self;
}

- (id<UDContentSource>)contentSource {
    return _contentSource;
}

- (void)setContentSource:(id<UDContentSource>)contentSource {
    _contentSource = contentSource;
}

- (id<UDContentSource>)source {
    return self.contentSource;
}

- (void)setSource:(id<UDContentSource>)source {
    self.contentSource = source;
}

- (id<UDContentSource>)stagedSource {
    return self.contentSource;
}

- (void)setStagedSource:(id<UDContentSource>)stagedSource {
    self.contentSource = stagedSource;
}

- (instancetype)entryByCopyingWithPath:(NSString *)path
                         contentSource:(id<UDContentSource>)contentSource
                            modifiedAt:(NSDate *)modifiedAt {
    id<UDContentSource> effectiveSource = contentSource ?: self.contentSource;
    uint64_t effectiveSize = effectiveSource ? effectiveSource.length : self.size;
    return [[UDArchiveEntry alloc] initWithPath:path
                                           size:effectiveSize
                                    contentType:self.contentType
                                     modifiedAt:modifiedAt ?: self.modifiedAt
                                         source:effectiveSource];
}

+ (BOOL)isPlainTextAtPath:(NSString *)path data:(NSData *)data {
    NSString *ext = path.pathExtension;
    static NSArray *textExts = nil;
    if (!textExts) {
        textExts = @[@"txt", @"cfg", @"mtr", @"def", @"script", @"shader", @"rc", @"menu", @"qc", @"lst", @"font", @"skin", @"map", @"ini", @"json"];
    }
    if ([textExts containsObject:[ext lowercaseString]]) {
        return YES;
    }

    NSUInteger len = MIN(data.length, 512);
    if (len == 0) {
        return YES;
    }
    const char *bytes = data.bytes;
    for (NSUInteger i = 0; i < len; i++) {
        char c = bytes[i];
        if (c == '\0') {
            return NO;
        }
        if ((unsigned char)c < 32 && c != '\t' && c != '\n' && c != '\r') {
            return NO;
        }
    }
    return YES;
}

@end
