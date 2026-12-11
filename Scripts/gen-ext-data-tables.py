#!/usr/bin/env python3
# Regenerates Sources/Libraries/UDExtData/UDExtKeyTables.inc from the ext_data
# data, Sources/Libraries/UDExtData/Data/extdata.json:
#   Scripts/gen-ext-data-tables.py
# Rerun it after editing the data. It writes the tables of names, which table
# each value kind takes in each game, the keys of each kind of file (in the
# data's order; the NPCs' force power keys made from the games' tables), the
# single player blade key prefixes, the siege keys and the limits, in the rows
# and enums UDExtFileReading.h declares.
import json, os, re, sys

here = os.path.dirname(os.path.abspath(__file__))
library = os.path.join(here, '..', 'Sources', 'Libraries', 'UDExtData')
source = os.path.join(library, 'Data', 'extdata.json')
out = os.path.join(library, 'UDExtKeyTables.inc')
GAMES = {'sp': 1, 'mp': 2}
SIEGE_FILES = {'class': 'UDSiegeKindClass', 'team': 'UDSiegeKindTeam', 'map': 'UDSiegeKindMap'}
SIEGE_GROUPS = {'file': 'UDSiegeRoleFile', 'ClassInfo': 'UDSiegeRoleClassInfo', 'Classes': 'UDSiegeRoleTeamClasses',
                'Teams': 'UDSiegeRoleMapTeams', 'team': 'UDSiegeRoleMapTeam', 'Objective': 'UDSiegeRoleObjective'}


def fail(message):
    sys.exit('extdata.json: ' + message)


def c_string(text):
    if text is None:
        return 'NULL'
    escaped = []
    for byte in text.encode('utf-8'):
        c = chr(byte)
        if c in '\\"':
            escaped.append('\\' + c)
        elif c == '?':
            escaped.append('\\?')  # no trigraphs
        elif 32 <= byte < 127:
            escaped.append(c)
        else:
            escaped.append('\\%03o' % byte)
    return '"' + ''.join(escaped) + '"'


with open(source, encoding='utf-8') as f:
    data = json.load(f)

value_kinds = [kind['name'] for kind in data['valueKinds']]
read_modes = list(data['readModes'])
tables = data['tables']


def kind_of(name, where):
    if name not in value_kinds:
        fail('%s: unknown value kind %r' % (where, name))
    return 'UDExtValue' + name


def mode_of(name, where):
    if name is None:
        return 'UDExtReadNone'
    if name not in read_modes:
        fail('%s: unknown read mode %r' % (where, name))
    return 'UDExtRead' + ''.join(part[:1].upper() + part[1:] for part in re.split(r'[^A-Za-z0-9]+', name))


def games_of(games, where):
    mask = 0
    for game in games or []:
        if game not in GAMES:
            fail('%s: unknown game %r' % (where, game))
        mask |= GAMES[game]
    return mask


def table_of(name, where):
    if name is None:
        return '-1'
    if name not in tables:
        fail('%s names the table %s, which is not among tables' % (where, name))
    return str(table_index[name])


def bound(value):
    return 'NAN' if value is None else repr(float(value))


def check_of(check, where):
    """{ rule, a, b } of a check or a range: atLeast, above, from/to."""
    if check is None:
        return '{ UDExtCheckNone, NAN, NAN }'
    if 'atLeast' in check:
        return '{ UDExtCheckAtLeast, %s, NAN }' % bound(check['atLeast'])
    if 'above' in check:
        return '{ UDExtCheckAbove, %s, NAN }' % bound(check['above'])
    if 'from' in check and 'to' in check:
        return '{ UDExtCheckFromTo, %s, %s }' % (bound(check['from']), bound(check['to']))
    fail('%s: unknown check %r' % (where, check))


def key_row(key, where):
    name = key['name']
    where = '%s %s' % (where, name)
    read = key.get('read')
    if isinstance(read, str):
        read = {game: read for game in key.get('games') or ['sp']}
    read = read or {}
    check = key.get('check') or {}
    max_length = key.get('maxLength')
    return '    { %s, %s, %d, %s, %s, %s, %s, %s, %s, %d, %s, %s },' % (
        c_string(name), kind_of(key['kind'], where), games_of(key.get('games') or ['sp'], where),
        table_of(key.get('table'), where), mode_of(read.get('sp'), where), mode_of(read.get('mp'), where),
        check_of(check.get('sp'), where), check_of(check.get('mp'), where), check_of(key.get('range'), where),
        -1 if max_length is None else int(max_length), 'YES' if key.get('namesBlock') else 'NO',
        c_string(key.get('description') or ''))


lines = ['// Generated from Sources/Libraries/UDExtData/Data/extdata.json by',
         '// Scripts/gen-ext-data-tables.py: the tables of names, the keys, the limits.',
         '// Do not edit; regenerate.',
         '']

# the tables of names
table_index = {}
for index, name in enumerate(tables):
    table_index[name] = index
    lines.append('static const char *const UDExtNames%d[] = { // %s' % (index, name))
    for each in tables[name]['names']:
        lines.append('    %s,' % c_string(each))
    lines.append('    NULL };')
lines.append('')
lines.append('enum {')
for index, name in enumerate(tables):
    lines.append('    UDExtTable%s = %d,' % (name[0].upper() + name[1:], index))
lines.append('};')
lines.append('')
lines.append('static const char *const *const UDExtTableNames[] = {')
for index, name in enumerate(tables):
    lines.append('    UDExtNames%d, // %s' % (index, name))
lines.append('};')
lines.append('')

# which table each value kind takes in each game
lines.append('static const UDExtValueTableRow UDExtValueTableRows[] = {')
for kind, games in data['valueKindTables'].items():
    lines.append('    { %s, %s, %s },' % (kind_of(kind, 'valueKindTables'), table_of(games.get('sp'), kind),
                                          table_of(games.get('mp'), kind)))
lines.append('};')
lines.append('')

# the keys, a list per kind of file
for list_name, row_name in [('vehicleKeys', 'UDExtVehicleKeyRows'), ('vehicleWeaponKeys', 'UDExtVehicleWeaponKeyRows'),
                            ('saberKeys', 'UDExtSaberKeyRows'), ('npcKeys', 'UDExtNPCKeyRows'),
                            ('weaponsDatKeys', 'UDExtWeaponsDatKeyRows'), ('itemsDatKeys', 'UDExtItemsDatKeyRows')]:
    lines.append('static const UDExtKeyRow %s[] = {' % row_name)
    for key in data[list_name]:
        lines.append(key_row(key, list_name))
    lines.append('};')
    lines.append('')

# the force power keys: single player's names, then multiplayer's others
powers = data['npcForcePowerKeys']
names_sp = tables[powers['tables']['sp']]['names']
names_mp = tables[powers['tables']['mp']]['names']
lines.append('static const UDExtKeyRow UDExtForcePowerKeyRows[] = {')
for name in names_sp + [n for n in names_mp if n not in names_sp]:
    games = [game for game, names in (('sp', names_sp), ('mp', names_mp)) if name in names]
    lines.append(key_row({'name': name, 'kind': powers['kind'], 'games': games, 'read': powers['read'],
                          'check': None, 'description': powers['description']},
                         'npcForcePowerKeys'))
lines.append('};')
lines.append('')

lines.append('static const UDExtFamilyRow UDExtSaberFamilyRows[] = {')
for family in data['npcSaberFamiliesSP']:
    lines.append('    { %s, %s, %s },' % (c_string(family['prefix']), mode_of(family['read'], family['prefix']),
                                          kind_of(family['kind'], family['prefix'])))
lines.append('};')
lines.append('')

lines.append('static const UDExtSiegeKeyRow UDExtSiegeKeyRows[] = {')
for key in data['siegeKeys']:
    where = 'siegeKeys %s' % key['name']
    if key['file'] not in SIEGE_FILES or key['group'] not in SIEGE_GROUPS:
        fail('%s: unknown file %r or group %r' % (where, key['file'], key['group']))
    lines.append('    { %s, %s, %s, %s, %s, %s },' % (
        SIEGE_FILES[key['file']], SIEGE_GROUPS[key['group']], c_string(key['name']), kind_of(key['kind'], where),
        table_of(key.get('table'), where), c_string(key.get('description') or '')))
lines.append('};')
lines.append('')

limits = data['limits']
for name, value in [('UDExtTokenBytes', limits['tokenBytes']), ('UDExtMaxBlades', limits['maxBlades']),
                    ('UDExtSiegeClassesPerTeam', limits['siegeClassesPerTeam']),
                    ('UDExtSiegeClassFileBytes', limits['siegeFileBytes']['class']),
                    ('UDExtSiegeTeamFileBytes', limits['siegeFileBytes']['team']),
                    ('UDExtSiegeMapFileBytes', limits['siegeFileBytes']['map'])]:
    lines.append('const int %s = %d;' % (name, value))

with open(out, 'w', encoding='utf-8') as f:
    f.write('\n'.join(lines) + '\n')
