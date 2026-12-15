# UDQuakeTools in UDCode

Quarry and Pak Manager are one UDCode extension, `ashalkhakov.udquaketools`
(`UDQuakeTools.bundle`, built from `Sources/Quarry`). There is no app of
their own: UDCode is the window, its tabs, its text editor, its debugger and
its Extensions window, and the extension brings the rest. UDCode's
[docs/extensions.md](https://github.com/ashalkhakov/UDCodeKit/blob/master/docs/extensions.md)
says what an extension can do; this says what this one does with it.

## A Quarry workspace

A window whose folder has a `.qworkspace` in it is a Quarry workspace
(`UQExtension -projectOfWorkbench:`, a `UQProject`); any other window is
UDCode's as it was. The `.qworkspace` names the game profile (`"game"`: a
built-in game's, or a mod's own file, which says the decls and the formats
of its files; [Game profiles](PROFILES.md)), the game's install (its
`fs_basepath`), the mod (`fs_game`), where edits are saved (`fs_savepath`),
and the game to run. **Editor > Workspace Settings…** edits it; **Editor >
New Quarry Workspace…** writes one into a folder.

The workspace starts the game's file system and decl manager once, in the
background, and then:

- **The Decls navigator** (the Quarry icon in the navigator's bar) lists
  every declaration, GUI and script the game has, loose or in its paks, as
  the engine reads them: a later pak overrides an earlier one.
- **Its file system is UDCode's.** A decl is `quarry:/<type>/<name>`, a game
  file `quarry:/file/<path>`; UDCode opens, saves and searches them through
  the extension (`UDFileSystemProvider`), and an edit goes to the savepath,
  never into a pak. A file's CRLF line endings are kept.
- **Find in Decls…** searches the decls' text.

## Documents and editors

What the game edits structurally is a custom document (VS Code's
`CustomEditorProvider`): the model is Quarry's, and UDCode holds it.

| Opened | Its document | Its editor |
|---|---|---|
| A material, particle, FX, articulated figure, entityDef, mapDef, PDA, sound shader, skin, table or (idTech 3) shader | `UQDeclDocument`: the decl as Core Data objects, through the decl manager and the decl store (`UDDeclIncrementalStore`); undo is its context's | the decl's editor, with its inspector panes |
| A GUI (`.gui`) | `UQSourceDocument`: its text, which the canvas edits | the GUI editor; its windows in the left pane, its inspectors on the right |
| (Quake 3) A Team Arena menu file (`.menu`) | `UQSourceDocument`: its text, which the canvas edits | the menu editor: its menus running, or one designed on a canvas; its inspectors on the right |
| (Quake 3) A player model's `animation.cfg`, a `.skin`, an arena file (`scripts/arenas.txt`, `.arena`) | `UQSourceDocument`: its text, which the tables edit a token or a line at a time | the config's editor: its values in tables |
| (Jedi Academy) An effect file (`.efx`) | `UQSourceDocument`: its text, which the inspector and the primitives' list edit a token or a group at a time | the effect editor: the effect playing on a floor, its primitives on a timeline; its keys and flags in the inspector |
| (Jedi Academy) An ext_data file (`.npc`, `.sab`, `.veh`, `.vwp`, `weapons.dat`, `items.dat`) or a siege file (`.scl`, `.team`, `.siege`) | `UQSourceDocument`: its text, which the tables edit a token or a line at a time | the ext_data editor: its blocks, the chosen one's keys and values in a table, the names a value may be to pick from |
| A pak (`.pk4`, `.pk3`, `.pak`) | `UQPakDocument` | Pak Manager's browser |
| A script, a `.shader` file, or any other decl | UDCode's own text document | UDCode's editor, idScript's, the shader's or idDecl's mode |
| (RTCW) A map's `.ai` or `.script` | UDCode's own text document | UDCode's editor, the RTCW Script mode (`wolfscript`) |

`UQEditorHost` puts a Quarry editor in a UDCode tab: its navigator panes in
a split on the left, its inspector panes in UDCode's inspector, its issues
in the tab's Issues. **View > Open as Text** shows a custom document's text
(a decl as it would be saved, a GUI's source); typed there, it is one edit
of the document.

The Editor menu has the workspace's commands (New Declaration…, New PDA…,
New Skin…, Test Declaration, Compile Script, Find in Decls…, Workspace Settings…) and the
front editor's (the GUI editor's grid and zoom).

## Scripts: the language server and the debugger

idScript's mode (`UDCodeExtension/Resources/LanguageInfo.plist`) has
`udscript-lsp`, which the bundle carries, for its language server: it takes
`file:` and `quarry:` documents, so a script inside a pak has completion,
hover and Jump to Definition too. **Run** starts the game (`UQBuildSystem`);
debugging starts it under `udscript-dap` (`UQScriptDebugger`), with the
breakpoints set in loose scripts and in paks alike. See
[Debugging scripts](debugging.md).

A file's mode is the project's to say (`UQProject`'s `-languageModeOfURL:`,
`UDFileSystemProvider`'s): in an RTCW project a map's `.ai` and `.script` are
in the RTCW Script mode and its other `.script` (`animations/*.script`) plain
text; elsewhere a `.script` is idScript's. A loose `file:` document goes by
its extension (a `.script` is idScript's, an `.ai` RTCW's). The RTCW mode's
server is `udscript-lsp --language rtcw` (`UDWolfScriptLanguageServer`): what
the game's parser stops at and what its actions say running there (the
map's entities, the sound scripts, the models' animations, the game's
files: `UDWolfScriptWorld`) as diagnostics, completion of the events,
actions and each action's params, hover, and the definitions of `trigger`
and of what a param names; its outline (`outline-wolfscript.scm`) is the blocks and their
events.

In a Jedi Academy project an `.efx` file is in the Jedi Academy Effect mode
(`efx`, highlighted by `tree-sitter-efx`); its server is `udscript-lsp
--language efx` (`UDEffectLanguageServer`): what single player and
multiplayer print reading it as diagnostics, completion of the keys, value
groups, flags and effects a place takes, hover, and the definitions of the
effects `playfx`, `emitfx`, `impactfx` and `deathfx` name; its outline
(`outline-efx.scm`) is the primitives and their value groups.

In a Jedi Academy project its ext_data files (NPCs, sabers, vehicles,
vehicle weapons, single player's `weapons.dat` and `items.dat`) and siege
files (classes, teams, maps' `.siege`) are in the Jedi Academy Data mode
(`extdata`, highlighted by `tree-sitter-extdata`); its server is
`udscript-lsp --language extdata` (`UDExtDataLanguageServer`): what each
game that reads a file prints reading it as diagnostics, with what they
print looking for a vehicle's weapons and a team's classes in the other
files; completion of the keys a block takes and the names a value can be;
hover; and the definitions of the sabers, NPCs, vehicle weapons, siege
classes and teams, and effects a value names. Its outline
(`outline-extdata.scm`) is the blocks (weapons.dat's and items.dat's by
their first key's value) and the groups in them.

In a Jedi Academy project its ICARUS scripts, the sources under `scripts/`
(`.txt`) and the compiled `.IBI` files, are in the ICARUS mode (`icarus`,
highlighted by `tree-sitter-icarus`); its server is `udscript-lsp
--language icarus` (`UDIcarusLanguageServer`): IBIze's errors as
diagnostics, and warnings for a `set` key the game doesn't have or a value
outside the key's table; completion of the commands, the words an argument
takes, `set`'s keys and values, the tasks, signals, variables, scripts,
sounds and files there are; hover; and the definitions of the scripts,
tasks, variables and signals a call names. Its outline
(`outline-icarus.scm`) is the `affect` and `task` blocks. Saving a source
writes its `.IBI` beside it, compiled as IBIze compiles it (Compile Script
does it on demand, IBIze's problems in Issues); an `.IBI` opens as the
source decompiled from its blocks and is saved only where that compiles
(Compile Script saves it where it does, IBIze's problems in Issues).

## What the bundle carries

The libraries (`Sources/Libraries`), LSPServerKit (its pinned release), and
the tools it starts:
`udscript-lsp`, `udscript-dap`, `udpaktool`. What UDCode has (GNUstep and
its Core Data, FreeCoreData; UDCodeKit, UDPieceTable, LSPKit) is never
carried: the running UDCode's is used, so there is one copy of each in the
process. On GNUstep, FreeCoreData is the stack's (gnustep-patches carries it
since 2026.10.20.45).

## Packages and updates

`Scripts/udcx.sh` packages the bundle for each platform as a `.udcx`;
gnustep-release-actions runs it (`.github/release/udcode.conf`) and writes
beside each package the feed UDCode updates the extension from,
`ashalkhakov.udquaketools-<platform>.json`, which `package.json`'s
`updates` names. The same release also carries UDCode with the extension in
it (`UDCODE_PACKAGE`): UDCode's own package, the `.udcx` in its
`Resources/Extensions`, installed the first time UDCode starts.

The extension's version is the release tag's; `package.json`'s `engines`
says which UDCode it needs, and `.github/pins.env`'s `UDCODEKIT_VERSION`
which UDCode's SDK it builds against. Move them together.

## Tests

`Tests/Extension` tests what UDCode calls: the project, the provider, the
custom documents and the editors' host. `Tests/Quarry` drives the editors
through the extension, in `UQTestWindow`, a window that is UDCode's
workbench as far as the extension asks one.
