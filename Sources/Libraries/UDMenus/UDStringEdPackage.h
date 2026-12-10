/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDStringEdPackage.h — Jedi Academy's string package (OpenJK's
 * qcommon/stringed_ingame.cpp, CStringEdPackage): the strings/<language>/
 * *.str files read as SE_LoadLanguage reads them, a string found as
 * SE_GetString finds it ("MENUS_PLAY": the file MENUS's reference PLAY). A
 * menu's "@MENUS_PLAY" is that string.
 */

#import <Foundation/Foundation.h>
#import "idFileAccess.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDStringEdPackage : NSObject

/// SE_LoadLanguage( @a language ): every strings/<language>/*.str file of
/// @a fileSystem's (the language's folder's case ignored) read, each then
/// its .ste, where there is one. A file that does not parse is left out,
/// its message in -problems.
- (instancetype)initWithFileSystem:(nullable id<idFileSystemReading>)fileSystem language:(NSString *)language;
/// SE_Load_Actual's parse of one file's @a text, as the file @a fileName
/// ("strings/english/menus.str"): its message, nil where it read.
- (nullable NSString *)loadText:(NSData *)text fileName:(NSString *)fileName;

/// SE_GetString: the string of @a reference ("MENUS_PLAY", case ignored),
/// "" for none.
- (NSString *)stringOf:(NSString *)reference;
/// The number of strings read.
@property (nonatomic, readonly) NSUInteger count;
/// What could not be read: a file's name and its message.
@property (nonatomic, readonly) NSArray<NSString *> *problems;

@end

NS_ASSUME_NONNULL_END
