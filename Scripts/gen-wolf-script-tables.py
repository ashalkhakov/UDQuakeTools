#!/usr/bin/env python3
"""gen-wolf-script-tables.py <iortcw> > Sources/Libraries/UDWolfScripts/UDWolfScriptTables.inc

Extracts RTCW's script tables from iortcw (SP and MP): the events, the
actions (each with its function's header comment: syntax, description),
the AI attributes and the state names; the items (bg_itemlist) and the
animation conditions' values (bg_animation.c); and each action's params
from Scripts/wolf-script-actions.json, which was read from the action
functions by hand. Prints UDWolfScriptTables.inc."""
import re, sys, os, json

IORTCW = sys.argv[1]
SP = os.path.join(IORTCW, 'SP/code/game')
MP = os.path.join(IORTCW, 'MP/code/game')

def read(path):
    return open(path, encoding='latin-1').read()

def table(src, start):
    """The {"name", Function} rows of the array starting with @a start."""
    i = src.index(start)
    body = src[i:src.index('};', i)]
    rows = []
    for line in body.split('\n'):
        if line.strip().startswith('//'):
            continue
        m = re.match(r'\s*\{\s*"([^"]+)"\s*,\s*([A-Za-z0-9_]+)\s*\}', line)
        if m:
            comment = ''
            c = re.search(r'\}\s*,?\s*//\s*(.*)$', line)
            if c:
                comment = c.group(1).strip()
            rows.append((m.group(1), m.group(2), comment))
    return rows

def comments(src):
    """Each function's header comment: name -> (syntax, description)."""
    out = {}
    for m in re.finditer(r'/\*(.*?)\*/', src, re.S):
        lines = [l.strip() for l in m.group(1).split('\n')]
        body = [l for l in lines if not re.match(r'^=+$', l)]
        body = [l for l in body]
        while body and not body[0]:
            body.pop(0)
        if not body or not re.match(r'^\w+$', body[0]):
            continue
        name = body[0]
        syntax, desc = [], []
        for l in body[1:]:
            sm = re.match(r'(?i)syntax\s*:\s*(.*)', l)
            if sm:
                syntax.append(sm.group(1).strip())
            elif l and not l.startswith('---') and not re.match(r'^\(SA\)|^//', l):
                desc.append(l)
        out[name] = (' / '.join(syntax), ' '.join(desc))
    return out

def cstr(s):
    s = s.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n').replace('?', '\\?')
    return '@"%s"' % s

SPEC = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'wolf-script-actions.json')))

def words(rows, docs, game):
    summaries = {a['action']: a['summary'] for a in SPEC[game]}
    out = []
    for name, fn, comment in rows:
        syntax, desc = docs.get(fn, ('', ''))
        if not desc and comment:
            desc = comment
        # a comment that says nothing of what it does ("----(SA) added"): what reading the function said
        if (not desc or desc.startswith('----')) and summaries.get(name):
            desc = summaries[name]
        out.append((name, syntax, desc))
    return out

ai = read(os.path.join(SP, 'ai_cast_script.c'))
ai_actions_doc = comments(read(os.path.join(SP, 'ai_cast_script_actions.c')))
sp = read(os.path.join(SP, 'g_script.c'))
sp_doc = comments(read(os.path.join(SP, 'g_script_actions.c')))
mp = read(os.path.join(MP, 'g_script.c'))
mp_doc = comments(read(os.path.join(MP, 'g_script_actions.c')))

ai_events = [(n, '', c) for n, f, c in table(ai, 'cast_script_event_define_t scriptEvents[]')]
ai_actions = words(table(ai, 'cast_script_stack_action_t scriptActions[]'), ai_actions_doc, 'ai')
sp_events = [(n, '', c) for n, f, c in table(sp, 'g_script_event_define_t gScriptEvents[]')]
sp_actions = words(table(sp, 'g_script_stack_action_t gScriptActions[]'), sp_doc, 'sp')
mp_events = [(n, '', c) for n, f, c in table(mp, 'g_script_event_define_t gScriptEvents[]')]
mp_actions = words(table(mp, 'g_script_stack_action_t gScriptActions[]'), mp_doc, 'mp')

castsrc = read(os.path.join(SP, 'ai_cast.c'))
i = castsrc.index('char *castAttributeStrings[]')
attributes = re.findall(r'"([A-Z_]+)"', castsrc[i:castsrc.index('};', i)])
bg = read(os.path.join(SP, 'bg_animation.c'))
i = bg.index('animStringItem_t animStateStr[]')
states = re.findall(r'\{"([A-Z]+)"', bg[i:bg.index('};', i)])

def emit(name, rows, origin):
    print('// %s' % origin)
    print('static const UDWolfScriptRow %s[] = {' % name)
    for n, syntax, desc in rows:
        print('    { %s, %s, %s },' % (cstr(n), cstr(syntax), cstr(desc)))
    print('};')
    print()

print('''/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDWolfScriptTables.inc — Return to Castle Wolfenstein's script tables, as
 * iortcw has them (GPL-3.0): the events and actions each parser knows, in
 * the engine's order, each action with its function's header comment (its
 * syntax and what it does); the AI attributes and the state names.
 * Generated from iortcw's SP and MP game code; edit scripts/gen-wolf-script-tables.py, not this.
 * Included by UDWolfScriptLanguage.m alone.
 */

typedef struct UDWolfScriptRow {
    NSString *__unsafe_unretained name;
    NSString *__unsafe_unretained syntax;
    NSString *__unsafe_unretained summary;
} UDWolfScriptRow;
''')
emit('UDAIEvents', ai_events, 'ai_cast_script.c, scriptEvents')
emit('UDAIActions', ai_actions, 'ai_cast_script.c, scriptActions; ai_cast_script_actions.c')
emit('UDEntityEventsSP', sp_events, 'SP g_script.c, gScriptEvents')
emit('UDEntityActionsSP', sp_actions, 'SP g_script.c, gScriptActions; g_script_actions.c')
emit('UDEntityEventsMP', mp_events, 'MP g_script.c, gScriptEvents')
emit('UDEntityActionsMP', mp_actions, 'MP g_script.c, gScriptActions; g_script_actions.c')
print('// ai_cast.c, castAttributeStrings')
print('static NSString *const UDAIAttributes[] = { %s };' % ', '.join(cstr(a) for a in attributes))
print()
print('// bg_animation.c, animStateStr')
print('static NSString *const UDAnimStates[] = { %s };' % ', '.join(cstr(s) for s in states))
print()

def strip_comments(src):
    src = re.sub(r'/\*.*?\*/', ' ', src, flags=re.S)
    return re.sub(r'//[^\n]*', ' ', src)

def braced(src, start):
    """The text inside the braces opening at src[start]."""
    depth = 0
    for i in range(start, len(src)):
        if src[i] == '{':
            depth += 1
        elif src[i] == '}':
            depth -= 1
            if depth == 0:
                return src[start + 1:i]
    raise ValueError('unclosed brace')

def fields(body):
    """A struct initializer's top-level fields."""
    out, depth, cur = [], 0, ''
    for c in body:
        if c in '{(':
            depth += 1
        elif c in '})':
            depth -= 1
        if c == ',' and depth == 0:
            out.append(cur.strip())
            cur = ''
        else:
            cur += c
    if cur.strip():
        out.append(cur.strip())
    return out

def cvalue(field):
    m = re.match(r'^"((?:[^"\\]|\\.)*)"$', field)
    return m.group(1) if m else None

# bg_misc.c, bg_itemlist: each item's classname, pickup_name, giType, giTag (index 0 left alone)
misc = strip_comments(read(os.path.join(SP, 'bg_misc.c')))
i = misc.index('gitem_t bg_itemlist[]')
body = braced(misc, misc.index('{', i))
items, j = [], 0
while True:
    k = body.find('{', j)
    if k < 0:
        break
    entry = braced(body, k)
    j = k + len(entry) + 2
    f = fields(entry)
    classname = cvalue(f[0])
    if classname is None:
        continue
    items.append((classname, cvalue(f[5]) or '', f[7], f[8]))

# bg_animation.c: the conditions, and the values each takes (BG_IndexForString's lists)
anim = strip_comments(read(os.path.join(SP, 'bg_animation.c')))
def strings(name):
    i = anim.index(name + '[]')
    return [v for v in re.findall(r'\{\s*"([^"]*)"', braced(anim, anim.index('{', i))) if v != '** UNUSED **']
conditions = strings('animConditionsStr')
i = anim.index('animConditionsTable[NUM_ANIM_CONDITIONS]')
lists = re.findall(r'\{\s*ANIM_CONDTYPE_\w+\s*,\s*(\w+)\s*\}', braced(anim, anim.index('{', i)))
# weaponStrings: each weapon's IT_WEAPON item's pickup_name (BG_InitWeaponStrings)
weapon_names, seen = [], set()
for classname, pickup, gitype, gitag in items:
    if gitype == 'IT_WEAPON' and gitag not in seen:
        seen.add(gitag)
        weapon_names.append(pickup)
condition_values = []
for name, values in zip(conditions, lists):
    if values == 'NULL':
        condition_values.append((name, None))
    elif values == 'weaponStrings':
        condition_values.append((name, [w for w in weapon_names if w]))   # a weapon's item with no pickup_name: no token matches it
    else:
        condition_values.append((name, strings(values)))

print('// bg_misc.c, bg_itemlist: classname, pickup_name, giType')
print('typedef struct UDWolfItemRow {')
print('    NSString *__unsafe_unretained classname;')
print('    NSString *__unsafe_unretained pickupName;')
print('    NSString *__unsafe_unretained type;')
print('} UDWolfItemRow;')
print('static const UDWolfItemRow UDWolfItems[] = {')
for classname, pickup, gitype, gitag in items:
    print('    { %s, %s, %s },' % (cstr(classname), cstr(pickup), cstr(gitype)))
print('};')
print()
# The AI characters: g_spawn.c's spawns (ai_* classname, SP_ai_* function),
# ai_cast_characters.c's SP_ai_* (its AICHAR_*) and aiDefaults (its default
# model/skin: the first string after the team)
chars_src = read(os.path.join(SP, 'ai_cast_characters.c'))
spawn_src = read(os.path.join(SP, 'g_spawn.c'))
defaults_body = chars_src[chars_src.index('aiDefaults[NUM_CHARACTERS] = {'):]
default_skins = {}
for m in re.finditer(r'//\s*(AICHAR_\w+)', defaults_body[:defaults_body.index('\n};')]):
    rest = defaults_body[m.end():]
    skin = re.search(r'AITEAM_\w+\s*,[^\n]*\n\s*"([^"]*)"', rest)
    default_skins.setdefault(m.group(1), skin.group(1))
spawn_chars = dict(re.findall(r'void\s+(SP_ai_\w+)\s*\(\s*gentity_t\s*\*\s*ent\s*\)\s*\{[^}]*?AICast_DelayedSpawnCast\(\s*ent\s*,\s*(AICHAR_\w+)', chars_src))
characters = [(classname, default_skins[spawn_chars[func]])
              for classname, func in re.findall(r'\{\s*"(ai_\w+)"\s*,\s*(SP_ai_\w+)\s*\}', spawn_src) if func in spawn_chars]
print('// The AI characters: an ai_* classname and its default "skin" (model/skin),')
print('// g_spawn.c, ai_cast_characters.c SP_ai_* and aiDefaults')
print('typedef struct UDWolfCharacterRow {')
print('    NSString *__unsafe_unretained classname;')
print('    NSString *__unsafe_unretained skin;')
print('} UDWolfCharacterRow;')
print('static const UDWolfCharacterRow UDWolfCharacters[] = {')
for classname, skin in characters:
    print('    { %s, %s },' % (cstr(classname), cstr(skin)))
print('};')
print()
print('// bg_animation.c, animConditionsStr and animConditionsTable: the values each takes ("|" between them;')
print('// nil where the table has none: the game crashes reading one)')
print('typedef struct UDWolfConditionRow {')
print('    NSString *__unsafe_unretained name;')
print('    NSString *__unsafe_unretained _Nullable values;')
print('} UDWolfConditionRow;')
print('static const UDWolfConditionRow UDAnimConditions[] = {')
for name, values in condition_values:
    print('    { %s, %s },' % (cstr(name), 'nil' if values is None else cstr('|'.join(values))))
print('};')
print()

# Scripts/wolf-script-actions.json: each action's params
print('/// An action\'s param, as its function reads it (wolf-script-actions.json).')
print('typedef struct UDWolfParamRow {')
for field in ('action', 'name', 'kind', 'words', 'note', 'missing', 'unknown', 'classname'):
    print('    NSString *__unsafe_unretained _Nullable %s;' % field)
print('    BOOL optional, rest, anywhere, missingFatal, unknownFatal, ignored, hasMinimum, hasMaximum;')
print('    int minimum, maximum;')
print('} UDWolfParamRow;')
def cnil(s):
    return 'nil' if not s else cstr(s)
def emit_params(name, game):
    print('static const UDWolfParamRow %s[] = {' % name)
    for a in SPEC[game]:
        for p in a['params']:
            missing = p.get('missing') or {}
            unknown = p.get('unknown') if isinstance(p.get('unknown'), dict) else {}
            rng = p.get('range') or [None, None]
            print('    { %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %d, %d },' % (
                cstr(a['action']), cstr(p['name']), cstr(p['kind']), cnil('|'.join(p['words'])), cnil(p.get('note')),
                cnil(missing.get('message')), cnil(unknown.get('message')), cnil(p.get('classname')),
                'YES' if p['optional'] else 'NO', 'YES' if p.get('rest') else 'NO', 'YES' if p.get('anywhere') else 'NO',
                'YES' if missing.get('fatal') else 'NO', 'YES' if unknown.get('fatal') else 'NO',
                'YES' if p.get('unknown') == 'ignored' else 'NO',
                'YES' if rng[0] is not None else 'NO', 'YES' if rng[1] is not None else 'NO', rng[0] or 0, rng[1] or 0))
    print('};')
    print()
emit_params('UDAIParams', 'ai')
emit_params('UDEntityParamsSP', 'sp')
emit_params('UDEntityParamsMP', 'mp')
print('/// An action the game always stops at (its G_Error), nil for none.')
print('typedef struct UDWolfFailRow {')
print('    NSString *__unsafe_unretained action;')
print('    NSString *__unsafe_unretained message;')
print('} UDWolfFailRow;')
print('static const UDWolfFailRow UDAIFails[] = {')
for a in SPEC['ai']:
    if a.get('fails'):
        print('    { %s, %s },' % (cstr(a['action']), cstr(a['fails'])))
print('};')
print()
for v in ['UDAIEvents', 'UDAIActions', 'UDEntityEventsSP', 'UDEntityActionsSP', 'UDEntityEventsMP', 'UDEntityActionsMP', 'UDAIAttributes', 'UDAnimStates',
          'UDWolfItems', 'UDWolfCharacters', 'UDAnimConditions', 'UDAIParams', 'UDEntityParamsSP', 'UDEntityParamsMP', 'UDAIFails']:
    print('#define %sCount (sizeof %s / sizeof %s[0])' % (v, v, v))
