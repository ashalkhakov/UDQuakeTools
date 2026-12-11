/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtTables.m — the data (Data/extdata.json, compiled in as
 * UDExtKeyTables.inc by Scripts/gen-ext-data-tables.py): the keys of each
 * kind of file, the names each kind of value is one of in each game.
 */

#import "UDExtFileReading.h"
#include <math.h>

#include "UDExtKeyTables.inc"

#define UD_ARRAY_LEN(a) (sizeof(a) / sizeof((a)[0]))

NSArray<NSString *> *UDExtNamesOfTable(int table) {
    static NSMutableDictionary<NSNumber *, NSArray<NSString *> *> *made;
    static NSLock *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        made = [NSMutableDictionary dictionary];
        lock = [[NSLock alloc] init];
    });
    if (table < 0 || (size_t)table >= UD_ARRAY_LEN(UDExtTableNames)) return nil;
    [lock lock];
    NSArray<NSString *> *names = made[@(table)];
    if (names == nil) {
        NSMutableArray<NSString *> *list = [NSMutableArray array];
        for (const char *const *name = UDExtTableNames[table]; *name; name++) [list addObject:@(*name)];
        names = [list copy];
        made[@(table)] = names;
    }
    [lock unlock];
    return names;
}

NSArray<NSString *> *UDExtRandomTintNames(void) {
    return UDExtNamesOfTable(UDExtTableRgbaRandomNames);
}

NSArray<NSString *> *UDExtNamesOfValueKind(UDExtValueKind kind, UDExtGame game) {
    for (size_t i = 0; i < UD_ARRAY_LEN(UDExtValueTableRows); i++) {
        const UDExtValueTableRow *row = &UDExtValueTableRows[i];
        if (row->kind == kind) return UDExtNamesOfTable(game == UDExtGameSinglePlayer ? row->tableSP : row->tableMP);
    }
    return nil;
}

const UDExtFamilyRow *UDExtSaberFamilies(size_t *count) {
    *count = UD_ARRAY_LEN(UDExtSaberFamilyRows);
    return UDExtSaberFamilyRows;
}

const UDExtSiegeKeyRow *UDExtSiegeKeys(size_t *count) {
    *count = UD_ARRAY_LEN(UDExtSiegeKeyRows);
    return UDExtSiegeKeyRows;
}

static NSArray<UDExtKey *> *UDKeysOfRows(const UDExtKeyRow *rows, size_t count, NSMutableArray<UDExtKey *> *keys) {
    for (size_t i = 0; i < count; i++) [keys addObject:UDExtKeyOfRow(&rows[i])];
    return keys;
}

#define UD_KEYS(rows, keys) UDKeysOfRows(rows, UD_ARRAY_LEN(rows), keys)

NSArray<UDExtKey *> *UDExtAllKeys(UDExtKind kind) {
    static NSDictionary<NSNumber *, NSArray<UDExtKey *> *> *all;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // an NPC's keys: then the force powers' levels
        NSMutableArray<UDExtKey *> *npc = [NSMutableArray array];
        UD_KEYS(UDExtNPCKeyRows, npc);
        UD_KEYS(UDExtForcePowerKeyRows, npc);
        all = @{
            @(UDExtKindVehicle): UD_KEYS(UDExtVehicleKeyRows, [NSMutableArray array]),
            @(UDExtKindVehicleWeapon): UD_KEYS(UDExtVehicleWeaponKeyRows, [NSMutableArray array]),
            @(UDExtKindSaber): UD_KEYS(UDExtSaberKeyRows, [NSMutableArray array]),
            @(UDExtKindNPC): npc,
            @(UDExtKindWeapons): UD_KEYS(UDExtWeaponsDatKeyRows, [NSMutableArray array]),
            @(UDExtKindItems): UD_KEYS(UDExtItemsDatKeyRows, [NSMutableArray array]),
        };
    });
    return all[@(kind)] ?: @[];
}
