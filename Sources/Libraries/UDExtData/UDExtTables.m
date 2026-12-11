/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtTables.m — the games' tables (UDExtDataTables.inc), and the names
 * each kind of value is one of.
 */

#import "UDExtTables.h"
#import "UDExtFileReading.h"

#include "UDExtDataTables.inc"

#define UD_ARRAY_LEN(a) (sizeof(a) / sizeof((a)[0]))

const UDExtFieldRow *UDExtVehicleFieldRows(BOOL weapons, size_t *count) {
    *count = weapons ? UD_ARRAY_LEN(UDExtVehicleWeaponFieldTable) : UD_ARRAY_LEN(UDExtVehicleFieldTable);
    return weapons ? UDExtVehicleWeaponFieldTable : UDExtVehicleFieldTable;
}

const UDExtSaberRow *UDExtSaberRows(size_t *count) {
    *count = UD_ARRAY_LEN(UDExtSaberKeyTable);
    return UDExtSaberKeyTable;
}

const UDExtNPCRow *UDExtNPCRows(size_t *count) {
    *count = UD_ARRAY_LEN(UDExtNPCKeyTable);
    return UDExtNPCKeyTable;
}

const UDExtDatRow *UDExtDatRows(BOOL items, size_t *count) {
    *count = items ? UD_ARRAY_LEN(UDExtItemsDatKeyTable) : UD_ARRAY_LEN(UDExtWeaponsDatKeyTable);
    return items ? UDExtItemsDatKeyTable : UDExtWeaponsDatKeyTable;
}

static NSArray<NSString *> *UDNames(const char *const *names, size_t count);

NSArray<NSString *> *UDExtSiegeTableNames(UDExtSiegeTable table) {
    switch (table) {
        case UDExtSiegeTableClassFlags: return UDNames(UDExtSiegeClassFlagNames, UD_ARRAY_LEN(UDExtSiegeClassFlagNames));
        case UDExtSiegeTableStances: return UDNames(UDExtSiegeStanceNames, UD_ARRAY_LEN(UDExtSiegeStanceNames));
        case UDExtSiegeTableHoldables: return UDNames(UDExtSiegeHoldableNames, UD_ARRAY_LEN(UDExtSiegeHoldableNames));
        case UDExtSiegeTablePowerups: return UDNames(UDExtSiegePowerupNames, UD_ARRAY_LEN(UDExtSiegePowerupNames));
    }
    return @[];
}

static NSArray<NSString *> *UDNames(const char *const *names, size_t count) {
    NSMutableArray<NSString *> *list = [NSMutableArray arrayWithCapacity:count];
    for (size_t i = 0; i < count; i++) [list addObject:@(names[i])];
    return list;
}

#define UD_NAMES(table) UDNames(table, UD_ARRAY_LEN(table))

NSArray<NSString *> *UDExtNamesOfValueKind(UDExtValueKind kind, UDExtGame game) {
    static NSDictionary<NSNumber *, NSArray<NSString *> *> *names;
    static NSArray<NSString *> *animsSP, *animsMP, *teamsSP, *teamsMP, *classesSP, *classesMP, *weaponsSP, *weaponsMP,
                               *powersSP, *powersMP;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        animsSP = UD_NAMES(UDExtAnimNamesSinglePlayer);
        animsMP = UD_NAMES(UDExtAnimNamesMultiplayer);
        teamsSP = UD_NAMES(UDExtTeamNamesSinglePlayer);
        teamsMP = UD_NAMES(UDExtTeamNamesMultiplayer);
        classesSP = UD_NAMES(UDExtClassNamesSinglePlayer);
        classesMP = UD_NAMES(UDExtClassNamesMultiplayer);
        weaponsSP = UD_NAMES(UDExtWeaponNamesSinglePlayer);
        weaponsMP = UD_NAMES(UDExtWeaponNamesMultiplayer);
        powersSP = UD_NAMES(UDExtForcePowerNames);
        powersMP = UD_NAMES(UDExtForcePowerNamesMultiplayer);
        names = @{
            @(UDExtValueVehicleType): UD_NAMES(UDExtVehicleTypeNames),
            @(UDExtValueSaberType): UD_NAMES(UDExtSaberTypeNames),
            @(UDExtValueSaberMove): UD_NAMES(UDExtSaberMoveNames),
            @(UDExtValueRank): UD_NAMES(UDExtRankNames),
            @(UDExtValueMoveType): UD_NAMES(UDExtMoveTypeNames),
            @(UDExtValueSaberColor): UD_NAMES(UDExtSaberColorNames),
            @(UDExtValueSaberStyle): UD_NAMES(UDExtSaberStyleNames),
        };
    });
    BOOL sp = game == UDExtGameSinglePlayer;
    switch (kind) {
        case UDExtValueAnim: return sp ? animsSP : animsMP;
        case UDExtValueTeam: return sp ? teamsSP : teamsMP;
        case UDExtValueClass: return sp ? classesSP : classesMP;
        case UDExtValueWeapon: return sp ? weaponsSP : weaponsMP;
        case UDExtValueForcePower: return sp ? powersSP : powersMP;
        default: break;
    }
    return names[@(kind)];
}
