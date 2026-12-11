# UDExtData: Jedi Academy's ext_data and siege files — specification

## (a) Scope and the clean-room note

UDExtData reads Jedi Academy's data files the way the two games read them,
and keeps, beside what the games take from them, every token's place in the
text, so that an editor rewrites a value without touching anything else and a
language server says what is at a place:

- `ext_data/npcs/*.npc` (NPCs), `ext_data/sabers/*.sab` (sabers),
  `ext_data/vehicles/*.veh` (vehicles), `ext_data/vehicles/weapons/*.vwp`
  (vehicle weapons): files of named blocks, read by single player (jasp) and
  by multiplayer (jamp), which differ in places;
- `ext_data/weapons.dat` and `ext_data/items.dat`: files of unnamed braced
  blocks, read by single player only;
- the siege files, read by multiplayer only: classes
  (`ext_data/Siege/Classes/*.scl`), teams (`ext_data/Siege/Teams/*.team`)
  and a map's (`maps/<map>.siege`).

This document and `Sources/Libraries/UDExtData/Data/extdata.json` (the data
file, section g) are the only description of the games' reading the
implementer gets. They were written from the behaviour of the earlier
implementation, checked against the games where it mattered; they carry no
code of it. The key names, the names in the tables, the folder and file names
and the numbers are what the games' files use and are given as data. Every
message in section (e) is a new wording: use them as given. Every key
description in the data file is ours.

Words used here:

- *Text*: the file's bytes. A byte 0 ends the text (what follows it is not
  read). Strings made of the text are Latin-1, a byte to a character.
  *Location*: a byte offset from the start of the text. *Line break*: the
  byte 0x0A (0x0D is an ordinary blank).
- *The game*: single player's or multiplayer's game reading a file. Where the
  two differ, this document says which; otherwise both behave alike.
- *Case ignored*: compared byte by byte with ASCII letters folded.
- *Message*: what UDExtData reports, a `UDConfigProblem` (message, location,
  error or warning). IDs (R1, V3, …) are section (e)'s.

## (b) The files and the API to keep

### Classification of the earlier files

A: derived from OpenJK (translated logic, tables, comments or messages) —
delete. B: our own design — keep. C: mixed — the ranges given are derived
(delete or rewrite them from this document); the rest is ours.

| File | Class | Detail |
|---|---|---|
| `UDExtReader.h` (1–92) | A | The token reader and its helpers, ported, with the games' messages. Delete; it is a public header today (GNUmakefile's `UDExtData_HEADER_FILES`, the Xcode project): take it out of both. |
| `UDExtReader.m` (1–267) | A | As above. Keeping each token's text and bytes (`UDConfigToken`) was our idea; rewrite it in the new reader. |
| `UDExtTables.h` (1–142) | A | Mirrors of the games' internal tables and their read codes, with the games' comments. Delete. |
| `UDExtDataTables.inc` (1–1585) | A | Generated from OpenJK: the games' tables, comments and messages. Delete; data from `Data/extdata.json` replaces it. |
| `Scripts/gen-ext-data-tables.py` | A | A tool that copies tables, comments and messages out of OpenJK's sources. Delete; if the data is compiled into the library by a script, write a new one that reads `Data/extdata.json` (as `Scripts/gen-icarus-tables.py` does for ICARUS). |
| `UDExtTables.m` (1–90) | C | Lines 14–51 (row accessors, the siege name tables) read the A tables: delete. Lines 53–90 (`UDExtNamesOfValueKind`): which names a value kind takes in each game is ours; rewrite it over the data (`valueKindTables`). |
| `UDExtVehicles.m` (1–249) | C | Lines 1–16 (header comment) and 58–249 (looking a field up, checking a value, reading a vehicle block and a vehicle weapon block) are derived. Lines 18–56 (`UDValueKindOfField`, `UDExtVehicleKeys`: which value kind a field is, and the keys) are ours; the data now carries their result (`vehicleKeys[].kind`). |
| `UDExtSabers.m` (1–154) | C | Lines 1–18 and 47–154 (finding a keyword, reading its value, reading a saber block) are derived. Lines 20–44 (`UDExtSaberKeys`: one key per game where the games differ) are ours; the data carries their result. |
| `UDExtNPCs.m` (1–385) | C | Lines 1–49 (comment, the random tint names, the single player families) and 101–385 (reading an NPC block, its checks, its special keys, the families, the force powers) are derived. Lines 51–99 (`UDHandPortedKind`, `UDExtNPCKeys`) are ours; the data carries their result. |
| `UDExtDat.m` (1–225) | C | Lines 1–17 and 40–225 (reading weapons.dat's and items.dat's blocks and keys, their checks) are derived. Lines 19–38 (`UDExtDatKeys`; naming a block by its weapontype, ammo or itemname) are ours. |
| `UDExtFile.m` (1–371) | C | Lines 221–242 (`_read`: walking a file's blocks as the game looks for one) and 254–273 (`_blockNamedBy:…`: passing over a braced section, each game's way) are derived. The rest — `UDExtKey`, `UDExtEntry`, `UDExtBlock`, `kindOfPath:`, `gamesOfKind:`, `keysOfKind:game:`, `namesOfValueKind:game:`, `keyNamed:ofKind:game:`, `fileOfText:…`, `blockNamed:`, `UDExtBlockBuilder`, `UDExtAllKeys`, `UDExtMakeKey`, `syntaxOfValueKind:` — is ours. Its header comment names engine functions: rewrite it. |
| `UDExtFileReading.h` (1–103) | B | Private interfaces, ours. The `UDExtFile (UDExtReading)` category declares the derived readers' entry points: replace it with the new reader's. Rewrite the comments (they name engine functions). |
| `UDExtFileEditing.m` (1–75) | B | Ours. Its `_blockAt:` calls the deleted reader (line 34) and the derived `_blockNamedBy:…`: change those calls to the new reader's (section f). |
| `UDSiegeFile.m` (1–1070) | C | Derived: lines 1–17 (header comment), 106–562 (finding a group by name, finding a key's value, reading a value, the lookup visitor) and 887–1070 (what the game looks up in a class, team and map file and what it prints). Ours: 19–104 (a buffer that maps each byte back to its place in the file, tab stripping of a copy), 564–677 (the model; the walk that collects groups and pairs), 679–775 (the keys each group takes, with our descriptions), 777–885 (`kindOfPath:`, `keysOfRole:kind:`, `fileOfText:…`, reading, roles). |
| `UDExtFile.h`, `UDSiegeFile.h`, `UDExtSource.h` | B | Ours. Their comments name engine functions and quote the games' messages: rewrite the comments; keep every declaration. |
| `UDExtSource.m` (1–756) | C | Ours except two message strings quoted from the games, lines 121 and 140: use messages V5 and ST3 (section e) instead. Comments at 110–111, 129 and 207 name engine functions: rewrite them. |
| `UDExtBlockIndex.h`, `.m` | B | Ours: keep. |
| `GNUmakefile` | B | Keep; update the file lists. |
| `Data/extdata.json` | new | The data (section g). |

The library depends on `UDIdLib` and `UDConfigs` (`UDConfigToken`,
`UDConfigProblem` and the text helpers of `UDConfigText.h`; `UDTextEdit`).

### `UDExtFile.h` (keep every declaration)

`UDExtKind`: `None`, `NPC`, `Saber`, `Vehicle`, `VehicleWeapon`, `Weapons`
(weapons.dat), `Items` (items.dat), in this order.

`UDExtGame` (options): `SinglePlayer` = 1, `Multiplayer` = 2, `Both` = 3.

`UDExtValueKind`: `Int`, `Float`, `Bool`, `String`, `Vector`, `VehicleType`,
`Anim`, `VehicleWeapon`, `Model`, `Effect`, `Shader`, `Sound`, `NPC`,
`VehicleModel`, `Skins`, `Bone`, `SaberType`, `SaberColor`, `SaberStyle`,
`SaberMove`, `ForcePower`, `Skin`, `Saber`, `PlayerModel`, `Surfaces`, `RGBA`,
`Team`, `Class`, `Rank`, `Weapon`, `MoveType`, `SoundSet`, `Name`, `Triple`,
`NameList`, `ForcePowerLevels`, `SiegeClass`, `SiegeTeam`, `Ignored` — **in
this order**: the ext_data editor treats every kind from `VehicleType` on as
a name (section f). The data file's `valueKinds` lists them in this order
with what each means.

`UDExtKey` — a key a block may have:
- `name`; `valueKinds` (its values' kinds, in order: one for every key the
  data defines); `valueKind` (the first, `Ignored` for none); `summary`
  (the key's `description` from the data file, `""` for none); `games`;
  `names` (the names of the key's `table` in the data, nil where it has
  none); `syntax` (each value kind's `syntaxOfValueKind:`, blanks between);
  `partCount` (3 for `Triple`, 4 for `RGBA`, else the number of value kinds,
  at least 1); `valueKindOfPart:` (a `Triple`'s parts are `Float`; an
  `RGBA`'s part 0 is `RGBA`, the others `Int`; else the kind at that index,
  the last for an index past the end, `String` for a key with none);
  `+syntaxOfValueKind:` (ours, in `UDExtFile.m`: keep its strings).

`UDExtEntry` — a key as a block has it: `keyToken`; `valueTokens` (the
value tokens the game read for it, as many as it read, maybe none); `key`
(nil where the game does not know the key there); `value` (the first value
token's text, `""` for none).

`UDExtBlock` — a block: `nameToken` (weapons.dat's and items.dat's: its
`{`, the same object as `openToken`); `name` (weapons.dat's and items.dat's:
section c); `openToken` (its `{`, nil where the game found none); `closeToken`
(its `}`, nil where the text ends first); `entries` in order; `range`;
`isValid` (whether the game takes the block); `problems` (the messages
reading it gave, in order); `entryNamed:` (its **last** entry whose key token
is that text, case ignored; nil for none).

`UDExtFile`:
- `+kindOfPath:` (ours, keep): by extension, case ignored: `npc`, `sab`,
  `veh`, `vwp` give their kinds wherever the file is; `weapons.dat` and
  `items.dat` only directly in a folder named `ext_data`; else `None`.
- `+gamesOfKind:` — `None`: 0; `Weapons`, `Items`: single player; the
  others: both.
- `+keysOfKind:game:` — the kind's keys whose `games` meet `game`, in the
  data's order (section g).
- `+namesOfValueKind:game:` — the names a value kind takes in that game
  (`valueKindTables`), nil for a kind with no table.
- `+keyNamed:ofKind:game:` — the first key in that order with that name
  (case ignored) whose games meet `game`; nil for none.
- `+fileOfText:kind:game:name:` — the text read as one game reads it. A
  `game` other than single player means multiplayer; a kind the chosen game
  does not read is read by the game that reads it (weapons.dat asked for in
  multiplayer is read as single player reads it).
- `kind`, `game`, `name`, `text`; `blocks` in order; `blockNamed:` (the first
  block of that name, case ignored); `problems` (all the blocks' problems, in
  block order, each block's in its order).

### `UDSiegeFile.h` (keep every declaration)

`UDSiegeKind`: `None`, `Class`, `Team`, `Map`. `UDSiegeRole`: `File`,
`ClassInfo`, `TeamClasses`, `MapTeams`, `MapTeam`, `Objective`, `Other`, in
this order.

`UDSiegePair`: `keyToken`; `valueToken` (the value's bytes as the file has
them, **its quotes included**, and its text is that same substring, quotes
included; nil where the text ends before any value); `value` (what the game
takes: without the quotes; `""` for none); `key` (nil where the game does not
look the key up in that group).

`UDSiegeGroup`: `nameToken` (nil for the file's own group); `name` (`""`
for the file's); `role`; `openToken`, `closeToken` (nil where the text ends
first); `pairs`, `groups` in order; `range` (from its name to its `}`
inclusive, or to the text's end; the whole text for the file's);
`pairNamed:` (the **first** pair of that key, case ignored); `groupNamed:`
(the first group of that name, case ignored).

`UDSiegeFile`: `+kindOfPath:` (ours, keep: `.scl` in a folder ending
`siege/classes`, `.team` in one ending `siege/teams`, `.siege` under a folder
named `maps` at any depth, case ignored); `+keysOfRole:kind:` (the data's
siege keys of that file kind and group, as `UDExtKey`s, games multiplayer);
`+fileOfText:kind:name:`; `kind`, `name`, `text`; `isRead` (section c);
`file` (the file's own group); `problems`.

### `UDExtSource.h`, `UDExtBlockIndex.h`

Ours, kept as they are (API and code), apart from the comments and the two
messages above. Section (f) says what they rely on.

### Callers

- `UDExtDataLanguageServer` (udscript-lsp): `UDExtSource`
  (`sourceOfText:path:blocks:`, `isSourcePath:`, `placeAt:`,
  `namesOfPart:ofKey:`, `problems`, `text`, `folder:extension:…`),
  `UDExtBlockIndex`, `UDExtKey` (`name`, `syntax`, `summary`, `games`),
  `UDExtPlace`, the value kinds `NameList`, `ForcePowerLevels`, `Skins`,
  `Effect`.
- `UDExtDataEditorViewController` (Quarry): `UDExtSource` (sections, rows,
  edits, problems, `games`, `siege`), `UDExtKey` (`partCount`,
  `valueKindOfPart:`, `syntax`, `summary`, `games`, `name`), `UDExtEntry`,
  `UDExtBlockIndex`, the value kinds `Int`, `Bool`, `Float`, `String`,
  `Vector`, `Triple`, `RGBA`, `Effect`, and the enum order.
- `UQFileFormat`: `+[UDExtSource isSourcePath:]`.

## (c) The files as the games read them

### How the games find the files

- NPCs, sabers, vehicles, vehicle weapons: the game lists the kind's folder
  for files with the extension (`fileKinds` in the data), reads each and
  appends its text to one buffer, in the order the file system lists them,
  with a separator so that one file's last `}` and the next file's first
  token stay apart. The NPC and saber files have their comments removed and
  their blanks squeezed first. The joined text has a size limit per kind and
  game (`limits.joinedFolderBytes`): past it the game stops with an error.
  The names of the listed files must fit in about 2048 bytes
  (`limits.fileListBytes`); files past that are not seen.
- To get an NPC, a saber, a vehicle or a vehicle weapon by name, the game
  walks the joined text from the start (as in "Walking the blocks" below) and
  reads the **first** block whose name matches, case ignored. A later block
  of the same name, in the same file or another, is never read.
  `UDExtBlockIndex` (ours) answers "which blocks are there" in this order.
- weapons.dat and items.dat: single player reads the one file whole (a
  missing weapons.dat stops it).
- Siege classes and teams: multiplayer lists the folder and reads each file
  alone. A class file of 4096 bytes or more and a team file of 2048 or more
  are passed over without a word (`limits.siegeFileBytes`). The map's file is
  `maps/<map name>.siege`; one of 16384 bytes or more turns siege off
  without a word.

UDExtData reads one file at a time, as written (no comment removal or
squeezing: the result is the same apart from line numbers, which no message
carries), and does not model the size limits of joined folders or the file
list. It reads each block of a file as if it were the one the game wants:
every block is read, independently of the blocks before it.

### Tokens

All the ext_data readers (not the siege files) share one tokenizer:

1. Blanks: every byte from 0x01 to 0x20 separates tokens. A line break is a
   blank that also ends a line.
2. Comments: `//` skips to the next line break (which is then read as a
   blank). `/*` skips past the next `*/`, or to the end of the text.
   Comments are only recognised where a token could start.
3. Quoted tokens: `"` starts one; its text is the bytes up to the next `"`
   or the end of the text; it may span lines; there are no escapes. The
   token's bytes run from the opening quote to after the closing one (or to
   the end).
4. Words: any other byte starts one; it goes on over every byte above 0x20
   (bytes 0x80–0xFF included; a `"`, `{`, `}` or `//` inside a word is part
   of it).
5. A token's text keeps at most 1023 bytes (`limits.tokenBytes`); the rest of
   a longer token is read and dropped.
6. Braces are not special to the tokenizer: `{` is a word like any other;
   only the readers compare it.
7. A token whose text is empty — the end of the text, or the quoted `""` —
   is "no token" to every reader below, except where weapons.dat and
   items.dat tell the two apart. An empty token is never kept as an entry's
   token.

A read is one of two sorts:

- *With line breaks*: blanks and comments, line breaks included, are passed
  over and the next token is read.
- *On the line*: as above, but when a line break comes before the next token
  the read gives no token. The reading position is then just past the blanks
  (line breaks included) that follow — the start of the next line's first
  token or comment — so the next read starts on the following line.

*Skipping the line*: the reading position moves past the next line break
(nothing happens at the end of the text). After a value read on the line,
that is the rest of the value's line. After an on-the-line read that found
no token, the position is already on the next line, so skipping the line
skips **that** line.

The read modes the keys use (`readModes` in the data), all on the line:

| Mode | Reads |
|---|---|
| `word` | the next token. None there: an empty value and no message. |
| `int` | the next token as a whole number (leading digits after an optional sign, 0 if none, as the C library's `atoi`). None there: R1. |
| `int-or-skip` | as `int`; when the line has none, R1 and the line after is skipped too. |
| `float` | the next token as a number (as `atof`). None there: R2. |
| `float-or-skip` | as `float`; when the line has none, R2 and the line after is skipped. |
| `skip-line` | nothing: the rest of the key's line is skipped. |

None of these skips the rest of the value's line after a value it read: a
second token on that line is read next, as a key.

### Walking the blocks (NPCs, sabers, vehicles, vehicle weapons)

The game finds blocks this way, and UDExtData lists a file's blocks the same
way:

- Read a token with line breaks. No token (the end, or `""`): the walk ends.
  Otherwise the token is a block's *name*.
- Pass over the braced section after it: read tokens with line breaks,
  counting up for each token that is exactly `{` and down for each that is
  exactly `}` (quoted ones count too), until the count is back to 0 after a
  token, or the text ends. The count starts at 0 — so when the token after
  the name is not a brace, exactly that one token is passed over. In single
  player the count starts at 1 when the name itself was `{`.
- Repeat from where that stopped.

Every name the walk finds is a block (`UDExtBlock`), even one with no `{`
after it. Its `range` runs from the name's first byte to the end of its
`closeToken` when the block's reading reached its `}`; otherwise to where the
walk's passing-over stopped (the text's end if it ran out), and never ending
before the name does.

### Reading a block

Each block is read from just after its name, independently of the walk:

1. The `{`: read a token with line breaks. Vehicles and vehicle weapons:
   no token, or one that is not `{`, and the block is not valid; no message.
   Sabers and NPCs: no token gives R4, another token R3; the block is not
   valid. The `{` read is the block's `openToken`.
2. The keys: until the block ends, read a key token with line breaks (for
   vehicles and vehicle weapons, first skip the rest of the current line —
   so anything after the `{` on its line, and anything after a key's value
   on its line, is ignored). No token: R5 (an error), the block is not valid
   and its reading ends. A `}`: it is the block's `closeToken`, the block is
   valid and its reading ends. Anything else is a key, read as its kind says
   below.
3. Each key read makes an entry: its key token and the value tokens its read
   took, its `key` the game's key of that name (nil for one the game does not
   know there).

### Vehicles (`.veh`) and vehicle weapons (`.vwp`)

The keys are `vehicleKeys` and `vehicleWeaponKeys` in the data. Single player
knows two vehicle keys multiplayer does not (`armorLowFX`, `armorGoneFX`).

- After a key, its value is the next token **with line breaks** (so a key
  with nothing after it on its line takes the next line's first token, even
  a `}`, as its value).
- An empty value: V2 (an error); the reading goes on.
- A key the game does not know, case ignored: V3 (vehicles) or V4 (vehicle
  weapons), errors; the reading goes on.
- A key of kind `Vector`: the value must start with three numbers separated
  by blanks (as the C library's `sscanf` with three `%f` reads them); fewer:
  V1, a warning.
- Nothing else about a value is checked when the file is read. The weapon
  keys (`weap1`, `weap2`, `weapMuzzle1` … `weapMuzzle10`) are kept and set
  after the block is read; turrets name weapons too (`turret1Weap`,
  `turret2Weap`). A weapon name must name a block of the vehicle weapon files
  (case ignored); one that does not is an error the game prints when it sets
  the weapon — UDExtSource reports it as V5 when it is given the other files
  (section f).

### Sabers (`.sab`)

The keys are `saberKeys` in the data, each with its read mode per game.

- A key the game knows (case ignored): its value is read in its mode, and
  nothing after it on the line is skipped.
- `numBlades` (mode `blades`): read as `int-or-skip`; a number outside 1 to
  8 (`limits.maxBlades`) is S2, an error (the game stops loading).
- Other values are not checked when the file is read (a colour, style, move
  or type not in its table is ignored by the game).
- An unknown key: S1, a warning; the rest of its line is skipped; its entry
  has no key and no values.
- The games differ: `onInWater` is a number in single player and skipped
  (`skip-line`) in multiplayer; `fallSound1` … `fallSound3` are single
  player's only. Several keys name things from per-game tables (animations,
  force powers): those are one key per game (section g).

### NPCs (`.npc`)

The keys are `npcKeys` in the data, each with its read mode, and the check
its value must pass, per game. An NPC is read as when it is spawned (not as
the player).

For a key token, in this order:

1. A key of the game's list (case ignored): its value is read in its mode.
   After a value that was read, its `check` (if any) applies: `atLeast A`
   fails below A; `above A` fails at or below A; `from A to B` fails below A
   or above B. A failed check is C1, a warning, and nothing more.
   Special modes:
   - `rgba` (`customRGBA`): a `word`; when it is not one of `rgbaRandomNames`
     (case ignored), it is the first of four whole numbers and three more are
     read on the line, each missing one giving R1 and ending the key. So the
     entry has one value token (a name) or up to four.
   - `scale`: `int-or-skip`, then the check (`atLeast 0`); in multiplayer a
     value other than 100 that is 1024 or more is N1.
   - `axisScale` (`scaleX`, `scaleY`, `scaleZ`): `int-or-skip`, the check;
     in multiplayer any value other than 100 is N2 (multiplayer has no
     per-axis scaling).
   - `family` (single player's blade keys): rule 2.
2. Single player only: a key starting (case ignored) with one of the prefixes
   of `npcSaberFamiliesSP` (`saberColor`, `saber2Color`, `saberLength`,
   `saber2Length`, `saberRadius`, `saber2Radius`, tried in that order) is a
   blade key. The prefix alone sets every blade; the prefix and one more
   byte, a digit from 2 to 8, sets that blade; anything else (a longer key,
   or a byte giving a number below 2 or above 8) is N3, a warning, and
   **nothing** is read for it — so its value is read next, as a key. A
   colour is a `word`; a length or radius `float-or-skip`. Multiplayer knows
   the same names (`saberColor`, `saberColor2` … `saberColor8`, likewise the
   others) as ordinary keys.
3. A force power name of the game (`npcForcePowerKeys`: the game's
   `forcePowers` table, case ignored): an `int-or-skip` level (0 to 5;
   larger and smaller values are clamped by the game without a word).
4. Anything else: N4, a warning; the rest of its line is skipped; its entry
   has no key and no values.

Values naming things in tables (team, class, weapon, rank, move type, saber,
colour) are not checked when the file is read. `fullName` and `class` are
`word`s. In multiplayer, `sex` is skipped (`skip-line`).

An entry's key for a single player blade key is the data's key of that name
when it has one (`saberColor3` has; `saberColor9` and `saberColor1` have
not, so their entries have no key).

### weapons.dat and items.dat (single player)

- The file is read whole, token by token with line breaks. Each token that is
  exactly `{` opens a block; every other token outside a block is passed over
  without a word.
- A block has no name token: its `nameToken` and `openToken` are its `{`.
  Its `name` is the first value read, in the block, for a key marked
  `namesBlock` in the data (`weapontype` or `ammo` in weapons.dat,
  `itemname` in items.dat); `""` when there is none.
- In a block, read tokens with line breaks:
  - `}` ends the block (valid; it is the `closeToken`); the file's reading
    goes on after it.
  - The end of the text (no token and nothing left): D4, an error; the block
    is not valid and the file's reading ends. (The game would loop for ever
    here.)
  - A key of the file's list (`weaponsDatKeys`, `itemsDatKeys`; case
    ignored): its value is read in its mode:
    - `word`: when the key has a `maxLength` and the value is longer than
      that many bytes: D1. Then, when the key has a `table`, a value not in
      it (case ignored): D2. Both may be reported for one value.
    - `int-or-skip`, `float-or-skip`: after a value, a `range` the value
      falls outside: C1.
    - `ints3` (`min`, `max`): three `int` reads on the line; the first
      missing one gives R1, skips the line after and ends the key.
    - `floats3-or-skip` (`missileLightColor`, `altmissileLightColor`): three
      `float` reads; each missing one gives R2 and skips the line after,
      then the next is read anyway; each one outside the `range` gives C1,
      and the next is read.
    - `skip-line`: the rest of the line is skipped.
  - Any other token (the empty quoted `""` too): D3, a warning, an entry
    with no key. weapons.dat then goes straight on, so the unknown key's value
    is read next as a key (and reported too); items.dat skips the rest of the
    line.

### Siege files (multiplayer)

The game does not read a siege file from start to end. It asks for things,
each by a fresh scan of a text: "the text of the group named G" and "the
value of the key K". The structure UDExtData shows (`UDSiegeFile.file`) is
what those scans pass over; the problems are what the game's own questions
run into, in the order it asks them.

**Characters.** Separators for the scans are the space, tab (0x09), 0x0A
and 0x0D, in the combinations given below — the scans treat them
differently, and those differences decide what is found. A *group's text* is
the bytes strictly between its `{` and its matching `}`, with every tab made
a space; the scans of a group run over its text. The file's own text is
scanned as it is (its tabs stay tabs).

**Finding the group named G in a text.** Going through the text from its
start:
- Spaces, tabs, line bytes (0x0A, 0x0D) and `}` are passed over one by one.
- `//` starts a comment, passed over up to the next 0x0A, 0x0D or **tab**.
- A `{` met here (not after a word) starts a braced part, passed over to its
  matching `}` counting nested braces; a `}` closing nothing is G2; no
  matching `}` before the end is G4. Then the scan goes on after it.
- Anything else starts a word, which runs to a space, tab, line byte, `{`,
  `//` or the end. If it stopped at `//`, the comment is passed over to the
  end of its line, and the line bytes after it. If the text ends right after
  the word: G1. Then spaces, tabs and line bytes are passed over: if a `{`
  follows, the word names a group.
  - A group named G (case ignored): its text is found; its `}` is the brace
    that brings the count back to 0. A `}` closing nothing is G2; no `}`
    before the end is G3.
  - A group of another name: passed over in the same way (G2, or G4 for no
    matching `}`), and then one more byte after its `}` is passed over too.
  - A word not followed by `{`: the rest of its line (to the next 0x0A or
    0x0D) is passed over.
- At the end: not found (no message).

**Finding the value of key K in a text.** Going through the text from its
start:
- Spaces, line bytes, `{` and `}` are passed over one by one. **A tab is
  not**: it starts a word of no bytes (below).
- `//` starts a comment, passed over to the next line byte.
- Anything else starts a word, which runs to a space, tab, line byte, `//` or
  the end (so a word may be empty when it starts at a tab). Then, looking
  past spaces and line bytes only (not tabs): if the next byte is `{`, the
  word names a group, which is passed over from the word's end to its
  matching `}` counting braces (a `}` closing nothing: P1; running to the
  end is not an error), and the scan goes on after the `}`.
- Otherwise, if the word stopped at a `//`, that is P2 (the game stops).
- Otherwise, if the word is K (case ignored), its value is read (below) and
  the search ends. If not, the scan passes over everything up to the next
  0x0A (not 0x0D), so the rest of the key's line, value included, is
  skipped.
- At the end: not found (no message).

**Reading a value** (after a key, from the key's end): spaces, line bytes
and tabs are passed over (so the value may be on a later line). At the end
of the text: P3. A value starting with `"` runs to the next `"` (line breaks
and all), and is what lies between the quotes; reaching the end first is P4.
Any other value runs to a space, line byte or `//` (a tab does not end it);
if the text ends before one of those — even right after the value's last
byte — that is P5. An empty value (a `//` right where the value starts) is a
value found, empty.

**What `UDSiegeFile.file` holds** (ours): the file's own group is what the
value search passes over in the file's text, with these rules:
- every word it would compare (not empty) whose first byte is at or after
  the end of the previous pair's value in that same group's text is a pair:
  its key token is the word, its value as "reading a value" reads it (without
  any message; reaching the end gives what was read; finding no value gives
  no value token and an empty value). The value token's bytes run from its
  first byte (the opening quote) to after its closing quote, or to where it
  stopped. A word starting before the previous pair's value ended is part of
  that value (a value on a later line, a quoted value across lines) and is
  not a pair;
- every word followed by a group is a group: its name token is the word, its
  `{` and `}` tokens the braces (no `}`: nil, and the group's text runs to the
  end), and its pairs and groups are found the same way over the group's own
  text (tabs made spaces), each with its places in the file.

Roles (ours): in a class file, the file's groups named `ClassInfo` have role
`ClassInfo`; in a team file, `Classes` → `TeamClasses`; in a map file,
`Teams` → `MapTeams`, and each file-level group named (case ignored) by the
first `Teams` group's `team1` or `team2` value is `MapTeam`, and its groups
named `Objective` followed by a decimal number of 1 or more are `Objective`;
all others `Other`; the file's own group `File`. A pair's `key` is the siege
key of that name (case ignored) for its file kind and its group's role (the
data's `siegeKeys`, `group` `file` for role `File`, `ClassInfo`, `Classes`
for `TeamClasses`, `Teams` for `MapTeams`, `team` for `MapTeam`, `Objective`);
in `TeamClasses` a key named `class` followed by a decimal number of 1 or
more is the `class` key.

**`isRead`**: whether the text (all its bytes) is shorter than the kind's
limit (`limits.siegeFileBytes`): 4096 for a class, 2048 for a team, 16384 for
a map. When it is not, the questions below are not asked and there are no
problems; the structure is still built.

**What the game asks** (only when `isRead`). The *first* scan failure (G1–G4,
P1–P5) stops the game: it is reported (an error) and every later question
gets no answer and reports nothing. Searches run over the text the
description names: "the class text" is the file's text until a `ClassInfo`
group is found, then that group's text.

- A class file: the file's `description`; the `ClassInfo` group (if found,
  the class text becomes its text); `name` (missing: SC1); `model`, `skin`,
  `saber1`, `saber2`, `saberstyle`, `sabercolor`, `saber2color`; `weapons`
  (missing: SC2); `forcepowers`, `classflags`, `maxhealth`, `starthealth`,
  `maxarmor`, `startarmor`, `speed`; `uishader` (missing: SC3); `class_shader`
  (missing, when nothing has stopped the game: SC4, an error, but the game
  goes on); `holdables`, `powerups`. SC1–SC3 stop the game like a scan
  failure. All in the class text after `description`.
- A team file: `name` (missing: ST1, stops); `FriendlyShader`; the `Classes`
  group; in its text `class1`, `class2`, … each until the first missing one
  (at most `class127`, `limits.siegeClassesPerTeam`). No class found (and
  nothing stopped the game): ST2, an error that stops it. Each class's value
  must be a class's `name` in a class file (case ignored); UDExtSource checks
  it (ST3) when given the other files.
- A map file: `preround_state`; the `Teams` group, and in it `team1` and
  `team2` (no `Teams` group, and nothing stopped the game: SM1); then the
  group named by `team2`'s value (empty when it had none): `TeamIcon`,
  `RequiredObjectives`, `Timed` (remember whether it is a number other than
  0), `attackers`; then the group named by `team1`'s value: `TeamIcon`,
  `RequiredObjectives`, `Timed` — when found while the second team's was a
  number other than 0: SM2, a warning — `attackers`; then for the first team's
  group and then the second's: `UseTeam`, and the groups `Objective1`,
  `Objective2`, … each until the first missing one.

## (d) What the tests assert

`Tests/UDExtData/UDExtFileTests.m`:
- `kindOfPath:`: `ext_data/npcs/reborn.npc` NPC, `ext_data/sabers/kyle.SAB`
  Saber, `ext_data/vehicles/swoop.veh` Vehicle,
  `ext_data/vehicles/weapons/blaster.vwp` VehicleWeapon, `maps/t1.bsp` None.
- Vehicles (multiplayer): two blocks `udspeeder`, `udwalker` (the comment
  before the first passed over); `udspeeder` valid, its entries' key tokens
  `name type speedMax centerOfGravity riderAnim weap1 bogus` (a comment after
  a value ignored); `entryNamed:@"TYPE"` finds `type` (case ignored), value
  `VH_SPEEDER`, kind `VehicleType`, names containing `VH_WALKER`, summary
  the data's description; `riderAnim` `Anim`; `weap1` `VehicleWeapon`;
  `bogus` no key; the quoted `"0 0"` value's text `0 0` and its bytes with
  the quotes; `closeToken` `}`; the range from the name to the `}`
  inclusive. `udwalker`'s only entry is `armor` = `10` (the rest of the `{`
  line and of the value's line skipped). Messages: V1 (warning) for
  `centerOfGravity`, V3 (error) for `bogus` with value `1`, on line 10.
- A key at its line's end takes the next line's `}`: `soundOn`'s value is
  `}`, the block is not valid, the only message R5 (error) for vehicle
  `udspeeder`.
- `armorLowFX` is single player's: no problem there; V3 in multiplayer;
  single player has more vehicle keys; multiplayer's animations include
  `BOTH_VS_IDLE`.
- Vehicle weapon: `shotFX` `Effect`, `speed` `Float`; V4 for `splash` `2`.
- Saber (both games): `name`'s value `Our Saber`; `saberType` `SaberType`
  with `SABER_STAFF`; `saberColor` `SaberColor` with `purple`; `saberModel`
  `Model`; entry order `name saberType saberModel numBlades saberColor
  saberLength extra onInWater fallSound1 glow twoHanded` (`extra` after
  `saberLength 32` read as a key); multiplayer: `onInWater` has no values
  and kind `Ignored`; messages S1 `extra`, S1 `fallSound1`, S1 `glow`, R1
  for `twoHanded` (no number on its line; the next line, `}`, skipped), R5;
  not valid. Single player: `onInWater` = `1`, kind `Bool`; `fallSound1`
  `Sound`; messages S1 `extra`, S1 `glow`, R1, R5.
- `numBlades 9`: S2, an error.
- `udsaber name x`: the first block not valid, first message R3.
- NPC, multiplayer: valid; `fullName` = `Our Trooper`; `playerTeam` `Team`
  with names containing `NPCTEAM_ENEMY`; `FP_PUSH` `Int`; `saberColor3`
  `SaberColor`; entry 10 (`customRGBA 10 20 30 255`) four values, entry 9
  (`customRGBA jedi_hm`) one; messages N2 (`scaleX 50`), C1 (`health` -5,
  at least 0), C1 (`aim` 9, 1 to 5), N4 `saberColor9`, N4 `frobnicate`.
  Single player: `saberColor3` `SaberColor`; messages C1 health, C1 aim, N3
  `saberColor9`, N4 `red` (the value read as a key), N4 `frobnicate`.
- An NPC the text ends in: not valid, last message R5.
- weapons.dat: kind Weapons, games single player; read with multiplayer asked,
  `game` is single player; block names `WP_BLASTER`, `AMMO_BLASTER` (the
  stray `stray` passed over); the first valid with `{` and `}` tokens;
  `weaponmodel` `Model`; `missileFuncName` `Name` with `blaster_func` in its
  names; `missileLightColor` three value tokens; messages C1 `fireTime`
  20000 (0 to 10000), C1 `missileLightColor` 2 (0 to 1), D2
  `missileFuncName` `ud_func`, D3 `sparkle`, D3 `3`.
- items.dat: kind Items; names `ITM_UD_PICKUP`, `ITM_MEDPAK_PICKUP`; `min`
  three values, kind `Triple`; the first valid; messages D2 `itemname`
  `ITM_UD_PICKUP`, C1 `count` 5000 (0 to 1000), D3 `glow`, D4; the last block
  not valid.

`Tests/UDExtData/UDSiegeFileTests.m`:
- `kindOfPath:` as in section (b); `ext_data/ud_outpost.siege` is None.
- Class: read; `description`'s value without quotes and its token with them;
  `ClassInfo` role `ClassInfo` with `{` `}` tokens; pair order `name weapons
  forcepowers holdables speed sparkle uishader`; `name` = `UD Scout`;
  `speed` = `1.2` (a comment after it); `weapons` `NameList` with
  `WP_THERMAL`; `forcepowers` `ForcePowerLevels`; `holdables` names with
  `HI_BINOCULARS`; `sparkle` no key; messages exactly SC4 for `UD Scout`.
- A quoted value starting on the line after its key, across CR LF lines: one
  pair, value `Our scout,\r\nquick`.
- Class without weapons: SC2, an error.
- Team `name ud\nClasses\n{\nclass1 "UD Scout`: G3 for `Classes`. A whole team:
  no messages, `class1`'s kind `SiegeClass`. `Classes … }\nname ud` (no line
  break at the end): P5 for `name`.
- Map: `Teams` role `MapTeams`; `Attack` `MapTeam`; `UseTeam` `SiegeTeam`;
  `Objective1` `Objective`; `goalname` = `Open the gate`; `final` has a key;
  messages exactly SM2, on line 7 (`Attack`'s name).
- Map without `Teams`: SM1.
- A class of 4096 bytes or more: not read, no problems.

`Tests/UDExtData/UDExtSourceTests.m` (ours, over the above): both games'
problems merged (one unmarked message where both games report the same at the
same place, else marked `Single player: ` / `Multiplayer: `), so the NPC test
needs `Multiplayer: ` + N2 for `scaleX` and C1 for `health` -5 in both
games; weapons.dat's two D3 messages unmarked; `blockNames`,
`rangeOfBlockNamed:`; places; V5 for `ud_nothing` (error, at its value) and
ST3 for `UD Nobody` (at its opening quote); edits that re-read one block
leave the other blocks the same objects, moved; a weapons.dat block added
and given a `weapontype` is named by it; siege sections `""`, `ClassInfo`,
the value token's text with its quotes.

`Tests/LSPServerKit/UDExtDataLanguageServerTests.m` and
`Tests/Quarry/UDExtDataEditorTests.m`: key completion and hover (`saber
<saber>`), table names (`TEAM_ENEMY` among `playerTeam`'s), V5 as an error
diagnostic at line 4 character 7, ST3 as the only diagnostic, the editor's
pickers (more than 50 NPC keys; `health`, `rank` among them).

`Tests/UDExtData/UDExtDataRetailTests.m` (Jedi Academy at `$UD_JKA_PATH`):
more than 10 saber files and 25 sabers; more than 15 vehicle and 10 vehicle
weapon files whose only problems are V3; more than 50 NPC files and 100 NPCs
whose only problems are N2; weapons.dat and items.dat over 20 blocks each;
more than 30 siege files, all read, no problems, each map with two
`MapTeam` groups each having an `Objective1` of role `Objective`, and no
unknown keys but `forcealignment`, `TeamColorOn`, `TeamColorOff` and one
stray `"` line.

**Tests to update** (they compare with the earlier wordings, which came from
the games): in `UDExtFileTests.m`, `testAVehiclesKeysAreReadAsTheGameReadsThem`
(the two messages: V1, V3; and `type`'s summary: the data's description),
`testAKeyWithoutAValueTakesTheNextTokenAndTheEndIsAnError` (R5),
`testEachGameHasItsOwnKeys` (V3), `testAVehicleWeaponsKeys` (V4),
`testASabersKeywordsAreReadAsEachGameReadsThem` (S1, R1, R5 in both lists),
`testTooManyBladesStopTheGame` (S2), `testABlockWithoutItsBraceIsNotRead`
(R3), `testAnNPCsKeysAreReadAsEachGameReadsThem` (N2, C1, N3, N4),
`testAnNPCWithoutItsEndIsAnError` (R5), `testWeaponsDatIsReadAsSinglePlayerReadsIt`
(C1, D2, D3), `testItemsDatIsReadAsSinglePlayerReadsIt` (D2, C1, D3, D4);
`testTheReaderKeepsTokensAndWhatTheGamePrints` uses the deleted reader's API:
replace it by a test of the new tokenizer's rules (a quoted token's bytes with
its quotes, an on-the-line read giving nothing at a line's end and the next
read on the next line, R1 at the end of the text). In `UDSiegeFileTests.m`:
the messages of `testAClassIsFoundAsTheGameAsksForIt` (SC4),
`testAClassWithoutWhatTheGameNeedsStopsIt` (SC2),
`testAValueTheFileEndsInStopsTheGame` (G3, P5),
`testAMapsTeamsAndObjectives` (SM2), `testAMapWithoutTeamsStopsTheGame`
(SM1). In `UDExtSourceTests.m`: `testBothGamesProblemsAreOneList` (N2 marked
multiplayer; C1 for health), `testWhatAVehicleAndATeamNameIsLookedFor` (V5,
its filter, ST3), `testAValueEditReadsItsBlockAgainAlone` (no C1 left),
`testASiegeFilesSectionsAreItsGroups` (the absent message: SC1–SC3). In
`UDExtDataLanguageServerTests.m`: `testANamesBlockIsFoundAndAMissingOneIsAProblem`
(V5, its filter) and `testASiegeTeamsClassesAreLookedFor` (ST3). In
`UDExtDataEditorTests.m`: `testASiegeTeamsGroupsAreItsSections` (ST3). In
`UDExtDataRetailTests.m`: `testTheGamesVehiclesRead` (V3's words) and
`testTheGamesNPCsRead` (N2's words). Their other assertions stand.

## (e) Messages

Each message is a `UDConfigProblem`: the text below (KEY, NAME, VALUE … as
written in the file, without quotes unless shown), its severity, and its
location. Where both games report a message, the wording is the same in both
(so `UDConfigProblem`'s merge makes one of it).

General locations: a message about a value is at that value's token (its
first byte, the opening quote of a quoted one); a message about a key is at
the key token; a message about a block is at the block's name (weapons.dat's
and items.dat's: its `{`).

| ID | When | Message | Severity | Where |
|---|---|---|---|---|
| R1 | a whole number missing on its line | `KEY: expected a whole number on its line` | warning | the key |
| R2 | a number missing on its line | `KEY: expected a number on its line` | warning | the key |
| R3 | saber, NPC: not `{` after the name | `NAME: expected '{' after the name, found 'TOKEN'` | warning | the token |
| R4 | saber, NPC: nothing after the name | `NAME: expected '{' after the name, found the end of the file` | warning | the name |
| R5 | the text ends inside a block | `KIND 'NAME': the file ends before its closing '}'` (KIND: `NPC`, `saber`, `vehicle`, `vehicle weapon`) | error | the name |
| C1 | a value fails its check or range | `KEY is VALUE, but must be RULE` — RULE `0 or more` (`atLeast 0`; generally `A or more`), `more than A` (`above`), `from A to B` (`range`, `from`/`to`); VALUE as read: a whole number in decimal, a number with `%g` | warning | the value |
| V1 | a vector value without three numbers | `KEY: expected three numbers ("x y z"), found 'VALUE'` | warning | the value |
| V2 | a vehicle key's value empty | `KEY has no value` | error | the key |
| V3 | unknown vehicle key | `unknown vehicle key 'KEY' (with the value 'VALUE')` | error | the key |
| V4 | unknown vehicle weapon key | `unknown vehicle weapon key 'KEY' (with the value 'VALUE')` | error | the key |
| V5 | (UDExtSource) a vehicle's weapon names no `.vwp` block | `there is no vehicle weapon named 'NAME' in ext_data/vehicles/weapons` | error | the value |
| S1 | unknown saber key | `unknown saber key 'KEY'` | warning | the key |
| S2 | `numBlades` outside 1–8 | `numBlades must be 1 to 8, not N: the game stops here` | error | the value |
| N1 | multiplayer, `scale` ≠ 100 and ≥ 1024 | `multiplayer cannot scale an NPC to 1024% or more` | warning | the value |
| N2 | multiplayer, `scaleX`/`scaleY`/`scaleZ` ≠ 100 | `multiplayer ignores KEY: use scale` | warning | the value |
| N3 | single player, a bad blade key | `KEY: a blade number after PREFIX must be 2 to 8, or none` | warning | the key |
| N4 | unknown NPC key | `unknown NPC key 'KEY'` | warning | the key |
| D1 | weapons.dat/items.dat: a value too long | `KEY: 'VALUE' is longer than MAX characters` | warning | the value |
| D2 | weapons.dat/items.dat: a value not in the key's table | `KEY: 'VALUE' is not one of its names` | warning | the value |
| D3 | weapons.dat/items.dat: unknown key | `unknown FILE key 'KEY'` (FILE: `weapons.dat`, `items.dat`) | warning | the key |
| D4 | weapons.dat/items.dat: the text ends inside a block | `FILE: the file ends before the block's closing '}'` | error | the `{` |
| G1 | finding group G: the text ends right after a word | `the file ends while looking for group 'G'` | error | the text's end |
| G2 | finding group G: a `}` closing nothing | `a '}' closes no '{' (looking for group 'G')` | error | the `}` |
| G3 | group G has no matching `}` | `group 'G' has no closing '}'` | error | its `{` |
| G4 | finding group G: another `{` never closed | `a '{' is never closed (looking for group 'G')` | error | the text's end |
| P1 | finding key K: a `}` closing nothing in a group passed over | `a '}' closes no '{' in group 'WORD' (looking for 'K')` | error | the `}` |
| P2 | finding key K: a word followed straight by `//` | `a comment where a value should be (looking for 'K')` | error | the `//` |
| P3 | the text ends before K's value | `the file ends before the value of 'K'` | error | the text's end |
| P4 | K's quoted value has no closing quote | `the value of 'K' has no closing quote` | error | the value |
| P5 | K's value runs into the end of the text | `the value of 'K' runs to the end of the file: end its line` | error | the value |
| SC1 | class: no `name` | `a siege class needs a name` | error | the class text's start |
| SC2 | class: no `weapons` | `a siege class needs weapons` | error | the class text's start |
| SC3 | class: no `uishader` | `a siege class needs a uishader` | error | the class text's start |
| SC4 | class: no `class_shader` | `siege class 'NAME' has no class_shader` (NAME: its `name`, empty when none) | error | the class text's start |
| ST1 | team: no `name` | `a siege team needs a name` | error | 0 |
| ST2 | team: no class | `a siege team needs a class: class1 in its Classes group` | error | 0 |
| ST3 | (UDExtSource) a team's class names no class | `there is no siege class named 'NAME' in ext_data/Siege/Classes` | warning | the value |
| SM1 | map: no `Teams` group | `a siege map needs a Teams group` | error | 0 |
| SM2 | map: both teams `Timed` | `only one team may be Timed: 'TEAM2' already is` (TEAM2: the second team's group name) | warning | the first team's group name |

"The class text's start" is the byte after the `ClassInfo` group's `{` when
there is one, else 0. "The text's end" of a group's text is the location of
its `}` (or the file's end). Messages G1–G4 and P1–P5 come only from the
game's questions (section c), never from building the structure; only the
first of them in a file is reported.

## (f) What the kept code relies on

- **Blocks read alone.** `UDExtFile (UDExtEditing)` (ours) keeps a file a
  fresh read as it is edited: after an edit inside one block it re-reads
  that block alone, from its name's location (weapons.dat's and items.dat's:
  from its `{`), and moves the others. So reading a block must depend only on
  the text from its name on, and give the same block (entries, tokens,
  validity, problems) as the whole file's read gives. The new reader must
  offer "read the block whose name (or `{`) is at this location": that is
  what `_blockAt:` in `UDExtFileEditing.m` needs (today it calls the deleted
  reader and `_blockNamedBy:reader:walk:p:`). It also needs `_setText:` and
  `_setBlocks:problems:`; a file's `problems` after edits is the blocks'
  problems in block order.
- **Finding the edited block.** `UDExtSource` finds a block by its name
  token's location in each game's file; where one game's walk found no block
  there, it reads that game's file again whole. Block `range`s (name to `}`
  inclusive) decide which block a location is in.
- **Tokens.** An ext_data token's `text` is without quotes and its `range`
  includes them; a siege value token's `text` includes them. Entries hold
  only tokens the game read for that key (so `placeAt:` can tell a value from
  a key by line and position).
- **Merging.** `UDExtSource.problems` merges the two games' lists with
  `+[UDConfigProblem problemsOfSinglePlayer:multiplayer:]`, which needs the
  same message at the same location in both for one shared problem: use one
  wording and one location rule for both games (section e). For a kind one
  game reads, that game's problems are used unmarked.
- **Keys.** `UDExtSource` lists a block's keys as `keysOfKind:game:` with
  both games, each name once (single player's first); `namesOfPart:ofKey:`
  asks each game's `keyNamed:ofKind:game:` and its `names`, or
  `namesOfValueKind:game:` of the part's kind. So: one `UDExtKey` per game
  where the games' kinds or tables differ (the data already lists them so),
  and `names` set from the key's table.
- **Value kinds.** The editor treats a kind from `VehicleType` on (enum
  order) as a name when making a new row's default value, and checks `Int`,
  `Bool`, `Float` values; the language server treats `NameList`,
  `ForcePowerLevels` and `Skins` as `|` lists; both look `Effect` values up
  in `effects/`, and use `+[UDExtSource folder:extension:ofBlocksNamedBy:]`
  for `NPC`, `Saber`, `VehicleWeapon`, `SiegeClass`, `SiegeTeam`.
- **V5 and ST3** (in `UDExtSource.m`, ours): for a vehicle file given the
  other files, every entry whose key's kind is `VehicleWeapon` with a
  non-empty value is looked up among the vehicle weapon blocks; for a team
  file that is read, `class1`, `class2` … of its first `Classes` group, to
  the first missing or valueless one, among the class names.
- **Siege structure.** `UDExtSource` uses the class file's `ClassInfo`
  group's `name` pair, and the team file's own `name` pair, as the block
  name; sections are the file's own group (when it has pairs) and every
  group depth first; `placeAt:` uses the groups' brace tokens and ranges.

## (g) The data file, `Data/extdata.json`

- `valueKinds`: the `UDExtValueKind`s in enum order, each with what its value
  is. `valueKindTables`: for each kind that takes names, the table of each
  game (`sp`, `mp`) — `+namesOfValueKind:game:`.
- `readModes`: the read modes of section (c), described.
- `limits`: `tokenBytes` (1023), `maxBlades` (8), `siegeClassesPerTeam`
  (127), `joinedFolderBytes` (per kind and game), `fileListBytes`,
  `siegeFileBytes` (class 4096, team 2048, map 16384).
- `fileKinds`: each kind's folder and extension (or file) and games.
- `vehicleKeys` (176), `vehicleWeaponKeys` (25): `name`, `kind`, `games`,
  `table` (`vehicleTypes` for `type`, else null), `default` (null: not
  given), `description`. `vehicleDeferredKeys`: the weapon keys the game sets
  after the block.
- `saberKeys`: `name`, `games`, `kind`, `table`, `read` (per game),
  `description`. A key appears twice, once per game, where the games read it
  as different kinds or from different tables; else once.
- `npcKeys`: the same, and `check` per game (`atLeast`, `above`, or `from`
  and `to`; null for none). `read` may be `rgba`, `scale`, `axisScale`,
  `family` (single player's blade keys). `npcForcePowerKeys`: the force power
  keys — one `Int` key per name of each game's `forcePowers` table, a name in
  both games' tables being one key for both, single player's names first,
  then multiplayer's others; `read`, `levels`, `description`.
  `npcSaberFamiliesSP`: the single player blade key prefixes in the order
  they are tried, with their read mode and kind.
- `weaponsDatKeys`, `itemsDatKeys`: `name`, `read`, `maxLength` (the most
  bytes a value may have; null for no limit), `table`, `range`, `kind`,
  `namesBlock`, `description`.
- `siegeKeys`: `file` (`class`, `team`, `map`), `group` (`file`,
  `ClassInfo`, `Classes`, `Teams`, `team`, `Objective`), `name`, `kind`,
  `table`, `description`.
- `tables`: each table's `description` (ours) and `names` (in the games'
  order).

`UDExtKey`s are made from these in order: `name`; `valueKinds` = [`kind`];
`summary` = `description`; `games` from `games`; `names` = the table's
names, or nil. The NPC keys are `npcKeys` then the force power keys. The data
must be compiled into the library (a library has no resource bundle of its
own on both platforms): for example by a script that generates a `.inc`
from the JSON, run when the JSON changes.

The tests rely on: `type` of kind `VehicleType` with `VH_WALKER`;
`armorLowFX` single player's only; multiplayer's animations containing
`BOTH_VS_IDLE`; `saberType` with `SABER_STAFF`; `saberColors` with
`purple`; multiplayer's `playerTeam` with `NPCTEAM_ENEMY`, single player's
with `TEAM_ENEMY`; `missileFuncName`'s table with `blaster_func`; siege
`weapons` with `WP_THERMAL`, `holdables` with `HI_BINOCULARS`; more than 50
NPC keys, `rank` and `health` among them.
