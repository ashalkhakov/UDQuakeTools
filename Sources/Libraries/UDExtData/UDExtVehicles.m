/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtVehicles.m — VEH_LoadVehicle, VEH_LoadVehWeapon and their
 * BG_ParseVehicleParm, BG_ParseVehWeaponParm (OpenJK's
 * codemp/game/bg_vehicleLoad.c; code/game/bg_vehicleLoad.cpp reads the
 * same, with two more fields), ported: what they read and print, not what
 * they make of it (the vehicle's info, the models, effects and sounds
 * registered).
 */

#import "UDExtFileReading.h"
#import "UDExtTables.h"
#include <stdio.h>
#include <string.h>

/// What a field's value is: its type's, a string by its name (the model, its
/// skins, the droid, a bone).
static UDExtValueKind UDValueKindOfField(const UDExtFieldRow *row, BOOL weapons) {
    switch (row->type) {
        case UDVF_IGNORE: return UDExtValueIgnored;
        case UDVF_INT: return UDExtValueInt;
        case UDVF_FLOAT: return UDExtValueFloat;
        case UDVF_VECTOR: return UDExtValueVector;
        case UDVF_BOOL: return UDExtValueBool;
        case UDVF_VEHTYPE: return UDExtValueVehicleType;
        case UDVF_ANIM: return UDExtValueAnim;
        case UDVF_WEAPON: return UDExtValueVehicleWeapon;
        case UDVF_MODEL: case UDVF_MODEL_CLIENT: return UDExtValueModel;
        case UDVF_EFFECT: case UDVF_EFFECT_CLIENT: return UDExtValueEffect;
        case UDVF_SHADER: case UDVF_SHADER_NOMIP: return UDExtValueShader;
        case UDVF_SOUND: case UDVF_SOUND_CLIENT: return UDExtValueSound;
        case UDVF_STRING: break;
    }
    if (!weapons) {
        if (!strcmp(row->name, "model")) return UDExtValueVehicleModel;   // models/players/<model>/model.glm
        if (!strcmp(row->name, "skin")) return UDExtValueSkins;
        if (!strcmp(row->name, "droidNPC")) return UDExtValueNPC;
        size_t length = strlen(row->name);
        if ((length > 4 && !strcmp(row->name + length - 4, "Bone")) || strstr(row->name, "ViewTag")) return UDExtValueBone;
    }
    return UDExtValueString;
}

NSArray<UDExtKey *> *UDExtVehicleKeys(BOOL weapons) {
    size_t count = 0;
    const UDExtFieldRow *rows = UDExtVehicleFieldRows(weapons, &count);
    NSArray<NSString *> *types = UDExtNamesOfValueKind(UDExtValueVehicleType, UDExtGameMultiplayer);
    NSMutableArray<UDExtKey *> *keys = [NSMutableArray arrayWithCapacity:count];
    for (size_t i = 0; i < count; i++) {
        UDExtValueKind kind = UDValueKindOfField(&rows[i], weapons);
        NSArray<NSString *> *names = kind == UDExtValueVehicleType ? types : nil;
        [keys addObject:UDExtMakeKey(@(rows[i].name), @[@(kind)], @(rows[i].summary), rows[i].games, names)];
    }
    return keys;
}

/// Q_LinearSearch( parmName, fields, … , vfieldcmp ), in @a game's table.
static const UDExtFieldRow *UDFindField(const char *parmName, BOOL weapons, UDExtGame game) {
    size_t count = 0;
    const UDExtFieldRow *rows = UDExtVehicleFieldRows(weapons, &count);
    for (size_t i = 0; i < count; i++) {
        if ((rows[i].games & game) && UDX_Same(parmName, rows[i].name)) return &rows[i];
    }
    return NULL;
}

@implementation UDExtFile (UDExtVehicles)

/// BG_ParseVehicleParm, BG_ParseVehWeaponParm: what of the value they
/// read, and print.
- (BOOL)_parseParm:(const char *)parmName value:(const char *)pValue weapons:(BOOL)weapons reader:(UDExtReader *)reader {
	const UDExtFieldRow *vehField;
	float	vec[3];
	int		_iFieldsRead = 0;
	char	value[1024];

	strncpy( value, pValue, sizeof(value) - 1 );
	value[sizeof(value) - 1] = 0;

	// Loop through possible parameters
	vehField = UDFindField( parmName, weapons, self.game );

	if ( !vehField )
		return NO;

	// found it
	switch( vehField->type )
	{
	case UDVF_VECTOR:
		_iFieldsRead = sscanf (value, "%f %f %f", &vec[0], &vec[1], &vec[2]);
		//assert(_iFieldsRead==3 );
		if (_iFieldsRead!=3)
		{
			[reader print:weapons ? @"^3BG_ParseVehWeaponParm: VEC3 sscanf() failed to read 3 floats ('angle' key bug?)\n"
			                      : @"^3BG_ParseVehicleParm: VEC3 sscanf() failed to read 3 floats ('angle' key bug?)\n"
			           at:NULL];
		}
		break;
	case UDVF_WEAPON:	// take string, resolve into index into VehWeaponParms
		// (VEH_VehWeaponIndexForName: the .vwp blocks of all the files,
		// not this one's)
		break;
	default:
		break;
	}

	return YES;
}

/// VEH_LoadVehicle's reading of the block named @a block's name.
- (BOOL)_readVehicle:(UDExtBlockBuilder *)block from:(const char *)p {
	UDExtReader *reader = block.reader;
	const char	*token;
	//we'll assume that no parm name is longer than 128
	char		parmName[128] = { 0 };
	// weap1, weap2, weapMuzzle1 … 10: kept, read after the block
	NSMutableArray<NSArray *> *deferred = [NSMutableArray array];
	const char	*value = NULL;
	const char	*vehicleName = block.name;

	NSUInteger mark = block.mark;
	token = UDX_COM_ParseExt( reader, &p, YES );
	if ( token[0] == 0 )
	{//barf
		return NO;
	}

	if ( !UDX_Same( token, "{" ) )
	{
		return NO;
	}
	[block noteBrace:mark];

	// parse the vehicle info block
	while ( 1 )
	{
		UDX_SkipRestOfLine( reader, &p );
		mark = block.mark;
		token = UDX_COM_ParseExt( reader, &p, YES );
		if ( !token[0] )
		{
			[reader print:[NSString stringWithFormat:@"^1ERROR: unexpected EOF while parsing Vehicle '%s'\n", vehicleName] at:p];
			return NO;
		}

		if ( UDX_Same( token, "}" ) )
		{
			[block noteBrace:mark];
			break;
		}
		strncpy( parmName, token, sizeof(parmName) - 1 );
		UDExtKey *key = [UDExtFile keyNamed:@(parmName) ofKind:UDExtKindVehicle game:self.game];
		value = UDX_COM_ParseExt( reader, &p, YES );
		if ( !value || !value[0] )
		{
			[reader print:[NSString stringWithFormat:@"^1ERROR: Vehicle token '%s' has no value!\n", parmName] at:p];
		}
		else if ( UDX_Same( "weap1", parmName ) || UDX_Same( "weap2", parmName )
		          || ( !strncasecmp( parmName, "weapMuzzle", 10 ) && atoi( parmName + 10 ) >= 1 && atoi( parmName + 10 ) <= 10
		               && UDFindField( parmName, NO, self.game ) ) )
		{//hmm, store this off because we don't want to call another one of these text parsing routines while we're in the middle of one...
			[deferred addObject:@[ @(parmName), @(value), reader.lastToken ?: block.nameToken ]];
		}
		else
		{
			if ( ![self _parseParm:parmName value:value weapons:NO reader:reader] )
			{
				[reader print:[NSString stringWithFormat:@"^1ERROR: Unknown Vehicle key/value pair '%s', '%s'!\n", parmName, value] at:p];
			}
		}
		[block addEntrySince:mark key:key];
	}
	// the weapons and muzzles, the last of each (weap1, weap2, weapMuzzle1 … 10 in turn)
	static const char *const order[12] = { "weap1", "weap2", "weapMuzzle1", "weapMuzzle2", "weapMuzzle3", "weapMuzzle4",
	                                     "weapMuzzle5", "weapMuzzle6", "weapMuzzle7", "weapMuzzle8", "weapMuzzle9", "weapMuzzle10" };
	for ( size_t i = 0; i < 12; i++ )
	{
		NSArray *last = nil;
		for ( NSArray *kept in deferred )
		{
			if ( UDX_Same( [kept[0] UTF8String], order[i] ) ) last = kept;
		}
		if ( last && ![self _parseParm:order[i] value:[last[1] cStringUsingEncoding:NSISOLatin1StringEncoding] weapons:NO reader:reader] )
		{
			[reader print:[NSString stringWithFormat:@"^1ERROR: Unknown Vehicle key/value pair '%s', '%@'!\n", order[i], last[1]] token:last[2]];
		}
	}
	return YES;
}

/// VEH_LoadVehWeapon's reading of the block named @a block's name.
- (BOOL)_readVehicleWeapon:(UDExtBlockBuilder *)block from:(const char *)p {
	UDExtReader *reader = block.reader;
	const char	*token;
	char		parmName[128];//we'll assume that no parm name is longer than 128
	const char	*value;
	const char	*vehWeaponName = block.name;

	NSUInteger mark = block.mark;
	token = UDX_COM_ParseExt( reader, &p, YES );
	if ( token[0] == 0 )
	{//barf
		return NO;
	}

	if ( !UDX_Same( token, "{" ) )
	{
		return NO;
	}
	[block noteBrace:mark];

	// parse the vehWeapon info block
	while ( 1 )
	{
		UDX_SkipRestOfLine( reader, &p );
		mark = block.mark;
		token = UDX_COM_ParseExt( reader, &p, YES );
		if ( !token[0] )
		{
			[reader print:[NSString stringWithFormat:@"^1ERROR: unexpected EOF while parsing Vehicle Weapon '%s'\n", vehWeaponName] at:p];
			return NO;
		}

		if ( UDX_Same( token, "}" ) )
		{
			[block noteBrace:mark];
			break;
		}
		strncpy( parmName, token, sizeof(parmName) - 1 );
		parmName[sizeof(parmName) - 1] = 0;
		UDExtKey *key = [UDExtFile keyNamed:@(parmName) ofKind:UDExtKindVehicleWeapon game:self.game];
		value = UDX_COM_ParseExt( reader, &p, YES );
		if ( !value || !value[0] )
		{
			[reader print:[NSString stringWithFormat:@"^1ERROR: Vehicle Weapon token '%s' has no value!\n", parmName] at:p];
		}
		else
		{
			if ( ![self _parseParm:parmName value:value weapons:YES reader:reader] )
			{
				[reader print:[NSString stringWithFormat:@"^1ERROR: Unknown Vehicle Weapon key/value pair '%s','%s'!\n", parmName, value] at:p];
			}
		}
		[block addEntrySince:mark key:key];
	}
	return YES;
}

@end
