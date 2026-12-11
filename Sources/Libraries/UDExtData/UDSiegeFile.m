/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDSiegeFile.m — the siege files as Jedi Academy's multiplayer reads them
 * (OpenJK's codemp/game/bg_saga.c, g_saga.c, codemp/cgame/cg_saga.c):
 * BG_SiegeGetValueGroup and BG_SiegeGetPairedValue ported, over a buffer
 * that knows where in the file each of its bytes is, and the lookups of
 * BG_SiegeParseClassFile, BG_SiegeParseTeamFile and InitSiegeMode.
 */

#import "UDSiegeFile.h"
#import "UDExtFileReading.h"
#import "UDExtTables.h"
#include <stdlib.h>
#include <string.h>

#define SIEGECHAR_TAB 9
#define MAX_SIEGE_CLASSES 128

#pragma mark - The buffer

/// What the game scans: its bytes (a 0 after them) and where in the file
/// each one is (a group's text has its tabs made spaces, its braces gone).
@interface UDSiegeBuffer : NSObject {
@public
    char *s;
    NSUInteger *at;
    NSUInteger length;
}
@end

@implementation UDSiegeBuffer

- (instancetype)initWithLength:(NSUInteger)count {
    self = [super init];
    if (self) {
        s = calloc(count + 1, 1);
        at = calloc(count + 1, sizeof(NSUInteger));
        length = count;
    }
    return self;
}

- (void)dealloc {
    free(s);
    free(at);
}

@end

/// What the scans say, and whether the game has stopped (Com_Error).
@interface UDSiegeScan : NSObject
@property (nonatomic) NSMutableArray<UDConfigProblem *> *problems;
@property (nonatomic) BOOL dropped;
@property (nonatomic) NSUInteger end;
@end

@implementation UDSiegeScan

- (instancetype)init {
    self = [super init];
    if (self) _problems = [NSMutableArray array];
    return self;
}

/// Com_Error( ERR_DROP, ... ): the game stops.
- (void)drop:(NSString *)message at:(NSUInteger)location {
    if (self.dropped) return;
    self.dropped = YES;
    [self.problems addObject:[[UDConfigProblem alloc] initWithMessage:message location:location error:YES]];
}

/// Com_Printf.
- (void)print:(NSString *)message at:(NSUInteger)location {
    NSString *plain = [message stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet];
    [self.problems addObject:[[UDConfigProblem alloc] initWithMessage:plain location:location
                                                                error:[plain hasPrefix:@"ERROR"]]];
}

@end

/// Where in the file @a buf's byte @a i is (its end's for its 0).
static NSUInteger UDS_At(UDSiegeBuffer *buf, NSUInteger i) {
    return buf->at[MIN(i, buf->length)];
}

static NSString *UDS_String(const char *s) {
    return [[NSString alloc] initWithCString:s encoding:NSISOLatin1StringEncoding] ?: @"";
}

/// BG_SiegeStripTabs, on what is copied.
static UDSiegeBuffer *UDS_Copy(UDSiegeBuffer *buf, NSUInteger from, NSUInteger to, BOOL stripTabs) {
    UDSiegeBuffer *out = [[UDSiegeBuffer alloc] initWithLength:to - from];
    for (NSUInteger i = from, j = 0; i < to; i++, j++) {
        out->s[j] = stripTabs && buf->s[i] == SIEGECHAR_TAB ? ' ' : buf->s[i];
        out->at[j] = buf->at[i];
    }
    out->at[to - from] = UDS_At(buf, to);
    return out;
}

/// Where a group BG_SiegeGetValueGroup found is.
typedef struct {
    NSUInteger nameStart, nameEnd, open, close;
} UDSiegeFound;

#pragma mark - BG_SiegeGetValueGroup, BG_SiegeGetPairedValue

/// BG_SiegeGetValueGroup: the group named @a group in @a buffer, its text
/// in @a outbuf (the braces about it gone, tabs made spaces).
static int UDS_GetValueGroup(UDSiegeScan *cx, UDSiegeBuffer *buffer, const char *group, UDSiegeBuffer *_Nullable __strong *_Nullable outbuf, UDSiegeFound *found) {
	const char *buf = buffer->s;
	NSUInteger i = 0;
	NSUInteger j;
	char checkGroup[4096];
	BOOL isGroup;
	int parseGroups = 0;
	NSString *groupName = UDS_String(group);

	if (cx.dropped) return 0;
	while (buf[i])
	{
		if (buf[i] != ' ' && buf[i] != '{' && buf[i] != '}' && buf[i] != '\n' && buf[i] != '\r' && buf[i] != SIEGECHAR_TAB)
		{ //we're on a valid character
			if (buf[i] == '/' &&
				buf[i+1] == '/')
			{ //this is a comment, so skip over it
				while (buf[i] && buf[i] != '\n' && buf[i] != '\r' && buf[i] != SIEGECHAR_TAB)
				{
					i++;
				}
			}
			else
			{ //parse to the next space/endline/eos and check this value against our group value.
				j = 0;
				NSUInteger nameStart = i;

				while (buf[i] != ' ' && buf[i] != '\n' && buf[i] != '\r' && buf[i] != SIEGECHAR_TAB && buf[i] != '{' && buf[i])
				{
					if (buf[i] == '/' && buf[i+1] == '/')
					{ //hit a comment, break out.
						break;
					}

					if (j < sizeof(checkGroup) - 1) checkGroup[j] = buf[i];
					j++;
					i++;
				}
				checkGroup[MIN(j, sizeof(checkGroup) - 1)] = 0;
				NSUInteger nameEnd = i;

				//Make sure this is a group as opposed to a globally defined value.
				if (buf[i] == '/' && buf[i+1] == '/')
				{ //stopped on a comment, so first parse to the end of it.
					while (buf[i] && buf[i] != '\n' && buf[i] != '\r')
					{
						i++;
					}
					while (buf[i] == '\n' || buf[i] == '\r')
					{
						i++;
					}
				}

				if (!buf[i])
				{
					[cx drop:[NSString stringWithFormat:@"Unexpected EOF while looking for group '%@'", groupName] at:UDS_At(buffer, i)];
					return 0;
				}

				isGroup = NO;

				while ( buf[i] && (buf[i] == ' ' || buf[i] == SIEGECHAR_TAB || buf[i] == '\n' || buf[i] == '\r') )
				{ //parse to the next valid character
					i++;
				}

				if (buf[i] == '{')
				{ //if the next valid character is an opening bracket, then this is indeed a group
					isGroup = YES;
				}

				//Is this the one we want?
				if (isGroup && UDX_Same(checkGroup, group))
				{ //guess so. Parse until we hit the { indicating the beginning of the group.
					while (buf[i] != '{' && buf[i])
					{
						i++;
					}

					if (buf[i])
					{ //We're at the start of the group now, so parse to the closing bracket.
						NSUInteger open = i;
						parseGroups = 0;

						while ((buf[i] != '}' || parseGroups) && buf[i])
						{
							if (buf[i] == '{')
							{ //increment for the opening bracket.
								parseGroups++;
							}
							else if (buf[i] == '}')
							{ //decrement for the closing bracket
								parseGroups--;
							}

							if (parseGroups < 0)
							{ //Syntax error, I guess.
								[cx drop:[NSString stringWithFormat:@"Found a closing bracket without an opening bracket while looking for group '%@'", groupName] at:UDS_At(buffer, i)];
								return 0;
							}

							if (buf[i] == '}' && !parseGroups)
							{ //Alright, we can break out now.
								break;
							}

							i++;
						}

						//Verify that we ended up on the closing bracket.
						if (buf[i] != '}')
						{
							[cx drop:[NSString stringWithFormat:@"Group '%@' is missing a closing bracket", groupName] at:UDS_At(buffer, open)];
							return 0;
						}

						//Strip the tabs so we're friendly for value parsing.
						if (outbuf) *outbuf = UDS_Copy(buffer, open + 1, i, YES);
						if (found) *found = (UDSiegeFound){ UDS_At(buffer, nameStart), UDS_At(buffer, nameEnd), UDS_At(buffer, open), UDS_At(buffer, i) };

						return 1; //we got it, so return 1.
					}
					else
					{
						[cx drop:[NSString stringWithFormat:@"Error parsing group in file, unexpected EOF before opening bracket while looking for group '%@'", groupName] at:UDS_At(buffer, i)];
						return 0;
					}
				}
				else if (!isGroup)
				{ //if it wasn't a group, parse to the end of the line
					while (buf[i] && buf[i] != '\n' && buf[i] != '\r')
					{
						i++;
					}
				}
				else
				{ //this was a group but we not the one we wanted to find, so parse by it.
					parseGroups = 0;

					while (buf[i] && (buf[i] != '}' || parseGroups))
					{
						if (buf[i] == '{')
						{
							parseGroups++;
						}
						else if (buf[i] == '}')
						{
							parseGroups--;
						}

						if (parseGroups < 0)
						{ //Syntax error, I guess.
							[cx drop:[NSString stringWithFormat:@"Found a closing bracket without an opening bracket while looking for group '%@'", groupName] at:UDS_At(buffer, i)];
							return 0;
						}

						if (buf[i] == '}' && !parseGroups)
						{ //Alright, we can break out now.
							break;
						}

						i++;
					}

					if (buf[i] != '}')
					{
						[cx drop:[NSString stringWithFormat:@"Found an opening bracket without a matching closing bracket while looking for group '%@'", groupName] at:UDS_At(buffer, i)];
						return 0;
					}

					i++;
				}
			}
		}
		else if (buf[i] == '{')
		{ //we're in a group that isn't the one we want, so parse to the end.
			parseGroups = 0;

			while (buf[i] && (buf[i] != '}' || parseGroups))
			{
				if (buf[i] == '{')
				{
					parseGroups++;
				}
				else if (buf[i] == '}')
				{
					parseGroups--;
				}

				if (parseGroups < 0)
				{ //Syntax error, I guess.
					[cx drop:[NSString stringWithFormat:@"Found a closing bracket without an opening bracket while looking for group '%@'", groupName] at:UDS_At(buffer, i)];
					return 0;
				}

				if (buf[i] == '}' && !parseGroups)
				{ //Alright, we can break out now.
					break;
				}

				i++;
			}

			if (buf[i] != '}')
			{
				[cx drop:[NSString stringWithFormat:@"Found an opening bracket without a matching closing bracket while looking for group '%@'", groupName] at:UDS_At(buffer, i)];
				return 0;
			}
		}

		if (!buf[i])
		{
			break;
		}
		i++;
	}

	return 0; //guess we never found it.
}

/// Where a pair BG_SiegeGetPairedValue found, or passed over, is: its key,
/// and its value (from its quote, where it has one, to after the other).
typedef struct {
    NSUInteger keyStart, keyEnd;
    NSUInteger valueStart, valueEnd;
    BOOL hasValue;
} UDSiegeFoundPair;

/// The value after a key at @a i, as BG_SiegeGetPairedValue reads the one it
/// wants: into @a outbuf (its quotes gone), where it is in @a pair; NO where
/// the game stops (with @a cx, where it is given).
static BOOL UDS_ReadValue(UDSiegeScan *_Nullable cx, UDSiegeBuffer *buffer, NSUInteger i, const char *key,
                          char *outbuf, size_t size, UDSiegeFoundPair *pair) {
	const char *buf = buffer->s;
	NSUInteger j;
	NSString *keyName = UDS_String(key);

	while ((buf[i] == ' ' || buf[i] == '\n' || buf[i] == '\r' || buf[i] == SIEGECHAR_TAB) && buf[i])
	{
		i++;
	}

	if (buf[i])
	{ //We're at the start of the value now.
		BOOL parseToQuote = NO;
		pair->valueStart = UDS_At(buffer, i);
		pair->hasValue = YES;

		if (buf[i] == '\"')
		{ //if the value is in quotes, then stop at the next quote instead of ' '
			i++;
			parseToQuote = YES;
		}

		j = 0;
		while ( ((!parseToQuote && buf[i] != ' ' && buf[i] != '\n' && buf[i] != '\r') || (parseToQuote && buf[i] != '\"')) )
		{
			if (buf[i] == '/' &&
				buf[i+1] == '/')
			{ //hit a comment after the value? This isn't an ideal way to be writing things, but we'll support it anyway.
				break;
			}
			if (j < size - 1) outbuf[j] = buf[i];
			j++;
			i++;

			if (!buf[i])
			{
				outbuf[MIN(j, size - 1)] = 0;
				pair->valueEnd = UDS_At(buffer, i);
				if (parseToQuote)
				{
					[cx drop:[NSString stringWithFormat:@"Unexpected EOF while looking for endquote, error finding paired value for '%@'", keyName] at:pair->valueStart];
				}
				else
				{
					[cx drop:[NSString stringWithFormat:@"Unexpected EOF while looking for space or endline, error finding paired value for '%@'", keyName] at:pair->valueStart];
				}
				return NO;
			}
		}
		outbuf[MIN(j, size - 1)] = 0;
		pair->valueEnd = UDS_At(buffer, parseToQuote && buf[i] == '\"' ? i + 1 : i);

		return YES; //we got it, so return 1.
	}
	else
	{
		outbuf[0] = 0;
		[cx drop:[NSString stringWithFormat:@"Error parsing file, unexpected EOF while looking for valud '%@'", keyName] at:UDS_At(buffer, i)];
		return NO;
	}
}

/// What BG_SiegeGetPairedValue does, passing over a key or finding it.
@protocol UDSiegePairVisitor <NSObject>
/// A key followed by a group: its name, and the group from its '{' to its
/// '}' (@a close: NSNotFound where it has none).
- (void)group:(NSRange)name open:(NSUInteger)open close:(NSUInteger)close in:(UDSiegeBuffer *)buffer;
/// A key not followed by a group, its value starting after @a i.
- (BOOL)key:(const char *)key range:(NSRange)range valueAfter:(NSUInteger)i in:(UDSiegeBuffer *)buffer;
@end

/// BG_SiegeGetPairedValue's scan of @a buffer, each key it comes on told to
/// @a visitor (which says whether it is the one wanted: the scan ends).
static void UDS_ScanPairs(UDSiegeScan *cx, UDSiegeBuffer *buffer, const char *key, id<UDSiegePairVisitor> visitor) {
	const char *buf = buffer->s;
	NSUInteger i = 0;
	NSUInteger j;
	NSUInteger k;
	char checkKey[4096];

	while (buf[i])
	{
		if (buf[i] != ' ' && buf[i] != '{' && buf[i] != '}' && buf[i] != '\n' && buf[i] != '\r')
		{ //we're on a valid character
			if (buf[i] == '/' &&
				buf[i+1] == '/')
			{ //this is a comment, so skip over it
				while (buf[i] && buf[i] != '\n' && buf[i] != '\r')
				{
					i++;
				}
			}
			else
			{ //parse to the next space/endline/eos and check this value against our key value.
				j = 0;
				NSUInteger keyStart = i;

				while (buf[i] != ' ' && buf[i] != '\n' && buf[i] != '\r' && buf[i] != SIEGECHAR_TAB && buf[i])
				{
					if (buf[i] == '/' && buf[i+1] == '/')
					{ //hit a comment, break out.
						break;
					}

					if (j < sizeof(checkKey) - 1) checkKey[j] = buf[i];
					j++;
					i++;
				}
				checkKey[MIN(j, sizeof(checkKey) - 1)] = 0;
				NSRange keyRange = NSMakeRange(keyStart, i - keyStart);

				k = i;

				while (buf[k] && (buf[k] == ' ' || buf[k] == '\n' || buf[k] == '\r'))
				{
					k++;
				}

				if (buf[k] == '{')
				{ //this is not the start of a value but rather of a group. We don't want to look in subgroups so skip over the whole thing.
					int openB = 0;

					while (buf[i] && (buf[i] != '}' || openB))
					{
						if (buf[i] == '{')
						{
							openB++;
						}
						else if (buf[i] == '}')
						{
							openB--;
						}

						if (openB < 0)
						{
							[cx drop:[NSString stringWithFormat:@"Unexpected closing bracket (too many) while parsing to end of group '%s'", checkKey] at:UDS_At(buffer, i)];
							return;
						}

						if (buf[i] == '}' && !openB)
						{ //this is the end of the group
							break;
						}
						i++;
					}

					[visitor group:keyRange open:k close:buf[i] == '}' ? i : NSNotFound in:buffer];
					if (buf[i] == '}')
					{
						i++;
					}
				}
				else
				{
					//Is this the one we want?
					if (buf[i] != '/' || buf[i+1] != '/')
					{ //make sure we didn't stop on a comment, if we did then this is considered an error in the file.
						if ([visitor key:checkKey range:keyRange valueAfter:i in:buffer])
						{
							return;
						}
						else
						{ //if that wasn't the desired key, then make sure we parse to the end of the line, so we don't mistake a value for a key
							while (buf[i] && buf[i] != '\n')
							{
								i++;
							}
						}
					}
					else if (key)
					{
						[cx drop:[NSString stringWithFormat:@"Error parsing file, found comment, expected value for '%s'", key] at:UDS_At(buffer, i)];
						return;
					}
				}
			}
		}

		if (!buf[i])
		{
			break;
		}
		i++;
	}
}

/// BG_SiegeGetPairedValue's: the one key wanted.
@interface UDSiegeLookup : NSObject <UDSiegePairVisitor>
@property (nonatomic) UDSiegeScan *scan;
@property (nonatomic) const char *wanted;
@property (nonatomic) char *outbuf;
@property (nonatomic) size_t size;
@property (nonatomic) BOOL found;
@end

@implementation UDSiegeLookup

- (void)group:(NSRange)name open:(NSUInteger)open close:(NSUInteger)close in:(UDSiegeBuffer *)buffer {
}

- (BOOL)key:(const char *)key range:(NSRange)range valueAfter:(NSUInteger)i in:(UDSiegeBuffer *)buffer {
    if (!UDX_Same(key, self.wanted)) return NO;
    UDSiegeFoundPair pair = { 0 };
    self.found = UDS_ReadValue(self.scan, buffer, i, self.wanted, self.outbuf, self.size, &pair);
    return YES;
}

@end

/// BG_SiegeGetPairedValue: @a key's value in @a buffer, into @a outbuf.
static int UDS_GetPairedValue(UDSiegeScan *cx, UDSiegeBuffer *buffer, const char *key, char *outbuf, size_t size) {
    if (cx.dropped) return 0;
    UDSiegeLookup *lookup = [[UDSiegeLookup alloc] init];
    lookup.scan = cx;
    lookup.wanted = key;
    lookup.outbuf = outbuf;
    lookup.size = size;
    UDS_ScanPairs(cx, buffer, key, lookup);
    return lookup.found && !cx.dropped;
}

#pragma mark - The model

@interface UDSiegePair ()
@property (nonatomic, readwrite) UDConfigToken *keyToken;
@property (nonatomic, readwrite, nullable) UDConfigToken *valueToken;
@property (nonatomic, readwrite, copy) NSString *value;
@property (nonatomic, readwrite, nullable) UDExtKey *key;
@end

@implementation UDSiegePair

- (NSString *)description {
    return [NSString stringWithFormat:@"%@ %@", self.keyToken.text, self.value];
}

@end

@interface UDSiegeGroup ()
@property (nonatomic, readwrite, nullable) UDConfigToken *nameToken;
@property (nonatomic, readwrite) UDSiegeRole role;
@property (nonatomic, readwrite, nullable) UDConfigToken *openToken;
@property (nonatomic, readwrite, nullable) UDConfigToken *closeToken;
@property (nonatomic, readwrite) NSArray<UDSiegePair *> *pairs;
@property (nonatomic, readwrite) NSArray<UDSiegeGroup *> *groups;
@property (nonatomic, readwrite) NSRange range;
@end

@implementation UDSiegeGroup

- (NSString *)name {
    return self.nameToken.text ?: @"";
}

- (UDSiegePair *)pairNamed:(NSString *)key {
    for (UDSiegePair *pair in self.pairs) {
        if ([pair.keyToken.text caseInsensitiveCompare:key] == NSOrderedSame) return pair;
    }
    return nil;
}

- (UDSiegeGroup *)groupNamed:(NSString *)name {
    for (UDSiegeGroup *group in self.groups) {
        if ([group.name caseInsensitiveCompare:name] == NSOrderedSame) return group;
    }
    return nil;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@ %@ %@", self.name, self.pairs, self.groups];
}

@end

/// The file's groups and pairs: every key BG_SiegeGetPairedValue passes
/// over, with the value it would read for it; the groups it passes over,
/// each as BG_SiegeGetValueGroup gives it.
@interface UDSiegeWalk : NSObject <UDSiegePairVisitor>
@property (nonatomic) NSString *text;
@property (nonatomic) NSMutableArray<UDSiegePair *> *pairs;
@property (nonatomic) NSMutableArray<UDSiegeGroup *> *groups;
/// Where the last pair's value ends: a word before it is in the value (on
/// a line after its key's), not a key.
@property (nonatomic) NSUInteger valueEnd;
@end

static UDSiegeGroup *UDS_Walk(UDSiegeBuffer *buffer, NSString *text);

static UDConfigToken *UDS_Token(NSString *text, NSUInteger start, NSUInteger end) {
    NSRange range = NSMakeRange(start, end - start);
    return [[UDConfigToken alloc] initWithText:[text substringWithRange:range] range:range];
}

@implementation UDSiegeWalk

- (void)group:(NSRange)name open:(NSUInteger)open close:(NSUInteger)close in:(UDSiegeBuffer *)buffer {
    NSUInteger end = close == NSNotFound ? buffer->length : close;
    UDSiegeGroup *group = UDS_Walk(UDS_Copy(buffer, open + 1, end, YES), self.text);
    group.nameToken = UDS_Token(self.text, UDS_At(buffer, name.location), UDS_At(buffer, NSMaxRange(name)));
    group.openToken = UDS_Token(self.text, UDS_At(buffer, open), UDS_At(buffer, open) + 1);
    if (close != NSNotFound) group.closeToken = UDS_Token(self.text, UDS_At(buffer, close), UDS_At(buffer, close) + 1);
    NSUInteger stop = close != NSNotFound ? UDS_At(buffer, close) + 1 : self.text.length;
    group.range = NSMakeRange(group.nameToken.range.location, stop - group.nameToken.range.location);
    [self.groups addObject:group];
}

- (BOOL)key:(const char *)key range:(NSRange)range valueAfter:(NSUInteger)i in:(UDSiegeBuffer *)buffer {
    if (!key[0]) return NO;   // a tab: no key
    if (UDS_At(buffer, range.location) < self.valueEnd) return NO;
    UDSiegePair *pair = [[UDSiegePair alloc] init];
    pair.keyToken = UDS_Token(self.text, UDS_At(buffer, range.location), UDS_At(buffer, NSMaxRange(range)));
    char value[4096];
    UDSiegeFoundPair found = { 0 };
    UDS_ReadValue(nil, buffer, i, key, value, sizeof(value), &found);
    pair.value = found.hasValue ? UDS_String(value) : @"";
    if (found.hasValue) pair.valueToken = UDS_Token(self.text, found.valueStart, found.valueEnd);
    if (found.hasValue) self.valueEnd = found.valueEnd;
    [self.pairs addObject:pair];
    return NO;
}

@end

static UDSiegeGroup *UDS_Walk(UDSiegeBuffer *buffer, NSString *text) {
    UDSiegeWalk *walk = [[UDSiegeWalk alloc] init];
    walk.text = text;
    walk.pairs = [NSMutableArray array];
    walk.groups = [NSMutableArray array];
    UDS_ScanPairs([[UDSiegeScan alloc] init], buffer, NULL, walk);
    UDSiegeGroup *group = [[UDSiegeGroup alloc] init];
    group.pairs = walk.pairs;
    group.groups = walk.groups;
    group.role = UDSiegeRoleOther;
    return group;
}

#pragma mark - The keys

typedef struct {
    UDSiegeKind kind;
    UDSiegeRole role;
    const char *name;
    UDExtValueKind valueKind;
    const char *summary;
} UDSiegeKeyRow;

/// The siege tables' names a list of names is of.
typedef NS_ENUM(NSInteger, UDSiegeList) {
    UDSiegeListNone, UDSiegeListWeapons, UDSiegeListForcePowers, UDSiegeListClassFlags, UDSiegeListStances,
    UDSiegeListHoldables, UDSiegeListPowerups,
};

/// The keys each lookup asks for (BG_SiegeParseClassFile,
/// BG_SiegeParseTeamFile; InitSiegeMode, CG_InitSiegeMode and the others
/// of g_saga.c, cg_saga.c, ui_main.c).
static const struct { UDSiegeKeyRow row; UDSiegeList list; } UDSiegeKeyTable[] = {
    { { UDSiegeKindClass, UDSiegeRoleFile, "description", UDExtValueString, "what the class menu says of it" } },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "name", UDExtValueString, "the class's name (a team's classN names it); without it the game stops" } },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "model", UDExtValuePlayerModel, "the model the class has" } },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "skin", UDExtValueString, "the model's skin" } },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "saber1", UDExtValueSaber, "its first saber" } },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "saber2", UDExtValueSaber, "its second saber" } },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "saberstyle", UDExtValueNameList, "its saber styles, '|' between them" }, UDSiegeListStances },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "sabercolor", UDExtValueInt, "its first saber's colour (a number)" } },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "saber2color", UDExtValueInt, "its second saber's colour (a number)" } },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "weapons", UDExtValueNameList, "its weapons, '|' between them; without it the game stops" }, UDSiegeListWeapons },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "forcepowers", UDExtValueForcePowerLevels, "its force powers, each with ',' and its level after it, '|' between them; FP_ALL, or 0" }, UDSiegeListForcePowers },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "classflags", UDExtValueNameList, "its flags, '|' between them" }, UDSiegeListClassFlags },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "maxhealth", UDExtValueInt, "its most health (100 without it)" } },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "starthealth", UDExtValueInt, "the health it starts with (maxhealth without it)" } },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "maxarmor", UDExtValueInt, "its most armour" } },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "startarmor", UDExtValueInt, "the armour it starts with" } },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "speed", UDExtValueFloat, "its speed, times a player's (1 without it)" } },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "uishader", UDExtValueShader, "its picture in the class menu; without it the game stops" } },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "class_shader", UDExtValueShader, "its icon; its name's end says its kind (infantry, vanguard, support, jedi_general, demolitionist, heavy_weapons)" } },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "holdables", UDExtValueNameList, "the items it holds, '|' between them" }, UDSiegeListHoldables },
    { { UDSiegeKindClass, UDSiegeRoleClassInfo, "powerups", UDExtValueNameList, "its powerups, '|' between them" }, UDSiegeListPowerups },
    { { UDSiegeKindTeam, UDSiegeRoleFile, "name", UDExtValueString, "the team's name (a map's team's UseTeam names it); without it the game stops" } },
    { { UDSiegeKindTeam, UDSiegeRoleFile, "FriendlyShader", UDExtValueShader, "what is drawn over a team mate" } },
    { { UDSiegeKindTeam, UDSiegeRoleTeamClasses, "class", UDExtValueSiegeClass, "class1, class2 …: a class of the team, by its name (from 1, to the first missing)" } },
    { { UDSiegeKindMap, UDSiegeRoleFile, "preround_state", UDExtValueInt, "whether players wait in the game (not spectating) before the round" } },
    { { UDSiegeKindMap, UDSiegeRoleFile, "mapgraphic", UDExtValueShader, "the map's picture" } },
    { { UDSiegeKindMap, UDSiegeRoleFile, "missionname", UDExtValueString, "the mission's name" } },
    { { UDSiegeKindMap, UDSiegeRoleFile, "roundbegin_target", UDExtValueString, "what is used when the round begins (a targetname)" } },
    { { UDSiegeKindMap, UDSiegeRoleMapTeams, "team1", UDExtValueString, "the first team: a group of this file" } },
    { { UDSiegeKindMap, UDSiegeRoleMapTeams, "team2", UDExtValueString, "the second team: a group of this file" } },
    { { UDSiegeKindMap, UDSiegeRoleMapTeam, "UseTeam", UDExtValueSiegeTeam, "the team's classes: a team file's name" } },
    { { UDSiegeKindMap, UDSiegeRoleMapTeam, "TeamIcon", UDExtValueShader, "the team's icon" } },
    { { UDSiegeKindMap, UDSiegeRoleMapTeam, "FriendlyShader", UDExtValueShader, "what is drawn over a team mate" } },
    { { UDSiegeKindMap, UDSiegeRoleMapTeam, "RequiredObjectives", UDExtValueInt, "how many objectives win the round" } },
    { { UDSiegeKindMap, UDSiegeRoleMapTeam, "Timed", UDExtValueInt, "the seconds the team holds out for (one team only)" } },
    { { UDSiegeKindMap, UDSiegeRoleMapTeam, "attackers", UDExtValueInt, "whether the team attacks" } },
    { { UDSiegeKindMap, UDSiegeRoleMapTeam, "roundover_target", UDExtValueString, "what is used when the team wins the round (a targetname)" } },
    { { UDSiegeKindMap, UDSiegeRoleMapTeam, "wonround", UDExtValueString, "what the team is told when it wins the round" } },
    { { UDSiegeKindMap, UDSiegeRoleMapTeam, "lostround", UDExtValueString, "what the team is told when it loses the round" } },
    { { UDSiegeKindMap, UDSiegeRoleMapTeam, "roundover_sound_wewon", UDExtValueSound, "what the team hears when it wins the round" } },
    { { UDSiegeKindMap, UDSiegeRoleMapTeam, "roundover_sound_welost", UDExtValueSound, "what the team hears when it loses the round" } },
    { { UDSiegeKindMap, UDSiegeRoleMapTeam, "briefing", UDExtValueString, "the team's briefing" } },
    { { UDSiegeKindMap, UDSiegeRoleObjective, "goalname", UDExtValueString, "the objective's name" } },
    { { UDSiegeKindMap, UDSiegeRoleObjective, "objdesc", UDExtValueString, "what the objective is" } },
    { { UDSiegeKindMap, UDSiegeRoleObjective, "objgfx", UDExtValueShader, "the objective's picture" } },
    { { UDSiegeKindMap, UDSiegeRoleObjective, "mapicon", UDExtValueShader, "its icon on the map" } },
    { { UDSiegeKindMap, UDSiegeRoleObjective, "litmapicon", UDExtValueShader, "its icon on the map, lit" } },
    { { UDSiegeKindMap, UDSiegeRoleObjective, "donemapicon", UDExtValueShader, "its icon on the map, done" } },
    { { UDSiegeKindMap, UDSiegeRoleObjective, "mappos", UDExtValueString, "where its icon is on the map" } },
    { { UDSiegeKindMap, UDSiegeRoleObjective, "final", UDExtValueInt, "whether it ends the round" } },
    { { UDSiegeKindMap, UDSiegeRoleObjective, "target", UDExtValueString, "what is used when it is done (a targetname)" } },
    { { UDSiegeKindMap, UDSiegeRoleObjective, "message_team1", UDExtValueString, "what the first team is told when it is done" } },
    { { UDSiegeKindMap, UDSiegeRoleObjective, "message_team2", UDExtValueString, "what the second team is told when it is done" } },
    { { UDSiegeKindMap, UDSiegeRoleObjective, "sound_team1", UDExtValueSound, "what the first team hears when it is done" } },
    { { UDSiegeKindMap, UDSiegeRoleObjective, "sound_team2", UDExtValueSound, "what the second team hears when it is done" } },
};

static NSArray<NSString *> *_Nullable UDS_ListNames(UDSiegeList list) {
    switch (list) {
        case UDSiegeListNone: return nil;
        case UDSiegeListWeapons: return UDExtNamesOfValueKind(UDExtValueWeapon, UDExtGameMultiplayer);
        case UDSiegeListForcePowers: return UDExtNamesOfValueKind(UDExtValueForcePower, UDExtGameMultiplayer);
        case UDSiegeListClassFlags: return UDExtSiegeTableNames(UDExtSiegeTableClassFlags);
        case UDSiegeListStances: return UDExtSiegeTableNames(UDExtSiegeTableStances);
        case UDSiegeListHoldables: return UDExtSiegeTableNames(UDExtSiegeTableHoldables);
        case UDSiegeListPowerups: return UDExtSiegeTableNames(UDExtSiegeTablePowerups);
    }
    return nil;
}

/// Whether @a name is @a prefix and a number from 1 (class1, Objective2 …).
static BOOL UDS_Numbered(NSString *name, NSString *prefix) {
    if (name.length <= prefix.length || ![name.lowercaseString hasPrefix:prefix.lowercaseString]) return NO;
    NSString *number = [name substringFromIndex:prefix.length];
    return [number rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound
        && number.intValue >= 1;
}

#pragma mark - The file

@implementation UDSiegeFile

+ (UDSiegeKind)kindOfPath:(NSString *)path {
    NSString *lower = path.lowercaseString;
    NSString *extension = lower.pathExtension;
    NSString *folder = lower.stringByDeletingLastPathComponent;
    if ([extension isEqualToString:@"scl"] && [folder hasSuffix:@"siege/classes"]) return UDSiegeKindClass;
    if ([extension isEqualToString:@"team"] && [folder hasSuffix:@"siege/teams"]) return UDSiegeKindTeam;
    // maps/<mapname>.siege, the map's name with its folders (mp/siege_hoth)
    if ([extension isEqualToString:@"siege"] && ([lower hasPrefix:@"maps/"] || [lower containsString:@"/maps/"])) return UDSiegeKindMap;
    return UDSiegeKindNone;
}

+ (NSArray<UDExtKey *> *)keysOfRole:(UDSiegeRole)role kind:(UDSiegeKind)kind {
    NSMutableArray<UDExtKey *> *keys = [NSMutableArray array];
    for (size_t i = 0; i < sizeof(UDSiegeKeyTable) / sizeof(UDSiegeKeyTable[0]); i++) {
        const UDSiegeKeyRow *row = &UDSiegeKeyTable[i].row;
        if (row->kind != kind || row->role != role) continue;
        [keys addObject:UDExtMakeKey(@(row->name), @[@(row->valueKind)], @(row->summary), UDExtGameMultiplayer,
                                     UDS_ListNames(UDSiegeKeyTable[i].list))];
    }
    return keys;
}

/// The key @a name is in a group of @a role, nil for none.
+ (nullable UDExtKey *)_keyNamed:(NSString *)name role:(UDSiegeRole)role kind:(UDSiegeKind)kind {
    for (UDExtKey *key in [self keysOfRole:role kind:kind]) {
        if ([key.name caseInsensitiveCompare:name] == NSOrderedSame) return key;
        if (role == UDSiegeRoleTeamClasses && UDS_Numbered(name, key.name)) return key;
    }
    return nil;
}

+ (instancetype)fileOfText:(NSData *)text kind:(UDSiegeKind)kind name:(NSString *)name {
    UDSiegeFile *file = [[self alloc] init];
    file->_kind = kind;
    file->_name = [name copy];
    file->_text = [text copy];
    [file _readText];
    return file;
}

/// The whole text as the game has it.
- (UDSiegeBuffer *)_buffer {
    NSUInteger length = self.text.length;
    UDSiegeBuffer *buffer = [[UDSiegeBuffer alloc] initWithLength:length];
    memcpy(buffer->s, self.text.bytes, length);
    for (NSUInteger i = 0; i <= length; i++) buffer->at[i] = i;
    // what the game reads ends at a 0 in it
    buffer->length = strlen(buffer->s);
    return buffer;
}

- (void)_readText {
    NSString *text = [[NSString alloc] initWithData:self.text encoding:NSISOLatin1StringEncoding] ?: @"";
    UDSiegeBuffer *buffer = [self _buffer];
    _file = UDS_Walk(buffer, text);
    _file.role = UDSiegeRoleFile;
    _file.range = NSMakeRange(0, self.text.length);
    UDSiegeScan *scan = [[UDSiegeScan alloc] init];
    NSUInteger limit = self.kind == UDSiegeKindClass ? 4096 : self.kind == UDSiegeKindTeam ? 2048 : 16384;
    _read = self.text.length < limit;
    if (_read) {
        switch (self.kind) {
            case UDSiegeKindClass: [self _readClass:buffer scan:scan]; break;
            case UDSiegeKindTeam: [self _readTeam:buffer scan:scan]; break;
            case UDSiegeKindMap: [self _readMap:buffer scan:scan]; break;
            case UDSiegeKindNone: break;
        }
    }
    _problems = scan.problems;
    [self _giveRoles];
}

/// Each group's role, each pair's key.
- (void)_giveRoles {
    NSString *team1 = nil, *team2 = nil;
    for (UDSiegeGroup *group in self.file.groups) {
        if (self.kind == UDSiegeKindClass && [group.name caseInsensitiveCompare:@"ClassInfo"] == NSOrderedSame) {
            group.role = UDSiegeRoleClassInfo;
        } else if (self.kind == UDSiegeKindTeam && [group.name caseInsensitiveCompare:@"Classes"] == NSOrderedSame) {
            group.role = UDSiegeRoleTeamClasses;
        } else if (self.kind == UDSiegeKindMap && [group.name caseInsensitiveCompare:@"Teams"] == NSOrderedSame) {
            group.role = UDSiegeRoleMapTeams;
            team1 = team1 ?: [group pairNamed:@"team1"].value;
            team2 = team2 ?: [group pairNamed:@"team2"].value;
        }
    }
    for (UDSiegeGroup *group in self.file.groups) {
        if (self.kind == UDSiegeKindMap && group.role == UDSiegeRoleOther
            && ((team1.length && [group.name caseInsensitiveCompare:team1] == NSOrderedSame)
                || (team2.length && [group.name caseInsensitiveCompare:team2] == NSOrderedSame))) {
            group.role = UDSiegeRoleMapTeam;
            for (UDSiegeGroup *objective in group.groups) {
                if (UDS_Numbered(objective.name, @"Objective")) objective.role = UDSiegeRoleObjective;
            }
        }
    }
    [self _giveKeysIn:self.file];
}

- (void)_giveKeysIn:(UDSiegeGroup *)group {
    for (UDSiegePair *pair in group.pairs) {
        pair.key = [UDSiegeFile _keyNamed:pair.keyToken.text role:group.role kind:self.kind];
    }
    for (UDSiegeGroup *inner in group.groups) [self _giveKeysIn:inner];
}

#pragma mark - The game's lookups

/// Where @a buffer starts in the file, for what the game says of it as a
/// whole.
static NSUInteger UDS_Start(UDSiegeBuffer *buffer) {
    return UDS_At(buffer, 0);
}

/// BG_SiegeParseClassFile, with the class menu's description (ui's
/// BG_SiegeLoadClasses, which reads them first).
- (void)_readClass:(UDSiegeBuffer *)classInfo scan:(UDSiegeScan *)scan {
	char desc[4096];
	char parseBuf[4096];
	char name[512] = "";

	//first get the description if we have a buffer for it
	UDS_GetPairedValue(scan, classInfo, "description", desc, sizeof(desc));

	UDSiegeBuffer *group = nil;
	if (UDS_GetValueGroup(scan, classInfo, "ClassInfo", &group, NULL))
	{
		classInfo = group;
	}

	//Parse name
	if (UDS_GetPairedValue(scan, classInfo, "name", parseBuf, sizeof(parseBuf)))
	{
		strncpy(name, parseBuf, sizeof(name) - 1);
	}
	else
	{
		[scan drop:@"Siege class without name entry" at:UDS_Start(classInfo)];
	}

	const char *optional[] = { "model", "skin", "saber1", "saber2", "saberstyle", "sabercolor", "saber2color" };
	for (size_t i = 0; i < sizeof(optional) / sizeof(optional[0]); i++)
	{
		UDS_GetPairedValue(scan, classInfo, optional[i], parseBuf, sizeof(parseBuf));
	}

	//Parse weapons
	if (!UDS_GetPairedValue(scan, classInfo, "weapons", parseBuf, sizeof(parseBuf)))
	{
		[scan drop:@"Siege class without weapons entry" at:UDS_Start(classInfo)];
	}

	const char *more[] = { "forcepowers", "classflags", "maxhealth", "starthealth", "maxarmor", "startarmor", "speed" };
	for (size_t i = 0; i < sizeof(more) / sizeof(more[0]); i++)
	{
		UDS_GetPairedValue(scan, classInfo, more[i], parseBuf, sizeof(parseBuf));
	}

	//Parse shader for ui to use
	if (!UDS_GetPairedValue(scan, classInfo, "uishader", parseBuf, sizeof(parseBuf)))
	{ //I guess this is an essential.. we don't want to render bad shaders or anything.
		[scan drop:@"Siege class without uishader entry" at:UDS_Start(classInfo)];
	}

	//Parse shader for ui to use
	if (!UDS_GetPairedValue(scan, classInfo, "class_shader", parseBuf, sizeof(parseBuf)) && !scan.dropped)
	{ //No entry!  Bad bad bad
		[scan print:[NSString stringWithFormat:@"ERROR: no class_shader defined for class %s\n", name] at:UDS_Start(classInfo)];
	}

	UDS_GetPairedValue(scan, classInfo, "holdables", parseBuf, sizeof(parseBuf));
	UDS_GetPairedValue(scan, classInfo, "powerups", parseBuf, sizeof(parseBuf));
}

/// BG_SiegeParseTeamFile, as cgame's has it (FriendlyShader too).
- (void)_readTeam:(UDSiegeBuffer *)teamInfo scan:(UDSiegeScan *)scan {
	char parseBuf[1024];
	char lookString[256];
	int i = 1;
	int numClasses = 0;
	BOOL success = YES;
	NSUInteger start = UDS_Start(teamInfo);

	if (!UDS_GetPairedValue(scan, teamInfo, "name", parseBuf, sizeof(parseBuf)))
	{
		[scan drop:@"Siege team with no name definition" at:start];
	}

	//I don't entirely like doing things this way but it's the easiest way.
	UDS_GetPairedValue(scan, teamInfo, "FriendlyShader", parseBuf, sizeof(parseBuf));

	UDSiegeBuffer *group = nil;
	if (UDS_GetValueGroup(scan, teamInfo, "Classes", &group, NULL))
	{
		teamInfo = group;
		while (success && i < MAX_SIEGE_CLASSES)
		{ //keep checking for group values named class# up to MAX_SIEGE_CLASSES until we can't find one.
			snprintf(lookString, sizeof(lookString), "class%i", i);
			success = UDS_GetPairedValue(scan, teamInfo, lookString, parseBuf, sizeof(parseBuf));
			if (!success)
			{
				break;
			}
			numClasses++;
			i++;
		}
	}

	if (!numClasses && !scan.dropped)
	{
		[scan drop:@"Team defined with no allowable classes" at:start];
	}
}

/// InitSiegeMode's (g_saga.c), the teams' cvars (g_siegeTeam1,
/// g_siegeTeam2) "none": what the map's file says.
- (void)_readMap:(UDSiegeBuffer *)siegeInfo scan:(UDSiegeScan *)scan {
	char teams[2048];
	char goalreq[64];
	char teamIcon[128];
	char team1[512] = "";
	char team2[512] = "";
	char objecStr[8192];
	BOOL rebelTimed = NO;

	//See if players should be specs or ingame preround
	UDS_GetPairedValue(scan, siegeInfo, "preround_state", teams, sizeof(teams));

	UDSiegeBuffer *teamsGroup = nil;
	if (UDS_GetValueGroup(scan, siegeInfo, "Teams", &teamsGroup, NULL))
	{
		UDS_GetPairedValue(scan, teamsGroup, "team1", team1, sizeof(team1));
		UDS_GetPairedValue(scan, teamsGroup, "team2", team2, sizeof(team2));
	}
	else if (!scan.dropped)
	{
		[scan drop:@"Siege teams not defined" at:UDS_Start(siegeInfo)];
	}

	UDSiegeBuffer *objectives = nil;
	UDSiegeFound found;
	if (UDS_GetValueGroup(scan, siegeInfo, team2, &objectives, &found))
	{
		UDS_GetPairedValue(scan, objectives, "TeamIcon", teamIcon, sizeof(teamIcon));
		UDS_GetPairedValue(scan, objectives, "RequiredObjectives", goalreq, sizeof(goalreq));
		if (UDS_GetPairedValue(scan, objectives, "Timed", goalreq, sizeof(goalreq)))
		{
			rebelTimed = atoi(goalreq) != 0;
		}
		UDS_GetPairedValue(scan, objectives, "attackers", goalreq, sizeof(goalreq));
	}

	if (UDS_GetValueGroup(scan, siegeInfo, team1, &objectives, &found))
	{
		UDS_GetPairedValue(scan, objectives, "TeamIcon", teamIcon, sizeof(teamIcon));
		UDS_GetPairedValue(scan, objectives, "RequiredObjectives", goalreq, sizeof(goalreq));
		if (UDS_GetPairedValue(scan, objectives, "Timed", goalreq, sizeof(goalreq)))
		{
			if (rebelTimed)
			{
				[scan print:@"Tried to set imperial time limit, but there's already a rebel time limit!\nOnly one team can have a time limit.\n" at:found.nameStart];
			}
		}
		UDS_GetPairedValue(scan, objectives, "attackers", goalreq, sizeof(goalreq));
	}

	// (the classes and the teams are loaded here: the files' own)

	//Get and set the team themes for each team. This will control which classes can be
	//used on each team.
	const char *teamNames[2] = { team1, team2 };
	for (int t = 0; t < 2; t++)
	{
		if (UDS_GetValueGroup(scan, siegeInfo, teamNames[t], &objectives, NULL))
		{
			UDS_GetPairedValue(scan, objectives, "UseTeam", goalreq, sizeof(goalreq));

			//Now count up the objectives for this team.
			int i = 1;
			snprintf(objecStr, sizeof(objecStr), "Objective%i", i);
			while (UDS_GetValueGroup(scan, objectives, objecStr, NULL, NULL))
			{
				i++;
				snprintf(objecStr, sizeof(objecStr), "Objective%i", i);
			}
		}
	}
}

@end
