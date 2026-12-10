/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuKeyBindings.h — what the game knows of its keys' bindings, which
 * Team Arena's bind items show and change:
 *
 * - UDMenuKeyBindings: the client's (ioq3's client/cl_keys.c): each key's
 *   command (keys[].binding), a key's name and back (keynames[],
 *   Key_KeynumToString, Key_StringToKeynum), and the console's bind,
 *   unbind and unbindall.
 * - UDMenuControls: the UI's (ui_shared.c's g_bindings): the commands a
 *   bind item can be, each with up to two keys, read from the client's
 *   (Controls_GetConfig) and written back (Controls_SetConfig).
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface UDMenuKeyBindings : NSObject

/// Key_StringToKeynum: a key's number from its name (one character, its
/// lower case; "0x11"; a keynames[] name, case ignored), -1 for none.
+ (int)keynumForString:(NSString *)string;
/// Key_KeynumToString: a key's name (a printable character, a keynames[]
/// name, or "0x11").
+ (NSString *)stringForKeynum:(int)keynum;

/// Key_SetBinding, Key_GetBinding ("" for none, or a key out of range).
- (void)setBinding:(NSString *)binding forKey:(int)keynum;
- (NSString *)bindingOfKey:(int)keynum;

/// Key_Bind_f, Key_Unbind_f, Key_Unbindall_f: the console's commands, of
/// their arguments (the command's name first).
- (void)bind:(NSArray<NSString *> *)args;
- (void)unbind:(NSArray<NSString *> *)args;
- (void)unbindAll;

@end

@interface UDMenuControls : NSObject

/// g_bindings as the UI starts: no key of any command known yet.
- (instancetype)init;

/// Controls_GetConfig: each command's first two keys, the client's.
- (void)getConfig:(UDMenuKeyBindings *)keys;
/// Controls_SetConfig: each command's keys bound to it in the client's
/// (its in_restart the game's).
- (void)setConfig:(UDMenuKeyBindings *)keys;

/// BindingIDFromName: the command's index, -1 for one not in the table.
- (int)idOfCommand:(NSString *)command;
/// BindingFromName: its keys' names, upper case ("UPARROW or W"); "???"
/// for none.
- (NSString *)nameOfBinding:(NSString *)command;

/// Item_Bind_HandleKey's: @a command's keys unbound (Backspace, or the
/// key -1).
- (void)unbindCommand:(NSString *)command keys:(UDMenuKeyBindings *)keys;
/// Item_Bind_HandleKey's: @a key taken from the commands that had it and
/// made @a command's (its first, its second, or its only one again).
- (void)bindKey:(int)key toCommand:(NSString *)command keys:(UDMenuKeyBindings *)keys;

@end

NS_ASSUME_NONNULL_END
