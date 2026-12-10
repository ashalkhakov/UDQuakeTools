/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDStringEdPackage.m — CStringEdPackage's parse (OpenJK's
 * qcommon/stringed_ingame.cpp): ReadLine, REMKill, InsideQuotes,
 * ConvertCRLiterals_Read, CopeWithDumbStringData, ParseLine, AddEntry,
 * SetString; SE_Load and SE_LoadLanguage. The flags are read past (no menu
 * asks for them); sp_leet's leetifying and the debug strings are left out.
 */

#import "UDStringEdPackage.h"
#import "idFileSystem.h"

#define iSE_VERSION                 1
#define sSE_KEYWORD_VERSION         "VERSION"
#define sSE_KEYWORD_CONFIG          "CONFIG"
#define sSE_KEYWORD_FILENOTES       "FILENOTES"
#define sSE_KEYWORD_REFERENCE       "REFERENCE"
#define sSE_KEYWORD_FLAGS           "FLAGS"
#define sSE_KEYWORD_NOTES           "NOTES"
#define sSE_KEYWORD_LANG            "LANG_"
#define sSE_KEYWORD_ENDMARKER       "ENDMARKER"
#define sSE_EXPORT_FILE_EXTENSION   ".ste"
#define sSE_INGAME_FILE_EXTENSION   ".str"
#define sSE_EXPORT_SAME             "#same"
#define sSE_STRINGS_DIR             "strings"

@implementation UDStringEdPackage {
    NSMutableDictionary<NSString *, NSString *> *_strings;     // by "FILE_REFERENCE", upper-cased
    NSMutableArray<NSString *> *_problems;
    // the parse's state
    NSString *_currentFileRef;          // m_strCurrentFileRef_ParseOnly, eg "OBJECTIVES"
    NSString *_loadingLanguage;         // m_strLoadingLanguage_ParseOnly
    BOOL _loadingEnglish;               // m_bLoadingEnglish_ParseOnly
    NSString *_currentEntryRef;         // m_strCurrentEntryRef_ParseOnly
    NSString *_currentEntryEnglish;     // m_strCurrentEntryEnglish_ParseOnly
    BOOL _endMarkerFound;               // m_bEndMarkerFound_ParseOnly
}

- (instancetype)initWithFileSystem:(id<idFileSystemReading>)fileSystem language:(NSString *)language {
    self = [super init];
    if (self) {
        _strings = [NSMutableDictionary dictionary];
        _problems = [NSMutableArray array];
        [self loadLanguage:language fileSystem:fileSystem];
    }
    return self;
}

- (NSArray<NSString *> *)problems {
    return [_problems copy];
}

- (NSUInteger)count {
    return _strings.count;
}

#pragma mark - Loading

/// Filename_WithoutPath( Filename_PathOnly( psFileName ) ): the folder a
/// file is in ("english" of "strings/english/obj.str").
static NSString *UDLanguageOfPath(NSString *path) {
    return path.stringByDeletingLastPathComponent.lastPathComponent;
}

/*
SE_LoadLanguage: SE_BuildFileList( "strings" ) (SE_R_ListFiles: every .str
under it), each of the language's loaded (SE_Load)
*/
- (void)loadLanguage:(NSString *)language fileSystem:(id<idFileSystemReading>)fileSystem {
    if (![(NSObject *)fileSystem isKindOfClass:[idFileSystem class]]) return;
    idFileList *list = [(idFileSystem *)fileSystem listFilesTree:@sSE_STRINGS_DIR extension:@sSE_INGAME_FILE_EXTENSION
                                                         sorted:YES inGameDir:nil error:NULL];
    for (int i = 0; i < list.numFiles; i++) {
        NSString *path = [list fileByIndex:i];
        if ([language caseInsensitiveCompare:UDLanguageOfPath(path)] == NSOrderedSame) {
            [self load:path fileSystem:fileSystem];
        }
    }
}

/*
SE_Load: the file, then its .ste (speculatively)
*/
- (void)load:(NSString *)fileName fileSystem:(id<idFileSystemReading>)fileSystem {
    NSString *message = [self loadActual:fileName fileSystem:fileSystem speculative:NO];
    if (message == nil) {
        NSString *ste = [fileName.stringByDeletingPathExtension stringByAppendingString:@sSE_EXPORT_FILE_EXTENSION];
        message = [self loadActual:ste fileSystem:fileSystem speculative:YES];
    }
    if (message) {
        // Com_Error( ERR_DROP, "SE_Load(): Couldn't load \"%s\"!\n\nError: \"%s\"\n", psFileName, psErrorMessage )
        [_problems addObject:[NSString stringWithFormat:@"SE_Load(): Couldn't load \"%@\"! Error: \"%@\"", fileName, message]];
    }
}

/*
SE_Load_Actual
*/
- (nullable NSString *)loadActual:(NSString *)fileName fileSystem:(id<idFileSystemReading>)fileSystem speculative:(BOOL)speculative {
    void *buffer = NULL;
    int len = [fileSystem readFile:fileName buffer:&buffer timestamp:NULL error:NULL];
    if (len < 0 || buffer == NULL) {
        return speculative ? nil : [NSString stringWithFormat:@"Unable to load \"%@\"!", fileName];
    }
    NSData *data = [NSData dataWithBytes:buffer length:(NSUInteger)len];
    [fileSystem freeFile:buffer error:NULL];
    return [self loadText:data fileName:fileName];
}

- (NSString *)loadText:(NSData *)text fileName:(NSString *)fileName {
    // SetupNewFileParse
    _currentFileRef = fileName.lastPathComponent.stringByDeletingPathExtension.uppercaseString;
    _loadingLanguage = UDLanguageOfPath(fileName);
    _loadingEnglish = [_loadingLanguage caseInsensitiveCompare:@"english"] == NSOrderedSame;
    _currentEntryRef = @"";
    _endMarkerFound = NO;

    NSMutableData *terminated = [text mutableCopy];
    [terminated appendBytes:"" length:1];
    const char *psParsePos = terminated.bytes;
    NSString *psErrorMessage = nil;
    NSMutableData *line = [NSMutableData dataWithLength:text.length + 1];
    while (!psErrorMessage && [self readLine:&psParsePos into:line.mutableBytes]) {
        if (strlen(line.bytes)) {
            psErrorMessage = [self parseLine:line.bytes];
        }
    }
    if (!psErrorMessage && !_endMarkerFound) {
        psErrorMessage = @"Truncated file, failed to find \"" sSE_KEYWORD_ENDMARKER "\" at file end!";
    }
    return psErrorMessage;
}

#pragma mark - The parse

/*
REMKill: kill off any "//" onwards part in the line, but NOT if it's inside a quoted string...
*/
static void REMKill(char *psBuffer) {
    char *psScanPos = psBuffer;
    char *p;
    int iDoubleQuotesSoFar = 0;

    // scan forwards in case there are more than one (and the first is inside quotes)...
    while ((p = strstr(psScanPos, "//")) != NULL) {
        // count the number of double quotes before this point, if odd number, then we're inside quotes...
        int iDoubleQuoteCount = iDoubleQuotesSoFar;

        for (int i = 0; i < p - psScanPos; i++) {
            if (psScanPos[i] == '"') {
                iDoubleQuoteCount++;
            }
        }
        if (!(iDoubleQuoteCount & 1)) {
            // not inside quotes, so kill line here...
            *p = '\0';
            // and remove any trailing whitespace...
            if (psScanPos[0]) {
                int iWhiteSpaceScanPos = (int)strlen(psScanPos) - 1;
                while (iWhiteSpaceScanPos >= 0 && isspace((unsigned char)psScanPos[iWhiteSpaceScanPos])) {
                    psScanPos[iWhiteSpaceScanPos--] = '\0';
                }
            }
            return;
        } else {
            // inside quotes (blast), oh well, skip past and keep scanning...
            psScanPos = p + 1;
            iDoubleQuotesSoFar = iDoubleQuoteCount;
        }
    }
}

/*
ReadLine: returns YES while new lines available to be read...
*/
- (BOOL)readLine:(const char **)psParsePos into:(char *)psDest {
    if ((*psParsePos)[0]) {
        const char *psLineEnd = strchr(*psParsePos, '\n');
        if (psLineEnd) {
            size_t iCharsToCopy = (size_t)(psLineEnd - *psParsePos);
            strncpy(psDest, *psParsePos, iCharsToCopy);
            psDest[iCharsToCopy] = '\0';
            *psParsePos += iCharsToCopy;
            while (**psParsePos && strchr("\r\n", **psParsePos)) {
                (*psParsePos)++;     // skip over CR or CR/LF pairs
            }
        } else {
            // last line...
            strcpy(psDest, *psParsePos);
            *psParsePos += strlen(*psParsePos);
        }

        // clean up the line...
        if (psDest[0]) {
            int iWhiteSpaceScanPos = (int)strlen(psDest) - 1;
            while (iWhiteSpaceScanPos >= 0 && isspace((unsigned char)psDest[iWhiteSpaceScanPos])) {
                psDest[iWhiteSpaceScanPos--] = '\0';
            }
            REMKill(psDest);
        }
        return YES;
    }
    return NO;
}

/*
CheckLineForKeyword: YES if the keyword starts the line (case ignored), the
line then past it and the whitespace after it
*/
static BOOL CheckLineForKeyword(const char *psKeyword, const char **psLine) {
    if (!strncasecmp(psKeyword, *psLine, strlen(psKeyword))) {
        *psLine += strlen(psKeyword);
        // skip whitespace to arrive at next item...
        while (**psLine == '\t' || **psLine == ' ') {
            (*psLine)++;
        }
        return YES;
    }
    return NO;
}

/*
InsideQuotes: the line without its outside quotes, or any leading or trailing whitespace
*/
static NSMutableData *InsideQuotes(const char *psLine) {
    // skip any leading whitespace...
    while (*psLine == ' ' || *psLine == '\t') {
        psLine++;
    }
    // skip any leading quote...
    if (*psLine == '"') {
        psLine++;
    }
    NSMutableData *str = [NSMutableData dataWithBytes:psLine length:strlen(psLine)];
    if (psLine[0]) {
        char *s = str.mutableBytes;
        NSUInteger n = str.length;
        // lose any trailing whitespace...
        while (n > 0 && (s[n - 1] == ' ' || s[n - 1] == '\t')) n--;
        // lose any trailing quote...
        if (n > 0 && s[n - 1] == '"') n--;
        str.length = n;
    }
    [str appendBytes:"" length:1];
    return str;
}

/*
ConvertCRLiterals_Read: "\n" (the two characters) made a newline
*/
static void ConvertCRLiterals_Read(NSMutableData *str) {
    char *s = str.mutableBytes;
    char *p;
    while ((p = strstr(s, "\\n")) != NULL) {
        p[0] = '\n';
        memmove(p + 1, p + 2, strlen(p + 2) + 1);
    }
    str.length = strlen(s) + 1;
}

/*
CopeWithDumbStringData: the Western languages' "smart" punctuation made plain
*/
static NSMutableData *CopeWithDumbStringData(const char *psSentence, const char *psThisLanguage) {
    size_t iBufferSize = strlen(psSentence) * 3 + 1;
    NSMutableData *buffer = [NSMutableData dataWithLength:iBufferSize];
    char *psNewString = buffer.mutableBytes;
    strcpy(psNewString, psSentence);

    if (!strcasecmp(psThisLanguage, "ENGLISH") || !strcasecmp(psThisLanguage, "FRENCH") || !strcasecmp(psThisLanguage, "GERMAN")
        || !strcasecmp(psThisLanguage, "ITALIAN") || !strcasecmp(psThisLanguage, "SPANISH") || !strcasecmp(psThisLanguage, "POLISH")
        || !strcasecmp(psThisLanguage, "RUSSIAN")) {
        char *p;
        while ((p = strchr(psNewString, (char)0x92)) != NULL) *p = 0x27;   // "rich" (and illegal) apostrophe
        while ((p = strchr(psNewString, (char)0x93)) != NULL) *p = '"';    // smart quotes -> '"'
        while ((p = strchr(psNewString, (char)0x94)) != NULL) *p = '"';
        while ((p = strchr(psNewString, (char)0x0B)) != NULL) *p = '.';    // full stop
        while ((p = strchr(psNewString, (char)0x85)) != NULL) {            // "..."-char -> 3-char "..."
            memmove(p + 2, p, strlen(p) + 1);
            *p++ = '.';
            *p++ = '.';
            *p = '.';
        }
        while ((p = strchr(psNewString, (char)0x91)) != NULL) *p = 0x27;   // "'"
        while ((p = strchr(psNewString, (char)0x96)) != NULL) *p = 0x2D;   // "-"
        while ((p = strchr(psNewString, (char)0x97)) != NULL) *p = 0x2D;   // "-"
        // bug fix for picky grammatical errors, replace "?." with "? "
        while ((p = strstr(psNewString, "?.")) != NULL) p[1] = ' ';
        // StripEd and our print code don't support tabs...
        while ((p = strchr(psNewString, 0x09)) != NULL) *p = ' ';
    }
    return buffer;
}

static NSString *UDLatin1String(const char *s) {
    return [[NSString alloc] initWithCString:s encoding:NSISOLatin1StringEncoding] ?: @"";
}

- (NSString *)keyOf:(NSString *)localReference {
    return [NSString stringWithFormat:@"%@_%@", _currentFileRef, localReference].uppercaseString;
}

/*
AddEntry
*/
- (void)addEntry:(NSString *)localReference {
    NSString *key = [self keyOf:localReference];
    if (_strings[key] == nil) _strings[key] = @"";
    _currentEntryRef = localReference;
}

/*
SetString
*/
- (void)setString:(NSString *)newString reference:(NSString *)localReference englishDebug:(BOOL)bEnglishDebug {
    NSString *key = [self keyOf:localReference];
    if (_strings[key] == nil) return;   // should never happen
    if (bEnglishDebug || _loadingEnglish) {
        // the leading english text of a foreign sentence pair, or the only text when it's english being loaded...
        _strings[key] = newString;
        _currentEntryEnglish = newString;   // for possible "#same" resolving in foreign later
    } else if ([newString caseInsensitiveCompare:@sSE_EXPORT_SAME] == NSOrderedSame) {
        _strings[key] = _currentEntryEnglish ?: @"";    // foreign "#same" is now english
    } else {
        _strings[key] = newString;      // foreign is just foreign
    }
}

/*
ParseLine: nil for good, else the error
*/
- (nullable NSString *)parseLine:(const char *)psLine {
    if (CheckLineForKeyword(sSE_KEYWORD_VERSION, &psLine)) {
        // VERSION "1"
        int iVersionNumber = atoi(InsideQuotes(psLine).bytes);
        if (iVersionNumber != iSE_VERSION) {
            return [NSString stringWithFormat:@"Unexpected version number %d, expecting %d!", iVersionNumber, iSE_VERSION];
        }
    } else if (CheckLineForKeyword(sSE_KEYWORD_CONFIG, &psLine) || CheckLineForKeyword(sSE_KEYWORD_FILENOTES, &psLine)
               || CheckLineForKeyword(sSE_KEYWORD_NOTES, &psLine)) {
        // not used ingame, but need to absorb the token
    } else if (CheckLineForKeyword(sSE_KEYWORD_REFERENCE, &psLine)) {
        // REFERENCE GUARD_GOOD_TO_SEE_YOU
        [self addEntry:UDLatin1String(InsideQuotes(psLine).bytes)];
    } else if (CheckLineForKeyword(sSE_KEYWORD_FLAGS, &psLine)) {
        // FLAGS FLAG_CAPTION FLAG_TYPEMATIC: not asked for here
        if (_currentEntryRef.length == 0) {
            return @"Error parsing file: Unexpected \"" sSE_KEYWORD_FLAGS "\"";
        }
    } else if (CheckLineForKeyword(sSE_KEYWORD_ENDMARKER, &psLine)) {
        // ENDMARKER
        _endMarkerFound = YES;  // the only major error checking I bother to do (for file truncation)
    } else if (!strncasecmp(sSE_KEYWORD_LANG, psLine, strlen(sSE_KEYWORD_LANG))) {
        // LANG_ENGLISH "GUARD:  Good to see you, sir."
        if (_currentEntryRef.length == 0) {
            return @"Error parsing file: Unexpected \"" sSE_KEYWORD_LANG "\"";
        }
        psLine += strlen(sSE_KEYWORD_LANG);

        // what language is this?...
        const char *psWordEnd = psLine;
        while (*psWordEnd && *psWordEnd != ' ' && *psWordEnd != '\t') {
            psWordEnd++;
        }
        char sThisLanguage[1024] = {0};
        size_t iCharsToCopy = (size_t)(psWordEnd - psLine);
        if (iCharsToCopy > sizeof(sThisLanguage) - 1) {
            iCharsToCopy = sizeof(sThisLanguage) - 1;
        }
        strncpy(sThisLanguage, psLine, iCharsToCopy);

        psLine += strlen(sThisLanguage);
        NSMutableData *sentence = InsideQuotes(psLine);
        ConvertCRLiterals_Read(sentence);
        NSString *psSentence = UDLatin1String(CopeWithDumbStringData(sentence.bytes, sThisLanguage).bytes);

        if (_loadingEnglish) {
            // if loading just "english", then go ahead and store it...
            [self setString:psSentence reference:_currentEntryRef englishDebug:NO];
        } else {
            // if loading a foreign language...
            BOOL bSentenceIsEnglish = !strcasecmp(sThisLanguage, "english");
            if (!bSentenceIsEnglish && [_loadingLanguage caseInsensitiveCompare:UDLatin1String(sThisLanguage)] != NSOrderedSame) {
                return [NSString stringWithFormat:@"Language \"%s\" found when expecting \"%@\"!", sThisLanguage, _loadingLanguage];
            }
            [self setString:psSentence reference:_currentEntryRef englishDebug:bSentenceIsEnglish];
        }
    } else {
        return [NSString stringWithFormat:@"Unknown keyword at linestart: \"%@\"", UDLatin1String(psLine)];
    }
    return nil;
}

#pragma mark - Strings

- (NSString *)stringOf:(NSString *)reference {
    return _strings[reference.uppercaseString] ?: @"";
}

@end
