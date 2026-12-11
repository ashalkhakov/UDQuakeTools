/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDImageAppKit.m
 */

#import "UDImageAppKit.h"

@implementation UDImage (UDAppKit)

- (NSImage *)ud_appKitImage {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:self.width pixelsHigh:self.height
                                                                 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
                                                                colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:self.width * 4
                                                                  bitsPerPixel:32];
    memcpy(rep.bitmapData, self.pixels.bytes, (size_t)(self.width * self.height * 4));
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(self.width, self.height)];
    [image addRepresentation:rep];
    return image;
}

@end
