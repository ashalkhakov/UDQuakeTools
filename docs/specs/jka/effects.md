# UDEffects: Jedi Academy's effect files and how they play — specification

## (a) Scope and the clean-room note

UDEffects reads Jedi Academy's effect files (`effects/**/*.efx`) the way the
two games read them, keeps every token's place in the text so that an editor
rewrites a value without touching anything else and a language server says
what is at a place, and plays an effect frame by frame into a scene (a
preview), as the games' clients do:

- the generic group text the files are written in (`UDGenericParser2`);
- an effect's template: its primitives and their values, as each game
  (single player, jasp; multiplayer, jamp) reads them, with what the game
  would print as problems at their places (`UDEffectTemplate`);
- the words a file may use in each game, with their syntax and our summaries
  (`UDEffectDialect`); the file as a whole, its edits (`UDEffectFile`);
- the effect system that plays a template (`UDEffectSystem`): scheduling,
  making the primitives, moving them, changing their colour, size and
  opacity over their lives, and handing what is drawn to a scene;
- a floor to play on (`UDEffectFloor`): a flat square that stops traces and
  takes decals.

This document and `Sources/Libraries/UDEffects/Data/effects.json` (the data
file, section i) are the only description of the games' behaviour the
implementer gets. They were written from the behaviour of the earlier
implementation, checked against the games where it mattered; they carry no
code of it. Key names, primitive type names, flag names, the folder name and
the numbers are what the games' files use, given as data. Every message in
section (g) is a new wording: use them as given. Every description in the
data file is ours. The formulas in section (e) are written in our own
notation; implement them in any structure you like.

Words used here:

- *Text*: the file's bytes. A byte 0 ends the text. Strings made of the text
  are Latin-1, a byte to a character. *Location*: a byte offset from the
  start of the text. *Line break*: 0x0A or 0x0D where noted.
- *The game*: single player's or multiplayer's game reading or playing an
  effect. Where they differ, this document says which (SP, MP); otherwise
  both behave alike.
- *Case ignored*: compared byte by byte with ASCII letters folded.
- *Range*: a `UDFxRange`, `{min, max}`. *Pick(r)*: `r.min` if
  `r.min == r.max`, else `rand(r.min, r.max)` (section e, "Random numbers").
- *Problem*: a `UDConfigProblem` (message, location, severity). All of
  UDEffects' problems are warnings (`error:NO`). IDs (E1, S2, …) are section
  (g)'s.
- Vectors are three floats `(x, y, z)`; `a·b` the dot product, `a×b` the
  cross product, `|a|` the length, `norm(a) = a/|a|` (the zero vector stays
  zero).

## (b) The files and the API to keep

### Classification of the earlier files

A: derived from OpenJK (translated logic, tables, comments or messages) —
delete. B: our own design — keep. C: mixed — the ranges given are derived
(delete them and rewrite from this document); the rest is ours.

| File | Class | Detail |
|---|---|---|
| `UDGenericParser2.h` (1–108) | B | Keep every declaration. Its comments name engine classes and functions: rewrite them. |
| `UDGenericParser2.m` (1–519) | C | Derived: 1–5 (header comment), 9–148 (the token size, the reader state, the token reader), 208–222 (`UDGPValue`'s list reading, `-parse:`), 349–396 (`UDGPGroup`'s reading, `-parse:`). Ours: 150–207, 223–348 (`UDGPValue`'s accessors, `followEdit:`, shifting, ranges; `UDGPGroup`'s init, `topLevelOfText:complete:` — a wrapper over the derived reading —, `pairs`, `range`, `pairNamed:`, `followEdit:`, `shiftBy:`, `removePair:`, `removeSubGroup:`, `insertBodyOfText:at:`, `groupHolding:`, `indexPath`, `groupAtIndexPath:`), 398–519 (`UDGPPlace`; rewrite its comments that name engine functions). |
| `UDEffectDialect.h` (1–170) | B | Keep every declaration, the enum constants' names and values included (tests and Quarry use them; the data carries the same values). Rewrite the comments (they name engine headers, types and functions). |
| `UDEffectDialect.m` (1–517) | C | Ours: 1–127 (`UDEffectWord` and its number helpers; rewrite the header comment, lines 3–5), 276–491 (`UDWords`, `dialectOfGame`, `singlePlayer`, `multiplayer`, `allDialects`, `word:in:`, the place helpers, `wordsAt:`, `namesEffectsAt:`, `wordsOfGroup:`, `typeOfGroup:`, `keysReadByType:` — our summary of what the play code reads; rewrite its comments naming engine functions —, `type:reads:`, `pairOfKey:inGroup:`, `valueGroupNamed:inPrimitive:`, `readsCullRange`, `elasticityAppliesPhysics`, `defaultElasticity`, `maxFileLength`). Lines 129–274 (the word tables): the names, aliases, values and games are the games' (now in the data); the syntax strings and summaries are ours — build the tables from `Data/effects.json` instead. Derived: 493–495 (`loadFailedFormat`: the games' messages) and 497–515 (the extension stripping and `pathOfEffectNamed:`): rewrite from section (c) and (g). |
| `UDEffectFile.h` (1–74), `UDEffectFile.m` (1–274) | B | Ours. Rewrite the comments that name engine functions (about lines 92 and 100 of the `.m`). The message "This is never closed: …" is ours: keep it. |
| `UDEffectTemplate.h` (1–96) | B | Keep every declaration. Rewrite the comments (they name engine classes, functions, members and constants). |
| `UDEffectTemplate.m` (1–555) | C | Derived: 1–13 (header comment, the primitive limit), 68–95 (the primitive's init with its defaults), 188–553 (reading an effect with its incremental reuse, the number, vector and range readers, the flag tables and readers, the media and effect-list readers, the effect registration, reading a primitive and its value groups). Ours: 15–67 (the range helper, the primitive's storage and accessors), 96–186 (the template's storage, `problems` — effect problems and each group's, sorted stably —, `primitiveOfGroup:`, `print:at:`, `ignored:because:`, `templateOfTopLevel:dialect:files:`, `updateWithChangedGroups:`, `followEdit:`); the message strings in these lines are replaced by section (g)'s. |
| `UDEffectPrimitives.h` (1–163), `UDEffectPrimitives.m` (1–1145) | A | The play-time primitives, the random numbers, the helper. A private header (not in `UDEffects_HEADER_FILES`). Delete both. |
| `UDEffectSystem.h` (1–146) | B | Keep the protocols `UDEffectMedia`, `UDEffectScene`, `UDEffectWorld` and `UDEffectSystem`'s public API (list below). Rewrite all comments (they name engine functions). Lines 23–32 (`UDFxMaxTraceDistance`, `UDFxTrace`) and 136–142 (the "for its primitives" methods `addFxToScene:`, `addLightAt:…`, `add2DEffectX:…`, `trace:start:mins:maxs:end:`, `isSolidAt:`) are used only inside the library: keep, change or drop them as the new design needs. |
| `UDEffectSystem.m` (1–950) | A | The whole file. Delete. |
| `UDEffectFloor.h` (1–39) | B | Keep every declaration; rewrite the comment (it names engine files and functions). |
| `UDEffectFloor.m` (1–563) | C | Derived: 1–6 (header comment), 11–54 (the constants, the decal and fragment structures, the instance variables), 125–561 (clipping, mark fragments, the decal ring, fading, `clearDecals`, `decalCount`, adding decals and drawing them). Ours: 56–69 (`init`; adapt it to the new storage) and 71–123 (the floor's trace and `isSolidAt:`). |
| `GNUmakefile` | B | Keep; update the file lists, and add the step that compiles the data in (section i). |
| `Data/effects.json` | new | The data (section i). |

Outside the library, the effects rely on code that is also derived (listed
here; the renderer is handled separately, not by this rewrite):

| File | Lines | What |
|---|---|---|
| `Sources/Libraries/UDRenderer/UDQMath.h` | 1–293 (all) | The engine's vector and angle maths (`UDQ…`): the earlier UDEffects used it throughout. The new UDEffects should not depend on it (section e gives the maths it needs). |
| `Sources/Libraries/UDRenderer/UDShaderRenderer.h` | 19–80 | Mirrors of the engine's entity type, render flags, entity, poly vertex and view structures (`UDRefEntityType`, `UDRenderFx…`, `UDRefEntity`, `UDPolyVert`, `UDRefDef`). UDEffects hands these to its scene (section e); keep using them as they are until the renderer's own rewrite replaces them. |
| `Sources/Libraries/UDRenderer/UDShaderRenderer.m` | 1834–2540, 2541–about 2671 (likely the whole file) | The scene: draw surfaces and sorting, clearing, adding entities and polys, the sprite, oriented quad, line, cylinder, electricity (the bolt shapes), poly chain and entity surfaces, rendering a scene; the 2D pictures. |

`Sources/Quarry/EffectEditor/*` and `Sources/Quarry/Preview/UDEffectPreview.*`
are ours (no derived logic found). `docs/DESIGN.md` (lines 129, 135, 154)
describes UDEffects as "ported": update the wording when the rewrite lands.

The library depends on `UDIdLib`, `UDCommon`, `UDImages`, `UDDecls`,
`UDRenderer` (`UDShaderParser`, the structures above) and `UDConfigs`
(`UDConfigToken`, `UDConfigProblem`, `UDTextEdit`). Its public headers are
`UDGenericParser2.h`, `UDEffectDialect.h`, `UDEffectTemplate.h`,
`UDEffectFile.h`, `UDEffectSystem.h`, `UDEffectFloor.h`.

### The API to keep

Everything below is used by `Sources/Quarry` (the effect editor, the
preview), `Sources/Tools/udscript-lsp` (`UDEffectLanguageServer`,
`UDExtDataLanguageServer`), or the tests (`Tests/UDEffects`,
`Tests/Quarry/UDEffectEditorTests.m`, `Tests/LSPServerKit/UDEffectLanguageServerTests.m`,
`Tests/Extension/UQExtensionTests.m`). Keep each declaration as it is.

**`UDGPValue`** — a pair (a name and its value, or its list).
`name` (the name token), `values` (the value tokens: one for a plain pair,
one per line of a list), `open`/`close` (a list's `[` and `]` tokens, nil
for a plain pair), `topValue` (the first value's text, nil when there is
none), `isList` (more than one value), `isWrittenAsList` (written with
`[ ]`, whatever its count), `range` (name to last value or `]`),
`followEdit:`.

**`UDGPGroup`** — a group. `+topLevelOfText:complete:` reads a whole text
(section c) and gives the top-level group (no name, no braces), setting
`*complete` to whether the reading ended where the text says it ends (not
inside an unclosed group or list). `name`, `open`, `close` (tokens; nil at
top level, `close` nil when never closed), `parent`, `pairs` and
`subGroups` (each in reading order), `range`, `pairNamed:` (case ignored,
the first), `groupAtIndexPath:`, `indexPath`, `followEdit:`,
`removePair:`, `removeSubGroup:`, `insertBodyOfText:at:` (reads a text as a
group body and inserts its pairs and groups, their locations offset),
`groupHolding:` (the innermost group whose range holds a location).

**`UDGPPlace`** — `+placeAt:inText:`, `kind` (`UDGPPlaceName`,
`UDGPPlaceValue`, `UDGPPlaceListValue`, `UDGPPlaceComment`), `groups` (the
names of the groups the place is in, outermost first), `pairName`, `range`,
`text`. Ours, kept; it must agree with section (c)'s reading.

**`UDEffectDialect`** — one per game. `+singlePlayer`, `+multiplayer`,
`+allDialects` (single player first), `isMultiplayer`, `displayName`
("Single player", "Multiplayer"), the word lists `topLevelKeys`,
`primitiveTypes`, `primitiveKeys`, `primitiveGroups`, `groupKeys`, `flags`,
`spawnFlags`, `groupFlags`, `materialImpacts` (each the data's words the
game knows, in the data's order, aliases included as words of their own
whose `canonicalName` is the word they stand for), `+word:in:` (case
ignored), `wordsAt:`, `namesEffectsAt:`, `wordsOfGroup:`, `typeOfGroup:`,
`keysReadByType:`, `type:reads:`, `pairOfKey:inGroup:` (the pair of a key
under any of its names), `valueGroupNamed:inPrimitive:`,
`pathOfEffectNamed:` (section c), `readsCullRange` (SP yes),
`elasticityAppliesPhysics` (MP yes), `defaultElasticity` (SP 0, MP 0.1),
`maxFileLength` (MP 65535, SP 0 = no limit), `loadFailedFormat` (now the
format of E6, the same in both: `there is no effect file %@`; nothing
outside the library uses it, so it may also be dropped).

**`UDEffectWord`** — `name`, `canonicalName`, `summary`, `syntax`, `value`
(a type's enum value, a flag's bits), `placeholderValueInGroup:`,
`numberCountInGroup:`, `requiredNumberCountInGroup:`,
`numbersOfValue:inGroup:`, `valueOfNumbers:inGroup:` (ours, kept).

**`UDEffectPrimitiveType`** — `None` 0, `Particle` 1, `Line` 2, `Tail` 3,
`Cylinder` 4, `Emitter` 5, `Sound` 6, `Decal` 7, `OrientedParticle` 8,
`Electricity` 9, `FxRunner` 10, `Light` 11, `CameraShake` 12,
`ScreenFlash` 13. The flag constants `UDFx…` (data: `flags`,
`spawnFlags`, `groupFlags`, `bits`).

**`UDEffectFile`** (ours) — `+fileOfText:files:`, `text`, `topLevel`,
`isComplete`, `singlePlayer`, `multiplayer`, `templateOfDialect:`,
`problems`, the edits (`setValue:ofKey:inGroup:problem:`,
`setValues:ofKey:inGroup:problem:`, `removeKey:inGroup:`,
`addGroupNamed:toGroup:problem:`, `removeGroup:`, `duplicateGroup:`,
`insertText:at:inGroup:`), `+isValue:`, `groupAt:`, `pairAt:`.

**`UDEffectTemplate`** — `+templateOfTopLevel:dialect:files:` (reads the
effect as the dialect's game does, section d), `dialect`, `repeatDelay`,
`primitives` (at most 24), `problems`, `primitiveOfGroup:`,
`updateWithChangedGroups:` (section h), `followEdit:`.
**`UDEffectFiles`** protocol: `lengthOfEffectFileAtPath:` — the byte length
of an effect file the game would open, −1 when there is none.
**`UDPrimitiveTemplate`** — read-only: `type`, `group` (the group it was
read from), `name`, `spawnDelay`, `spawnCount`, `life`, `cullRange` (SP: the
distance squared; MP 0), `flags`, `spawnFlags`, `minX…maxZ`, `origin1X…Z`,
`origin2X…Z`, `radius`, `height`, `windModifier`, `rotation`,
`rotationDelta`, `angle1…3`, `angle1Delta…angle3Delta`, `velX…Z`,
`accelX…Z`, `gravity`, `density`, `variance`, `redStart…blueEnd`,
`rgbParm`, `alphaStart/End/Parm`, `sizeStart/End/Parm`,
`size2Start/End/Parm`, `lengthStart/End/Parm`, `elasticity`,
`materialImpact`, `shaders`, `models`, `sounds`, `media` (all three in the
order read), `impactFx`, `deathFx`, `emitterFx`, `playFx` (effect names as
written).

**`UDEffectSystem`** — `-initWithDialect:media:`, `dialect`, `media`,
`world`, `scene` (weak), `refdef` (the view), `nearCull`, `countScale`,
`resetWithSeed:`, `adjustTime:`, `time`, `playEffect:origin:forward:`,
`playEffect:origin:axis:`, `addScheduledEffects`, `activeCount`,
`scheduledCount`, `messages`; `effectNamed:` and `shaderNamed:` (the
media's, cached; unused outside, optional). Protocols:

- `UDEffectMedia`: `shaderNamed:` (nil: none), `effectAtPath:dialect:`
  (the template of an effect file, nil: none).
- `UDEffectScene`: `addRefEntity:model:`, `addPoly:verts:count:`,
  `addLightAt:radius:red:green:blue:`, `add2DPictureX:y:w:h:color:shader:`,
  `playSound:at:volume:radius:`, `shakeCameraAt:intensity:radius:time:`.
- `UDEffectWorld`: `traceFrom:to:mins:maxs:fraction:endpos:normal:startsolid:allsolid:`,
  `isSolidAt:`, `addDecal:origin:dir:orientation:red:green:blue:alpha:alphaFade:radius:temporary:`.

**`UDEffectFloor`** (a `UDEffectWorld`) — `-initWithHeight:extent:`,
`height`, `extent`, `markCount` (default 100), `time`, `clearDecals`,
`addDecalsTo:`, `decalCount`.

## (c) The text as the games read it

### Where the game finds an effect

An effect named in a file (`impactfx env/spark`) is opened at a path:

- SP: remove the name's extension (a `.` after the last `/`, and what
  follows it), then `effects/` + that + `.efx`. Always prefixed:
  `effects/env/fire` → `effects/effects/env/fire.efx`.
- MP: if the name has no `.` anywhere, append `.efx`; then prefix
  `effects/` unless the name's first seven bytes are exactly `effects`
  (case kept). `env/fire` → `effects/env/fire.efx`; `effects/env/fire` →
  `effects/env/fire.efx`.

`pathOfEffectNamed:` gives this path. The data's `paths` holds the folder
and extension.

### Tokens

The reader takes tokens in two modes, *name* and *value*. Before every token
it passes over blanks and comments:

- Blank: a byte from 0x01 to 0x20. Bytes 0x80–0xFF are word bytes (the
  games, reading with signed bytes, take them as blanks; no retail file has
  them outside comments).
- `//` passes to the end of the line; `/*` passes to after the next `*/`, or
  to the end of the text. Comments are recognised only here, where a token
  may start.
- A byte 0 or the end of the text: the token is empty.

Then:

- *Quoted* (both modes): a `"` starts it; its text is the bytes up to the
  next `"` (lines may be crossed; no escapes), or to the end of the text.
  Reading goes on right after the closing quote, so what follows it on the
  line is read as the next token. The token's range includes the quotes.
- *Name mode*, unquoted: the bytes up to the next blank (or the end).
  `{`, `}`, `[`, `]` are ordinary bytes in it.
- *Value mode*, unquoted: the bytes up to the first line break (0x0A or
  0x0D), `//`, `/*`, byte 0 or the end; then trailing bytes below 0x20 are
  dropped (spaces, 0x20, are kept: `glow ` keeps its blank; `{ ` is not
  `{`).
- A token of 1024 bytes or more (`limits.tokenBytes`) is read whole but
  taken as empty.

Each token kept is a `UDConfigToken` (its text and its byte range).

### Groups, pairs and lists

A group's body is read as a sequence of entries until it ends:

1. Read a name-mode token.
   - Empty: the body ends here. At top level that is the end of the text
     and the reading is complete; inside a group or list the reading is
     incomplete (`complete` NO): everything read so far is kept, the open
     groups are left without `close`.
   - `}` exactly: the group closes (its `close` token). At top level a `}`
     ends the reading there, complete; what follows is not read.
2. Otherwise it is an entry's name. Read a value-mode token (it may be on a
   following line: blanks and comments, line breaks included, come first).
   - `{` exactly: a subgroup named by the name; its body is read the same
     way (step 1); its `open` is that token.
   - `[` exactly: a list. Value-mode tokens are read, each a value, until
     one is exactly `]` (the list's `close`). An empty token in a list ends
     the reading, incomplete, the values so far kept.
   - Anything else (the empty token included, as at the end of the text):
     a pair with that one value. A name with only `}` on the next line takes
     `}` as its value (and the group stays open).

Pairs and subgroups go to `pairs` and `subGroups` in reading order. The
earlier implementation's results, which the tests fix: `"Particle\n{\n\tglow \n}"`
gives a pair whose value is `glow ` (with its blank); a value line `{ `
makes a pair, not a group; an unclosed group keeps the groups and pairs read
before its end.

## (d) What the games make of an effect

### The effect

- `repeatDelay`: only the top level's **first** pair counts, and only if its
  name is `repeatDelay` (case ignored): its top value read as a whole number
  (leading blanks, a sign, digits; 0 when none). Every other top-level pair
  is passed over without a word. Default 0.
- Each top-level subgroup whose name is a primitive type (case ignored;
  data `primitiveTypes`) is read as a primitive of that type, in order.
  Subgroups with any other name are passed over without a word.
- An effect holds at most 24 primitives (`limits.maxPrimitives`). A further
  one is still read (its problems kept, the effects it names looked up) and
  then left out, with E5 at its name.

### A primitive's defaults

| Value | Default |
|---|---|
| `name` | empty |
| `life` | 50 |
| `spawnCount` | 1 |
| `spawnDelay` | 0 |
| `radius`, `height` | 10 |
| `windModifier` | MP 1; SP 0 (single player has no such value) |
| `red/green/blue Start/End`, `alphaStart/End`, `sizeStart/End`, `size2Start/End`, `lengthStart/End` | 1 |
| every `…Parm` | 0 |
| `variance` | 1 |
| `density` | 10 |
| `elasticity` | MP 0.1, SP 0 |
| `cullRange`, `flags`, `spawnFlags`, `materialImpact` | 0 |
| every other range and number (origins, velocity, acceleration, gravity, angles and their deltas, rotation and its delta, min, max) | 0 |
| media and effect lists | empty |

Each range is `{v, v}`.

### Reading a primitive's pairs

Every pair of the primitive's group is read in order, its name compared,
case ignored, with the data's `primitiveKeys` (aliases included) of the
game. A key is read the same for every type: which keys a type then uses is
section (e)'s and `keysReadByType:`'s concern, not the reading's. A key
written twice is read twice, in order: the later value wins, flags and media
add up.

How a value is read (data: `primitiveKeys[].read`):

- **`range`** (count, life, delay, bounce/intensity, gravity, density,
  variance, radius, height, wind, rotation, rotationDelta): the top value is
  scanned for up to two numbers, each as C's `%f` conversion reads one
  (leading blanks; a sign; digits with an optional point and exponent; also
  `inf`, `nan`, hex floats), the second after blanks; scanning stops at the
  first thing that is not a number.
  - No top value (a list with no lines): ignored, E12.
  - The value empty (or only blanks): the game's two numbers are left
    undefined; here both become 0, E13.
  - No number at the start: ignored, E10.
  - One number `a`: `{a, a}`. Two `a b`: `{a, b}` (not reordered). More are
    not read.
- **`vector`** (origin, origin2, velocity/vel, acceleration/accel,
  angle/angles, angleDelta): up to six numbers scanned as above. Three:
  each axis `{a, a}`; six: x `{a1, b1}`, y `{a2, b2}`, z `{a3, b3}` where
  `a` are the first three, `b` the last three. Any other count (an empty
  value included): ignored, E11 (E12 for no top value). The three axes map
  to `…X`, `…Y`, `…Z`; angles to `angle1` (pitch), `angle2` (yaw),
  `angle3` (roll).
- **`box`** (min, max): read as a vector into a single corner: three
  numbers set it, six set it to the **last** three. On success the flags
  `useBBox` and `usePhysics` are set. Otherwise as a vector.
- **`int`** (cullrange): SP: the top value as a whole number (as
  repeatDelay), stored squared. MP: known, nothing read, no problem.
- **`flags`** (flags/flag into `flags`; spawnFlags/spawnFlag into
  `spawnFlags`): the top value split into blank-separated words; at most the
  first 7 (`limits.maxFlags`) are read, E16 at the 8th if there are more.
  Each word is compared, case ignored, with the game's names of that list;
  each known one ORs its bits into the primitive's flags at once. An unknown
  word: E15 when the other game knows it, else E14, at the word; the known
  words are taken all the same.
- **`media`** (shaders/shader, models/model, sounds/sound): written as a
  list, every line is a name; else the top value is the one name. No name
  at all: E4 (at the key). The names are appended to the key's own list and,
  in the same order, to `media`. models: on at least one name, the flag
  `useModel` is set.
- **`effects`** (impactfx, deathfx, emitfx, playfx): the names as for
  media, appended to the key's list (`impactFx`, `deathFx`, `emitterFx`,
  `playFx`) one by one as each is found. Each is looked up at its path (the
  dialect's, above) through `UDEffectFiles`:
  - −1: E6 (at the name's token), then E8 at the same token, and the list
    stops there: no later name is read, and the key's flags are not set.
  - 0 (an empty file): E7, then E8, and the list stops.
  - MP only, a length of 65535 or more (`limits.mpMaxFileBytes`): the game
    fails without a word; here E9, then E8, and the list stops.
  - With no `UDEffectFiles` at all, every name is found.
  - A path already found in this reading is found again without asking.
  - When every name is found: impactfx sets `impactFx` and `usePhysics`,
    deathfx `deathFx`, emitfx `emitFx`; playfx sets nothing.
  - No name at all: E4.
  (Our current SP source reference continues past a missing file and sets
  the flags when any is found; the retail game's reading and the earlier
  implementation stop as above for both games. Keep stopping.)
- **`elasticity`** (bounce, intensity): a range into `elasticity`; MP: on
  success also sets `usePhysics`.
- **`wind`**: MP: a range into `windModifier`. SP does not know the key: E1.
- **`materialImpact`**: MP: the top value compared, case ignored, with the
  names of `materialImpacts` (`shellsound` → 1); anything else sets 0 and
  E18. SP does not know the key: E1.
- **`name`**: the top value (empty when none).
- A key the game does not know (including `wind` and `materialImpact` in
  SP): E1 at the key, nothing read.

### Reading a primitive's value groups

Every subgroup of the primitive's group is compared, case ignored, with the
data's `valueGroups` (rgb; alpha; size, width; size2, width2; length,
height). Another name: E2 at the group's name. A subgroup of a value group
is passed over without a word. In a value group each pair is compared, case
ignored, with `groupKeys`:

- `start`, `end`: rgb: a vector (three or six numbers) into
  `red/green/blue Start` or `…End` (the three channels as x, y, z); the
  others: a range into `…Start`/`…End`.
- `parm`, `parms`: a range into `…Parm`.
- `flags`, `flag`: the top value's words, at most 4 (`limits.maxGroupFlags`;
  E16 at the 5th), compared, case ignored, with `groupFlags` (linear 1,
  random 2, nonlinear 4, wave 8, clamp 12). Unknown words: E14 at each (no
  word is the other game's). The known words' bits are ORed together, and:
  - SP: if any word was unknown, none is taken (E17 at the key).
  - MP: if fewer than four words were written, the known words are taken
    whatever the unknown ones; with four words and any unknown, none is
    taken (E17 at the key).
  - Taken bits are shifted by the group's shift (alpha 0, rgb 4, size 8,
    length 12, size2 16) and ORed into the primitive's `flags`.
- Another key: E3 at the key.

Note: size2's shift puts its group flags on bits 16–19, which are also the
primitive flags `paperPhysics`/`localizedFlash`/`playerView` (0x10000),
`ghoul2Trace` (0x20000) and `ghoul2Decals` (0x40000). The games share these
bits; so does this implementation (a size2 `linear` reads as `playerView`
to a particle). The electricity flags taper, branch and grow are the bits of
`useModel`, `usePhysics` and `useBBox` (section e).

### Which keys each type uses

`keysReadByType:` (ours, kept) answers which keys and value groups the play
code uses for a type, for the editor and the language server. The data's
`keysReadByType` lists the same rules: every type: name, count, delay,
origin, radius, height, flags, spawnFlags (+ cullrange in SP); life unless
sound, fxrunner or decal; the moving types (particle, orientedparticle,
tail, emitter): velocity, acceleration, gravity, min, max, bounce, deathfx,
impactfx (+ wind, materialImpact in MP); line and electricity: origin2,
impactfx; electricity: bounce; particle and orientedparticle: rotation,
rotationDelta; decal: rotation; emitter: angle, angleDelta, density,
variance, emitfx, models; sound: sounds; fxrunner: playfx; cameraShake:
intensity; shaders unless sound, fxrunner, cameraShake, emitter, light; rgb
unless sound, fxrunner, cameraShake; size unless those three (and, in SP,
flash); alpha where size is and not light; cylinder: size2; cylinder and
tail: length. Each key once, in this order (a test fixes sound's list as
name, count, delay, origin, radius, height, flags, spawnFlags, sounds).

## (e) How an effect plays

### Time and random numbers

- The system's clock: `time` (ms), `frameTime` (ms since the last
  adjustment), `realTime` (seconds). `adjustTime: t`: if `t ≤ time`,
  `frameTime = 0` (paused); else `frameTime = t − time`, `realTime =
  frameTime/1000`, and `time = t`.
- `resetWithSeed: s`: everything playing and scheduled is dropped (no
  death effects), the 2D pictures and messages too, the clock to 0, the
  random state to `s`. `init` uses the seed 0x89abcdef.
- Random numbers come from one 32-bit state `h`, advanced as
  `h ← (h·214013 + 2531011) mod 2³²`, then `r = h >> 17` (0…32767):
  - `rand(a, b) = r·(b − a)/32768 + a` (one step);
  - `irand(a, b) = ((r·(b − a + 1)) >> 15) + a` (one step, integers).
  A frame played again from the same seed and the same calls is the same
  frame; the tests rely on it. `Pick(r)` uses no step when `r.min == r.max`.
- A handle is picked from a list of `n`: `irand(0, n − 1)`; none (`n = 0`)
  gives nil and uses no step.
- `round(x) = ⌊x + 0.5⌋`.

### The view and the defaults

`refdef` at init: 640×480, `fovX` 90, `fovY` 73.74, `vieworg` (128, 0, 0),
`viewaxis` forward (−1, 0, 0), left (0, −1, 0), up (0, 0, 1). `nearCull`
16 (compared with a squared distance), `countScale` 1. `messages` keeps
the last 200 (`limits.maxMessages`), oldest dropped.

### Axes

An effect plays at an origin `O` with axes `F` (forward), `R` (right), `U`
(up).

- From a forward `f` alone (`playEffect:origin:forward:`): `F = f`;
  `R = norm(p − (p·f)f)` where `p = (f.z, −f.x, f.y)`; `U = R × F`. (Facing
  up, (0, 0, 1), gives `R = (1, 0, 0)`, `U = (0, −1, 0)`.)
- *Perpendicular of `v`*: the world axis (x, y or z) on which `|v|` has the
  smallest component (the first of equals, starting x; components ≥ 1 never
  win), made perpendicular to `v` and normalised.
- *Rotate `p` about unit axis `a` by `θ` degrees*: right-handed (Rodrigues).
- *Angles to axes* (pitch `p`, yaw `y`, roll `r`, degrees): forward
  `(cos p cos y, cos p sin y, −sin p)`; left
  `(sin r sin p cos y − cos r sin y, sin r sin p sin y + cos r cos y, sin r cos p)`;
  up `(cos r sin p cos y + sin r sin y, cos r sin p sin y − sin r cos y, cos r cos p)`.
- *Vector to angles* `v`: yaw = `atan2(v.y, v.x)` in degrees, +360 when
  negative (0 when `v.x = v.y = 0`); pitch = −(`atan2(v.z, √(v.x²+v.y²))` in
  degrees, +360 when negative), and when `v.x = v.y = 0` pitch is −90 for
  `v.z > 0`, −270 otherwise; roll 0.

### Playing: scheduling

`playEffect:` with nil: S1, nothing else. Otherwise for each primitive in
order:

1. SP-read templates carry `cullRange`: if it is not 0 and
   `|O − vieworg|² > cullRange`, the primitive is passed over.
2. `count`: with `s = min(countScale, 1)`, `count = round(Pick(spawnCount)·s)`
   if `|spawnCount.max − spawnCount.min| > 1`, else
   `round(Pick(spawnCount))`; if `spawnCount.min ≥ 1` and `count < 1`, 1.
3. For `k = 0 … count−1`, a delay: with `evenDistribution`,
   `⌊k·|delay.max − delay.min|/count⌋`, else `⌊Pick(spawnDelay)⌋`
   (truncated toward zero). A delay below 1 makes the primitive now, `late`
   = −delay ms; otherwise it is scheduled for `time + delay` with `O` and the
   axes. Scheduled items are kept newest first.

`addScheduledEffects` (a frame): first every scheduled item due
(`start ≤ time`) is made, in list order, with `late = time − start`; items
scheduled while doing so (an fxrunner's) are put in front and wait for a
later frame; then every live primitive is updated (below), in slot order;
then the frame's 2D pictures are handed to the scene and cleared.
`scheduledCount` counts the waiting items, `activeCount` the live
primitives.

### Making a primitive

Values picked once, in this order (the random steps matter for the tests'
repeatability):

1. `randrotaroundfwd`: `R` rotated about `F` by `rand(0, 360)`; `U = F × R`
   (for this primitive).
2. Origin: `o = Pick(origin1X)·F + Pick(origin1Y)·R + Pick(origin1Z)·U`,
   or with `cheapOrgCalc` (MP also `relative`) in world axes
   `(Pick(X), Pick(Y), Pick(Z))`; then `+ O` (MP: not with `relative`).
3. `orgOnSphere`: `x = rand(0, 360)°`, `y = rand(0, 180)°`, `w =
   Pick(radius)`, `h = Pick(height)`; offset `s = (sin x·w·sin y, cos x·w·sin y,
   cos y·h)` in world axes; `o += s`. With `axisFromSphere` too: `F =
   norm(s)`, `R`, `U` as from a forward alone.
4. `orgOnCylinder` (not with orgOnSphere): `p = Pick(radius)·R +
   rand(−1, 1)·0.5·Pick(height)·F`, rotated about `F` by `rand(0, 360)`;
   `o += p`. With `axisFromSphere`: `F = norm(p)`; `U = (0, 0, 1)`, or
   `(0, 1, 0)` when `F.z = 1`; `R = U × F` (not normalised); `U = F × R`.
5. Moving types (particle, orientedparticle, tail, emitter): velocity `v =
   Pick(velX)·F + Pick(velY)·R + Pick(velZ)·U` (world axes with
   `absoluteVel`); acceleration `a` likewise (`absoluteAccel`); then
   `a.z += Pick(gravity)`. If `late > 0`, with `t = late/1000`:
   `v += a·t`, then `o += (t + t²/2)·v` (sic: the already-advanced
   velocity).
6. Line and electricity: the other end `o2`. With `org2fromTrace`: a trace
   from `o` to `o + 16384·F` (`limits.traceDistance`); with `org2isOffset`
   the end is offset first by origin2 picked in the axes (world with
   `cheapOrg2Calc`); `o2` is where it stops; with `traceImpactFx`, an
   impactfx (picked) is played there facing the trace's normal. Without it:
   `o2` = origin2 picked in the axes (world with `cheapOrg2Calc`) `+ O`.
7. Colour: with `rgbComponentInterpolation`, one `u = rand(0, 1)` gives
   start `= redStart.min + u·(max−min)` for each channel and one more for
   the ends; else each of the six channels is `Pick`ed alone.
8. `life`: `killTime = ⌊Pick(life)⌋` (ms). The primitive's `t0 = time`
   (start), `t1 = time + killTime` (end). With `setShaderTime`, the entity's
   `shaderTime = t0/1000`.
9. The group parms, converted per group from its flags (bits of the group
   in `flags`): wave: `P = Pick(parm)·π·0.001` (π as 3.14159); nonlinear or
   clamp: `P = Pick(parm)·0.01·killTime + t0` (a percentage of the life, as
   an absolute time); otherwise `P = Pick(parm)`. Starts and ends:
   `Pick(start)`, `Pick(end)`.
10. Type-specific values (below); media picked with a handle pick.

Paused (`frameTime < 1`): particles, oriented particles, lines,
electricity, tails, cylinders, emitters, lights and flashes are not made
(the picks of steps 1–7 are still taken); decals, sounds, fxrunners and
camera shakes always are.

A made primitive takes a slot: there are 1800 (`limits.maxEffects`); the
last slot freed is used if free, else the first free slot; when none is
free, S2 is said and slot 0's primitive ends (its death effects included)
and that slot is taken.

### Updating, dying

Each frame, for each live primitive in slot order:

- if `time > t1`: it dies — `impactKills` is cleared from it first, so a
  death effect plays —, its slot is freed;
- else it is updated (per type, below); if the update says so, it dies, its
  slot freed.

Dying: a particle-like primitive (particle, oriented particle, tail,
emitter) with `deathFx` and without `impactKills` plays a deathfx (picked)
at its origin, facing `norm(rand(−1,1), rand(−1,1), rand(−1,1))`.

### Interpolation over the life

For a group with start `s`, end `e`, its parm `P` and its bits `g`, at
`time = t`:

- `b = 1`; with `linear`: `b = 1 − (t − t0)/(t1 − t0)`.
- `nonlinear` (or clamp): `q = 1` while `t ≤ P` (nonlinear), else
  `q = 1 − (t − P)/(t1 − P)`. clamp: `q = (P − t)/(P − t0)` while `t < P`,
  else 0. With linear too, `b = (b + q)/2`, else `b = q`.
- `wave`: `b = b·cos((t − t0)·P)`.
- `random` (size, size2, length, rgb): `b = rand(0, b)`.
- value `= s·b + e·(1 − b)`.

(If `t1 = t0` the divisions are by zero; then take `b = 1`: the start
value.) Alpha: computed the same without `random`, then clamped to [0, 1],
then with `random` `rand(0, v)`; its byte `A = ⌊clamp(v·255, 0, 255)⌋`.
Colour bytes `C = ⌊clamp(c·255, 0, 255)⌋` each. With `useAlpha` the
entity's alpha byte is `A`; without it each colour byte becomes
`(C·A) >> 8` and the alpha byte stays 0.

Rotation (particles, oriented particles): each update
`rotation += frameTime·0.01·rotationDelta`, then
`rotationDelta *= 1 − frameTime·0.0007`.

### Motion and collision (particle, oriented particle, tail, emitter)

With `dt = frameTime/1000`: `v += a·dt`; `p' = o + v·dt`.

MP (and an SP template played with `playerView`, which never collides):
collides only with `usePhysics` **and** `expensivePhysics`, not with
`playerView`. A trace from `o` to `p'` (a box with `useBBox`: min, max):

- starts or is all in solid: `v = a = 0`; with ghoul2Collision's bits and
  `impactFx`, an impactfx (picked) at the end facing (0, 1, 0), and
  `usePhysics` and `impactFx` are cleared; it stays.
- `fraction < 1`: with `impactFx`, an impactfx (picked) plays at `endpos`
  facing the plane normal `n`; with `impactKills` it dies now; else
  `v += a·dt·fraction`, `v −= 2(v·n)n`, `v *= elasticity`, the elasticity
  halves, and if `|v|² < 100`: `v = a = 0`, `usePhysics` and `impactFx`
  cleared; `o = endpos + n`.
- otherwise `o = p'`.
With `playerView`, an origin outside `[0, 639] × [0, 479]` dies.

SP (an SP template, not `playerView`): with `usePhysics`, it collides when
`expensivePhysics` is set **or** the world says `p'` is solid; then as above
with these differences: the elasticity does not halve; it stops (`v = a =
0`, flags cleared) when `n.z > 0` and `v.z < 4`; `o = endpos` (not
`+ n`). Without a world the trace goes all the way.

`materialImpact` (MP) plays nothing here (the floor has no surfaces to sound).

### Culling

For a sprite-like primitive at `o`, with `d = o − vieworg`: culled when
`d·forward < 0` (behind); without `depthHack`, also when `|d|² < nearCull`.
`playerView` particles are never culled. Oriented particles: only behind.
Lines and electricity: when both ends are behind. Cylinders, emitters,
lights: never.

### Each type

The scene gets `UDRefEntity`s (`addRefEntity:model:`) with: `reType`,
`renderfx` (`UDRenderFxDepthHack` with `depthHack`), `origin`, `oldorigin`,
`axis`, `customShader` (the picked shader), `shaderRGBA` (bytes as above),
`radius`, `rotation`, `shaderTexCoord`, `shaderTime`, `frame`.

- **Particle** (sprite): made with radius 0; MP `playerView`: its origin's
  x, y become `irand(0, 639)`, `irand(0, 479)`. Update: dies if `t0 > t`
  or (MP) `relative`; moves when `t0 < t` (may die); unless culled: radius
  = size, colour, alpha, rotation; drawn as a sprite (with `playerView`, a
  2D picture of width and height = radius at the origin's x, y instead).
- **Oriented particle**: as a particle, drawn as an oriented quad whose
  `axis[0]` is the made `F` and the other two from it (as from a forward
  alone); no radius reset at making.
- **Line**: from `o` to `o2`, `reType` line, radius = size, texcoord (1, 1);
  no motion, no death effect; dies if `t0 > t` or (MP) `relative`; size,
  colour, alpha each frame.
- **Electricity**: a line whose `reType` is electricity; at making
  `frame = ⌊rand(0, 1)·1265536⌋`, `axis[0][2] = time + killTime`, renderfx
  forked (the `usePhysics` bit), tapered (`useModel`), grow (`useBBox`);
  drawn with `axis[0][0] =` its chaos (`Pick(elasticity)` at making),
  `axis[0][1] = killTime`.
- **Tail**: each update keeps `o` as the old origin, moves, then size,
  length, colour, alpha; drawn as a line from `o` to
  `o + length·norm(old − o)`.
- **Cylinder**: `axis[0] = F` (the others from it), `oldorigin = o +
  length·axis[0]`, radius = size, rotation = size2. With `org2fromTrace`,
  each frame the length is the distance a trace along `axis[0]` (up to
  16384) goes. Never culled, no motion.
- **Emitter**: a model entity (model = a picked name of `media`), never
  culled. At making: angles `= (Pick(angle1), Pick(angle2), Pick(angle3)) +
  vector-to-angles(F)`, angle deltas picked. Update: dies if `t0 > t`;
  keeps the old origin and velocity; dies (MP) with `relative`; moves when
  `t0 < t`; if it did not move (exactly), `angleDelta *= 0.7`. MP
  `paperPhysics`: `sc = min(20/frameTime, 1)`; if it moved, `v *=
  (0.8·sc + 0.2)·0.92` and `v += (1.5 − sc)·4·(axis0 + axis1)`; pitch and
  roll `*= 0.97·(0.4·sc + 0.6)`; `angleDelta *= 0.96·(0.1·sc + 0.9)`. Then
  `angles += frameTime·0.01·angleDelta`, the axes from the angles, size;
  drawn (with `useModel`, the axes scaled by the radius). With `emitFx`:
  `step = (Pick(density) + rand(−variance, variance))²`; from the last
  emission time to now in 12 ms steps (`limits.emitterStepMs`), each step
  `v' = v_old + a·d/1000` (d the ms since the last emission),
  `p = o_old + (t + t²/2)·v'` (`t = d/1000`); when `|p − o_old|² ≥ step`, an
  emitfx (picked) plays at `p` with the entity's axes, the old origin and
  velocity become `p`, `v'`, and `d` restarts.
- **Light**: never culled; each frame radius = size, the colour's raw floats
  (interpolated, not bytes), `addLightAt:radius:red:green:blue:`.
- **Flash** (`ScreenFlash`): made only when its shader is found. A
  modifier: `dis = |o − vieworg|`, `m = F·viewforward`; 0 if `dis > 900` or
  (`m < 0.5` and `dis > 100`); else, if `m < 0.5`, `m += 1.1`; then
  `m *= 1 − dis²/900²`. Starts and ends of the colour are multiplied by
  `m`. MP `localizedFlash`: its place on the screen is `x = 320 +
  (320/z)(90/fovX)·(d·right)`, `y = 240 − (240/z)(90/fovY)·(d·up)` with
  `z = d·forward` (none for `z < 0.01`), and its size factor is `1 −
  dis²/900²` when `100 < dis < 900`, else 1. Update (no `t0` check): moves,
  size × factor, colour, alpha; drawn as a 2D picture (localized) or a
  sprite at `vieworg + 12·viewforward`, radius `12·tan(fovX/2)`.
- **Decal**: at making only: `world addDecal:` with the picked shader, `o`,
  dir `F`, orientation `Pick(rotation)`, colour starts, alpha
  `Pick(alphaStart)`, alpha fade yes, radius `Pick(sizeStart)`, not
  temporary.
- **Sound**: at making only: `scene playSound:` a picked name of `media`
  at `o`, volume −1, radius −1.
- **FxRunner**: at making only: plays `effectNamed:` of a picked `playFx`
  name at `o` with the made axes (a missing effect: S1).
- **CameraShake**: at making only: `shakeCameraAt: o intensity:
  Pick(elasticity) radius: ⌊Pick(radius)⌋ time: killTime`.

2D pictures: at most 64 a frame (`limits.max2DPictures`); a picture's width
and height are multiplied by 10 (`limits.picture2DScale`) and it is drawn
centred: `add2DPictureX: x − w/2 y: y − h/2 w: w h: h`.

`effectNamed:` caches by the path's name without its extension, lowered;
`shaderNamed:` by the name without extension, lowered. With no scene,
nothing is drawn or heard, but everything still updates.

### The floor (`UDEffectFloor`)

A plane at `z = height` over the square `|x|, |y| ≤ extent`.

- Trace (ours, kept): a segment that crosses the plane from above inside
  the square stops 0.125 units short of it, normal (0, 0, 1); a start below
  the plane inside the square is solid. `isSolidAt:` is a point below it,
  inside.
- A decal of radius `r` at `o`, direction `dir`, orientation `θ`: `a0 =
  norm(dir)`, `a1` = the perpendicular of `a0`, `a2` = `a1` rotated about
  `a0` by `θ`, `a1 = a0 × a2`. Its square's corners `o ± r·a1 ± r·a2`
  (order: `−a1−a2`, `−a1+a2`, `+a1+a2`, `+a1−a2`); projection `p =
  −20·dir`. The floor takes it only when `dir·(0,0,1) ≥ 0.5` and the box of
  the corners, the corners + `p` and the corners + `20·dir` reaches the
  plane. The floor is two triangles, `(−e,−e),(e,−e),(e,e)` and
  `(−e,−e),(e,e),(−e,e)` at the floor's height; each is clipped by the four
  planes through the square's edges along `p` (normal `norm((Pᵢ₊₁ − Pᵢ) ×
  (−p))`, kept in front, ε 0.5) and by the depth window `(x − P0)·dir ∈
  (−20, 32)`. Each non-empty piece is a fragment (at most 128 fragments,
  384 points; at most 10 points kept per piece). A vertex's texture
  coordinates: `s = 0.5 + (x − o)·a1/(2r)`, `t = 0.5 + (x − o)·a2/(2r)`;
  its colour bytes the rgba × 255.
- `r ≤ 0` or `markCount ≤ 0`: nothing. Decals are kept in a ring of
  `min(markCount, 500)`; a new one overwriting a live one of an older time
  moves every decal of that time to fading, with its time set to now.
  Fading decals' alpha is `255·(1 − age/1000)`, and they go after 1000 ms.
  Changing `markCount` clears all. `decalCount` = kept + fading.
  `addDecalsTo:` adds each decal's fragments as polys.

## (f) What the tests assert

The tests fix the behaviour above; the implementer has them. In short:

- `UDEffectFileTests`: groups and pairs as section (c) (values with their
  trailing blanks, `{ ` not a brace, an unclosed group's earlier content kept
  and `primitives[1].life.min == 20`, the last problem starting "This is
  never closed"); a tail's values, defaults and flags (`useAlpha |
  depthHack | nonlinear<<rgb | wave<<length | useModel`, spawn flags
  `orgOnSphere | axisFromSphere`, models); the two games' differences
  (wind 0.5 MP / 0 SP, MP bounce sets physics, SP cullRange 160000, MP
  materialImpact 1, SP lessAttenuation); the problem list of a faulty file
  with its locations (at the key `lifetime`, the value `many`, the word
  `bouncy`); SP sizeStart 1 and flags 0 there; effect lists (emitterFx
  `[env/spark]`, impactFx `[env/spark]` up to the missing one, `emitFx` set,
  `impactFx` not); the paths of section (c); repeatDelay from the first pair
  only; 25 lights make 24 and one problem; `groupAt:`, `pairAt:`,
  `UDGPPlace`; `wordsAt:`, `namesEffectsAt:`, `wordsOfGroup:` (top level:
  `[repeatDelay]`), placeholders (`0 0 0`, `0`, empty; rgb `1 1 1`, alpha
  start `1`, `0`), `keysReadByType:`, aliases, number counts (life 2/1,
  origin 6/3, min 3, angle 6, cullrange 1, repeatDelay 1, non-numbers 0, rgb
  start 6/3, alpha start 2); the edits.
- `UDEffectSystemTests` (frames every 16 ms, played at 16 facing up): three
  particles alive at 496 and gone at 528, a sprite at z 32 of radius 4 with
  its shader; a delayed primitive made at 116; the same seed, the same
  frames; SP ball rests on the floor (0…8), MP usePhysics alone falls
  through, MP expensivePhysics rests; an impact's sound
  `sound/test/tick.wav 0 0 0` and the impactfx path asked at reading; a
  runner's hum heard at once, and a message for `test/none`; a decal count
  of 2 staying 2 after 2000 ms, 2 polys, none off the floor; an emitter's
  activeCount above 2; light `100 1 0.5 0`, shake `2 300 400`, a sound
  once; no scene: nothing heard; the renderer's scene.
- `UDEffectsRetailTests` (with a retail install): over 350 effects, over
  1000 primitives, the same primitive count in both games.
- `UDEffectLanguageServerTests`: completion, the documentation of `wind`
  ending in "Multiplayer only." (added by the server from the word's games),
  details `<min> [max]`, hover `repeatDelay <milliseconds>`, `flags <flag>
  …`, `usePhysics`'s summary containing "Moves and collides", an effect
  name's hover and definition, diagnostics at line 16 character 2.
- `UDEffectEditorTests`: 17 + 15 + 25 + 1 flag buttons (both games' words: flags, spawn
  flags, 5 group flags × 5 groups, material impacts), the keys each type
  shows, `wind`/`cullrange` per game, `relative`/`lessAttenuation` enabled
  per game, the summaries shown are the words' `summary`, the preview (9
  active at 200 ms: eight sparks and the light; a sound at 100 ms; the light
  out at 700; repeatable pictures per seed; 21 active at 200 in another
  file).

### Tests that assert the games' wordings (to update with section g)

The expected message lists of these tests are the earlier wordings; replace
them with section (g)'s (locations and order stay as the tests have them):

| Test | Expected now |
|---|---|
| `UDEffectFileTests testTheTwoGamesDiffer` | "Single player: unknown primitive key 'wind'", "Single player: unknown primitive key 'materialImpact'", "Multiplayer: spawnFlags: only single player knows 'lessAttenuation'" (three messages) |
| `UDEffectFileTests testWhatTheGamePrintsIsAProblemWhereItIs` | E1 `lifetime`; E10 `life`/`many`; E11 `velocity`/`1 2`; E4 `shaders`; E2 `glow`; E3 `begin`/`size`; E17 `flags`, now single player's only, so marked "Single player: " (multiplayer takes `linear` of the two words); E14 `flags`/`bouncy`. Eight messages in this order. |
| `UDEffectFileTests testTheEffectsItNamesMustBeThere` | E6 for `effects/env/none.efx` (one, unmarked), E8 for `impactfx`, E7 for `effects/env/empty.efx` (one, unmarked), E8 for `deathfx`: four messages. |
| `UDEffectFileTests testOnlyTheFirstPairIsARepeatDelayAndAnEffectHoldsTwentyFour` | E5 |
| `UDEffectSystemTests testARunnerPlaysItsEffectAndAMissingOneIsSaid` | S1 |
| `UDEffectLanguageServerTests testAnEffectsNameGoesToItsFileAndAMissingOneIsAProblem` | E6 once, unmarked: "there is no effect file effects/env/ash.efx" (it asserted one message per game) |

## (g) Messages

Problems (warnings) of a template. KEY, NAME, VALUE, WORD, PATH, GROUP as
written in the file (GROUP: the value group's canonical name, `rgb`,
`alpha`, `size`, `size2`, `length`; KEY as written). Both games use one
wording, so `UDConfigProblem`'s merge makes one problem of the same message
at the same location (and marks the others "Single player: " or
"Multiplayer: ").

| ID | When | Message | Where |
|---|---|---|---|
| E1 | an unknown primitive key | `unknown primitive key 'KEY'` | the key |
| E2 | an unknown value group | `unknown value group 'NAME' in a primitive` | the group's name |
| E3 | an unknown key in a value group | `unknown key 'KEY' in a GROUP group` | the key |
| E4 | a media or effect key with no name | `KEY lists nothing` | the key |
| E5 | a primitive past the 24th | `only the first 24 primitives are made; this one is left out` | the group's name |
| E6 | an effect name with no file | `there is no effect file PATH` | the name's token |
| E7 | an effect file of 0 bytes | `the effect file PATH is empty` | the name's token |
| E8 | after E6, E7 or E9 | impactfx, deathfx, emitfx: `KEY stops at this missing effect: the effects after it are not read and its flags are not set`; playfx: `KEY stops at this missing effect: the effects after it are not read` | the name's token |
| E9 | MP: an effect file of 65535 bytes or more | `multiplayer cannot load PATH: an effect file must be under 65535 bytes` | the name's token |
| E10 | a number key whose value starts with no number | `KEY: 'VALUE' is not a number, so the game keeps what it had` | the first value token |
| E11 | a vector key without three or six numbers | `KEY: 'VALUE' must be three numbers or six, so the game keeps what it had` | the first value token |
| E12 | a number or vector key with no value at all (an empty list) | `KEY has no value, so the game keeps what it had` | the key |
| E13 | a number key with an empty value | `KEY has an empty value: the game reads whatever its memory held (taken here as 0)` | the key |
| E14 | an unknown flag | `KEY: 'WORD' is not one of its flags` | the word |
| E15 | a flag only the other game knows | `KEY: only GAME knows 'WORD'` (GAME: `single player`, `multiplayer`) | the word |
| E16 | more flags than the game reads | `KEY: only its first N flags are read` (N: 7, or 4 in a value group) | the first word not read |
| E17 | a value group's flags dropped | `KEY: an unknown flag makes the game drop all of this group's flags` | the key |
| E18 | MP: an unknown material impact | `materialImpact: 'VALUE' is not a material impact (only shellsound)` | the value |
| — | (ours, `UDEffectFile`) an unclosed group | `This is never closed: the game reads what comes before it, and nothing from here on.` | as today |

Messages of the system (`messages`, plain strings):

| ID | When | Message |
|---|---|---|
| S1 | `playEffect:` with nil (an fxrunner's missing effect too) | `an effect that could not be loaded was played` |
| S2 | no free slot | `more than 1800 effects at once: the oldest slot's effect is ended` |

## (h) What the kept code relies on

- **Groups and tokens.** `UDEffectFile`, `UDGPPlace`, the dialect's place
  helpers, the editor and the language server use `UDGPGroup`'s and
  `UDGPValue`'s tokens and ranges: a quoted token's range includes its
  quotes; a group's range runs from its name to its `}` (to its last entry
  when unclosed); a pair's from its name to its last value or `]`. The
  kept `shiftBy:`, `followEdit:`, `removePair:`, `insertBodyOfText:at:`
  work on the stored tokens: the new reader must fill `name`, `values`,
  `open`, `close`, `pairs`, `subGroups`, `parent` as before.
  `insertBodyOfText:at:` reads a text as a group's body (as `-parse:` did);
  the new reader must offer that: "read a body from this text into this
  group".
- **Complete.** `topLevelOfText:complete:` (ours) calls the reading and sets
  `complete`; `UDEffectFile` reports the unclosed group from it.
- **Incremental reading.** `UDEffectFile`'s edits call
  `updateWithChangedGroups:` on both templates with the groups an edit
  touched: `repeatDelay` is read again; the primitive list is rebuilt from
  the top level's subgroups in order; a group not in the changed list that
  was a primitive keeps its `UDPrimitiveTemplate` object and its problems;
  the others are read again (their effect names looked up again); E5 is
  worked out again. Problems are kept per group so this works; the effect's
  own (E5) apart. `followEdit:` moves every kept problem.
- **Problems.** `problems` is the effect's and every group's, sorted by
  location, stably (ours). `UDEffectFile.problems` merges the two templates'
  with `+[UDConfigProblem problemsOfSinglePlayer:multiplayer:]`.
- **Primitive templates by group.** The editor finds a primitive by its
  group (`primitiveOfGroup:`), shows `media`, the effect lists and every
  value; the preview plays templates through `UDEffectSystem` with a
  `UDEffectFloor` and reads `activeCount`, `messages`.
- **The dialect's words** come from the data in the data's order; the editor
  makes one button per flag word in that order (17 + 15 + 25 + 1, both games' words, those of the other game disabled);
  `wordsOfGroup:` and `keysReadByType:` (ours) use the type names' values
  and the key names; `UDEffectWord.value` of a type is its
  `UDEffectPrimitiveType`, of a flag its bits (ghoul2Collision: 0x02820000).
  Summaries are the data's `description`; syntax the data's `syntax`
  (exactly as given: the language server and the tests show them).
- **Paths.** `UDExtDataLanguageServer` and `UDEffectLanguageServer` use
  `pathOfEffectNamed:`.
- **Determinism.** The preview and the tests replay frames from a seed:
  every random choice must come from the system's own sequence, in the
  order given in section (e).

## (i) The data file, `Data/effects.json`

- `games`: `sp`, `mp`.
- `paths`: the effects folder and extension.
- `primitiveTypes`: each type's `name` (as written in files), `value` (its
  `UDEffectPrimitiveType`), `games`, `description`.
- `topLevelKeys`, `primitiveKeys`, `groupKeys`: each word's `name`,
  `alias` (the word it stands for, or null), `syntax` (as shown to users),
  `read` (section d's reading: `int`, `range`, `vector`, `box`, `flags`,
  `media`, `effects`, `elasticity`, `wind`, `materialImpact`, `name`,
  `cullRange`, `repeatDelay`, `rgbOrRange`, `groupFlags`), `numbers`
  (`required`, `max` — the counts `UDEffectWord`'s number helpers use; null
  for non-numeric keys), `games`, `description`.
- `valueGroups`: `name`, `alias`, `shift` (its flags' shift), `games`,
  `description`.
- `flags`, `spawnFlags`, `groupFlags`, `materialImpacts`: each word's
  `name`, `value` (bits; a material impact's number), `games`,
  `description`, in the order the dialect lists them.
- `bits`: the named bit values the library uses (`UDFx…` constants: the
  group flag bits and masks, the shifts, the shared primitive bits).
- `defaults`: section (d)'s defaults, per game where they differ.
- `keysReadByType`: section (d)'s rules as data.
- `limits`, `play`, `floor`: the numbers of sections (c)–(e).

Build `UDEffectWord`s from these in order: `name`; `canonicalName` = the
alias or the name; `summary` = `description`; `syntax`; `value`; a dialect
holds the words whose `games` include it. The data must be compiled into
the library (it has no resource bundle of its own on both platforms): for
example by a script that generates a `.inc` from the JSON, as
`Scripts/gen-icarus-tables.py` does for ICARUS, run when the JSON changes.
