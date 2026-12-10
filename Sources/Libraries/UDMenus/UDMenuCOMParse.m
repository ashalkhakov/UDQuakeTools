/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuCOMParse.m — COM_ParseExt and String_Parse, ported.
 */

#import "UDMenuCOMParse.h"

static const char *SkipWhitespace( const char *data, BOOL *hasNewLines ) {
	int c;

	while( (c = (unsigned char)*data) <= ' ') {
		if( !c ) {
			return NULL;
		}
		if( c == '\n' ) {
			*hasNewLines = YES;
		}
		data++;
	}

	return data;
}

const char *UD_COM_ParseExt( const char **data_p, BOOL allowLineBreaks, char com_token[UD_MAX_TOKEN_CHARS] )
{
	int c = 0, len;
	BOOL hasNewLines = NO;
	const char *data;

	data = *data_p;
	len = 0;
	com_token[0] = 0;

	// make sure incoming data is valid
	if ( !data )
	{
		*data_p = NULL;
		return com_token;
	}

	while ( 1 )
	{
		// skip whitespace
		data = SkipWhitespace( data, &hasNewLines );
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
	} while (c>32);

	com_token[len] = 0;

	*data_p = data;
	return com_token;
}

NSString *UD_String_Parse( const char **p ) {
	char token[UD_MAX_TOKEN_CHARS];

	UD_COM_ParseExt( p, NO, token );
	if ( token[0] != 0 ) {
		return [[NSString alloc] initWithCString:token encoding:NSISOLatin1StringEncoding];
	}
	return nil;
}
