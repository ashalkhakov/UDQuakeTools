/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDInfoFile.m — UI_LoadArenasFromFile and UI_ParseInfos (ioq3's
 * ui_gameinfo.c), ported.
 */

#import "UDInfoFile.h"
#import "UDQShared.h"
#include <string.h>

@interface UDInfoPair ()
@property (nonatomic, readwrite) UDConfigToken *key;
@property (nonatomic, readwrite, nullable) UDConfigToken *value;
@end

@implementation UDInfoPair

- (NSString *)valueText {
    // if ( !token[0] ) strcpy( token, "<NULL>" );
    return self.value ? self.value.text : @"<NULL>";
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@ %@", self.key.text, self.valueText];
}

@end

@interface UDInfo ()
@property (nonatomic, readwrite) UDConfigToken *open;
@property (nonatomic, readwrite, nullable) UDConfigToken *close;
@property (nonatomic) NSMutableArray<UDInfoPair *> *mutablePairs;
@property (nonatomic, readwrite) NSString *infoString;
/// What Info_SetValueForKey printed setting its pairs.
@property (nonatomic) NSMutableArray<UDConfigProblem *> *problems;
@end

@implementation UDInfo

- (NSArray<UDInfoPair *> *)pairs {
    return self.mutablePairs;
}

/// UI_ParseInfos' Info_SetValueForKey of each pair, in order.
- (void)_makeInfoString {
	char info[UD_MAX_INFO_STRING];
	info[0] = '\0';
	[self.problems removeAllObjects];
	for ( UDInfoPair *pair in self.mutablePairs ) {
		const char *key = [pair.key.text cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "";
		const char *value = [pair.valueText cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "";
		NSString *problem = nil;
		if ( !UD_Info_SetValueForKey( info, key, value, &problem ) && problem ) {
			[self.problems addObject:[[UDConfigProblem alloc] initWithMessage:problem location:pair.key.range.location error:NO]];
		}
	}
	self.infoString = [[NSString alloc] initWithCString:info encoding:NSISOLatin1StringEncoding] ?: @"";
}

- (NSString *)levelshotName {
    NSString *map = [self infoValueForKey:@"map"];
    return map.length ? [@"levelshots/" stringByAppendingString:map] : nil;
}

- (NSString *)infoValueForKey:(NSString *)key {
	char value[UD_MAX_INFO_VALUE];
	const char *s = [self.infoString cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "";
	const char *k = [key cStringUsingEncoding:NSISOLatin1StringEncoding] ?: "";
	return [[NSString alloc] initWithCString:UD_Info_ValueForKey( s, k, value ) encoding:NSISOLatin1StringEncoding] ?: @"";
}

- (NSArray<UDConfigToken *> *)_tokens {
    NSMutableArray *tokens = [NSMutableArray arrayWithObject:self.open];
    for (UDInfoPair *pair in self.mutablePairs) {
        [tokens addObject:pair.key];
        if (pair.value) [tokens addObject:pair.value];
    }
    if (self.close) [tokens addObject:self.close];
    return tokens;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"{ %@ }", self.infoString];
}

@end

@interface UDInfoFile ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic) NSMutableArray<UDInfo *> *mutableInfos;
@property (nonatomic) NSMutableArray<UDConfigProblem *> *readProblems;
@end

/// COM_ParseExt's next token as a token of @a base's text; nil for "".
static UDConfigToken *UDInfoToken(UDParseSession *session, const char **text_p, BOOL allowLineBreaks,
                                  const char *base, NSUInteger length) {
	char token[UD_MAX_TOKEN_CHARS];
	UD_COM_ParseExtIn( session, text_p, allowLineBreaks, token );
	if ( !token[0] ) {
		return nil;
	}
	NSUInteger start = (NSUInteger)(session->tokenStart - base);
	NSUInteger end = *text_p ? MIN((NSUInteger)(*text_p - base), length) : length;
	NSString *text = [[NSString alloc] initWithCString:token encoding:NSISOLatin1StringEncoding] ?: @"";
	return [[UDConfigToken alloc] initWithText:text range:NSMakeRange(start, end - start)];
}

@interface UDInfoFile ()
- (nullable UDTextEdit *)setField:(UDInfoField)field ofPair:(NSUInteger)pair info:(NSUInteger)info to:(NSString *)value inText:(NSData *)text problem:(NSString *_Nullable *_Nullable)problem;
- (nullable UDTextEdit *)removeValueOfPair:(NSUInteger)pair info:(NSUInteger)info inText:(NSData *)text;
- (nullable UDTextEdit *)addPair:(NSString *)key value:(NSString *)value toInfo:(NSUInteger)info inText:(NSData *)text problem:(NSString *_Nullable *_Nullable)problem;
- (nullable UDTextEdit *)removePair:(NSUInteger)pair ofInfo:(NSUInteger)info inText:(NSData *)text;
- (nullable UDTextEdit *)insertPairText:(NSString *)lines at:(NSUInteger)location pair:(NSUInteger)pair info:(NSUInteger)info inText:(NSData *)text;
- (nullable UDTextEdit *)addInfoWithPairs:(NSArray<NSArray<NSString *> *> *)pairs inText:(NSData *)text problem:(NSString *_Nullable *_Nullable)problem;
- (nullable UDTextEdit *)removeInfo:(NSUInteger)info inText:(NSData *)text;
- (nullable UDTextEdit *)insertInfoText:(NSString *)lines at:(NSUInteger)location info:(NSUInteger)info inText:(NSData *)text;
@end

@implementation UDInfoFile

+ (NSArray<NSArray<NSString *> *> *)pairsOfNewArena {
    return @[ @[ @"map", @"mapname" ], @[ @"longname", @"New Arena" ], @[ @"type", @"ffa" ] ];
}

+ (instancetype)infoFileOfText:(NSData *)text name:(NSString *)name {
    UDInfoFile *file = [[self alloc] init];
    file.name = name;
    file.mutableInfos = [NSMutableArray array];
    file.readProblems = [NSMutableArray array];
    file->_text = [text copy];
    [file _read:text];
    return file;
}

- (NSArray<UDInfo *> *)infos {
    return self.mutableInfos;
}

- (NSArray<UDConfigProblem *> *)problems {
    NSMutableArray *problems = [self.readProblems mutableCopy];
    for (UDInfo *info in self.mutableInfos) {
        [problems addObjectsFromArray:info.problems];
    }
    return problems;
}

- (void)_problem:(NSString *)message at:(NSUInteger)location {
    [self.readProblems addObject:[[UDConfigProblem alloc] initWithMessage:message location:location error:YES]];
}

/*
===============
UI_LoadArenasFromFile, UI_ParseInfos
===============
*/
- (void)_read:(NSData *)fileText {
	NSUInteger len = fileText.length;
	if ( len >= UD_MAX_ARENAS_TEXT ) {
		// trap_Print( va( S_COLOR_RED "file too large: %s is %i, max allowed is %i\n", filename, len, MAX_ARENAS_TEXT ) );
		[self _problem:[NSString stringWithFormat:@"file too large: %@ is %lu, max allowed is %d", self.name,
		                (unsigned long)len, UD_MAX_ARENAS_TEXT] at:0];
		return;
	}
	NSData *buffer = UDConfigTextBytes( fileText );
	const char *base = buffer.bytes;
	const char *buf = base;
	UDParseSession session;
	UD_COM_BeginParseSession( &session );
	int count = 0;

	while ( 1 ) {
		UDConfigToken *token = UDInfoToken( &session, &buf, YES, base, len );
		if ( !token ) {
			break;
		}
		if ( ![token.text isEqualToString:@"{"] ) {
			// Com_Printf( "Missing { in info file\n" );
			[self _problem:@"Missing { in info file" at:token.range.location];
			break;
		}

		if ( count == UD_MAX_ARENAS ) {
			// Com_Printf( "Max infos exceeded\n" );
			[self _problem:@"Max infos exceeded" at:token.range.location];
			break;
		}

		UDInfo *info = [self _readInfo:token session:&session text:&buf base:base length:len];
		[self.mutableInfos addObject:info];
		count++;
	}
}

/// UI_ParseInfos' loop of one block, its "{" read.
- (UDInfo *)_readInfo:(UDConfigToken *)open session:(UDParseSession *)session text:(const char **)buf
                 base:(const char *)base length:(NSUInteger)len {
	UDInfo *info = [[UDInfo alloc] init];
	info.open = open;
	info.mutablePairs = [NSMutableArray array];
	info.problems = [NSMutableArray array];
	while ( 1 ) {
		UDConfigToken *token = UDInfoToken( session, buf, YES, base, len );
		if ( !token ) {
			// Com_Printf( "Unexpected end of info file\n" );
			[self _problem:@"Unexpected end of info file" at:len];
			break;
		}
		if ( [token.text isEqualToString:@"}"] ) {
			info.close = token;
			break;
		}
		UDInfoPair *pair = [[UDInfoPair alloc] init];
		pair.key = token;
		pair.value = UDInfoToken( session, buf, NO, base, len );
		[info.mutablePairs addObject:pair];
	}
	[info _makeInfoString];
	return info;
}

#pragma mark - Edits

+ (NSString *)tokenTextOf:(NSString *)value {
    if (value.length == 0) return nil;
    // a line break ends a token; Info_SetValueForKey refuses a backslash, a ; or a "
    if ([value rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"\"\\;\n\r"]].location != NSNotFound) {
        return nil;
    }
    if (UDConfigIsWord(value)) return value;
    return [NSString stringWithFormat:@"\"%@\"", value];
}

- (void)_followEdit:(UDTextEdit *)edit except:(NSArray<UDConfigToken *> *)except {
    for (UDInfo *info in self.mutableInfos) {
        for (UDConfigToken *token in [info _tokens]) {
            if ([except indexOfObjectIdenticalTo:token] == NSNotFound) [token followEdit:edit];
        }
        for (UDConfigProblem *problem in info.problems) {
            [problem followEdit:edit];
        }
    }
    for (UDConfigProblem *problem in self.readProblems) {
        [problem followEdit:edit];
    }
}

/// Whether a token of the file other than @a own's is in @a range.
- (BOOL)_tokensIn:(NSRange)range other:(NSArray<UDConfigToken *> *)own {
    for (UDInfo *info in self.mutableInfos) {
        for (UDConfigToken *token in [info _tokens]) {
            if ([own indexOfObjectIdenticalTo:token] == NSNotFound && NSLocationInRange(token.range.location, range)) return YES;
        }
    }
    return NO;
}

- (UDInfoPair *)_pair:(NSUInteger)pair info:(NSUInteger)info {
    if (info >= self.mutableInfos.count) return nil;
    NSArray<UDInfoPair *> *pairs = self.mutableInfos[info].mutablePairs;
    return pair < pairs.count ? pairs[pair] : nil;
}

- (UDTextEdit *)setField:(UDInfoField)field ofPair:(NSUInteger)pairIndex info:(NSUInteger)infoIndex to:(NSString *)value
                  inText:(NSData *)text problem:(NSString **)problem {
    UDInfoPair *pair = [self _pair:pairIndex info:infoIndex];
    NSString *written = [UDInfoFile tokenTextOf:value];
    if (pair == nil || written == nil) {
        if (problem) *problem = pair ? @"A value is one token the game sets: no line break, \\, ; or \" in it." : @"The file has no such pair.";
        return nil;
    }
    UDTextEdit *edit;
    UDConfigToken *token = field == UDInfoFieldKey ? pair.key : pair.value;
    if (token) {
        edit = [[UDTextEdit alloc] initWithRange:token.range replacement:written tokenStart:token.range.location];
        [self _followEdit:edit except:@[token]];
        token.text = value;
        token.range = NSMakeRange(token.range.location, edit.replacementLength);
    } else {
        // a value its line lacks: after its key
        NSUInteger at = NSMaxRange(pair.key.range);
        edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(at, 0) replacement:[@" " stringByAppendingString:written] tokenStart:at + 1];
        [self _followEdit:edit except:@[]];
        pair.value = [[UDConfigToken alloc] initWithText:value range:NSMakeRange(at + 1, edit.replacementLength - 1)];
    }
    [self.mutableInfos[infoIndex] _makeInfoString];
    return edit;
}

- (UDTextEdit *)removeValueOfPair:(NSUInteger)pairIndex info:(NSUInteger)infoIndex inText:(NSData *)text {
    UDInfoPair *pair = [self _pair:pairIndex info:infoIndex];
    UDConfigToken *value = pair.value;
    if (value == nil) return nil;
    // from its key's end: what setField: added after it
    NSUInteger from = NSMaxRange(pair.key.range);
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(from, NSMaxRange(value.range) - from) replacement:@""
                                              tokenStart:NSNotFound];
    pair.value = nil;
    [self _followEdit:edit except:@[value]];
    [self.mutableInfos[infoIndex] _makeInfoString];
    return edit;
}

- (UDTextEdit *)addPair:(NSString *)key value:(NSString *)value toInfo:(NSUInteger)infoIndex inText:(NSData *)text problem:(NSString **)problem {
    NSString *k = [UDInfoFile tokenTextOf:key], *v = [UDInfoFile tokenTextOf:value];
    if (infoIndex >= self.mutableInfos.count || k == nil || v == nil) {
        if (problem) *problem = @"A key and a value are each one token the game sets: no line break, \\, ; or \" in them.";
        return nil;
    }
    UDInfo *info = self.mutableInfos[infoIndex];
    UDInfoPair *last = info.mutablePairs.lastObject;
    UDConfigToken *after = last ? (last.value ?: last.key) : info.open;
    NSString *indent = last ? UDConfigIndentAt(text, last.key.range.location)
                            : [UDConfigIndentAt(text, info.open.range.location) stringByAppendingString:@"\t"];
    NSUInteger at = UDConfigLineEnd(text, NSMaxRange(after.range));
    NSString *line = [NSString stringWithFormat:@"\n%@%@ %@", indent, k, v];
    return [self insertPairText:line at:at pair:info.mutablePairs.count info:infoIndex inText:text];
}

- (UDTextEdit *)removePair:(NSUInteger)pairIndex ofInfo:(NSUInteger)infoIndex inText:(NSData *)text {
    UDInfoPair *pair = [self _pair:pairIndex info:infoIndex];
    if (pair == nil) return nil;
    NSArray<UDConfigToken *> *own = pair.value ? @[pair.key, pair.value] : @[pair.key];
    NSRange tokens = NSUnionRange(pair.key.range, own.lastObject.range);
    NSRange lines = UDConfigLinesOf(text, tokens);
    BOOL alone = ![self _tokensIn:lines other:own];
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:alone ? lines : tokens replacement:@"" tokenStart:NSNotFound];
    UDInfo *info = self.mutableInfos[infoIndex];
    [info.mutablePairs removeObjectAtIndex:pairIndex];
    [self _followEdit:edit except:@[]];
    [info _makeInfoString];
    return edit;
}

- (UDTextEdit *)insertPairText:(NSString *)lines at:(NSUInteger)location pair:(NSUInteger)pairIndex
                          info:(NSUInteger)infoIndex inText:(NSData *)text {
    if (infoIndex >= self.mutableInfos.count || location > text.length) return nil;
    UDInfo *info = self.mutableInfos[infoIndex];
    if (pairIndex > info.mutablePairs.count) return nil;
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(location, 0) replacement:lines tokenStart:location];
    NSData *after = UDConfigTextBytes([edit applyTo:text]);
    const char *base = after.bytes, *buf = base + location;
    NSUInteger end = location + edit.replacementLength;
    UDParseSession session;
    UD_COM_BeginParseSession(&session);
    UDConfigToken *key = UDInfoToken(&session, &buf, YES, base, after.length - 1);
    if (key == nil || NSMaxRange(key.range) > end || [key.text isEqualToString:@"}"]) return nil;
    UDInfoPair *pair = [[UDInfoPair alloc] init];
    pair.key = key;
    UDConfigToken *value = UDInfoToken(&session, &buf, NO, base, after.length - 1);
    if (value && NSMaxRange(value.range) <= end) pair.value = value;
    [self _followEdit:edit except:@[]];
    [info.mutablePairs insertObject:pair atIndex:pairIndex];
    [info _makeInfoString];
    return edit;
}

- (UDTextEdit *)addInfoWithPairs:(NSArray<NSArray<NSString *> *> *)pairs inText:(NSData *)text problem:(NSString **)problem {
    UDInfo *last = self.mutableInfos.lastObject;
    NSString *indent = last.mutablePairs.count ? UDConfigIndentAt(text, last.mutablePairs.firstObject.key.range.location) : @"\t";
    NSMutableString *lines = [NSMutableString string];
    NSUInteger at;
    if (last) {
        UDConfigToken *end = last.close ?: (last.mutablePairs.lastObject.value ?: last.mutablePairs.lastObject.key) ?: last.open;
        at = UDConfigLineEnd(text, NSMaxRange(end.range));
        [lines appendFormat:@"\n%@{", UDConfigIndentAt(text, last.open.range.location)];
    } else {
        at = text.length;
        BOOL broken = text.length && ((const char *)text.bytes)[text.length - 1] != '\n';
        [lines appendString:broken ? @"\n{" : @"{"];
    }
    for (NSArray<NSString *> *pair in pairs) {
        NSString *k = pair.count == 2 ? [UDInfoFile tokenTextOf:pair[0]] : nil;
        NSString *v = pair.count == 2 ? [UDInfoFile tokenTextOf:pair[1]] : nil;
        if (k == nil || v == nil) {
            if (problem) *problem = @"A key and a value are each one token the game sets: no line break, \\, ; or \" in them.";
            return nil;
        }
        [lines appendFormat:@"\n%@%@ %@", indent, k, v];
    }
    [lines appendFormat:@"\n%@}", last ? UDConfigIndentAt(text, last.open.range.location) : @""];
    if (!last) [lines appendString:@"\n"];
    return [self insertInfoText:lines at:at info:self.mutableInfos.count inText:text];
}

- (UDTextEdit *)removeInfo:(NSUInteger)infoIndex inText:(NSData *)text {
    if (infoIndex >= self.mutableInfos.count) return nil;
    UDInfo *info = self.mutableInfos[infoIndex];
    NSArray<UDConfigToken *> *own = [info _tokens];
    NSRange tokens = NSUnionRange(own.firstObject.range, own.lastObject.range);
    NSRange lines = UDConfigLinesOf(text, tokens);
    BOOL alone = ![self _tokensIn:lines other:own];
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:alone ? lines : tokens replacement:@"" tokenStart:NSNotFound];
    [self.mutableInfos removeObjectAtIndex:infoIndex];
    [self _followEdit:edit except:@[]];
    return edit;
}

- (UDTextEdit *)insertInfoText:(NSString *)lines at:(NSUInteger)location info:(NSUInteger)infoIndex inText:(NSData *)text {
    if (infoIndex > self.mutableInfos.count || location > text.length) return nil;
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(location, 0) replacement:lines tokenStart:location];
    NSData *after = UDConfigTextBytes([edit applyTo:text]);
    const char *base = after.bytes, *buf = base + location;
    NSUInteger end = location + edit.replacementLength;
    UDParseSession session;
    UD_COM_BeginParseSession(&session);
    UDConfigToken *open = UDInfoToken(&session, &buf, YES, base, after.length - 1);
    if (open == nil || ![open.text isEqualToString:@"{"] || NSMaxRange(open.range) > end) return nil;
    // its block, read where it is (what is after it no part of it)
    NSData *own = UDConfigTextBytes([after subdataWithRange:NSMakeRange(0, end)]);
    const char *ownBase = own.bytes, *ownBuf = ownBase + NSMaxRange(open.range);
    NSUInteger problems = self.readProblems.count;
    UDInfo *info = [self _readInfo:open session:&session text:&ownBuf base:ownBase length:end];
    while (self.readProblems.count > problems) [self.readProblems removeLastObject];
    if (info.close == nil) return nil;
    [self _followEdit:edit except:@[]];
    [self.mutableInfos insertObject:info atIndex:infoIndex];
    return edit;
}


#pragma mark - Its edits, made to its text

/// @a edit (nil: none) made to its text.
- (nullable UDTextEdit *)_made:(nullable UDTextEdit *)edit {
    if (edit) _text = [[edit applyTo:_text] copy];
    return edit;
}

- (UDTextEdit *)setField:(UDInfoField)field ofPair:(NSUInteger)pair info:(NSUInteger)info to:(NSString *)value problem:(NSString **)problem {
    return [self _made:[self setField:field ofPair:pair info:info to:value inText:_text problem:problem]];
}

- (UDTextEdit *)removeValueOfPair:(NSUInteger)pair info:(NSUInteger)info {
    return [self _made:[self removeValueOfPair:pair info:info inText:_text]];
}

- (UDTextEdit *)addPair:(NSString *)key value:(NSString *)value toInfo:(NSUInteger)info problem:(NSString **)problem {
    return [self _made:[self addPair:key value:value toInfo:info inText:_text problem:problem]];
}

- (UDTextEdit *)removePair:(NSUInteger)pair ofInfo:(NSUInteger)info {
    return [self _made:[self removePair:pair ofInfo:info inText:_text]];
}

- (UDTextEdit *)insertPairText:(NSString *)lines at:(NSUInteger)location pair:(NSUInteger)pair info:(NSUInteger)info {
    return [self _made:[self insertPairText:lines at:location pair:pair info:info inText:_text]];
}

- (UDTextEdit *)addInfoWithPairs:(NSArray<NSArray<NSString *> *> *)pairs problem:(NSString **)problem {
    return [self _made:[self addInfoWithPairs:pairs inText:_text problem:problem]];
}

- (UDTextEdit *)removeInfo:(NSUInteger)info {
    return [self _made:[self removeInfo:info inText:_text]];
}

- (UDTextEdit *)insertInfoText:(NSString *)lines at:(NSUInteger)location info:(NSUInteger)info {
    return [self _made:[self insertInfoText:lines at:location info:info inText:_text]];
}

@end
