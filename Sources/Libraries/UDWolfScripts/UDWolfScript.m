/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfScript.m — AICast_ScriptParse (ai_cast_script.c) and
 * G_Script_ScriptParse (g_script.c), iortcw's, ported: one loop, the
 * language's tables; G_Error a problem where the parse stops.
 */

#import "UDWolfScript.h"
#import "UDQShared.h"

#pragma mark - The records

@interface UDWolfScriptAction ()
@property (nonatomic, readwrite) UDConfigToken *name;
@property (nonatomic, readwrite) NSMutableArray<UDConfigToken *> *mutableParams;
@property (nonatomic, readwrite) UDWolfScriptWord *word;
@end

@implementation UDWolfScriptAction

- (NSArray<UDConfigToken *> *)params {
    return self.mutableParams;
}

- (NSRange)range {
    UDConfigToken *last = self.mutableParams.lastObject ?: self.name;
    return NSUnionRange(self.name.range, last.range);
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@ %@", self.name.text, [[self.params valueForKey:@"text"] componentsJoinedByString:@" "]];
}

@end

@interface UDWolfScriptEvent ()
@property (nonatomic, readwrite) UDConfigToken *name;
@property (nonatomic, readwrite) UDWolfScriptWord *word;
@property (nonatomic, readwrite) NSMutableArray<UDConfigToken *> *mutableParams;
@property (nonatomic, readwrite, nullable) UDConfigToken *open;
@property (nonatomic, readwrite, nullable) UDConfigToken *close;
@property (nonatomic, readwrite) NSMutableArray<UDWolfScriptAction *> *mutableActions;
@end

@implementation UDWolfScriptEvent

- (NSArray<UDConfigToken *> *)params {
    return self.mutableParams;
}

- (NSArray<UDWolfScriptAction *> *)actions {
    return self.mutableActions;
}

- (NSString *)paramsText {
    // "if ( strlen( params ) ) Q_strcat( params, sizeof( params ), " " );"
    return [[self.mutableParams valueForKey:@"text"] componentsJoinedByString:@" "];
}

- (NSRange)range {
    UDConfigToken *last = self.close ?: self.mutableActions.lastObject.params.lastObject ?: self.mutableActions.lastObject.name
                          ?: self.open ?: self.mutableParams.lastObject ?: self.name;
    return NSUnionRange(self.name.range, last.range);
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@ %@ %@", self.name.text, self.paramsText, self.actions];
}

@end

@interface UDWolfScriptBlock ()
@property (nonatomic, readwrite) UDConfigToken *name;
@property (nonatomic, readwrite, nullable) UDConfigToken *open;
@property (nonatomic, readwrite, nullable) UDConfigToken *close;
@property (nonatomic, readwrite, getter=isRead) BOOL read;
@property (nonatomic, readwrite) NSMutableArray<UDWolfScriptEvent *> *mutableEvents;
@property (nonatomic, readwrite) NSMutableArray<UDConfigToken *> *mutableAttributes;
/// Where the file ends, for a block it ends in.
@property (nonatomic) NSUInteger end;
@end

@implementation UDWolfScriptBlock

- (NSArray<UDWolfScriptEvent *> *)events {
    return self.mutableEvents;
}

- (NSArray<UDConfigToken *> *)attributes {
    return self.mutableAttributes;
}

- (NSRange)range {
    NSUInteger end = self.close ? NSMaxRange(self.close.range) : self.end;
    return NSMakeRange(self.name.range.location, MAX(end, NSMaxRange(self.name.range)) - self.name.range.location);
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@%@ %@", self.name.text, self.read ? @"" : @" (not read)", self.events];
}

@end

#pragma mark - The reader

/// The parse's place: the session (its lines, its token's start), the text.
typedef struct UDWolfReader {
    UDParseSession session;
    const char *_Nullable p;
    const char *base;
    NSUInteger length;
} UDWolfReader;

/// COM_ParseExt( &pScript, allowLineBreaks ): the next token, nil for ""
/// (the end, a line break when they are not allowed, or an empty string).
static UDConfigToken *UDWolfToken(UDWolfReader *reader, BOOL allowLineBreaks) {
    char token[UD_MAX_TOKEN_CHARS];
    UD_COM_ParseExtIn(&reader->session, &reader->p, allowLineBreaks, token);
    if (!token[0]) return nil;
    NSUInteger start = (NSUInteger)(reader->session.tokenStart - reader->base);
    NSUInteger end = reader->p ? MIN((NSUInteger)(reader->p - reader->base), reader->length) : reader->length;
    NSString *text = [[NSString alloc] initWithCString:token encoding:NSISOLatin1StringEncoding] ?: @"";
    return [[UDConfigToken alloc] initWithText:text range:NSMakeRange(start, end - start)];
}

/// token[0] == c
static BOOL UDWolfIs(UDConfigToken *token, unichar c) {
    return token.text.length > 0 && [token.text characterAtIndex:0] == c;
}

@interface UDWolfScript ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite) UDWolfScriptLanguage *language;
@property (nonatomic, readwrite) NSMutableArray<UDWolfScriptBlock *> *mutableBlocks;
@property (nonatomic, readwrite) NSMutableArray<UDConfigProblem *> *mutableProblems;
@end

@implementation UDWolfScript

+ (instancetype)scriptOfText:(NSData *)text language:(UDWolfScriptLanguage *)language name:(NSString *)name {
    UDWolfScript *script = [[self alloc] init];
    script.name = name;
    script.language = language;
    script.mutableBlocks = [NSMutableArray array];
    script.mutableProblems = [NSMutableArray array];
    NSData *bytes = UDConfigTextBytes(text);

    // for no name: each block skipped, its name and braces noted
    [script _parse:bytes length:text.length forName:nil];
    // for each name: its (first) block read
    NSMutableSet<NSString *> *names = [NSMutableSet set];
    for (UDWolfScriptBlock *block in script.mutableBlocks) {
        NSString *key = block.name.text.lowercaseString;
        if ([names containsObject:key]) {
            [script _problem:[NSString stringWithFormat:@"%@: a block of this name comes before it, and the game reads only that one.",
                              block.name.text] at:block.name.range.location error:NO];
            continue;
        }
        [names addObject:key];
        block.read = YES;
        [script _parse:bytes length:text.length forName:block];
    }
    [script.mutableProblems sortUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:@"location" ascending:YES] ]];
    return script;
}

- (NSArray<UDWolfScriptBlock *> *)blocks {
    return self.mutableBlocks;
}

- (NSArray<UDConfigProblem *> *)problems {
    return self.mutableProblems;
}

/// A problem, once (each parse of a name meets the same ones before its block).
- (void)_problem:(NSString *)message at:(NSUInteger)location error:(BOOL)error {
    for (UDConfigProblem *problem in self.mutableProblems) {
        if (problem.location == location && [problem.message isEqualToString:message]) return;
    }
    [self.mutableProblems addObject:[[UDConfigProblem alloc] initWithMessage:message location:location error:error]];
}

/// G_Error( "<parser>(), Error (line %d): <what>\n" ): the parse stops.
- (void)_error:(NSString *)what reader:(UDWolfReader *)reader at:(UDConfigToken *)token {
    NSString *message = [NSString stringWithFormat:@"%@(), Error (line %d): %@", self.language.parserName,
                         UD_COM_GetCurrentParseLine(&reader->session), what];
    [self _problem:message at:token ? token.range.location : reader->length error:YES];
}

/// The block the parse of no name found at @a token, nil for none.
- (UDWolfScriptBlock *)_blockNamedBy:(UDConfigToken *)token {
    for (UDWolfScriptBlock *block in self.mutableBlocks) {
        if (block.name.range.location == token.range.location) return block;
    }
    return nil;
}

/// AICast_ScriptParse / G_Script_ScriptParse, for the character or entity
/// whose block is @a mine (nil: for one with no block, every block skipped,
/// which is how the blocks are found).
- (void)_parse:(NSData *)bytes length:(NSUInteger)length forName:(UDWolfScriptBlock *)mine {
	UDWolfScriptLanguage *language = self.language;
	UDWolfReader reader = { .p = bytes.bytes, .base = bytes.bytes, .length = length };
	UDWolfReader *r = &reader;
	UDConfigToken *token;
	BOOL wantName;
	BOOL inScript;
	int numEventItems;
	int bracketLevel;
	UDWolfScriptBlock *current = nil;      // (the blocks found: the parse of no name's)

	wantName = YES;
	inScript = NO;
	UD_COM_BeginParseSession( &r->session );
	bracketLevel = 0;
	numEventItems = 0;

	while ( 1 )
	{
		token = UDWolfToken( r, YES );

		if ( !token ) {
			if ( !wantName ) {
				[self _error:@"'}' expected, end of script found." reader:r at:nil];
			}
			break;
		}

		// end of script
		if ( UDWolfIs( token, '}' ) ) {
			if ( inScript ) {
				mine.close = token;
				break;
			}
			if ( wantName ) {
				[self _error:@"'}' found, but not expected." reader:r at:token];
				return;
			}
			if ( !mine ) current.close = token;
			wantName = YES;
		} else if ( UDWolfIs( token, '{' ) )    {
			if ( wantName ) {
				[self _error:@"'{' found, NAME expected." reader:r at:token];
				return;
			}
			if ( !mine && !current.open ) current.open = token;
		} else if ( wantName )   {
			if ( !mine ) {
				current = [[UDWolfScriptBlock alloc] init];
				current.name = token;
				current.mutableEvents = [NSMutableArray array];
				current.mutableAttributes = [NSMutableArray array];
				current.end = length;
				[self.mutableBlocks addObject:current];
			} else if ( token.range.location == mine.name.range.location ) {
				// "if ( !Q_strcasecmp( ent->aiName, token ) )": the first of the name, which is this one
				inScript = YES;
				numEventItems = 0;
			}
			wantName = NO;
		} else if ( inScript )   {
			if ( language.kind == UDWolfScriptKindAI && [token.text caseInsensitiveCompare:@"attributes"] == NSOrderedSame ) {
				// read in all the attributes (AICast_CheckLevelAttributes)
				while ( 1 ) {
					UDConfigToken *s = UDWolfToken( r, YES );
					if ( !s || [s.text isEqualToString:@"}"] ) {    // end of attributes
						break;
					}
					for ( NSString *attribute in language.attributes ) {
						if ( [s.text caseInsensitiveCompare:attribute] == NSOrderedSame ) {
							// found a match, read in the value
							UDConfigToken *value = UDWolfToken( r, YES );
							if ( !value ) {   // end of attributes
								break;
							}
							[mine.mutableAttributes addObject:s];
							[mine.mutableAttributes addObject:value];
							break;
						}
					}
				}
				continue;
			}

			UDWolfScriptWord *eventWord = [language eventNamed:token.text];
			if ( !eventWord ) {
				[self _error:[NSString stringWithFormat:@"unknown event: %@.", token.text] reader:r at:token];
				return;
			}
			if ( numEventItems >= language.maxEvents ) {
				[self _error:[NSString stringWithFormat:@"MAX_SCRIPT_EVENTS reached (%d)", language.maxEvents] reader:r at:token];
				return;
			}

			UDWolfScriptEvent *curEvent = [[UDWolfScriptEvent alloc] init];
			curEvent.name = token;
			curEvent.word = eventWord;
			curEvent.mutableParams = [NSMutableArray array];
			curEvent.mutableActions = [NSMutableArray array];
			[mine.mutableEvents addObject:curEvent];

			// parse any event params before the start of this event's actions
			while ( 1 )
			{
				token = UDWolfToken( r, YES );
				if ( token && UDWolfIs( token, '{' ) ) {
					curEvent.open = token;
					break;
				}
				if ( !token ) {
					[self _error:@"'}' expected, end of script found." reader:r at:nil];
					return;
				}

				if ( eventWord.index == language.stateChangeEvent ) {   // statechange event, check params
					if ( token.text.length > 1 ) {
						BOOL known = NO;
						for ( NSString *state in language.states ) {
							known = known || [token.text caseInsensitiveCompare:state] == NSOrderedSame;
						}
						if ( !known ) {
							[self _error:[NSString stringWithFormat:@"unknown state type '%@'.", token.text] reader:r at:token];
							return;
						}
					}
				}

				[curEvent.mutableParams addObject:token];
			}

			// parse the actions for this event
			int numItems = 0;
			while ( 1 )
			{
				token = UDWolfToken( r, YES );
				if ( token && UDWolfIs( token, '}' ) ) {
					curEvent.close = token;
					break;
				}
				if ( !token ) {
					[self _error:@"'}' expected, end of script found." reader:r at:nil];
					return;
				}

				UDWolfScriptWord *action = [language actionNamed:token.text];
				if ( !action ) {
					[self _error:[NSString stringWithFormat:@"unknown action: %@.", token.text] reader:r at:token];
					return;
				}

				UDWolfScriptAction *item = [[UDWolfScriptAction alloc] init];
				item.name = token;
				item.word = action;
				item.mutableParams = [NSMutableArray array];
				[curEvent.mutableActions addObject:item];

				token = UDWolfToken( r, NO );
				while ( token )
				{
					[item.mutableParams addObject:token];
					token = UDWolfToken( r, NO );
				}

				numItems++;

				if ( numItems >= language.maxStackItems ) {
					// "%s(): script exceeded MAX_SCRIPT_ITEMS (%d), line %d\n"
					NSString *message = [NSString stringWithFormat:@"%@(): script exceeded MAX_SCRIPT_ITEMS (%d), line %d",
					                     language.parserName, language.maxStackItems, UD_COM_GetCurrentParseLine( &r->session )];
					[self _problem:message at:item.name.range.location error:YES];
					return;
				}
			}

			numEventItems++;
		} else    // skip this character completely
		{
			while ( 1 )
			{
				token = UDWolfToken( r, YES );
				if ( !token ) {
					[self _error:@"'}' expected, end of script found." reader:r at:nil];
					return;
				} else if ( UDWolfIs( token, '{' ) ) {
					bracketLevel++;
				} else if ( UDWolfIs( token, '}' ) ) {
					if ( !--bracketLevel ) {
						break;
					}
				}
			}
		}
	}
}

#pragma mark - Finding

- (UDWolfScriptBlock *)blockNamed:(NSString *)name {
    for (UDWolfScriptBlock *block in self.mutableBlocks) {
        if (block.read && [block.name.text caseInsensitiveCompare:name] == NSOrderedSame) return block;
    }
    return nil;
}

- (UDWolfScriptEvent *)eventOfBlock:(UDWolfScriptBlock *)block named:(NSString *)eventName params:(NSString *)params {
    for (UDWolfScriptEvent *event in block.events) {
        if ([event.word.name caseInsensitiveCompare:eventName] != NSOrderedSame) continue;
        NSString *own = event.paramsText;
        if (own.length == 0 || [own caseInsensitiveCompare:params] == NSOrderedSame) return event;
    }
    return nil;
}

- (UDWolfScriptBlock *)blockAt:(NSUInteger)location {
    for (UDWolfScriptBlock *block in self.mutableBlocks) {
        if (NSLocationInRange(location, block.range) || location == NSMaxRange(block.range)) return block;
    }
    return nil;
}

- (UDWolfScriptEvent *)eventAt:(NSUInteger)location {
    for (UDWolfScriptEvent *event in [self blockAt:location].events) {
        if (NSLocationInRange(location, event.range) || location == NSMaxRange(event.range)) return event;
    }
    return nil;
}

- (UDWolfScriptAction *)actionAt:(NSUInteger)location {
    for (UDWolfScriptAction *action in [self eventAt:location].actions) {
        if (NSLocationInRange(location, action.range) || location == NSMaxRange(action.range)) return action;
    }
    return nil;
}

@end

#pragma mark - A place in the text

@interface UDWolfScriptPlace ()
@property (nonatomic, readwrite) NSInteger depth;
@property (nonatomic, readwrite) BOOL inStringOrComment;
@property (nonatomic, readwrite) NSMutableArray<NSString *> *mutableLineWords;
@property (nonatomic, readwrite, copy) NSString *opener;
@property (nonatomic, readwrite, copy, nullable) NSString *word;
@property (nonatomic, readwrite) NSRange wordRange;
@end

/// The next token, its line break before it noted (as the parser's reading
/// of an action's params sees one: COM_ParseExt without line breaks gives
/// none); nil at the end. A quoted string's text is without its quotes.
static UDConfigToken *UDWolfPlaceToken(UDWolfReader *reader, BOOL *lineBreak) {
    char token[UD_MAX_TOKEN_CHARS];
    *lineBreak = NO;
    UD_COM_ParseExtIn(&reader->session, &reader->p, NO, token);
    if (reader->session.tokenStart == NULL) {
        if (reader->p == NULL) return nil;
        *lineBreak = YES;
        UD_COM_ParseExtIn(&reader->session, &reader->p, YES, token);
        if (reader->session.tokenStart == NULL) return nil;
    }
    NSUInteger start = (NSUInteger)(reader->session.tokenStart - reader->base);
    NSUInteger end = reader->p ? MIN((NSUInteger)(reader->p - reader->base), reader->length) : reader->length;
    NSString *text = [[NSString alloc] initWithCString:token encoding:NSISOLatin1StringEncoding] ?: @"";
    return [[UDConfigToken alloc] initWithText:text range:NSMakeRange(start, end - start)];
}

/// Whether @a token (of @a bytes) is a quoted string, and closed.
static BOOL UDWolfIsString(UDConfigToken *token, const char *bytes) {
    return bytes[token.range.location] == '"';
}

static BOOL UDWolfIsClosedString(UDConfigToken *token, const char *bytes) {
    return token.range.length >= 2 && bytes[NSMaxRange(token.range) - 1] == '"';
}

@implementation UDWolfScriptPlace

+ (instancetype)placeAt:(NSUInteger)location inText:(NSData *)text {
    location = MIN(location, text.length);
    UDWolfScriptPlace *place = [[self alloc] init];
    [place readWordAt:location inText:text];
    [place readWordsBefore:location inText:text];
    return place;
}

+ (instancetype)placeOfWordAt:(NSUInteger)location inText:(NSData *)text {
    location = MIN(location, text.length);
    UDWolfScriptPlace *place = [[self alloc] init];
    [place readWordAt:location inText:text];
    [place readWordsBefore:place.word ? place.wordRange.location : location inText:text];
    return place;
}

/// The words before byte @a location: its depth, its line's words, its
/// opener, whether it is in a string or a comment.
- (void)readWordsBefore:(NSUInteger)location inText:(NSData *)text {
    UDWolfScriptPlace *place = self;
    place.mutableLineWords = [NSMutableArray array];
    place.opener = @"";

    // the words before it: the text up to it, and a letter of ours there,
    // so a word it is in (or touches) goes on to it, a string or a comment
    // it is in is left open, and a word it starts begins with the letter
    NSMutableData *before = [[text subdataWithRange:NSMakeRange(0, location)] mutableCopy];
    [before appendBytes:"x" length:1];
    NSData *bytes = UDConfigTextBytes(before);
    UDWolfReader reader = { .p = bytes.bytes, .base = bytes.bytes, .length = before.length };
    UD_COM_BeginParseSession(&reader.session);
    NSMutableArray<NSString *> *openers = [NSMutableArray array];
    NSString *statement = @"";      // the first word of the last line with words, at this depth
    while (1) {
        BOOL lineBreak = NO;
        UDConfigToken *token = UDWolfPlaceToken(&reader, &lineBreak);
        if (token == nil) {
            place.inStringOrComment = reader.session.endedInComment;
            break;
        }
        if (lineBreak) [place.mutableLineWords removeAllObjects];
        if (token.range.location >= location) break;       // the letter: what it starts
        if (UDWolfIsString(token, bytes.bytes)) {
            if (NSMaxRange(token.range) >= before.length || !UDWolfIsClosedString(token, bytes.bytes)) {
                place.inStringOrComment = YES;
                break;
            }
        } else if (NSMaxRange(token.range) >= before.length) {
            break;                                          // the word it is in
        }
        if (UDWolfIs(token, '{')) {
            [openers addObject:statement];
            statement = @"";
            place.depth++;
            [place.mutableLineWords removeAllObjects];
        } else if (UDWolfIs(token, '}')) {
            if (openers.count > 0) [openers removeLastObject];
            if (place.depth > 0) place.depth--;
            statement = @"";
            [place.mutableLineWords removeAllObjects];
        } else {
            if (place.mutableLineWords.count == 0) statement = token.text;
            [place.mutableLineWords addObject:token.text];
        }
    }
    place.opener = openers.lastObject ?: @"";
}

/// The token byte @a location is in or touches, in the whole text.
- (void)readWordAt:(NSUInteger)location inText:(NSData *)text {
    UDWolfScriptPlace *place = self;
    NSData *all = UDConfigTextBytes(text);
    UDWolfReader whole = { .p = all.bytes, .base = all.bytes, .length = text.length };
    UD_COM_BeginParseSession(&whole.session);
    place.wordRange = NSMakeRange(location, 0);
    while (1) {
        UDConfigToken *token = UDWolfToken(&whole, YES);
        if (token == nil && whole.p != NULL && whole.session.tokenStart != NULL) {
            // an empty string: a token too
            NSUInteger start = (NSUInteger)(whole.session.tokenStart - whole.base);
            token = [[UDConfigToken alloc] initWithText:@"" range:NSMakeRange(start, (NSUInteger)(whole.p - whole.base) - start)];
        }
        if (token == nil || token.range.location > location) break;
        if (NSMaxRange(token.range) >= location) {
            place.word = token.text;
            place.wordRange = token.range;
            break;
        }
    }
}

- (NSArray<NSString *> *)lineWords {
    return self.mutableLineWords;
}

- (BOOL)isInAttributes {
    return self.depth == 2 && [self.opener caseInsensitiveCompare:@"attributes"] == NSOrderedSame;
}

- (BOOL)isAtAttributeName {
    return self.isInAttributes && self.mutableLineWords.count % 2 == 0;
}

- (BOOL)isInTrigger {
    return self.depth == 2 && self.mutableLineWords.count > 0
        && [self.mutableLineWords[0] caseInsensitiveCompare:@"trigger"] == NSOrderedSame;
}

- (UDWolfScriptWord *)actionIn:(UDWolfScriptLanguage *)language {
    if (self.inStringOrComment || self.depth != 2 || self.mutableLineWords.count == 0 || self.isInAttributes) return nil;
    return [language actionNamed:self.mutableLineWords[0]];
}

- (NSArray<NSString *> *)paramTokens {
    if (self.mutableLineWords.count == 0) return @[];
    return [self.mutableLineWords subarrayWithRange:NSMakeRange(1, self.mutableLineWords.count - 1)];
}

- (UDWolfScriptParam *)paramOfWordIn:(UDWolfScriptLanguage *)language {
    UDWolfScriptWord *action = [self actionIn:language];
    if (action == nil || self.word == nil) return nil;
    NSArray *params = [action paramsOfTokens:[self.paramTokens arrayByAddingObject:self.word]];
    UDWolfScriptParam *param = params.lastObject;
    return param == (id)[NSNull null] ? nil : param;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"depth %ld, %@ after %@%@", (long)self.depth, self.opener, self.lineWords,
            self.inStringOrComment ? @" (in a string or comment)" : @""];
}

@end
