/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtDat.m — single player's weapons.dat and items.dat (OpenJK's
 * code/game/g_weaponLoad.cpp, g_itemLoad.cpp), ported: WP_ParseParms and
 * IT_ParseParms read the file's blocks, each '{' found at the top the start
 * of one, and the keys in it with their WPN_ and IT_ functions, which
 * UDExtWeaponsDatKeyTable and UDExtItemsDatKeyTable say the reading of
 * (Scripts/gen-ext-data-tables.py writes them from the functions).
 *
 * A block has no name of its own: the game sets the weapon, the ammo or the
 * item the keys after it are of by weapontype, ammo or itemname, whose
 * value names the block here.
 */

#import "UDExtFileReading.h"
#import "UDExtTables.h"
#include <string.h>

NSArray<UDExtKey *> *UDExtDatKeys(BOOL items) {
    size_t count = 0;
    const UDExtDatRow *rows = UDExtDatRows(items, &count);
    NSMutableArray<UDExtKey *> *keys = [NSMutableArray arrayWithCapacity:count];
    for (size_t i = 0; i < count; i++) {
        NSArray<NSString *> *names = nil;
        if (rows[i].names) {
            NSMutableArray<NSString *> *list = [NSMutableArray arrayWithCapacity:rows[i].nameCount];
            for (size_t n = 0; n < rows[i].nameCount; n++) [list addObject:@(rows[i].names[n])];
            names = list;
        }
        [keys addObject:UDExtMakeKey(@(rows[i].name), @[@(rows[i].kind)], @"", UDExtGameSinglePlayer, names)];
    }
    return keys;
}

/// The keys whose value names the block they are in.
static BOOL UDNamesTheBlock(const char *key) {
    return UDX_Same(key, "weapontype") || UDX_Same(key, "ammo") || UDX_Same(key, "itemname");
}

@implementation UDExtFile (UDExtDat)

/// A WPN_ or IT_ function, as @a row says it reads.
- (void)_readDatRow:(const UDExtDatRow *)row reader:(UDExtReader *)reader holdBuf:(const char **)holdBuf {
	const char *tokenStr;
	int tokenInt;
	float tokenFlt;

	switch ( row->read )
	{
	case UDExtDatReadString:
		if ( UDX_COM_ParseString( reader, holdBuf, &tokenStr ) )
		{
			return;
		}
		if ( row->maxLength && strlen( tokenStr ) + 1 > (size_t)row->maxLength )
		{
			[reader print:[NSString stringWithFormat:@(row->lengthMessage), tokenStr] at:*holdBuf];
		}
		if ( row->names )
		{
			for ( size_t i = 0; i < row->nameCount; i++ )
			{
				if ( UDX_Same( tokenStr, row->names[i] ) )
				{
					return;
				}
			}
			[reader print:[NSString stringWithFormat:@(row->namesMessage), tokenStr] at:*holdBuf];
		}
		return;
	case UDExtDatReadInt:
		if ( UDX_COM_ParseInt( reader, holdBuf, &tokenInt ) )
		{
			UDX_SkipRestOfLine( reader, holdBuf );
			return;
		}
		if ( row->check.check == UDExtNPCCheckOutside && ( tokenInt < row->check.a || tokenInt > row->check.b ) )
		{
			[reader print:[NSString stringWithFormat:@(row->check.message), tokenInt] at:*holdBuf];
		}
		return;
	case UDExtDatReadFloat:
		// missileLight checks tokenFlt where there is no number too, not
		// set then: what it prints is not known
		if ( UDX_COM_ParseFloat( reader, holdBuf, &tokenFlt ) )
		{
			UDX_SkipRestOfLine( reader, holdBuf );
			return;
		}
		if ( row->check.check == UDExtNPCCheckOutside && ( tokenFlt < row->check.a || tokenFlt > row->check.b ) )
		{
			[reader print:[NSString stringWithFormat:@(row->check.message), tokenFlt] at:*holdBuf];
		}
		return;
	case UDExtDatReadInts3:
		for ( int i = 0; i < 3; ++i )
		{
			if ( UDX_COM_ParseInt( reader, holdBuf, &tokenInt ) )
			{
				UDX_SkipRestOfLine( reader, holdBuf );
				return;
			}
		}
		return;
	case UDExtDatReadFloats3:
		for ( int i = 0; i < 3; ++i )
		{
			if ( UDX_COM_ParseFloat( reader, holdBuf, &tokenFlt ) )
			{
				UDX_SkipRestOfLine( reader, holdBuf );
				continue;
			}
			if ( row->check.check == UDExtNPCCheckOutside && ( tokenFlt < row->check.a || tokenFlt > row->check.b ) )
			{
				[reader print:[NSString stringWithFormat:@(row->check.message), tokenFlt] at:*holdBuf];
				continue;
			}
		}
		return;
	case UDExtDatReadSkipLine:
		UDX_SkipRestOfLine( reader, holdBuf );
		return;
	}
}

/// WP_ParseWeaponParms, IT_ParseWeaponParms: a block's keys, after its '{'.
/// Where the file ends before its '}', the game reads "" for ever, saying
/// so each time (with items.dat, skipping the rest of a line that is not
/// there): said once here, and the block is not taken.
- (BOOL)_readDatBlock:(UDExtBlockBuilder *)block holdBuf:(const char **)holdBuf {
	BOOL items = self.kind == UDExtKindItems;
	UDExtReader *reader = block.reader;
	size_t count = 0;
	const UDExtDatRow *rows = UDExtDatRows( items, &count );
	const char *token;

	while ( 1 )
	{
		NSUInteger mark = block.mark;
		token = UDX_COM_ParseExt( reader, holdBuf, YES );

		if ( UDX_Same( token, "}" ) )	// End of data for this weapon
		{
			[block noteBrace:mark];
			return YES;
		}

		BOOL atEnd = !token[0] && !*holdBuf;
		// Loop through possible parameters
		const UDExtDatRow *row = NULL;
		for ( size_t i = 0; i < count; ++i )
		{
			if ( UDX_Same( token, rows[i].name ) )
			{
				row = &rows[i];
				break;
			}
		}

		if ( row )	// Find parameter???
		{
			NSString *value = nil;
			NSUInteger before = reader.tokens.count;
			[self _readDatRow:row reader:reader holdBuf:holdBuf];
			if ( UDNamesTheBlock( row->name ) && reader.tokens.count > before && block.blockName == nil )
			{
				value = reader.tokens[before].text;
				if ( [value hasPrefix:@"\""] && value.length >= 2 )
				{
					value = [value substringWithRange:NSMakeRange(1, value.length - 2)];
				}
				block.blockName = value;
			}
			[block addEntrySince:mark key:[UDExtFile keyNamed:@(row->name) ofKind:self.kind game:UDExtGameSinglePlayer]];
			continue;
		}
		if ( items )
		{
			[reader print:[NSString stringWithFormat:@"^3WARNING: bad parameter in external item data '%s'\n", token] at:*holdBuf];
			UDX_SkipRestOfLine( reader, holdBuf );
		}
		else
		{
			[reader print:[NSString stringWithFormat:@"^3WARNING: bad parameter in external weapon data '%s'\n", token] at:*holdBuf];
		}
		if ( atEnd )
		{
			return NO;
		}
		[block addEntrySince:mark key:nil];
	}
}

- (UDExtBlock *)_datBlockOpenedBy:(UDConfigToken *)open reader:(UDExtReader *)reader holdBuf:(const char **)holdBuf {
	UDExtBlockBuilder *block = [[UDExtBlockBuilder alloc] initWithNameToken:open reader:reader];
	block.openToken = open;
	block.valid = [self _readDatBlock:block holdBuf:holdBuf];
	NSUInteger end = *holdBuf ? [reader locationOf:*holdBuf] : self.text.length;
	return [block blockEndingAt:end];
}

/// WP_ParseParms, IT_ParseParms: the blocks, each '{' at the top; what is
/// not one is passed over.
- (void)_readDat {
	UDExtReader *reader = [[UDExtReader alloc] initWithText:self.text parseName:@""];
	reader.singlePlayer = YES;
	NSMutableArray<UDExtBlock *> *blocks = [NSMutableArray array];
	const char *holdBuf = reader.start;
	const char *token;

	[reader beginParseSession:@""];
	while ( holdBuf )
	{
		NSUInteger mark = reader.tokens.count;
		token = UDX_COM_ParseExt( reader, &holdBuf, YES );

		if ( UDX_Same( token, "{" ) )
		{
			[blocks addObject:[self _datBlockOpenedBy:[reader tokensSince:mark].firstObject reader:reader holdBuf:&holdBuf]];
		}
	}
	[self _setBlocks:blocks problems:reader.problems];
}

@end
