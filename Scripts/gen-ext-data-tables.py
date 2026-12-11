#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""gen-ext-data-tables.py <projects folder>: what Jedi Academy's ext_data
readers know, from OpenJK's sources (single player's code/game, multiplayer's
codemp/game), as UDExtData's tables (UDExtDataTables.inc):

- the vehicles' and vehicle weapons' fields (bg_vehicleLoad: vehicleFields,
  vehWeaponFields): each one's name, type, what its comment says of it, and
  the games that have it;
- the vehicle types (VehicleTable) and the animations (anims.h's
  animNumber_t, the animTable a VF_ANIM looks a name up in);
- the sabers' keys (WP_SaberParseParms' keyword tables): each one's
  Saber_Parse... function, as what it reads (UDExtSaberRead: a string, an
  int or a float, and what it does where the line has none) and what the
  value is, in each game; a function of no shape known here stops the
  script, to be ported by hand (UDExtSabers.m);
- what the sabers' values are looked up in: saberTable, saberMoveTable,
  FPTable, TranslateSaberColor's and TranslateSaberStyle's names;
- the NPCs' keys (NPC_ParseParms' "if ( !Q_stricmp( token, ... ) )"
  branches, an NPC being spawned): what each reads (UDExtNPCRead), the
  checks it makes of the value and what it prints where one fails, and what
  the value is, in each game; a branch of no shape known here is ported by
  hand (UDExtNPCs.m, UDExtNPCHandPorted below), as are the force powers;
- what the NPCs' values are looked up in: TeamTable, ClassTable,
  TranslateRankName's names, WPTable, each game's FPTable;
- single player's weapons.dat and items.dat keys (WpnParms, ItemParms): each
  one's WPN_ or IT_ function, as what it reads (UDExtDatRead), the longest
  string it takes, the names it looks the string up in, the check it makes
  of a number, the messages it prints, and what the value is; a function of
  no shape known here stops the script;
- the siege files' names (bg_saga.c): bgSiegeClassFlagNames, StanceTable,
  HoldableTable, PowerupTable.

  python3 Scripts/gen-ext-data-tables.py /Volumes/ExtraSSD/Projects \\
      > Sources/Libraries/UDExtData/UDExtDataTables.inc
"""
import os
import re
import sys

ROOT = os.path.join(sys.argv[1] if len(sys.argv) > 1 else '..', 'OpenJK')
SP, MP = 1, 2
GAMES = {SP: 'UDExtGameSinglePlayer', MP: 'UDExtGameMultiplayer', SP | MP: 'UDExtGameBoth'}


def read(path):
    with open(os.path.join(ROOT, path), encoding='latin-1') as f:
        return f.read()


def c_string(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'


def field_table(source, name):
    """[(field, type, comment)] of a vehField_t table, its comments (on the
    line, or the lines before it) with it."""
    start = source.index(name + '[] =')
    body = source[start:source.index('};', start)]
    fields, before = [], []
    for line in body.splitlines():
        m = re.search(r'\{\s*"(\w+)"\s*,\s*\w+\([^)]*\)\s*,\s*(VF_\w+)\s*\}\s*,?\s*(?://\s*(.*))?$', line)
        if m:
            comment = (m.group(3) or '').strip() or ' '.join(before)
            fields.append((m.group(1), m.group(2), comment.strip()))
            before = []
            continue
        c = re.match(r'\s*//\s*(.*)$', line)
        if c and not c.group(1).startswith('='):
            before.append(c.group(1).strip())
        elif line.strip():
            before = []
    return fields


def merged(tables):
    """{game: [(name, type, comment)]} as one list, each with its games."""
    order, seen = [], {}
    for game, fields in tables.items():
        for name, kind, comment in fields:
            if name not in seen:
                seen[name] = [kind, comment, 0]
                order.append(name)
            seen[name][2] |= game
            if not seen[name][1]:
                seen[name][1] = comment
    return [(n, seen[n][0], seen[n][1], seen[n][2]) for n in order]


def enum_names(source, pattern):
    return re.findall(pattern, source)


def anims(source):
    start = source.index('typedef enum //# animNumber_e')
    body = source[start:source.index('MAX_ANIMATIONS', start)]
    body = re.sub(r'//[^\n]*', '', body)
    return re.findall(r'^\s*([A-Z][A-Z0-9_]*)\s*,', body, re.M)


def braced(source, start):
    i = source.index('{', start)
    depth = 0
    for j in range(i, len(source)):
        if source[j] == '{':
            depth += 1
        elif source[j] == '}':
            depth -= 1
            if depth == 0:
                return source[i + 1:j]
    raise ValueError('unclosed')


def normalized(body):
    body = re.sub(r'//[^\n]*', '', body)
    body = re.sub(r'/\*.*?\*/', '', body, flags=re.S)
    return re.sub(r'\s+', ' ', body).strip()


def string_table(source, name):
    start = source.index('stringID_table_t %s[] =' % name)
    body = source[start:source.index('};', start)]
    body = re.sub(r'//[^\n]*', '', body)
    return re.findall(r'ENUM2STRING\(\s*(\w+)\s*\)', body)


def stricmp_names(source, function):
    start = re.search(r'\n[\w ]*\b%s\s*\([^)]*\)\s*\{' % function, source).start()
    body = braced(source, start)
    return [a or b for a, b in re.findall(r'Q_stricmp\(\s*(?:name\s*,\s*"(\w+)"|"(\w+)"\s*,\s*name)\s*\)', body)]


# a Saber_Parse... function's shape: what it reads, what the value is
# (UDExtSaberRead, UDExtValueKind); the first that matches
SABER_SHAPES = [
    (r'^SkipRestOfLine\( p \);$', 'SkipLine', 'Ignored'),
    (r'^int n; if \( COM_ParseInt\( p, &n \) \) \{ SkipRestOfLine\( p \); return; \} if \( n < 1 \|\| n > MAX_BLADES \) \{ Com_Error\(', 'NumBlades', 'Int'),
    (r'^int n; if \( COM_ParseInt\( p, &n \) \) \{ SkipRestOfLine\( p \); return; \} if \( n( == \d+)? \) saber->\w+ \|= \w+;$', 'Int', 'Bool'),
    (r'^int n; if \( COM_ParseInt\( p, &n \) \) \{ SkipRestOfLine\( p \); return; \} saber->[\w\[\]\.]+ = n;$', 'Int', 'Int'),
    (r'^float f; if \( COM_ParseFloat\( p, &f \) \) \{ SkipRestOfLine\( p \); return; \} saber->[\w\[\]\.]+ = f;$', 'FloatSkip', 'Float'),
    (r'^(int i=0; )?float f; if \( COM_ParseFloat\( p, &f \) \) return; if \( f < [\d.]+f \) f = [\d.]+f; (for \( i=0; i<MAX_BLADES; i\+\+ \) )?saber->[\w\[\]\.]+ = f;$', 'Float', 'Float'),
    (r'^const char \*value; if \( COM_ParseString\( p, &value \) \) return; saber->[\w\[\]\.]+ = [BG]+_SoundIndex\( value \);$', 'String', 'Sound'),
    (r'animTable', 'String', 'Anim'),
    (r'FX_RegisterEffect|G_EffectIndex', 'String', 'Effect'),
    (r'[sS]aberMoveTable', 'String', 'SaberMove'),
    (r'TranslateSaberColor', 'String', 'SaberColor'),
    (r'TranslateSaberStyle', 'String', 'SaberStyle'),
    (r'[sS]aberTable', 'String', 'SaberType'),
    (r'FPTable', 'String', 'ForcePower'),
    (r'R_RegisterShader', 'String', 'Shader'),
    (r'R_RegisterSkin', 'String', 'Skin'),
    (r'^const char \*value; if \( COM_ParseString\( p, &value \) \) (return;|\{ SkipRestOfLine\( p \); return; \})( Q_strncpyz\( saber->\w+, value, sizeof\( ?saber->\w+ ?\) \);| saber->\w+ = G_NewString\( value \);)?$', 'String', 'String'),
]
# what a string names, by its key (the model, the skin, another saber, a shader)
SABER_STRING_KEYS = {'saberModel': 'Model', 'customSkin': 'Skin', 'brokenSaber1': 'Saber', 'brokenSaber2': 'Saber',
                     'g2MarksShader': 'Shader', 'g2MarksShader2': 'Shader', 'g2WeaponMarkShader': 'Shader',
                     'g2WeaponMarkShader2': 'Shader'}


def saber_keys(source):
    """[(key, read, kind)] in the keyword table's order."""
    functions = {}
    for m in re.finditer(r'static void (Saber_Parse\w+)\s*\(\s*saberInfo_t\s*\*\s*saber\s*,\s*const char\s*\*\*\s*p\s*\)', source):
        functions[m.group(1)] = normalized(braced(source, m.end()))
    keys = []
    for key, function in re.findall(r'\{\s*"(\w+)"\s*,\s*(Saber_Parse\w+)\s*,', source):
        body = functions[function]
        for pattern, read, kind in SABER_SHAPES:
            if re.search(pattern, body):
                if kind == 'String':
                    kind = SABER_STRING_KEYS.get(key, 'String')
                keys.append((key, read, kind))
                break
        else:
            sys.exit('%s: no shape known for %s: %s' % (key, function, body))
    return keys


# NPC_ParseParms' branches written by hand (UDExtNPCs.m): they print or
# return in ways no row says, or read by a prefix
UDExtNPCHandPorted = {'scale', 'scaleX', 'scaleY', 'scaleZ', 'class', 'fullName', 'customRGBA'}

NPC_READS = [
    (r'^if \( COM_ParseInt\( &p, &n \) \) \{ SkipRestOfLine\( &p \); continue; \} ', 'IntSkip'),
    (r'^if \( COM_ParseInt\( &p, &n \) \) \{ continue; \} ', 'Int'),
    (r'^if \( COM_ParseFloat\( &p, &f \) \) \{ SkipRestOfLine\( &p \); continue; \} ', 'FloatSkip'),
    (r'^if \( COM_ParseString\( &p, &value \) \) \{ (SkipRestOfLine\( &p \); )?continue; \} ', 'String'),
    (r'^SkipRestOfLine\( &p \); ', 'SkipLine'),
]
NPC_CHECK = re.compile(r'^if \( (?P<cond>[^{}]*?) ?\) \{ (?:Com_Printf|gi\.Printf)\( ?(?P<color>S_COLOR_YELLOW ?)?"(?P<fmt>[^"]*)", token, NPCName \); continue; \} ')
NPC_CONDITIONS = [
    (r'^[nf] < (-?[\d.]+f?)$', 'Less'),
    (r'^[nf] <= (-?[\d.]+f?)$', 'LessOrEqual'),
    (r'^[nf] < (-?[\d.]+) \|\| [nf] > (-?[\d.]+)$', 'Outside'),
    (r'^n < BS_DEFAULT \|\| n >= NUM_BSTATES$', 'Behavior'),
]
# what a string names, by what the branch does with it, or by its key
NPC_STRING_KINDS = [
    (r'TranslateSaberColor', 'SaberColor'), (r'TeamTable', 'Team'), (r'ClassTable', 'Class'),
    (r'TranslateRankName', 'Rank'), (r'WPTable', 'Weapon'), (r'MoveTypeNameToEnum|EF2_FLYING', 'MoveType'),
    (r'WP_SaberParseParms', 'Saber'), (r'SVF_NO_\w+_SOUNDS', 'SoundSet'),
]
NPC_STRING_KEYS = {'playerModel': 'PlayerModel', 'legsmodel': 'PlayerModel', 'headmodel': 'PlayerModel',
                   'torsomodel': 'PlayerModel', 'customSkin': 'Skin', 'surfOff': 'Surfaces', 'surfOn': 'Surfaces',
                   'customRGBA': 'RGBA', 'sex': 'String'}


def npc_branches(source):
    """[(key, normalized body)] of the parse loop, the first of each key."""
    start = source.index('qboolean NPC_ParseParms(')
    body = braced(source, start)
    loop = body[body.index('parse the NPC info block'):]
    seen, out = set(), []
    for m in re.finditer(r'if\s*\(\s*!Q_stricmp\(\s*token\s*,\s*"(\w+)"\s*\)\s*\)\s*\{', loop):
        if m.group(1) in seen:
            continue
        seen.add(m.group(1))
        out.append((m.group(1), normalized(braced(loop, m.end() - 1))))
    return out


def npc_row(key, body):
    """(read, [(condition, a, b, message, yellow)], kind) of a branch, None for one ported by hand."""
    if key in UDExtNPCHandPorted:
        return None
    body = re.sub(r'^(?:(?:int|float|char|const char) [^;()]*; )+', '', body)
    for pattern, read in NPC_READS:
        m = re.match(pattern, body)
        if m:
            break
    else:
        sys.exit('%s: no read known: %s' % (key, body))
    rest = body[m.end():]
    checks = []
    while True:
        c = NPC_CHECK.match(rest)
        if not c:
            break
        for pattern, condition in NPC_CONDITIONS:
            cm = re.match(pattern, c.group('cond'))
            if cm:
                values = [g.rstrip('f') for g in cm.groups()] + ['0', '0']
                checks.append((condition, values[0], values[1], c.group('fmt').replace('\\n', ''), bool(c.group('color'))))
                break
        else:
            sys.exit('%s: no condition known: %s' % (key, c.group('cond')))
        rest = rest[c.end():]
    if re.search(r'Printf|COM_Parse|SkipRestOfLine|return', rest) or not rest.endswith('continue;'):
        sys.exit('%s: does more than a row says, to port by hand: %s' % (key, rest))
    if read in ('Int', 'IntSkip'):
        kind = 'Bool' if re.search(r'n != 0 \) \{ [^}]*\|=', rest) else 'Int'
    elif read == 'FloatSkip':
        kind = 'Float'
    elif read == 'SkipLine':
        kind = 'Ignored'
    else:
        kind = NPC_STRING_KEYS.get(key)
        for pattern, k in NPC_STRING_KINDS:
            if kind is None and re.search(pattern, rest):
                kind = k
        kind = kind or 'String'
    return read, checks, kind


# a WPN_ or IT_ function's parts, in the order they come, matched in its body
# with no space but between words (squeezed)
DAT_READS = [
    (r'^if\(COM_ParseString\(holdBuf,&tokenStr\)\)\{return;\}', 'String'),
    (r'^if\(COM_ParseInt\(holdBuf,&tokenInt\)\)\{SkipRestOfLine\(holdBuf\);return;\}', 'Int'),
    # missileLight goes on to its check where there is no number (tokenFlt
    # not set: what it prints then is not known): read here as a return
    (r'^if\(COM_ParseFloat\(holdBuf,&tokenFlt\)\)\{SkipRestOfLine\(holdBuf\);(?:return;)?\}', 'Float'),
    (r'^for\(i=0;i<3;\+\+i\)\{if\(COM_ParseInt\(holdBuf,&tokenInt\)\)\{SkipRestOfLine\(holdBuf\);return;\}', 'Ints3'),
    (r'^for\(i=0;i<3;\+\+i\)\{if\(COM_ParseFloat\(holdBuf,&tokenFlt\)\)\{SkipRestOfLine\(holdBuf\);continue;\}', 'Floats3'),
]
DAT_PRINT = r'gi\.Printf\((?P<color>S_COLOR_YELLOW)?"(?P<fmt>[^"]*)",token(?:Str|Int|Flt)\);'
DAT_LENGTH = re.compile(r'^(?:size_t )?len=strlen\(tokenStr\);len\+\+;if\(len>(?P<max>\d+)\)\{len=\d+;' + DAT_PRINT + r'\}')
# Q_stricmp's chain; where the names are not found, IT_Tag's message is
# G_Error's where the game is not a FINAL_BUILD: the release's is taken
DAT_NAMES = re.compile(r'^(?:(?:else )?if\(!Q_stricmp\(tokenStr,"\w+"\)\)\{?[^;{}]*;(?:[^;{}]*;)*\}?)+else\{(?:[^;{}]*;)?'
                       r'(?:#ifndef FINAL_BUILD G_Error\([^;]*\);#else )?' + DAT_PRINT + r'(?:#endif)?(?:[^;{}]*;)?\}')
DAT_FUNCS = re.compile(r'^for\(func_t\*s=funcs;s->name;s\+\+\)\{if\(!Q_stricmp\(s->name,tokenStr\)\)\{[^}]*\}\}' + DAT_PRINT)
DAT_CHECK = re.compile(r'^if\(\(token(?:Int|Flt)<(?P<a>[\w.]+)\)\|\|\(token(?:Int|Flt)(?P<op>>=?)(?P<b>[\w.]+)\)\)\{' + DAT_PRINT + r'(?:return;|continue;)?\}')
# what a string is, by its key
DAT_STRING_KEYS = [
    (r'(?i)model$', 'Model'), (r'(?i)icon$', 'Shader'), (r'(?i)sound$', 'Sound'), (r'(?i)muzzleEffect$', 'Effect'),
]


def squeezed(body):
    """@a body with no space but between words, its strings kept."""
    parts = re.split(r'("(?:[^"\\]|\\.)*")', body)
    return ''.join(p if i % 2 else re.sub(r'\s*([^\w\s])\s*', r'\1', p) for i, p in enumerate(parts))


def dat_functions(source, prefix):
    """{function: normalized body}"""
    out = {}
    for m in re.finditer(r'^(?:static )?void (%s_\w+)\s*\(\s*const char \*\*holdBuf\s*\)\s*\n\{' % prefix, source, re.M):
        out[m.group(1)] = normalized(braced(source, m.end() - 1))
    return out


def dat_table(source, name):
    start = source.index(name)
    body = re.sub(r'//[^\n]*', '', source[start:source.index('};', start)])
    return re.findall(r'\{\s*"(\w+)",\s*(\w+)\s*\}', body)


def dat_message(m):
    return ('^3' if m.group('color') else '') + m.group('fmt').replace('\\n', '')


def dat_row(key, body, enums, funcs):
    """(read, (max length, message), names, names' message, check, kind) of a function."""
    body = squeezed(re.sub(r'^(?:(?:int|float|const char|size_t) [^;()]*; )+', '', body))
    if body == 'SkipRestOfLine(holdBuf);':
        return 'SkipLine', None, None, None, None, 'Ignored'
    for pattern, read in DAT_READS:
        m = re.match(pattern, body)
        if m:
            break
    else:
        sys.exit('%s: no read known: %s' % (key, body))
    rest = body[m.end():]
    length = names = names_message = check = None
    m = DAT_LENGTH.match(rest)
    if m:
        length = (int(m.group('max')), dat_message(m))
        rest = rest[m.end():]
    rest = re.sub(r'^G_EffectIndex\(tokenStr\);', '', rest)
    m = DAT_NAMES.match(rest)
    if m:
        names = list(dict.fromkeys(re.findall(r'Q_stricmp\(tokenStr,"(\w+)"\)', m.group(0))))
    else:
        m = DAT_FUNCS.match(rest)
        names = funcs if m else None
    if m:
        names_message = dat_message(m)
        rest = rest[m.end():]
    m = DAT_CHECK.match(rest)
    if m:
        low, high = enums.get(m.group('a'), m.group('a')), enums.get(m.group('b'), m.group('b'))
        if m.group('op') == '>=':
            high = int(high) - 1
        check = (str(low), str(high), dat_message(m))
        rest = rest[m.end():]
    if re.search(r'Printf|COM_Parse|SkipRestOfLine|G_Error', rest):
        sys.exit('%s: does more than a row says: %s' % (key, rest))
    if names:
        kind = 'Name'
    elif read in ('Int', 'Float'):
        kind = read
    elif read in ('Ints3', 'Floats3'):
        kind = 'Triple'
    else:
        kind = next((k for p, k in DAT_STRING_KEYS if re.search(p, key)), 'String')
    return read, length, names, names_message, check, kind


def enum_count(source, name, last):
    start = source.index(name)
    body = re.sub(r'//[^\n]*', '', source[start:source.index(last, start)])
    return len(re.findall(r'^\s*([A-Z][A-Z0-9_]*)\s*(?:=\s*\d+)?\s*,', body, re.M))


def main():
    sp_veh, mp_veh = read('code/game/bg_vehicleLoad.cpp'), read('codemp/game/bg_vehicleLoad.c')
    out = ['// Generated by Scripts/gen-ext-data-tables.py from OpenJK; do not edit.', '']
    for title, table in (('UDExtVehicleFieldTable', 'vehicleFields'), ('UDExtVehicleWeaponFieldTable', 'vehWeaponFields')):
        fields = merged({SP: field_table(sp_veh, table), MP: field_table(mp_veh, table)})
        out.append('// bg_vehicleLoad\'s %s' % table)
        out.append('static const UDExtFieldRow %s[] = {' % title)
        for name, kind, comment, games in fields:
            out.append('    { %s, UD%s, %s, %s },' % (c_string(name), kind, c_string(comment), GAMES[games]))
        out.append('};')
        out.append('')
    types = enum_names(mp_veh[mp_veh.index('VehicleTable['):], r'ENUM2STRING\((VH_\w+)\)')
    out.append('// VehicleTable: a VF_VEHTYPE\'s names, by vehicleType_t')
    out.append('static const char *const UDExtVehicleTypeNames[] = { %s };' % ', '.join(c_string(t) for t in types))
    out.append('')
    sp_anims, mp_anims = anims(read('code/game/anims.h')), anims(read('codemp/game/anims.h'))
    for title, names in (('UDExtAnimNamesSinglePlayer', sp_anims), ('UDExtAnimNamesMultiplayer', mp_anims)):
        out.append('// anims.h\'s animNumber_t: the animTable a VF_ANIM looks up')
        out.append('static const char *const %s[] = {' % title)
        for i in range(0, len(names), 4):
            out.append('    ' + ' '.join(c_string(n) + ',' for n in names[i:i + 4]))
        out.append('};')
        out.append('')
    sp_sab, mp_sab = read('code/game/wp_saberLoad.cpp'), read('codemp/game/bg_saberLoad.c')
    sp_keys, mp_keys = saber_keys(sp_sab), saber_keys(mp_sab)
    order = [k for k, _, _ in mp_keys] + [k for k, _, _ in sp_keys if k not in dict((k, 1) for k, _, _ in mp_keys)]
    sp, mp = {k: (r, v) for k, r, v in sp_keys}, {k: (r, v) for k, r, v in mp_keys}
    out.append('// the sabers\' keywords (WP_SaberParseParms): what each Saber_Parse... reads, in')
    out.append('// single player (wp_saberLoad.cpp) and multiplayer (bg_saberLoad.c), and what its value is in')
    out.append("// each; UDExtSaberReadNone: not one of that game's")
    out.append('static const UDExtSaberRow UDExtSaberKeyTable[] = {')
    for key in order:
        out.append('    { %s, UDExtSaberRead%s, UDExtSaberRead%s, UDExtValue%s, UDExtValue%s },' % (
            c_string(key), sp[key][0] if key in sp else 'None', mp[key][0] if key in mp else 'None',
            sp[key][1] if key in sp else 'Ignored', mp[key][1] if key in mp else 'Ignored'))
    out.append('};')
    out.append('')
    tables = [('UDExtSaberTypeNames', 'saberTable', string_table(mp_sab, 'saberTable')),
              ('UDExtSaberMoveNames', 'saberMoveTable', string_table(mp_sab, 'saberMoveTable')),
              ('UDExtForcePowerNames', 'FPTable', string_table(read('code/game/NPC_stats.cpp'), 'FPTable')),
              ('UDExtSaberColorNames', 'TranslateSaberColor', stricmp_names(mp_sab, 'TranslateSaberColor')),
              ('UDExtSaberStyleNames', 'TranslateSaberStyle', stricmp_names(mp_sab, 'TranslateSaberStyle'))]
    for title, origin, names in tables:
        out.append('// %s\'s names' % origin)
        out.append('static const char *const %s[] = {' % title)
        for i in range(0, len(names), 4):
            out.append('    ' + ' '.join(c_string(n) + ',' for n in names[i:i + 4]))
        out.append('};')
        out.append('')
    sp_npc, mp_npc = read('code/game/NPC_stats.cpp'), read('codemp/game/NPC_stats.c')
    rows = {}
    for game, source in (('SP', sp_npc), ('MP', mp_npc)):
        for key, body in npc_branches(source):
            rows.setdefault(key, {})[game] = npc_row(key, body)
    behaviors = {'SP': enum_count(read('code/game/bstate.h'), 'typedef enum //# bState_e', 'NUM_BSTATES'),
                 'MP': enum_count(read('codemp/game/g_public.h'), 'typedef enum //# bState_e', 'NUM_BSTATES')}
    out.append('// the NPCs\' keys (NPC_ParseParms\' branches): what each reads, the checks it makes')
    out.append('// and what it prints where one fails, what its value is, in single player')
    out.append('// (code/game/NPC_stats.cpp) and multiplayer (codemp/game/NPC_stats.c)')
    out.append('static const UDExtNPCRow UDExtNPCKeyTable[] = {')

    def half(row, game):
        if row is None:
            return 'UDExtNPCReadNone, { { UDExtNPCCheckNone } }, UDExtValueIgnored'
        read, checks, kind = row
        cs = []
        for condition, a, b, fmt, yellow in checks:
            if condition == 'Behavior':
                a, b = '0', str(behaviors[game] - 1)
                condition = 'Outside'
            cs.append('{ UDExtNPCCheck%s, %s, %s, %s }' % (condition, a, b, c_string(('^3' if yellow else '') + fmt)))
        return 'UDExtNPCRead%s, { %s }, UDExtValue%s' % (read, ', '.join(cs) or '{ UDExtNPCCheckNone }', kind)
    for key, games in rows.items():
        hand = 'YES' if key in UDExtNPCHandPorted else 'NO'
        out.append('    { %s, %s, %s, %s },' % (c_string(key), hand,
                   half(games.get('SP'), 'SP') if 'SP' in games else 'UDExtNPCReadAbsent, { { UDExtNPCCheckNone } }, UDExtValueIgnored',
                   half(games.get('MP'), 'MP') if 'MP' in games else 'UDExtNPCReadAbsent, { { UDExtNPCCheckNone } }, UDExtValueIgnored'))
    out.append('};')
    out.append('')
    rank = stricmp_names(sp_npc, 'TranslateRankName')
    tables = [('UDExtTeamNamesSinglePlayer', 'TeamTable', string_table(sp_npc, 'TeamTable')),
              ('UDExtTeamNamesMultiplayer', 'TeamTable', string_table(mp_npc, 'TeamTable')),
              ('UDExtClassNamesSinglePlayer', 'ClassTable', string_table(sp_npc, 'ClassTable')),
              ('UDExtClassNamesMultiplayer', 'ClassTable', string_table(mp_npc, 'ClassTable')),
              ('UDExtRankNames', 'TranslateRankName', rank),
              ('UDExtMoveTypeNames', 'MoveTypeNameToEnum', stricmp_names(sp_npc, 'MoveTypeNameToEnum')),
              ('UDExtWeaponNamesSinglePlayer', 'WPTable', string_table(read('code/game/Q3_Interface.cpp'), 'WPTable')),
              ('UDExtWeaponNamesMultiplayer', 'WPTable', string_table(read('codemp/game/bg_saga.c'), 'WPTable')),
              ('UDExtForcePowerNamesMultiplayer', 'FPTable', string_table(read('codemp/game/bg_saga.c'), 'FPTable')),
              ('UDExtSiegeClassFlagNames', 'bgSiegeClassFlagNames', string_table(read('codemp/game/bg_saga.c'), 'bgSiegeClassFlagNames')),
              ('UDExtSiegeStanceNames', 'StanceTable', string_table(read('codemp/game/bg_saga.c'), 'StanceTable')),
              ('UDExtSiegeHoldableNames', 'HoldableTable', string_table(read('codemp/game/bg_saga.c'), 'HoldableTable')),
              ('UDExtSiegePowerupNames', 'PowerupTable', string_table(read('codemp/game/bg_saga.c'), 'PowerupTable'))]
    for title, origin, names in tables:
        out.append('// %s\'s names' % origin)
        out.append('static const char *const %s[] = {' % title)
        for i in range(0, len(names), 4):
            out.append('    ' + ' '.join(c_string(n) + ',' for n in names[i:i + 4]))
        out.append('};')
        out.append('')
    weapons, items = read('code/game/g_weaponLoad.cpp'), read('code/game/g_itemLoad.cpp')
    funcs = re.findall(r'\{"(\w+)",\s*\w+\}', weapons[weapons.index('func_t\tfuncs[]'):])
    enums = {'AMMO_NONE': 0, 'AMMO_MAX': enum_count(read('code/game/weapons.h'), 'typedef enum //# ammo_e', 'AMMO_MAX')}
    for title, source, table, prefix, file in (('UDExtWeaponsDatKeyTable', weapons, 'wpnParms_t WpnParms[]', 'WPN', 'weapons.dat'),
                                               ('UDExtItemsDatKeyTable', items, 'itemParms_t ItemParms[', 'IT', 'items.dat')):
        functions = dat_functions(source, prefix)
        rows = []
        for key, function in dat_table(source, table):
            read_, length, names, names_message, check, kind = dat_row(key, functions[function], enums, funcs)
            names_name = 'NULL'
            if names:
                names_name = 'UDExtDatNames_%s' % function
                out.append('// %s\'s names' % function)
                out.append('static const char *const %s[] = {' % names_name)
                for i in range(0, len(names), 4):
                    out.append('    ' + ' '.join(c_string(n) + ',' for n in names[i:i + 4]))
                out.append('};')
                out.append('')
            rows.append('    { %s, UDExtDatRead%s, %d, %s, %s, %d, %s, { UDExtNPCCheck%s, %s, %s, %s }, UDExtValue%s },' % (
                c_string(key), read_, length[0] if length else 0, c_string(length[1]) if length else 'NULL',
                names_name, len(names) if names else 0, c_string(names_message) if names_message else 'NULL',
                'Outside' if check else 'None', check[0] if check else 0, check[1] if check else 0,
                c_string(check[2]) if check else 'NULL', kind))
        out.append('// single player\'s %s keys (%s): what each function reads, the longest string' % (file, table.split()[1].split('[')[0]))
        out.append('// it takes and what it prints of a longer one, the names it looks a string up in and')
        out.append('// what it prints of another, the check it makes of a number and what it prints where')
        out.append('// it fails, and what the value is')
        out.append('static const UDExtDatRow %s[] = {' % title)
        out.extend(rows)
        out.append('};')
        out.append('')
    sys.stdout.write('\n'.join(out))


if __name__ == '__main__':
    main()
