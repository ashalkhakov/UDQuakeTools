/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDQShared.m — q_shared.c's parsing and info strings, ported (ioq3).
 */

#import "UDQShared.h"
#include <string.h>
#include <strings.h>

void UD_COM_BeginParseSession( UDParseSession *session )
{
	session->lines = 1;
	session->tokenline = 0;
	session->tokenStart = NULL;
	session->endedInComment = NO;
}

int UD_COM_GetCurrentParseLine( const UDParseSession *session )
{
	if ( session->tokenline )
	{
		return session->tokenline;
	}

	return session->lines;
}

static const char *SkipWhitespace( UDParseSession *session, const char *data, BOOL *hasNewLines ) {
	int c;

	while( (c = (unsigned char)*data) <= ' ') {
		if( !c ) {
			return NULL;
		}
		if( c == '\n' ) {
			if ( session ) session->lines++;
			*hasNewLines = YES;
		}
		data++;
	}

	return data;
}

const char *UD_COM_ParseExtIn( UDParseSession *session, const char **data_p, BOOL allowLineBreaks, char com_token[UD_MAX_TOKEN_CHARS] )
{
	int c = 0, len;
	BOOL hasNewLines = NO;
	const char *data;

	data = *data_p;
	len = 0;
	com_token[0] = 0;
	if ( session ) {
		session->tokenline = 0;
		session->tokenStart = NULL;
		session->endedInComment = NO;
	}

	// make sure incoming data is valid
	if ( !data )
	{
		*data_p = NULL;
		return com_token;
	}

	while ( 1 )
	{
		// skip whitespace
		data = SkipWhitespace( session, data, &hasNewLines );
		if ( !data )
		{
			*data_p = NULL;
			return com_token;
		}
		if ( hasNewLines && !allowLineBreaks )
		{
			*data_p = data;
			return com_token;
		}

		c = (unsigned char)*data;

		// skip double slash comments
		if ( c == '/' && data[1] == '/' )
		{
			data += 2;
			while (*data && *data != '\n') {
				data++;
			}
			if ( !*data && session ) {
				session->endedInComment = YES;
			}
		}
		// skip /* */ comments
		else if ( c=='/' && data[1] == '*' )
		{
			data += 2;
			while ( *data && ( *data != '*' || data[1] != '/' ) )
			{
				if ( *data == '\n' && session )
				{
					session->lines++;
				}
				data++;
			}
			if ( *data )
			{
				data += 2;
			}
			else if ( session )
			{
				session->endedInComment = YES;
			}
		}
		else
		{
			break;
		}
	}

	// token starts on this line
	if ( session ) {
		session->tokenline = session->lines;
		session->tokenStart = data;
	}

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
			if ( c == '\n' && session )
			{
				session->lines++;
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
	} while (c>32);

	com_token[len] = 0;

	*data_p = data;
	return com_token;
}

const char *UD_COM_ParseExt( const char **data_p, BOOL allowLineBreaks, char com_token[UD_MAX_TOKEN_CHARS] )
{
	return UD_COM_ParseExtIn( NULL, data_p, allowLineBreaks, com_token );
}

const char *UD_COM_Parse( UDParseSession *session, const char **data_p, char com_token[UD_MAX_TOKEN_CHARS] )
{
	return UD_COM_ParseExtIn( session, data_p, YES, com_token );
}

/*
===============
Info_ValueForKey

Searches the string for the given
key and returns the associated value, or an empty string.
===============
*/
const char *UD_Info_ValueForKey( const char *s, const char *key, char value[UD_MAX_INFO_VALUE] ) {
	char	pkey[UD_MAX_INFO_KEY];
	char	*o;

	value[0] = 0;
	if ( !s || !key ) {
		return value;
	}

	if (*s == '\\')
		s++;
	while (1)
	{
		o = pkey;
		while (*s != '\\')
		{
			if (!*s)
				return "";
			*o++ = *s++;
		}
		*o = 0;
		s++;

		o = value;

		while (*s != '\\' && *s)
		{
			*o++ = *s++;
		}
		*o = 0;

		if (!strcasecmp (key, pkey) )
			return value;

		if (!*s)
			break;
		s++;
	}

	value[0] = 0;
	return value;
}

/*
===================
Info_RemoveKey
===================
*/
void UD_Info_RemoveKey( char *s, const char *key ) {
	char	*start;
	char	pkey[UD_MAX_INFO_KEY];
	char	value[UD_MAX_INFO_VALUE];
	char	*o;

	if (strchr (key, '\\')) {
		return;
	}

	while (1)
	{
		start = s;
		if (*s == '\\')
			s++;
		o = pkey;
		while (*s != '\\')
		{
			if (!*s)
				return;
			*o++ = *s++;
		}
		*o = 0;
		s++;

		o = value;
		while (*s != '\\' && *s)
		{
			if (!*s)
				return;
			*o++ = *s++;
		}
		*o = 0;

		if (!strcasecmp (key, pkey) )
		{
			memmove(start, s, strlen(s) + 1); // remove this part

			return;
		}

		if (!*s)
			return;
	}

}

/*
==================
Info_SetValueForKey

Changes or adds a key/value pair
==================
*/
BOOL UD_Info_SetValueForKey( char s[UD_MAX_INFO_STRING], const char *key, const char *value, NSString **problem ) {
	char	newi[UD_MAX_INFO_STRING];
	const char* blacklist = "\\;\"";

	for(; *blacklist; ++blacklist)
	{
		if (strchr (key, *blacklist) || strchr (value, *blacklist))
		{
			// Com_Printf (S_COLOR_YELLOW "Can't use keys or values with a '%c': %s = %s\n", ...)
			if (problem) *problem = [NSString stringWithFormat:@"Can't use keys or values with a '%c': %s = %s", *blacklist, key, value];
			return NO;
		}
	}

	UD_Info_RemoveKey (s, key);
	if (!value || !strlen(value))
		return YES;

	snprintf (newi, sizeof(newi), "\\%s\\%s", key, value);

	if (strlen(newi) + strlen(s) >= UD_MAX_INFO_STRING)
	{
		if (problem) *problem = @"Info string length exceeded";
		return NO;
	}

	strcat (newi, s);
	strcpy (s, newi);
	return YES;
}
