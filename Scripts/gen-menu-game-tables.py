#!/usr/bin/env python3
"""gen-menu-game-tables.py [<projects>]

Regenerates the tables of Sources/Libraries/UDMenus that are data, not code:

UDMenuGameTables.inc: what each game's menus may name that the menu system
itself does not know:
- the UI module's own script commands (a menu's "uiScript <command> …"),
  each with the arguments it reads, named as its code names them (Team
  Arena's and RTCW's, from ioquake3's and iortcw's ui_main.c under
  <projects>: ioq3, spearmint-d3-physics/iortcw), or as the data file
  names them (Jedi Academy's, Data/jka-menus.json's uiScripts);
- the cvars the game registers (the ui's, the cgame's and the game's
  cvarTable, and the engine's Cvar_Get), each with its default and the
  module that registers it first (Jedi Academy's: the data file's cvars).
It holds UDMenuGameScripts[] and UDMenuCvars[], each entry's dialects as
UDMenuDialects bits, rows of the same name and arguments (or default and
module) merged across the games.

UDMenuJATables.inc: Jedi Academy's keywords and script commands (which game
has each), its names read in place of numbers, its item flags, the feeders
the game fills, the defer reasons and the games' animation lists (from
UDExtData's data file, Data/extdata.json, read here: no library depends on
another for them), all from the data file.

<projects> defaults to the folder this repository is in. Rerun it after
editing the data file."""
import json, os, re, sys

here = os.path.dirname(os.path.abspath(__file__))
repo = os.path.normpath(os.path.join(here, '..'))
library = os.path.join(repo, 'Sources', 'Libraries', 'UDMenus')
ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(repo)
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
]
JA_BITS = {'mp': 'UDMenuJAMP', 'sp': 'UDMenuJASP'}

def load(path):
    with open(path, encoding='utf-8') as f:
        return json.load(f)

data = load(os.path.join(library, 'Data', 'jka-menus.json'))
extdata = load(os.path.join(repo, 'Sources', 'Libraries', 'UDExtData', 'Data', 'extdata.json'))

def strip_comments(text):
    """The C text without its comments; strings kept."""
    return re.sub(r'//[^\n]*|/\*.*?\*/|("(?:[^"\\\n]|\\.)*")',
                  lambda m: m.group(1) or ' ', text, flags=re.S)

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
    'number': {'objectiveIndex', 'sortColumn', 'stat'},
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
    re.compile(r'\b(?:Cvar_Get|ri\.Cvar_Get|(?:trap_)?Cvar_Register\s*\(\s*\w+\s*,)\s*\(?\s*' + S + r'\s*,\s*' + S),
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
    if s is None:
        return 'NULL'
    out = []
    for byte in s.encode('latin-1'):
        ch = chr(byte)
        if ch in '\\"':
            out.append('\\' + ch)
        elif ch == '?':
            out.append('\\?')   # no trigraphs
        elif 32 <= byte < 127:
            out.append(ch)
        else:
            out.append('\\%03o' % byte)
    return '"' + ''.join(out) + '"'

def bits(games):
    return ' | '.join(JA_BITS[g] for g in games) or '0'

scripts, variables = {}, {}
for bit, ui_main, modules in GAMES:
    for name, args in game_scripts(ui_main):
        scripts.setdefault((name, args), []).append(bit)
    for cvar, default, module in cvars(modules):
        # a C string's escapes, as the source has them
        default = bytes(default, 'latin-1').decode('unicode_escape')
        variables.setdefault((cvar, default, module), []).append(bit)
for row in data['uiScripts']['commands']:
    args = ' '.join('%s:%s' % (a['name'], a['kind']) for a in row['arguments'])
    scripts.setdefault((row['name'], args), []).extend(JA_BITS[g] for g in row['games'])
for row in data['cvars']['cvars']:
    variables.setdefault((row['name'], row['default'], row['module']), []).extend(JA_BITS[g] for g in row['games'])

lines = ['// Generated by Scripts/gen-menu-game-tables.py from ioquake3, iortcw and',
         '// Sources/Libraries/UDMenus/Data/jka-menus.json: do not edit; regenerate.',
         '// The UI modules\' own script commands (uiScript), their arguments as name:kind.',
         'static const UDMenuGameScript UDMenuGameScripts[] = {']
for (name, args), owners in scripts.items():
    lines.append('    { %s, %s, %s },' % (c(name), c(args), ' | '.join(owners)))
lines += ['    { NULL, NULL, 0 }', '};', '',
          '// The cvars each game registers: name, default, the module registering it first.',
          'static const UDMenuGameCvar UDMenuGameCvars[] = {']
for (cvar, default, module), owners in variables.items():
    lines.append('    { %s, %s, %s, %s },' % (c(cvar), c(default), c(module), ' | '.join(owners)))
lines += ['    { NULL, NULL, NULL, 0 }', '};', '']
with open(os.path.join(library, 'UDMenuGameTables.inc'), 'w', encoding='latin-1') as f:
    f.write('\n'.join(lines))

# ---- Jedi Academy's tables -----------------------------------------------
lines = ['// Generated by Scripts/gen-menu-game-tables.py from',
         '// Sources/Libraries/UDMenus/Data/jka-menus.json and',
         '// Sources/Libraries/UDExtData/Data/extdata.json: do not edit; regenerate.',
         '']

def entries(name, rows, comment):
    lines.append('// ' + comment)
    lines.append('static const UDMenuJAEntry %s[] = {' % name)
    for row in rows:
        lines.append('    { %s, %s },' % (c(row['name']), bits(row['games'])))
    lines.extend(['    { NULL, 0 }', '};', ''])

entries('UDMenuJAItemKeywords', data['itemKeywords']['keywords'],
        'The item keywords Jedi Academy adds to Team Arena\'s, and which game has each.')
entries('UDMenuJAMenuKeywords', data['menuKeywords']['keywords'],
        'The menu keywords Jedi Academy adds to Team Arena\'s.')
entries('UDMenuJACommands', data['scriptCommands']['commands'],
        'Every script command of Jedi Academy\'s, in its table\'s order.')

def names(name, rows, comment):
    lines.append('// ' + comment)
    lines.append('static const char *const %s[] = {' % name)
    for i, row in enumerate(rows):
        if row['number'] != i:
            sys.exit('jka-menus.json: %s is not numbered from 0' % name)
        lines.append('    %s,' % c(row['name']))
    lines.extend(['    NULL', '};', ''])

types = data['itemTypes']['types']
names('UDMenuJAItemTypeNames', [t for t in types if 'sp' in t['games']],
      'The item types single player reads by name, by number.')
names('UDMenuJAWindowStyleNames', data['windowStyles'], 'The window styles by name.')
names('UDMenuJAAlignmentNames', data['alignments'], 'The alignments by name.')

lines.append('// The item flags flag adds by name.')
lines.append('static const UDMenuJAValue UDMenuJAItemFlags[] = {')
for row in data['itemFlags']:
    lines.append('    { %s, %d },' % (c(row['name']), row['value']))
lines += ['    { NULL, 0 }', '};', '']

lines.append('// The feeders whose cvarStrList "feeder" the game fills.')
for game in ('mp', 'sp'):
    lines.append('static const int UDMenuJAGameFilledFeeders%s[] = { %s, -1 };'
                 % (game.upper(), ', '.join(str(n) for n in data['gameFilledFeeders'][game])))
lines.append('')

lines.append('// defer\'s reasons and the cvar each waits on.')
lines.append('static const UDMenuJAValue UDMenuJADeferReasons[] = {')
for i, row in enumerate(data['deferReasons']):
    lines.append('    { %s, %d },  // %s' % (c(row['name']), i, row['cvar']))
lines += ['    { NULL, 0 }', '};',
          'static const char *const UDMenuJADeferCvars[] = { %s, NULL };'
          % ', '.join(c(row['cvar']) for row in data['deferReasons']),
          '// whether each reads a warning menu after it',
          'static const BOOL UDMenuJADeferTakesMenu[] = { %s };'
          % ', '.join('YES' if row['arguments'] else 'NO' for row in data['deferReasons']), '']

for game, key in (('MP', 'animationsMP'), ('SP', 'animationsSP')):
    lines.append('// model_g2anim\'s names in %s: a name\'s number is its place.' % game)
    lines.append('static const char *const UDMenuJAAnimations%s[] = {' % game)
    for name in extdata['tables'][key]['names']:
        lines.append('    %s,' % c(name))
    lines += ['    NULL', '};', '']

with open(os.path.join(library, 'UDMenuJATables.inc'), 'w', encoding='latin-1') as f:
    f.write('\n'.join(lines))
