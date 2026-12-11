/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtSabers.m — WP_SaberParseParms and its Saber_Parse… functions
 * (OpenJK's codemp/game/bg_saberLoad.c, code/game/wp_saberLoad.cpp),
 * ported: what they read and print, not the saberInfo_t they fill.
 *
 * Each keyword's function reads one value and stores it; what it reads is
 * in UDExtSaberKeyTable (Scripts/gen-ext-data-tables.py writes it from the
 * functions, each of a shape it knows): a string (COM_ParseString, which
 * never fails), an int (COM_ParseInt; where the line has none, the rest
 * of it skipped), a float (COM_ParseFloat; some skip the line then, some
 * do not), the line skipped; Saber_ParseNumBlades' range is checked here.
 */

#import "UDExtFileReading.h"
#import "UDExtTables.h"

#define UD_MAX_BLADES 8

NSArray<UDExtKey *> *UDExtSaberKeys(void) {
    size_t count = 0;
    const UDExtSaberRow *rows = UDExtSaberRows(&count);
    NSMutableArray<UDExtKey *> *keys = [NSMutableArray arrayWithCapacity:count];
    for (size_t i = 0; i < count; i++) {
        const UDExtSaberRow *row = &rows[i];
        // a keyword the games read alike is one key; one they read
        // differently (onInWater: a flag, or the line skipped), one each
        UDExtGame games = (row->readSP != UDExtSaberReadNone ? UDExtGameSinglePlayer : 0)
                        | (row->readMP != UDExtSaberReadNone ? UDExtGameMultiplayer : 0);
        // (or looks up in its own table: a force power's FP_ names)
        NSArray<NSString *> *namesSP = UDExtNamesOfValueKind(row->kindSP, UDExtGameSinglePlayer);
        NSArray<NSString *> *namesMP = UDExtNamesOfValueKind(row->kindMP, UDExtGameMultiplayer);
        BOOL sameNames = namesSP == namesMP || [namesSP isEqualToArray:namesMP];
        if (games == UDExtGameBoth && (row->kindSP != row->kindMP || !sameNames)) {
            [keys addObject:UDExtMakeKey(@(row->name), @[@(row->kindSP)], @"", UDExtGameSinglePlayer, namesSP)];
            [keys addObject:UDExtMakeKey(@(row->name), @[@(row->kindMP)], @"", UDExtGameMultiplayer, namesMP)];
            continue;
        }
        UDExtValueKind kind = games & UDExtGameMultiplayer ? row->kindMP : row->kindSP;
        UDExtGame namesOf = games & UDExtGameMultiplayer ? UDExtGameMultiplayer : UDExtGameSinglePlayer;
        [keys addObject:UDExtMakeKey(@(row->name), @[@(kind)], @"", games, UDExtNamesOfValueKind(kind, namesOf))];
    }
    return keys;
}

/// KeywordHash_Find: the game's keyword @a token, NULL for none.
static const UDExtSaberRow *UDFindSaberKeyword(const char *token, UDExtGame game) {
    size_t count = 0;
    const UDExtSaberRow *rows = UDExtSaberRows(&count);
    for (size_t i = 0; i < count; i++) {
        UDExtSaberRead read = game == UDExtGameSinglePlayer ? rows[i].readSP : rows[i].readMP;
        if (read != UDExtSaberReadNone && UDX_Same(token, rows[i].name)) return &rows[i];
    }
    return NULL;
}

@implementation UDExtFile (UDExtSabers)

/// The keyword's function (key->func( saber, &p )): what it reads.
- (void)_parseSaberKeyword:(UDExtSaberRead)read block:(UDExtBlockBuilder *)block p:(const char **)p {
	UDExtReader *reader = block.reader;
	const char *value;
	int n;
	float f;

	switch ( read )
	{
	case UDExtSaberReadNone:
		break;
	case UDExtSaberReadString:
		if ( UDX_COM_ParseString( reader, p, &value ) )
			return;
		break;
	case UDExtSaberReadInt:
		if ( UDX_COM_ParseInt( reader, p, &n ) ) {
			UDX_SkipRestOfLine( reader, p );
			return;
		}
		break;
	case UDExtSaberReadFloat:
		if ( UDX_COM_ParseFloat( reader, p, &f ) )
			return;
		break;
	case UDExtSaberReadFloatSkip:
		if ( UDX_COM_ParseFloat( reader, p, &f ) ) {
			UDX_SkipRestOfLine( reader, p );
			return;
		}
		break;
	case UDExtSaberReadSkipLine:
		UDX_SkipRestOfLine( reader, p );
		break;
	case UDExtSaberReadNumBlades:	// Saber_ParseNumBlades
		if ( UDX_COM_ParseInt( reader, p, &n ) ) {
			UDX_SkipRestOfLine( reader, p );
			return;
		}
		if ( n < 1 || n > UD_MAX_BLADES ) {
			// Com_Error( ERR_DROP, … ): the game stops there
			[reader print:[NSString stringWithFormat:@"^1WP_SaberParseParms: saber %s has illegal number of blades (%d) max: %d",
			               block.name, n, UD_MAX_BLADES] at:*p];
			return;
		}
		break;
	}
}

/// WP_SaberParseParms' reading of the saber @a block names.
- (BOOL)_readSaber:(UDExtBlockBuilder *)block from:(const char *)p {
	UDExtReader *reader = block.reader;
	const char	*token;
	const char	*useSaber = block.name;
	BOOL sp = self.game == UDExtGameSinglePlayer;

	[reader beginParseSession:@"saberinfo"];
	NSUInteger mark = block.mark;
	if ( UDX_BG_ParseLiteral( reader, &p, "{" ) )
		return NO;
	[block noteBrace:mark];

	// parse the saber info block
	while ( 1 ) {
		mark = block.mark;
		token = UDX_COM_ParseExt( reader, &p, YES );
		if ( !token[0] ) {
			[reader print:[NSString stringWithFormat:@"^1ERROR: unexpected EOF while parsing '%s' (WP_SaberParseParms)\n", useSaber] at:p];
			return NO;
		}

		if ( UDX_Same( token, "}" ) ) {
			[block noteBrace:mark];
			break;
		}

		const UDExtSaberRow *key = UDFindSaberKeyword( token, self.game );
		if ( key ) {
			[self _parseSaberKeyword:sp ? key->readSP : key->readMP block:block p:&p];
			[block addEntrySince:mark key:[UDExtFile keyNamed:@(key->name) ofKind:UDExtKindSaber game:self.game]];
			continue;
		}

		if ( sp ) {
			[reader print:[NSString stringWithFormat:@"WARNING: unknown keyword '%s' while parsing '%s'\n", token, useSaber] at:p];
		} else {
			[reader print:[NSString stringWithFormat:@"WARNING: unknown keyword '%s' while parsing saber '%s'\n", token, useSaber] at:p];
		}
		UDX_SkipRestOfLine( reader, &p );
		[block addEntrySince:mark key:nil];
	}

	return YES;
}

@end
