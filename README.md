# UDQuakeTools

[![Build](https://github.com/ashalkhakov/UDQuakeTools/actions/workflows/build.yml/badge.svg)](https://github.com/ashalkhakov/UDQuakeTools/actions/workflows/build.yml)

The tools to make a Doom 3 mod, for **macOS, Linux and Windows**, as an
extension of [UDCode](https://github.com/ashalkhakov/UDCodeKit). Quarry opens a game
install or a mod, finds every declaration in it, loose or inside its paks,
and edits them in editors of their own: materials lit as the game lights
them, particles and FX playing as the game plays them, GUIs that run and
can be laid out on a canvas. Scripts are written with completion and debugged
in a running game. What you change is saved into your mod, and the game's own
files are left as they are.

The editors are the ones id shipped with Doom 3 (the Windows-only MFC tools in
`neo/tools`), rebuilt in Objective-C and AppKit. Where the engine's code
decides how something looks or behaves, that code is ported, so a material,
particle or GUI looks and runs in the editor as it does in the game.

| | macOS | Linux (GNUstep) | Windows |
|---|:---:|:---:|:---:|
| The main menu in the GUI editor's design | ![The GUI editor on macOS](Screenshots/quarry-gui-macos.png) | ![The GUI editor on GNUstep](Screenshots/quarry-gui-gnustep.png) | ![The GUI editor on Windows](Screenshots/quarry-gui-windows.png) |
| A material, lit as the game lights it | ![The material editor on macOS](Screenshots/quarry-material-macos.png) | ![The material editor on GNUstep](Screenshots/quarry-material-gnustep.png) | ![The material editor on Windows](Screenshots/quarry-material-windows.png) |
| A particle system playing | ![The particle editor on macOS](Screenshots/quarry-particle-macos.png) | ![The particle editor on GNUstep](Screenshots/quarry-particle-gnustep.png) | ![The particle editor on Windows](Screenshots/quarry-particle-windows.png) |

![The script debugger, stopped in Mars City](Screenshots/quarry-debugger-macos.png)
*The script debugger, stopped at a breakpoint as Mars City starts (macOS).*

## Get it

Download from [Releases](https://github.com/ashalkhakov/UDQuakeTools/releases/latest)
either UDCode with the tools in it, or the extension alone for the UDCode
you have:

| Platform | UDCode with the tools | The extension alone |
|---|---|---|
| macOS | `UDCode-UDQuakeTools-macOS-*.zip` | `udquaketools-*-darwin-arm64.udcx`, `…-darwin-x64.udcx` |
| Linux x86_64 | `UDCode-UDQuakeTools-*-x86_64.AppImage` | `udquaketools-*-linux-x64.udcx` |
| Windows x64 | `UDCode-UDQuakeTools-*-win64-portable.zip` | `udquaketools-*-win32-x64.udcx` |

UDCode with the tools is UDCode as its own release has it, the extension
installed the first time it starts. The extension alone goes into UDCode
(0.22 or later) with **UDCode > Extensions… > Install from Package…**, and
loads the next time UDCode starts. Either
way the extension then updates itself from this repository's releases, and
UDCode from its own.

Open a folder with a `.qworkspace` in it (or make one: **Editor > New Quarry
Workspace…** on a folder) and the window is a Quarry workspace: the Decls
navigator on the left, the decls and GUIs in editors of their own, the
scripts in UDCode's editor with their language server. A pak (`.pk4`,
`.pak`, `.pk3`) opens in Pak Manager's browser in a tab of its own.

A mod that mixes the games' systems (Doom 3's entity defs on a Quake 3
engine, Jedi Academy's effects beside them) writes a [game profile](docs/PROFILES.md)
of its own, a JSON file naming its decls and which of its files are in
which format, and its workspace names it: no change to Quarry.

The AppImage is built on Ubuntu 22.04, so it needs glibc 2.35 or later and a
desktop's usual libraries (fontconfig, X11, OpenGL). Where there's no FUSE,
`./UDCode-UDQuakeTools-*.AppImage --appimage-extract-and-run` runs it anyway.
The Windows zip isn't signed yet: if SmartScreen says it protected your PC,
choose **More info**, then **Run anyway**.

Every push also uploads builds to its [Actions run](https://github.com/ashalkhakov/UDQuakeTools/actions).
To build from source, see [Building](docs/building.md); how the extension
sits in UDCode, [UDCode](docs/UDCODE.md).

## What's in it

| | What it's for |
|---|---|
| **Quarry** | Browse, search and edit a game's or mod's declarations, GUIs and scripts, and debug the scripts |
| **Pak Manager** | Open, extract and make archives: Quake's PAK, Daikatana's PAK, PAK2, PK3 and PK4, each in a tab of its own |
| `udpaktool` | Lists and extracts archives from the command line |
| `udscript-lsp`, `udscript-dap` | idScript's language server and debug adapter, which the extension starts for itself |

| Pak Manager on macOS | Pak Manager on Linux (GNUstep) | Pak Manager on Windows |
|---|---|---|
| ![Pak Manager on macOS](Screenshots/pakmanager-mac.png) | ![Pak Manager on GNUstep](Screenshots/pakmanager-gs.png) | ![Pak Manager on Windows](Screenshots/pakmanager-windows.png) |

## What Quarry does

- **A workspace over a game.** Open Doom 3, Resurrection of Evil or a mod
  folder. Quarry reads the game's paks as the engine does, a later pak
  overriding an earlier one, and lists every declaration, GUI and script
  in one outline you can filter and search. An edit is saved to your mod's
  folder (`fs_savepath`), never into the paks.
- **An editor for each declaration type**, each with its own Issues tab
  listing what the game wouldn't find or would refuse:
  - **Materials:** keywords and stages, with a preview of the material on a
    square lit as the game's ARB2 interaction pass lights it.
  - **Particles and FX:** every stage parameter, with the system playing in
    a preview as the engine plays it.
  - **Articulated figures:** bodies and constraints, the joints taken from the
    model.
  - **entityDefs and mapDefs:** what they inherit and override.
  - **PDAs** with their emails, audio logs and videos, plus sound shaders,
    skins and tables.
  - **Shaders** of Quake 3, Return to Castle Wolfenstein and Jedi Academy:
    keywords, surfaceparms and stages, each game's own keywords for its
    shaders only, read as that game's ParseShader reads them, with the
    shader playing on a square as the game's renderer draws it (its
    deforms, waves, texture coordinate mods and animated maps) and each
    stage's image as the game loads it. A shader's text, and a `.shader`
    file, are highlighted by a grammar of their own.

  Anything else opens as highlighted text with Test Declaration. A
  declaration is written back the way the engine wrote it, untouched text
  byte for byte.
- **A GUI editor.** The `.gui` runs on the game's clock, its scripts and
  events working and the mouse and keys going to it, so the main menu or a
  PDA is fully interactive. In Design mode, windows are selected, moved and
  sized on a canvas with handles and a grid. A timeline takes the GUI to
  any moment, and the windows' properties and scripts are edited in
  inspectors.
- **A menu editor for Team Arena, Return to Castle Wolfenstein and Jedi
  Academy.** Each game's menus are read and run as that game does it (single
  player's and multiplayer's apart where they differ: `ui_mp/` and
  `ui/jamp/` are multiplayer's). A `.menu` file runs with the list it is in
  (`ui/menus.txt`, `ui/ingame.txt`, `ui/hud.txt`, or the game's own), its scripts, focus and
  keys working as in the game. It runs under the game's cursor, with the
  configs' key bindings (`default.cfg`, `q3config.cfg`, `autoexec.cfg`), so
  the controls menus show and change keys. In Design mode, the open menu's
  items are selected, moved and sized on a canvas, and their keywords are
  edited in the inspector. Items can be added, cut, copied, pasted and
  deleted (the Edit menu, the Delete key, or a right click), and Tab goes
  from one to the next. Each edit rewrites only those tokens or lines in the
  file, and is undone as one.
- **Quake 3's configs, as tables.** A player model's `animation.cfg` shows
  its parameters (sex, footsteps, head offset, fixed legs and torso) and
  its animations' frames, each beside the frames and timing the game makes
  of them, and adds the Team Arena animations a model lacks. A `.skin`
  lists its surfaces and shaders, and notes the lines the game skips. An
  arena file (`scripts/arenas.txt`, `scripts/*.arena`) lists its arenas,
  the chosen one's keys and values, and its map's levelshot. Each is read
  as the game reads it, with what the game prints in Issues. Each edit
  rewrites only its tokens, is undone as one, and Editor | Source shows the
  text.
- **Return to Castle Wolfenstein's scripts.** A map's `.ai` (its AI
  characters') and `.script` (its entities') are read as the game reads
  them, single player's and multiplayer's (`mp_*`) alike, and what the game
  stops at is in Issues as you type. So is what it says running each
  action, as its action functions do, with the map (`maps/<map>.bsp`), the
  sound scripts and the characters' models the project has: a param
  missing, a word it ignores, a number it reads as 0, a marker, character,
  entity or item no one has, a sound, music, camera or map that isn't
  there, an animation the character's model lacks, params past the 63
  characters an AI script keeps, a block whose character or entity the
  map lacks. They are highlighted, their outline lists the blocks and
  their events, completion offers the events a block takes, the actions an
  event takes, after `trigger` the map's blocks and their trigger events,
  and for each param what it can be (its words, the map's markers,
  characters and entities, the items, sounds, cameras, maps, the
  character's animations, a condition's values). Hover gives an event's or
  action's syntax, and a param's kind and what it names; Jump to Definition
  goes from `trigger <name> <event>` to that block's event, from a
  character or entity to its block, from a sound to its sound script, from
  an animation to its line in the model's `wolfanim.cfg`, and from a file
  to the file.
- **A Jedi Academy effect editor.** An effect file (`effects/*/*.efx`)
  plays as the game plays it, on a floor you can turn around and zoom into,
  using the game's own shaders. Its primitives are lanes on a timeline;
  click a lane to choose one, or drag along it to scrub. A time is always
  the same frame, and New Take plays it again with other random numbers.
  The inspector shows the chosen primitive as the shader editor shows a
  stage: groups of fields for what its type is made with (count, life,
  origin, velocity, a range's min and max, a vector's x, y and z), colour
  wells for its rgb, its value groups' start, end and flags, its flags and
  spawn flags ticked, and its shaders (with their pictures), models,
  sounds and effects in lists picked from the game's. Primitives are added
  from the game's types, duplicated and taken out. Every edit plays at once
  and rewrites only its tokens, and is undone as one. The file is read as
  single player and multiplayer each read it, their words and physics
  chosen with a menu, and what either game prints is in Issues as you type.
  In the text the effects have their own mode, with an outline of the
  primitives, completion, hover, and Jump to Definition from `playfx`,
  `emitfx`, `impactfx` and `deathfx` to the effects they name.
- **Jedi Academy's ext_data and siege files.** NPCs, sabers, vehicles and
  vehicle weapons, single player's `weapons.dat` and `items.dat`, and the
  siege classes, teams and maps are listed in the project and have their
  own mode. Each file is read as each game that reads it reads it, and what
  either game prints is in Issues as you type, along with what they print
  for a vehicle weapon or a team's class that no file has. Completion
  offers the keys a block takes and the names a value can be (the games'
  tables, and the sabers, NPCs, vehicle weapons, siege classes and teams,
  and effects there are). Hover gives a key's values and what it does, and
  Jump to Definition goes from a name to its block or effect. The editor
  shows a file's blocks (a siege file's groups) and the chosen one's keys
  in a table, a value's parts a column each, with what the key does and
  the names its value may be to pick from; keys (found by typing part of
  their names) and blocks are added and taken out, each edit writing its tokens alone, one Undo.
- **Jedi Academy's ICARUS scripts.** The sources under `scripts/` and
  the compiled `.IBI` files are listed in the project and have their own
  mode. Saving a source compiles it, as IBIze does, into the `.IBI`
  beside it, byte for byte what IBIze writes; **Editor > Compile Script**
  does it on demand and puts what IBIze says in Issues. An `.IBI` with no
  source opens as the source made of its blocks, and saving it (or Compile
  Script) compiles it again. As you type, IBIze's errors are in Issues, with a warning for
  a `set` key the game doesn't have or a value not in its table. Completion
  offers the commands, the `set` keys and their values, the tasks,
  signals, variables, scripts, sounds and files there are; hover tells what
  a command or key does; Jump to Definition goes from a script's name to
  its file, and from a task, variable or signal to where it is made.
- **A script editor and debugger.** `.script` files get highlighting, parse
  errors as you type, completion of events and functions with their
  arguments, help on hover, and Jump to Definition across the mod. Run starts
  the game with your breakpoints set, and when it stops you get:
  - the threads and their call stacks;
  - the variables, with `self` opening to its fields;
  - expressions in watches, hovers and the console;
  - conditional breakpoints and logpoints;
  - step over, into and out, and Run to Cursor.

  See [Debugging scripts](docs/debugging.md).
- **Pickers and an expression editor.** Wherever a name is typed (a
  material, image, table, sound, model, skin, entityDef or font) a picker
  lists what the game has, at once even for a retail install's 13,000
  materials and images. A material's registers and a GUI's conditions open
  in an expression editor, checked as the engine parses them.

## Limitations

- **Doom 3 and its expansion only.** Quake 4 and other idTech 4 games are on
  the roadmap. Pak Manager opens archives from Quake, Quake II, Quake III and
  Daikatana, but Quarry edits only Doom 3's declarations.
- **No 3D previews and no map editing yet.** Models, lights and articulated
  figures in motion need a running engine, through a planned edit bridge.
  Maps are DarkRadiant's job.
- **The full script debugger needs our fork of dhewm3**
  ([ashalkhakov/dhewm3](https://github.com/ashalkhakov/dhewm3)): a dhewm3 for
  mod authoring, kept up to date with dhewm3. Stock dhewm3 1.5.5 can be
  debugged too, but without stopping at script errors, other threads'
  variables, entities' spawn args, setting variables or jumping.
- **On Linux and Windows** UDCode runs on GNUstep, patched by
  [gnustep-patches](https://github.com/ashalkhakov/gnustep-patches) until the
  fixes are upstream; UDCode's AppImage and Windows packages carry it.

The plan, editor by editor: [ROADMAP.md](ROADMAP.md).

## Layout

| Path | What |
|---|---|
| `Sources/Libraries/` | The libraries, bottom up: `UDIdLib` (idLib, ported), `UDCommon` (the engine's file system and decl manager, ported), `UDArchives`, `UDImages`, `UDDecls`, `UDRenderer`, `UDMenus` (Team Arena's, RTCW's and Jedi Academy's menus, ported), `UDConfigs` (Quake 3's animation.cfg, skins and arenas, read as the game reads them), `UDWolfScripts` (RTCW's AI and entity scripts, read as the game reads them), `UDEffects` (Jedi Academy's effect files, read and played as the game reads and plays them), `UDExtData` (Jedi Academy's ext_data and siege files, read as the games read them), `UDIcarus` (Jedi Academy's ICARUS scripts, compiled as IBIze compiles them and decompiled), `UDUI` (the GUI code, ported), `UDGUIEditor`, `UDScripts`, `UDWorkspace` |
| `Sources/Quarry/` | The extension, `UDQuakeTools.bundle`: `Extension` (what UDCode calls: the project, the custom documents, the editors' host, the Editor menu, running and debugging), and Quarry's parts in folders: `Model`, `Documents`, `Window`, `Editors`, `Preview`, `GUIEditor`, `MenuEditor` (the games' menus), `EffectEditor` (Jedi Academy's effects), `ExtDataEditor` (its ext_data and siege files), `Configs` (Quake 3's configs), `Scripts` |
| `Sources/PakManager/` | Pak Manager's archive browser, the extension's editor of a pak |
| `Sources/Tools/` | `udpaktool`; `udscript-lsp` and `udscript-dap`, on [LSPServerKit](https://github.com/ashalkhakov/LSPServerKit) (pinned in `.github/pins.env`) |
| `UDCodeExtension/` | The extension's manifest (`package.json`), its modes and highlights |
| `tree-sitter-iddecl/`, `tree-sitter-idscript/`, `tree-sitter-idshader/`, `tree-sitter-wolfscript/`, `tree-sitter-efx/`, `tree-sitter-extdata/`, `tree-sitter-icarus/` | The grammars the extension's modes highlight with (decls, scripts, idTech 3 shaders, RTCW's scripts, Jedi Academy's effects, its ext_data and siege files, its ICARUS scripts) |
| `Tests/` | Each library's unit tests; `Tests/Extension` the extension's; `Tests/Quarry` drives the editors through the extension, in a window standing in for UDCode's |
| `docs/` | Building, UDCode, debugging scripts |
| `.github/release/udcode.conf` | How the extension is packaged, and UDCode with it |

The text editor, the tabs, the debugger views and the window are
[UDCode](https://github.com/ashalkhakov/UDCodeKit)'s.

## Documentation

- [Building](docs/building.md): Xcode, make on GNUstep (Linux, and Windows in
  MSYS2), the tests, the packages
- [UDCode](docs/UDCODE.md): what the extension gives UDCode, and how
- [Debugging scripts](docs/debugging.md): setting up a game to debug, what
  works with stock dhewm3 and with our fork
- [Roadmap](ROADMAP.md): every editor, done and to do

## License

GPL 3.0 or later (`LICENSE`). The code ported from Doom 3 (idLib, the file
system, the decl manager, the GUI code, the parsers and the renderer's
passes) comes from the Doom 3 GPL source, which is GPLv3 with id Software's
additional terms; see those files' headers.
