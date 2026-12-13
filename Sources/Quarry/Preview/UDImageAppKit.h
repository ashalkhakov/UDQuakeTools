/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDImageAppKit.h — an image as AppKit shows it.
 */

#import <Cocoa/Cocoa.h>
#import "UDImageProgram.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDImage (UDAppKit)
/// Its pixels (RGBA, 8 bits each) in an NSImage of its size.
- (NSImage *)ud_appKitImage;
@end

NS_ASSUME_NONNULL_END
