/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuConsole.h — the game's configs run as the engine runs them as it
 * starts (ioq3's qcommon/common.c Com_ExecuteCfg; cmd.c's command buffer,
 * Cbuf_Execute, Cmd_TokenizeString, exec): default.cfg, q3config.cfg,
 * autoexec.cfg, what they bind (cl_keys.c's bind, unbind, unbindall) and
 * set (cvar.c's set, seta, sets, setu; a cvar's name as a command) made
 * the display's, before its menus' bind items read them (the UI's
 * Controls_GetConfig). The rest of their commands are the game's: not run.
 */

#import "UDMenuDisplay.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDMenuDisplay (UDMenuConsole)

/// Cbuf_InsertText and Cbuf_Execute: @a text's commands run, those an
/// exec reads run before the rest.
- (void)executeText:(NSString *)text;

/// Com_ExecuteCfg: exec default.cfg, q3config.cfg, autoexec.cfg; then
/// the controls' keys read from the bindings (Controls_GetConfig, as the
/// UI starts after).
- (void)executeConfigs;

@end

NS_ASSUME_NONNULL_END
