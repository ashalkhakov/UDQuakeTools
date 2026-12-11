/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuKeyBindings.m — cl_keys.c's bindings and names, ui_shared.c's
 * g_bindings and its Controls_ functions (ioq3).
 */

#import "UDMenuKeyBindings.h"
#import "UDMenuKeyCodes.h"
#include <ctype.h>

typedef struct {
	const char *name;
	int keynum;
} keyname_t;

// names not in this list can either be lowercase ascii, or '0xnn' hex sequences
static const keyname_t keynames[] =
{
	{"TAB", Q3_K_TAB},
	{"ENTER", Q3_K_ENTER},
	{"ESCAPE", Q3_K_ESCAPE},
	{"SPACE", Q3_K_SPACE},
	{"BACKSPACE", Q3_K_BACKSPACE},
	{"UPARROW", Q3_K_UPARROW},
	{"DOWNARROW", Q3_K_DOWNARROW},
	{"LEFTARROW", Q3_K_LEFTARROW},
	{"RIGHTARROW", Q3_K_RIGHTARROW},

	{"ALT", Q3_K_ALT},
	{"CTRL", Q3_K_CTRL},
	{"SHIFT", Q3_K_SHIFT},

	{"COMMAND", Q3_K_COMMAND},

	{"CAPSLOCK", Q3_K_CAPSLOCK},

	
	{"F1", Q3_K_F1},
	{"F2", Q3_K_F2},
	{"F3", Q3_K_F3},
	{"F4", Q3_K_F4},
	{"F5", Q3_K_F5},
	{"F6", Q3_K_F6},
	{"F7", Q3_K_F7},
	{"F8", Q3_K_F8},
	{"F9", Q3_K_F9},
	{"F10", Q3_K_F10},
	{"F11", Q3_K_F11},
	{"F12", Q3_K_F12},
	{"F13", Q3_K_F13},
	{"F14", Q3_K_F14},
	{"F15", Q3_K_F15},

	{"INS", Q3_K_INS},
	{"DEL", Q3_K_DEL},
	{"PGDN", Q3_K_PGDN},
	{"PGUP", Q3_K_PGUP},
	{"HOME", Q3_K_HOME},
	{"END", Q3_K_END},

	{"MOUSE1", Q3_K_MOUSE1},
	{"MOUSE2", Q3_K_MOUSE2},
	{"MOUSE3", Q3_K_MOUSE3},
	{"MOUSE4", Q3_K_MOUSE4},
	{"MOUSE5", Q3_K_MOUSE5},

	{"MWHEELUP",	Q3_K_MWHEELUP },
	{"MWHEELDOWN",	Q3_K_MWHEELDOWN },

	{"JOY1", Q3_K_JOY1},
	{"JOY2", Q3_K_JOY2},
	{"JOY3", Q3_K_JOY3},
	{"JOY4", Q3_K_JOY4},
	{"JOY5", Q3_K_JOY5},
	{"JOY6", Q3_K_JOY6},
	{"JOY7", Q3_K_JOY7},
	{"JOY8", Q3_K_JOY8},
	{"JOY9", Q3_K_JOY9},
	{"JOY10", Q3_K_JOY10},
	{"JOY11", Q3_K_JOY11},
	{"JOY12", Q3_K_JOY12},
	{"JOY13", Q3_K_JOY13},
	{"JOY14", Q3_K_JOY14},
	{"JOY15", Q3_K_JOY15},
	{"JOY16", Q3_K_JOY16},
	{"JOY17", Q3_K_JOY17},
	{"JOY18", Q3_K_JOY18},
	{"JOY19", Q3_K_JOY19},
	{"JOY20", Q3_K_JOY20},
	{"JOY21", Q3_K_JOY21},
	{"JOY22", Q3_K_JOY22},
	{"JOY23", Q3_K_JOY23},
	{"JOY24", Q3_K_JOY24},
	{"JOY25", Q3_K_JOY25},
	{"JOY26", Q3_K_JOY26},
	{"JOY27", Q3_K_JOY27},
	{"JOY28", Q3_K_JOY28},
	{"JOY29", Q3_K_JOY29},
	{"JOY30", Q3_K_JOY30},
	{"JOY31", Q3_K_JOY31},
	{"JOY32", Q3_K_JOY32},

	{"AUX1", Q3_K_AUX1},
	{"AUX2", Q3_K_AUX2},
	{"AUX3", Q3_K_AUX3},
	{"AUX4", Q3_K_AUX4},
	{"AUX5", Q3_K_AUX5},
	{"AUX6", Q3_K_AUX6},
	{"AUX7", Q3_K_AUX7},
	{"AUX8", Q3_K_AUX8},
	{"AUX9", Q3_K_AUX9},
	{"AUX10", Q3_K_AUX10},
	{"AUX11", Q3_K_AUX11},
	{"AUX12", Q3_K_AUX12},
	{"AUX13", Q3_K_AUX13},
	{"AUX14", Q3_K_AUX14},
	{"AUX15", Q3_K_AUX15},
	{"AUX16", Q3_K_AUX16},

	{"KP_HOME",			Q3_K_KP_HOME },
	{"KP_UPARROW",		Q3_K_KP_UPARROW },
	{"KP_PGUP",			Q3_K_KP_PGUP },
	{"KP_LEFTARROW",	Q3_K_KP_LEFTARROW },
	{"KP_5",			Q3_K_KP_5 },
	{"KP_RIGHTARROW",	Q3_K_KP_RIGHTARROW },
	{"KP_END",			Q3_K_KP_END },
	{"KP_DOWNARROW",	Q3_K_KP_DOWNARROW },
	{"KP_PGDN",			Q3_K_KP_PGDN },
	{"KP_ENTER",		Q3_K_KP_ENTER },
	{"KP_INS",			Q3_K_KP_INS },
	{"KP_DEL",			Q3_K_KP_DEL },
	{"KP_SLASH",		Q3_K_KP_SLASH },
	{"KP_MINUS",		Q3_K_KP_MINUS },
	{"KP_PLUS",			Q3_K_KP_PLUS },
	{"KP_NUMLOCK",		Q3_K_KP_NUMLOCK },
	{"KP_STAR",			Q3_K_KP_STAR },
	{"KP_EQUALS",		Q3_K_KP_EQUALS },

	{"PAUSE", Q3_K_PAUSE},
	
	{"SEMICOLON", ';'},	// because a raw semicolon separates commands

	{"WORLD_0", Q3_K_WORLD_0},
	{"WORLD_1", Q3_K_WORLD_1},
	{"WORLD_2", Q3_K_WORLD_2},
	{"WORLD_3", Q3_K_WORLD_3},
	{"WORLD_4", Q3_K_WORLD_4},
	{"WORLD_5", Q3_K_WORLD_5},
	{"WORLD_6", Q3_K_WORLD_6},
	{"WORLD_7", Q3_K_WORLD_7},
	{"WORLD_8", Q3_K_WORLD_8},
	{"WORLD_9", Q3_K_WORLD_9},
	{"WORLD_10", Q3_K_WORLD_10},
	{"WORLD_11", Q3_K_WORLD_11},
	{"WORLD_12", Q3_K_WORLD_12},
	{"WORLD_13", Q3_K_WORLD_13},
	{"WORLD_14", Q3_K_WORLD_14},
	{"WORLD_15", Q3_K_WORLD_15},
	{"WORLD_16", Q3_K_WORLD_16},
	{"WORLD_17", Q3_K_WORLD_17},
	{"WORLD_18", Q3_K_WORLD_18},
	{"WORLD_19", Q3_K_WORLD_19},
	{"WORLD_20", Q3_K_WORLD_20},
	{"WORLD_21", Q3_K_WORLD_21},
	{"WORLD_22", Q3_K_WORLD_22},
	{"WORLD_23", Q3_K_WORLD_23},
	{"WORLD_24", Q3_K_WORLD_24},
	{"WORLD_25", Q3_K_WORLD_25},
	{"WORLD_26", Q3_K_WORLD_26},
	{"WORLD_27", Q3_K_WORLD_27},
	{"WORLD_28", Q3_K_WORLD_28},
	{"WORLD_29", Q3_K_WORLD_29},
	{"WORLD_30", Q3_K_WORLD_30},
	{"WORLD_31", Q3_K_WORLD_31},
	{"WORLD_32", Q3_K_WORLD_32},
	{"WORLD_33", Q3_K_WORLD_33},
	{"WORLD_34", Q3_K_WORLD_34},
	{"WORLD_35", Q3_K_WORLD_35},
	{"WORLD_36", Q3_K_WORLD_36},
	{"WORLD_37", Q3_K_WORLD_37},
	{"WORLD_38", Q3_K_WORLD_38},
	{"WORLD_39", Q3_K_WORLD_39},
	{"WORLD_40", Q3_K_WORLD_40},
	{"WORLD_41", Q3_K_WORLD_41},
	{"WORLD_42", Q3_K_WORLD_42},
	{"WORLD_43", Q3_K_WORLD_43},
	{"WORLD_44", Q3_K_WORLD_44},
	{"WORLD_45", Q3_K_WORLD_45},
	{"WORLD_46", Q3_K_WORLD_46},
	{"WORLD_47", Q3_K_WORLD_47},
	{"WORLD_48", Q3_K_WORLD_48},
	{"WORLD_49", Q3_K_WORLD_49},
	{"WORLD_50", Q3_K_WORLD_50},
	{"WORLD_51", Q3_K_WORLD_51},
	{"WORLD_52", Q3_K_WORLD_52},
	{"WORLD_53", Q3_K_WORLD_53},
	{"WORLD_54", Q3_K_WORLD_54},
	{"WORLD_55", Q3_K_WORLD_55},
	{"WORLD_56", Q3_K_WORLD_56},
	{"WORLD_57", Q3_K_WORLD_57},
	{"WORLD_58", Q3_K_WORLD_58},
	{"WORLD_59", Q3_K_WORLD_59},
	{"WORLD_60", Q3_K_WORLD_60},
	{"WORLD_61", Q3_K_WORLD_61},
	{"WORLD_62", Q3_K_WORLD_62},
	{"WORLD_63", Q3_K_WORLD_63},
	{"WORLD_64", Q3_K_WORLD_64},
	{"WORLD_65", Q3_K_WORLD_65},
	{"WORLD_66", Q3_K_WORLD_66},
	{"WORLD_67", Q3_K_WORLD_67},
	{"WORLD_68", Q3_K_WORLD_68},
	{"WORLD_69", Q3_K_WORLD_69},
	{"WORLD_70", Q3_K_WORLD_70},
	{"WORLD_71", Q3_K_WORLD_71},
	{"WORLD_72", Q3_K_WORLD_72},
	{"WORLD_73", Q3_K_WORLD_73},
	{"WORLD_74", Q3_K_WORLD_74},
	{"WORLD_75", Q3_K_WORLD_75},
	{"WORLD_76", Q3_K_WORLD_76},
	{"WORLD_77", Q3_K_WORLD_77},
	{"WORLD_78", Q3_K_WORLD_78},
	{"WORLD_79", Q3_K_WORLD_79},
	{"WORLD_80", Q3_K_WORLD_80},
	{"WORLD_81", Q3_K_WORLD_81},
	{"WORLD_82", Q3_K_WORLD_82},
	{"WORLD_83", Q3_K_WORLD_83},
	{"WORLD_84", Q3_K_WORLD_84},
	{"WORLD_85", Q3_K_WORLD_85},
	{"WORLD_86", Q3_K_WORLD_86},
	{"WORLD_87", Q3_K_WORLD_87},
	{"WORLD_88", Q3_K_WORLD_88},
	{"WORLD_89", Q3_K_WORLD_89},
	{"WORLD_90", Q3_K_WORLD_90},
	{"WORLD_91", Q3_K_WORLD_91},
	{"WORLD_92", Q3_K_WORLD_92},
	{"WORLD_93", Q3_K_WORLD_93},
	{"WORLD_94", Q3_K_WORLD_94},
	{"WORLD_95", Q3_K_WORLD_95},

	{"WINDOWS", Q3_K_SUPER},
	{"COMPOSE", Q3_K_COMPOSE},
	{"MODE", Q3_K_MODE},
	{"HELP", Q3_K_HELP},
	{"PRINT", Q3_K_PRINT},
	{"SYSREQ", Q3_K_SYSREQ},
	{"SCROLLOCK", Q3_K_SCROLLOCK },
	{"BREAK", Q3_K_BREAK},
	{"MENU", Q3_K_MENU},
	{"POWER", Q3_K_POWER},
	{"EURO", Q3_K_EURO},
	{"UNDO", Q3_K_UNDO},

	{"PAD0_A", Q3_K_PAD0_A },
	{"PAD0_B", Q3_K_PAD0_B },
	{"PAD0_X", Q3_K_PAD0_X },
	{"PAD0_Y", Q3_K_PAD0_Y },
	{"PAD0_BACK", Q3_K_PAD0_BACK },
	{"PAD0_GUIDE", Q3_K_PAD0_GUIDE },
	{"PAD0_START", Q3_K_PAD0_START },
	{"PAD0_LEFTSTICK_CLICK", Q3_K_PAD0_LEFTSTICK_CLICK },
	{"PAD0_RIGHTSTICK_CLICK", Q3_K_PAD0_RIGHTSTICK_CLICK },
	{"PAD0_LEFTSHOULDER", Q3_K_PAD0_LEFTSHOULDER },
	{"PAD0_RIGHTSHOULDER", Q3_K_PAD0_RIGHTSHOULDER },
	{"PAD0_DPAD_UP", Q3_K_PAD0_DPAD_UP },
	{"PAD0_DPAD_DOWN", Q3_K_PAD0_DPAD_DOWN },
	{"PAD0_DPAD_LEFT", Q3_K_PAD0_DPAD_LEFT },
	{"PAD0_DPAD_RIGHT", Q3_K_PAD0_DPAD_RIGHT },

	{"PAD0_LEFTSTICK_LEFT", Q3_K_PAD0_LEFTSTICK_LEFT },
	{"PAD0_LEFTSTICK_RIGHT", Q3_K_PAD0_LEFTSTICK_RIGHT },
	{"PAD0_LEFTSTICK_UP", Q3_K_PAD0_LEFTSTICK_UP },
	{"PAD0_LEFTSTICK_DOWN", Q3_K_PAD0_LEFTSTICK_DOWN },
	{"PAD0_RIGHTSTICK_LEFT", Q3_K_PAD0_RIGHTSTICK_LEFT },
	{"PAD0_RIGHTSTICK_RIGHT", Q3_K_PAD0_RIGHTSTICK_RIGHT },
	{"PAD0_RIGHTSTICK_UP", Q3_K_PAD0_RIGHTSTICK_UP },
	{"PAD0_RIGHTSTICK_DOWN", Q3_K_PAD0_RIGHTSTICK_DOWN },
	{"PAD0_LEFTTRIGGER", Q3_K_PAD0_LEFTTRIGGER },
	{"PAD0_RIGHTTRIGGER", Q3_K_PAD0_RIGHTTRIGGER },

	{"PAD0_MISC1", Q3_K_PAD0_MISC1 },
	{"PAD0_PADDLE1", Q3_K_PAD0_PADDLE1 },
	{"PAD0_PADDLE2", Q3_K_PAD0_PADDLE2 },
	{"PAD0_PADDLE3", Q3_K_PAD0_PADDLE3 },
	{"PAD0_PADDLE4", Q3_K_PAD0_PADDLE4 },
	{"PAD0_TOUCHPAD", Q3_K_PAD0_TOUCHPAD },

	{NULL, 0}
};

/*
Com_HexStrToInt (q_shared.c)
*/
static int Com_HexStrToInt( const char *str )
{
	if ( !str )
		return -1;

	// check for hex code
	if( str[ 0 ] == '0' && str[ 1 ] == 'x' && str[ 2 ] != '\0' )
	{
		int i, n = 0, len = (int)strlen( str );

		for( i = 2; i < len; i++ )
		{
			char digit;

			n *= 16;

			digit = tolower( str[ i ] );

			if( digit >= '0' && digit <= '9' )
				digit -= '0';
			else if( digit >= 'a' && digit <= 'f' )
				digit = digit - 'a' + 10;
			else
				return -1;

			n += digit;
		}

		return n;
	}

	return -1;
}

@implementation UDMenuKeyBindings {
	NSString *keys[Q3_MAX_KEYS];	// keys[].binding
}

/*
===================
Key_StringToKeynum

Returns a key number to be used to index keys[] by looking at
the given string.  Single ascii characters return themselves, while
the K_* names are matched up.

0x11 will be interpreted as raw hex, which will allow new controlers

to be configured even if they don't have defined names.
===================
*/
+ (int)keynumForString:(NSString *)string {
	const keyname_t	*kn;
	int			n;
	const char *str = string.UTF8String;

	if ( !str || !str[0] ) {
		return -1;
	}
	if ( !str[1] ) {
		return tolower( (unsigned char)str[0] );
	}

	// check for hex code
	n = Com_HexStrToInt( str );
	if ( n >= 0 && n < Q3_MAX_KEYS ) {
		return n;
	}

	// scan for a text match
	for ( kn=keynames ; kn->name ; kn++ ) {
		if ( !strcasecmp( str,kn->name ) )
			return kn->keynum;
	}

	return -1;
}

/*
===================
Key_KeynumToString

Returns a string (either a single ascii char, a K_* name, or a 0x11 hex string) for the
given keynum.
===================
*/
+ (NSString *)stringForKeynum:(int)keynum {
	const keyname_t	*kn;
	char	tinystr[5];
	int			i, j;

	if ( keynum == -1 ) {
		return @"<KEY NOT FOUND>";
	}

	if ( keynum < 0 || keynum >= Q3_MAX_KEYS ) {
		return @"<OUT OF RANGE>";
	}

	// check for printable ascii (don't use quote)
	if ( keynum > 32 && keynum < 127 && keynum != '"' && keynum != ';' ) {
		tinystr[0] = keynum;
		tinystr[1] = 0;
		return @(tinystr);
	}

	// check for a key string
	for ( kn=keynames ; kn->name ; kn++ ) {
		if (keynum == kn->keynum) {
			return @(kn->name);
		}
	}

	// make a hex string
	i = keynum >> 4;
	j = keynum & 15;

	tinystr[0] = '0';
	tinystr[1] = 'x';
	tinystr[2] = i > 9 ? i - 10 + 'a' : i + '0';
	tinystr[3] = j > 9 ? j - 10 + 'a' : j + '0';
	tinystr[4] = 0;

	return @(tinystr);
}

/*
===================
Key_SetBinding
===================
*/
- (void)setBinding:(NSString *)binding forKey:(int)keynum {
	if ( keynum < 0 || keynum >= Q3_MAX_KEYS ) {
		return;
	}
	keys[keynum] = [binding copy];
}

/*
===================
Key_GetBinding (Key_GetBindingBuf's: "" for none)
===================
*/
- (NSString *)bindingOfKey:(int)keynum {
	if ( keynum < 0 || keynum >= Q3_MAX_KEYS ) {
		return @"";
	}
	return keys[keynum] ?: @"";
}

/*
===================
Key_Unbind_f
===================
*/
- (void)unbind:(NSArray<NSString *> *)args {
	int		b;

	if (args.count != 2)
	{
		// Com_Printf ("unbind <key> : remove commands from a key\n");
		return;
	}

	b = [UDMenuKeyBindings keynumForString:args[1]];
	if (b==-1)
	{
		// Com_Printf ("\"%s\" isn't a valid key\n", Cmd_Argv(1));
		return;
	}

	[self setBinding:@"" forKey:b];
}

/*
===================
Key_Unbindall_f
===================
*/
- (void)unbindAll {
	int		i;

	for (i=0 ; i < Q3_MAX_KEYS; i++)
		if (keys[i])
			[self setBinding:@"" forKey:i];
}

/*
===================
Key_Bind_f
===================
*/
- (void)bind:(NSArray<NSString *> *)args {
	NSUInteger	c;
	int			b;

	c = args.count;

	if (c < 2)
	{
		// Com_Printf ("bind <key> [command] : attach a command to a key\n");
		return;
	}
	b = [UDMenuKeyBindings keynumForString:args[1]];
	if (b==-1)
	{
		// Com_Printf ("\"%s\" isn't a valid key\n", Cmd_Argv(1));
		return;
	}

	if (c == 2)
	{
		// (it prints the key's binding)
		return;
	}

	// copy the rest of the command line
	[self setBinding:[[args subarrayWithRange:NSMakeRange(2, c - 2)] componentsJoinedByString:@" "] forKey:b];
}

@end

typedef struct {
	const char	*command;
	int		defaultbind1;
	int		defaultbind2;
	int		bind1;
	int		bind2;
} bind_t;

static const bind_t g_bindingsDefaults[] =
{
	{"+scores",			 Q3_K_TAB,				-1,		-1, -1},
	{"+button2",		 Q3_K_ENTER,			-1,		-1, -1},
	{"+speed", 			 Q3_K_SHIFT,			-1,		-1,	-1},
	{"+forward", 		 Q3_K_UPARROW,		-1,		-1, -1},
	{"+back", 			 Q3_K_DOWNARROW,	-1,		-1, -1},
	{"+moveleft", 	 ',',					-1,		-1, -1},
	{"+moveright", 	 '.',					-1,		-1, -1},
	{"+moveup",			 Q3_K_SPACE,			-1,		-1, -1},
	{"+movedown",		 'c',					-1,		-1, -1},
	{"+left", 			 Q3_K_LEFTARROW,	-1,		-1, -1},
	{"+right", 			 Q3_K_RIGHTARROW,	-1,		-1, -1},
	{"+strafe", 		 Q3_K_ALT,				-1,		-1, -1},
	{"+lookup", 		 Q3_K_PGDN,				-1,		-1, -1},
	{"+lookdown", 	 Q3_K_DEL,				-1,		-1, -1},
	{"+mlook", 			 '/',					-1,		-1, -1},
	{"centerview", 	 Q3_K_END,				-1,		-1, -1},
	{"+zoom", 			 -1,						-1,		-1, -1},
	{"weapon 1",		 '1',					-1,		-1, -1},
	{"weapon 2",		 '2',					-1,		-1, -1},
	{"weapon 3",		 '3',					-1,		-1, -1},
	{"weapon 4",		 '4',					-1,		-1, -1},
	{"weapon 5",		 '5',					-1,		-1, -1},
	{"weapon 6",		 '6',					-1,		-1, -1},
	{"weapon 7",		 '7',					-1,		-1, -1},
	{"weapon 8",		 '8',					-1,		-1, -1},
	{"weapon 9",		 '9',					-1,		-1, -1},
	{"weapon 10",		 '0',					-1,		-1, -1},
	{"weapon 11",		 -1,					-1,		-1, -1},
	{"weapon 12",		 -1,					-1,		-1, -1},
	{"weapon 13",		 -1,					-1,		-1, -1},
	{"+attack", 		 Q3_K_CTRL,				-1,		-1, -1},
	{"weapprev",		 '[',					-1,		-1, -1},
	{"weapnext", 		 ']',					-1,		-1, -1},
	{"+button3", 		 Q3_K_MOUSE3,			-1,		-1, -1},
	{"+button4", 		 Q3_K_MOUSE4,			-1,		-1, -1},
	{"prevTeamMember", 'w',					-1,		-1, -1},
	{"nextTeamMember", 'r',					-1,		-1, -1},
	{"nextOrder", 't',					-1,		-1, -1},
	{"confirmOrder", 'y',					-1,		-1, -1},
	{"denyOrder", 'n',					-1,		-1, -1},
	{"taskOffense", 'o',					-1,		-1, -1},
	{"taskDefense", 'd',					-1,		-1, -1},
	{"taskPatrol", 'p',					-1,		-1, -1},
	{"taskCamp", 'c',					-1,		-1, -1},
	{"taskFollow", 'f',					-1,		-1, -1},
	{"taskRetrieve", 'v',					-1,		-1, -1},
	{"taskEscort", 'e',					-1,		-1, -1},
	{"taskOwnFlag", 'i',					-1,		-1, -1},
	{"taskSuicide", 'k',					-1,		-1, -1},
	{"tauntKillInsult", Q3_K_F1,			-1,		-1, -1},
	{"tauntPraise", Q3_K_F2,			-1,		-1, -1},
	{"tauntTaunt", Q3_K_F3,			-1,		-1, -1},
	{"tauntDeathInsult", Q3_K_F4,			-1,		-1, -1},
	{"tauntGauntlet", Q3_K_F5,			-1,		-1, -1},
	{"scoresUp", Q3_K_KP_PGUP,			-1,		-1, -1},
	{"scoresDown", Q3_K_KP_PGDN,			-1,		-1, -1},
	{"messagemode",  -1,					-1,		-1, -1},
	{"messagemode2", -1,						-1,		-1, -1},
	{"messagemode3", -1,						-1,		-1, -1},
	{"messagemode4", -1,						-1,		-1, -1}
};

static const int g_bindCount = (int)(sizeof(g_bindingsDefaults) / sizeof(g_bindingsDefaults[0]));

@implementation UDMenuControls {
	bind_t *g_bindings;
}

- (instancetype)init {
	self = [super init];
	if (self) {
		g_bindings = malloc(sizeof(g_bindingsDefaults));
		memcpy(g_bindings, g_bindingsDefaults, sizeof(g_bindingsDefaults));
	}
	return self;
}

- (void)dealloc {
	free(g_bindings);
}

/*
=================
Controls_GetKeyAssignment
=================
*/
static void Controls_GetKeyAssignment (UDMenuKeyBindings *keys, const char *command, int *twokeys)
{
	int		count;
	int		j;

	twokeys[0] = twokeys[1] = -1;
	count = 0;

	for ( j = 0; j < 256; j++ )
	{
		const char *b = [keys bindingOfKey:j].UTF8String;
		if ( *b == 0 ) {
			continue;
		}
		if ( !strcasecmp( b, command ) ) {
			twokeys[count] = j;
			count++;
			if (count == 2) {
				break;
			}
		}
	}
}

/*
=================
Controls_GetConfig
=================
*/
- (void)getConfig:(UDMenuKeyBindings *)keys {
	int		i;
	int		twokeys[2];

	// iterate each command, get its numeric binding
	for (i=0; i < g_bindCount; i++)
	{

		Controls_GetKeyAssignment(keys, g_bindings[i].command, twokeys);

		g_bindings[i].bind1 = twokeys[0];
		g_bindings[i].bind2 = twokeys[1];
	}
}

/*
=================
Controls_SetConfig
=================
*/
- (void)setConfig:(UDMenuKeyBindings *)keys {
	int		i;

	// iterate each command, get its numeric binding
	for (i=0; i < g_bindCount; i++)
	{

		if (g_bindings[i].bind1 != -1)
		{
			[keys setBinding:@(g_bindings[i].command) forKey:g_bindings[i].bind1];

			if (g_bindings[i].bind2 != -1)
				[keys setBinding:@(g_bindings[i].command) forKey:g_bindings[i].bind2];
		}
	}

	// DC->executeText(EXEC_APPEND, "in_restart\n"): the game's input
}

/*
BindingIDFromName
*/
- (int)idOfCommand:(NSString *)command {
	int i;
	const char *name = command.UTF8String ?: "";
	for (i=0; i < g_bindCount; i++)
	{
		if (strcasecmp(name, g_bindings[i].command) == 0) {
			return i;
		}
	}
	return -1;
}

/*
BindingFromName
*/
- (NSString *)nameOfBinding:(NSString *)command {
	int	i, b1, b2;
	const char *cvar = command.UTF8String ?: "";

	// iterate each command, set its default binding
	for (i=0; i < g_bindCount; i++)
	{
		if (strcasecmp(cvar, g_bindings[i].command) == 0) {
			b1 = g_bindings[i].bind1;
			if (b1 == -1) {
				break;
			}
			// DC->keynumToStringBuf( b1, g_nameBind1, 32 ), Q_strupr
			NSString *name = [UDMenuKeyBindings stringForKeynum:b1].uppercaseString;
			if (name.length > 31) name = [name substringToIndex:31];

			b2 = g_bindings[i].bind2;
			if (b2 != -1)
			{
				NSString *name2 = [UDMenuKeyBindings stringForKeynum:b2].uppercaseString;
				if (name2.length > 31) name2 = [name2 substringToIndex:31];
				name = [NSString stringWithFormat:@"%@ or %@", name, name2];
			}
			return name;
		}
	}
	return @"???";
}

/*
Item_Bind_HandleKey's K_BACKSPACE (and its key -1)
*/
- (void)unbindCommand:(NSString *)command keys:(UDMenuKeyBindings *)keys {
	int id = [self idOfCommand:command];
	if (id != -1) {
		if( g_bindings[id].bind1 != -1 ) {
			[keys setBinding:@"" forKey:g_bindings[id].bind1];
			g_bindings[id].bind1 = -1;
		}
		if( g_bindings[id].bind2 != -1 ) {
			[keys setBinding:@"" forKey:g_bindings[id].bind2];
			g_bindings[id].bind2 = -1;
		}
	}
}

/*
Item_Bind_HandleKey's key bound
*/
- (void)bindKey:(int)key toCommand:(NSString *)command keys:(UDMenuKeyBindings *)keys {
	int			id;
	int			i;

	if (key != -1)
	{

		for (i=0; i < g_bindCount; i++)
		{

			if (g_bindings[i].bind2 == key) {
				g_bindings[i].bind2 = -1;
			}

			if (g_bindings[i].bind1 == key)
			{
				g_bindings[i].bind1 = g_bindings[i].bind2;
				g_bindings[i].bind2 = -1;
			}
		}
	}


	id = [self idOfCommand:command];

	if (id != -1) {
		if (key == -1) {
			[self unbindCommand:command keys:keys];
		}
		else if (g_bindings[id].bind1 == -1) {
			g_bindings[id].bind1 = key;
		}
		else if (g_bindings[id].bind1 != key && g_bindings[id].bind2 == -1) {
			g_bindings[id].bind2 = key;
		}
		else {
			[keys setBinding:@"" forKey:g_bindings[id].bind1];
			[keys setBinding:@"" forKey:g_bindings[id].bind2];
			g_bindings[id].bind1 = key;
			g_bindings[id].bind2 = -1;
		}
	}
}

@end
