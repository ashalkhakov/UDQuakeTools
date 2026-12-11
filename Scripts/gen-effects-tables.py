#!/usr/bin/env python3
# Regenerates the effects' compiled-in data from
# Sources/Libraries/UDEffects/Data/effects.json:
#   Scripts/gen-effects-tables.py
# Rerun it after editing the data. It writes, next to the data's folder:
#   UDEffectWords.inc      the words of each list (types, keys, value groups,
#                          flags, material impacts) in the data's order, as
#                          the rows UDEffectData.h declares, and checks that
#                          the bits UDEffectDialect.h names are the data's;
#   UDEffectConstants.inc  the read modes, the fields keys read into, the
#                          limits, the defaults and the numbers of play and
#                          of the floor.
import json, os, re, sys

here = os.path.dirname(os.path.abspath(__file__))
library = os.path.join(here, '..', 'Sources', 'Libraries', 'UDEffects')
source = os.path.join(library, 'Data', 'effects.json')
words_out = os.path.join(library, 'UDEffectWords.inc')
constants_out = os.path.join(library, 'UDEffectConstants.inc')
GAMES = {'sp': 1, 'mp': 2}

# UDEffectDialect.h's names of the data's bits, where they are not UDFx + the name capitalised
BIT_NAMES = {'random': 'UDFxRand', 'nonlinear': 'UDFxNonLinear', 'rgbShift': 'UDFxRGBShift'}
SPAWN_FLAG_NAMES = {'org2fromTrace': 'UDFxOrg2FromTrace', 'org2isOffset': 'UDFxOrg2IsOffset',
                    'absoluteVel': 'UDFxVelIsAbsolute', 'absoluteAccel': 'UDFxAccelIsAbsolute',
                    'randrotaroundfwd': 'UDFxRandRotAroundFwd', 'rgbComponentInterpolation': 'UDFxRGBComponentInterp',
                    'lessAttenuation': 'UDFxSndLessAttenuation'}
TYPE_NAMES = {'orientedparticle': 'UDEffectPrimitiveOrientedParticle', 'fxrunner': 'UDEffectPrimitiveFxRunner',
              'cameraShake': 'UDEffectPrimitiveCameraShake', 'flash': 'UDEffectPrimitiveScreenFlash'}


def fail(message):
    sys.exit('effects.json: ' + message)


def cap(name):
    return name[:1].upper() + name[1:]


def ident(name):
    return ''.join(cap(part) for part in re.split(r'[^A-Za-z0-9]+', name) if part)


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


def c_float(value):
    text = repr(float(value))
    return text + 'f'


with open(source, encoding='utf-8') as f:
    data = json.load(f)

read_modes = list(data['readModes'])
fields = []
for key in data['primitiveKeys']:
    if key.get('field') and key['field'] not in fields:
        fields.append(key['field'])


def games_of(games, where):
    mask = 0
    for game in games or []:
        if game not in GAMES:
            fail('%s: unknown game %r' % (where, game))
        mask |= GAMES[game]
    if mask == 0:
        fail('%s: no game' % where)
    return mask


def read_of(name, where):
    if name is None:
        return 'UDEffectReadNone'
    if name not in read_modes:
        fail('%s: unknown read mode %r' % (where, name))
    return 'UDEffectRead' + ident(name)


def field_of(name):
    return 'UDEffectField' + ident(name) if name else 'UDEffectFieldNone'


def rows(list_name, words, value_of):
    names = [word['name'].lower() for word in words]
    lines = ['static const UDEffectRow UDEffect%sRows[] = {' % cap(list_name)]
    for word in words:
        where = '%s %s' % (list_name, word['name'])
        alias = word.get('alias')
        if alias is not None and alias.lower() not in names:
            fail('%s: the alias %r is not in the list' % (where, alias))
        lines.append('    { %s, %s, %s, %s, %su, %d, %s, %s },' % (
            c_string(word['name']), c_string(alias), c_string(word.get('syntax') or ''),
            c_string(word.get('description') or ''), value_of(word), games_of(word.get('games'), where),
            read_of(word.get('read'), where), field_of(word.get('field'))))
    lines.append('};')
    lines.append('')
    return lines


# ---------------------------------------------------------------------------
# UDEffectWords.inc
# ---------------------------------------------------------------------------

words = ['// Generated from Sources/Libraries/UDEffects/Data/effects.json by',
         '// Scripts/gen-effects-tables.py: the words of each list, in the data\'s order.',
         '// Do not edit; regenerate.',
         '']
words += rows('topLevel', data['topLevelKeys'], lambda w: 0)
words += rows('type', data['primitiveTypes'], lambda w: int(w['value']))
words += rows('key', data['primitiveKeys'], lambda w: 0)
words += rows('group', data['valueGroups'], lambda w: int(w['shift']))
words += rows('groupKey', data['groupKeys'], lambda w: 0)
words += rows('flag', data['flags'], lambda w: int(w['value']))
words += rows('spawnFlag', data['spawnFlags'], lambda w: int(w['value']))
words += rows('groupFlag', data['groupFlags'], lambda w: int(w['value']))
words += rows('materialImpact', data['materialImpacts'], lambda w: int(w['value']))

words.append('// UDEffectDialect.h\'s constants are the data\'s.')
for name, value in data['bits'].items():
    words.append('_Static_assert(%s == %du, "bits.%s");' % (BIT_NAMES.get(name, 'UDFx' + cap(name)), int(value), name))
for flag in data['spawnFlags']:
    words.append('_Static_assert(%s == %du, "spawnFlags.%s");' % (
        SPAWN_FLAG_NAMES.get(flag['name'], 'UDFx' + cap(flag['name'])), int(flag['value']), flag['name']))
for kind in data['primitiveTypes']:
    words.append('_Static_assert(%s == %d, "primitiveTypes.%s");' % (
        TYPE_NAMES.get(kind['name'], 'UDEffectPrimitive' + cap(kind['name'])), int(kind['value']), kind['name']))

# ---------------------------------------------------------------------------
# UDEffectConstants.inc
# ---------------------------------------------------------------------------

constants = ['// Generated from Sources/Libraries/UDEffects/Data/effects.json by',
             '// Scripts/gen-effects-tables.py: read modes, fields, limits, defaults, the',
             '// numbers of play and of the floor. Do not edit; regenerate.',
             '']

constants.append('/// How a key\'s value is read (the data\'s readModes).')
constants.append('typedef NS_ENUM(uint8_t, UDEffectRead) {')
constants.append('    UDEffectReadNone = 0,')
for mode in read_modes:
    constants.append('    %s,  ///< %s' % (read_of(mode, 'readModes'), data['readModes'][mode]))
constants.append('};')
constants.append('')
constants.append('/// What a primitive\'s key is read into (the data\'s primitiveKeys[].field).')
constants.append('typedef NS_ENUM(uint8_t, UDEffectField) {')
constants.append('    UDEffectFieldNone = 0,')
for field in fields:
    constants.append('    %s,' % field_of(field))
constants.append('};')
constants.append('')


def scalar(name, value):
    if isinstance(value, bool):
        return 'static const BOOL %s = %s;' % (name, 'YES' if value else 'NO')
    if isinstance(value, int):
        return 'enum { %s = %d };' % (name, value)
    if isinstance(value, float):
        return 'static const float %s = %s;' % (name, c_float(value))
    if isinstance(value, list):
        return 'static const float %s[%d] = { %s };' % (name, len(value), ', '.join(c_float(v) for v in value))
    fail('%s: a value of no known kind' % name)


def numbers(prefix, table, skip=()):
    out = []
    for name, value in table.items():
        if name in skip:
            continue
        if isinstance(value, dict):
            out += numbers(prefix + cap(name), value)
        else:
            out.append(scalar(prefix + cap(name), value))
    return out


paths = data['paths']
constants.append('static NSString *const UDFxEffectsFolder = @%s;' % c_string(paths['folder']))
constants.append('static NSString *const UDFxEffectsExtension = @%s;' % c_string(paths['extension']))
constants.append('static NSString *const UDFxEffectsMPPrefix = @%s;' % c_string(paths['mpFolderPrefix']))
constants.append('')
constants += numbers('UDFxLimit', data['limits'])
constants.append('')
for name, value in data['defaults'].items():
    if name == 'name':
        continue
    if isinstance(value, dict):
        for game in ('sp', 'mp'):
            constants.append(scalar('UDFxDefault%s%s' % (cap(name), game.upper()), float(value[game])))
    else:
        constants.append(scalar('UDFxDefault' + cap(name), float(value)))
constants.append('')
constants.append('static const unsigned int UDFxPlaySeed = %du;' % data['play']['seed'])
constants += numbers('UDFxPlay', data['play'], skip=('seed',))
constants.append('')
constants += numbers('UDFxFloor', data['floor'])

with open(words_out, 'w', encoding='utf-8') as f:
    f.write('\n'.join(words) + '\n')
with open(constants_out, 'w', encoding='utf-8') as f:
    f.write('\n'.join(constants) + '\n')
