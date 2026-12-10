/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuCOMParse.h — q_shared.c's COM_ParseExt (ioq3), as the menus read a
 * script or a cvar list at run time (ui_shared.c's String_Parse): words
 * and quoted strings, // and C comments skipped.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#define UD_MAX_TOKEN_CHARS 1024

/// COM_ParseExt( data_p, allowLineBreaks ): the next token into @a com_token
/// ("" at the end, or at a line break when @a allowLineBreaks is NO);
/// *data_p moved past it, NULL at the end.
const char *UD_COM_ParseExt(const char *_Nullable *_Nonnull data_p, BOOL allowLineBreaks, char com_token[_Nonnull UD_MAX_TOKEN_CHARS]);

/// String_Parse: COM_ParseExt( p, qfalse )'s token, nil where it is empty.
NSString *_Nullable UD_String_Parse(const char *_Nullable *_Nonnull p);

NS_ASSUME_NONNULL_END
