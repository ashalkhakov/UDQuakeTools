# Design

UDQuakeTools' objects are designed by their responsibilities (Wirfs-Brock
and Wilkerson's Responsibility-Driven Design; Wirfs-Brock and McKean,
*Object Design: Roles, Responsibilities, and Collaborations*). Each
responsibility, something an object knows, does or decides, has one owner:
the object that holds the information it needs. Others ask that object;
they do not work it out again.

Much of the code is the engines' own, ported (Doom 3's idLib, file system,
decl manager, GUIs and GUI editor; Quake 3's, Team Arena's, RTCW's and Jedi
Academy's readers). A port keeps the engine's objects and their
split of the work, so that it can be checked against the engine line by
line; what is not in the engine (where a token is, an edit, a preview) is
added beside it, by the same rules.

## Roles

| Role | Here |
|---|---|
| **Information holder** knows facts and answers questions about them | a file as the game reads it (`UDEffectFile`, `UDWolfScript`, `UDAnimationConfig`, `UDSkin`, `UDInfoFile`, `UDExtFile`, `UDSiegeFile`, `UDExtSource`, a menu's `UDMenuWindow`s), its parts (`UDGPGroup`, `UDGPValue`, `UDConfigToken`, `UDExtBlock`, `UDExtEntry`, `UDExtKey`, `UDSiegeGroup`, `UDSiegePair`, `UDExtPlace`, `UDEffectTemplate`, `UDPrimitiveTemplate`), the decls' managed objects (`UDDecl*`), `UDArchive`, `UDGame`, `UDGameProfile`, `UQFileFormat`, a language's words (`UDEffectDialect`, `UDWolfScriptLanguage`, `UDMenuDialect`, `UDMenuScriptCommand`, `UDMenuCvar`), a menu script's statements (`UDMenuScript`) |
| **Structurer** keeps objects and the links between them | `idFileSystem` (the search paths and paks), `idDeclManager` (the decls by type and name), `UDGameWorkspace` (a game's settings and engine), `UDMenuDisplay` (the menus loaded), `UDArchiveEditor` (a pak's working copy), `UQProject` (a window's project and its URLs), `UDPathTree` |
| **Service provider** does one kind of work on request | the ported parsers (`idLexer`, `idParser`, `UDShaderParser`, `UDMaterialParser`, `UDMenuSource`), the ext_data readers (`UDExtTokenizer`, `UDExtBlockReader`), the effects' reader (`UDGPGroup`'s reading), the renderers (`UDShaderRenderer`, `UDSoftwareRenderer`, `UDGuiGLView`), `UDEffectSystem`, `UDEffectFloor`, `UDDeclTextChecker`, `UDScriptIndex`, `UDZipWriter` |
| **Coordinator** runs a process by asking others, deciding little | the players (`UDGuiPlayer`, `UDMenuPlayer`, `UDEffectPreview`, `UDShaderPreview`, `UDParticlePreview`), `UQExtension`, `UQCommands`, `UQBuildSystem`, the language servers (`UDGameLanguageServer` and its subclasses) |
| **Controller** decides how a view answers the user | the editors (`UDBaseEditorViewController`, `UDStructuredTextEditorViewController` and its subclasses, `UDDeclEditorViewController` and its), `UDTransportController`, the canvases (`UDMenuCanvas`, `rvGEWorkspace`), the menu editor's Scripts pane (`UDMenuScriptsController`) |
| **Interfacer** turns objects into what a person or another program sees, and back | `UQEditorHost` (an editor in a UDCode tab), `UQSourceDocument`, `UQDeclDocument`, `UQPakDocument` (UDCode's documents), `UDDeclIncrementalStore` (Core Data over the decl manager), the timelines (`UDFXTimelineView`, `UDEffectTimelineView`), `UDEffectStageView`, the typed inspectors' views (`UDInspectorColumnView` and its groups, rows, fields, wells, pop-ups and check boxes; the effect editor's and the menu editor's) |

## Where a responsibility goes

- **Reading a file as the game reads it** is a port of the game's reader, in
  the library of its format, failure paths and messages included: what the
  game prints is a problem with its place, shown in Issues. It is never
  reinvented, and where two games (or single player and multiplayer) read a
  file differently, both are ported and named (`UDEffectDialect`,
  `UDWolfScript`'s tables).
- **What a file says** is its object's: its parts, their places in the
  text, what the game makes of them (`-[UDEffectFile templateOfDialect:]`,
  `-[UDEffectTemplate primitiveOfGroup:]`, `-[UDGPGroup pairNamed:]`).
- **Editing a file** is its object's too: an edit (`-[UDEffectFile
  setValue:ofKey:inGroup:problem:]`, `-[UDSkin setField:…]`, the menus'
  `UDMenuEditing`) writes its tokens and nothing else of the text, keeps
  the object as a fresh read of the new text would be (its places moved,
  only what the edit touched read again), and returns the `UDTextEdit` for
  the view to make. It refuses, with why, what would not be read back as
  written. Nothing is re-serialized or reloaded whole for an edit.
- **What a word means** (its syntax, its summary, what it is written with
  when added) is its language's: `UDEffectWord`, `UDEffectDialect`'s
  `-wordsAt:`, `UDWolfScriptLanguage`. Completion, hover and the
  inspectors' add menus ask it (`-wordsOfGroup:`).
- **Making and finding** is the class's, or the object that holds them:
  `+[UDEffectFile fileOfText:files:]`, `-[UDGPGroup groupAtIndexPath:]`,
  `-[idDeclManager declByName:type:…]`, `+[UQSourceDocument kindOfPath:inWorkspace:]`.
- **Playing over time** is a player's: it owns the running model and its
  clock, draws each frame, and is a `UDTransportPlayable`, so the same
  transport bar drives every preview.
- **A controller** asks the model and shows what it answers. It does not
  write text itself, parse, or decide what the model decides. Its edits'
  Undo names what it changed by place (a group's index path, a key's name),
  never by an object an edit replaces.
- **A lower layer** needs nothing of a higher one: where it must call up, it
  declares a protocol the higher one adopts (`idFileAccess`,
  `UDEngineSettings`, `idWindowEditorWrapper`, `UDEffectMedia`,
  `UDEffectScene`, `UDEffectWorld`, `UDEffectFiles`).
- **A free C function** is only for what belongs to no object: a value's
  arithmetic and conversion (`UDQ*` vector math, `UDLatin1Data`,
  `UDNumberText`, `UDConfigIsInteger`), or the engine's own C where it is
  ported as C.
- **User interface** is in XIBs, loaded from the bundle; code fills data
  sources and draws what is custom.

## Cards

### Game workspace (`UDGameWorkspace`)
- **Knows:** its game profile and its settings (the paths, the mod), the
  tools' settings, its file system and decl manager once started.
- **Decides:** which profile its "game" names (a built-in one, or a
  profile file relative to the project's folder), and the defaults it
  gives the settings left out.
- **Does:** starts and shuts down its engine; makes a decl editing context
  over the shared store coordinator.
- **Collaborates with:** `idFileSystem`, `idDeclManager`, `UDGameDetectionService`.

### Game profile (`UDGameProfile`, `UDGameFileEntry`)
- **Knows:** what a game or mod is made of, as data (docs/PROFILES.md): its
  engine, its settings' defaults, its decl types and their formats, its
  decl folders, which of its files are in which format and which the tree
  lists. The built-in games' are JSON (`UDCommon/Games/`), compiled in by
  `Scripts/gen-game-profiles.py`.
- **Decides:** a profile file's keys over the one it extends (each whole),
  and whether it is well made; the entries a path matches, in order; the
  dialect a decl type is read in.
- **Makes (class):** the built-in profiles, and the one a "game" names.
- **Collaborates with:** `UDGame` (its engine), `idDeclManager` (which
  registers what it says), `UQFileFormat` (what its file formats are).

### File system (`idFileSystem`, ported)
- **Knows:** the search paths, the paks and their files, in the game's order.
- **Does:** reads a file as the game finds it; lists files under folders by extension.

### Decl manager (`idDeclManager`, ported)
- **Knows:** every decl by type and name, its text and where it is.
- **Knows (class):** the decl types a profile may name and their formats.
- **Does:** registers its profile's decl types and folders, in its order;
  parses a decl on
  demand; writes edited decls back into their files.
- **Collaborates with:** `idFileSystem`, the decl types' parsers.

### Decl store (`UDDeclIncrementalStore`) and decls (`UDDecl*`)
- **Knows (decls):** a decl's fields as Core Data objects; their codecs read
  and write the decl's text as the engine writes it.
- **Does (store):** fetches decls from the decl manager, saves a context's
  changes into it, so each open decl document is its own buffer.
- **Collaborates with:** `idDeclManager`, `UDDeclDocument`.

### Shader parser (`UDShaderParser`, `UDShaderStageInfo`; ported, Jedi Academy's from docs/specs/jka/renderer.md)
- **Knows:** a shader as its game reads it: sort, surface flags and
  contents, sky, deforms, stages (images, generators, state bits; Jedi
  Academy's surface sprites, glow and hardware-fog colour), its problems
  and the text it went through.
- **Decides:** what each keyword means to its game; whether the shader
  falls back to the default; its sort and each stage's fog colour when it
  is finished; whether an image is there, as the game finds one.
- **Does:** parses a shader's text (or makes one of an image), noting each
  keyword where it is.
- **Collaborates with:** `idLexer`, `idDeclManager` (the game's lexer
  flags), the file system, `UDDeclTextRecorder`.

### Shader renderer (`UDShaderRenderer`; ported, Jedi Academy's from docs/specs/jka/renderer.md)
- **Knows:** a scene's entities and polygons and the order its shaders
  came in, the view, the batch, its random sequence, the images loaded.
- **Decides:** the order surfaces are drawn in; each stage's colours,
  texture coordinates and image at a time; the geometry of each entity
  kind (sprite, oriented quad, line, cylinder, electricity).
- **Does:** draws a shader on the preview square, a scene and 2D pictures
  into a triangle list; says what it does not draw.
- **Collaborates with:** `UDShaderParser`, `UDImage` (its idTech 3
  loaders), `UDTriangleList`.

### Pak (`UDArchive`, `UDArchiveEditor`)
- **Knows:** its entries and tree; the working copy's changes and their Undo.
- **Does:** adds, renames and deletes entries; writes the pak (`UDZipWriter`).

### Effect file (`UDEffectFile`)
- **Knows:** its text, its groups and pairs (`UDGPGroup`), whether it was
  read to its end, single player's and multiplayer's templates, and their
  problems merged (one where both print the same).
- **Decides:** whether a value would read back as written (`+isValue:`).
- **Does:** sets a key's value or values, removes a key, adds, duplicates and
  removes a group, puts removed text back; each returns its `UDTextEdit`,
  the file kept as a fresh read, the changed primitives alone read again.
- **Collaborates with:** `UDGPGroup`, `UDEffectTemplate`, `UDEffectFiles`.

### Groups and pairs (`UDGPGroup`, `UDGPValue`; docs/specs/jka/effects.md)
- **Knows:** a group's pairs and groups in the file's order, their tokens'
  places, its index path among the groups; a pair's values, whether it is
  a list to the game and whether it is written as one.
- **Decides:** `UDGPGroup`: what its body's text is as the games read it (a
  name, then a value on its line or a following one: a group's brace, a
  list's, or the pair's value), and whether the text ends where it says.
- **Does:** reads a text's groups and pairs, every token with its place;
  follows an edit (its places moved), takes in a written snippet's groups
  and pairs, finds the group holding a place or at an index path.

### Effect templates (`UDEffectTemplate`, `UDPrimitiveTemplate`; docs/specs/jka/effects.md)
- **Knows:** what one game makes of the file: its repeat delay, its
  primitives' ranges, flags, media and effects, the problems of the
  reading per primitive and of the effect (too many primitives).
- **Decides:** `UDPrimitiveTemplate`: how each of its group's pairs and
  value groups reads in its game (a range, a vector, flags, names), what is
  kept or dropped and what is a problem. `UDEffectTemplate`: whether an
  effect a primitive names is found (`UDEffectFiles`), which primitives
  are made (24 at most).
- **Does:** reads again only the primitives an edit changed.
- **Collaborates with:** `UDEffectDialect` (the words, from the data
  compiled in: `Data/effects.json`, `Scripts/gen-effects-tables.py`),
  `UDEffectFiles`.

### Effect dialect (`UDEffectDialect`, `UDEffectWord`)
- **Knows:** single player's or multiplayer's words: the primitives' types,
  keys, value groups and flags, their syntax and summaries; where the games
  differ (cull range, elasticity, file length).
- **Decides:** the words a place in the text takes, and a group; whether a
  place names effects; an effect's path from its name; what a key is
  written with when added; the keys, value groups and lists each type is
  made with (each game's CreateEffect: a light has no shaders, single
  player's flash no size); a group's pair or value group under any of its
  names (vel, width); a key's value as its numbers, and back (a range's
  max its min when not written).

### Effects system (`UDEffectSystem`; docs/specs/jka/effects.md)
- **Knows:** the primitives alive (a slot each) and scheduled, its clock,
  its random sequence, the view, the effects and shaders it has asked for,
  what it said.
- **Decides:** how many of a primitive an effect makes and when (count,
  delay, cull range), which slot a new one takes.
- **Does:** plays an effect at a place, makes what is due, has every piece
  live its frame, hands the frame's pictures to the scene.
- **Collaborates with:** `UDEffectPiece`, `UDEffectMedia` (shaders, other
  effects), `UDEffectWorld` (`UDEffectFloor`: traces, decals),
  `UDEffectScene` (which takes `UDEffectEntity`, `UDEffectVertex`).

### Effect pieces (`UDEffectPiece` and its kinds, not public)
- **Knows:** a primitive made: where it is, how it moves, its axes, its
  life, its value groups picked, its shader or model.
- **Decides:** where and how it is made from its template (sphere,
  cylinder, axes, motion, colour); whether it dies (its age, an impact);
  its colour, size and opacity at a time; whether it is culled.
- **Does:** moves and collides, plays its impact, death and emitted
  effects, draws itself as an entity, a light or a picture; a sound, a
  decal, a runner or a shake does its work as it is made.
- **Collaborates with:** `UDEffectSystem` (random numbers, traces, the
  scene), `UDPrimitiveTemplate`.

### Effect floor (`UDEffectFloor`)
- **Knows:** its height and extent, its decals (a ring of `markCount`)
  and those fading.
- **Decides:** where a trace stops on it, whether a decal lands on it.
- **Does:** cuts a decal to its two triangles, fades decals pushed out,
  hands them to a scene as polygons.

### Effect preview (`UDEffectPreview`)
- **Knows:** the file it plays, the dialect, the seed, the camera, what the
  last frame had (effects, lights, sounds heard, notes).
- **Decides:** how long it plays before it starts again (the repeat delay,
  else the end of its last primitive and what that plays); where a
  primitive is made in the world, and what a drag across the view adds to
  its origin.
- **Does:** plays to a time from the start, frame by frame, drawing the
  last one, so a time is always the same frame; draws the floor, lights'
  dots, 2D pictures and the chosen primitive's mark; shakes the view;
  gives a shader's picture (its first stage's image) for a list of them;
  hands the system's entities, polygons and view to the renderer as its
  own (`UDRefEntity`, `UDPolyVert`, `UDRefDef`).
- **Collaborates with:** `UDEffectSystem`, `UDEffectFloor`,
  `UDShaderRenderer`, `UDGuiGLView` (or `UDSoftwareRenderer`), `UDTransportController`.

### Menu dialect (`UDMenuDialect`; each game's ui_shared.c)
- **Knows:** one game's menus (Team Arena's, RTCW single player's and
  multiplayer's, Jedi Academy multiplayer's and single player's): its
  keyword and script command tables (one table for all five, each entry
  marked with the games that have it, a keyword's method named the same in
  each), its limits (MAX_MENUS, MAX_MENUITEMS, the script buffer…), its
  lists and their fallbacks, how it reads (botlib's precompiler, its global
  defines and StringEd keys; or single player Jedi Academy's words, one
  at a time, a number on its line, every message a warning), its item types and the names single player Jedi Academy looks up.
- **Decides:** which keywords' values it reads by name (single player Jedi
  Academy's type, style, textalign…), so an editor writes the name there.
- **Decides (class):** which dialect a profile's menu format names
  (`rtcw.mpmenu`: RTCW multiplayer's), and a file's of a game none names.
- **Knows (`UDMenuScriptCommands`):** what its script commands take (each
  argument's name and kind, read from the Script_* functions), the
  commands its game's UI_RunMenuScript takes after `uiScript`, the cvars
  its game registers (ui, cgame, game, engine; their defaults), which
  keywords hold scripts: the tables `Scripts/gen-menu-game-tables.py`
  writes from the games' sources and, for Jedi Academy, from
  `Data/jka-menus.json` (`UDMenuGameTables.inc`, `UDMenuJATables.inc`:
  its keywords, commands, names, flags, defer reasons, animations), not by
  hand.
- **Decides:** which command a statement runs (a `uiScript` one, the
  game's).
- **Collaborates with:** nothing; the menus, items, sources and displays ask
  it. Where a keyword's or command's function differs between games, the
  method asks its dialect (`-is:`) and does each game's.

### Menu script (`UDMenuScript`, `UDMenuScriptStatement`)
- **Knows:** a script keyword's block as its dialect splits it into
  statements (`;` anywhere for the precompiler's, a `;` word alone for
  the word reader's), each statement's words and where they are.
- **Does:** a statement replaced, added, taken out or moved as text that
  keeps the block's layout (its lines, its indentation, its comments, a
  `;` left as the file has them).
- **Collaborates with:** `UDMenuDialect` (how it splits).

### Menu display and source (`UDMenuDisplay`, `UDMenuSource`; ui_shared.c, ported)
- **Knows (display):** its dialect and module, the menus loaded from a list
  (the dialect's menus.txt, ingame.txt, hud.txt), the cached assets, the
  cvars and key bindings they read, a deferred script (Jedi Academy's).
- **Does (display):** loads a list as its module of its game does
  (UI_LoadMenus, CG_LoadMenus, Asset_Parse with each game's keywords).
- **Does (source):** reads a menu file as its dialect reads it (the
  precompiler, or a word at a time), keeping where each keyword is; its edits
  (`UDMenuEditing`) write a keyword's tokens. A keyword's value syntax is
  `UDMenuKeyword`'s (its words, a string's quotes, a script's braces).
  Not the engine's: a new menu's or item's text (a type's own look), where
  it goes in the file, reading just it, and the display's menus and a
  menu's items taken in and out as the edits are.
- **Does (painting):** draws each game's way: its fonts (Team Arena's and
  RTCW's glyph sheets, `UDMenuFontInfo`; Jedi Academy's .fontdat,
  `UDMenuJAFont`), its text calls, its item types, Jedi Academy's
  StringEd text (`@MENUS_PLAY`, `UDStringEdPackage`), text scroll,
  descriptions and appearance slots.

### Jedi Academy's fonts and strings (`UDMenuJAFont`, `UDStringEdPackage`)
- **Know:** a font's glyphs and metrics as the .fontdat has them (written
  from docs/specs/jka/menus.md); a language's strings as its .str files
  have them (each entry FILE_NAME, its problems in our words).
- **Do:** measure a text (its widest line's advances, the point size
  scaled); look a reference up (case ignored, "" for none).
- **Collaborate with:** the renderer, which reads a font once per name and
  registers its shader; the display, which picks a font by an item's
  number, draws with it (from the text's top, blink and drop shadow) and
  reads the strings when first asked.

### Configs (`UDAnimationConfig`, `UDSkin`, `UDInfoFile`)
- **Knows:** what the game reads of an animation.cfg, a skin or an arena
  file, each token's place, the problems printed.
- **Does:** writes a value, adds or removes a line, returning its `UDTextEdit`.

### Jedi Academy's ext_data (`UDExtFile`, `UDExtBlock`, `UDExtEntry`, `UDExtKey`; docs/specs/jka/extdata.md)
- **Knows:** an .npc, .sab, .veh or .vwp file's named blocks, or single
  player's weapons.dat or items.dat's, as the game chosen reads each; each
  entry's tokens and key; its problems, block after block. A key knows its
  value's kind and names, its games, and how each game reads and checks it
  (its row of Data/extdata.json, compiled in by
  Scripts/gen-ext-data-tables.py).
- **Decides:** a file's kind by its path, the games that read a kind, a
  kind's key of a name in a game; a block, its last entry of a key.
- **Collaborates with:** `UDExtBlockReader`, which reads its blocks (and
  one block again as it is edited), `UDConfigToken`, `UDConfigProblem`.

### Ext_data reading (`UDExtBlockReader`, `UDExtBlockBuilder`, `UDExtTokenizer`)
- **Knows:** `UDExtTokenizer`: the text, where its next read starts; a
  token's text and bytes. `UDExtBlockBuilder`: a block as it is read (its
  braces, entries, problems).
- **Decides:** `UDExtBlockReader`: where the walk finds the blocks (a
  name, its braced section passed over; a '{' each in weapons.dat and
  items.dat), how each kind's block is read in the game (UDExtVehicles.m,
  UDExtSabers.m, UDExtNPCs.m, UDExtDat.m), what a value missing, failing
  its check or naming nothing gives.
- **Does:** reads a file's blocks, or the block at a place alone.
- **Collaborates with:** `UDExtFile` and `UDExtKey` (the keys of the kind),
  `UDExtTokenizer`, `UDExtBlockBuilder`.

### Siege files (`UDSiegeFile`, `UDSiegeGroup`, `UDSiegePair`; docs/specs/jka/extdata.md)
- **Knows:** a siege class, team or map file's groups and pairs as the
  game's value scan passes over them, each group's role and each pair's
  key (Data/extdata.json's siege keys); whether the game reads it at all
  (its size); what the game's own questions run into (the first scan
  failure stopping it, what is missing).
- **Decides:** a file's kind by its path, a group's role (ClassInfo,
  Classes, Teams, the teams Teams names, their ObjectiveN).
- **Collaborates with:** its scan buffer (`UDSiegeBuffer`, private: a
  text, a group's with its tabs made spaces, each byte's place in the file;
  finds a group by its name and a key's value as the game does),
  `UDConfigProblem`.

### Ext_data and siege source (`UDExtSource`, `UDExtPlace`)
- **Knows:** a file of either kind as each game that reads it reads it (an
  `UDExtFile` each, or the `UDSiegeFile`), their problems as one list
  (`UDConfigProblem`'s merge: one where both games give it, else marked
  with its game), its blocks' names, and what is at a place in it
  (`UDExtPlace`: a block's name, a key and the keys the block takes, a
  value and what it is).
- **Decides:** where the blocks a value names are (an NPC's, a saber's, a
  vehicle weapon's, a siege class's or team's folder); what is said of a
  vehicle weapon or a team's class no other file has.
- **Does:** makes an edit of a section's row (a value's part, a key, a
  key added or taken out) or of a block (added, taken out, put back) in
  its text, re-reading only the block edited in each game (the others
  follow it) or, a siege file, the file.
- **Collaborates with:** `UDExtFile`, `UDSiegeFile`, and an `UDExtBlocks`
  (an `UDExtBlockIndex`) for the other files' blocks.

### Block index (`UDExtBlockIndex`, `UDExtNamedBlock`)
- **Knows:** the blocks a value can name (NPCs, sabers, vehicle weapons,
  siege classes and teams) in the files an `UDExtFiles` (the language
  server, the editor) lists, in the order the games load them; read once
  until told to forget.
- **Collaborates with:** `UDExtSource` (which says where each kind is).

### ICARUS script (`UDIcarusScript`, `UDIcarusCompilation`; docs/specs/jka/icarus.md)
- **Knows:** a source's blocks as compiling makes them, the `.IBI` they
  write (byte for byte the retail scripts'), the problems it stops at or
  reads on from and where; the source a compiled script's blocks make
  (`UDIcarusSource`, each float written as the shortest decimal the
  tokenizer sums back to it).
- **Decides:** whether a path is a source (`scripts/…/*.txt`) or a
  compiled script (`.IBI`), and the one's path of the other.
- **Collaborates with:** `UDIcarusCompiler`, `UDIcarusTokenizer`,
  `UDIcarusBlockStream`, `UDConfigProblem`.

### ICARUS compiler (`UDIcarusCompiler`, private to UDIcarusScript.m)
- **Knows:** the statement being read, the block it builds, the variables
  declared so far, the last token read (where a problem is).
- **Decides:** what each statement and value reads and writes, which
  failures stop compiling and which it reads on from, the statement number
  it stopped at.
- **Does:** reads the top level (braces, parentheses, line pre-reads) and
  each statement's arguments, appending value functions' members to the
  statement's block.
- **Collaborates with:** `UDIcarusTokenizer`, `UDIcarusBlock`.

### ICARUS tokenizer (`UDIcarusTokenizer`, `UDIcarusToken`)
- **Knows:** the text and the define values being read in its place (a
  stack of inputs, each with the bytes given back to it), the defines, the
  open `#ifdef` groups, its own problems.
- **Does:** reads tokens (strings, characters, names, numbers summed as
  the game's files need, symbols), obeys directives, expands defines,
  skips what a group skips, and the compiler's line pre-read.

### ICARUS file (`UDIcarusBlockStream`, `UDIcarusBlock`, `UDIcarusMember`)
- **Knows:** a block's code, flags and members; a member's bytes as a
  float, an integer or a string.
- **Does:** writes blocks as an `.IBI`, and reads one as the game does,
  saying why where it does not.

### ICARUS language (`UDIcarusLanguage`, `UDIcarusCommand`, `UDIcarusSetKey`)
- **Knows:** the commands and what each takes, the `set` keys (their
  kinds, tables, defaults, games, from Data/icarus.json compiled in by
  Scripts/gen-icarus-tables.py), the words an argument may be, where the
  game looks for a script by name.

### ICARUS text (`UDIcarusText`, `UDIcarusCall`, `UDIcarusArgument`, `UDIcarusPlace`)
- **Knows:** a source's tokens and calls, its compilation, its problems
  (the compiler's, and those `UDIcarusLanguage` adds: an unknown `set` key, a
  value outside its table), and what is at a place in it.
- **Collaborates with:** `UDIcarusScript`, `UDIcarusLanguage`.

### RTCW script (`UDWolfScript`, `UDWolfScriptLanguage`)
- **Knows:** a map script's blocks, events and actions as the AI cast's or
  the entities' parser reads them, where it stops; the events and actions
  each takes, each action's params (`UDWolfScriptParam`: its kind, words,
  range, what the game says when it is missing or names nothing, from
  `Scripts/wolf-script-actions.json`), the items, the AI characters'
  default skins, the animation conditions' values.
- **Decides:** which param each of an action's tokens is, and which the
  next can be (`-paramsOfTokens:`, `-paramsAfterTokens:`); an action's
  params as the parser's buffer keeps them (`-paramsTextIn:cut:`).
- **Does:** says what the game says running its actions in a world
  (`-problemsInWorld:`).
- **Collaborates with:** `UDWolfScriptWorld`.

### RTCW world (`UDWolfScriptWorld`, `UDWolfMap`, `UDWolfSoundScripts`, `UDWolfAnimationConfig`)
- **Knows:** what a map's scripts find when they run: the map's entities
  as `G_ParseSpawnVars` reads its BSP's entity lump (`UDWolfMap`), the
  sound scripts as the cgame loads them (`UDWolfSoundScripts`), a model's
  animations (`UDWolfAnimationConfig`, `wolfanim.cfg`), the game's files
  (through `UDWolfGameFiles`, which the language server adopts); each part
  where it is known, nothing checked where it is not.
- **Decides:** whether a character, an entity's targetname or scriptname,
  a file or a sound is there, as the game's lookups compare names; whether
  the game runs a block (its character or entity is in the map); a
  character's model.
- **Collaborates with:** `UDWolfScript`, the language server.

### Project (`UQProject`)
- **Knows:** its folder's `.qworkspace`, its workspace, the decls' tree, the
  `quarry:` URLs of decls and game files.
- **Decides:** a file's language mode (its format's, by its profile; else
  its extension's), and which of a game's files the tree lists (its
  profile's listed entries).
- **Does:** reads and writes game files through the file system: an
  `.IBI` read as its decompiled source and written only where it
  compiles; a script's source written with its `.IBI` beside it.
- **Collaborates with:** `UDGameWorkspace`, UDCode's project system.

### Extension (`UQExtension`)
- **Does:** answers UDCode: the project of a window, the documents and
  editors of what it opens (by `UQSourceDocument`'s kind), the language
  servers' commands, the Editor menu's items.
- **Collaborates with:** `UQProject`, `UQEditorHost`, the `UQ*Document`s, `UQCommands`.

### File format (`UQFileFormat`)
- **Knows:** each format a profile's files may be in, by name: its language
  mode, the custom document it opens as, the rule of the code that reads it
  for which paths are its.
- **Decides (class):** a path's format in a workspace (its profile's first
  matching entry whose format takes it); which formats a profile names that
  Quarry has not.
- **Collaborates with:** `UDGameProfile`, `UDExtSource`, `UDIcarusScript`,
  `UDWolfScriptLanguage`.

### Source document (`UQSourceDocument`)
- **Knows:** a game file's text as UDCode holds it, and its kind (a GUI, a
  menu, a config, an effect, an ext_data or siege file).
- **Decides:** which kind a path is in a workspace: its format's
  (`+kindOfPath:inWorkspace:`).

### Editor host (`UQEditorHost`)
- **Does:** shows a Quarry editor in a UDCode tab: its view, its navigator
  panes beside it, its inspector panes in UDCode's inspector, its issues.

### Structured text editor (`UDStructuredTextEditorViewController`)
- **Knows:** the text as it is now, and the text its view was read from.
- **Does:** makes a view's `UDTextEdit` in the text, the text's own undo off;
  reads the text again when the source was typed in; shows problems as Issues.
- **Subclasses (controllers):** the menu editor, the config editors, the
  effect editor, the ext_data editor: each asks its file's object for the
  edit, registers its Undo by place, and shows the object again.

### Effect editor (`UDEffectEditorViewController`)
- **Does:** shows the effect file's primitives (a table and a timeline),
  the preview, and in the inspector the file's own key (Effect) and the
  chosen primitive's (Primitive): the rows its type is made with, as the
  dialect says, each control showing its part of its key's value; turns the
  user's changes (a number typed, a colour, a flag ticked, a name typed or
  picked, a primitive added, duplicated or taken out, an origin dragged on
  the stage) into the file's edits, one Undo each, adding a value group
  with its first key and taking it out with its last.
- **Collaborates with:** `UDEffectFile`, `UDEffectDialect`, `UDEffectPreview`,
  `UDEffectTimelineView`, `UDEffectStageView`, the inspector's views,
  `UDReferencePicker`, `UDTransportController`.

### Ext_data editor (`UDExtDataEditorViewController`)
- **Does:** shows the file's blocks (a siege file's groups), the chosen
  one's rows (a key, its value a token a column), the chosen key's syntax
  and what it does, and the names its value may be (the games' tables, the
  index's blocks, the effects there are); turns a value or key typed, a
  name picked, a key added from the ones the block takes (found in a
  `UDReferencePicker` by part of its name), a key or block
  taken out or added into the source's edits, one Undo each (the text
  replaced put back), a number checked as its key reads it first.
- **Collaborates with:** `UDExtSource`, `UDReferencePicker`, `UDExtBlockIndex` (its
  `UDExtFiles` is the workspace's file system, this file as it is now).

### Menu editor (`UDMenuEditorViewController`)
- **Does:** runs a menu file's menus (`UDMenuPlayer`), or designs the open
  one on a canvas (`UDMenuCanvas`); shows the file's menus and items in the
  navigator's outline (the order they are drawn in: any of them chosen
  there, those under others too, their menu opened); shows in the
  inspector the open menu's keywords (Menu) and the first chosen item's
  (Item), a typed row each, those its dialect reads and its type uses;
  turns the user's changes (a value typed, a colour, a check box, a word
  chosen, a drag, an item added, pasted or taken out, a menu or an item of
  a type added under the outline, the chosen rows taken out) into the
  file's edits, one Undo each, each chosen item edited. The new windows'
  text, where they go in the file and reading them are the display's and
  the menu's (`UDMenuEditing`); the type's word, name or number, the
  dialect's.
  Cvars are picked from those the game registers and those the menus
  name; an item's cvarTest condition (enableCvar … hideCvar, the one read
  last counts) and a Multi's choices (cvarStrList, cvarFloatList) are
  lists, the keyword written and the others of its kind taken out.
- **Collaborates with:** `UDMenuPlayer`, `UDMenuCanvas`, `UDMenuDisplay` and
  its windows (their keywords, their edits), `UDMenuDialect` (which
  keywords, which words, which cvars), the Scripts pane's controller, the
  inspector's views.

### Menu scripts pane (`UDMenuScriptsController`)
- **Does:** shows the chosen window's events (the script keywords it has,
  those it may add), the chosen event's statements, and the chosen
  statement's arguments, a field each named and typed as its command reads
  it, with a picker for an item, a menu, a cvar, a sound, a shader or a
  colour; turns an event added or taken out, a statement added (the menu
  system's commands, the game's after `uiScript`), edited, dragged or taken
  out into the keyword's new value.
- **Decides:** nothing of the file: the statements' text is
  `UDMenuScript`'s, the commands and their arguments the dialect's.
- **Collaborates with:** the menu editor (`UDMenuScriptsEditing`: a
  keyword's value read and written, one Undo each), `UDMenuScript`,
  `UDMenuDialect`, `UDReferencePicker`.

### Typed inspectors' views (`UDInspectorColumnView`, `UDInspectorGroupView`, `UDInspectorRowView`, `UDInspectorListView`, `UDInspectorValueField`, `UDInspectorColorWell`, `UDInspectorPopUpButton`, `UDInspectorFlagButton`)
- **Know:** what they show, as the XIB says (user-defined attributes): a
  row its key and how its value is written, a group its value group or the
  cases it is shown in, a field which of the key's numbers, a well which
  colour, a pop-up its words' prefix, a button which flag.
- **Do:** a column stacks the rows and groups shown, as tall as they are.
- **Used by:** the effect editor and the menu editor.

### Players (`UDGuiPlayer`, `UDMenuPlayer`)
- **Does:** run a GUI or a menu file as the game runs it: its clock, the
  mouse and keys given to it, a frame drawn each tick; log what it asks of
  the game.

### Canvases (`rvGEWorkspace`, `UDMenuCanvas`)
- **Does:** turn the mouse into selections, moves and sizes of a GUI's
  windows or a menu's items, and tell their editor which rects to write.

### Language servers (`UDGameLanguageServer`, `UDScriptLanguageServer`, `UDWolfScriptLanguageServer`, `UDEffectLanguageServer`, `UDExtDataLanguageServer`, `UDIcarusLanguageServer`)
- **Does:** answer a client over LSP by asking the readers: diagnostics
  from their problems, completion and hover from the languages' words,
  definitions from the files' names; the base class turns places into
  positions and publishes problems.
- **Collaborates with:** LSPServerKit, the libraries' readers, the game's
  file system.
