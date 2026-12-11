/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusTokenizer.h — IBIze's tokenizer (Tokenizer.cpp, OpenJK's
 * codemp/icarus), ported to C: parse streams (the text, a character or a
 * token put back, a #define's value), its symbols' lookup, #include,
 * #ifdef, #define and the rest, and the tokens. Not in IBIze: each token
 * knows where in the text it was read (the text's own bytes, or for what a
 * stream not of the text gave, the last place the text gave), and an
 * #include reads a file through a callback.
 */

#ifndef UD_ICARUS_TOKENIZER_H
#define UD_ICARUS_TOKENIZER_H

#include <stddef.h>
#include <stdbool.h>

#define UD_ICARUS_MAX_STRING_LENGTH 256
#define UD_ICARUS_MAX_IDENTIFIER_LENGTH 128

#define UD_TKF_IGNOREDIRECTIVES         0x00000001
#define UD_TKF_USES_EOL                 0x00000002
#define UD_TKF_NODIRECTIVES             0x00000004
#define UD_TKF_WANTUNDEFINED            0x00000008
#define UD_TKF_WIDEUNDEFINEDSYMBOLS     0x00000010
#define UD_TKF_RAWSYMBOLSONLY           0x00000020
#define UD_TKF_NUMERICIDENTIFIERSTART   0x00000040
#define UD_TKF_IGNOREKEYWORDS           0x00000080
#define UD_TKF_NOCASEKEYWORDS           0x00000100
#define UD_TKF_NOUNDERSCOREINIDENTIFIER 0x00000200
#define UD_TKF_NODASHINIDENTIFIER       0x00000400
#define UD_TKF_COMMENTTOKENS            0x00000800

enum {
    UD_TKERR_NONE,
    UD_TKERR_UNKNOWN,
    UD_TKERR_BUFFERCREATE,
    UD_TKERR_UNRECOGNIZEDSYMBOL,
    UD_TKERR_DUPLICATESYMBOL,
    UD_TKERR_STRINGLENGTHEXCEEDED,
    UD_TKERR_IDENTIFIERLENGTHEXCEEDED,
    UD_TKERR_EXPECTED_INTEGER,
    UD_TKERR_EXPECTED_IDENTIFIER,
    UD_TKERR_EXPECTED_STRING,
    UD_TKERR_EXPECTED_CHAR,
    UD_TKERR_EXPECTED_FLOAT,
    UD_TKERR_UNEXPECTED_TOKEN,
    UD_TKERR_INVALID_DIRECTIVE,
    UD_TKERR_INCLUDE_FILE_NOTFOUND,
    UD_TKERR_UNMATCHED_DIRECTIVE,
    UD_TKERR_USERERROR,
};

/// keywordArray_t: a name and its value, a table ending in "".
typedef struct {
    const char *keyword;
    int value;
} UDIcarusKeyword;

/// What a token is (CToken's subclasses).
typedef enum {
    UDIcarusTokenBase,          // CToken: TK_EOF
    UDIcarusTokenChar,
    UDIcarusTokenString,
    UDIcarusTokenInt,
    UDIcarusTokenFloat,
    UDIcarusTokenIdentifier,
    UDIcarusTokenComment,
    UDIcarusTokenUser,          // a symbol, a keyword, TK_EOL
    UDIcarusTokenUndefined,
} UDIcarusTokenKind;

typedef struct UDIcarusToken_s {
    UDIcarusTokenKind kind;
    char *string;
    long intValue;
    float floatValue;
    int userValue;
    /// Where in the text it starts and ends (not IBIze's).
    size_t location, end;
    /// How many of its string's first bytes are not in the text (GetToEndOfLine's space).
    size_t lead;
    struct UDIcarusToken_s *next;
} UDIcarusTok;

typedef struct UDIcarusTokenizer_s UDIcarusTokenizer;

/// An error the tokenizer reports (its Error: "Error -- %d, %s"), where.
typedef void (*UDIcarusTokenizerErrorProc)(void *context, const char *message, size_t location);
/// An #include's file, read (malloc'd, the caller frees); NULL for none.
typedef unsigned char *(*UDIcarusIncludeProc)(void *context, const char *filename, long *size);

UDIcarusTokenizer *UDIcarusTokenizerCreate(unsigned flags);
void UDIcarusTokenizerDelete(UDIcarusTokenizer *tokenizer);
void UDIcarusTokenizerSetSymbols(UDIcarusTokenizer *tokenizer, const UDIcarusKeyword *symbols);
const UDIcarusKeyword *UDIcarusTokenizerSetKeywords(UDIcarusTokenizer *tokenizer, const UDIcarusKeyword *keywords);
void UDIcarusTokenizerSetErrorProc(UDIcarusTokenizer *tokenizer, UDIcarusTokenizerErrorProc proc,
                                   UDIcarusIncludeProc include, void *context);
/// The text, its bytes the text's own places (AddParseStream).
void UDIcarusTokenizerAddParseStream(UDIcarusTokenizer *tokenizer, const unsigned char *data, long size);

UDIcarusTok *UDIcarusGetToken(UDIcarusTokenizer *tokenizer, unsigned onFlags, unsigned offFlags);
void UDIcarusPutBackToken(UDIcarusTokenizer *tokenizer, UDIcarusTok *token, bool commented, const char *addedChars,
                          bool ignoreThisTokenType);
UDIcarusTok *UDIcarusGetToEndOfLine(UDIcarusTokenizer *tokenizer, int tokenType);
long UDIcarusTokenizerGetRemainingSize(UDIcarusTokenizer *tokenizer);
int UDIcarusTokenizerGetCurLine(UDIcarusTokenizer *tokenizer);
/// Where the last token GetToken gave starts and ends (not IBIze's).
void UDIcarusTokenizerLastToken(UDIcarusTokenizer *tokenizer, size_t *location, size_t *end);

int UDIcarusTokenType(UDIcarusTok *token);
const char *UDIcarusTokenStringValue(UDIcarusTok *token);
int UDIcarusTokenIntValue(UDIcarusTok *token);
float UDIcarusTokenFloatValue(UDIcarusTok *token);
void UDIcarusTokenDelete(UDIcarusTok *token);

/// HandleFloat's sum of @a text's digits ("12.5", no sign): the float the
/// tokenizer makes of it.
float UDIcarusFloatOfDigits(const char *text);

#endif
