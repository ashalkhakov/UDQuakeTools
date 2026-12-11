/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDStringEdPackage.h — Jedi Academy's strings: the StringEd files (the
 * .str files in a language's folder under strings/, each with its .ste
 * where there is one) read,
 * and a string found by its reference ("MENUS_PLAY": the file menus.str's
 * entry PLAY). A menu's "@MENUS_PLAY" is that string.
 */

#import <Foundation/Foundation.h>
#import "idFileAccess.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDStringEdPackage : NSObject

/// Every strings/**/*.str file of @a fileSystem's whose folder is named
/// @a language (case ignored) read, sorted, each then its .ste where there
/// is one. A file's first error ends its reading (what it set before
/// stays), its message in -problems.
- (instancetype)initWithFileSystem:(nullable id<idFileSystemReading>)fileSystem language:(NSString *)language;
/// One file's @a text read, as the file @a fileName
/// ("strings/english/menus.str", which names its entries): its message,
/// nil where it read.
- (nullable NSString *)loadText:(NSData *)text fileName:(NSString *)fileName;

/// The string of @a reference ("MENUS_PLAY", case ignored),
/// "" for none.
- (NSString *)stringOf:(NSString *)reference;
/// The number of strings read.
@property (nonatomic, readonly) NSUInteger count;
/// What could not be read: a file's name and its message.
@property (nonatomic, readonly) NSArray<NSString *> *problems;

@end

NS_ASSUME_NONNULL_END
