/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuConsole.m — cmd.c's command buffer and tokenizer, exec, the set
 * commands and Com_ExecuteCfg (ioq3).
 */

#import "UDMenuConsole.h"
#import "UDMenuKeyBindings.h"

#define	MAX_CMD_BUFFER		128*1024
#define	MAX_CMD_LINE		1024
#define	MAX_STRING_TOKENS	1024

/*
============
Cmd_TokenizeString2: the line's arguments (quotes kept together, line
and block comments skipped).
============
*/
static NSArray<NSString *> *Cmd_TokenizeString(const char *text_in) {
	NSMutableArray<NSString *> *argv = [NSMutableArray array];
	const char	*text;
	NSMutableData *token = [NSMutableData data];

	if ( !text_in ) {
		return argv;
	}

	text = text_in;

	while ( 1 ) {
		if ( argv.count == MAX_STRING_TOKENS ) {
			return argv;			// this is usually something malicious
		}

		while ( 1 ) {
			// skip whitespace
			while ( *text && (unsigned char)*text <= ' ' ) {
				text++;
			}
			if ( !*text ) {
				return argv;			// all tokens parsed
			}

			// skip // comments
			if ( text[0] == '/' && text[1] == '/' ) {
				return argv;			// all tokens parsed
			}

			// skip /* */ comments
			if ( text[0] == '/' && text[1] =='*' ) {
				while ( *text && ( text[0] != '*' || text[1] != '/' ) ) {
					text++;
				}
				if ( !*text ) {
					return argv;		// all tokens parsed
				}
				text += 2;
			} else {
				break;			// we are ready to parse a token
			}
		}

		token.length = 0;

		// handle quoted strings
		// NOTE TTimo this doesn't handle \" escaping
		if ( *text == '"' ) {
			text++;
			while ( *text && *text != '"' ) {
				[token appendBytes:text++ length:1];
			}
			[argv addObject:[[NSString alloc] initWithData:token encoding:NSISOLatin1StringEncoding] ?: @""];
			if ( !*text ) {
				return argv;		// all tokens parsed
			}
			text++;
			continue;
		}

		// regular token: skip until whitespace, quote, or command
		while ( (unsigned char)*text > ' ' ) {
			if ( text[0] == '"' ) {
				break;
			}

			if ( text[0] == '/' && text[1] == '/' ) {
				break;
			}

			// skip /* */ comments
			if ( text[0] == '/' && text[1] =='*' ) {
				break;
			}

			[token appendBytes:text++ length:1];
		}

		[argv addObject:[[NSString alloc] initWithData:token encoding:NSISOLatin1StringEncoding] ?: @""];

		if ( !*text ) {
			return argv;		// all tokens parsed
		}
	}
}

/// Cmd_ArgsFrom
static NSString *Cmd_ArgsFrom(NSArray<NSString *> *argv, NSUInteger arg) {
	if (arg >= argv.count) return @"";
	return [[argv subarrayWithRange:NSMakeRange(arg, argv.count - arg)] componentsJoinedByString:@" "];
}

@implementation UDMenuDisplay (UDMenuConsole)

/*
============
Cmd_Exec_f: the file's text put before the rest of the buffer's
============
*/
- (void)_exec:(NSArray<NSString *> *)argv buffer:(NSMutableData *)buffer {
	if (argv.count != 2) {
		// Com_Printf ("exec%s <filename> : execute a script file%s\n", ...)
		return;
	}

	// COM_DefaultExtension( filename, sizeof( filename ), ".cfg" )
	NSString *filename = argv[1];
	if (filename.pathExtension.length == 0) {
		filename = [filename stringByAppendingString:@".cfg"];
	}
	void *f = NULL;
	int length = [self.fileSystem readFile:filename buffer:&f timestamp:NULL error:NULL];
	if (length < 0 || f == NULL) {
		// Com_Printf ("couldn't exec %s\n", filename)
		return;
	}
	NSData *text = [NSData dataWithBytes:f length:(NSUInteger)length];
	[self.fileSystem freeFile:f error:NULL];

	// Cbuf_InsertText: the text and a \n, before what is there
	if (text.length + 1 + buffer.length > MAX_CMD_BUFFER) {
		// Com_Printf( "Cbuf_InsertText overflowed\n" )
		return;
	}
	NSMutableData *inserted = [text mutableCopy];
	[inserted appendBytes:"\n" length:1];
	[buffer replaceBytesInRange:NSMakeRange(0, 0) withBytes:inserted.bytes length:inserted.length];
}

/*
============
Cmd_ExecuteString: the commands the configs' bindings and cvars come
from; the others the game's.
============
*/
- (void)_executeString:(const char *)text buffer:(NSMutableData *)buffer {
	NSArray<NSString *> *argv = Cmd_TokenizeString(text);
	if (argv.count == 0) {
		return;		// no tokens
	}
	NSString *cmd = argv[0].lowercaseString;
	UDMenuKeyBindings *keys = self.keyBindings;

	if ([cmd isEqualToString:@"exec"] || [cmd isEqualToString:@"execq"]) {
		[self _exec:argv buffer:buffer];
	} else if ([cmd isEqualToString:@"bind"]) {
		[keys bind:argv];
	} else if ([cmd isEqualToString:@"unbind"]) {
		[keys unbind:argv];
	} else if ([cmd isEqualToString:@"unbindall"]) {
		[keys unbindAll];
	} else if ([cmd isEqualToString:@"set"] || [cmd isEqualToString:@"seta"] || [cmd isEqualToString:@"sets"] || [cmd isEqualToString:@"setu"]) {
		// Cvar_Set_f: two arguments print it
		if (argv.count >= 3) {
			[self setCvar:argv[1] value:Cmd_ArgsFrom(argv, 2)];
		}
	} else if ([self hasCvar:argv[0]]) {
		// Cvar_Command: a cvar's name, its value after it
		if (argv.count > 1) {
			[self setCvar:argv[0] value:Cmd_ArgsFrom(argv, 1)];
		}
	}
}

/*
============
Cbuf_Execute
============
*/
- (void)_execute:(NSMutableData *)buffer {
	int		i;
	char	line[MAX_CMD_LINE];
	int		quotes;

	// This will keep // style comments all on one line by not breaking on
	// a semicolon.  It will keep /* ... */ style comments all on one line by not
	// breaking it for semicolon or newline.
	BOOL in_star_comment = NO;
	BOOL in_slash_comment = NO;
	while (buffer.length)
	{
		// find a \n or ; line break or comment: // or /* */
		const char *text = buffer.bytes;
		int cursize = (int)buffer.length;

		quotes = 0;
		for (i=0 ; i< cursize ; i++)
		{
			if (text[i] == '"')
				quotes++;

			if ( !(quotes&1)) {
				if (i < cursize - 1) {
					if (! in_star_comment && text[i] == '/' && text[i+1] == '/')
						in_slash_comment = YES;
					else if (! in_slash_comment && text[i] == '/' && text[i+1] == '*')
						in_star_comment = YES;
					else if (in_star_comment && text[i] == '*' && text[i+1] == '/') {
						in_star_comment = NO;
						// If we are in a star comment, then the part after it is valid
						// Note: This will cause it to NUL out the terminating '/'
						// but ExecuteString doesn't require it anyway.
						i++;
						break;
					}
				}
				if (! in_slash_comment && ! in_star_comment && text[i] == ';')
					break;
			}
			if (! in_star_comment && (text[i] == '\n' || text[i] == '\r')) {
				in_slash_comment = NO;
				break;
			}
		}

		if( i >= (MAX_CMD_LINE - 1)) {
			i = MAX_CMD_LINE - 1;
		}

		memcpy (line, text, (size_t)MIN(i, cursize));
		line[MIN(i, cursize)] = 0;

		// delete the text from the command buffer and move remaining commands down
		// this is necessary because commands (exec) can insert data at the
		// beginning of the text buffer
		if (i >= cursize)
			buffer.length = 0;
		else
		{
			i++;
			[buffer replaceBytesInRange:NSMakeRange(0, (NSUInteger)i) withBytes:NULL length:0];
		}

		// execute the command line
		[self _executeString:line buffer:buffer];
	}
}

- (void)executeText:(NSString *)text {
	NSMutableData *buffer = [[text dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES] mutableCopy];
	if (buffer.length > MAX_CMD_BUFFER) return;     // Cbuf_AddText: overflowed
	[self _execute:buffer];
}

/*
==================
Com_ExecuteCfg
==================
*/
- (void)executeConfigs {
	[self executeText:@"exec default.cfg\n"];
	// (not in safe mode)
	[self executeText:@"exec q3config.cfg\n"];
	[self executeText:@"exec autoexec.cfg\n"];
	// Init_Display: if (DC->getBindingBuf) Controls_GetConfig()
	[self.controls getConfig:self.keyBindings];
}

@end
