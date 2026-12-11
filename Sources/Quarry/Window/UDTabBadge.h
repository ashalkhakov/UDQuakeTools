/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDTabBadge.h — RDLKit's RDLTabBadge (LGPL 2.1, from the XForms Designer's
 * XFDBadge): a tab bar item's icon, drawn rather than shipped.
 */

#import <AppKit/AppKit.h>

@interface NSImage (UDTabBadge)
/// A round badge of colour @a red @a green @a blue carrying one or two
/// letters, for a tab bar item. Cached: the same badge again is free.
+ (NSImage *)ud_badgeWithLetters:(NSString *)letters red:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue;
@end
