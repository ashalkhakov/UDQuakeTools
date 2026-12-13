#!/usr/bin/env python3
# Regenerates Jedi Academy's compiled-in shader and renderer data from
# Sources/Libraries/UDRenderer/Data/renderer.json:
#   Scripts/gen-renderer-tables.py
# Rerun it after editing the data. The data is used by three libraries, each
# of which sees only its own headers, so it writes one file into each:
#   UDDecls/UDShaderTables.inc        sorts, content and surface bits, the
#                                     surface parameters, the materials, the
#                                     surface sprites' words and numbers, the
#                                     hardware-fog colours, the image names
#                                     the parser asks for, the retail fixes;
#   UDImages/UDIdTech3ImageTables.inc the loaders' order and the built-in
#                                     image names;
#   UDRenderer/UDShaderRendererConstants.inc  the noise seed, the batch
#                                     limits, the cylinder's and the
#                                     electricity's numbers, the sequences.
import json, os, re, sys

here = os.path.dirname(os.path.abspath(__file__))
libraries = os.path.join(here, '..', 'Sources', 'Libraries')
source = os.path.join(libraries, 'UDRenderer', 'Data', 'renderer.json')
decls_out = os.path.join(libraries, 'UDDecls', 'UDShaderTables.inc')
images_out = os.path.join(libraries, 'UDImages', 'UDIdTech3ImageTables.inc')
renderer_out = os.path.join(libraries, 'UDRenderer', 'UDShaderRendererConstants.inc')

# UDImages' loader functions, by extension
LOADERS = {'jpg': 'UDLoadJPG', 'jpeg': 'UDLoadJPG', 'png': 'UDLoadPNG', 'tga': 'UDLoadTGA',
           'pcx': 'UDLoadPCX', 'bmp': 'UDLoadBMP'}


def fail(message):
    sys.exit('renderer.json: ' + message)


def upper_snake(name):
    """seeThrough -> SEE_THROUGH, blend0 -> BLEND0."""
    return re.sub(r'(?<=[a-z0-9])(?=[A-Z])', '_', name).upper()


def c_string(text):
    out = []
    for byte in text.encode('utf-8'):
        c = chr(byte)
        if c in '\\"':
            out.append('\\' + c)
        elif c == '?':
            out.append('\\?')
        elif 32 <= byte < 127:
            out.append(c)
        else:
            out.append('\\%03o' % byte)
    return '"' + ''.join(out) + '"'


def c_float(value):
    return repr(float(value)) + 'f'


def header(what):
    return ['// Generated from Sources/Libraries/UDRenderer/Data/renderer.json by',
            '// Scripts/gen-renderer-tables.py: %s.' % what,
            '// Do not edit; regenerate.', '']


with open(source, encoding='utf-8') as f:
    data = json.load(f)

# --- UDDecls -----------------------------------------------------------------

decls = header("Jedi Academy's shader words and numbers")

decls.append("// Jedi Academy's sorts (UDShaderSortJKA's numbers).")
sorts = data['sorts']['values']
for sort in sorts:
    decls.append('#define JKA_SS_%s %d' % (upper_snake(sort['name']), sort['value']))
decls.append('')
decls.append('/// sort KEYWORD: the words Jedi Academy knows, and their numbers.')
decls.append('static const struct { const char *keyword; int sort; } jkaSortKeywords[] = {')
for sort in sorts:
    if sort['keyword']:
        decls.append('    { %s, %d },' % (c_string(sort['keyword']), sort['value']))
decls.append('};')
decls.append('')

contents = data['contents']['bits']
decls.append("// Jedi Academy's content bits.")
for name, value in contents.items():
    decls.append('#define JKA_CONTENTS_%s 0x%08xu' % (name.upper(), value))
initial = data['contents']['initial']
decls.append('/// A text shader\'s first contents.')
decls.append('#define JKA_CONTENTS_INITIAL ( %s )' % ' | '.join('JKA_CONTENTS_%s' % n.upper() for n in initial))
decls.append('')

surface = data['surfaceFlags']['bits']
decls.append("// Jedi Academy's surface bits; the low ones hold the material.")
for name, value in surface.items():
    decls.append('#define JKA_SURF_%s 0x%08xu' % (name.upper(), value))
decls.append('#define JKA_MATERIAL_MASK %d' % data['surfaceFlags']['materialMask'])
decls.append('')


def bits(names, table, prefix, where):
    if not names:
        return '0'
    for name in names:
        if name not in table:
            fail('%s: unknown bit %r' % (where, name))
    return '(int)( %s )' % ' | '.join('%s%s' % (prefix, n.upper()) for n in names)


decls.append('/// surfaceparm NAME: the flags and contents it adds, the contents it clears.')
decls.append('typedef struct {')
decls.append('    const char *name;')
decls.append('    int surfaceFlags, contents, clears;')
decls.append('} UDJKAInfoParm;')
decls.append('')
decls.append('static const UDJKAInfoParm jkaInfoParms[] = {')
parms = data['surfaceParms']['values']
for parm in parms:
    where = 'surfaceParms.' + parm['name']
    decls.append('    { %s, %s, %s, %s },' % (
        c_string(parm['name']),
        bits(parm['surfaceFlags'], surface, 'JKA_SURF_', where),
        bits(parm['contents'], contents, 'JKA_CONTENTS_', where),
        bits(parm['clears'], contents, 'JKA_CONTENTS_', where)))
decls.append('};')
decls.append('')

materials = data['materials']['names']
if len(materials) - 1 > data['surfaceFlags']['materialMask']:
    fail('more materials than the mask holds')
decls.append('/// material NAME: the index is the number.')
decls.append('static const char *const jkaMaterials[] = {')
for i in range(0, len(materials), 8):
    decls.append('    ' + ', '.join(c_string(m) for m in materials[i:i + 8]) + ',')
decls.append('};')
decls.append('')

sprites = data['surfaceSprites']
decls.append("// Surface sprites' types and facings (UDShaderSurfaceSprite's numbers).")
for t in sprites['types']:
    decls.append('#define SURFSPRITE_%s %d' % (upper_snake(t['name']), t['value']))
for t in sprites['facings']:
    decls.append('#define SURFSPRITE_FACING_%s %d' % (upper_snake(t['name']), t['value']))
decls.append('')
decls.append('/// surfaceSprites TYPE: the words and their types.')
decls.append('static const struct { const char *keyword; int type; } jkaSpriteTypes[] = {')
for t in sprites['types']:
    if t['keyword']:
        decls.append('    { %s, %d },' % (c_string(t['keyword']), t['value']))
decls.append('};')
decls.append('')
minimum = [r for r in sprites['required'] if r['name'] == 'fadeDist'][0]['minimum']
decls.append('#define JKA_SPRITE_MIN_FADE_DIST %s' % c_float(minimum))
defaults = sprites['defaults']
decls.append('#define JKA_SPRITE_FADE_MAX_FACTOR %s' % c_float(defaults['fadeMaxFactor']))
for key in ('fadeScale', 'wind', 'windIdle', 'vertSkew', 'fxDuration', 'fxAlphaStart', 'fxAlphaEnd'):
    decls.append('#define JKA_SPRITE_DEFAULT_%s %s' % (upper_snake(key), c_float(defaults[key])))
for key in ('variance', 'fxGrow'):
    decls.append('#define JKA_SPRITE_DEFAULT_%s_0 %s' % (upper_snake(key), c_float(defaults[key][0])))
    decls.append('#define JKA_SPRITE_DEFAULT_%s_1 %s' % (upper_snake(key), c_float(defaults[key][1])))
decls.append('#define JKA_SPRITE_DEFAULT_FACING SURFSPRITE_FACING_%s' % upper_snake(defaults['facing']))
decls.append('')
decls.append('/// The ss options, in the data\'s order (UDJKASpriteOption\'s).')
decls.append('typedef enum {')
for option in sprites['options']:
    decls.append('    UDJKASpriteOption%s,' % option['name'][2:])
decls.append('    UDJKASpriteOptionCount')
decls.append('} UDJKASpriteOption;')
decls.append('static const char *const jkaSpriteOptions[] = {')
for option in sprites['options']:
    decls.append('    %s,' % c_string(option['name']))
decls.append('};')
decls.append('')

decls.append("// A stage's hardware-fog colour.")
for fog in data['glFogOverride']:
    decls.append('#define GLFOGOVERRIDE_%s %d' % (upper_snake(fog['name']), fog['value']))
decls.append('')

images = data['images']
decls.append('// How Jedi Academy finds an image.')
decls.append('static const char *const jkaImageLoaderExts[] = { %s };' % ', '.join(c_string(e) for e in images['loaders']))
decls.append('static const char *const jkaBuiltinImages[] = { %s };' % ', '.join(c_string(b) for b in images['builtins']))
decls.append('#define JKA_SCRATCH_PREFIX %s' % c_string(images['scratchPrefix']))
decls.append('#define JKA_SCRATCH_COUNT %d' % images['scratchCount'])
decls.append('#define JKA_MAX_IMAGE_ANIMATIONS %d' % images['maxAnimations'])
decls.append('#define JKA_VIDEO_FOLDER %s' % c_string(images['videoFolder']))
decls.append('#define JKA_VIDEO_EXTENSION %s' % c_string(images['videoExtension']))
decls.append('static const char *const jkaSkySuffixes[6] = { %s };' % ', '.join(c_string(s) for s in images['skySuffixes']))
if len(images['skySuffixes']) != 6:
    fail('a sky has six faces')
decls.append('')

retail = data['retailFixes']
decls.append('// The two retail shaders the game corrects, and its text hash.')
decls.append('#define JKA_HASH_OFFSET %d' % retail['hash']['offset'])
decls.append('#define JKA_HASH_SHIFT1 %d' % retail['hash']['shifts'][0])
decls.append('#define JKA_HASH_SHIFT2 %d' % retail['hash']['shifts'][1])
for fix, label in zip(retail['fixes'], ('WEDGE', 'ARROW')):
    decls.append('#define JKA_FIX_%s_NAME %s' % (label, c_string(fix['shader'])))
    decls.append('#define JKA_FIX_%s_HASH %du' % (label, fix['hash']))
decls.append('')

# --- UDImages ----------------------------------------------------------------

out_images = header("how Jedi Academy finds and makes an image")
for ext in images['loaders']:
    if ext not in LOADERS:
        fail('images.loaders: no loader for %r' % ext)
out_images.append('/// Jedi Academy\'s loaders, in order.')
out_images.append('#define JKA_IMAGE_LOADERS %s' % ', '.join('{ %s, %s }' % (c_string(e), LOADERS[e]) for e in images['loaders']))
out_images.append('/// The built-in images\' mapped names.')
out_images.append('static NSString *const jkaBuiltinImageNames[] = { %s };' % ', '.join('@' + c_string(b) for b in images['builtins']))
out_images.append('#define JKA_SCRATCH_PREFIX @%s' % c_string(images['scratchPrefix']))
out_images.append('#define JKA_SCRATCH_COUNT %d' % images['scratchCount'])
out_images.append('')

# --- UDRenderer --------------------------------------------------------------

r = data['renderer']
e = r['electricity']
c = r['cylinder']
out_renderer = header("the numbers Jedi Academy's scene is drawn with")
out_renderer += [
    '#define JKA_NOISE_SEED %du' % r['noiseSeed'],
    '#define JKA_RENDERER_RANDOM_SEED 0x%08xu' % r['rendererRandomSeed'],
    '#define JKA_BATCH_MAX_VERTICES %d' % r['batchMaxVertices'],
    '#define JKA_BATCH_MAX_INDEXES %d' % r['batchMaxIndexes'],
    '',
    '#define JKA_CYLINDER_MAX_SEGMENTS %d' % c['maxSegments'],
    '#define JKA_CYLINDER_MIN_SEGMENTS %d' % c['minSegments'],
    '#define JKA_CYLINDER_DETAIL_DISTANCE %s' % c_float(c['detailDistance']),
    '',
    '#define JKA_BOLT_STEP %s' % c_float(e['step']),
    '#define JKA_BOLT_START_OFFSET %s' % c_float(e['startOffset'][0]),
    '#define JKA_BOLT_FORWARD_JITTER %s' % c_float(e['forwardJitter']),
    '#define JKA_BOLT_SIDE_JITTER %s' % c_float(e['sideJitter']),
    '#define JKA_BOLT_SHAPE_LENGTH %s' % c_float(e['shapeLengthFactor']),
    '#define JKA_BOLT_SHAPE1_FORWARD %s' % c_float(e['shape1']['forward'][0]),
    '#define JKA_BOLT_SHAPE1_FORWARD_NOISE %s' % c_float(e['shape1']['forward'][1]),
    '#define JKA_BOLT_SHAPE1_RIGHT %s' % c_float(e['shape1']['right'][0]),
    '#define JKA_BOLT_SHAPE1_RIGHT_NOISE %s' % c_float(e['shape1']['right'][1]),
    '#define JKA_BOLT_SHAPE1_UP %s' % c_float(e['shape1']['up'][0]),
    '#define JKA_BOLT_SHAPE1_UP_NOISE %s' % c_float(e['shape1']['up'][1]),
    '#define JKA_BOLT_SHAPE2_FORWARD %s' % c_float(e['shape2']['forward'][0]),
    '#define JKA_BOLT_SHAPE2_FORWARD_NOISE %s' % c_float(e['shape2']['forward'][1]),
    '#define JKA_BOLT_SHAPE2_RIGHT_NOISE %s' % c_float(e['shape2']['rightNoise']),
    '#define JKA_BOLT_SHAPE2_UP_NOISE %s' % c_float(e['shape2']['upNoise']),
    '#define JKA_BOLT_RADIUS_NEAR %s' % c_float(e['radiusMix'][0]),
    '#define JKA_BOLT_RADIUS_FAR %s' % c_float(e['radiusMix'][1]),
    '',
    '#define JKA_ENTITY_LCG_MULTIPLIER %du' % r['entityLCG']['multiplier'],
    '#define JKA_ENTITY_LCG_INCREMENT %du' % r['entityLCG']['increment'],
    '#define JKA_RENDERER_LCG_MULTIPLIER %du' % r['rendererLCG']['multiplier'],
    '#define JKA_RENDERER_LCG_INCREMENT %du' % r['rendererLCG']['increment'],
    '#define JKA_RENDERER_LCG_SHIFT %d' % r['rendererLCG']['shift'],
    '',
]
if len(set(e['startOffset'])) != 1:
    fail('renderer.electricity.startOffset: the three numbers are taken as one')
if e['shapeLevels'] != 1:
    fail('renderer.electricity.shapeLevels: one level is drawn')

for path, lines in ((decls_out, decls), (images_out, out_images), (renderer_out, out_renderer)):
    with open(path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines) + '\n')
