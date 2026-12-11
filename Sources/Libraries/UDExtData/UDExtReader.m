/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtReader.m — Jedi Academy's q_shared readers, ported (OpenJK's
 * codemp/qcommon/q_shared.c; bg_saberLoad.c's BG_ParseLiteral).
 */

#import "UDExtReader.h"
#import "UDQShared.h"
#include <stdlib.h>
#include <strings.h>

@interface UDExtReader ()
@property (nonatomic, readwrite) NSData *buffer;
@property (nonatomic, copy) NSString *parseName;
@property (nonatomic) NSMutableArray<UDConfigToken *> *readTokens;
@property (nonatomic) NSMutableArray<UDConfigProblem *> *printed;
@end

@implementation UDExtReader {
@public
    UDParseSession _session;
    char _token[UD_MAX_TOKEN_CHARS];
}

- (instancetype)initWithText:(NSData *)text parseName:(NSString *)parseName {
    self = [super init];
    if (self) {
        _buffer = UDConfigTextBytes(text);
        _readTokens = [NSMutableArray array];
        _printed = [NSMutableArray array];
        [self beginParseSession:parseName];
    }
    return self;
}

- (const char *)start {
    return self.buffer.bytes;
}

- (void)beginParseSession:(NSString *)name {
    self.parseName = name;
    UD_COM_BeginParseSession(&_session);
}

- (void)setLine:(int)line {
    _session.lines = line;
}

- (NSArray<UDConfigToken *> *)tokens {
    return self.readTokens;
}

- (UDConfigToken *)lastToken {
    return self.readTokens.lastObject;
}

- (NSArray<UDConfigToken *> *)tokensSince:(NSUInteger)mark {
    if (mark >= self.readTokens.count) return @[];
    return [self.readTokens subarrayWithRange:NSMakeRange(mark, self.readTokens.count - mark)];
}

- (NSArray<UDConfigProblem *> *)problems {
    return self.printed;
}

- (NSUInteger)locationOf:(const char *)p {
    NSUInteger length = self.buffer.length - 1;
    if (p == NULL) return length;
    return MIN((NSUInteger)(p - self.start), length);
}

/// The message as the console shows it: its colour codes (^n) and its line
/// break taken off.
static NSString *UDPrinted(NSString *message) {
    NSMutableString *plain = [NSMutableString string];
    NSUInteger length = message.length;
    for (NSUInteger i = 0; i < length; i++) {
        unichar c = [message characterAtIndex:i];
        if (c == '^' && i + 1 < length && [message characterAtIndex:i + 1] != '^') {
            i++;
            continue;
        }
        [plain appendFormat:@"%C", c];
    }
    return [plain stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
}

- (void)print:(NSString *)message at:(const char *)at {
    NSString *plain = UDPrinted(message);
    BOOL error = [message hasPrefix:@"^1"] || [plain hasPrefix:@"ERROR"];
    UDConfigToken *last = self.lastToken;
    NSUInteger location = last ? last.range.location : [self locationOf:at];
    [self.printed addObject:[[UDConfigProblem alloc] initWithMessage:plain location:location error:error]];
}

- (void)print:(NSString *)message token:(UDConfigToken *)token {
    NSString *plain = UDPrinted(message);
    BOOL error = [message hasPrefix:@"^1"] || [plain hasPrefix:@"ERROR"];
    [self.printed addObject:[[UDConfigProblem alloc] initWithMessage:plain location:token.range.location error:error]];
}

/// The token just read (into _token), kept, where it is one.
- (void)_noteTokenEndingAt:(const char *)end {
    if (!_token[0] || _session.tokenStart == NULL) return;
    NSUInteger start = (NSUInteger)(_session.tokenStart - self.start);
    NSUInteger stop = [self locationOf:end];
    NSString *text = [[NSString alloc] initWithCString:_token encoding:NSISOLatin1StringEncoding] ?: @"";
    [self.readTokens addObject:[[UDConfigToken alloc] initWithText:text range:NSMakeRange(start, stop - start)]];
}

@end

BOOL UDX_Same(const char *a, const char *b) {
    return strcasecmp(a, b) == 0;
}

const char *UDX_COM_ParseExt(UDExtReader *reader, const char **data_p, BOOL allowLineBreaks) {
    UD_COM_ParseExtIn(&reader->_session, data_p, allowLineBreaks, reader->_token);
    [reader _noteTokenEndingAt:*data_p];
    return reader->_token;
}

void UDX_COM_ParseWarning(UDExtReader *reader, NSString *message) {
    // Com_Printf("WARNING: %s, line %d: %s\n", com_parsename, COM_GetCurrentParseLine(), string);
    [reader print:[NSString stringWithFormat:@"WARNING: %@, line %d: %@", reader.parseName,
                                             UD_COM_GetCurrentParseLine(&reader->_session), message]
               at:NULL];
}

BOOL UDX_COM_ParseString(UDExtReader *reader, const char **data, const char **s) {
//	*s = COM_ParseExt( data, qtrue );
	*s = UDX_COM_ParseExt( reader, data, NO );
	if ( s[0] == 0 )	// (the pointer, never NULL: it never fails)
	{
		if ( reader.singlePlayer )
			[reader print:@"unexpected EOF in COM_ParseString\n" at:*data];
		else
			UDX_COM_ParseWarning( reader, @"COM_ParseString: unexpected EOF" );
		return YES;
	}
	return NO;
}

BOOL UDX_COM_ParseInt(UDExtReader *reader, const char **data, int *i) {
	const char	*token;

	token = UDX_COM_ParseExt( reader, data, NO );
	if ( token[0] == 0 )
	{
		if ( reader.singlePlayer )
			[reader print:@"unexpected EOF in COM_ParseInt\n" at:*data];
		else
			UDX_COM_ParseWarning( reader, @"COM_ParseInt: unexpected EOF" );
		return YES;
	}

	*i = atoi( token );
	return NO;
}

BOOL UDX_COM_ParseFloat(UDExtReader *reader, const char **data, float *f) {
	const char	*token;

	token = UDX_COM_ParseExt( reader, data, NO );
	if ( token[0] == 0 )
	{
		if ( reader.singlePlayer )
			[reader print:@"unexpected EOF in COM_ParseFloat\n" at:*data];
		else
			UDX_COM_ParseWarning( reader, @"COM_ParseFloat: unexpected EOF" );
		return YES;
	}

	*f = (float)atof( token );
	return NO;
}

BOOL UDX_COM_ParseVec4(UDExtReader *reader, const char **buffer, float c[4]) {
	int i;
	float f;

	for (i = 0; i < 4; i++)
	{
		if (UDX_COM_ParseFloat(reader, buffer, &f))
		{
			return YES;
		}
		c[i] = f;
	}
	return NO;
}

void UDX_SkipRestOfLine(UDExtReader *reader, const char **data) {
	const char	*p;
	int		c;

	p = *data;

	if ( !p || !*p )
		return;

	while ( (c = *p++) != 0 ) {
		if ( c == '\n' ) {
			reader->_session.lines++;
			break;
		}
	}

	*data = p;
}

BOOL UDX_SkipBracedSection(UDExtReader *reader, const char **program, int depth) {
	const char	*token;

	do {
		token = UDX_COM_ParseExt( reader, program, YES );
		if( token[1] == 0 ) {
			if( token[0] == '{' ) {
				depth++;
			}
			else if( token[0] == '}' ) {
				depth--;
			}
		}
	} while( depth && *program );

	return ( depth == 0 );
}

void UDX_SkipBracedSectionSP(UDExtReader *reader, const char **program) {
	const char			*token;
	int				depth=0;

	if ([reader.lastToken.text isEqualToString:@"{"]) {	//for tr_shader which just ate the brace
		depth = 1;
	}
	do {
		token = UDX_COM_ParseExt( reader, program, YES );
		if( token[1] == 0 ) {
			if( token[0] == '{' ) {
				depth++;

			}
			else if( token[0] == '}' ) {
				depth--;
			}
		}

	} while (depth && *program);
}

BOOL UDX_BG_ParseLiteral(UDExtReader *reader, const char **data, const char *string) {
	const char *token;

	token = UDX_COM_ParseExt( reader, data, YES );
	if ( !token[0] ) {
		[reader print:@"unexpected EOF\n" at:*data];
		return YES;
	}

	if ( !UDX_Same( token, string ) ) {
		[reader print:[NSString stringWithFormat:@"required string '%s' missing\n", string] at:*data];
		return YES;
	}

	return NO;
}
