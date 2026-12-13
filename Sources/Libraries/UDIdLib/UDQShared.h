/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDQShared.h — idTech 3's q_shared.c (ioq3), what its readers share:
 * COM_ParseExt and COM_Parse (words and quoted strings, // and C comments
 * skipped, the lines counted), and the info strings' Info_SetValueForKey,
 * Info_RemoveKey and Info_ValueForKey.
 *
 * The engine keeps the parse's lines in globals (COM_BeginParseSession);
 * here a parse session holds them, and, not in the engine, where the last
 * token started (what an editor rewrites). The menus read without one.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#define UD_MAX_TOKEN_CHARS 1024
#define UD_MAX_INFO_STRING 1024
#define UD_MAX_INFO_KEY 1024
#define UD_MAX_INFO_VALUE 1024

/// COM_BeginParseSession's state: com_lines, com_tokenline; and, not in
/// the engine, where the last token started (its opening quote, for a
/// quoted one), NULL for none, and whether the last parse ran out of data
/// inside a comment (what an editor's cursor at the end of the data is in).
typedef struct UDParseSession {
    int lines;
    int tokenline;
    const char *_Nullable tokenStart;
    BOOL endedInComment;
} UDParseSession;

/// COM_BeginParseSession: line 1, no token yet.
void UD_COM_BeginParseSession(UDParseSession *session);
/// COM_GetCurrentParseLine: the last token's line, or the line reached.
int UD_COM_GetCurrentParseLine(const UDParseSession *session);

/// COM_ParseExt( data_p, allowLineBreaks ): the next token into @a com_token
/// ("" at the end, or at a line break when @a allowLineBreaks is NO);
/// *data_p moved past it, NULL at the end. @a session, where there is one,
/// counts the lines and notes where the token started.
const char *UD_COM_ParseExtIn(UDParseSession *_Nullable session, const char *_Nullable *_Nonnull data_p,
                              BOOL allowLineBreaks, char com_token[_Nonnull UD_MAX_TOKEN_CHARS]);
/// COM_ParseExt without a session (the menus' scripts).
const char *UD_COM_ParseExt(const char *_Nullable *_Nonnull data_p, BOOL allowLineBreaks, char com_token[_Nonnull UD_MAX_TOKEN_CHARS]);
/// COM_Parse: COM_ParseExt( data_p, qtrue ).
const char *UD_COM_Parse(UDParseSession *_Nullable session, const char *_Nullable *_Nonnull data_p, char com_token[_Nonnull UD_MAX_TOKEN_CHARS]);

/// Info_ValueForKey: @a key's value in @a s (case ignored), "" for none
/// (into @a value).
const char *UD_Info_ValueForKey(const char *s, const char *key, char value[_Nonnull UD_MAX_INFO_VALUE]);
/// Info_RemoveKey: @a key's pair taken out of @a s.
void UD_Info_RemoveKey(char *s, const char *key);
/// Info_SetValueForKey: @a key made @a value in @a s (an empty one taken
/// out), the newest pair first; NO and what it printed in @a problem where
/// a key or value has a '\\', ';' or '"', or the string would be too long.
BOOL UD_Info_SetValueForKey(char s[_Nonnull UD_MAX_INFO_STRING], const char *key, const char *value,
                            NSString *_Nullable *_Nullable problem);

NS_ASSUME_NONNULL_END
