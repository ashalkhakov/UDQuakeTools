/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtTables.h — not public: the games' tables the readers read by
 * (UDExtDataTables.inc, which Scripts/gen-ext-data-tables.py writes from
 * OpenJK's sources), and the names a value is looked up in.
 */

#import "UDExtFile.h"

NS_ASSUME_NONNULL_BEGIN

/// vehFieldType_t (bg_vehicleLoad).
typedef enum {
    UDVF_IGNORE,
    UDVF_INT,
    UDVF_FLOAT,
    UDVF_STRING,        // string on disk, pointer in memory
    UDVF_VECTOR,
    UDVF_BOOL,
    UDVF_VEHTYPE,
    UDVF_ANIM,
    UDVF_WEAPON,        // take string, resolve into index into VehWeaponParms
    UDVF_MODEL,         // take the string, get the G_ModelIndex
    UDVF_MODEL_CLIENT,  // (cgame only) take the string, get the G_ModelIndex
    UDVF_EFFECT,        // take the string, get the G_EffectIndex
    UDVF_EFFECT_CLIENT, // (cgame only) take the string, get the index
    UDVF_SHADER,        // (cgame only) take the string, call trap->R_RegisterShader
    UDVF_SHADER_NOMIP,  // (cgame only) take the string, call trap->R_RegisterShaderNoMip
    UDVF_SOUND,         // take the string, get the G_SoundIndex
    UDVF_SOUND_CLIENT   // (cgame only) take the string, get the index
} UDVehFieldType;

/// A vehField_t: its name and type, the games that have it, its comment.
typedef struct {
    const char *name;
    UDVehFieldType type;
    const char *summary;
    UDExtGame games;
} UDExtFieldRow;

/// What a Saber_Parse… function reads.
typedef NS_ENUM(NSInteger, UDExtSaberRead) {
    UDExtSaberReadNone,         // not a keyword of the game's
    UDExtSaberReadString,       // if ( COM_ParseString( p, &value ) ) return;
    UDExtSaberReadInt,          // if ( COM_ParseInt( p, &n ) ) { SkipRestOfLine( p ); return; }
    UDExtSaberReadFloat,        // if ( COM_ParseFloat( p, &f ) ) return;
    UDExtSaberReadFloatSkip,    // if ( COM_ParseFloat( p, &f ) ) { SkipRestOfLine( p ); return; }
    UDExtSaberReadSkipLine,     // SkipRestOfLine( p );
    UDExtSaberReadNumBlades,    // an int, 1 to MAX_BLADES (Saber_ParseNumBlades)
};

/// A saber keyword: what its function reads, and what its value is, in
/// each game.
typedef struct {
    const char *name;
    UDExtSaberRead readSP, readMP;
    UDExtValueKind kindSP, kindMP;
} UDExtSaberRow;

/// What a branch of NPC_ParseParms reads.
typedef NS_ENUM(NSInteger, UDExtNPCRead) {
    UDExtNPCReadAbsent,         // not a key of the game's
    UDExtNPCReadNone,           // ported by hand (UDExtNPCs.m)
    UDExtNPCReadString,         // if ( COM_ParseString( &p, &value ) ) { continue; }
    UDExtNPCReadInt,            // if ( COM_ParseInt( &p, &n ) ) { continue; }
    UDExtNPCReadIntSkip,        // if ( COM_ParseInt( &p, &n ) ) { SkipRestOfLine( &p ); continue; }
    UDExtNPCReadFloatSkip,      // if ( COM_ParseFloat( &p, &f ) ) { SkipRestOfLine( &p ); continue; }
    UDExtNPCReadSkipLine,       // SkipRestOfLine( &p );
};

/// A check a branch makes of the value: where it fails, the branch prints
/// its message (the key and the NPC's name in it) and goes on to the next.
typedef NS_ENUM(NSInteger, UDExtNPCCheck) {
    UDExtNPCCheckNone,
    UDExtNPCCheckLess,          // value < a
    UDExtNPCCheckLessOrEqual,   // value <= a
    UDExtNPCCheckOutside,       // value < a || value > b
};

typedef struct {
    UDExtNPCCheck check;
    double a, b;
    const char *_Nullable message;
} UDExtNPCCheckRow;

/// A key of NPC_ParseParms: what it reads, its checks and what its value
/// is, in each game; handPorted, read by UDExtNPCs.m's own code.
typedef struct {
    const char *name;
    BOOL handPorted;
    UDExtNPCRead readSP;
    UDExtNPCCheckRow checksSP[2];
    UDExtValueKind kindSP;
    UDExtNPCRead readMP;
    UDExtNPCCheckRow checksMP[2];
    UDExtValueKind kindMP;
} UDExtNPCRow;

/// What a WPN_ or IT_ function of weapons.dat or items.dat reads.
typedef NS_ENUM(NSInteger, UDExtDatRead) {
    UDExtDatReadString,         // if ( COM_ParseString( holdBuf, &tokenStr ) ) return;
    UDExtDatReadInt,            // if ( COM_ParseInt( ... ) ) { SkipRestOfLine( holdBuf ); return; }
    UDExtDatReadFloat,          // if ( COM_ParseFloat( ... ) ) { SkipRestOfLine( holdBuf ); return; }
    UDExtDatReadInts3,          // three of COM_ParseInt, each: { SkipRestOfLine; return; }
    UDExtDatReadFloats3,        // three of COM_ParseFloat, each: { SkipRestOfLine; continue; }, checked
    UDExtDatReadSkipLine,       // SkipRestOfLine( holdBuf );
};

/// A key of weapons.dat or items.dat: what its function reads; a string's
/// longest (strlen + 1 over maxLength: lengthMessage, the value in it), the
/// names it is looked up in (none of them: namesMessage); a number's check
/// (its message has the number: %d, %f); what the value is.
typedef struct {
    const char *name;
    UDExtDatRead read;
    int maxLength;
    const char *_Nullable lengthMessage;
    const char *const *_Nullable names;
    size_t nameCount;
    const char *_Nullable namesMessage;
    UDExtNPCCheckRow check;
    UDExtValueKind kind;
} UDExtDatRow;

/// vehicleFields, or vehWeaponFields: @a count rows.
const UDExtFieldRow *UDExtVehicleFieldRows(BOOL weapons, size_t *count);
/// The NPCs' keys: @a count rows.
const UDExtNPCRow *UDExtNPCRows(size_t *count);
/// weapons.dat's keys (WpnParms), or items.dat's (ItemParms): @a count rows.
const UDExtDatRow *UDExtDatRows(BOOL items, size_t *count);
/// The siege files' tables of names (bg_saga.c).
typedef NS_ENUM(NSInteger, UDExtSiegeTable) {
    UDExtSiegeTableClassFlags,  // bgSiegeClassFlagNames
    UDExtSiegeTableStances,     // StanceTable
    UDExtSiegeTableHoldables,   // HoldableTable
    UDExtSiegeTablePowerups,    // PowerupTable
};
NSArray<NSString *> *UDExtSiegeTableNames(UDExtSiegeTable table);
/// The sabers' keywords: @a count rows.
const UDExtSaberRow *UDExtSaberRows(size_t *count);

NS_ASSUME_NONNULL_END
