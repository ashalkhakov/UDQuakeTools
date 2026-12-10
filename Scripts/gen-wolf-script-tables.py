#!/usr/bin/env python3
"""gen-wolf-script-tables.py <iortcw> > Sources/Libraries/UDWolfScripts/UDWolfScriptTables.inc

Extracts RTCW's script tables from iortcw (SP and MP): the events, the
actions (each with its function's header comment: syntax, description),
the AI attributes and the state names. Prints UDWolfScriptTables.inc."""
import re, sys, os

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
    s = s.replace('\\', '\\\\').replace('"', '\\"')
    return '@"%s"' % s

def words(rows, docs, fn_comment=True):
    out = []
    for name, fn, comment in rows:
        syntax, desc = docs.get(fn, ('', ''))
        if not desc and comment:
            desc = comment
        out.append((name, syntax, desc))
    return out

ai = read(os.path.join(SP, 'ai_cast_script.c'))
ai_actions_doc = comments(read(os.path.join(SP, 'ai_cast_script_actions.c')))
sp = read(os.path.join(SP, 'g_script.c'))
sp_doc = comments(read(os.path.join(SP, 'g_script_actions.c')))
mp = read(os.path.join(MP, 'g_script.c'))
mp_doc = comments(read(os.path.join(MP, 'g_script_actions.c')))

ai_events = [(n, '', c) for n, f, c in table(ai, 'cast_script_event_define_t scriptEvents[]')]
ai_actions = words(table(ai, 'cast_script_stack_action_t scriptActions[]'), ai_actions_doc)
sp_events = [(n, '', c) for n, f, c in table(sp, 'g_script_event_define_t gScriptEvents[]')]
sp_actions = words(table(sp, 'g_script_stack_action_t gScriptActions[]'), sp_doc)
mp_events = [(n, '', c) for n, f, c in table(mp, 'g_script_event_define_t gScriptEvents[]')]
mp_actions = words(table(mp, 'g_script_stack_action_t gScriptActions[]'), mp_doc)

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
for v in ['UDAIEvents', 'UDAIActions', 'UDEntityEventsSP', 'UDEntityActionsSP', 'UDEntityEventsMP', 'UDEntityActionsMP', 'UDAIAttributes', 'UDAnimStates']:
    print('#define %sCount (sizeof %s / sizeof %s[0])' % (v, v, v))
