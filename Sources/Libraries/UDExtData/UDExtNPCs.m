/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtNPCs.m — NPC_ParseParms' reading of an NPC's block (OpenJK's
 * codemp/game/NPC_stats.c, code/game/NPC_stats.cpp), ported: what it reads
 * and prints, as when an NPC is spawned (not the player: parsingPlayer is
 * false), not what it makes of it.
 *
 * Most of its branches read one value and check it: UDExtNPCKeyTable
 * (Scripts/gen-ext-data-tables.py writes it from them, each of a shape it
 * knows) says what each reads, its checks and what it prints where one
 * fails. The others are here: customRGBA, scale and the xyz scales (their
 * notes in multiplayer), class, fullName, the force powers (FPTable's
 * names), single player's saberColor, saberLength and saberRadius
 * families (a blade's number after the name). Not here: what depends on
 * how the NPC is spawned (class CLASS_VEHICLE's error without a vehicle),
 * and what a build without FINAL_BUILD prints (fullName's warning).
 */

#import "UDExtFileReading.h"
#import "UDExtTables.h"
#include <stdlib.h>
#include <string.h>

/// customRGBA's names of random colours.
static const char *const UDRGBANames[] = { "random", "random1", "jedi_hf", "jedi_hm", "jedi_kdm", "jedi_rm", "jedi_tf", "jedi_zf" };

/// Single player's families read by a prefix (Q_stricmpn): a colour's,
/// or a length's or radius' (a float, capped without a word).
typedef struct {
    const char *prefix;
    BOOL color;
} UDSaberFamily;

static const UDSaberFamily UDSaberFamilies[] = {
    { "saberColor", YES }, { "saber2Color", YES },
    { "saberLength", NO }, { "saber2Length", NO },
    { "saberRadius", NO }, { "saber2Radius", NO },
};

#define UD_COUNT(a) (sizeof(a) / sizeof((a)[0]))

/// The family @a token is one of in single player (Q_stricmpn), NULL for none.
static const UDSaberFamily *UDSaberFamilyOf(const char *token) {
    for (size_t i = 0; i < UD_COUNT(UDSaberFamilies); i++) {
        if (!strncasecmp(token, UDSaberFamilies[i].prefix, strlen(UDSaberFamilies[i].prefix))) return &UDSaberFamilies[i];
    }
    return NULL;
}

/// What a hand-ported key's value is.
static UDExtValueKind UDHandPortedKind(const char *name) {
    if (!strcmp(name, "customRGBA")) return UDExtValueRGBA;
    if (!strcmp(name, "class")) return UDExtValueClass;
    if (!strcmp(name, "fullName")) return UDExtValueString;
    return UDExtValueInt;   // scale, scaleX, scaleY, scaleZ
}

NSArray<UDExtKey *> *UDExtNPCKeys(void) {
    size_t count = 0;
    const UDExtNPCRow *rows = UDExtNPCRows(&count);
    NSMutableArray<UDExtKey *> *keys = [NSMutableArray arrayWithCapacity:count + 40];
    for (size_t i = 0; i < count; i++) {
        const UDExtNPCRow *row = &rows[i];
        UDExtGame games = (row->readSP != UDExtNPCReadAbsent ? UDExtGameSinglePlayer : 0)
                        | (row->readMP != UDExtNPCReadAbsent ? UDExtGameMultiplayer : 0);
        // single player reads the saber families by their prefix
        const UDSaberFamily *family = UDSaberFamilyOf(row->name);
        if (family && row->readSP == UDExtNPCReadAbsent) games |= UDExtGameSinglePlayer;
        UDExtValueKind kindSP = row->handPorted ? UDHandPortedKind(row->name) : row->kindSP;
        UDExtValueKind kindMP = row->handPorted ? UDHandPortedKind(row->name) : row->kindMP;
        if (family && row->readSP == UDExtNPCReadAbsent) kindSP = family->color ? UDExtValueSaberColor : UDExtValueFloat;
        // a key each game reads as a different thing (or looks up in its own
        // table: playerTeam's TEAM_ and NPCTEAM_ names) is each game's own
        NSArray<NSString *> *namesSP = UDExtNamesOfValueKind(kindSP, UDExtGameSinglePlayer);
        NSArray<NSString *> *namesMP = UDExtNamesOfValueKind(kindMP, UDExtGameMultiplayer);
        BOOL sameNames = namesSP == namesMP || [namesSP isEqualToArray:namesMP];
        if (games == UDExtGameBoth && (kindSP != kindMP || !sameNames)) {
            [keys addObject:UDExtMakeKey(@(row->name), @[@(kindSP)], @"", UDExtGameSinglePlayer, namesSP)];
            [keys addObject:UDExtMakeKey(@(row->name), @[@(kindMP)], @"", UDExtGameMultiplayer, namesMP)];
            continue;
        }
        UDExtValueKind kind = games & UDExtGameMultiplayer ? kindMP : kindSP;
        UDExtGame namesOf = games & UDExtGameMultiplayer ? UDExtGameMultiplayer : UDExtGameSinglePlayer;
        [keys addObject:UDExtMakeKey(@(row->name), @[@(kind)], @"", games, UDExtNamesOfValueKind(kind, namesOf))];
    }
    // the force powers: a level each, 0 to 5
    for (NSNumber *game in @[@(UDExtGameSinglePlayer), @(UDExtGameMultiplayer)]) {
        UDExtGame g = game.unsignedIntegerValue;
        for (NSString *power in UDExtNamesOfValueKind(UDExtValueForcePower, g)) {
            BOOL both = [UDExtNamesOfValueKind(UDExtValueForcePower, UDExtGameSinglePlayer) containsObject:power]
                     && [UDExtNamesOfValueKind(UDExtValueForcePower, UDExtGameMultiplayer) containsObject:power];
            if (both && g == UDExtGameMultiplayer) continue;
            [keys addObject:UDExtMakeKey(power, @[@(UDExtValueInt)], @"the force power's level, 0 to 5",
                                         both ? UDExtGameBoth : g, nil)];
        }
    }
    return keys;
}

/// The game's row of @a token, NULL where it has none.
static const UDExtNPCRow *UDFindNPCKey(const char *token, UDExtGame game) {
    size_t count = 0;
    const UDExtNPCRow *rows = UDExtNPCRows(&count);
    for (size_t i = 0; i < count; i++) {
        UDExtNPCRead read = game == UDExtGameSinglePlayer ? rows[i].readSP : rows[i].readMP;
        if (read != UDExtNPCReadAbsent && UDX_Same(token, rows[i].name)) return &rows[i];
    }
    return NULL;
}

@interface UDExtFile (UDExtNPCsPrivate)
- (BOOL)_isForcePower:(const char *)token;
@end

@implementation UDExtFile (UDExtNPCs)

/// Com_Printf / gi.Printf of a branch's message: the key, the NPC's name.
- (void)_npcPrint:(const char *)format token:(const char *)token name:(const char *)NPCName reader:(UDExtReader *)reader p:(const char *)p {
	NSString *message = [[NSString alloc] initWithFormat:@(format), token, NPCName];
	[reader print:message at:p];
}

/// A branch the table says how to read.
- (void)_readNPCRow:(const UDExtNPCRow *)row token:(const char *)token name:(const char *)NPCName
             reader:(UDExtReader *)reader p:(const char **)p {
	BOOL sp = self.game == UDExtGameSinglePlayer;
	UDExtNPCRead read = sp ? row->readSP : row->readMP;
	const UDExtNPCCheckRow *checks = sp ? row->checksSP : row->checksMP;
	const char *value;
	int n = 0;
	float f = 0;
	double v = 0;

	switch ( read )
	{
	case UDExtNPCReadString:
		if ( UDX_COM_ParseString( reader, p, &value ) )
		{
			return;
		}
		return;
	case UDExtNPCReadInt:
		if ( UDX_COM_ParseInt( reader, p, &n ) )
		{
			return;
		}
		v = n;
		break;
	case UDExtNPCReadIntSkip:
		if ( UDX_COM_ParseInt( reader, p, &n ) )
		{
			UDX_SkipRestOfLine( reader, p );
			return;
		}
		v = n;
		break;
	case UDExtNPCReadFloatSkip:
		if ( UDX_COM_ParseFloat( reader, p, &f ) )
		{
			UDX_SkipRestOfLine( reader, p );
			return;
		}
		v = f;
		break;
	case UDExtNPCReadSkipLine:
		UDX_SkipRestOfLine( reader, p );
		return;
	case UDExtNPCReadAbsent:
	case UDExtNPCReadNone:
		return;
	}
	for ( int i = 0; i < 2; i++ )
	{
		const UDExtNPCCheckRow *check = &checks[i];
		BOOL failed = NO;
		switch ( check->check )
		{
		case UDExtNPCCheckNone: break;
		case UDExtNPCCheckLess: failed = v < check->a; break;
		case UDExtNPCCheckLessOrEqual: failed = v <= check->a; break;
		case UDExtNPCCheckOutside: failed = v < check->a || v > check->b; break;
		}
		if ( failed )
		{
			[self _npcPrint:check->message token:token name:NPCName reader:reader p:*p];
			return;
		}
	}
}

/// The branches ported by hand: customRGBA, scale, scaleX, scaleY, scaleZ,
/// class, fullName.
- (void)_readNPCHandPorted:(const char *)token name:(const char *)NPCName reader:(UDExtReader *)reader p:(const char **)p {
	BOOL sp = self.game == UDExtGameSinglePlayer;
	const char *value;
	int n;

	if ( UDX_Same( token, "customRGBA" ) )
	{
		if ( UDX_COM_ParseString( reader, p, &value ) )
		{
			return;
		}
		for ( size_t i = 0; i < UD_COUNT(UDRGBANames); i++ )
		{
			if ( UDX_Same( value, UDRGBANames[i] ) )
			{
				return;	// a random colour of the name's
			}
		}
		// customRGBA[0]=atoi(value), then the other three
		for ( int i = 1; i < 4; i++ )
		{
			if ( UDX_COM_ParseInt( reader, p, &n ) )
			{
				return;
			}
		}
		return;
	}

	if ( UDX_Same( token, "scale" ) )
	{
		if ( UDX_COM_ParseInt( reader, p, &n ) )
		{
			UDX_SkipRestOfLine( reader, p );
			return;
		}
		if ( n < 0 )
		{
			[self _npcPrint:"bad %s in NPC '%s'\n" token:token name:NPCName reader:reader p:*p];
			return;
		}
		if ( !sp && n != 100 && n >= 1024 )
		{
			[reader print:@"WARNING: MP does not support scaling up to or over 1024%\n" at:*p];
		}
		return;
	}

	if ( UDX_Same( token, "scaleX" ) || UDX_Same( token, "scaleY" ) || UDX_Same( token, "scaleZ" ) )
	{
		if ( UDX_COM_ParseInt( reader, p, &n ) )
		{
			UDX_SkipRestOfLine( reader, p );
			return;
		}
		if ( n < 0 )
		{
			[self _npcPrint:"bad %s in NPC '%s'\n" token:token name:NPCName reader:reader p:*p];
			return;
		}
		if ( !sp && n != 100 )
		{
			[reader print:@"MP doesn't support xyz scaling, use 'scale'.\n" at:*p];
		}
		return;
	}

	// class: GetIDForString( ClassTable, value ); fullName: read (single
	// player's warning is not in the game's final build)
	if ( UDX_COM_ParseString( reader, p, &value ) )
	{
		return;
	}
}

/// Single player's families read by a prefix: a blade's number after it.
- (void)_readNPCSaberFamily:(const UDSaberFamily *)family token:(const char *)token name:(const char *)NPCName
                     reader:(UDExtReader *)reader p:(const char **)p {
	const char *value;
	float f;
	int n;
	size_t length = strlen( family->prefix );

	if ( strlen( token ) == length )
	{
		n = -1;	// all the blades
	}
	else if ( strlen( token ) == length + 1 )
	{
		n = atoi( &token[length] ) - 1;
		if ( n > 7 || n < 1 )
		{
			[reader print:[NSString stringWithFormat:@"^3WARNING: bad %s '%s' in %s\n", family->prefix, token, NPCName] at:*p];
			return;
		}
	}
	else
	{
		[reader print:[NSString stringWithFormat:@"^3WARNING: bad %s '%s' in %s\n", family->prefix, token, NPCName] at:*p];
		return;
	}
	if ( family->color )
	{
		if ( UDX_COM_ParseString( reader, p, &value ) )
		{
			return;
		}
		return;	// TranslateSaberColor( value )
	}
	if ( UDX_COM_ParseFloat( reader, p, &f ) )
	{
		UDX_SkipRestOfLine( reader, p );
		return;
	}
	// capped at the family's least, without a word
}

/// NPC_ParseParms' reading of the NPC @a block names.
- (BOOL)_readNPC:(UDExtBlockBuilder *)block from:(const char *)p {
	UDExtReader *reader = block.reader;
	const char *token;
	const char *NPCName = block.name;
	BOOL sp = self.game == UDExtGameSinglePlayer;

	[reader beginParseSession:sp ? @"" : [NSString stringWithFormat:@"NPC_ParseParms(%s)", NPCName]];
	NSUInteger mark = block.mark;
	if ( UDX_BG_ParseLiteral( reader, &p, "{" ) )
	{
		return NO;
	}
	[block noteBrace:mark];

	// parse the NPC info block
	while ( 1 )
	{
		mark = block.mark;
		token = UDX_COM_ParseExt( reader, &p, YES );
		if ( !token[0] )
		{
			[reader print:[NSString stringWithFormat:@"^1ERROR: unexpected EOF while parsing '%s'\n", NPCName] at:p];
			return NO;
		}

		if ( UDX_Same( token, "}" ) )
		{
			[block noteBrace:mark];
			break;
		}

		UDExtKey *key = [UDExtFile keyNamed:@(token) ofKind:UDExtKindNPC game:self.game];
		const UDExtNPCRow *row = UDFindNPCKey( token, self.game );
		const UDSaberFamily *family = sp ? UDSaberFamilyOf( token ) : NULL;
		if ( row && row->handPorted )
		{
			[self _readNPCHandPorted:token name:NPCName reader:reader p:&p];
		}
		else if ( row )
		{
			[self _readNPCRow:row token:token name:NPCName reader:reader p:&p];
		}
		else if ( family )
		{
			[self _readNPCSaberFamily:family token:token name:NPCName reader:reader p:&p];
		}
		else if ( [self _isForcePower:token] )
		{
			//force powers: a level, capped at 0 to 5
			int n;
			if ( UDX_COM_ParseInt( reader, &p, &n ) )
			{
				UDX_SkipRestOfLine( reader, &p );
			}
		}
		else
		{
			[reader print:[NSString stringWithFormat:@"WARNING: unknown keyword '%s' while parsing '%s'\n", token, NPCName] at:p];
			UDX_SkipRestOfLine( reader, &p );
			key = nil;
		}
		[block addEntrySince:mark key:key];
	}
	return YES;
}

/// GetIDForString( FPTable, token ): the game's force power (case ignored).
- (BOOL)_isForcePower:(const char *)token {
	for (NSString *power in UDExtNamesOfValueKind(UDExtValueForcePower, self.game)) {
		if (UDX_Same(token, power.UTF8String)) return YES;
	}
	return NO;
}

@end
