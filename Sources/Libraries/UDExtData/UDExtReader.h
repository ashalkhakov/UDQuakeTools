/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtReader.h — what Jedi Academy's ext_data readers share of its
 * q_shared (OpenJK's codemp/qcommon/q_shared.c, code/qcommon/q_shared.cpp:
 * the same reading in both games): COM_ParseExt, COM_ParseString,
 * COM_ParseInt, COM_ParseFloat, COM_ParseVec4, SkipRestOfLine,
 * SkipBracedSection, COM_ParseWarning, and bg_saberLoad's BG_ParseLiteral.
 *
 * Not in the engine: a reader keeps each token it reads (its text and its
 * bytes in the file, UDConfigToken) and what the game printed (a
 * UDConfigProblem at the token it was reading), so that an editor knows
 * where a value is, and the Issues what the game says of it.
 *
 * The functions take the reader where the engine's take its globals; the
 * text read is the reader's (a file's bytes and a 0 after them).
 */

#import <Foundation/Foundation.h>
#import "UDConfigText.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDExtReader : NSObject

/// A reader of @a text (a file's bytes), its parse session named
/// @a parseName (COM_BeginParseSession's name, which COM_ParseWarning
/// prints).
- (instancetype)initWithText:(NSData *)text parseName:(NSString *)parseName;

/// Whether it reads as single player does (code/qcommon/q_shared.cpp):
/// COM_ParseInt, COM_ParseFloat and COM_ParseString print their own
/// messages there, not COM_ParseWarning's.
@property (nonatomic) BOOL singlePlayer;
/// The text with a 0 after it: what the engine reads.
@property (nonatomic, readonly) NSData *buffer;
/// Its first byte: where a read starts.
@property (nonatomic, readonly) const char *start;
/// COM_BeginParseSession again, @a name its name: line 1.
- (void)beginParseSession:(NSString *)name;
/// The line the session is on (com_lines): where a block starts, for a
/// block read alone.
- (void)setLine:(int)line;

/// The tokens read, in order.
@property (nonatomic, readonly) NSArray<UDConfigToken *> *tokens;
/// The last token read, nil for none (or the end).
@property (nonatomic, readonly, nullable) UDConfigToken *lastToken;
/// The tokens read since @a mark (a count of tokens).
- (NSArray<UDConfigToken *> *)tokensSince:(NSUInteger)mark;

/// What the game printed, in order.
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;
/// Com_Printf: @a message (its colour codes and line break taken off) at
/// the last token read (where there is none, where the reading is: @a at),
/// an error where the game prints it red (S_COLOR_RED) or as an "ERROR".
- (void)print:(NSString *)message at:(nullable const char *)at;
/// Com_Printf of @a message at @a token.
- (void)print:(NSString *)message token:(UDConfigToken *)token;
/// Where in the file @a p is.
- (NSUInteger)locationOf:(nullable const char *)p;

@end

/// COM_ParseExt: the next token ("" at the end, or at a line break without
/// @a allowLineBreaks), *data_p past it (NULL at the end).
const char *UDX_COM_ParseExt(UDExtReader *reader, const char *_Nullable *_Nonnull data_p, BOOL allowLineBreaks);
/// COM_ParseString: *s the next token on the line. It never says it failed
/// (its test is of the pointer, not of the token): "" at a line's end.
BOOL UDX_COM_ParseString(UDExtReader *reader, const char *_Nullable *_Nonnull data, const char *_Nonnull *_Nonnull s);
/// COM_ParseInt, COM_ParseFloat: YES (failed), and the game's warning, where
/// the line has no token left.
BOOL UDX_COM_ParseInt(UDExtReader *reader, const char *_Nullable *_Nonnull data, int *i);
BOOL UDX_COM_ParseFloat(UDExtReader *reader, const char *_Nullable *_Nonnull data, float *f);
/// COM_ParseVec4: four floats.
BOOL UDX_COM_ParseVec4(UDExtReader *reader, const char *_Nullable *_Nonnull buffer, float c[_Nonnull 4]);
/// COM_ParseWarning: "WARNING: <session>, line <n>: <message>".
void UDX_COM_ParseWarning(UDExtReader *reader, NSString *message);
/// SkipRestOfLine.
void UDX_SkipRestOfLine(UDExtReader *reader, const char *_Nullable *_Nonnull data);
/// SkipBracedSection: tokens up to the brace closing @a depth's.
BOOL UDX_SkipBracedSection(UDExtReader *reader, const char *_Nullable *_Nonnull program, int depth);
/// Single player's SkipBracedSection (code/qcommon/q_shared.cpp): one
/// brace in already where the last token read was a '{'.
void UDX_SkipBracedSectionSP(UDExtReader *reader, const char *_Nullable *_Nonnull program);
/// BG_ParseLiteral: YES (failed), and what the game printed, where the next
/// token is not @a string.
BOOL UDX_BG_ParseLiteral(UDExtReader *reader, const char *_Nullable *_Nonnull data, const char *string);

/// Q_stricmp's equality.
BOOL UDX_Same(const char *a, const char *b);

NS_ASSUME_NONNULL_END
