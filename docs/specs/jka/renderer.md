# UDRenderer and UDShaderParser: Jedi Academy's shaders and how they are drawn — specification

## (a) Scope

This document covers the shader side of the idTech 3 tools as far as Jedi
Academy (multiplayer's renderer; single player reads shaders the same way
for everything below) differs from Quake 3 and RTCW, and the scene drawing
the effects preview uses:

- what Jedi Academy's shader text may say beyond Quake 3's and RTCW's, as
  the game reads it (`UDShaderParser`, section c): its comments, its
  general keywords and sorts, its surface parameters and materials, its
  stage keywords (surface sprites and their options, glow, the animated
  maps, the extra alpha test, depth function, colour and alpha
  generators, wave function), what it decides when a shader is finished
  (the additive sort, each stage's hardware-fog colour), its sky, the two
  retail shaders it corrects, and how it finds images (`UDImages`);
- how a stage is drawn where Jedi Academy draws it differently
  (`UDShaderRenderer`, section d.9);
- the scene the effects are drawn in (`UDShaderRenderer`'s scene,
  section d): the entity kinds Jedi Academy has and Quake 3 has not —
  oriented quads, lines, cylinders and electricity — their geometry,
  texture coordinates, colours and random numbers; and, as a frame for
  them, the scene assembly, sprites, polygons and 2D pictures;
- the maths those need (section e).

This document and `Sources/Libraries/UDRenderer/Data/renderer.json` (the
data file, section h) are written from the game's behaviour and are what
the code implements. Keyword names, value names, the material and
surface-parameter names, the folder and extension names and the numbers
are what the game's files use or what its renderer computes with, given as
data.

Where Jedi Academy reads or draws as Quake 3 (ioquake3) or RTCW (iortcw)
does, this document says so and does not repeat it; those parts of
`UDShaderParser.m` and `UDShaderRenderer.m` follow ioquake3 and iortcw.

Words used here:

- *Case ignored*: compared byte by byte with ASCII letters folded.
- *Token*: what the shader reader (`idLexer` with the shader flags, its
  `COM_ParseExt` wrapper in `UDShaderParser.m`) reads; *the rest of the
  line*: the tokens up to the end of the line the keyword is on.
- *Warning* / *error*: a `UDDeclTextProblem` of the parse (`isError` NO /
  YES), at the line the reader is on. IDs (P1, …) are section (g)'s.
- *Stage state bits*: the `UDShaderStateBits` of a stage (blend source and
  destination, depth mask, depth function, alpha test). *Blend pair*: the
  stage's source and destination blend bits together (0 when the stage
  does not blend).
- Vectors are three floats `(x, y, z)`; `a·b` the dot product, `a×b` the
  cross product, `|a|` the length, `norm(a)` as section (e) (the zero
  vector stays zero). Angles in degrees unless said.
- *The view*: the eye `E`, its forward `F`, left `L`, up `U` (a scene's
  refdef `vieworg`, `viewaxis[0..2]`).
- *The batch*: the vertices and triangles collected for one shader
  (ioquake3's "surface being built"); each vertex has a position, a
  normal, two sets of texture coordinates (`st0` for the texture, `st1`
  for the lightmap; every surface below sets both to the same pair) and a
  colour of four bytes.

## (b) The API

The libraries depend on: UDDecls on `UDIdLib` (`idLexer`, `idToken`),
`UDCommon` (`idDeclManager`, `idFileSystem`, `UDGame`); UDRenderer on
UDDecls (`UDShaderParser`) and UDImages (`UDImage`, the idTech 3 loaders).
The vector helpers the renderer draws with are `UDRenderer/UDQMath.h`.

Everything below is used by `Sources/Quarry` (the shader editor and its
preview, the effect preview), `Sources/Libraries/UDMenus`
(`UDMenuRenderer`), `Sources/Libraries/UDEffects` (`UDEffectSystem.h`'s
`UDEffectScene` protocol), or the tests (`Tests/UDDecls/UDShaderParserTests.m`,
`UDDeclShaderTests.m`, `Tests/UDEffects/UDEffectSystemTests.m`,
`Tests/Quarry/UDShaderEditorTests.m`, `UDEffectEditorTests.m`).

**The scene's types** (`UDShaderRenderer.h`). `UDEffectSystem.h`'s
`UDEffectScene` and the effect preview hand `UDRefEntity`, `UDPolyVert`
and `UDRefDef` through unchanged; the preview drops `UDRefEntityModel`
entities itself and draws lights as sprites.

- `UDRefEntityType` (an `int` enum): what an entity is drawn as:
  `UDRefEntityModel` (0, so that a zeroed entity is a model; not drawn
  here), `UDRefEntitySprite`, `UDRefEntityOrientedQuad`,
  `UDRefEntityLine`, `UDRefEntityElectricity`, `UDRefEntityCylinder`. No
  file stores the numbers.
- The render-effect bits (`int`, combinable): `UDRenderFxDepthHack`
  (the effects set it; the scene ignores it: there is no depth buffer),
  `UDRenderFxForked`, `UDRenderFxTapered`, `UDRenderFxGrow` (electricity,
  d.7). Distinct bits.
- `UDRefEntity` — a plain C struct (tests zero it with `memset`, copy it,
  and box it with `@encode`), fields:
  - `reType` (`UDRefEntityType`), `renderfx` (`int`, the bits above);
  - `origin[3]`; `oldorigin[3]` (a line's, cylinder's and electricity's
    other end);
  - `axis[3][3]` (an oriented quad's and a cylinder's axes: `axis[0]`
    forward, `axis[1]` left, `axis[2]` up; electricity's `axis[0]`
    carries three numbers instead: `[0]` its chaos, `[1]` its duration in
    ms, `[2]` the scene time in ms at which it ends);
  - `customShader` (`__unsafe_unretained UDShaderParser *`, nullable: nil
    draws the default shader);
  - `shaderRGBA[4]` (bytes: the vertex colour, and the colour `rgbGen
    entity` and the like read);
  - `shaderTexCoord[2]` (carried, not read by the scene);
  - `radius` (`float`), `rotation` (`float`, degrees; a cylinder's radius
    at `origin` instead);
  - `shaderTime` (`float`, seconds taken off the scene's time for its
    shader);
  - `frame` (`int`; electricity's random seed).
- `UDPolyVert`: `xyz[3]`, `st[2]`, `modulate[4]` (bytes).
- `UDRefDef`: `width`, `height` (`int`), `fovX`, `fovY` (degrees),
  `vieworg[3]`, `viewaxis[3][3]` (forward, left, up), `time` (ms).

**`UDShaderRenderer`** — `-initWithGame:fileSystem:`, `game`, `size` (the
square picture's side, 256 at first; `UDMenuRenderer` and the effect
preview set it before drawing 2D), `entityColor` (4 bytes, white and
opaque at first), `-trianglesOfShader:time:` (the shader drawn on the
preview square), `-begin2DInto:time:`, `-setColor2D:`,
`-stretchPicX:y:w:h:s1:t1:s2:t2:shader:`, `-end2D` (d.10),
`-clearScene`, `-addRefEntityToScene:` (a copy kept, its shader held while
the scene is), `-addPolyToScene:verts:count:` (fewer than 3 vertices:
ignored), `-renderScene:into:` (d.1–d.8), `problem` (the first drop error
of the last drawing, nil for none: ioquake3's messages), `-notesOnShader:`
(d.11), `-imageNamed:` (cached).

**`UDShaderParser`** (all of `UDShaderParser.h`). The parts that are Jedi
Academy's (section c):

- constants: `UDShaderSortJKA…` (the data's `sorts`),
  `UDShaderGenFuncRandom`, `UDShaderAlphaGenBlend`, `…Dot`,
  `…OneMinusDot`, `UDShaderColorGenLightingDiffuseEntity`,
  `…LightmapStyle`, `UDShaderTexCoordGenLightmap1…3`,
  `UDShaderGLSAtestGEC0` (0x80000000), `UDShaderGLSDepthTestDisable`,
  `UDShaderImageFlagNoCompression`, `UDShaderSurfaceSpriteType`
  (`UDShaderSurfaceSpriteNone` … `…Flattened`) and
  `UDShaderSurfaceSpriteFacing` (`…FacingNormal` … `…FacingAny`) (the
  data's numbers), `UDShaderGLFogOverride…` (none 0, black 1, white 2),
  `UD_SHADER_MAX_ANIMATIONS` (32: Jedi Academy's frame limit; RTCW 16,
  Quake 3 8);
- `UDShaderSurfaceSprite`, a plain struct with the fields
  `surfaceSpriteType` (int), `width`, `height`, `density`, `wind`,
  `windIdle`, `fadeDist`, `fadeMax`, `fadeScale`, `fxAlphaStart`,
  `fxAlphaEnd`, `fxDuration`, `vertSkew` (floats), `variance[2]`,
  `fxGrow[2]` (floats: width, height), `facing` (int);
- `UDShaderStageInfo`: `oneShotAnimMap`, `glow`, `surfaceSprite` (NULL
  when the stage has no sprites, else a pointer valid while the stage
  is), `glFogColorOverride`; `stages` gives a copy of each stage;
- `UDShaderParser`: `noTC`, `hasGlow`, `sunSurfaceLight`, the Jedi Academy
  readings of `sort`, `surfaceFlags`, `contentFlags`, `isSky`,
  `skyOuterbox`, `skyInnerbox`, `hasSun`/`sunLight`/`sunDirection`,
  `+surfaceParmNamesForGame:` (the data's surface-parameter names in
  order), `problems`, `defaulted`, `stages`, `body`.

`body` is the text the reader went through, which the shader editor's
model is: every keyword token read is noted before it is acted on, and a
stage's close too. `surfaceSprites` and the `ss…` options read the rest of
their line (through a lexer over the collected tokens, as `tcMod` does),
so their arguments are not noted.

**`UDImage (UDIdTech3Images)`** — `+ud_idTech3ImageNamed:game:fileSystem:problem:`,
`+ud_idTech3BuiltinImageNamed:game:` (section c.8).

**`idDeclManager`** — `+shaderLexerFlagsForGame:`, used by the parser and
by the decl manager's reading of shader files (Jedi Academy's adds `#`
line comments, c.1).

## (c) Jedi Academy's shader language

Everything here applies only when the game is Jedi Academy; another game
reading the same words does what ioquake3 or iortcw does (usually: an
unknown keyword, the shader defaulted).

### c.1 Comments and the shader files

- In Jedi Academy's shader text, `#` starts a comment that runs to the end
  of its line (as well as `//` and `/* */`). The reader's lexer flags for
  the game include number-sign comments.
- Checking a shader file before its shaders are taken (the decl manager's
  file check, as ioquake3's): where a shader's name is expected, a
  token starting with `#` is passed over with the rest of its line, and
  D1 is logged; the check goes on with the next line.
- The text the game hashes (c.7) is compressed with `#` comments removed
  as well.

### c.2 General keywords

In a shader's body, before or between stages (names case ignored):

| Keyword | Arguments | Effect |
|---|---|---|
| `material`, `q3map_material` | a material name | The name's index in the data's `materials` (32 names, `none` 0 … `computer` 31; case ignored) is ORed into the surface flags. An unknown name adds nothing, silently. No name: P13. Recognised before the `qer`/`q3map` prefixes are skipped. |
| `sun` | as `q3map_sun`: red green blue intensity degrees elevation | As `q3map_sun` (ioquake3's reading): the colour normalised and scaled by the intensity; direction `(cos a cos b, sin a cos b, sin b)` with `a`, `b` the two angles in radians. The rest of the line is passed over. |
| `surfacelight`, `q3map_surfacelight` | a whole number | `sunSurfaceLight` = the number (leading blanks, sign, digits; 0 when none). |
| `lightColor` | anything | The rest of the line is passed over. Nothing set. |
| `deform` | as `deformVertexes` | Read exactly as `deformVertexes`. |
| `noglfog` | — | Sets the shader's fog pass to none (not exposed; accepted without effect here). |
| `noTC` | — | `noTC` YES: every image the shader's stages and sky ask for afterwards carries `UDShaderImageFlagNoCompression`. Only images read after the keyword get the flag. |
| `skyParms` | box, cloud height, inner box | c.6. |
| `sort` | a word or a number | The words `portal` 1, `sky` 2, `opaque` 3, `decal` 4, `seeThrough` 5, `banner` 6, `inside` 7, `mid_inside` 8, `middle` 9, `mid_outside` 10, `outside` 11, `underwater` 13, `additive` 15, `nearest` 21 (case ignored); anything else is read as a number (C's `atof`). These are the data's `sorts`. |
| `surfaceparm` | a name | c.3. |

All other general keywords are read as ioquake3 reads them.

A shader read from text starts with the content bits `solid | opaque`
(0x8001). A shader with no stages is kept (not defaulted) when it is a sky
or its contents have Jedi Academy's fog bit (8); otherwise it is the
default shader, as in ioquake3.

### c.3 Surface parameters

`surfaceparm NAME`: NAME is looked up, case ignored, in the data's
`surfaceParms` (31 names, in the game's order). A known name ORs its
surface flags and its contents in, then clears the content bits its
`clears` names (`solid` 1, `opaque` 0x8000). An unknown name does nothing
and says nothing. The data gives each name's bits. Example (the tests):
`nonsolid`, `water`, `sky` from `solid|opaque` gives contents
`opaque|water` = 0x8004 and surface flags 0x2000.

`+surfaceParmNamesForGame:` with Jedi Academy gives these 31 names in the
data's order.

### c.4 Stage keywords

Inside a stage (names case ignored):

- **`map`, `clampmap`** (as ioquake3) and **`animMap`**: with `noTC` set,
  each image found also carries `UDShaderImageFlagNoCompression`.
- **`clampanimMap <frequency> <image> …`**: as `animMap`, each frame also
  clamped (`UDShaderImageFlagClampToEdge`). **`oneshotanimMap <frequency>
  <image> …`**: as `animMap`, and the stage's `oneShotAnimMap` is YES
  (d.9: it stops on its last frame).
- For the three animated maps: no frequency token: the warning is
  ioquake3's `missing parameter for 'KEYWORD' keyword in shader 'NAME'`
  with KEYWORD *swapped* as the game swaps it: `clampanimMap` is reported
  as `animMap`, and `animMap` and `oneshotanimMap` as `clampanimMap`; the
  stage fails (as ioquake3's `animMap` does). Up to 32 frames are kept;
  frames past the 32nd are read and dropped without a warning (Quake 3
  and RTCW warn). A frame not found fails the stage with ioquake3's
  could-not-find warning.
- **`videoMap NAME`**: the file is `video/NAME` when NAME has no `/` or
  `\`, else NAME; when that has no extension (no `.` after its last `/`),
  `.roq` is appended. A file that is not there gives no warning (the
  stage is left without an image, which finishing the shader reports as
  ioquake3 does).
- **`alphaFunc GE192`**: the alpha-test bits `UDShaderGLSAtestGEC0`
  (draw where alpha ≥ 0.75). The other names as ioquake3.
- **`depthFunc disable`**: the bit `UDShaderGLSDepthTestDisable`.
- **`rgbGen lightingDiffuseEntity`**: `UDShaderColorGenLightingDiffuseEntity`.
  When the shader's lightmap index is not "none" (−1), P10 (an error, but
  reading goes on and the generator is set).
- **`alphaGen dot`**, **`alphaGen oneMinusDot`**: `UDShaderAlphaGenDot`,
  `…OneMinusDot`.
- **The wave function `random`** (wherever a wave is read: rgbGen,
  alphaGen, deformVertexes, tcMod stretch): `UDShaderGenFuncRandom`.
- **`glow`**: the stage's `glow` YES, and the shader's `hasGlow` YES when
  the stage is read successfully.
- **`surfaceSprites`** and the **`ss…` options**: c.5.
- **The default colour**: a stage without `rgbGen` gets `identityLighting`
  when its blend source is `GL_ONE` or `GL_SRC_ALPHA`, and `identity`
  otherwise — including a stage that does not blend (Quake 3 gives that
  one `identityLighting`).

### c.5 Surface sprites

**`surfaceSprites <type> <width> <height> <density> <fadedist>`** — the
arguments are the rest of the line. Each is checked in this order; the
first failure warns and the keyword is dropped (nothing set; the stage
reads on):

1. type: `vertical` (1), `oriented` (2), `effect` (3), `flattened` (5),
   case ignored. Missing: P1. Another word: P2.
2. width (a number, C's `atof`): missing P1; ≤ 0: P3.
3. height: missing P1; ≤ 0: P3.
4. density: missing P1; ≤ 0: P3.
5. fade distance: missing P1; below 32: P4.

When all are good the stage gets its sprites (made zeroed if it had none)
and they are set to: the type, width, height, density, fade distance;
and, overwriting whatever options came before, the defaults: `fadeMax` =
1.33 × fade distance, `fadeScale` 0, `wind` 0, `windIdle` 0, `variance`
(0, 0), `facing` normal (0), `vertSkew` 0, `fxDuration` 1000, `fxGrow`
(0, 0), `fxAlphaStart` 1, `fxAlphaEnd` 0.

**Options** — any stage keyword whose first two letters are `ss` (case
ignored) is a sprite option; its arguments are the rest of the line.
Before it is looked at, the stage gets zeroed sprites if it has none
(type 0: so an option alone leaves `surfaceSprite` non-NULL with type
none). Then the keyword is matched, case ignored (the data's `options`):

| Option | Values | Rule; effect |
|---|---|---|
| `ssFademax` | one | must be above the current `fadeDist` (P6), else `fadeMax`. |
| `ssFadescale` | one | any; `fadeScale`. |
| `ssVariance` | two | each ≥ 0 (P6); the first is set before the second is read (a bad second leaves the first set). `variance[0]`, `[1]`. |
| `ssHangdown`, `ssAnyangle`, `ssFaceup` | none | `facing` must still be normal (P7); then down (2), any (3), up (1). |
| `ssWind` | one | ≥ 0 (P6); `wind`, and `windIdle` too while `windIdle` ≤ 0. |
| `ssWindidle` | one | ≥ 0 (P6); `windIdle`. |
| `ssVertskew` | one | ≥ 0 (P6); `vertSkew`. |
| `ssFXDuration` | one | > 0 (P6); `fxDuration`. |
| `ssFXGrow` | two | each ≥ 0 (P6), the first set before the second is read; `fxGrow`. |
| `ssFXAlphaRange` | two | each in [0, 1] (P6), the first set before the second is read; `fxAlphaStart`, `fxAlphaEnd`. |
| `ssFXWeather` | none | the type must be effect (3) (P8); then weatherfx (4). |
| any other `ss…` | — | P9; nothing set. |

A missing value: P5. Values are C's `atof` of the token. Problems in
`surfaceSprites` or its options never fail the stage or the shader.

### c.6 The sky

`skyParms <box> <cloudheight> <innerbox>` (Jedi Academy's reading):

- The shader is a sky (`isSky` YES) as soon as the keyword is read.
- box: a missing token is ioquake3's warning (`'skyParms' missing
  parameter in shader 'NAME'`) and the keyword ends. `-` means no box.
  Otherwise six images are asked for, `<box>_rt`, `_lf`, `_bk`, `_ft`,
  `_up`, `_dn` (this order; no extension), each with the flags mipmap,
  picmip, clamp, and no-compression under `noTC`. A face not found takes
  the face before it; the first face not found is `*default`.
  `skyOuterbox` lists the six names in that order.
- cloud height: missing: P11, the keyword ends. Read as a number; 0
  becomes 512.
- inner box: the next token is read (on the same line); unless it is `-`
  — a missing token included — P12. There is never an inner box
  (`skyInnerbox` nil).
- Finishing gives a sky the sort environment (2).

### c.7 Finishing a shader

As ioquake3, with:

- **Sorts in the game's numbers**: a blended stage without depth writes
  and no sort yet: `blend1` (15) when its blend pair is `GL_ONE GL_ONE`,
  else `blend0` (14); a shader with no stages and not a sky: `fog` (12).
  (Portal to banner are the same numbers in all three games.)
- **Each stage's hardware-fog colour** (`glFogColorOverride`), decided
  for every active stage in order, from its blend pair; the first row that
  applies wins (`k` the stage's index):

  | Blend pair (source, destination) | Extra condition | Colour |
  |---|---|---|
  | one, one | — | black |
  | src alpha, one | the stage's alphaGen is lightingSpecular and `k` > 0 | black |
  | zero, zero | — | white |
  | one, zero | — | white |
  | none (no blend) | `k` > 0 | white |
  | none | the stage is a lightmap and the next stage (`k`+1 < 8) is a lightmap too | white |
  | dst color, zero | the stage is a lightmap | white |
  | dst color, zero | — | black |
  | one, one minus src color | — | black |
  | anything else | — | none |

  (Note: `blendFunc GL_ONE GL_ZERO` is turned into "no blend" while the
  stage is read, so the "one, zero" row never applies to a parsed stage.)
- **The two retail corrections**, after a shader is read successfully
  (not defaulted): its text is hashed (below). If the hash is 1217042 and
  the shader's name (without extension) is `gfx/2d/wedge`, case ignored,
  the first stage's blend pair becomes `GL_SRC_ALPHA
  GL_ONE_MINUS_SRC_ALPHA` (its other state bits kept). If the hash is
  1650186 and the name is `gfx/menus/radar/arrow_w`, the first stage's
  rgbGen and alphaGen both become vertex. (These are what the game does to
  its own retail files: the wedge's blend and the arrow's colour were
  wrong.)
- **The hash**: take the shader's text from just after its name (or from
  its start, for a text that begins at its brace) to just after its
  closing brace, compressed: `//` and `#` comments removed to
  (not including) the line's end, `/* … */` removed (to the end of the
  text if unclosed); outside quoted strings, every run of spaces, tabs and
  line breaks (`\n`, `\r`) before a character that is kept becomes one
  `\n` if the run held a line break, else one space (nothing at the very
  end); a quoted string is copied as it is, quotes included (to the end of
  the text if unclosed). Over the compressed bytes `b₀ … bₙ₋₁`, each taken
  as a signed byte (−128 … 127), with 32-bit unsigned arithmetic: `h = Σ
  bᵢ·(i + 119)`; the hash is `h XOR (h >> 10) XOR (h >> 20)`. A text that
  starts at its brace (a decl's text without the name) is hashed twice, as
  if a line break, and then a space, came before it; either matching
  applies the correction.

### c.8 Images as the game finds them

Both the parser (does a file exist?) and `UDImages` (load it) follow the
game:

- **Built-in images**: a name is turned into its *mapped name*: lower
  case, up to (not including) its first `.`, `\` turned into `/`, at
  most 63 characters. The mapped names `*dlight`, `*fog`, `*default`,
  `*white`, `*screen`, `*identitylight`, and `*scratch0` … `*scratch15`
  are built in (always found; `UDImages`: `*screen` and every
  `*scratch…` are the scratch picture, `*identitylight` the identity-light
  picture, the others their own). So `*WHITE.tga` is `*white`, and
  `*identityLight` is `*identitylight`.
- **Files**: the loaders are, in order, `jpg`, `png`, `tga` (the data's
  `images.loaders`). If the name's extension (after the last `.` of its
  last path component) is one of them, case ignored, that file is tried
  first, as named. Then the name without its extension (any extension,
  known or not) is tried with each loader's extension in order, skipping
  the one already tried. The first that exists (parser) or decodes
  (`UDImages`) is the image. So `textures/x/b.bar` is found as
  `textures/x/b.png`.
- **Size**: a decoded picture whose width or height is not a power of two
  is refused (no image; `problem` I1). The parser does not load files and
  so never applies this. (Quake 3 and RTCW resample instead.)

## (d) How things are drawn

### d.1 The view and the picture

A scene is drawn from a `UDRefDef`: eye `E` = `vieworg`, `F`, `L`, `U` =
`viewaxis`. A point `p` is projected: `d = p − E`, depth `z =
d·F`; a triangle with any vertex at `z < 1` is dropped. Otherwise `x =
W/2 + (−d·L)/(z·tx)·W/2`, `y = H/2 − (d·U)/(z·ty)·H/2` with `W`, `H` the
refdef's size and `tx = tan(fovX/2)`, `ty = tan(fovY/2)` (1 when not
positive). Texture coordinates and colours are interpolated with
perspective. There is no depth buffer: later triangles cover earlier ones.
Blending and the alpha test are the stage's (the triangle list's
renderer).

### d.2 Assembling a scene (ioquake3's order)

- `clearScene` empties the scene's entities, polygons and their shaders.
- `addRefEntityToScene:` keeps a copy; its shader (nil: the default
  shader, made once per renderer from an empty name) is noted. Every
  shader the renderer meets gets a place in the renderer's *shader order*
  when it is first met; the place lasts as long as the renderer.
- `addPolyToScene:verts:count:` keeps a polygon (a fan) of `count ≥ 3`
  vertices and its shader.
- `renderScene:into:` makes a *draw surface* for each entity whose kind is
  sprite, oriented quad, electricity, line or cylinder (others are passed
  over), then one for each polygon. They are sorted by: the shader's
  `sort` (float, ascending); then its place in the shader order; then the
  entity's index among the scene's entities (polygons after all
  entities); then the order the draw surfaces were made.
- In sorted order, a new batch begins when the shader changes, or when the
  entity changes and the shader is not `entityMergable`; the batch before
  is drawn first (d.9). When the entity changes, the *current entity*
  becomes it, the renderer's entity colour becomes its `shaderRGBA` (a
  polygon's: white, opaque), and the batch's time becomes
  `refdef.time/1000 − shaderTime` seconds (a polygon's: `refdef.time/1000`),
  clamped down to the shader's `clampTime` when that is not 0 and the time
  reaches it. A batch is drawn with the entity colour of the last entity
  whose surface went into it.
- Each draw surface adds its geometry to the batch (d.3–d.8). Before
  adding `v` vertices and `i` indexes, if the batch would then hold 1000
  vertices or more, or 6000 indexes or more, the batch is drawn and a new
  one begun with the same shader (the overflow check; `checkOverflowVerts:indexes:`).
- At the end the last batch is drawn, and the view and entity colour the
  renderer had before are restored. `problem` is cleared at the start; a
  drop error stops the drawing.

Vertices made from an entity (lines, cylinders, electricity) get the
entity's `shaderRGBA` as their colour and a zero normal
(`setVertexColorOf:`); both texture-coordinate sets get the same
pair.

### d.3 The quad (ioquake3's)

A quad of centre `o`, half-axes `l` (left) and `u` (up), colour `c`,
texture rectangle (s₁, t₁)–(s₂, t₂) adds four vertices:

| # | Position | (s, t) |
|---|---|---|
| 0 | `o + l + u` | (s₁, t₁) |
| 1 | `o − l + u` | (s₂, t₁) |
| 2 | `o − l − u` | (s₂, t₂) |
| 3 | `o + l − u` | (s₁, t₂) |

and the triangles (0, 1, 3), (3, 1, 2); every normal is `−F`, every colour
`c`. It adds nothing if the batch cannot take 4 more vertices and 6 more
indexes.

**Sprite** (ioquake3's): radius `r` = `radius`, `θ` = `rotation`. `θ = 0`: `l =
r·L`, `u = r·U`; else with `c = cos θ`, `s = sin θ`: `l = c·r·L − s·r·U`,
`u = c·r·U + s·r·L`. A quad at `origin` with these, colour `shaderRGBA`,
texture (0, 0)–(1, 1), after the overflow check for (4, 6).

### d.4 Oriented quad

As the sprite, but with the entity's own axes instead of the view's: `A =
axis[1]`, `B = axis[2]`, `r = radius`, `θ = rotation`. `θ = 0`: `l = r·A`,
`u = r·B`; else `l = r·(cos θ·A − sin θ·B)`, `u = r·(cos θ·B + sin θ·A)`
(both from the original `A`, `B`). After the overflow check for (4, 6), a
quad (d.3) at `origin`, colour `shaderRGBA`, texture (0, 0)–(1, 1). (Its
normals are `−F`, as every quad's.)

### d.5 Line

From `a = origin` to `b = oldorigin`, half-width `w = radius`:

- side `s = norm((a − E) × (b − E))`;
- after the overflow check for (4, 6), four vertices: `a + w·s` (0, 0),
  `a − w·s` (1, 0), `b + w·s` (0, 1), `b − w·s` (1, 1), and the triangles
  (0, 1, 2), (2, 1, 3) (numbered from the first of the four).

A *two-width segment* from `a` to `b` along `s` with half-widths `w₁` at
`a` and `w₂` at `b` is the same with `a ± w₁·s` and `b ± w₂·s` (same
texture coordinates and triangles); electricity uses it.

### d.6 Cylinder

The entity's `origin` `P`, `oldorigin` `Q`, `axis[0]` `D` (the cylinder's
direction, taken as given), `radius` `r₁`, `rotation` `r₂`:

1. Detail: `m = (P + Q)/2`; `δ = |m − E|·fovX/90`; `n = ⌊32·(1 − δ/1024)⌋`
   (truncated toward zero) clamped to [8, 32].
2. `(R, V)` = the normal vectors of `D` (section e: `R ⊥ D`, `V = R × D`).
3. For `k = 0 … n−1`, with `φ = k·360/n`: `Aₖ = P + rot(D, φ)(r₂·V)` and
   `Bₖ = Q + rot(D, φ)(r₁·V)`, `rot` the right-handed rotation about `D`
   (section e). (So the ring at `origin` has the radius `rotation`, the
   ring at `oldorigin` the radius `radius`.)
4. For each `k` with `k' = (k + 1) mod n`, after the overflow check for
   (4, 6): four vertices `Aₖ` (k/n, 1), `Bₖ` (k/n, 0), `Bₖ'` ((k+1)/n, 0),
   `Aₖ'` ((k+1)/n, 1), and the triangles (0, 1, 2), (2, 3, 0).

Never culled. The texture wraps once around.

### d.7 Electricity

The entity: `origin` `P`, `oldorigin` `Q`, `radius` `r`, `renderfx`,
`axis[0]` = (chaos `χ`, duration `T` ms, end time `T₁` ms), `frame` the
seed `σ`. Two random sequences are used:

- the *entity sequence*: a 32-bit state started at `σ` each time the
  entity is drawn; `crand()`: state ← state·69069 + 1 (mod 2³²), then
  `(state mod 65536)/65536 · 2 − 1` (in [−1, 1));
- the *renderer sequence*: one 32-bit state per renderer, 0x89abcdef at
  init, never reset (so electricity looks different each time it is
  drawn, even the same scene again); `rrand()`: state ← state·214013 +
  2531011 (mod 2³²), then `((state >> 17)·2)/32768 − 1`.

Drawing:

1. `f = norm(Q − P)`, `len = |Q − P|`. With the grow bit: `g = clamp(1 −
   (T₁ − refdef.time)/T, 0, 1)`; else `g = 1`. The bolt's end `B = P +
   g·len·f` (it replaces the other end for the rest of this drawing).
2. The side `s = norm((P − E) × (B − E))`, used by every segment below.
3. *Bolt* from `P` to `B` with radius `r`:
   - `f' = norm(B − P)`, `dis = |B − P|`; `(R, V)` the normal vectors of
     `f'`; `old = P`; `off = (10, 10, 10)`; `r_old = r_new = r`;
     `p_old = 0`.
   - For `i = 20, 40, 60, …` while `i ≤ dis`: `p = 1` if `i + 20 > dis`,
     else `i/dis`. A jitter `j = 3·crand()·f' + 7χ·crand()·R +
     7χ·crand()·V` (three draws in this order); `off += j`; `cur = (P +
     off)·(1 − p) + p·B`. With the tapered bit: `r_old = r·(1 − p_old²)`,
     `r_new = r·(1 − p²)`. Then the *shape* from `cur` to `old` with
     half-widths `r_new` at `cur` and `r_old` at `old`. Then `old = cur`,
     `p_old = p`.
   - A bolt shorter than 20 draws nothing.
   - The forked bit draws no branches (the game's multiplayer renderer
     never allows one) and draws nothing from either sequence for them.
4. *Shape* from `a` to `b`, half-widths `w_a`, `w_b` (one level):
   - Six draws `q₀ … q₅` of `rrand()`. `S₁ = (0.66 + 0.1q₀, 0.07 + 0.025q₁,
     0.07 + 0.025q₂)`; `S₂ = (0.33 + 0.1q₃, −S₁.y + 0.02q₄, −S₁.z +
     0.02q₅)`.
   - `h = norm(b − a)`, `λ = 0.7·|b − a|`; `(R', V')` the normal vectors
     of `h`.
   - `m₁ = S₁.x·a + (1 − S₁.x)·b + λ·S₁.y·R' + λ·S₁.z·V'`; `m₂` the same
     with `S₂`.
   - `w₁ = 0.666w_a + 0.333w_b`; `w₂ = 0.333w_a + 0.666w_b`.
   - Three two-width segments (d.5) along `s`: `a`→`m₁` (`w_a`, `w₁`);
     `m₂`→`m₁` (`w₁`, `w₂`); `m₂`→`b` (`w₂`, `w_b`); in this order, each
     after its overflow check.

### d.8 Polygons (ioquake3's)

After the overflow check for (`n`, 3(`n` − 2)), the polygon's `n`
vertices (position, `st` for both sets, `modulate` as colour, zero
normal) and the fan (0, k, k+1) for k = 1 … n−2.

### d.9 Drawing a batch with its shader

As ioquake3: the entity's light (no world: ambient 150 + 32,
directed 150, from the shader's sun or the default sun direction), the
deforms, then each active stage in order — colours, texture coordinates,
image, triangles; a defaulted shader draws `*default` white. What Jedi
Academy does differently (only when the renderer's game is Jedi Academy,
except the noise seed):

- **The noise table** (used by noise waves and `deformVertexes normal`,
  all games): 256 values and 256 permutation entries, filled as ioquake3
  fills them (for each index in turn, a value `2·n/32767 − 1`, then a
  permutation entry `trunc(n/32767·255)`), each `n` the next number of
  ISO C's example `rand` sequence started at the seed 1001: state ←
  state·1103515245 + 12345 (mod 2³²), `n = (state / 65536) mod 32768`.
  So the table is the same on every system.
- **Wave value** (a wave's value at time `t`, `t` the batch's time before
  clamping — the scene's or preview's time, not the clamped shader time):
  - `noise`: `base + N(0, 0, 0, (t + phase)·frequency)·amplitude`, `N`
    the four-dimensional noise (ioquake3's).
  - `random`: let `k = trunc(t·1000) + trunc(phase)` (each truncated
    toward zero to an integer), `v = 1 + noise_table[perm[k mod 256]]`
    (`k mod 256` taken as the low 8 bits). The value is `base +
    amplitude` when `v ≤ frequency`, else `base`.
  - The others use ioquake3's tables. For them, and for the animated
    image's frame, turbulence and rotation, the game computes the table
    index as a 32-bit signed integer: the product is truncated toward zero
    to 32 bits before the low 10 bits are taken (ioquake3 uses 64 bits;
    the results differ only past ±2³¹). For turbulence the game first
    rounds `phase + time·frequency` to single precision; for `tcMod
    rotate` it rounds `−speed·time` to single precision and multiplies by
    1024/360 in single precision.
- **Bulge without speed or width**: `deformVertexes bulge` with both its
  width and its speed 0 moves every vertex along its normal by the bulge
  height (no wave).
- **`rgbGen lightingDiffuseEntity`**: with the entity colour (R, G, B, A)
  and `ρ = R/255`, `γ = G/255`, `β = B/255`; the ambient `a` and directed
  `e` light (per channel) and light direction `ℓ` of the lighting above: a
  vertex with normal `n` and `q = n·ℓ ≤ 0` gets (`trunc(ρ·a_r)`,
  `trunc(γ·a_g)`, `trunc(β·a_b)`, A); otherwise each channel is
  `trunc(min(a_c + q·e_c, 255)·ρ_c)` and alpha A. When the alphaGen is
  identity and A is 255, the alpha step is skipped.
- **`rgbGen entity`**: when the alphaGen is identity and the entity's
  alpha is 255, the alpha step is skipped (the colour step already gave
  255).
- **`rgbGen lightmapstyle`** (never set by the parser; a map's surfaces
  only): white.
- **`alphaGen blend`** (never set by the parser): alpha 0, unless the
  rgbGen is vertex (then left).
- **`alphaGen dot`, `oneMinusDot`**: the alpha is left as the colour step
  left it.
- **`tcGen lightmap1…3`**: as `lightmap` (the second set).
- **One-shot animation**: the frame index (computed as ioquake3's,
  negative → 0) stops at the last frame instead of wrapping.
- **Surface sprites**: a stage whose `surfaceSprite` is non-NULL with a
  type other than none is not drawn (the next stage is); the sprites
  themselves are not drawn anywhere here (a note says so, d.11).
- **Glow**: drawn as an ordinary stage (a note says so, d.11).
- **`GE192`**: the alpha test "≥ 0.75".
  **`depthFunc disable`**: nothing (there is no depth).

### d.10 2D pictures (ioquake3's)

`begin2DInto:time:` starts 2D into a list: positions are the picture's own
(x right, y down), the view and lighting are the identity (light 0), the
entity colour 0, the colour white. `setColor2D:` sets the colour (nil:
white) as bytes `trunc(c·255)`. `stretchPicX:…` adds a quad, starting a
new batch when the shader changes (the one before drawn) and after the
overflow check: vertices (x, y) (s₁, t₁), (x+w, y) (s₂, t₁), (x+w, y+h)
(s₂, t₂), (x, y+h) (s₁, t₂), triangles (3, 0, 2), (2, 0, 1), colour the
current colour, zero normals, at the time given. `end2D` draws the last
batch and restores the 3D view and entity colour. `UDMenuRenderer` draws
with these, and the effect preview draws its flashes as 2D pictures.

### d.11 Notes

`notesOnShader:` lists what is not drawn, one sentence each: the default
shader; a sky's box; a cinematic; a projection shadow; deformVertexes
text; and, for Jedi Academy, "Surface sprites are not drawn." when a stage
has sprites of a type, and "The glow's blur is not drawn: a glowing stage
is drawn as it is." when a stage glows.

## (e) Maths

- `norm(v)`: `v/|v|`; the zero vector stays zero (ioquake3's
  normalisation, `UDQVectorNormalize`, which returns the length).
- *Normal vectors of `f`* (`f` normalised): `r₀ = (f.z, −f.x, f.y)`; `R =
  norm(r₀ − (r₀·f)f)`; `V = R × f`. (ioquake3's `MakeNormalVectors`:
  `UDQMakeNormalVectors` in `UDQMath.h`.) For `f = (0, 0, 1)`: `R = (1, 0, 0)`, `V = (0, −1, 0)`.
- *Rotation `rot(a, φ)`* about a unit axis `a` by `φ` degrees,
  right-handed (counter-clockwise seen from the tip of `a`): `rot(a, φ)p =
  p cos φ + (a × p) sin φ + a (a·p)(1 − cos φ)` (Rodrigues;
  `UDQRotateAboutAxis` in `UDQMath.h`).
- Truncation `trunc(x)`: toward zero. Floor `⌊x⌋`.
- π as `M_PI`.
- The two linear congruential sequences of d.7; ISO C's example
  sequence for the noise table (d.9).
- Projection: d.1.

## (f) What the tests assert

- `UDShaderParserTests`:
  - `testJediAcademysCommentsAreItsOwn`: a `#` line is a comment to Jedi
    Academy (the shader not defaulted), an unknown parameter to Quake 3.
  - `testJediAcademysKeywords`: no problems; surface flags `0x2000 | 3`
    (sky, and `solidmetal` in the material bits); contents `0x8004`;
    `hasSun`; `sunSurfaceLight` 300; one deform (autosprite, via
    `deform`); `noTC`; `hasGlow`; sort `UDShaderSortJKAInside`. Stage 0:
    glow; image flags mipmap | picmip | no-compression; sprites vertical,
    16, 24, 0.5, fade 256, fadeMax 256·1.33 (±0.001), variance[1] 2, wind
    and windIdle 0.75, facing up, fxDuration 1000; state bits `GEC0 |
    DepthTestDisable | DepthMaskTrue`; alphaGen dot; rgbGen
    lightingDiffuseEntity; fog colour none. Stage 1 (`clampanimMap`, one
    one, `rgbGen wave random`): two frames, flags mipmap | picmip |
    no-compression | clamp; not one-shot; wave random; fog colour black;
    no sprites. Stage 2 (`oneshotanimMap`, filter): one-shot, fog colour
    black. Quake 3 defaults on `material`.
  - `testJediAcademysSurfaceSpritesWarn`: three warnings in order (P4 for
    16, P8, P9 for `ssBogus`), the shader not defaulted, the stage's
    sprites non-NULL; `clampanimMap` with nothing after it: defaulted,
    the warnings "missing parameter for 'animMap' keyword in shader
    'textures/ud_test/shader'" (ioquake3's wording, the game's swapped
    name) then ioquake3's "Shader textures/ud_test/shader has a stage with
    no image".
  - `testJediAcademysSky`: with `env/ud_test_rt.jpg` and
    `env/ud_test_bk.png`: not defaulted, a sky, the outer box `rt rt bk bk
    bk bk` (names without extension, a missing face the one before), no
    inner box, one warning P12, sort `UDShaderSortJKAEnvironment`.
  - `testJediAcademysSortsAreItsNumbers`: `blendFunc add` → `JKABlend1`
    (Quake 3 `Blend0`); a fog-only shader → `JKAFog` (Quake 3 `Fog`);
    `sort underwater` → `JKAUnderwater` (Quake 3 `Underwater`).
  - `testJediAcademysImagesAreItsLoaders`: `b.bar` found as `b.png`
    (`imageNames` keeps `textures/ud_test/b.bar`); `*WHITE.tga` built in;
    `videoMap ud_test` finds `video/ud_test.roq`; Quake 3 defaults with
    ioquake3's could-not-find and no-image warnings; a missing video:
    only the no-image warning.
  - `testJediAcademyAnimatesThirtyTwoFrames`: 33 frames → 32, no problem.
  - `testTheRetailShadersParse` (with a retail install): every shader
    parses; with Jedi Academy, `gfx/2d/wedge`'s first stage blends
    src-alpha/one-minus-src-alpha and `gfx/menus/radar/arrow_w`'s first
    stage's rgbGen is vertex, both found (fixed == 2).
- `UDDeclShaderTests testJediAcademysShadersAreReadAsItReadsThem`: a `#`
  line is leading text of the next token (a comment); `surfaceparm
  forcefield` a flag; `glow`; `ssWind` 0.5 kept as a value; the surface
  parameter names include `forcesight`.
- `UDShaderEditorTests testAJediAcademyShaderHasItsGamesKeywords`: as many
  surface-parameter switches as `+surfaceParmNamesForGame:` gives for Jedi
  Academy (31), `forcefield` on, `glow` on; `previewLabel` names the
  image found (`textures/ud_test/wall` as `wall.jpg`). The other preview
  tests (Quake 3) assert pixels of the drawing.
- `UDEffectSystemTests testTheSceneDrawsSpritesCylindersAndPolys` (Jedi
  Academy renderer, view at (128, 0, 0) looking down −X, 640×480, fov 90
  × 73.74): a sprite of radius 8 with an additive `*white` shader is 2
  triangles and no problem; a cylinder (`axis[0]` = (0, 0, 1), radius 8,
  rotation 8, `oldorigin` (0, 0, 32)) is more than 2 triangles; a
  four-cornered polygon is 2; a cleared scene draws none.
- `UDEffectEditorTests testTheEffectPlaysAndATimeIsAlwaysTheSameFrame`:
  the preview's triangles are more than 0, the same count and the same
  software picture when a time is drawn again from the same seed. (Its
  effect has no electricity; with electricity the renderer sequence of
  d.7 would make the pictures differ.)

Messages covered by tests: P4 (with 16), P8 and P9 (with `ssBogus`), in
that order, by `testJediAcademysSurfaceSpritesWarn`; P12 by
`testJediAcademysSky` (each for `textures/ud_test/shader`). No test
asserts P1–P3, P5–P7, P10, P11, P13, I1 or D1.

## (g) Messages

Parser warnings (`UDDeclTextProblem`, `isError` NO unless said), at the
line the reader is on. NAME is the shader's name (without extension);
KEYWORD as written; NUMBER as C's `%g`. Where Jedi Academy reads as
ioquake3 or iortcw, their messages are used.

| ID | When | Message |
|---|---|---|
| P1 | `surfaceSprites` lacks one of its five values | `surfaceSprites needs a type, a width, a height, a density and a fade distance; this stage gets no sprites (shader 'NAME')` |
| P2 | an unknown sprite type | `surfaceSprites: 'WORD' is not a sprite type (vertical, oriented, effect or flattened); this stage gets no sprites (shader 'NAME')` |
| P3 | width, height or density ≤ 0 | `surfaceSprites: the WHAT must be above 0, not NUMBER; this stage gets no sprites (shader 'NAME')` (WHAT: `width`, `height`, `density`) |
| P4 | fade distance below 32 | `surfaceSprites: the fade distance must be at least 32, not NUMBER; this stage gets no sprites (shader 'NAME')` |
| P5 | an option lacks a value | `KEYWORD is missing a value, so the rest of it is ignored (shader 'NAME')` |
| P6 | an option's value breaks its rule | `KEYWORD: NUMBER is not allowed (RULE), so it is ignored (shader 'NAME')` (RULE: `it must be above the fade distance FADE`, `it must be 0 or more`, `it must be above 0`, `it must be from 0 to 1`; FADE as NUMBER) |
| P7 | a facing option when the facing is already set | `KEYWORD: the sprites already face another way, so this is ignored (shader 'NAME')` |
| P8 | `ssFXWeather` on sprites that are not effect sprites | `ssFXWeather applies only to effect sprites, so it is ignored (shader 'NAME')` |
| P9 | an unknown `ss…` keyword | `'KEYWORD' is not a surface sprite option, so it is ignored (shader 'NAME')` |
| P10 | `rgbGen lightingDiffuseEntity` in a shader with a lightmap (an error) | `rgbGen lightingDiffuseEntity is for models, and this shader has a lightmap (shader 'NAME')` |
| P11 | `skyParms` without a cloud height | `skyParms is missing its cloud height (shader 'NAME')` |
| P12 | `skyParms`' third value is not `-` (or is missing) | `skyParms: Jedi Academy draws no inner box, so the third value is ignored (shader 'NAME')` |
| P13 | `material` with no name | `material needs a material name (shader 'NAME')` |

Image loading (`UDImages`, the `problem` out-parameter):

| ID | When | Message |
|---|---|---|
| I1 | a picture whose sides are not both powers of two (Jedi Academy) | `IMAGE is WIDTH × HEIGHT: Jedi Academy loads only pictures whose sides are powers of two` (IMAGE the name asked for; `×` is U+00D7) |

Shader file check (`idDeclManager`, logged as the other file-check
warnings are):

| ID | When | Message |
|---|---|---|
| D1 | a token starting with `#` where a shader name is expected (Jedi Academy) | `FILE line LINE: 'TOKEN' is an old-style '#' comment; the game skips the rest of its line` |

The renderer (`UDShaderRenderer`) has no messages of its own: its `problem` is
ioquake3's drop errors, and its notes are d.11's.

## (h) The data file, `Sources/Libraries/UDRenderer/Data/renderer.json`

- `sorts`: Jedi Academy's sort numbers with their `sort` keywords.
- `contents`, `surfaceFlags`: the bit values by name, the initial
  contents, the material mask.
- `surfaceParms`: the 31 surface parameters in the game's order, each
  with the surface-flag and content names it sets and the content names it
  clears.
- `materials`: the 32 material names, index = number.
- `shaderKeywords`, `stageKeywords`, `stageValues`: the words of c.2 and
  c.4 with syntax and our descriptions.
- `surfaceSprites`: types and facings with their numbers and keywords,
  the five required values with their rules, the defaults, the options
  with their values, fields and rules.
- `glFogOverride`: the three colours and numbers.
- `images`: the loader order, built-in mapped names, scratch count, frame
  limit, video folder and extension, sky suffixes.
- `retailFixes`: the hash's constants and the two corrections.
- `renderer`: the noise seed, the renderer sequence's start, the batch
  limits, the cylinder's and electricity's numbers, the two sequences'
  constants.

The data is used by UDDecls (surface parameters, materials, sorts, sprite
words), UDImages and UDRenderer, compiled in: `Scripts/gen-renderer-tables.py`
writes one `.inc` into each (`UDDecls/UDShaderTables.inc`,
`UDImages/UDIdTech3ImageTables.inc`,
`UDRenderer/UDShaderRendererConstants.inc`); rerun it after editing the
JSON.
