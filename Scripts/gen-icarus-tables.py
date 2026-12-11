#!/usr/bin/env python3
# Regenerates Sources/Libraries/UDIcarus/UDIcarusTables.inc from the ICARUS
# data, Sources/Libraries/UDIcarus/Data/icarus.json:
#   Scripts/gen-icarus-tables.py
# Rerun it after editing the data. It writes the set keys (UDIcarusSetKeyTable,
# in the data's order) and the names a key's value is one of
# (UDIcarusValueTables: a table the games keep no list of is left out), in
# the rows UDIcarusLanguage.m declares.
import json, os, sys

here = os.path.dirname(os.path.abspath(__file__))
library = os.path.join(here, '..', 'Sources', 'Libraries', 'UDIcarus')
source = os.path.join(library, 'Data', 'icarus.json')
out = os.path.join(library, 'UDIcarusTables.inc')
GAMES = {'sp': 1, 'mp': 2}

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

def c_char(kind):
    if kind is None:
        return '0'
    if len(kind) != 1 or kind not in "sdfvt":
        sys.exit('icarus.json: unknown set key kind %r' % kind)
    return "'%s'" % kind

with open(source, encoding='utf-8') as f:
    data = json.load(f)
tables = data['valueTables']

lines = ['// Generated from Sources/Libraries/UDIcarus/Data/icarus.json by',
         '// Scripts/gen-icarus-tables.py: the set keys and their value tables.',
         '// Do not edit; regenerate.',
         '']
listed = [name for name in tables if tables[name].get('names') is not None]
for index, name in enumerate(listed):
    names = tables[name]['names']
    lines.append('static const char *const UDIcarusValueNames%d[] = { // %s' % (index, name))
    for each in names:
        lines.append('    %s,' % c_string(each))
    lines.append('    NULL };')
lines.append('')
lines.append('static const UDIcarusValueTableRow UDIcarusValueTables[] = {')
for index, name in enumerate(listed):
    lines.append('    { %s, UDIcarusValueNames%d },' % (c_string(name), index))
lines.append('};')
lines.append('')
lines.append('static const UDIcarusSetKeyRow UDIcarusSetKeyTable[] = {')
for key in data['setKeys']:
    if key.get('table') is not None and key['table'] not in tables:
        sys.exit('icarus.json: %s names the table %s, which is not among valueTables' % (key['name'], key['table']))
    games = 0
    for game in key.get('games') or []:
        if game not in GAMES:
            sys.exit('icarus.json: %s: unknown game %r' % (key['name'], game))
        games |= GAMES[game]
    lines.append('    { %s, %s, %s, %s, %s, %s, %s, %d },' % (
        c_string(key['name']), c_char(key.get('kind')), c_string(key.get('table')), c_string(key.get('default')),
        c_string(key.get('files')), c_string(key.get('description') or ''), c_string(key.get('section') or ''), games))
lines.append('};')
with open(out, 'w', encoding='utf-8') as f:
    f.write('\n'.join(lines) + '\n')
