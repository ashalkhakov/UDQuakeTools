# Game profiles

A game profile says what a game, or a mod, is made of: the engine whose
file system and renderer it has, the decls it registers and the folders
they are read from, and which of its files are in which format. Quarry's
games are profiles; a mod that mixes them writes its own, and Quarry
reads it with no change to Quarry.

A workspace's `.qworkspace` names its profile in `"game"`:

```json
{ "game": "quake3", "fs_basepath": "/Games/Quake3", "fs_game": "mymod" }
```

`"game"` is one of the built-in profiles, or the path of a profile file,
relative to the project's folder (the one the `.qworkspace` is in):

```json
{ "game": "mymod.json", "fs_basepath": "/Games/Spearmint", "fs_game": "mymod" }
```

**Editor > Workspace Settings… > Game** picks it: a built-in profile from the
list, or **Choose…** for a profile file. Under the settings it says the
profile's name, or why it does not load. A workspace whose profile does not
load does not start, and says why.

## The built-in profiles

| `"game"` | Engine | Decls | Files |
|---|---|---|---|
| `doom3` | Doom 3 | Doom 3's 15 decl types, from `materials/`, `skins/`, `sound/`, `def/`, `fx/`, `particles/`, `af/`, `newpdas/` | `script/*.script`, `guis/*.gui` |
| `quake3` | Quake 3 | shaders, from `scripts/` | Team Arena's menus, `animation.cfg`, skins, arenas |
| `rtcw` | RTCW | shaders (iortcw's), from `scripts/` | the menus (`ui/`, `ui_mp/`), a map's `.ai` and `.script` |
| `jka` | Jedi Academy | shaders (Jedi Academy's), from `shaders/` | the menus (`ui/`, `ui/jamp/`), effects, ext_data and siege files, ICARUS scripts |
| `quake1`, `quake2`, `daikatana` | each its own | none: these games' paks open in Pak Manager, but there is no workspace of them yet | |

Each is a JSON file in the repository,
[`Sources/Libraries/UDCommon/Games/`](../Sources/Libraries/UDCommon/Games/):
read one to start a profile of your own. `Scripts/gen-game-profiles.py`
compiles them into Quarry after a change.

## A profile file

```json
{
    "extends": "quake3",
    "name": "My Mod",
    "declTypes": [
        { "type": "shader", "format": "quake3" },
        { "type": "entityDef", "format": "doom3" },
        { "type": "articulatedFigure", "format": "doom3" },
        { "type": "sound", "format": "doom3" }
    ],
    "declFolders": [
        { "folder": "scripts", "extension": ".shader", "type": "shader" },
        { "folder": "def", "extension": ".def", "type": "entityDef" },
        { "folder": "af", "extension": ".af", "type": "articulatedFigure" },
        { "folder": "sound", "extension": ".sndshd", "type": "sound" }
    ],
    "files": [
        { "folder": "ui", "extension": ".menu", "format": "quake3.menu" },
        { "folder": "script", "extension": ".script", "format": "doom3.script" },
        { "folder": "effects", "extension": ".efx", "format": "jka.efx" },
        { "extension": ".efx", "format": "jka.efx", "list": false }
    ]
}
```

### The keys

- **`extends`**: a built-in profile, or another profile file (relative to
  this one's folder). The profile starts as that one, and **each key this
  one has replaces that one's whole**: a profile with `"files"` has its own
  files and none of its base's. To keep some of the base's, copy them in.
- **`name`**: what the settings show.
- **`engine`**: `doom3`, `quake3`, `rtcw`, `jka`, `quake1`, `quake2` or
  `daikatana`. It decides the file system's search paths, the renderer and
  the images (a Spearmint mod's is `quake3`).
- **`fileSystem`**: the defaults of the settings the `.qworkspace` leaves
  out: `"gamedir"` (the base game's folder, `baseq3`) and
  `"pakFileExtension"` (`pk3`, no dot). A built-in profile is where its
  game's are (each has both); a profile file with neither `"extends"` nor
  one of them has its engine's built-in profile's.
- **`detect`**: what Pak Manager tells a game's paks by, besides its
  `"gamedir"`, its `"pakFileExtension"`, its decl folders' files and its
  `"files"` with a folder: `"gamedirs"`, other folders its own paks are in
  (a mission pack's, `missionpack`); `"pakPrefixes"`, what its paks' names
  start with (`mp_pak`); `"pakFormat"`, an archive format only its paks
  are in; `"files"`, entries as `"files"`' (`"folder"`, `"extension"`,
  `"name"`) for files only it has (Quake 2's `.wal`). Only the built-in
  profiles are asked.
- **`declTypes`**: the decl types the decl manager registers, each a
  `"type"` and the `"format"` it is read in:

  | `"type"` | `"format"` |
  |---|---|
  | `table`, `material`, `skin`, `sound`, `entityDef`, `mapDef`, `fx`, `particle`, `articulatedFigure`, `pda`, `email`, `video`, `audio`, `model`, `export` | `doom3` |
  | `shader` | `quake3`, `rtcw` or `jka`: whose shader dialect (its keywords, its surface parms, how a broken file is skipped) |

- **`declFolders`**: where decls are read from, in order: `"folder"`,
  `"extension"` (with its dot) and the `"type"` of the decls in it, which
  `declTypes` must have. A Doom 3 decl folder is read alone, not its
  subfolders, unless it has `"recursive": true`. A shader folder is read as
  its game's ScanAndLoadShaderFiles reads it.
- **`files`**: which game files are in which format, in order; the first
  entry a file matches, whose format takes it, is its. An entry has:
  - `"folder"`: the files under it, at any depth (left out: anywhere);
  - `"extension"`: with its dot (left out: any);
  - `"name"`: one file name only (`"animation.cfg"`);
  - `"format"`: see below;
  - `"list"`: whether the Decls navigator lists them (left out: it does,
    so a listed entry needs a folder and an extension). An entry with
    `"list": false` still says which format a file is in when it is opened
    from elsewhere (a search, a link, a language server's location).

  Names compare case ignored, as the games' file systems do.
- **`assets`**: where the game keeps each kind of file a field may name,
  what the reference picker lists: an object of kinds, each
  `{"folders": [...], "extensions": [...]}` (the files under a folder at
  any depth, the extensions with their dots). The kinds are `"image"`,
  `"model"`, `"sound"`, `"video"`, `"gui"` and `"program"` (a program's
  name is its path under its folder, `interaction.vfp`). A kind left out
  of a profile's `"assets"` has nothing to pick; a profile file without
  `"assets"` (and no `"extends"`) has its engine's built-in profile's.
  ```json
  "assets": {
    "sound": { "folders": ["sound", "music"], "extensions": [".wav", ".ogg"] }
  }
  ```

### The file formats

| `"format"` | What the file gets |
|---|---|
| `doom3.script` | idScript's mode and language server |
| `doom3.gui` | the GUI editor |
| `quake3.menu`, `rtcw.menu`, `rtcw.mpmenu`, `jka.menu`, `jka.mpmenu` | the menu editor, its menus run in that game's dialect (single player's or multiplayer's), its lists looked in first, then those of the profile's other menu formats, in its order; never a dialect the profile does not name |
| `quake3.animation`, `quake3.skin`, `quake3.arenas` | the animation, skin and arena editors |
| `rtcw.ai`, `rtcw.script` | RTCW's script mode and language server (`rtcw.script` takes a map's scripts, `maps/…`) |
| `jka.efx` | the effect editor, its mode and language server |
| `jka.extdata` | the ext_data table editor (it takes the files the games read: `.npc`, `.sab`, `.veh`, `.vwp`, `weapons.dat`, `items.dat`, siege classes, teams and maps) |
| `jka.icarus`, `jka.ibi` | ICARUS's mode and language server, Compile Script (`jka.icarus` takes `scripts/…/*.txt`; a `.IBI` opens as its source) |
| `text` | plain text |

A file no entry matches is UDCode's by its extension. A format Quarry has
not, or a mistake in the file, is said when the workspace starts.
