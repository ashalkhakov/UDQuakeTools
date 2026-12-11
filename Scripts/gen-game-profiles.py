#!/usr/bin/env python3
# Regenerates Sources/Libraries/UDCommon/UDGameProfiles.inc from the built-in
# game profiles, Sources/Libraries/UDCommon/Games/<identifier>.json:
#   Scripts/gen-game-profiles.py
# Each is compiled in as its identifier and its JSON text, in the order the
# Workspace Settings list them (ORDER, then any other by name).
import json, os, sys

here = os.path.dirname(os.path.abspath(__file__))
games = os.path.join(here, '..', 'Sources', 'Libraries', 'UDCommon', 'Games')
out = os.path.join(here, '..', 'Sources', 'Libraries', 'UDCommon', 'UDGameProfiles.inc')
ORDER = ['doom3', 'quake3', 'rtcw', 'jka', 'quake1', 'quake2', 'daikatana']

names = sorted(n[:-5] for n in os.listdir(games) if n.endswith('.json'))
names = [n for n in ORDER if n in names] + [n for n in names if n not in ORDER]

def c_string(text):
    return '"' + text.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n') + '"'

lines = ['// Generated from Sources/Libraries/UDCommon/Games/*.json by',
         '// Scripts/gen-game-profiles.py: the built-in game profiles, each its',
         '// identifier and its JSON. Do not edit; regenerate.']
for name in names:
    with open(os.path.join(games, name + '.json'), encoding='utf-8') as f:
        profile = json.load(f)
    if not isinstance(profile, dict) or 'engine' not in profile or 'name' not in profile:
        sys.exit('%s.json: a profile needs a name and an engine' % name)
    # a built-in profile is where its game's folder and paks are (UDGame has
    # neither; a profile file that leaves them out has its engine's)
    fs = profile.get('fileSystem')
    if not isinstance(fs, dict) or not fs.get('gamedir') or not fs.get('pakFileExtension'):
        sys.exit('%s.json: a built-in profile needs "fileSystem"\'s "gamedir" and "pakFileExtension"' % name)
    lines.append('{ %s, %s },' % (c_string(name), c_string(json.dumps(profile, separators=(',', ':')))))
with open(out, 'w', encoding='utf-8') as f:
    f.write('\n'.join(lines) + '\n')
