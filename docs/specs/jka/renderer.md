# UDRenderer and UDShaderParser: Jedi Academy's shaders and how they are drawn — specification

## (a) Scope and the clean-room note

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
  them, the scene assembly, sprites, polygons and 2D pictures that stay;
- the maths those need (section e).

This document and `Sources/Libraries/UDRenderer/Data/renderer.json` (the
data file, section i) are the only description of Jedi Academy's behaviour
the implementer gets. They were written from the behaviour of the earlier
implementation, checked against the game's renderer where it mattered;
they carry no code of it. Keyword names, value names, the material and
surface-parameter names, the folder and extension names and the numbers
are what the game's files use or what its renderer computes with, given as
data. Every message in section (g) is a new wording: use them as given.
Every description in the data file is ours. Formulas are in our own
notation; implement them in any structure you like.

What stays is not described in full: the parts of `UDShaderParser.m` and
`UDShaderRenderer.m` that are ports of ioquake3 (GPL-2.0-or-later) and
iortcw (GPL-3.0) stay as they are (section b lists them with their
sources), and the new code slots into them. Where this document says
"(kept)" it describes kept code only so that the new parts fit.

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

## (b) The files and the API to keep

### Classification of the earlier files

A: derived from OpenJK (translated logic, tables, comments or messages that
have no equivalent in ioquake3, iortcw or Doom 3, or that follow OpenJK's
version where they differ) — delete. A-ok: a port of ioquake3, iortcw or
Doom 3 — keep (the source is named). B: our own design — keep. C: mixed —
the ranges given are derived (delete them and rewrite from this
document); the rest stays.

| File | Class | Detail |
|---|---|---|
| `Sources/Libraries/UDRenderer/UDQMath.h` (1–293) | C | Derived: 1–7 (the header comment: it calls the file OpenJK's), 112–133 (`UDQRotatePointAroundVector`: OpenJK's matrix form, which ioquake3 does not have). A-ok, identical to ioquake3's `code/qcommon/q_math.c` and `q_shared.h`: 15–110 (`DotProduct`, `VectorSet/Clear/Copy/Add/Subtract/Scale/MA/Compare`, `VectorLengthSquared`, `VectorLength`, `DistanceSquared`, `CrossProduct`, `VectorNormalize`, `VectorNormalize2`, `VectorRotate`), 135–277 (`ProjectPointOnPlane`, `PerpendicularVector`, `MakeNormalVectors`, `AngleVectors`, `AnglesToAxis`, `vectoangles`, `MatrixMultiply`), 279–291 (`Q_rand`, `Q_random`, `Q_crandom`). Keep those with a new header comment naming ioquake3's `q_math.c`; write the rotation from section (e). Nothing kept outside UDRenderer needs the file once UDEffects is rewritten (effects.md asks the new UDEffects not to use it). |
| `UDRenderer/UDShaderRenderer.h` (1–169) | C | Derived: 19–33 (`UDRefEntityType`: the game's list and order of entity kinds), 35–41 (the render-effect bits: the forked, tapered and grow bits and their values are the game's; the depth-hack bit is also ioquake3's), 43–64 (`UDRefEntity`: a copy of the game's reduced entity structure). Replace them with the fresh types of "The API to keep" below (same type, constant and field names: UDEffects, Quarry and the tests use them). A-ok: 66–71 (`UDPolyVert`: ioquake3's `polyVert_t`), 73–82 (`UDRefDef`: the fields of ioquake3's `refdef_t` the scene reads). B: the rest; rewrite the comments that name OpenJK or its files (1–10, 130–142). |
| `UDRenderer/UDShaderRenderer.m` (1–2709) | C | See the next table. |
| `UDRenderer/GNUmakefile` | B | Keep; `UDQMath.h` stays in the header list if kept. |
| `UDRenderer/Data/renderer.json` | new | The data (section i). |
| `Sources/Libraries/UDDecls/UDShaderParser.h` (1–312) | B | Keep every declaration (names and values; tests and Quarry use them; the data carries the game's numbers). Rewrite the comments that name OpenJK or its types (5–6, 27, 116, 133, 155–156, 202–207). The fields of `UDShaderSurfaceSprite` are specified afresh below (keep the names). |
| `UDDecls/UDShaderParser.m` (1–4376) | C | See the table after next. |
| `UDDecls/UDDeclShader.h`, `.m` | B | Keyword names only (the game's words), ours. Rewrite the comments naming OpenJK (`.h` 3, `.m` 3). |
| `Sources/Libraries/UDCommon/idDeclManager.m` | C | Derived: 1739–1744 (a `#` at a shader's name: the game's message). Rewrite from section (c.1) with D1. B: 1439–1443 (`+shaderLexerFlagsForGame:`; rewrite its comment, 1440–1441), the rest; rewrite the comment at 1720–1721 (it names OpenJK's file). |
| `Sources/Libraries/UDImages/UDIdTech3Images.m` | C | Derived: 230–236 (the game's loader list), 308–312 (stripping an extension no loader knows), 507–518 (built-in names as the game maps them), 541–546 (the power-of-two refusal and its message, the game's wording). Rewrite from section (c.8) and (g) I1. A-ok: ioquake3's `tr_image.c`/`tr_image_pcx.c` ports, the rest; rewrite the header comment's "OpenJK's" (line 5) and line 41's wording. |
| `Sources/Libraries/UDMenus/UDMenuRenderer.*` | B | Ours over the 2D drawing (ioquake3's names). Its Jedi Academy font part (`registerJAFont:`, `UDMenuJAFont`) is outside this document. |
| `Sources/Quarry/Preview/UDShaderPreview.*`, `UDEffectPreview.*`, `Sources/Quarry/Editors/Decls/UDShaderEditorViewController.m` | B | Ours; no derived logic. |
| `Sources/Libraries/UDRenderer/UDSoftwareRenderer.*` | A-ok / B | Doom 3's ambient pass, ported, and ours (the triangle list, `UDAlphaTestGreaterEqual192`). Keep. |

`UDShaderRenderer.m`:

| Lines | Class | What |
|---|---|---|
| 1–13 | rewrite | The header comment (names OpenJK). |
| 15–79 | A-ok / B | Includes, sizes, vector macros and helpers (ioquake3's `q_shared.h`, `VectorNormalizeFast`). |
| 80–120 | A-ok | The wave tables: ioquake3 `tr_init.c` `R_InitFuncTables`. |
| 121–125 | A | The noise table's seed and its comment (the game's). Rewrite from d.9. |
| 126–142 | A-ok | ioquake3 `tr_noise.c` `R_NoiseInit`'s fill, `GetNoiseValue`. |
| 144–150 | A | The noise-of-the-moment lookup. Rewrite from d.9 ("random" wave). |
| 152–191 | A-ok | ioquake3 `tr_noise.c` `R_NoiseGet4f`. |
| 193–339 | B / A-ok | State, init, images, `dropWithError:`, the wave table choice (ioquake3 `TableForFunc`, its message). |
| 341–346 | C | 341 (comment) and 344 (the game's 32-bit truncation) derived; the rest ioquake3 `WAVEVALUE`. |
| 348–364 | C | 348 (comment) and 350–360 (noise and random waves) derived; the rest ioquake3 `EvalWaveForm`. |
| 366–478 | A-ok | ioquake3 `tr_shade_calc.c`: `EvalWaveFormClamped`, `RB_CalcDeformVertexes`, `RB_CalcDeformNormals`, the start of `RB_CalcBulgeVertexes`. |
| 479–489 | A | The bulge without speed or width. |
| 490–852 | A-ok | ioquake3: the rest of the bulge, `RB_CalcMoveVertexes`, `tr_shadows.c` `RB_ProjectionShadowDeform`, `tr_surface.c` `RB_AddQuadStampExt`, `tr_shade_calc.c` `AutospriteDeform`, `Autosprite2Deform`, `RB_DeformTessGeometry`. |
| 856–939 | A-ok | ioquake3 `tr_light.c` `R_SetupEntityLighting` (no world), `RB_CalcDiffuseColor`. |
| 941–987 | A | Diffuse lighting times the entity's colour. |
| 989–1090 | A-ok | ioquake3 `RB_CalcWaveColor`, `RB_CalcWaveAlpha`, `RB_CalcSpecularAlpha`. |
| 1091–1337 | C | ioquake3 `tr_shade.c` `ComputeColors` (iortcw's for 1259–1320, alphaGen normalzfade); derived: 1115–1121, 1153–1156, 1167–1170, 1321–1333. |
| 1339–1515 | C | ioquake3 `tr_shade_calc.c` texture-coordinate functions, iortcw's `RB_CalcFireRiseEnvTexCoords` (1399–1422) and `RB_CalcSwapTexCoords` (1503–1515); derived: 1430, 1438–1439, 1487 (the game's precision). |
| 1517–1625 | C | ioquake3/iortcw `ComputeTexCoords`; derived: 1543–1545 (the extra lightmap coordinate sets). |
| 1627–1659 | C | ioquake3 `R_BindAnimatedImage`; derived: 1641 (precision), 1649–1653 and the `else` around 1655 (the one-shot clamp; the wrap itself is ioquake3's). |
| 1661–1818, 1823–1832 | B / A-ok | Ours (state bits for the triangle list, the square, the projection, triangles out), ioquake3 `RB_BeginSurface`/`RB_EndSurface`/`RB_IterateStagesGeneric`. |
| 1819–1822 | A | Passing over a surface-sprite stage. |
| 1834–1949 | A-ok / B | The scene's storage and sort (ioquake3 `tr_scene.c` `RE_AddRefEntityToScene`, `RE_AddPolyToScene`; `tr_main.c` `R_SortDrawSurfs`), the batch's begin/end and overflow (ioquake3 `RB_BeginSurface`, `RB_CHECKOVERFLOW`), `setVertexColorOf:` (ours). Rewrite the comment at 1834 (it names the game's `.cpp` files). |
| 1951–1978 | A-ok | ioquake3 `tr_surface.c` `RB_SurfaceSprite` (no mirror case). |
| 1980–2015 | A | The oriented quad. |
| 2017–2087 | A | The line: its vertices, its triangles, the two line makers, the line surface. |
| 2089–2173 | A | The cylinder. |
| 2175–2370 | A | Electricity: its state, its shape, its segments, its surface. |
| 2372–2400 | A-ok | ioquake3 `RB_SurfacePolychain`. |
| 2402–2424 | B | The dispatch on the entity's kind; rewire to the new surfaces. |
| 2426–2539 | A-ok | ioquake3 `tr_backend.c` `RB_RenderDrawSurfList` with `R_SortDrawSurfs`' order. Lines 2454–2463 (which kinds are drawn) rewire to the new kinds. |
| 2541–2669 | A-ok | ioquake3 `tr_backend.c` `RB_SetGL2D`, `RB_SetColor`, `RB_StretchPic`. |
| 2671–2707 | B | `notesOnShader:` (our sentences; keep). |

`UDShaderParser.m`:

| Lines | Class | What |
|---|---|---|
| 16–21 | rewrite | The header comment's paragraph naming OpenJK. |
| 97–121 | A | The game's sort list. Rebuild from the data's `sorts` (the public `UDShaderSortJKA` has the same numbers). 123–124 (`SORT`, which number a game uses) is ours. |
| 136, 171–173, 189–190, 202–204, 258 | A | The game's members of the private wave, alpha, colour, texture-coordinate and fog-pass enums. Use the public `UDShader…` constants instead. |
| 231–252 | A | The surface sprite and hardware-fog types and constants. Use the public ones. |
| 302, 330–334, 400–403 | A | The game's fields of the private stage, bundle and shader structures (one-shot, hardware fog, sprites, glow, noTC, fog pass, has-glow). Re-add as the new design needs. |
| 437, 476–479 | A | The game's alpha-test bit and content bits (data). |
| 481–515 | A | The material list (names in the data). |
| 909–951, 956–993 | A | The game's image finding and built-in image names (section c.8). |
| 1032–1034 | A | The game's default video extension. |
| 1117–1120, 1250–1253 | A | `GE192`, `random`. |
| 1564–2043 | A | Reading `surfaceSprites` and the `ss` options. |
| 2171–2173, 2203–2205, 2215–2236, 2256–2258, 2272, 2290, 2329–2332, 2461–2468, 2547–2554, 2648–2708, 2718–2721 | A | The game's branches in reading a stage (noTC, the two animated maps and the missing-frequency message's names, the silent frame limit and video, `depthFunc disable`, `lightingDiffuseEntity`, `dot`/`oneMinusDot`, `glow`, `surfaceSprites`, the `ss` options, the default colour). The rest of `parseStage:` is ioquake3's `ParseStage` and iortcw's (A-ok). |
| 2982–3037 | A | The game's sky. |
| 3073–3082 | A | The body-part sorts. |
| 3215–3258, 3260–3290, 3308–3317 | A | The game's surface parameters, materials and their reading. |
| 3561–3569 (the `material` branch and `sun`'s alias), 3603–3624 (surfacelight, lightColor, `deform`), 3658–3662, 3674–3678, 3733–3735, 3793 (the game's fog bit), 3799–3801 | A | The game's general keywords in `parseShader:`. The rest is ioquake3's `ParseShader` and iortcw's (A-ok). |
| 3806–3823 | A | The text hash. |
| 3825–3925 | C | ioquake3 `q_shared.c` `COM_Compress` (A-ok) with the game's `#` comments (3846–3853, A). |
| 3927–3961 | B | Ours: how a decl's text is hashed with and without its name. |
| 3963–3994 | A | The two retail corrections. |
| 4122–4124, 4131–4133, 4158–4206 | A | The additive sort and the hardware-fog colour in finishing a shader. The rest of `finishShader` is ioquake3's `FinishShader` (A-ok). |
| 4232–4235 | A | A text shader's first contents. |
| everything else | A-ok / B | ioquake3's and iortcw's `tr_shader.c` and `tr_image.c` ports; ours (the stage and parser objects, the text recorder, the file system, `surfaceParmNamesForGame:`). |

The libraries depend on: UDDecls on `UDIdLib` (`idLexer`, `idToken`),
`UDCommon` (`idDeclManager`, `idFileSystem`, `UDGame`); UDRenderer on
UDDecls (`UDShaderParser`) and UDImages (`UDImage`, the idTech 3 loaders).

### The API to keep

Everything below is used by `Sources/Quarry` (the shader editor and its
preview, the effect preview), `Sources/Libraries/UDMenus`
(`UDMenuRenderer`), `Sources/Libraries/UDEffects` (`UDEffectSystem.h`'s
scene protocol), or the tests (`Tests/UDDecls/UDShaderParserTests.m`,
`UDDeclShaderTests.m`, `Tests/UDEffects/UDEffectSystemTests.m`,
`Tests/Quarry/UDShaderEditorTests.m`, `UDEffectEditorTests.m`). Keep each
declaration's name and meaning.

**The scene's types** (`UDShaderRenderer.h`; fresh definitions, same names):

- `UDRefEntityType` (an `int` enum): what an entity is drawn as. Members
  needed: `UDRefEntityModel` (not drawn here), `UDRefEntitySprite`,
  `UDRefEntityOrientedQuad`, `UDRefEntityLine`, `UDRefEntityElectricity`,
  `UDRefEntityCylinder`. Their numbers are free (no file stores them);
  `UDRefEntityModel` should be 0 so that a zeroed entity is a model. Other
  kinds may be added; nothing uses them.
- The render-effect bits (`int`, combinable): `UDRenderFxDepthHack`
  (the effects set it; the scene ignores it: there is no depth buffer),
  `UDRenderFxForked`, `UDRenderFxTapered`, `UDRenderFxGrow` (electricity,
  d.7). Values free, distinct bits.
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
  - `radius` (`float`), `rotation` (`float`, degrees; a cylinder's second
    radius instead);
  - `shaderTime` (`float`, seconds taken off the scene's time for its
    shader);
  - `frame` (`int`; electricity's random seed).
- `UDPolyVert` (kept): `xyz[3]`, `st[2]`, `modulate[4]` (bytes).
- `UDRefDef` (kept): `width`, `height` (`int`), `fovX`, `fovY` (degrees),
  `vieworg[3]`, `viewaxis[3][3]` (forward, left, up), `time` (ms).

**`UDShaderRenderer`** — `-initWithGame:fileSystem:`, `game`, `size` (the
square picture's side, 256 at first), `entityColor` (4 bytes, white and
opaque at first), `-trianglesOfShader:time:` (the shader drawn on the
preview square, kept), `-begin2DInto:time:`, `-setColor2D:`,
`-stretchPicX:y:w:h:s1:t1:s2:t2:shader:`, `-end2D` (kept, d.10),
`-clearScene`, `-addRefEntityToScene:` (a copy kept, its shader held while
the scene is), `-addPolyToScene:verts:count:` (fewer than 3 vertices:
ignored), `-renderScene:into:` (d.1–d.8), `problem` (the first drop error
of the last drawing, nil for none: ioquake3's messages), `-notesOnShader:`
(kept, ours), `-imageNamed:` (cached).

**`UDShaderParser`** (all of `UDShaderParser.h`). The parts that are Jedi
Academy's (section c):

- constants: `UDShaderSortJKA…` (the data's `sorts`),
  `UDShaderGenFuncRandom`, `UDShaderAlphaGenBlend`, `…Dot`,
  `…OneMinusDot`, `UDShaderColorGenLightingDiffuseEntity`,
  `…LightmapStyle`, `UDShaderTexCoordGenLightmap1…3`,
  `UDShaderGLSAtestGEC0` (0x80000000), `UDShaderGLSDepthTestDisable`,
  `UDShaderImageFlagNoCompression`, `UDShaderSurfaceSprite…` types and
  facings (the data's numbers), `UDShaderGLFogOverride…` (none 0, black 1,
  white 2), `UD_SHADER_MAX_ANIMATIONS` (32: Jedi Academy's frame limit;
  RTCW 16, Quake 3 8);
- `UDShaderSurfaceSprite`, a plain struct with the fields
  `surfaceSpriteType` (int), `width`, `height`, `density`, `fadeDist`,
  `fadeMax`, `fadeScale`, `wind`, `windIdle`, `vertSkew`, `fxDuration`,
  `fxAlphaStart`, `fxAlphaEnd` (floats), `variance[2]`, `fxGrow[2]`
  (floats: width, height), `facing` (int). Order is free;
- `UDShaderStageInfo`: `oneShotAnimMap`, `glow`, `surfaceSprite` (NULL
  when the stage has no sprites, else a pointer valid while the stage
  is), `glFogColorOverride`;
- `UDShaderParser`: `noTC`, `hasGlow`, `sunSurfaceLight`, the Jedi Academy
  readings of `sort`, `surfaceFlags`, `contentFlags`, `isSky`,
  `skyOuterbox`, `skyInnerbox`, `hasSun`/`sunLight`/`sunDirection`,
  `+surfaceParmNamesForGame:` (the data's surface-parameter names in
  order), `problems`, `defaulted`, `stages`, `body`.

**`UDImage (UDIdTech3Images)`** — `+ud_idTech3ImageNamed:game:fileSystem:problem:`,
`+ud_idTech3BuiltinImageNamed:game:` (section c.8).

**`idDeclManager`** — `+shaderLexerFlagsForGame:` (Jedi Academy's adds
`#` line comments, c.1).

## (c) Jedi Academy's shader language

Everything here applies only when the game is Jedi Academy; another game
reading the same words does what ioquake3 or iortcw does (usually: an
unknown keyword, the shader defaulted).

### c.1 Comments and the shader files

- In Jedi Academy's shader text, `#` starts a comment that runs to the end
  of its line (as well as `//` and `/* */`). The reader's lexer flags for
  the game include number-sign comments.
- Checking a shader file before its shaders are taken (the decl manager's
  file check, kept from ioquake3): where a shader's name is expected, a
  token starting with `#` is passed over with the rest of its line, and
  D1 is logged; the check goes on with the next line.
- The text the game hashes (c.7) is compressed with `#` comments removed
  as well.

### c.2 General keywords

In a shader's body, before or between stages (names case ignored):

| Keyword | Arguments | Effect |
|---|---|---|
| `material`, `q3map_material` | a material name | The name's index in the data's `materials` (32 names, `none` 0 … `computer` 31; case ignored) is ORed into the surface flags. An unknown name adds nothing, silently. No name: P13. Recognised before the `qer`/`q3map` prefixes are skipped. |
| `sun` | as `q3map_sun`: red green blue intensity degrees elevation | As `q3map_sun` (ioquake3's reading, kept): the colour normalised and scaled by the intensity; direction `(cos a cos b, sin a cos b, sin b)` with `a`, `b` the two angles in radians. The rest of the line is passed over. |
| `surfacelight`, `q3map_surfacelight` | a whole number | `sunSurfaceLight` = the number (leading blanks, sign, digits; 0 when none). |
| `lightColor` | anything | The rest of the line is passed over. Nothing set. |
| `deform` | as `deformVertexes` | Read exactly as `deformVertexes`. |
| `noglfog` | — | Sets the shader's fog pass to none (not exposed; accepted without effect here). |
| `noTC` | — | `noTC` YES: every image the shader's stages and sky ask for afterwards carries `UDShaderImageFlagNoCompression`. Only images read after the keyword get the flag. |
| `skyParms` | box, cloud height, inner box | c.6. |
| `sort` | a word or a number | The words `portal` 1, `sky` 2, `opaque` 3, `decal` 4, `seeThrough` 5, `banner` 6, `inside` 7, `mid_inside` 8, `middle` 9, `mid_outside` 10, `outside` 11, `underwater` 13, `additive` 15, `nearest` 21 (case ignored); anything else is read as a number (C's `atof`). These are the data's `sorts`. |
| `surfaceparm` | a name | c.3. |

All other general keywords are read as ioquake3 reads them (kept).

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

As ioquake3 (kept), with:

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
- **The hash**: take the shader's text from just after its name to just
  after its closing brace, compressed: `//` and `#` comments removed to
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
  picture, the others their own). So `*WHITE.tga` is `*white`. (The
  earlier parser compared `*identityLight` with a capital L against the
  lower-cased name and so missed it; the game finds it.)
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
  so never applies this. (Quake 3 and RTCW resample instead, kept.)

## (d) How things are drawn

### d.1 The view and the picture (kept)

A scene is drawn from a `UDRefDef`: eye `E` = `vieworg`, `F`, `L`, `U` =
`viewaxis`. A point `p` is projected (ours, kept): `d = p − E`, depth `z =
d·F`; a triangle with any vertex at `z < 1` is dropped. Otherwise `x =
W/2 + (−d·L)/(z·tx)·W/2`, `y = H/2 − (d·U)/(z·ty)·H/2` with `W`, `H` the
refdef's size and `tx = tan(fovX/2)`, `ty = tan(fovY/2)` (1 when not
positive). Texture coordinates and colours are interpolated with
perspective. There is no depth buffer: later triangles cover earlier ones.
Blending and the alpha test are the stage's (the triangle list's
renderer, kept).

### d.2 Assembling a scene (kept; ioquake3's order)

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
(`setVertexColorOf:`, kept); both texture-coordinate sets get the same
pair.

### d.3 The quad (kept; ioquake3's)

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

**Sprite** (kept): radius `r` = `radius`, `θ` = `rotation`. `θ = 0`: `l =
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

### d.8 Polygons (kept; ioquake3's)

After the overflow check for (`n`, 3(`n` − 2)), the polygon's `n`
vertices (position, `st` for both sets, `modulate` as colour, zero
normal) and the fan (0, k, k+1) for k = 1 … n−2.

### d.9 Drawing a batch with its shader

Kept (ioquake3's): the entity's light (no world: ambient 150 + 32,
directed 150, from the shader's sun or the default sun direction), the
deforms, then each active stage in order — colours, texture coordinates,
image, triangles; a defaulted shader draws `*default` white. What Jedi
Academy does differently (only when the renderer's game is Jedi Academy,
except the noise seed):

- **The noise table** (used by noise waves and `deformVertexes normal`,
  all games): its 256 values and 256 permutation entries are filled as
  ioquake3 fills them (kept), from the C library's reentrant random
  sequence started at the seed 1001.
- **Wave value** (a wave's value at time `t`, `t` the batch's time before
  clamping — the scene's or preview's time, not the clamped shader time):
  - `noise`: `base + N(0, 0, 0, (t + phase)·frequency)·amplitude`, `N`
    the four-dimensional noise (kept, ioquake3's).
  - `random`: let `k = trunc(t·1000) + trunc(phase)` (each truncated
    toward zero to an integer), `v = 1 + noise_table[perm[k mod 256]]`
    (`k mod 256` taken as the low 8 bits). The value is `base +
    amplitude` when `v ≤ frequency`, else `base`.
  - The others use the tables (kept). For them, and for the animated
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
  `e` light (per channel) and light direction `ℓ` of the kept lighting: a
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
  themselves are not drawn anywhere here (a note says so, kept).
- **Glow**: drawn as an ordinary stage (a note says so, kept).
- **`GE192`**: the alpha test "≥ 0.75" (kept mapping).
  **`depthFunc disable`**: nothing (there is no depth).

### d.10 2D pictures (kept; ioquake3's)

`begin2DInto:time:` starts 2D into a list: positions are the picture's own
(x right, y down), the view and lighting are the identity (light 0), the
entity colour 0, the colour white. `setColor2D:` sets the colour (nil:
white) as bytes `trunc(c·255)`. `stretchPicX:…` adds a quad, starting a
new batch when the shader changes (the one before drawn) and after the
overflow check: vertices (x, y) (s₁, t₁), (x+w, y) (s₂, t₁), (x+w, y+h)
(s₂, t₂), (x, y+h) (s₁, t₂), triangles (3, 0, 2), (2, 0, 1), colour the
current colour, zero normals, at the time given. `end2D` draws the last
batch and restores the 3D view and entity colour. Nothing derived is in
these; they are described so that the effect preview's flashes (drawn as
2D pictures) fit.

### d.11 Notes (kept, ours)

`notesOnShader:` lists what is not drawn, one sentence each: the default
shader; a sky's box; a cinematic; a projection shadow; deformVertexes
text; and, for Jedi Academy, "Surface sprites are not drawn." when a stage
has sprites of a type, and "The glow's blur is not drawn: a glowing stage
is drawn as it is." when a stage glows.

## (e) Maths

- `norm(v)`: `v/|v|`; the zero vector stays zero. (Kept as ioquake3's
  normalisation, which returns the length.)
- *Normal vectors of `f`* (`f` normalised): `r₀ = (f.z, −f.x, f.y)`; `R =
  norm(r₀ − (r₀·f)f)`; `V = R × f`. (ioquake3's `MakeNormalVectors`, kept
  in `UDQMath.h`.) For `f = (0, 0, 1)`: `R = (1, 0, 0)`, `V = (0, −1, 0)`.
- *Rotation `rot(a, φ)`* about a unit axis `a` by `φ` degrees,
  right-handed (counter-clockwise seen from the tip of `a`): `rot(a, φ)p =
  p cos φ + (a × p) sin φ + a (a·p)(1 − cos φ)` (Rodrigues). Write it
  fresh; the earlier `UDQRotatePointAroundVector` is removed.
- Truncation `trunc(x)`: toward zero. Floor `⌊x⌋`.
- π as `M_PI` (the earlier code used 3.14159265358979323846 as float).
- The two linear congruential sequences of d.7; the C library's
  reentrant generator for the noise seed (d.9).
- Projection: d.1 (kept).

## (f) What the tests assert

The tests fix the behaviour above; the implementer has them.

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
  tests (Quake 3) assert pixels of the kept drawing.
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
  d.7 would make the pictures differ, as before.)

### Tests that assert the game's wordings (to update with section g)

| Test | Expected now |
|---|---|
| `UDShaderParserTests testJediAcademysSurfaceSpritesWarn` | P4 with 16, P8, P9 with `ssBogus`, each for `textures/ud_test/shader` (three messages, this order). The `clampanimMap` part keeps ioquake3's wording. |
| `UDShaderParserTests testJediAcademysSky` | P12 for `textures/ud_test/shader` (one message). |

No test asserts the other replaced messages (P1–P3, P5–P7, P10, P11, P13,
I1, D1).

## (g) Messages

Parser warnings (`UDDeclTextProblem`, `isError` NO unless said), at the
line the reader is on. NAME is the shader's name (without extension);
KEYWORD as written; NUMBER as C's `%g`. The ioquake3 and iortcw messages
of the kept code stay as they are.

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

The renderer (`UDShaderRenderer`) has no new messages: its `problem` is
ioquake3's drop errors (kept), and its notes are ours (d.11).

## (h) What the kept code relies on

- **The parser's state.** The kept ioquake3/iortcw reading works on the
  private stage and shader structures and the `isJKA`/`isRTCW` switches;
  the new Jedi Academy parts add their fields back (one-shot, glow,
  sprites with a "has sprites" flag, hardware-fog colour, noTC, has-glow,
  the fog pass) and the stage-info accessors read them. `surfaceSprite`
  must return NULL for a stage with no sprites and a stable pointer
  otherwise (tests read through it). `stages` copies each stage.
- **Text noting.** Every keyword token read is noted with
  `noteToken:inLexer:kind:` before it is acted on, a stage's close with
  `noteClose:inLexer:`; the `ss…` options and `surfaceSprites` read the
  rest of their line (through a lexer over the collected tokens, as
  `tcMod` does, `lexerOverBuffer:`), so their arguments are not noted.
  The editor's model is the text the reader went through; keep the reading
  order of c.4–c.6.
- **The retail hash.** The kept `findShader:` sets the text's begin (after
  the name, or the start for a text that begins at its brace); the new
  hash reads from there to the reader's position after the closing brace.
- **Image questions.** `findImageFile:type:flags:image:` answers "is it
  there" through `isBuiltinImage:` and the per-game finder; the new Jedi
  Academy finder plugs in there. `+ud_idTech3ImageNamed:` loads through
  the per-game loader list and the built-in table.
- **The renderer's batch.** The new surfaces (d.4–d.7) add vertices to the
  kept batch (`tess`: positions, normals, both texture-coordinate sets,
  vertex colours, indexes and counts) through the kept overflow check and
  `setVertexColorOf:`; the oriented quad uses the kept quad
  (`addQuadStamp:left:up:color:s1:t1:s2:t2:`); they read the current
  entity (`currentEntity`), the view (`viewOrigin`, `viewAxis`) and the
  refdef (`sceneRefdef`: `fovX`, `time`). The kept dispatch
  (`surfaceEntity`) and draw-surface list (`renderScene:into:`) name the
  kinds drawn: rewire both to the new `UDRefEntityType`.
- **The renderer sequence** (d.7) is the renderer's state, initialised in
  `init` (0x89abcdef) and never reset.
- **The scene protocol.** `UDEffectSystem.h`'s `UDEffectScene` and the
  effect preview hand `UDRefEntity`, `UDPolyVert` and `UDRefDef` through
  unchanged; the preview drops `UDRefEntityModel` entities itself and
  draws lights as sprites. UDEffects (being rewritten from effects.md)
  uses the type, constant and field names of section (b): keep them.
- **2D.** `UDMenuRenderer` and the effect preview call `begin2DInto:time:`,
  `setColor2D:`, `stretchPic…`, `end2D`, with `size` set first.
- **Lexer flags.** `+shaderLexerFlagsForGame:` is used by the parser and by
  the decl manager's reading of shader files; Jedi Academy's adds
  number-sign comments.

## (i) The data file, `Sources/Libraries/UDRenderer/Data/renderer.json`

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
words), UDImages and UDRenderer. Neither library has a resource bundle of
its own on both platforms: compile it in, for example with a script that
generates a `.inc` from the JSON (as `Scripts/gen-icarus-tables.py` does
for ICARUS), rerun when the JSON changes. A library may hold the numbers
it needs as constants instead, provided they equal the data's.
