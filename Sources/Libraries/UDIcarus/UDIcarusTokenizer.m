/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusTokenizer.m — Tokenizer.cpp (OpenJK's codemp/icarus, IBIze's
 * tokenizer), ported to C. What differs: the places in the text each
 * character and token come from (none in IBIze), an #include read through
 * a callback, and the numbers' sums done as a 32-bit Windows build of
 * IBIze did them (a long of 32 bits; the float sums in x87's double, each
 * stored as a float).
 */

#include "UDIcarusTokenizer.h"
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <stdint.h>
#include <strings.h>

#define UD_TK_EOF -1
#define UD_TK_UNDEFINED 0
#define UD_TK_COMMENT 1
#define UD_TK_EOL 2
#define UD_TK_CHAR 3
#define UD_TK_STRING 4
#define UD_TK_INT 5
#define UD_TK_FLOAT 6
#define UD_TK_IDENTIFIER 7
#define UD_TK_USERDEF 8

/// No place in the text (a #define's value, an #include's file).
#define UD_NOWHERE ((size_t)-1)

enum {
    DIR_INCLUDE = UD_TK_USERDEF,
    DIR_IFDEF,
    DIR_IFNDEF,
    DIR_ENDIF,
    DIR_ELSE,
    DIR_DEFINE,
    DIR_UNDEFINE,
};

static const UDIcarusKeyword directiveKeywords[] = {
    { "include", DIR_INCLUDE },
    { "ifdef", DIR_IFDEF },
    { "ifndef", DIR_IFNDEF },
    { "endif", DIR_ENDIF },
    { "else", DIR_ELSE },
    { "define", DIR_DEFINE },
    { "undefine", DIR_UNDEFINE },
    { "", UD_TK_EOF },
};

static const UDIcarusKeyword errorMessages[] = {
    { "No Error", UD_TKERR_NONE },
    { "Unknown Error", UD_TKERR_UNKNOWN },
    { "Buffer creation failed", UD_TKERR_BUFFERCREATE },
    { "Unrecognized symbol", UD_TKERR_UNRECOGNIZEDSYMBOL },
    { "Duplicate symbol", UD_TKERR_DUPLICATESYMBOL },
    { "String length exceeded", UD_TKERR_STRINGLENGTHEXCEEDED },
    { "Identifier length exceeded", UD_TKERR_IDENTIFIERLENGTHEXCEEDED },
    { "Expected integer", UD_TKERR_EXPECTED_INTEGER },
    { "Expected identifier", UD_TKERR_EXPECTED_IDENTIFIER },
    { "Expected string", UD_TKERR_EXPECTED_STRING },
    { "Expected char", UD_TKERR_EXPECTED_CHAR },
    { "Expected float", UD_TKERR_EXPECTED_FLOAT },
    { "Unexpected token", UD_TKERR_UNEXPECTED_TOKEN },
    { "Invalid directive", UD_TKERR_INVALID_DIRECTIVE },
    { "Include file not found", UD_TKERR_INCLUDE_FILE_NOTFOUND },
    { "Unmatched directive", UD_TKERR_UNMATCHED_DIRECTIVE },
    { "", UD_TKERR_USERERROR },
};

static char *UDStrdup(const char *string) {
    size_t length = strlen(string);
    char *copy = malloc(length + 1);
    memcpy(copy, string, length + 1);
    return copy;
}

#pragma mark - Symbols (CDirectiveSymbol, CSymbolTable)

typedef struct UDIcarusDefine_s {
    char *name;
    char *value;
    struct UDIcarusDefine_s *next;
} UDIcarusDefine;

#pragma mark - Parse streams

typedef enum {
    UDStreamMemory,     // CParseMemory: the text
    UDStreamFile,       // CParseFile: an #include's
    UDStreamPutBack,    // CParsePutBack
    UDStreamBlock,      // CParseBlock: a copy
    UDStreamToken,      // CParseToken: a token's text
    UDStreamDefine,     // CParseDefine: a #define's value
} UDStreamKind;

typedef struct UDIcarusStream_s {
    UDStreamKind kind;
    unsigned char *data;
    bool ownsData;
    long size, offset;
    int curLine;
    char *filename;
    /// Where its first byte is in the text (UD_NOWHERE for none).
    size_t base;
    /// How many of its first bytes are in no place of the text (base is its first that is).
    long lead;
    /// A put-back character's.
    unsigned char byte;
    bool consumed;
    size_t location;
    UDIcarusDefine *define;
    struct UDIcarusStream_s *next;
} UDIcarusStream;

static UDIcarusStream *UDStreamCreate(UDStreamKind kind) {
    UDIcarusStream *stream = calloc(1, sizeof *stream);
    stream->kind = kind;
    stream->curLine = 1;
    stream->base = UD_NOWHERE;
    stream->location = UD_NOWHERE;
    return stream;
}

static void UDStreamDelete(UDIcarusStream *stream) {
    if (stream->ownsData) free(stream->data);
    free(stream->filename);
    free(stream);
}

/// The stream's next byte, and where it is in the text.
static bool UDStreamNextChar(UDIcarusStream *stream, unsigned char *theByte, size_t *location) {
    if (stream->kind == UDStreamPutBack) {
        if (stream->consumed) return false;
        *theByte = stream->byte;
        *location = stream->location;
        stream->consumed = true;
        return true;
    }
    if (stream->offset < stream->size) {
        if (stream->data[stream->offset] == '\n') stream->curLine += 1;
        *location = stream->base == UD_NOWHERE || stream->offset < stream->lead
            ? UD_NOWHERE : stream->base + (size_t)(stream->offset - stream->lead);
        *theByte = stream->data[stream->offset++];
        return true;
    }
    return false;
}

static int UDStreamGetCurLine(UDIcarusStream *stream) {
    return stream->curLine;
}

static long UDStreamGetRemainingSize(UDIcarusStream *stream) {
    if (stream->kind == UDStreamPutBack) return stream->consumed ? 0 : 1;
    return stream->size - stream->offset;
}

/// CParseStream::GetCurFilename: the put-back character's and the
/// #include's know theirs.
static const char *UDStreamFilename(UDIcarusStream *stream) {
    return stream->kind == UDStreamPutBack || stream->kind == UDStreamFile ? stream->filename : NULL;
}

#pragma mark - Symbol lookup (CSymbolLookup)

typedef struct UDIcarusLookup_s {
    struct UDIcarusLookup_s *child, *sibling, *parent;
    int value;
    unsigned char byte;
} UDIcarusLookup;

static void UDLookupDelete(UDIcarusLookup *lookup) {
    if (lookup == NULL) return;
    UDLookupDelete(lookup->sibling);
    UDLookupDelete(lookup->child);
    free(lookup);
}

#pragma mark - States (CTokenizerState, CTokenizerHolderState)

typedef struct UDIcarusState_s {
    bool skip, elseHit, holder;
    struct UDIcarusState_s *next;
} UDIcarusState;

static bool UDStateProcessElse(UDIcarusState *state) {
    if (!state->elseHit) {
        state->elseHit = true;
        if (!state->holder) state->skip = !state->skip;
    }
    return state->elseHit;
}

#pragma mark - The tokenizer

struct UDIcarusTokenizer_s {
    UDIcarusStream *curParseStream;
    const UDIcarusKeyword *keywords;
    const UDIcarusKeyword *symbols;
    UDIcarusLookup *symbolLookup;
    UDIcarusTok *nextToken;
    UDIcarusDefine *defines;
    UDIcarusState *state;
    unsigned flags;
    UDIcarusTokenizerErrorProc errorProc;
    UDIcarusIncludeProc includeProc;
    void *context;
    /// Where the last character read from the text was, and where what
    /// was read of it (and not put back) ends.
    size_t charLocation, consumedEnd;
    /// The last token GetToken gave.
    size_t tokenLocation, tokenEnd;
};

static UDIcarusTok *FetchToken(UDIcarusTokenizer *t);
static UDIcarusTok *HandleSymbol(UDIcarusTokenizer *t, unsigned char theByte);

static UDIcarusTok *UDTokenCreate(UDIcarusTokenizer *t, UDIcarusTokenKind kind, const char *string) {
    UDIcarusTok *token = calloc(1, sizeof *token);
    token->kind = kind;
    token->string = string ? UDStrdup(string) : NULL;
    token->location = t ? t->consumedEnd : 0;
    token->end = token->location;
    return token;
}

void UDIcarusTokenDelete(UDIcarusTok *token) {
    if (token == NULL) return;
    free(token->string);
    free(token);
}

int UDIcarusTokenType(UDIcarusTok *token) {
    switch (token->kind) {
        case UDIcarusTokenBase: return UD_TK_EOF;
        case UDIcarusTokenChar: return UD_TK_CHAR;
        case UDIcarusTokenString: return UD_TK_STRING;
        case UDIcarusTokenInt: return UD_TK_INT;
        case UDIcarusTokenFloat: return UD_TK_FLOAT;
        case UDIcarusTokenIdentifier: return UD_TK_IDENTIFIER;
        case UDIcarusTokenComment: return UD_TK_COMMENT;
        case UDIcarusTokenUser: return token->userValue;
        case UDIcarusTokenUndefined: return UD_TK_UNDEFINED;
    }
    return UD_TK_EOF;
}

const char *UDIcarusTokenStringValue(UDIcarusTok *token) {
    char temp[128];
    if (token->kind == UDIcarusTokenInt) {
        snprintf(temp, sizeof temp, "%d", (int)token->intValue);
    } else if (token->kind == UDIcarusTokenFloat) {
        snprintf(temp, sizeof temp, "%g", token->floatValue);
    } else {
        return token->string ? token->string : "";
    }
    free(token->string);
    token->string = UDStrdup(temp);
    return token->string;
}

int UDIcarusTokenIntValue(UDIcarusTok *token) {
    return token->kind == UDIcarusTokenInt ? (int)token->intValue : 0;
}

float UDIcarusTokenFloatValue(UDIcarusTok *token) {
    if (token->kind == UDIcarusTokenInt) return (float)token->intValue;
    if (token->kind == UDIcarusTokenFloat) return token->floatValue;
    return 0.0f;
}

static UDIcarusTok *UDUserToken(UDIcarusTokenizer *t, int value, const char *string) {
    UDIcarusTok *token = UDTokenCreate(t, UDIcarusTokenUser, string);
    token->userValue = value;
    return token;
}

static UDIcarusTok *UDIntToken(UDIcarusTokenizer *t, int32_t value) {
    UDIcarusTok *token = UDTokenCreate(t, UDIcarusTokenInt, NULL);
    token->intValue = value;
    return token;
}

static UDIcarusTok *UDFloatToken(UDIcarusTokenizer *t, float value) {
    UDIcarusTok *token = UDTokenCreate(t, UDIcarusTokenFloat, NULL);
    token->floatValue = value;
    return token;
}

/// CCharToken::Init: the character as C writes it.
static UDIcarusTok *UDCharToken(UDIcarusTokenizer *t, unsigned char theByte) {
    char charString[10];
    switch (theByte) {
        case '\0': strcpy(charString, "\\0"); break;
        case '\n': strcpy(charString, "\\n"); break;
        case '\\': strcpy(charString, "\\\\"); break;
        case '\'': strcpy(charString, "\\'"); break;
        case '\?': strcpy(charString, "\\?"); break;
        case '\a': strcpy(charString, "\\a"); break;
        case '\b': strcpy(charString, "\\b"); break;
        case '\f': strcpy(charString, "\\f"); break;
        case '\r': strcpy(charString, "\\r"); break;
        case '\t': strcpy(charString, "\\t"); break;
        case '\v': strcpy(charString, "\\v"); break;
        default:
            charString[0] = (char)theByte;
            charString[1] = '\0';
            break;
    }
    return UDTokenCreate(t, UDIcarusTokenChar, charString);
}

UDIcarusTokenizer *UDIcarusTokenizerCreate(unsigned flags) {
    UDIcarusTokenizer *t = calloc(1, sizeof *t);
    t->flags = flags;
    return t;
}

static void Error(UDIcarusTokenizer *t, int theError);

void UDIcarusTokenizerDelete(UDIcarusTokenizer *t) {
    while (t->curParseStream != NULL) {
        UDIcarusStream *stream = t->curParseStream;
        t->curParseStream = stream->next;
        UDStreamDelete(stream);
    }
    UDLookupDelete(t->symbolLookup);
    while (t->nextToken != NULL) {
        UDIcarusTok *token = t->nextToken;
        t->nextToken = token->next;
        UDIcarusTokenDelete(token);
    }
    while (t->state != NULL) {
        Error(t, UD_TKERR_UNMATCHED_DIRECTIVE);
        UDIcarusState *state = t->state;
        t->state = state->next;
        free(state);
    }
    while (t->defines != NULL) {
        UDIcarusDefine *define = t->defines;
        t->defines = define->next;
        free(define->name);
        free(define->value);
        free(define);
    }
    free(t);
}

void UDIcarusTokenizerSetErrorProc(UDIcarusTokenizer *t, UDIcarusTokenizerErrorProc proc, UDIcarusIncludeProc include,
                                   void *context) {
    t->errorProc = proc;
    t->includeProc = include;
    t->context = context;
}

static void ErrorString(UDIcarusTokenizer *t, const char *errString) {
    if (t->errorProc) t->errorProc(t->context, errString, t->charLocation);
}

static void Error(UDIcarusTokenizer *t, int theError) {
    char errString[128];
    int i = 0;
    while (errorMessages[i].value != UD_TKERR_USERERROR && errorMessages[i].value != theError) i++;
    snprintf(errString, sizeof errString, "Error -- %d, %s", theError, errorMessages[i].keyword);
    ErrorString(t, errString);
}

static void AddStream(UDIcarusTokenizer *t, UDIcarusStream *stream) {
    stream->next = t->curParseStream;
    t->curParseStream = stream;
}

/// AddParseFile: an #include's file, read through the callback.
static bool AddParseFile(UDIcarusTokenizer *t, const char *filename) {
    long size = 0;
    unsigned char *data = t->includeProc ? t->includeProc(t->context, filename, &size) : NULL;
    if (data == NULL) {
        Error(t, UD_TKERR_INCLUDE_FILE_NOTFOUND);
        return false;
    }
    UDIcarusStream *stream = UDStreamCreate(UDStreamFile);
    stream->data = data;
    stream->ownsData = true;
    stream->size = size;
    stream->filename = UDStrdup(filename);
    AddStream(t, stream);
    return true;
}

void UDIcarusTokenizerAddParseStream(UDIcarusTokenizer *t, const unsigned char *data, long size) {
    UDIcarusStream *stream = UDStreamCreate(UDStreamMemory);
    stream->data = (unsigned char *)data;
    stream->size = size;
    stream->base = 0;
    AddStream(t, stream);
}

long UDIcarusTokenizerGetRemainingSize(UDIcarusTokenizer *t) {
    long retval = 0;
    for (UDIcarusStream *stream = t->curParseStream; stream != NULL; stream = stream->next) {
        retval += UDStreamGetRemainingSize(stream);
    }
    return retval;
}

int UDIcarusTokenizerGetCurLine(UDIcarusTokenizer *t) {
    return t->curParseStream ? UDStreamGetCurLine(t->curParseStream) : 0;
}

void UDIcarusTokenizerLastToken(UDIcarusTokenizer *t, size_t *location, size_t *end) {
    *location = t->tokenLocation;
    *end = t->tokenEnd;
}

static bool NextChar(UDIcarusTokenizer *t, unsigned char *theByte) {
    while (t->curParseStream != NULL) {
        size_t location = UD_NOWHERE;
        if (UDStreamNextChar(t->curParseStream, theByte, &location)) {
            if (location != UD_NOWHERE) {
                t->charLocation = location;
                t->consumedEnd = location + 1;
            }
            return true;
        }
        UDIcarusStream *stream = t->curParseStream;
        t->curParseStream = stream->next;
        UDStreamDelete(stream);
    }
    return false;
}

/// PutBackChar: @a location is where the character was in the text.
static void PutBackCharAt(UDIcarusTokenizer *t, unsigned char theByte, size_t location) {
    UDIcarusStream *stream = UDStreamCreate(UDStreamPutBack);
    stream->byte = theByte;
    stream->location = location;
    if (t->curParseStream != NULL) {
        stream->curLine = UDStreamGetCurLine(t->curParseStream);
        const char *filename = UDStreamFilename(t->curParseStream);
        stream->filename = filename ? UDStrdup(filename) : NULL;
    } else {
        stream->curLine = 0;
    }
    AddStream(t, stream);
    if (location != UD_NOWHERE) t->consumedEnd = location;
}

/// The character just read put back.
static void PutBackChar(UDIcarusTokenizer *t, unsigned char theByte) {
    PutBackCharAt(t, theByte, t->charLocation);
}

void UDIcarusPutBackToken(UDIcarusTokenizer *t, UDIcarusTok *theToken, bool commented, const char *addedChars,
                          bool ignoreThisTokenType) {
    if (commented) {
        UDIcarusStream *stream = UDStreamCreate(UDStreamToken);
        const char *string = UDIcarusTokenStringValue(theToken);
        stream->size = (long)strlen(string);
        stream->data = stream->size > 0 ? (unsigned char *)UDStrdup(string) : NULL;
        stream->ownsData = true;
        stream->base = theToken->location;
        stream->lead = (long)theToken->lead;
        UDIcarusTokenDelete(theToken);
        AddStream(t, stream);
        if (addedChars != NULL) {
            PutBackCharAt(t, ' ', UD_NOWHERE);
            UDIcarusStream *block = UDStreamCreate(UDStreamBlock);
            block->data = (unsigned char *)UDStrdup(addedChars);
            block->ownsData = true;
            block->size = (long)strlen(addedChars);
            AddStream(t, block);
        }
        UDIcarusStream *comment = UDStreamCreate(UDStreamBlock);
        comment->data = (unsigned char *)UDStrdup("// * ");
        comment->ownsData = true;
        comment->size = 5;
        AddStream(t, comment);
        return;
    }
    int type = UDIcarusTokenType(theToken);
    bool queued = false;
    switch (type) {
        case UD_TK_INT:
        case UD_TK_EOF:
        case UD_TK_UNDEFINED:
        case UD_TK_FLOAT:
        case UD_TK_CHAR:
        case UD_TK_STRING:
        case UD_TK_EOL:
        case UD_TK_COMMENT:
            if (!ignoreThisTokenType) {
                theToken->next = t->nextToken;
                t->nextToken = theToken;
                queued = true;
            }
            break;
        default:
            break;
    }
    if (!queued) {
        // CParseToken: the token's text read again, at its place
        UDIcarusStream *stream = UDStreamCreate(UDStreamToken);
        const char *string = UDIcarusTokenStringValue(theToken);
        stream->size = (long)strlen(string);
        stream->data = stream->size > 0 ? (unsigned char *)UDStrdup(string) : NULL;
        stream->ownsData = true;
        stream->base = theToken->location;
        stream->lead = (long)theToken->lead;
        UDIcarusTokenDelete(theToken);
        AddStream(t, stream);
    }
    if (addedChars != NULL) {
        UDIcarusStream *block = UDStreamCreate(UDStreamBlock);
        block->data = (unsigned char *)UDStrdup(addedChars);
        block->ownsData = true;
        block->size = (long)strlen(addedChars);
        AddStream(t, block);
    }
}

UDIcarusTok *UDIcarusGetToken(UDIcarusTokenizer *t, unsigned onFlags, unsigned offFlags) {
    unsigned holdFlags = t->flags;
    t->flags |= onFlags;
    t->flags &= ~offFlags;
    UDIcarusTok *theToken = NULL;
    while (theToken == NULL) {
        theToken = FetchToken(t);
        if (theToken == NULL) continue;
        if (UDIcarusTokenType(theToken) == UD_TK_EOF) break;
        if (t->state != NULL && t->state->skip) {
            UDIcarusTokenDelete(theToken);
            theToken = NULL;
        }
    }
    t->flags = holdFlags;
    t->tokenLocation = theToken->location;
    t->tokenEnd = theToken->end;
    return theToken;
}

UDIcarusTok *UDIcarusGetToEndOfLine(UDIcarusTokenizer *t, int tokenType) {
    if (tokenType == UD_TK_STRING) {
        enum { iRETURN_STRING_SIZE = 2048 };
        char theString[iRETURN_STRING_SIZE];
        theString[0] = ' ';
        size_t start = UD_NOWHERE;
        for (int i = 1; i < iRETURN_STRING_SIZE; i++) {
            if (NextChar(t, (unsigned char *)&theString[i])) {
                if (start == UD_NOWHERE) start = t->charLocation;
                if (theString[i] != '\n') continue;
                PutBackChar(t, (unsigned char)theString[i]);
            }
            theString[i] = '\0';
            UDIcarusTok *token = UDTokenCreate(t, UDIcarusTokenString, theString);
            // its leading space in no place of the text: the line starts at its first character
            token->location = start != UD_NOWHERE ? start : t->consumedEnd;
            token->lead = 1;
            token->end = t->consumedEnd;
            return token;
        }
        Error(t, UD_TKERR_STRINGLENGTHEXCEEDED);
    } else {
        char theString[UD_ICARUS_MAX_IDENTIFIER_LENGTH];
        theString[0] = ' ';
        while (theString[0] == ' ') {
            if (!NextChar(t, (unsigned char *)&theString[0])) return NULL;
        }
        size_t start = t->charLocation;
        for (int i = 1; i < UD_ICARUS_MAX_IDENTIFIER_LENGTH; i++) {
            if (NextChar(t, (unsigned char *)&theString[i])) {
                if (theString[i] != '\n') continue;
                PutBackChar(t, (unsigned char)theString[i]);
            }
            theString[i] = '\0';
            UDIcarusTok *token = UDTokenCreate(t, tokenType == UD_TK_COMMENT ? UDIcarusTokenComment : UDIcarusTokenIdentifier,
                                               theString);
            token->location = start;
            token->end = t->consumedEnd;
            return token;
        }
        Error(t, UD_TKERR_IDENTIFIERLENGTHEXCEEDED);
    }
    return NULL;
}

static void SkipToLineEnd(UDIcarusTokenizer *t) {
    unsigned char theByte;
    while (NextChar(t, &theByte)) {
        if (theByte == '\n') break;
    }
}

const UDIcarusKeyword *UDIcarusTokenizerSetKeywords(UDIcarusTokenizer *t, const UDIcarusKeyword *keywords) {
    const UDIcarusKeyword *retval = t->keywords;
    t->keywords = keywords;
    return retval;
}

static void InsertSymbol(UDIcarusTokenizer *t, const char *theSymbol, int theValue) {
    UDIcarusLookup **curHead = &t->symbolLookup;
    UDIcarusLookup *curParent = NULL;
    UDIcarusLookup *curLookup = NULL;
    for (size_t i = 0; i < strlen(theSymbol); i++) {
        bool found = false;
        curLookup = *curHead;
        while (curLookup != NULL) {
            if (curLookup->byte == (unsigned char)theSymbol[i]) {
                found = true;
                break;
            }
            curLookup = curLookup->sibling;
        }
        if (!found) {
            curLookup = calloc(1, sizeof *curLookup);
            curLookup->byte = (unsigned char)theSymbol[i];
            curLookup->value = -1;
            curLookup->parent = curParent;
            curLookup->sibling = *curHead;
            *curHead = curLookup;
        }
        curHead = &curLookup->child;
        curParent = curLookup;
    }
    if (curLookup->value != -1) Error(t, UD_TKERR_DUPLICATESYMBOL);
    curLookup->value = theValue;
}

void UDIcarusTokenizerSetSymbols(UDIcarusTokenizer *t, const UDIcarusKeyword *theSymbols) {
    t->symbols = theSymbols;
    UDLookupDelete(t->symbolLookup);
    t->symbolLookup = NULL;
    if (theSymbols == NULL) return;
    for (int i = 0; theSymbols[i].value != UD_TK_EOF; i++) {
        InsertSymbol(t, theSymbols[i].keyword, theSymbols[i].value);
    }
}

static unsigned char Escapement(UDIcarusTokenizer *t) {
    unsigned char theByte;
    if (NextChar(t, &theByte)) {
        switch (theByte) {
            case 'n': return '\n';
            case '\\': return '\\';
            case '\'': return '\'';
            case '?': return '\?';
            case 'a': return '\a';
            case 'b': return '\b';
            case 'f': return '\f';
            case 'r': return '\r';
            case 't': return '\t';
            case 'v': return '\v';
            case '0': return '\0';
            default: PutBackChar(t, theByte);
        }
    }
    return '\\';
}

static UDIcarusTok *HandleString(UDIcarusTokenizer *t) {
    char theString[UD_ICARUS_MAX_STRING_LENGTH];
    for (int i = 0; i < UD_ICARUS_MAX_STRING_LENGTH; i++) {
        if (!NextChar(t, (unsigned char *)&theString[i])) return NULL;
        if (theString[i] == '"') {
            theString[i] = '\0';
            return UDTokenCreate(t, UDIcarusTokenString, theString);
        }
        if (theString[i] == '\\') theString[i] = (char)Escapement(t);
    }
    Error(t, UD_TKERR_STRINGLENGTHEXCEEDED);
    return NULL;
}

static UDIcarusDefine *FindDefine(UDIcarusTokenizer *t, const char *name) {
    for (UDIcarusDefine *define = t->defines; define != NULL; define = define->next) {
        if (strcmp(define->name, name) == 0) return define;
    }
    return NULL;
}

static bool AddDefineSymbol(UDIcarusTokenizer *t, UDIcarusDefine *define) {
    for (UDIcarusStream *stream = t->curParseStream; stream != NULL; stream = stream->next) {
        if (stream->kind == UDStreamDefine && stream->define == define) return false;
    }
    UDIcarusStream *stream = UDStreamCreate(UDStreamDefine);
    stream->data = (unsigned char *)define->value;
    stream->size = (long)strlen(define->value);
    stream->define = define;
    AddStream(t, stream);
    return true;
}

static UDIcarusTok *TokenFromName(UDIcarusTokenizer *t, const char *name) {
    UDIcarusDefine *define = FindDefine(t, name);
    if (define != NULL && AddDefineSymbol(t, define)) return FetchToken(t);
    if (t->keywords != NULL && (t->flags & UD_TKF_IGNOREKEYWORDS) == 0) {
        for (int i = 0; t->keywords[i].value != UD_TK_EOF; i++) {
            bool same = (t->flags & UD_TKF_NOCASEKEYWORDS) == 0 ? strcmp(t->keywords[i].keyword, name) == 0
                                                                 : strcasecmp(t->keywords[i].keyword, name) == 0;
            if (same) return UDUserToken(t, t->keywords[i].value, name);
        }
    }
    return UDTokenCreate(t, UDIcarusTokenIdentifier, name);
}

static int DirectiveFromName(const char *name) {
    for (int i = 0; directiveKeywords[i].value != UD_TK_EOF; i++) {
        if (strcmp(directiveKeywords[i].keyword, name) == 0) return directiveKeywords[i].value;
    }
    return -1;
}

static UDIcarusTok *HandleIdentifier(UDIcarusTokenizer *t, unsigned char theByte) {
    char theString[UD_ICARUS_MAX_IDENTIFIER_LENGTH];
    theString[0] = (char)theByte;
    for (int i = 1; i < UD_ICARUS_MAX_IDENTIFIER_LENGTH; i++) {
        if (NextChar(t, (unsigned char *)&theString[i])) {
            char c = theString[i];
            if ((c != '_' || (t->flags & UD_TKF_NOUNDERSCOREINIDENTIFIER) == 0)
                && (c != '-' || (t->flags & UD_TKF_NODASHINIDENTIFIER) == 0)) {
                if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_' || c == '-') continue;
            }
            PutBackChar(t, (unsigned char)c);
        }
        theString[i] = '\0';
        return TokenFromName(t, theString);
    }
    Error(t, UD_TKERR_IDENTIFIERLENGTHEXCEEDED);
    return NULL;
}

static UDIcarusTok *HandleSlash(UDIcarusTokenizer *t) {
    unsigned char theByte;
    if (!NextChar(t, &theByte)) return NULL;
    if (theByte == '/') {
        if (t->flags & UD_TKF_COMMENTTOKENS) return UDIcarusGetToEndOfLine(t, UD_TK_COMMENT);
        SkipToLineEnd(t);
        return NULL;
    }
    if (theByte == '*') {
        if (t->flags & UD_TKF_COMMENTTOKENS) {
            char theString[UD_ICARUS_MAX_IDENTIFIER_LENGTH + 1];
            theString[0] = ' ';
            while (theString[0] == ' ') {
                if (!NextChar(t, (unsigned char *)&theString[0])) return NULL;
            }
            for (int i = 1; i < UD_ICARUS_MAX_IDENTIFIER_LENGTH; i++) {
                if (NextChar(t, (unsigned char *)&theString[i])) {
                    if (theString[i] != '*') continue;
                    i++;
                    if (NextChar(t, (unsigned char *)&theString[i])) {
                        if (theString[i] == '/') {
                            i--;
                            theString[i] = '\0';
                            return UDTokenCreate(t, UDIcarusTokenComment, theString);
                        }
                    }
                }
            }
            Error(t, UD_TKERR_IDENTIFIERLENGTHEXCEEDED);
            return NULL;
        }
        while (NextChar(t, &theByte)) {
            while (theByte == '*') {
                if (!NextChar(t, &theByte)) break;
                if (theByte == '/') return NULL;
            }
        }
        return NULL;
    }
    PutBackChar(t, theByte);
    return HandleSymbol(t, '/');
}

float UDIcarusFloatOfDigits(const char *text) {
    // HandleNumeric's whole part (a 32-bit long), HandleFloat's sum
    int32_t value = 0;
    const char *c = text;
    while (*c >= '0' && *c <= '9') value = (int32_t)((uint32_t)value * 10u + (uint32_t)(*c++ - '0'));
    float lower = 1.0f;
    float newValue = (float)value;
    if (*c == '.') c++;
    while (*c >= '0' && *c <= '9') {
        lower = (float)((double)lower / 10.0);
        newValue = (float)((double)newValue + (double)(*c++ - '0') * (double)lower);
    }
    return newValue;
}

static UDIcarusTok *HandleFloat(UDIcarusTokenizer *t, bool thesign, int32_t value) {
    float lower = 1.0f;
    float newValue = (float)value;
    unsigned char theByte;
    while (NextChar(t, &theByte)) {
        if (theByte >= '0' && theByte <= '9') {
            lower = (float)((double)lower / 10.0);
            newValue = (float)((double)newValue + (double)(theByte - '0') * (double)lower);
            continue;
        }
        PutBackChar(t, theByte);
        break;
    }
    if (thesign) newValue = -newValue;
    return UDFloatToken(t, newValue);
}

static UDIcarusTok *HandleDecimal(UDIcarusTokenizer *t, bool thesign) {
    unsigned char theByte;
    size_t dot = t->charLocation;
    if (!NextChar(t, &theByte)) {
        if (thesign) {
            PutBackCharAt(t, '.', dot);
            return HandleSymbol(t, '-');
        }
        // IBIze goes on to put back a byte it never read; the symbol is
        // what it would give
        return HandleSymbol(t, '.');
    }
    PutBackChar(t, theByte);
    if (theByte <= '9' && theByte >= '0') return HandleFloat(t, thesign, 0);
    if (thesign) {
        PutBackCharAt(t, '.', dot);
        theByte = '-';
    } else {
        theByte = '.';
    }
    return HandleSymbol(t, theByte);
}

static UDIcarusTok *HandleHex(UDIcarusTokenizer *t, bool thesign) {
    int value = 0;
    while (true) {
        unsigned char theByte;
        if (!NextChar(t, &theByte)) return UDIntToken(t, thesign ? -value : value);
        if (theByte >= '0' && theByte <= '9') theByte = theByte - '0';
        else if (theByte >= 'A' && theByte <= 'F') theByte = theByte - 'A' + 10;
        else if (theByte >= 'a' && theByte <= 'f') theByte = theByte - 'a' + 10;
        else {
            PutBackChar(t, theByte);
            return UDIntToken(t, thesign ? -value : value);
        }
        value = (int)((unsigned)value * 16u + theByte);
    }
}

static UDIcarusTok *HandleOctal(UDIcarusTokenizer *t, bool thesign) {
    unsigned char theByte;
    int value = 0;
    if (!NextChar(t, &theByte)) return UDIntToken(t, value);
    if (theByte == '.') return HandleDecimal(t, thesign);
    if (theByte == 'x' || theByte == 'X') return HandleHex(t, thesign);
    while (true) {
        if (theByte >= '0' && theByte <= '7') {
            value = (int)((unsigned)value * 8u + (unsigned)(theByte - '0'));
        } else {
            PutBackChar(t, theByte);
            return UDIntToken(t, thesign ? -value : value);
        }
        if (!NextChar(t, &theByte)) return UDIntToken(t, thesign ? -value : value);
    }
}

static UDIcarusTok *HandleNumeric(UDIcarusTokenizer *t, unsigned char theByte) {
    bool thesign = theByte == '-';
    if (thesign) {
        if (!NextChar(t, &theByte)) return HandleSymbol(t, '-');
        if (theByte == '.') return HandleDecimal(t, thesign);
        if (theByte < '0' || theByte > '9') {
            PutBackChar(t, theByte);
            return HandleSymbol(t, '-');
        }
    }
    if (theByte == '0') return HandleOctal(t, thesign);
    int32_t value = 0;
    bool digithit = false;
    while (theByte >= '0' && theByte <= '9') {
        value = (int32_t)((uint32_t)value * 10u + (uint32_t)(theByte - '0'));
        if (!NextChar(t, &theByte)) return UDIntToken(t, thesign ? -value : value);
        digithit = true;
    }
    if (theByte == '.') {
        if (digithit) return HandleFloat(t, thesign, value);
        if (thesign) {
            PutBackChar(t, theByte);
            theByte = '-';
        }
        return HandleSymbol(t, theByte);
    }
    PutBackChar(t, theByte);
    return UDIntToken(t, thesign ? -value : value);
}

static UDIcarusTok *HandleQuote(UDIcarusTokenizer *t) {
    unsigned char theByte;
    if (!NextChar(t, &theByte)) {
        Error(t, UD_TKERR_EXPECTED_CHAR);
        return NULL;
    }
    size_t byteLocation = t->charLocation;
    if (theByte == '\\') theByte = Escapement(t);
    unsigned char dummy;
    if (!NextChar(t, &dummy)) {
        Error(t, UD_TKERR_EXPECTED_CHAR);
        return NULL;
    }
    if (dummy != '\'') {
        PutBackChar(t, dummy);
        PutBackCharAt(t, theByte, byteLocation);
        Error(t, UD_TKERR_EXPECTED_CHAR);
        return NULL;
    }
    return UDCharToken(t, theByte);
}

static UDIcarusTok *HandleSymbol(UDIcarusTokenizer *t, unsigned char theByte) {
    char symbolString[128];
    int curStrLen = 0;
    symbolString[0] = '\0';
    bool consumed = false;
    UDIcarusLookup *curLookup = (t->flags & UD_TKF_RAWSYMBOLSONLY) == 0 ? t->symbolLookup : NULL;
    UDIcarusLookup *lastLookup = NULL;
    while (curLookup != NULL) {
        if (curLookup->byte == theByte) {
            symbolString[curStrLen++] = (char)theByte;
            symbolString[curStrLen] = '\0';
            lastLookup = curLookup;
            consumed = true;
            if (curLookup->child == NULL) break;
            if (!NextChar(t, &theByte)) {
                UDIcarusPutBackToken(t, UDTokenCreate(t, UDIcarusTokenBase, NULL), false, NULL, false);
                break;
            }
            consumed = false;
            curLookup = curLookup->child;
            continue;
        }
        curLookup = curLookup->sibling;
    }
    if (!consumed && lastLookup != NULL) PutBackChar(t, theByte);
    while (lastLookup != NULL && lastLookup->value == -1) {
        curStrLen--;
        symbolString[curStrLen] = '\0';
        if (lastLookup->parent == NULL) {
            if ((t->flags & UD_TKF_WANTUNDEFINED) == 0) Error(t, UD_TKERR_UNRECOGNIZEDSYMBOL);
        } else {
            PutBackCharAt(t, lastLookup->byte, UD_NOWHERE);
        }
        lastLookup = lastLookup->parent;
    }
    if (lastLookup == NULL) {
        if ((t->flags & UD_TKF_WANTUNDEFINED) == 0) return NULL;
        curStrLen = 0;
        symbolString[curStrLen++] = (char)theByte;
        symbolString[curStrLen] = '\0';
        if ((t->flags & UD_TKF_WIDEUNDEFINEDSYMBOLS) != 0) {
            while (true) {
                if (!NextChar(t, &theByte)) {
                    UDIcarusPutBackToken(t, UDTokenCreate(t, UDIcarusTokenBase, NULL), false, NULL, false);
                    break;
                }
                if (theByte == ' ') break;
                if ((theByte >= 'a' && theByte <= 'z') || (theByte >= 'A' && theByte <= 'Z') || (theByte >= '0' && theByte <= '9')) {
                    PutBackChar(t, theByte);
                    break;
                }
                if (theByte < ' ') {
                    if (theByte == '\n' && (UD_TKF_USES_EOL & t->flags) != 0) {
                        UDIcarusPutBackToken(t, UDUserToken(t, UD_TK_EOL, "-EOLN-"), false, NULL, false);
                        break;
                    }
                    continue;
                }
                if (curStrLen < (int)sizeof symbolString - 1) {
                    symbolString[curStrLen++] = (char)theByte;
                    symbolString[curStrLen] = '\0';
                }
            }
        }
        return UDTokenCreate(t, UDIcarusTokenUndefined, symbolString);
    }
    return UDUserToken(t, lastLookup->value, symbolString);
}

static UDIcarusTok *HandleDirective(UDIcarusTokenizer *t) {
    UDIcarusTok *theToken = FetchToken(t);
    if (theToken == NULL) {
        SkipToLineEnd(t);
        return NULL;
    }
    if (UDIcarusTokenType(theToken) == UD_TK_EOF) return theToken;
    if (UDIcarusTokenType(theToken) != UD_TK_IDENTIFIER) {
        Error(t, UD_TKERR_INVALID_DIRECTIVE);
        UDIcarusTokenDelete(theToken);
        SkipToLineEnd(t);
        return NULL;
    }
    int theDirective = DirectiveFromName(UDIcarusTokenStringValue(theToken));
    UDIcarusTokenDelete(theToken);
    UDIcarusState *state;
    bool skipping = t->state != NULL && t->state->skip;
    switch (theDirective) {
        case DIR_INCLUDE:
            if (skipping) break;
            theToken = UDIcarusGetToken(t, 0, 0);
            if (UDIcarusTokenType(theToken) != UD_TK_STRING) {
                Error(t, UD_TKERR_INCLUDE_FILE_NOTFOUND);
                UDIcarusTokenDelete(theToken);
                SkipToLineEnd(t);
                break;
            }
            AddParseFile(t, UDIcarusTokenStringValue(theToken));
            UDIcarusTokenDelete(theToken);
            break;
        case DIR_IFDEF:
        case DIR_IFNDEF:
            if (skipping) {
                state = calloc(1, sizeof *state);
                state->skip = true;
                state->holder = true;
                state->next = t->state;
                t->state = state;
                break;
            }
            theToken = UDIcarusGetToken(t, 0, 0);
            if (UDIcarusTokenType(theToken) != UD_TK_IDENTIFIER) {
                Error(t, UD_TKERR_EXPECTED_IDENTIFIER);
                UDIcarusTokenDelete(theToken);
                SkipToLineEnd(t);
                break;
            }
            state = calloc(1, sizeof *state);
            bool defined = FindDefine(t, UDIcarusTokenStringValue(theToken)) != NULL;
            state->skip = theDirective == DIR_IFDEF ? !defined : defined;
            UDIcarusTokenDelete(theToken);
            state->next = t->state;
            t->state = state;
            break;
        case DIR_ENDIF:
            if (t->state == NULL) {
                Error(t, UD_TKERR_UNMATCHED_DIRECTIVE);
                break;
            }
            state = t->state;
            t->state = state->next;
            free(state);
            break;
        case DIR_ELSE:
            if (t->state == NULL) {
                Error(t, UD_TKERR_UNMATCHED_DIRECTIVE);
                break;
            }
            if (!UDStateProcessElse(t->state)) Error(t, UD_TKERR_UNMATCHED_DIRECTIVE);
            break;
        case DIR_DEFINE: {
            if (skipping) break;
            theToken = UDIcarusGetToken(t, 0, 0);
            if (UDIcarusTokenType(theToken) != UD_TK_IDENTIFIER) {
                Error(t, UD_TKERR_EXPECTED_IDENTIFIER);
                UDIcarusTokenDelete(theToken);
                SkipToLineEnd(t);
                break;
            }
            // blind add - should check first for value changes
            char temp[128];
            int tempsize = 0;
            unsigned char theByte;
            while (NextChar(t, &theByte)) {
                if (theByte == '\n') break;
                if (tempsize < (int)sizeof temp - 1) temp[tempsize++] = (char)theByte;
            }
            temp[tempsize] = '\0';
            const char *name = UDIcarusTokenStringValue(theToken);
            if (FindDefine(t, name) == NULL) {
                UDIcarusDefine *define = calloc(1, sizeof *define);
                define->name = UDStrdup(name);
                define->value = UDStrdup(temp);
                define->next = t->defines;
                t->defines = define;
            }
            UDIcarusTokenDelete(theToken);
            break;
        }
        case DIR_UNDEFINE:
            if (skipping) break;
            theToken = UDIcarusGetToken(t, 0, 0);
            if (UDIcarusTokenType(theToken) != UD_TK_IDENTIFIER) {
                Error(t, UD_TKERR_EXPECTED_IDENTIFIER);
                UDIcarusTokenDelete(theToken);
                SkipToLineEnd(t);
                break;
            }
            for (UDIcarusDefine **define = &t->defines; *define != NULL; define = &(*define)->next) {
                if (strcmp((*define)->name, UDIcarusTokenStringValue(theToken)) == 0) {
                    UDIcarusDefine *gone = *define;
                    *define = gone->next;
                    free(gone->name);
                    free(gone->value);
                    free(gone);
                    break;
                }
            }
            UDIcarusTokenDelete(theToken);
            break;
        default:
            Error(t, UD_TKERR_INVALID_DIRECTIVE);
            SkipToLineEnd(t);
            break;
    }
    return NULL;
}

static UDIcarusTok *FetchToken(UDIcarusTokenizer *t) {
    if (t->nextToken != NULL) {
        UDIcarusTok *curToken = t->nextToken;
        t->nextToken = curToken->next;
        curToken->next = NULL;
        return curToken;
    }
    unsigned char theByte;
    UDIcarusTok *theToken = NULL;
    while (true) {
        if (!NextChar(t, &theByte)) return UDTokenCreate(t, UDIcarusTokenBase, NULL);
        size_t start = t->charLocation;
        if (theByte <= ' ') {
            if (theByte == '\n' && (UD_TKF_USES_EOL & t->flags) != 0) {
                UDIcarusTok *eol = UDUserToken(t, UD_TK_EOL, "-EOLN-");
                eol->location = start;
                eol->end = start + 1;
                return eol;
            }
            continue;
        }
        switch (theByte) {
            case '#':
                if ((t->flags & UD_TKF_IGNOREDIRECTIVES) == 0) {
                    theToken = HandleDirective(t);
                } else {
                    if ((t->flags & UD_TKF_NODIRECTIVES) != 0) return HandleSymbol(t, '#');
                    SkipToLineEnd(t);
                }
                break;
            case '/':
                theToken = HandleSlash(t);
                break;
            case '"':
                theToken = HandleString(t);
                break;
            case '\'':
                theToken = HandleQuote(t);
                break;
            default:
                if ((theByte >= 'a' && theByte <= 'z') || (theByte >= 'A' && theByte <= 'Z')
                    || (theByte == '_' && (t->flags & UD_TKF_NOUNDERSCOREINIDENTIFIER) == 0)) {
                    theToken = HandleIdentifier(t, theByte);
                } else if ((t->flags & UD_TKF_NUMERICIDENTIFIERSTART) != 0 && theByte >= '0' && theByte <= '9') {
                    theToken = HandleIdentifier(t, theByte);
                } else if ((theByte >= '0' && theByte <= '9') || theByte == '-') {
                    theToken = HandleNumeric(t, theByte);
                } else if (theByte == '.') {
                    theToken = HandleDecimal(t, false);
                } else {
                    theToken = HandleSymbol(t, theByte);
                }
        }
        if (theToken != NULL) {
            // where it was read (a #define's tokens: where its name was)
            if (theToken->kind != UDIcarusTokenBase || theToken->location == theToken->end) {
                theToken->location = start;
                theToken->end = t->consumedEnd > start ? t->consumedEnd : start + 1;
            }
            return theToken;
        }
    }
}
