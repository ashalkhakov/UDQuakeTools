/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDSkin.m — RE_RegisterSkin and CommaParse (ioq3's tr_image.c), ported.
 */

#import "UDSkin.h"
#import "UDQShared.h"
#include <string.h>

/// MAX_QPATH (q_shared.h).
#define UD_MAX_QPATH 64

@interface UDSkinSurface ()
@property (nonatomic, readwrite) UDConfigToken *surface;
@property (nonatomic, readwrite, nullable) UDConfigToken *shader;
@property (nonatomic, readwrite) BOOL isTag;
@property (nonatomic, readwrite) BOOL isIgnored;
@end

@implementation UDSkinSurface

- (NSString *)name {
    // Q_strncpyz( surfName, token, sizeof( surfName ) ); Q_strlwr( surfName );
    NSString *name = self.surface.text.lowercaseString;
    NSData *bytes = UDLatin1Data(name);
    if (bytes.length >= UD_MAX_QPATH) name = UDLatin1String(bytes, NSMakeRange(0, UD_MAX_QPATH - 1));
    return name;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@%@ = %@", self.isTag ? @"(tag) " : @"", self.surface.text, self.shader.text];
}

@end

@interface UDSkin ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic) NSMutableArray<UDSkinSurface *> *mutableSurfaces;
@property (nonatomic) NSMutableArray<UDConfigProblem *> *mutableProblems;
@end

/*
==================
CommaParse

This is unfortunate, but the skin files aren't
compatible with our normal parsing rules.
==================
*/
static const char *CommaParse( const char **data_p, char com_token[UD_MAX_TOKEN_CHARS], const char **tokenStart ) {
	int c = 0, len;
	const char *data;

	data = *data_p;
	len = 0;
	com_token[0] = 0;
	*tokenStart = NULL;

	// make sure incoming data is valid
	if ( !data ) {
		*data_p = NULL;
		return com_token;
	}

	while ( 1 ) {
		// skip whitespace
		while( (c = (unsigned char)*data) <= ' ') {
			if( !c ) {
				break;
			}
			data++;
		}


		c = (unsigned char)*data;

		// skip double slash comments
		if ( c == '/' && data[1] == '/' )
		{
			data += 2;
			while (*data && *data != '\n') {
				data++;
			}
		}
		// skip /* */ comments
		else if ( c=='/' && data[1] == '*' )
		{
			data += 2;
			while ( *data && ( *data != '*' || data[1] != '/' ) )
			{
				data++;
			}
			if ( *data )
			{
				data += 2;
			}
		}
		else
		{
			break;
		}
	}

	if ( c == 0 ) {
		return "";
	}
	*tokenStart = data;

	// handle quoted strings
	if (c == '\"')
	{
		data++;
		while (1)
		{
			c = (unsigned char)*data++;
			if (c=='\"' || !c)
			{
				com_token[len] = 0;
				*data_p = data;
				return com_token;
			}
			if (len < UD_MAX_TOKEN_CHARS - 1)
			{
				com_token[len] = (char)c;
				len++;
			}
		}
	}

	// parse a regular word
	do
	{
		if (len < UD_MAX_TOKEN_CHARS - 1)
		{
			com_token[len] = (char)c;
			len++;
		}
		data++;
		c = (unsigned char)*data;
	} while (c>32 && c != ',' );

	com_token[len] = 0;

	*data_p = data;
	return com_token;
}

/// CommaParse's next token as a token of @a base's text; nil for "".
static UDConfigToken *UDCommaToken(const char **text_p, const char *base, NSUInteger length) {
	char token[UD_MAX_TOKEN_CHARS];
	const char *start;
	CommaParse( text_p, token, &start );
	if ( !token[0] || !start ) {
		return nil;
	}
	NSUInteger from = (NSUInteger)(start - base);
	NSUInteger to = *text_p ? MIN((NSUInteger)(*text_p - base), length) : length;
	NSString *text = [[NSString alloc] initWithCString:token encoding:NSISOLatin1StringEncoding] ?: @"";
	return [[UDConfigToken alloc] initWithText:text range:NSMakeRange(from, to - from)];
}

@interface UDSkin ()
- (nullable UDTextEdit *)setField:(UDSkinField)field ofSurface:(NSUInteger)index to:(NSString *)value inText:(NSData *)text problem:(NSString *_Nullable *_Nullable)problem;
- (nullable UDTextEdit *)addSurface:(NSString *)surface shader:(NSString *)shader inText:(NSData *)text problem:(NSString *_Nullable *_Nullable)problem;
- (nullable UDTextEdit *)removeSurface:(NSUInteger)index inText:(NSData *)text;
- (nullable UDTextEdit *)insertSurfaceText:(NSString *)lines at:(NSUInteger)location index:(NSUInteger)index inText:(NSData *)text;
@end

@implementation UDSkin

+ (instancetype)skinOfText:(NSData *)text name:(NSString *)name {
    UDSkin *skin = [[self alloc] init];
    skin.name = name;
    skin.mutableSurfaces = [NSMutableArray array];
    skin.mutableProblems = [NSMutableArray array];
    skin->_text = [text copy];
    [skin _read:text];
    return skin;
}

- (NSArray<UDSkinSurface *> *)surfaces {
    return self.mutableSurfaces;
}

- (NSArray<UDConfigProblem *> *)problems {
    return self.mutableProblems;
}

/*
===============
RE_RegisterSkin: the skin file's surfaces
===============
*/
- (void)_read:(NSData *)fileText {
	NSData *buffer = UDConfigTextBytes( fileText );
	const char *text = buffer.bytes;
	const char *text_p;
	UDConfigToken *token;
	int totalSurfaces;

	totalSurfaces = 0;
	text_p = text;
	while ( text_p && *text_p ) {
		// get surface name
		token = UDCommaToken( &text_p, text, fileText.length );
		if ( !token ) {
			break;
		}
		UDSkinSurface *surface = [[UDSkinSurface alloc] init];
		surface.surface = token;
		[self.mutableSurfaces addObject:surface];

		if ( *text_p == ',' ) {
			text_p++;
		}

		if ( [token.text rangeOfString:@"tag_"].location != NSNotFound ) {
			surface.isTag = YES;
			continue;
		}

		// parse the shader name
		surface.shader = UDCommaToken( &text_p, text, fileText.length );
		surface.isIgnored = totalSurfaces >= UD_MAX_SKIN_SURFACES;

		totalSurfaces++;
	}

	if ( totalSurfaces > UD_MAX_SKIN_SURFACES ) {
		// ri.Printf( PRINT_WARNING, "WARNING: Ignoring excess surfaces (found %d, max is %d) in skin '%s'!\n", ...
		NSString *message = [NSString stringWithFormat:@"WARNING: Ignoring excess surfaces (found %d, max is %d) in skin '%@'!",
		                     totalSurfaces, UD_MAX_SKIN_SURFACES, self.name];
		[self.mutableProblems addObject:[[UDConfigProblem alloc] initWithMessage:message location:0 error:NO]];
	}
}

- (int)numSurfaces {
    int count = 0;
    for (UDSkinSurface *surface in self.mutableSurfaces) {
        if (!surface.isTag && !surface.isIgnored) count++;
    }
    return count;
}

- (BOOL)usesDefaultSkin {
    // never let a skin have 0 shaders
    return self.numSurfaces == 0;
}

#pragma mark - Edits

/// Whether @a value is written as CommaParse reads one name.
static BOOL UDSkinIsName(NSString *value) {
    return UDConfigIsWord(value) && [value rangeOfString:@","].location == NSNotFound;
}

- (void)_followEdit:(UDTextEdit *)edit except:(nullable UDConfigToken *)except {
    for (UDSkinSurface *surface in self.mutableSurfaces) {
        if (surface.surface != except) [surface.surface followEdit:edit];
        if (surface.shader && surface.shader != except) [surface.shader followEdit:edit];
    }
    for (UDConfigProblem *problem in self.mutableProblems) {
        [problem followEdit:edit];
    }
}

/// Which lines are tags, which are past the limit, as the reader has them.
- (void)_count {
    int total = 0;
    for (UDSkinSurface *surface in self.mutableSurfaces) {
        surface.isTag = [surface.surface.text rangeOfString:@"tag_"].location != NSNotFound;
        if (surface.isTag) continue;
        surface.isIgnored = total >= UD_MAX_SKIN_SURFACES;
        total++;
    }
}

- (UDTextEdit *)setField:(UDSkinField)field ofSurface:(NSUInteger)index to:(NSString *)value
                  inText:(NSData *)text problem:(NSString **)problem {
    UDSkinSurface *surface = index < self.mutableSurfaces.count ? self.mutableSurfaces[index] : nil;
    UDConfigToken *token = field == UDSkinFieldSurface ? surface.surface : surface.shader;
    if (token == nil) {
        if (problem) *problem = @"The file has no such name.";
        return nil;
    }
    if (!UDSkinIsName(value)) {
        if (problem) *problem = @"A name is one word, without a comma.";
        return nil;
    }
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:token.range replacement:value tokenStart:token.range.location];
    [self _followEdit:edit except:token];
    token.text = value;
    token.range = NSMakeRange(token.range.location, edit.replacementLength);
    [self _count];
    return edit;
}

- (UDTextEdit *)addSurface:(NSString *)surface shader:(NSString *)shader inText:(NSData *)text problem:(NSString **)problem {
    if (!UDSkinIsName(surface) || !UDSkinIsName(shader)) {
        if (problem) *problem = @"A name is one word, without a comma.";
        return nil;
    }
    UDSkinSurface *last = self.mutableSurfaces.lastObject;
    UDConfigToken *lastToken = last.shader ?: last.surface;
    NSUInteger at;
    NSString *lines;
    if (lastToken) {
        at = UDConfigLineEnd(text, NSMaxRange(lastToken.range));
        lines = [NSString stringWithFormat:@"\n%@%@,%@", UDConfigIndentAt(text, last.surface.range.location), surface, shader];
    } else {
        at = text.length;
        BOOL broken = text.length && ((const char *)text.bytes)[text.length - 1] != '\n';
        lines = [NSString stringWithFormat:@"%@%@,%@\n", broken ? @"\n" : @"", surface, shader];
    }
    return [self insertSurfaceText:lines at:at index:self.mutableSurfaces.count inText:text];
}

- (UDTextEdit *)removeSurface:(NSUInteger)index inText:(NSData *)text {
    if (index >= self.mutableSurfaces.count) return nil;
    UDSkinSurface *surface = self.mutableSurfaces[index];
    NSRange tokens = NSUnionRange(surface.surface.range, (surface.shader ?: surface.surface).range);
    NSRange lines = UDConfigLinesOf(text, tokens);
    BOOL alone = YES;
    for (UDSkinSurface *other in self.mutableSurfaces) {
        if (other == surface) continue;
        if (NSLocationInRange(other.surface.range.location, lines)
            || (other.shader && NSLocationInRange(other.shader.range.location, lines))) alone = NO;
    }
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:alone ? lines : tokens replacement:@"" tokenStart:NSNotFound];
    [self.mutableSurfaces removeObjectAtIndex:index];
    [self _followEdit:edit except:nil];
    [self _count];
    return edit;
}

- (UDTextEdit *)insertSurfaceText:(NSString *)lines at:(NSUInteger)location index:(NSUInteger)index inText:(NSData *)text {
    if (location > text.length || index > self.mutableSurfaces.count) return nil;
    UDTextEdit *edit = [[UDTextEdit alloc] initWithRange:NSMakeRange(location, 0) replacement:lines tokenStart:location];
    // its names, as the reader reads them from where they are
    NSData *after = UDConfigTextBytes([edit applyTo:text]);
    const char *base = after.bytes;
    const char *p = base + location;
    UDConfigToken *name = UDCommaToken(&p, base, after.length - 1);
    if (name == nil || NSMaxRange(name.range) > location + edit.replacementLength) return nil;
    UDSkinSurface *surface = [[UDSkinSurface alloc] init];
    surface.surface = name;
    if (*p == ',') p++;
    if ([name.text rangeOfString:@"tag_"].location == NSNotFound) {
        UDConfigToken *shader = UDCommaToken(&p, base, after.length - 1);
        if (shader && NSMaxRange(shader.range) <= location + edit.replacementLength) surface.shader = shader;
    }
    [self _followEdit:edit except:nil];
    [self.mutableSurfaces insertObject:surface atIndex:index];
    [self _count];
    return edit;
}


#pragma mark - Its edits, made to its text

/// @a edit (nil: none) made to its text.
- (nullable UDTextEdit *)_made:(nullable UDTextEdit *)edit {
    if (edit) _text = [[edit applyTo:_text] copy];
    return edit;
}

- (UDTextEdit *)setField:(UDSkinField)field ofSurface:(NSUInteger)index to:(NSString *)value problem:(NSString **)problem {
    return [self _made:[self setField:field ofSurface:index to:value inText:_text problem:problem]];
}

- (UDTextEdit *)addSurface:(NSString *)surface shader:(NSString *)shader problem:(NSString **)problem {
    return [self _made:[self addSurface:surface shader:shader inText:_text problem:problem]];
}

- (UDTextEdit *)removeSurface:(NSUInteger)index {
    return [self _made:[self removeSurface:index inText:_text]];
}

- (UDTextEdit *)insertSurfaceText:(NSString *)lines at:(NSUInteger)location index:(NSUInteger)index {
    return [self _made:[self insertSurfaceText:lines at:location index:index inText:_text]];
}

@end
