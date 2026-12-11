#!/usr/bin/env python3
"""gen-menu-game-tables.py <projects> > Sources/Libraries/UDMenus/UDMenuGameTables.inc

What each game's menus may name that the menu system itself does not know,
from the games' sources under <projects> (ioq3, iortcw in
spearmint-d3-physics/iortcw, OpenJK):

- the UI module's own script commands (ui_main.c's UI_RunMenuScript: a
  menu's "uiScript <command> …"), each with the arguments it reads
  (String_Parse, Int_Parse), named as its code names them;
- the cvars the game registers (the ui's, the cgame's and the game's
  cvarTable, XCVAR_DEF, and the engine's Cvar_Get), each with its default
  and the module that registers it first.

Prints UDMenuGameTables.inc: UDMenuGameScripts[] and UDMenuCvars[], each
entry's dialects as UDMenuDialects bits."""
import re, os, sys

ROOT = sys.argv[1]
P = lambda *p: os.path.join(ROOT, *p)
W = lambda *p: os.path.join(ROOT, 'spearmint-d3-physics/iortcw', *p)
GAMES = [
    ('UDMenuTA', P('ioq3/code/ui/ui_main.c'),
     {'ui': [P('ioq3/code/ui')], 'cgame': [P('ioq3/code/cgame')], 'game': [P('ioq3/code/game')],
      'engine': [P('ioq3/code', d) for d in ('client', 'qcommon', 'server', 'renderergl1', 'renderercommon', 'sdl', 'sys')]}),
    ('UDMenuWolfSP', W('SP/code/ui/ui_main.c'),
     {'ui': [W('SP/code/ui')], 'cgame': [W('SP/code/cgame')], 'game': [W('SP/code/game')],
      'engine': [W('SP/code', d) for d in ('client', 'qcommon', 'server', 'renderer', 'sdl', 'sys')]}),
    ('UDMenuWolfMP', W('MP/code/ui/ui_main.c'),
     {'ui': [W('MP/code/ui')], 'cgame': [W('MP/code/cgame')], 'game': [W('MP/code/game')],
      'engine': [W('MP/code', d) for d in ('client', 'qcommon', 'server', 'renderer', 'sdl', 'sys')]}),
    ('UDMenuJAMP', P('OpenJK/codemp/ui/ui_main.c'),
     {'ui': [P('OpenJK/codemp/ui')], 'cgame': [P('OpenJK/codemp/cgame')], 'game': [P('OpenJK/codemp/game')],
      'engine': [P('OpenJK/codemp', d) for d in ('client', 'qcommon', 'server', 'rd-vanilla', 'rd-common')]
                + [P('OpenJK/shared/sys'), P('OpenJK/shared/sdl')]}),
    ('UDMenuJASP', P('OpenJK/code/ui/ui_main.cpp'),
     {'ui': [P('OpenJK/code/ui')], 'cgame': [P('OpenJK/code/cgame')], 'game': [P('OpenJK/code/game')],
      'engine': [P('OpenJK/code', d) for d in ('client', 'qcommon', 'server', 'rd-vanilla', 'rd-common', 'win32')]
                + [P('OpenJK/shared/sys'), P('OpenJK/shared/sdl')]}),
]

def strip_comments(t):
    t = re.sub(r'/\*.*?\*/', '', t, flags=re.S)
    return re.sub(r'//[^\n]*', '', t)

# ---- UI_RunMenuScript ----------------------------------------------------
def run_menu_script(text):
    m = re.search(r'^(?:static\s+)?(?:void|qboolean)\s+UI_RunMenuScript\s*\([^)]*\)\s*\{', text, re.M)
    i, depth = m.end(), 1
    while depth:
        depth += text[i] == '{'
        depth -= text[i] == '}'
        i += 1
    return text[m.end():i]

BRANCH = re.compile(r'(?:Q_stricmp|stricmp)\s*\(\s*(?:name|command)\s*,\s*"([^"]+)"\s*\)\s*==\s*0'
                    r'|!\s*(?:Q_stricmp|stricmp)\s*\(\s*(?:name|command)\s*,\s*"([^"]+)"\s*\)')
READ = re.compile(r'\b(String_Parse|Int_Parse|Float_Parse)\s*\(\s*args\s*,\s*&?\s*([A-Za-z_]\w*)')
# what an argument names, by its variable's name
KINDS = {
    'number': {'objectiveIndex', 'sortColumn', 'stat', 'ammoAmount', 'ammoIndex', 'amount', 'inventoryIndex',
               'slotIndex', 'weaponIndex'},
    'shader': {'backgroundName'},
    'cvar': {'cvarLitArg', 'cvarNormalArg', 'cvarName'},
    'item': {'itemArg', 'itemName', 'litItemName'},
    'menu': {'menuName', 'warningMenuName'},
    'sound': {'soundfile'},
}

def kind_of(command, read, var):
    if read in ('Int_Parse', 'Float_Parse'):
        return 'number'
    if command.lower() == 'update':
        return 'cvar'   # UI_Update's names: the cvars it updates by
    for kind, names in KINDS.items():
        if var in names:
            return kind
    return 'word'

def game_scripts(path):
    body = run_menu_script(strip_comments(open(path, encoding='latin-1').read()))
    branches = list(BRANCH.finditer(body))
    out, seen = [], set()
    for k, m in enumerate(branches):
        name = m.group(1) or m.group(2)
        end = branches[k + 1].start() if k + 1 < len(branches) else len(body)
        if name.lower() in seen:
            continue
        seen.add(name.lower())
        args = ' '.join('%s:%s' % (var, kind_of(name, read, var)) for read, var in READ.findall(body[m.end():end]))
        out.append((name, args))
    return out

# ---- cvars ---------------------------------------------------------------
S = r'"((?:[^"\\]|\\.)*)"'
CVARS = [
    re.compile(r'\{\s*&?\s*[\w.\[\]]+\s*,\s*' + S + r'\s*,\s*' + S),     # cvarTable_t's entries
    re.compile(r'\{\s*NULL\s*,\s*' + S + r'\s*,\s*' + S),
    re.compile(r'XCVAR_DEF\s*\(\s*(\w+)\s*,\s*' + S),                  # OpenJK multiplayer's
    re.compile(r'\b(?:Cvar_Get|ri\.Cvar_Get|ri->Cvar_Get|gi\.cvar'
               r'|(?:trap_|trap->|cgi_)?Cvar_Register\s*\(\s*\w+\s*,)\s*\(?\s*' + S + r'\s*,\s*' + S),
]

def cvars(modules):
    seen, rows = set(), []
    for module in ('ui', 'cgame', 'game', 'engine'):
        for folder in modules[module]:
            if not os.path.isdir(folder):
                continue
            for name in sorted(os.listdir(folder)):
                if not re.search(r'\.(c|cpp|h)$', name):
                    continue
                text = strip_comments(open(os.path.join(folder, name), encoding='latin-1').read())
                for pattern in CVARS:
                    for m in pattern.finditer(text):
                        cvar, default = m.group(1), m.group(2)
                        if not re.fullmatch(r'[A-Za-z_][\w.]*', cvar) or cvar.lower() in seen:
                            continue
                        seen.add(cvar.lower())
                        rows.append((cvar, default, module))
    return rows

def c(s):
    return '"%s"' % s.replace('\\', '\\\\').replace('"', '\\"') if not s.startswith('"') else s

scripts, variables = {}, {}
for bit, ui_main, modules in GAMES:
    for name, args in game_scripts(ui_main):
        scripts.setdefault((name, args), []).append(bit)
    for cvar, default, module in cvars(modules):
        variables.setdefault((cvar, default, module), []).append(bit)

print('// Generated by Scripts/gen-menu-game-tables.py from ioq3, iortcw and OpenJK: do not edit.')
print('// The UI modules\' own script commands (UI_RunMenuScript), their arguments as name:kind.')
print('static const UDMenuGameScript UDMenuGameScripts[] = {')
for (name, args), bits in scripts.items():
    print('    { %s, %s, %s },' % (c(name), c(args), ' | '.join(bits)))
print('    { NULL, NULL, 0 }')
print('};')
print()
print('// The cvars each game registers: name, default, the module registering it first.')
print('static const UDMenuGameCvar UDMenuGameCvars[] = {')
for (cvar, default, module), bits in variables.items():
    print('    { %s, "%s", %s, %s },' % (c(cvar), default, c(module), ' | '.join(bits)))
print('    { NULL, NULL, NULL, 0 }')
print('};')
