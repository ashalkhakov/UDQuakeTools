/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuTestFiles.h — a game's files for UDMenus' tests, in memory.
 */

#import <Foundation/Foundation.h>
#import "idFileAccess.h"

NS_ASSUME_NONNULL_BEGIN

/// A game's files: path → text (an NSString, as UTF-8) or bytes (NSData).
@interface UDMenuTestFiles : NSObject <idFileSystemReading>
@property (nonatomic, copy) NSDictionary<NSString *, id> *files;
@end

NS_ASSUME_NONNULL_END
