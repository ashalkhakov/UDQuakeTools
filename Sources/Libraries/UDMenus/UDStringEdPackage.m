/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDStringEdPackage.m — StringEd's .str files read line by line.
 */

#import "UDStringEdPackage.h"
#import "idFileSystem.h"

/// The languages whose texts get plain punctuation.
static NSArray<NSString *> *UDPlainPunctuationLanguages(void) {
    return @[@"english", @"french", @"german", @"italian", @"spanish", @"polish", @"russian"];
}

static BOOL UDIsBlank(unsigned char c) {
    return c == ' ' || c == '\t' || c == '\r';
}

/// @a line less its blanks at both ends.
static NSData *UDTrimmed(const unsigned char *start, const unsigned char *end) {
    while (start < end && UDIsBlank(*start)) start++;
    while (end > start && UDIsBlank(end[-1])) end--;
    return [NSData dataWithBytes:start length:(NSUInteger)(end - start)];
}

/// @a value less its blanks and one quote at each end.
static NSData *UDUnquoted(NSData *value) {
    const unsigned char *start = value.bytes, *end = start + value.length;
    while (start < end && UDIsBlank(*start)) start++;
    while (end > start && UDIsBlank(end[-1])) end--;
    if (start < end && *start == '"') start++;
    if (end > start && end[-1] == '"') end--;
    return [NSData dataWithBytes:start length:(NSUInteger)(end - start)];
}

static NSString *UDStringOfBytes(NSData *bytes) {
    return [[NSString alloc] initWithData:bytes encoding:NSISOLatin1StringEncoding] ?: @"";
}

/// A text's \n made line feeds and, where @a plain, its typographic
/// punctuation made plain.
static NSString *UDTextOf(NSData *raw, BOOL plain) {
    NSMutableData *text = [NSMutableData dataWithCapacity:raw.length];
    const unsigned char *s = raw.bytes, *end = s + raw.length;
    while (s < end) {
        unsigned char c = *s;
        if (c == '\\' && s + 1 < end && s[1] == 'n') {
            [text appendBytes:"\n" length:1];
            s += 2;
            continue;
        }
        if (plain) {
            const char *replacement = NULL;
            switch (c) {
                case 0x91: case 0x92: replacement = "'"; break;
                case 0x93: case 0x94: replacement = "\""; break;
                case 0x0B: replacement = "."; break;
                case 0x85: replacement = "..."; break;
                case 0x96: case 0x97: replacement = "-"; break;
                case '\t': replacement = " "; break;
                case '?':
                    if (s + 1 < end && s[1] == '.') {
                        [text appendBytes:"? " length:2];
                        s += 2;
                        continue;
                    }
                    break;
                default: break;
            }
            if (replacement) {
                [text appendBytes:replacement length:strlen(replacement)];
                s++;
                continue;
            }
        }
        [text appendBytes:&c length:1];
        s++;
    }
    return UDStringOfBytes(text);
}

@implementation UDStringEdPackage {
    NSString *_language;
    NSMutableDictionary<NSString *, NSString *> *_strings;   // by reference, upper-cased
    NSMutableArray<NSString *> *_problems;
}

- (instancetype)initWithFileSystem:(id<idFileSystemReading>)fileSystem language:(NSString *)language {
    self = [super init];
    if (self) {
        _language = [language copy];
        _strings = [NSMutableDictionary dictionary];
        _problems = [NSMutableArray array];
        for (NSString *path in [self filesOf:fileSystem]) {
            [self loadFile:path fileSystem:fileSystem];
        }
    }
    return self;
}

/// The language's .str files, sorted.
- (NSArray<NSString *> *)filesOf:(id<idFileSystemReading>)fileSystem {
    if (![(NSObject *)fileSystem isKindOfClass:[idFileSystem class]]) return @[];
    idFileList *list = [(idFileSystem *)fileSystem listFilesTree:@"strings" extension:@".str" sorted:YES inGameDir:nil error:NULL];
    NSMutableArray<NSString *> *files = [NSMutableArray array];
    for (NSString *path in list.list) {
        NSString *folder = path.stringByDeletingLastPathComponent.lastPathComponent;
        if ([folder caseInsensitiveCompare:_language] == NSOrderedSame) {
            [files addObject:path];
        }
    }
    return files;
}

/// The bytes of @a path, nil where it cannot be read.
static NSData *UDBytesOfFile(id<idFileSystemReading> fileSystem, NSString *path) {
    void *buffer = NULL;
    int len = [fileSystem readFile:path buffer:&buffer timestamp:NULL error:NULL];
    if (len < 0 || buffer == NULL) return nil;
    NSData *bytes = [NSData dataWithBytes:buffer length:(NSUInteger)len];
    [fileSystem freeFile:buffer error:NULL];
    return bytes;
}

/// @a path read, then its .ste where there is one.
- (void)loadFile:(NSString *)path fileSystem:(id<idFileSystemReading>)fileSystem {
    NSData *text = UDBytesOfFile(fileSystem, path);
    if (text == nil) {
        [_problems addObject:[NSString stringWithFormat:@"%@: cannot be read", path]];
        return;
    }
    if ([self loadText:text fileName:path] != nil) return;
    NSData *companion = UDBytesOfFile(fileSystem, [path.stringByDeletingPathExtension stringByAppendingPathExtension:@"ste"]);
    if (companion) {
        [self loadText:companion fileName:path];
    }
}

- (NSString *)loadText:(NSData *)text fileName:(NSString *)fileName {
    NSString *message = [self readText:text fileName:fileName];
    if (message) [_problems addObject:message];
    return message;
}

/// The file's lines read into its entries: the first error's message, nil
/// for none.
- (NSString *)readText:(NSData *)text fileName:(NSString *)fileName {
    NSString *prefix = [fileName.lastPathComponent.stringByDeletingPathExtension.uppercaseString stringByAppendingString:@"_"];
    BOOL english = [_language caseInsensitiveCompare:@"english"] == NSOrderedSame;
    NSString *reference = nil;
    NSString *englishText = nil;
    const unsigned char *s = text.bytes, *end = s + text.length;

    while (s < end) {
        const unsigned char *lineEnd = memchr(s, '\n', (size_t)(end - s));
        if (lineEnd == NULL) lineEnd = end;
        const unsigned char *next = lineEnd < end ? lineEnd + 1 : end;

        // a // outside quotes ends the line
        BOOL quoted = NO;
        for (const unsigned char *p = s; p < lineEnd; p++) {
            if (*p == '"') {
                quoted = !quoted;
            } else if (!quoted && *p == '/' && p + 1 < lineEnd && p[1] == '/') {
                lineEnd = p;
                break;
            }
        }
        NSData *line = UDTrimmed(s, lineEnd);
        s = next;
        if (line.length == 0) continue;

        // its first word, and the rest
        const unsigned char *l = line.bytes, *lend = l + line.length, *w = l;
        while (w < lend && !UDIsBlank(*w)) w++;
        NSString *word = UDStringOfBytes([NSData dataWithBytes:l length:(NSUInteger)(w - l)]);
        NSData *rest = [NSData dataWithBytes:w length:(NSUInteger)(lend - w)];

        if ([word caseInsensitiveCompare:@"VERSION"] == NSOrderedSame) {
            int version = atoi(UDStringOfBytes(UDUnquoted(rest)).UTF8String);
            if (version != 1) {
                return [NSString stringWithFormat:@"%@: version %d, not 1", fileName, version];
            }
        } else if ([word caseInsensitiveCompare:@"CONFIG"] == NSOrderedSame
                   || [word caseInsensitiveCompare:@"FILENOTES"] == NSOrderedSame
                   || [word caseInsensitiveCompare:@"NOTES"] == NSOrderedSame) {
            continue;
        } else if ([word caseInsensitiveCompare:@"REFERENCE"] == NSOrderedSame) {
            reference = [prefix stringByAppendingString:UDStringOfBytes(UDUnquoted(rest)).uppercaseString];
            englishText = nil;
            if (_strings[reference] == nil) _strings[reference] = @"";
        } else if ([word caseInsensitiveCompare:@"FLAGS"] == NSOrderedSame) {
            if (reference == nil) {
                return [NSString stringWithFormat:@"%@: FLAGS before any REFERENCE", fileName];
            }
        } else if ([word caseInsensitiveCompare:@"ENDMARKER"] == NSOrderedSame) {
            return nil;
        } else if (word.length > 5 && [[word substringToIndex:5] caseInsensitiveCompare:@"LANG_"] == NSOrderedSame) {
            if (reference == nil) {
                return [NSString stringWithFormat:@"%@: a text before any REFERENCE", fileName];
            }
            NSString *language = [word substringFromIndex:5];
            BOOL plain = NO;
            for (NSString *each in UDPlainPunctuationLanguages()) {
                if ([each caseInsensitiveCompare:language] == NSOrderedSame) plain = YES;
            }
            NSString *value = UDTextOf(UDUnquoted(rest), plain);
            if (english) {
                _strings[reference] = value;
            } else if ([language caseInsensitiveCompare:@"english"] == NSOrderedSame) {
                englishText = value;
                _strings[reference] = value;
            } else if ([language caseInsensitiveCompare:_language] == NSOrderedSame) {
                _strings[reference] = [value caseInsensitiveCompare:@"#same"] == NSOrderedSame ? (englishText ?: @"") : value;
            } else {
                return [NSString stringWithFormat:@"%@: a text in %@ in a file of %@", fileName, language, _language];
            }
        } else {
            return [NSString stringWithFormat:@"%@: %@: not a StringEd line", fileName, word];
        }
    }
    return [NSString stringWithFormat:@"%@: no ENDMARKER (the file may be cut short)", fileName];
}

- (NSString *)stringOf:(NSString *)reference {
    return _strings[reference.uppercaseString] ?: @"";
}

- (NSUInteger)count {
    return _strings.count;
}

- (NSArray<NSString *> *)problems {
    return [_problems copy];
}

@end
