/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDGameDetectionService.h — which game a pak is, as the built-in game
 * profiles say (UDGameProfile: its folders, its paks' names and format, its
 * files).
 */

#import <Foundation/Foundation.h>
#import "UDGame.h"

@class UDArchiveEntry;

NS_ASSUME_NONNULL_BEGIN

@interface UDGameDetectionService : NSObject

- (UDGame *)detectGameForURL:(nullable NSURL *)url
                     entries:(NSArray<UDArchiveEntry *> *)entries
             codecIdentifier:(nullable NSString *)formatIdentifier;

@end

NS_ASSUME_NONNULL_END
