# Design

UDQuakeTools' objects are designed by their responsibilities (Wirfs-Brock
and Wilkerson's Responsibility-Driven Design; Wirfs-Brock and McKean,
*Object Design: Roles, Responsibilities, and Collaborations*). Each
responsibility, something an object knows, does or decides, has one owner:
the object that holds the information it needs. Others ask that object;
they do not work it out again.

Much of the code is the engines' own, ported (Doom 3's idLib, file system,
decl manager, renderer, GUIs, GUI editor and script debugger; Quake 3's,
Team Arena's and RTCW's readers). A port keeps the engine's objects and
their split of the work, so that it can be checked against the engine line
by line; what is not in the engine (where a token is, an edit, a preview)
is added beside it, by the same rules. Jedi Academy's parts are not ported:
OpenJK's code is GPL-2.0-only, so they are written anew from what the game
does, as docs/specs/jka/*.md says it (effects, ext_data, ICARUS, menus,
renderer), with the same objects a port would have.

## Roles

| Role | Here |
|---|---|
| **Information holder** knows facts and answers questions about them | a file as the game reads it (`UDEffectFile`, `UDWolfScript`, `UDAnimationConfig`, `UDSkin`, `UDInfoFile`, `UDExtFile`, `UDSiegeFile`, `UDExtSource`, `UDIcarusText`, a menu's `UDMenuWindow`s, a GUI's `idWindow`s), its parts (`UDGPGroup`, `UDGPValue`, `UDConfigToken`, `UDExtBlock`, `UDExtEntry`, `UDExtKey`, `UDSiegeGroup`, `UDSiegePair`, `UDExtPlace`, `UDEffectTemplate`, `UDPrimitiveTemplate`), an edit of a text (`UDTextEdit`), the decls' managed objects (`UDDecl*`), `UDArchive`, `UDImage`, `UDGame`, `UDGameProfile`, `UQFileFormat`, `rvGEOptions`, a language's words (`UDEffectDialect`, `UDWolfScriptLanguage`, `UDIcarusLanguage`, `UDMenuDialect`, `UDMenuScriptCommand`, `UDMenuCvar`), a menu script's statements (`UDMenuScript`) |
| **Structurer** keeps objects and the links between them | `idFileSystem` (the search paths and paks), `idDeclManager` (the decls by type and name), `UDGameWorkspace` (a game's settings and engine), `UDWorkspaceManager` (the workspaces open), `UDMenuDisplay` (the menus loaded), `idUserInterfaceManager` (the GUIs loaded), `UDArchiveEditor` (a pak's working copy), `UDCodecRegistry` (the pak formats), `rvGEModifierStack` (a GUI's edits), `UDScriptIndex` (a mod's scripts' definitions by name), `UDExtBlockIndex`, `UQProject` (a window's project and its URLs), `UDPathTree` |
| **Service provider** does one kind of work on request | the ported parsers (`idLexer`, `idParser`, `UDShaderParser`, `UDMaterialParser`, `UDMenuSource`), the ext_data readers (`UDExtTokenizer`, `UDExtBlockReader`), the effects' reader (`UDGPGroup`'s reading), ICARUS's compiler (`UDIcarusScript`), the pak codecs (`UDPAKCodec`, `UDPK3Codec` and theirs), the image loaders (`UDImageProgram`), the renderers (`UDShaderRenderer`, `UDSoftwareRenderer`, `UDMenuRenderer`, `UDARBProgram`, `UDGuiGLView`), the models (`UDParticleModel`, `UDFXModel`, `UDMD5Mesh`), `UDEffectSystem`, `UDEffectFloor`, `UDDeclTextChecker`, `UDScriptExpression`, `UDZipWriter` |
| **Coordinator** runs a process by asking others, deciding little | the players (`UDGuiPlayer`, `UDMenuPlayer`, `UDEffectPreview`, `UDShaderPreview`, `UDParticlePreview`), `UQExtension`, `UQCommands`, `UQBuildSystem`, `UQScriptDebugger`, `UDScriptServer`, `UDGameDetectionService` |
| **Controller** decides how a view answers the user | the editors (`UDBaseEditorViewController`, `UDTextEditorViewController`, `UDStructuredTextEditorViewController` and its subclasses, `UDDeclEditorViewController` and its, `UDGuiEditorViewController`), their panes (`UDMenuScriptsController`, `UDGuiScriptsController`, `UDGuiItemPropertiesController`), `UDTransportController`, the canvases (`UDMenuCanvas`, `rvGEWorkspace`), the dialogs (`UDReferencePicker`, `UDExpressionEditor`, `UDTextPromptPanel`, `UDNewDeclWindowController`, `UDWorkspaceSettingsWindowController`, `UDGuiEditorOptionsController`), `UQFindViewController`, Pak Manager's `UDArchiveBrowserController` |
| **Interfacer** turns objects into what a person or another program sees, and back | the language servers (`UDGameLanguageServer` and its subclasses: LSP), the debug adapter (`UDScriptDebugAdapter`: DAP), the game's debugger (`UDScriptDebuggerConnection`: its UDP messages), `UQEditorHost` (an editor in a UDCode tab), `UQSourceDocument`, `UQDeclDocument`, `UQPakDocument` (UDCode's documents), Quarry's documents (`UDBaseDocument` and its), `UDArchiveDocument`, `UDDeclIncrementalStore` (Core Data over the decl manager), the players' views (`UDGuiView`, `UDMenuView`), the timelines (`UDFXTimelineView`, `UDEffectTimelineView`), `UDEffectStageView`, the typed inspectors' views (`UDInspectorColumnView` and its groups, rows, fields, wells, pop-ups and check boxes; the effect editor's and the menu editor's) |

## Where a responsibility goes

- **Reading a file as the game reads it** is a port of the game's reader, in
  the library of its format, failure paths and messages included: what the
  game prints is a problem with its place, shown in Issues. It is never
  reinvented, and where two games (or single player and multiplayer) read a
  file differently, both are ported and named (`UDEffectDialect`,
  `UDWolfScript`'s tables). Jedi Academy's readers are written from
  docs/specs/jka/*.md and its data file alone, never from OpenJK's code:
  its names, numbers and file layouts kept, its messages in our words.
  A reader's tables (words, keys, commands) are data compiled in
  (`Data/*.json`, `Scripts/gen-*.py`), not code written by hand.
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
  `-[idDeclManager declByName:type:…]`, `+[UQSourceDocument kindOfPath:inWorkspace:]`,
  `+[UDGameWorkspace workspaceInFolder:error:]` (a project's workspace,
  wherever it is made: the project, its tools, the settings window),
  `-[UDCodecRegistry codecForURL:typeName:]` (a pak's format).
- **What a game is made of** is its profile's (docs/PROFILES.md): its
  folders and paks, its decls, its shader dialect, its files' formats,
  what its paks are told by. `UDGame` is the engine alone; nothing else
  keeps a game's facts or guesses them from the engine or a path.
- **Playing over time** is a player's: it owns the running model and its
  clock, draws each frame, and is a `UDTransportPlayable`, so the same
  transport bar drives every preview.
- **A language server** is an interfacer: it turns an LSP request into a
  question its language's objects answer (a place in a text, the param or
  argument there, what that names, where its files are) and their answer
  into LSP (positions, items, hover text). It does not tokenize, decide
  what an argument is or names, or say where a file lives: those are the
  library's (`UDWolfScriptPlace`, `UDWolfScriptParam`, `UDIcarusText`,
  `UDIcarusLanguage`, `UDEffectDialect`, `UDExtKey`, `UDExtSource`), and
  Quarry's editors ask the same objects.
- **A controller** asks the model and shows what it answers. It does not
  write text itself, parse, or decide what the model decides. Its edits'
  Undo names what it changed by place (a group's index path, a key's name),
  never by an object an edit replaces.
- **A lower layer** needs nothing of a higher one: where it must call up, it
  declares a protocol the higher one adopts (`idFileAccess`,
  `UDEngineSettings`, `idWindowEditorWrapper`, `idGuiMaterial`,
  `UDEffectMedia`, `UDEffectScene`, `UDEffectWorld`, `UDEffectFiles`,
  `UDDeclWorld`, `UDExtFiles`, `UDWolfGameFiles`).
- **A free C function** is only for what belongs to no object: a value's
  arithmetic and conversion (`UDQ*` vector math, `UDLatin1Data`,
  `UDNumberText`, `UDConfigIsInteger` and `UDConfigIsFloat`: whether a
  text is a number as atoi or atof reads it all, UDConfigs' and asked by
  the ext_data keys and the editors), a system's call with one
  implementation per system (`UDDatagram*`: posix/, windows/), or the
  engine's own C where it is ported as C (`idToken_*`).
- **User interface** is in XIBs, loaded from the bundle; code fills data
  sources and draws what is custom. A view's owner is told by
  target-action (a `target` and an `action`, or a delegate protocol), not
  a block.

## Cards

### Game workspace (`UDGameWorkspace`)
- **Knows:** its game profile and its settings (the paths, the mod), the
  tools' settings, its file system and decl manager once started; the
  folders a game path is relative to on disk (the mod's, then the game's
  own, its gamedir).
- **Decides:** which profile its "game" names (a built-in one, or a
  profile file relative to the project's folder), and the defaults it
  gives the settings left out; whether its settings can start
  (`-validateSettings:`: the profile loads, the base path has the game's
  folder, the mod's folder is there), and why not.
- **Makes and finds (class):** a project's workspace from its settings and
  its folder (`+workspaceWithSettings:inFolder:`, `+workspaceInFolder:error:`),
  the `.qworkspace` in a folder (`+settingsPathInFolder:`,
  `+settingsInFolder:error:`), a new one written (`+writeNewSettings:inFolder:error:`).
- **Does:** starts and shuts down its engine; makes a decl editing context
  over the shared store coordinator; gives a tool it starts its settings
  with its profile's folder (`-dictionaryRepresentationForTools`).
- **Collaborates with:** `UDGameProfile`, `idFileSystem`, `idDeclManager`;
  asked by `UQProject`, `UQCommands`, `UQBuildSystem`, `UDScriptServer`,
  the settings window, udscript-lsp and udscript-dap.

### Workspaces (`UDWorkspaceManager`)
- **Knows:** the workspaces open, by their folder; posts
  `UDWorkspaceDidCloseNotification` when one closes.
- **Collaborates with:** `UQProject`, which registers its workspace and
  closes it.

### Game profile (`UDGameProfile`, `UDGameFileEntry`)
- **Knows:** what a game or mod is made of, as data (docs/PROFILES.md): its
  engine, its settings' defaults (the game's folder and paks' extension:
  the built-in profiles are where these are), its decl types and their
  formats, its decl folders, which of its files are in which format and
  which the tree lists, what its paks are told by ("detect"), where a
  kind of asset is ("assets": an image's, a model's, a sound's… folders
  and extensions, what the reference picker lists: Quake's gfx/ .lmp,
  progs/ .mdl, sound/ .wav; Quake 2's and Daikatana's pics/ .pcx .tga,
  models/ .md2, sound/ .wav). The
  built-in games' are JSON (`UDCommon/Games/`), compiled in by
  `Scripts/gen-game-profiles.py`.
- **Decides:** a profile file's keys over the one it extends (each whole),
  what one with no base leaves out (its engine's built-in profile's
  folder, paks and assets), and whether it is well made; the entries a path
  matches, in order; the dialect a decl type is read in, its shaders'
  (`shaderDialect`: the decl manager, the shader codecs and the renderers'
  parsers ask it); whether a pak's folder, name, format or file is its
  game's.
- **Makes (class):** the built-in profiles, and the one a "game" names.
- **Collaborates with:** `UDGame` (its engine), `idDeclManager` (which
  registers what it says), `UQFileFormat` (what its file formats are),
  `UDMenuDialect` (its menu formats' dialects), `UDGameDetectionService`.

### Engine (`UDGame`)
- **Knows:** an engine's type and identifier; its name is its built-in
  profile's. Nothing else of a game: its folders and paks are the profile's.

### Game detection (`UDGameDetectionService`)
- **Does:** tells which game a pak is (Pak Manager's Auto Detect) by asking
  the built-in profiles, in their order: whose folder it is in (of two,
  the one of its extension), whose paks are named as it is, whose archive
  format it is, whose files most of its entries are; Quake's when none
  says.
- **Decides:** nothing of a game: no folder, extension or file is named in
  it.
- **Collaborates with:** `UDGameProfile`.

### File system (`idFileSystem`, `idFile`; ported)
- **Knows:** the search paths, the paks and their files, in the game's order.
- **Does:** reads a file as the game finds it; lists files under folders by extension.
- **Is to idLib:** an `idFileSystemReading` (`idFileAccess.h`), so that the
  lexer, the parser and the readers below it open files without knowing it.

### Lexer and parser (`idLexer`, `idParser`, `UDSourceTokens`; ported)
- **Knows:** `idLexer`: a text, where it is in it, its flags, the last
  token and its line. `idParser`: the scripts included, the defines, the
  open `#if`s. `UDSourceTokens`: a text as the lexer's tokens, each with
  what was skipped before it, put back together as it was.
- **Does:** reads tokens as the engine does (its warnings and errors,
  where they are); the parser runs the precompiler (defines, includes
  through the file system, conditions) over the lexer.
- **Used by:** the decl parsers, the GUIs, the menus' precompiler, the
  shader parser.

### Text edit (`UDTextEdit`)
- **Knows:** a change of a file's bytes: the range replaced, the
  replacement, where the token it writes starts.
- **Does:** applies itself to a text; says where a range of the text
  before it is after it.
- **Made by:** every file object's edit (the configs, the effects, ext_data,
  the menus); applied by its editor, its inverse the Undo.

### Decl manager (`idDeclManager`, ported)
- **Knows:** every decl by type and name, its text and where it is; the
  shader dialect its profile said when it registered them.
- **Knows (class):** the decl types a profile may name and their formats.
- **Decides:** a decl type's lexer flags (a shader's by its dialect); the
  file a new decl of a type goes in (`-defaultFileNameForDeclType:name:`:
  its type's folder; `-newDeclFileNameForDeclType:name:`, DialogDeclNew's:
  that, else materials/ for a table, def/*.def for the rest).
- **Does:** registers its profile's decl types and folders, in its order;
  finds a decl by type and name (`-findType:name:…`, `-declByName:type:…`)
  and parses it on demand; writes edited decls back into their files.
- **Collaborates with:** `idFileSystem`, the decl types' parsers, its
  settings (`UDEngineSettings`: the engine and the profile, the
  workspace's).

### Decl text checker (`UDDeclTextChecker`)
- **Does:** says what the engine says of one decl's text (its body, or the
  whole decl) as it is edited, each problem with its line: what Test Decl
  and the text editor's Issues show.
- **Collaborates with:** the decl parsers, the file system.

### Material parser (`UDMaterialParser`, `UDMaterialStageInfo`; ported)
- **Knows:** a material as idMaterial::Parse leaves it: its flags, sort,
  light's falloff image, stages in the engine's order (each its image as
  asked for, its registers, its drawStateBits, its place in the text), its
  expression registers, its warnings by line, whether it defaulted.
- **Does:** evaluates its registers at a time (and an entity's shader
  parms), as idMaterial::EvaluateRegisters does.
- **Collaborates with:** `idLexer`, `idDeclManager` (its tables); asked by
  the renderers, the material editor and `UDDeclMaterial`'s checks
  (`-ud_imageProblemsIn:`).

### Decl store (`UDDeclIncrementalStore`) and decls (`UDDecl*`)
- **Knows (decls):** a decl's fields as Core Data objects; their codecs read
  and write the decl's text as the engine writes it.
- **Decides (decls):** what the references it makes come to in a game
  (`-ud_referenceProblemsIn:`, UDDeclReferences: a sound shader's
  samples and altSound, a skin's materials and models, an AF's modelDef,
  joints and bodies, a particle's stages, an FX's actions, a PDA's
  children, an entityDef's inherit and keys defined twice; each problem
  with its message and severity as the engine's, and its place: the list,
  row or object it is of); whether a material is found
  (`+[UDDeclMaterial ud_existsNamed:in:]`), and a material's images
  (`-[UDMaterialParser ud_imageProblemsIn:]`); what a spawnArg is and
  names (`+[UDDeclEntityDef ud_typeOfKey:value:editorType:names:declType:]`),
  a number, a vector's numbers, a colour's value as the defs write it;
  what an FX action's data names (`-[UDFXAction ud_dataNamesDeclType:usedKind:]`)
  and the earlier actions it may use; whether a table's value may be taken
  out (not its last); a material stage's expression keys
  (`+[UDDeclMaterial ud_expressionKeys]`), their keywords and what
  idMaterial::Parse says of an expression.
- **Does (decls):** adds, takes out and moves a table's values, an FX's
  actions (a new one idDeclFX::DefaultDefinition's), a material's stages
  (`-ud_addStage`, `-ud_addLightingStage:` with the engine's implicit
  image, `-ud_moveStageAtIndex:toRow:` a place at a time, as a shader's);
  makes a PDA's new child (`-ud_newChildOfTypeName:inContext:declManager:`,
  its name `+ud_newIdent`) and takes children off it; makes an AF's new
  body or constraint, named the first of body1, body2 … none is
  (`-ud_newBody`, `-ud_newConstraint`); what an editor adds to be typed
  (`+[UDSoundSample sampleToBeTyped]`, `+[UDSkinModel modelToBeTyped]`,
  `+[UDSkinMapping mappingToBeEdited]`).
- **Does (store):** fetches decls from the decl manager, saves a context's
  changes into it, so each open decl document is its own buffer.
- **Collaborates with:** `idDeclManager`, `UDDeclDocument`, a
  `UDDeclWorld` (the game a decl's references are looked up in: its decl
  manager, file system and modelDefs' meshes; the decl editors adopt it,
  the mesh being the renderer's, a layer up).

### Decl editors (`UDDeclEditorViewController` and its subclasses)
- **Does:** shows a decl's fields and turns the user's changes into the
  decl's edits (each the decl's own method: a table's value added, an FX
  action moved, a material stage added, a PDA's child made), one Undo each;
  shows what the decl answers of its references as Issues
  (`-checkReferences`, `-showReferenceProblems:`) and reveals a problem's
  place (its list, row or object).
- **Collaborates with:** the decls, `UDGameWorkspace` (as the
  `UDDeclWorld`), `UDReferencePicker`, the inspector's views.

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
  flags), the file system, `UDDeclTextRecorder`; Jedi Academy's words,
  bits and fixes are `Data/renderer.json`'s (UDRenderer's), compiled in by
  `Scripts/gen-renderer-tables.py` into each library that reads them.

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

### Images (`UDImage`, `UDImageProgram`, `UDImage (UDIdTech3)`; ported)
- **Knows:** `UDImage`: a picture's size and RGBA pixels, the top row first.
- **Decides:** the image a name gives, as each engine finds it: Doom 3's
  ImageFromFile (an image program, a built-in image, the engine's
  power-of-two resample; `+imageExistsNamed:fileSystem:` for whether there
  is one, `+cubeImageNamed:`), idTech 3's R_FindImageFile (each game's
  loaders in its order, its built-in images: `+ud_idTech3ImageNamed:…`),
  and the loader's problem where there is none.
- **Collaborates with:** `idLexer` (an image program), the file system.

### Doom 3 renderer (`UDSoftwareRenderer`, `UDTriangleList`, `UDARBProgram`, `idGuiModel`; ported)
- **Knows:** the picture and its view, the materials and images it has
  loaded (or been given: an editor's unsaved text), the sorts set.
- **Decides:** the order surfaces are drawn in (their materials' sort), each
  stage's registers, texture matrix and blend at a time; what a light's
  interaction draws (glprogs/interaction.vfp run by `UDARBProgram`), and
  why it does not.
- **Does:** draws surfaces into its picture, or makes the triangle list a
  GL view draws instead; `idGuiModel` collects a GUI's draws into surfaces
  (EmitFullScreen).
- **Collaborates with:** `UDMaterialParser`, `UDImageProgram`,
  `UDParticleSurface`; asked by the GUIs, the previews, `UDGuiGLView`.

### Particles and FX (`UDParticleModel`, `UDFXModel`, `UDMD5Mesh`; ported)
- **Knows:** `UDParticleModel`: a particle decl's stages, its tables.
  `UDFXModel`: an FX's actions, its duration.
- **Decides:** a particle system's quads at a time, seen along a view, and
  its bounds (idDeclParticle's); what each FX action has in the world at a
  time (idEntityFx::Run: its state, its model's particles, its lights).
  `UDMD5Mesh`: the joints a modelDef's mesh has (its own or inherited).
- **Collaborates with:** `idDeclManager`, `UDDeclParticle`, `UDDeclFX`; asked
  by `UDParticlePreview`, the FX timeline, the AF editor and the decls'
  checks (a modelDef's joints: the `UDDeclWorld`'s).

### Pak (`UDArchive`, `UDArchiveEditor`, `UDDirectoryNode`, `UDArchiveEntry`)
- **Knows:** its entries and tree, its format's metadata; the working
  copy's changes (`UDArchiveMutation`s), its tree as it is now and their
  Undo; an entry's content (`UDContentSource`: in the pak, or a file
  staged, `UDStagedFileSource`).
- **Decides (entry):** whether a file is plain text, as Pak Manager
  previews it (`+[UDArchiveEntry isPlainTextAtPath:data:]`: the games' text
  files' extensions, else no control characters).
- **Does:** adds, moves, replaces and deletes entries, reverts; adds a file
  or a folder's files by their names (`-addFileAtURL:inDirectory:error:`,
  `-addDirectoryAtURL:inDirectory:count:error:`); says what changed
  (`-currentDiff`).

### Pak codecs (`UDCodecRegistry`, `UDArchiveCodec`: `UDPAKCodec`, `UDPAK2Codec`, `UDDaikatanaPAKCodec`, `UDPK3Codec`, `UDPK4Codec`)
- **Knows (registry):** the codecs registered, each by its format
  identifier; the shared one has the built-in formats.
- **Knows (codec):** its identifier, display name, file extension and the
  names a document type of it goes by.
- **Decides:** a codec: whether it reads a file (its extension, its
  header); the registry: the codecs a file may be in, the one it is, the
  one a document type names (`-codecForTypeName:`), whether a file's
  extension is a pak's (`-hasCodecForFileExtension:`).
- **Does:** reads a pak into an `UDArchive`; writes one, or an editor's
  working copy (a zip through `UDZipWriter`).
- **Used by:** Pak Manager, `UQPakDocument`, udpaktool.

### Pak Manager (`UDArchiveDocument`, `UDArchiveBrowserController`, `UDFileActionService`)
- **Does:** `UDArchiveDocument`: reads and saves a pak through its codec
  (a type's name, display name and extension the codecs'), keeps its
  editor, asks `UDGameDetectionService` which game it is.
  `UDArchiveBrowserController`: shows the tree in a browser; turns add,
  rename, delete, extract and open into the editor's changes or files
  written. `UDFileActionService`: opens an extracted file (a text preview,
  `UDTextPreviewController` in UDTextPreview.xib, where the entry says it
  is text; or the command set for its extension).
- **Collaborates with:** `UDArchiveEditor`, `UDCodecRegistry`,
  `UDGameDetectionService`; in UDCode, `UQPakDocument`.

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
  a list to the game and whether it is written as one; its names (a list's
  values or its value) and its words (flags); whether a group holds only a
  given pair.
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
  place names effects (`+namesEffectsAt:`: to either game); an effect's
  path from its name (`+pathsOfEffectNamed:`: each game's, once); the
  effects' folder and extension, whether a path is an effect file's, and
  the name a file is played by (`+effectNameOfPath:`: the servers, the
  reference picker and the ext_data editor list effects so); what a key is
  written with when added; the keys, value groups and lists each type is
  made with (each game's CreateEffect: a light has no shaders, single
  player's flash no size); a group's pair or value group under any of its
  names (vel, width); a key's value as its numbers, and back (a range's
  max its min when not written); the flags a key's value takes
  (`-flagWordsOfKey:inValueGroup:`: a value group's, spawnFlags',
  materialImpact's, a primitive's); what kind of names a key's value is
  (`-namesKindOfKey:`: shaders, models, sounds, effects); a number written
  into a part of a value as the game reads it (atof) and the number a part
  not written stands in with; a colour's part as a colour and back; an
  origin moved by a drag (`+origin:movedBy:`).
- **Decides (class, `UDEffectKnownWord`):** what either game takes at a
  place, each word once with the dialects that know it, and its
  documentation ("Multiplayer only." where one game alone does): what the
  effects' language server offers and describes.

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
  `UDShaderRenderer` (its shaders read in the workspace profile's
  `shaderDialect`), `UDGuiGLView` (or `UDSoftwareRenderer`), `UDTransportController`.

### Menu dialect (`UDMenuDialect`; each game's ui_shared.c, Jedi Academy's from docs/specs/jka/menus.md)
- **Knows:** one game's menus (Team Arena's, RTCW single player's and
  multiplayer's, Jedi Academy multiplayer's and single player's): its
  keyword and script command tables (one table for all five, each entry
  marked with the games that have it, a keyword's method named the same in
  each), its limits (MAX_MENUS, MAX_MENUITEMS, the script buffer…), its
  lists and their fallbacks, how it reads (botlib's precompiler, its global
  defines and StringEd keys; or single player Jedi Academy's words, one
  at a time, a number on its line, every message a warning), its item types (their names and short
  names, `-shortNameOfItemType:`) and the names single player Jedi Academy looks up.
- **Decides:** which keywords' values it reads by name (single player Jedi
  Academy's type, style, textalign…), so an editor writes the name there.
- **Decides (class):** which dialect a profile's menu format names
  (`rtcw.mpmenu`: RTCW multiplayer's); the dialects a menu file is read in
  (`+dialectsOfFormat:inProfile:`: its format's, then the profile's other
  menu formats'; none when they name none, never guessed from the game or
  the path).
- **Knows (`UDMenuScriptCommands`):** what its script commands take (each
  argument's name and kind, read from the Script_* functions), the
  commands its game's UI_RunMenuScript takes after `uiScript`, the cvars
  its game registers (ui, cgame, game, engine; their defaults), which
  keywords hold scripts, which arguments are written quoted
  (`UDMenuScriptArgument`'s `writtenQuoted`): the tables `Scripts/gen-menu-game-tables.py`
  writes from the games' sources and, for Jedi Academy, from
  `Data/jka-menus.json` (`UDMenuGameTables.inc`, `UDMenuJATables.inc`:
  its keywords, commands, names, flags, defer reasons, animations), not by
  hand.
- **Decides:** which command a statement runs (a `uiScript` one, the
  game's).
- **Knows (display, `UDMenuScriptCommands`):** the cvars a cvar argument
  may be picked from (`-cvarNamesWithDetails:`: its game's, then those its
  menus name), and its menus' names with their files
  (`-menuNamesWithFiles:`).
- **Collaborates with:** nothing; the menus, items, sources and displays ask
  it. Where a keyword's or command's function differs between games, the
  method asks its dialect (`-is:`) and does each game's.

### Menu script (`UDMenuScript`, `UDMenuScriptStatement`)
- **Knows:** a script keyword's block as its dialect splits it into
  statements (`;` anywhere for the precompiler's, a `;` word alone for
  the word reader's), each statement's words and where they are.
- **Does:** a statement replaced, added, taken out or moved as text that
  keeps the block's layout (its lines, its indentation, its comments, a
  `;` left as the file has them); a statement's arguments read as values
  (`-valuesOfArguments:…`) and its words made of values
  (`-wordsWithArguments:…`: quoted where they were, an empty one before
  one that is not written `""`).
- **Collaborates with:** `UDMenuDialect` (how it splits).

### Menu display and source (`UDMenuDisplay`, `UDMenuSource`, `UDMenuWindow`, `UDMenu`, `UDMenuItem`; ui_shared.c, ported; Jedi Academy's from docs/specs/jka/menus.md)
- **Knows (display):** its dialect and module, the menus loaded from a list
  (the dialect's menus.txt, ingame.txt, hud.txt), the cached assets, the
  cvars and key bindings they read, a deferred script (Jedi Academy's).
- **Does (display):** loads a list as its module of its game does
  (UI_LoadMenus, CG_LoadMenus, Asset_Parse with each game's keywords).
- **Does (source):** reads a menu file as its dialect reads it (the
  precompiler, or a word at a time), keeping where each keyword is; its edits
  (`UDMenuEditing`) write a keyword's tokens. A keyword's value syntax is
  `UDMenuKeyword`'s (its words, a string's quotes, a script's braces, a
  colour's numbers, whether a flag's value has it on).
  Not the engine's: a new menu's or item's text (a type's own look), where
  it goes in the file, reading just it, and the display's menus and a
  menu's items taken in and out as the edits are.
- **Knows (window, `UDMenuEditing`):** its dialect, whether its keyword
  table takes a keyword, a keyword's value as the text has it, its script
  keywords, which of some keywords it has last, its rect as a value; an
  item's type name, its condition and choices lists as the text has them.
- **Decides (window):** a keyword's value with a word set or a number
  moved (a size never below 0) or a colour picked (its alpha kept); several
  windows' values of a word typed, their rects moved by as much as the
  first's (`+valuesOfKeyword:withWord:atPart:count:color:ofWindows:inText:`); and a
  list's value laid out as the text has it, quoted as the game reads it;
  a new item's text with its type written as the file reads it; a menu's
  items' names and groups.
- **Does (display, `UDMenuEditing`):** an edit as a whole: a keyword set
  (the edit, its places moved, the window read again or replaced), an
  item or menu added, taken out and put back; the word a name chosen in a
  pop-up is written as; a file's menus' names and problems; the display a
  file's menus run in (`+displayOfFile:dialects:fileSystem:list:`). The
  editor only applies the edit to its text and shows it.
- **Does (painting):** draws each game's way: its fonts (Team Arena's and
  RTCW's glyph sheets, `UDMenuFontInfo`; Jedi Academy's .fontdat,
  `UDMenuJAFont`), its text calls, its item types, Jedi Academy's
  StringEd text (`@MENUS_PLAY`, `UDStringEdPackage`), text scroll,
  descriptions and appearance slots.
- **Does (running):** menus opened and closed, focus, the mouse and keys
  as its module takes them, scripts run (`UDMenuScripting`,
  `UDMenuKeyHandling`; a scroll bar's or slider's drag, `UDMenuCapture`);
  the configs executed and the keys bound as the client does
  (`UDMenuConsole`, `UDMenuKeyBindings`, `UDMenuControls`).

### Menu renderer (`UDMenuRenderer`, `UDMenuRendering`)
- **Does:** what the menus ask of the game's renderer (`UDMenuRendering`,
  the trap_R_* calls): a shader registered by name (once per name), a
  font (Team Arena's and RTCW's .dat, Jedi Academy's .fontdat), a colour,
  a picture stretched over the 640 × 480 screen; a frame's draws into a
  triangle list.
- **Collaborates with:** `UDShaderParser` and `UDShaderRenderer` (the
  shaders, as the file system's game reads them), `idDeclManager`, the
  file system; driven by `UDMenuPlayer`.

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
- **Knows:** its text, what the game reads of it (an animation.cfg, a skin
  or an arena file), each token's place, the problems printed; the words
  a gender and footsteps are written as; an arena's levelshot; a new
  arena's pairs.
- **Decides:** `UDAnimationConfig`: the animations listed (the file's,
  then the game's) and their order, an animation's name
  (`+nameOfAnimation:`), a row's animation and its entry; a
  field's name and whether a value is one as the game reads it (FPS with
  atof, the others whole numbers).
- **Does:** writes a value, adds or removes a line or a block, in its own
  text, read again: each edit returns its `UDTextEdit` (the document
  applies it to its text, the undo puts it back), the editor never
  handing it text. `-removeParameters:removed:` takes out each line of a
  parameter (sex, footsteps…), an edit a line.

### Jedi Academy's ext_data (`UDExtFile`, `UDExtBlock`, `UDExtEntry`, `UDExtKey`; docs/specs/jka/extdata.md)
- **Knows:** an .npc, .sab, .veh or .vwp file's named blocks, or single
  player's weapons.dat or items.dat's, as the game chosen reads each; each
  entry's tokens and key; its problems, block after block. A key knows its
  value's kind and names, its games, and how each game reads and checks it
  (its row of Data/extdata.json, compiled in by
  Scripts/gen-ext-data-tables.py).
- **Decides:** a file's kind by its path, the games that read a kind, a
  kind's key of a name in a game; a block, its last entry of a key.
  `UDExtKey`: whether a value is one its part is read as (`-takesValue:part:problem:`:
  a whole number, a number), which game alone reads it of those that read
  a file (`-gameNoteAmong:`), which value kinds are '|' lists; the
  language server and the editor ask it.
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
  vehicle weapon or a team's class no other file has; whether a row takes
  a value part (`-takesValuePart:ofRow:inSection:`) and a value (its key
  reads it: `-setValue:…` refuses one it does not); a section's key by its
  name and whether it has a row of it; an entry's value part without its
  quotes.
- **Does:** makes an edit of a section's row (a value's part, a key, a
  key added or taken out) or of a block (added, taken out, put back) in
  its text (a new row's values of its key's kind, `-defaultValuesOfKey:`), re-reading only the block edited in each game (the others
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
  game looks for a script by name (`+pathsOfScriptNamed:`) and where the
  scripts are (`+scriptsFolder`, `+scriptFileExtensions`); a key's
  documentation and the files its value names (`UDIcarusSetKey`).
- **Decides:** each argument's role by its command and place: which is a
  set key (`-keyArgumentOfCommand:`), which names a script, which names
  what another command makes (a task, a variable, a signal:
  `-makerOfArgument:ofCommand:makerArgument:`), which takes value
  functions, which names files.

### ICARUS text (`UDIcarusText`, `UDIcarusCall`, `UDIcarusArgument`, `UDIcarusPlace`)
- **Knows:** a source's tokens and calls, its compilation, its problems
  (the compiler's, and those `UDIcarusLanguage` adds: an unknown `set` key, a
  value outside its table), and what is at a place in it: a key, a key's
  value, a script's name, a name another call makes and the strings that
  make it (`-keyAt:`, `-namesScriptAt:`, `-madeNamesAt:`), by the
  language's roles.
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
  params as the parser's buffer keeps them (`-paramsTextIn:cut:`). A
  param (`UDWolfScriptParam`) decides what it names, the one place each
  kind's lookups are said: an AI character, which entity fields, a
  block, the files the game looks for and where they are listed
  (`-pathsOfValue:`, `filesFolder`); the checks, completion, hover and
  definition ask it. The scripts a trigger reaches
  (`+triggeredScriptPathsOfPath:`).
- **Knows (`UDWolfScriptPlace`):** what the parser's tokens (COM_ParseExt,
  the reader's own) say of a place in a text being written: its depth,
  its line's words, the statement it is in, the word it is in, whether it
  is in a string or a comment, the action and param there.
- **Does:** says what the game says running its actions in a world
  (`-problemsInWorld:`).
- **Collaborates with:** `UDWolfScriptWorld`.

### RTCW world (`UDWolfScriptWorld`, `UDWolfMap`, `UDWolfSoundScripts`, `UDWolfAnimationConfig`)
- **Knows:** what a map's scripts find when they run: the map's entities
  as `G_ParseSpawnVars` reads its BSP's entity lump (`UDWolfMap`), the
  sound scripts as the cgame loads them (`UDWolfSoundScripts`), a model's
  animations (`UDWolfAnimationConfig`, `wolfanim.cfg`: where it is, where
  each animation is named in it), the game's files
  (through `UDWolfGameFiles`, which the language server adopts); each part
  where it is known, nothing checked where it is not.
- **Decides:** whether a character, an entity's targetname or scriptname,
  a file or a sound is there, as the game's lookups compare names
  (`-hasValue:namedBy:`, a param's lookups); whether
  the game runs a block (its character or entity is in the map); a
  character's model.
- **Collaborates with:** `UDWolfScript`, the language server.

### Script index (`UDScriptIndex`, `UDScriptDefinition`, `UDScriptEvents`; Doom 3's idScript)
- **Knows:** where each name in a mod's scripts is defined (functions,
  objects, methods, events, namespaces, globals: walked as idCompiler's
  ParseDefs walks them, bodies skipped), script by script; the events
  doom_events.script declares, with their parameters and comments
  (`UDScriptEvents`).
- **Decides:** where the game keeps its scripts (`+scriptFolders`,
  `+isScriptPath:`); a name's definitions (a scoped one's, or any scope's);
  the variables of the function holding a line, and its lines.
- **Asked by:** `UDScriptLanguageServer` (definition, completion, hover)
  and the debug adapter (a frame's variables).

### Script debugger connection (`UDScriptDebuggerConnection`; ported, rvDebuggerClient)
- **Knows:** the game's address, its UDP socket (`UDDatagram*`), what the
  server said it can do (its version and capabilities).
- **Does:** sends the debugger's messages (breakpoints, resume, steps, the
  call stack, threads, variables, entities, a command) as idBitMsgs, and
  tells its delegate each message the game sends, on its queue.
- **Collaborates with:** `UDBitMsg`; its delegate,
  `UDScriptDebugAdapter`.

### Debug adapter (`UDScriptDebugAdapter`, `UDScriptExpression`; udscript-dap)
- **Role:** interfacer: DAP in (`UDDAPConnection`, LSPServerKit's), the
  game's debugger asked, DAP out.
- **Knows:** the workspace (from launch or attach: its settings, so a
  script's disk path and game path map to each other), the breakpoints
  (resent when the game connects), the game launched and its output.
- **Decides:** how each DAP request maps onto the game's messages; a
  frame's variables (the function's, from `UDScriptIndex`, each asked for
  by name); a breakpoint's condition, hit count and log message
  (`UDScriptExpression`: read, evaluated over the variables the game
  gives).
- **Does:** launches the game and, when it will not end when asked, ends it
  outright (`-[NSTask ud_kill]`, a system's own: posix/, windows/).
- **Collaborates with:** `UDScriptDebuggerConnection`, `UDGameWorkspace`,
  `UDScriptIndex`; launched by `UQScriptDebugger`.

### Project (`UQProject`)
- **Knows:** its folder's `.qworkspace`, its workspace (started in the
  background, or why it could not be), the decls' and files' tree (a
  `UDPathTree`), the `quarry:` URLs of decls and game files.
- **Decides:** a file's language mode (its format's, by its profile; else
  its extension's), and which of a game's files the tree lists (its
  profile's listed entries). Its workspace and its `.qworkspace` are
  `UDGameWorkspace`'s to make and find; whether a file compiles, its
  format's.
- **Does:** is UDCode's navigator tree and `quarry:` file system: reads and
  writes game files and decls' text through the file system and the decl
  manager (an `.IBI` read as its decompiled source and written only where
  it compiles; a script's source written with its `.IBI` beside it);
  finds the decls, scripts and GUIs holding a text (Quarry's Find); writes
  new settings and starts its game again with them (`-applySettings:error:`);
  tells those waiting for its game to start by target-action
  (`-whenStartedSendAction:to:`: `UQExtension`'s `$UQ_OPEN`, settings
  given while it starts).
- **Collaborates with:** `UDGameWorkspace`, `UDWorkspaceManager`,
  `UQFileFormat`, UDCode's project system.

### Tree (`UDPathTree`, `UDWorkspaceItem`: `UDWorkspaceProject`, `UDFolder`, `UDFileItem`, `UDDeclItem`)
- **Knows:** the project's items by path: folders, game files, decls (each
  its type and name); an item its children and parent.
- **Decides:** whether an item's text holds what Find looks for
  (`-matchesTextSearch:inWorkspace:`: a decl's or a file's).
- **Does:** adds a file or a decl under the folders of its path; gives its
  leaves, those holding a text (`-leavesContainingText:inWorkspace:`) and a
  tree of those whose names match Quarry's filter (`-treeFilteredBy:`).

### Extension (`UQExtension`)
- **Does:** answers UDCode: the project of a window (its navigator, its
  `quarry:` file system), the documents of what it opens (a pak, a decl, a
  game file of a kind) and their editors (`+editorClassOfKind:`; Pak
  Manager's browser for a pak), the tree-sitter grammars and the language
  servers' commands of its languages, its build system and debugger, the
  Editor menu's items.
- **Collaborates with:** `UQProject`, `UQEditorHost`, the `UQ*Document`s,
  `UQCommands`, `UQBuildSystem`, `UQScriptDebugger`.

### Running (`UQBuildSystem`, `UQScriptDebugger`)
- **Does:** `UQBuildSystem`: a Quarry project's Run, nothing built: the
  game its workspace names, from the project's folder.
  `UQScriptDebugger`: udscript-dap's command, and the launch arguments it
  is given (the program, its arguments, the workspace's settings and the
  "Debugger" tool's).
- **Collaborates with:** `UDGameWorkspace` (its settings for tools), UDCode's
  build and debug system, udscript-dap.

### Commands (`UQCommands`, `UQFindViewController`)
- **Does:** the Editor menu (UQEditorMenus.xib's items): a new workspace
  (Quarry's settings written into a folder), a new decl, PDA or skin (named
  in `UDNewDeclWindowController` or `UDTextPromptPanel`, made and saved by
  the decl manager in its type's file, `-defaultFileNameForDeclType:name:`), Test Decl (`UDDeclTextChecker`'s problems as the
  document's issues), Compile Script (the project's), the workspace's
  settings (`UDWorkspaceSettingsWindowController`, then the project's
  `-applySettings:error:`), Find in the bottom area (`UQFindViewController`:
  the project's matches, grouped, each opened in its tab).
- **Collaborates with:** `UQProject`, `UDGameWorkspace`, `idDeclManager`.

### File format (`UQFileFormat`)
- **Knows:** each format a profile's files may be in, by name: its language
  mode, the custom document it opens as, the rule of the code that reads it
  for which paths are its, whether it is a script's source that compiles
  (`isScriptSource`: Compile Script, its compiled script written beside it)
  or a compiled script (`isCompiledScript`: opened as its source).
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
- **Collaborates with:** its editor (`UQSourceDocumentEditor`: the text as
  it is now), `UDTextFileDocument`.

### Decl and pak documents (`UQDeclDocument`, `UQPakDocument`)
- **Knows:** `UQDeclDocument`: a decl opened, its `UDDeclDocument` and
  editing context, whether it is edited. `UQPakDocument`: a pak's
  `UDArchiveDocument`.
- **Decides (class):** which decl types open in a structured editor
  (`+isStructuredDeclType:inWorkspace:`: the decl model has them); which
  files are paks (`+isPakURL:`: a codec's extension, the registry's).
- **Does:** saves, reverts, gives and takes a decl's text for UDCode.

### Quarry's documents (`UDBaseDocument`, `UDDeclDocument`, `UDTextFileDocument`, `UDImageFileDocument`)
- **Knows:** the workspace; a decl's type, name, managed object and its own
  editing context (`UDDeclDocument`); a game file's path and text
  (`UDTextFileDocument`); the line ending the file had (the editor's text
  has none of its "\r"s).
- **Does:** reads and saves through the workspace's file system or decl
  store; a decl saved as a new one (`-saveAsNewDeclNamed:error:`).

### Editor host (`UQEditorHost`)
- **Does:** shows a Quarry editor in a UDCode tab: its view, its navigator
  panes beside it, its inspector panes in UDCode's inspector, its issues.
  It is the editor's `UDEditorHosting`: a pane shown, a game file opened at
  a line.

### Editors (`UDBaseEditorViewController`, `UDTextEditorViewController`, `UDEditorPane`)
- **Makes (class):** the editor of a tree item in a workspace, the
  structured editor of a decl type (`+editorClassForDeclType:`) and the
  language mode a decl's text has.
- **Does:** `UDBaseEditorViewController`: its item, its workspace, its
  panes (`UDInspecting`, `UDNavigating`: `UDEditorPane`s, each a title,
  letters and a view, and its tab's badge, `-badge`: `UDTabBadge.h`'s
  `+[NSImage ud_badgeWithLetters:red:green:blue:]`) shown by its host. `UDTextEditorViewController`: a
  text in UDCodeKit's editor, its issues, Test Decl, breakpoints and the
  debugger's Run to and Jump to Cursor, a script's definition through
  `UDScriptServer`. `UDImageViewerViewController`: an image.
- **Collaborates with:** `UQEditorHost`, the documents,
  `UDDeclTextChecker`, `UDScriptServer`.

### Script server (`UDScriptServer`)
- **Does:** keeps a workspace's idScript language server (udscript-lsp, or
  $UD_SCRIPT_LSP), started on first use, stopped or restarted with other
  settings; tells it a file was written; maps a file's path to its `udfs:`
  URL and back.
- **Collaborates with:** `UDGameWorkspace` (its tools' settings),
  UDCodeKit's `LSPClient`.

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
  with its first key and taking it out with its last. What a value is, a
  number's or a colour's text, and what a key names are the dialect's.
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
  replaced put back); whether a value is one its key reads, and which keys
  a block has, are the source's.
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
  file's edits, one Undo each, each chosen item edited. It asks the
  display for each edit as a whole (`UDMenuEditing`: a keyword set, an
  item or menu added, taken out, put back) and the window for a value
  (a word set, a number moved, several rects moved by as much as the
  first, a colour, a list) and the keyword for what a value says (a
  colour's numbers, whether a flag is on), and only applies the
  edit to its text and shows it: the new windows' text, where they go in
  the file and reading them are the display's and the menu's; the type's
  word, name or number, the dialect's.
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
  system's commands, the game's after `uiScript`: the separator, "The
  Game’s" and a command's item copied from the XIB's `gameCommandsMenu`),
  edited, dragged or taken out into the keyword's new value.
- **Decides:** nothing of the file: the statements' text is
  `UDMenuScript`'s (their arguments' values and words its statements'),
  the commands and their arguments the dialect's, the events the
  window's (`scriptKeywords`), the names offered the menu's and the
  display's.
- **Collaborates with:** the menu editor (`UDMenuScriptsEditing`: a
  keyword's value read and written, one Undo each), `UDMenuScript`,
  `UDMenuDialect`, `UDReferencePicker`.

### Typed inspectors' views (`UDInspectorColumnView`, `UDInspectorGroupView`, `UDInspectorRowView`, `UDInspectorListView`, `UDInspectorValueField`, `UDInspectorColorWell`, `UDInspectorPopUpButton`, `UDInspectorFlagButton`)
- **Know:** what they show, as the XIB says (user-defined attributes): a
  row its key and how its value is written, a group its value group or the
  cases it is shown in, a field which of the key's numbers, a well which
  colour, a pop-up its words' prefix, a button which flag.
- **Do:** a column stacks the rows and groups shown, as tall as they are;
  a view gives those under it of a class (`-[NSView ud_viewsOfClass:]`).
- **Used by:** the effect editor, the menu editor and the shader editor.

### Shader editor (`UDShaderEditorViewController`)
- **Does:** shows a shader's keywords and its stages' in two inspector
  columns (UDShaderEditorView.xib: the rows every dialect has, then a
  group per game's own rows, `shownFor` "rtcw" or "jka"), showing the
  groups of the shader's dialect (`-ud_dialectName`, its profile's shader
  dialect) and hiding the others; turns the user's changes into the
  shader's edits.
- **Decides:** nothing of a game: which rows are a game's is the XIB's,
  which game a shader is read in the decl's.
- **Collaborates with:** `UDDeclShader`, the inspector's views.

### Reference picker (`UDReferencePicker`)
- **Does:** offers what a field may name: decls of a type, the files of a
  kind of asset (its profile's "assets": folders and extensions), cube
  maps, programs, effects, names given; filtered as typed.
- **Decides:** nothing of a game: the folders and extensions are the
  profile's, the effects' the dialect's.
- **Collaborates with:** `UDGameWorkspace` (its profile, its file system),
  `UDEffectDialect`.

### Text prompt (`UDTextPromptPanel`)
- **Does:** asks for one line of text in a modal window (UDTextPrompt.xib):
  a new PDA's or skin's name (`UQCommands`).

### Dialogs (`UDNewDeclWindowController`, `UDWorkspaceSettingsWindowController`, `UDExpressionEditor`, `UDGuiEditorOptionsController`)
- **Does:** `UDNewDeclWindowController`: a new decl's type, name and file
  (by default the decl manager's `-newDeclFileNameForDeclType:name:`).
  `UDWorkspaceSettingsWindowController`: a `.qworkspace`'s settings edited
  (the built-in profiles listed, a mod's profile file chosen, the paths,
  the game scripts are debugged in), checked on a scratch workspace
  (`-validateSettings:`) before its target is told. `UDExpressionEditor`:
  an expression edited with the names it may use (`UDExpressionCategory`,
  `UDExpressionEntry`), what the engine says of it shown as it is typed
  (its `UDExpressionChecking`, the decl editor). `UDGuiEditorOptionsController`:
  `rvGEOptions` edited (GEOptionsDlg).
- **Decides:** nothing of a game or a file: the object that opened it is
  told by target-action (or reads a modal run's answer) and makes the
  change.

### Players (`UDGuiPlayer`, `UDMenuPlayer`)
- **Does:** run a GUI or a menu file as the game runs it: its clock, the
  mouse and keys given to it, a frame drawn each tick; log what it asks of
  the game. `UDGuiPlayer` seeks by running on from time 0, the named
  events sent again; `UDMenuPlayer` keeps the text its menus were edited
  to, for a restart.
- **Collaborates with:** `idUserInterfaceManager`, `UDMenuDisplay` and
  `UDMenuRenderer`; told of their text (an editor's, unsaved) by
  target-action.

### Previews (`UDShaderPreview`, `UDParticlePreview`; and `UDEffectPreview`)
- **Knows:** what it plays (a shader's parse; a particle decl's stages, an
  FX's actions or a material and its text), its clock, the last frame and
  why something is not drawn.
- **Does:** plays to a time, draws with GL where there is GL and in
  software where not (and for tests: `-softwarePicture`), tells its target
  and its transport at each frame.
- **Collaborates with:** `UDShaderRenderer`, `UDParticleModel`, `UDFXModel`,
  `UDSoftwareRenderer`, `UDGuiGLView`, `UDTransportController`.

### Transport (`UDTransportController`, `UDTransportPlayable`)
- **Does:** the time bar under every preview (its XIB, put in an editor's
  placeholder): Play and Pause, step, restart, a slider over the
  playable's span; tells its target after it moves the playable.
- **Decides:** nothing of what plays: the time, the span and the frame
  are the playable's.

### Players' views (`UDGuiView`, `UDMenuView`, `UDGuiGLView`, `UDOverlay`)
- **Does:** show a player's last frame (its triangles in a `UDGuiGLView`,
  else its software picture) and, designing, the canvas's selection over
  it (`UDOverlay`'s lines and triangles); turn the mouse, the keys
  (`UDGuiKeyForEvent`, `UDMenuKeyForEvent`), zoom and scroll into the
  player's or the canvas's calls; Edit's Cut, Copy, Paste and Delete sent
  to their design target.

### Timelines and stage (`UDFXTimelineView`, `UDEffectTimelineView`, `UDEffectStageView`)
- **Does:** draw an FX's actions or an effect's primitives as lanes over
  time, the time played marked; a click or a drag sends its lane and time
  to the target. The stage turns an Option-drag into its phase and offset
  for the effect editor, and a drag into the preview's camera.

### Canvases (`rvGEWorkspace`, `UDMenuCanvas`)
- **Does:** turn the mouse into selections, moves and sizes of a GUI's
  windows or a menu's items, and tell their editor which rects to write.
- **Decides (`rvGEWorkspace`):** the windows a click passes through (the
  locked, and those the run does not draw at its time:
  `-passedWindowsLocked:run:`) and the layers over the whole GUI it clicks
  through (`-layerWindowsAmong:`).

### GUIs (`idUserInterfaceManager`, `idUserInterfaceLocal`, `idWindow` and its kinds, `idDeviceContext`; ported)
- **Knows:** the manager: the GUIs loaded, the file system and decl
  manager, the cvars (`idCVarSystem`), the language dict, the keys down,
  the renderer and GUI model, whether it is editing (every window kept,
  each wrapped in its `editorWrapperClass`), what the GUIs warned of, ran
  and played. A GUI: its desktop, its state, its time. A window: its
  variables (`idWinVar`s), its registers, its scripts (`idGuiScript`), its
  children.
- **Does:** reads a GUI as the engine does, runs its windows' events and
  scripts at a time and draws them through the device context
  (`idDeviceContext`: materials, text, fonts) into the GUI model. Not the
  engine's: a window tree's name index while its scripts' names are looked
  up.
- **Collaborates with:** `idParser`, `UDSoftwareRenderer`, `idGuiModel`,
  `idWindowEditorWrapper` (the GUI editor's wrapper, a layer up).

### GUI editor's edits and selection (`rvGEModifier` and its kinds, `rvGEModifierStack`, `rvGESelectionMgr`, `rvGETransformer`, `rvGEOptions`; ported)
- **Knows:** a modifier: one edit of a window (moved, sized, hidden, its
  state, its scripts and variables, inserted, deleted, its z-order) and
  what it was before; the stack: the edits done and undone; the
  selection: the windows chosen; the options: the grid, its snapping, the
  colours (kept as a registry).
- **Decides:** whether an edit merges into the last (a drag one edit); what
  a point is over of the selection (`-hitTestX:y:`); whether the selection
  can be moved (none of its rects an expression); a rect snapped to the
  grid.
- **Does:** applies and undoes an edit, registered with a document's undo
  manager, its target told; the transformer moves or sizes the selection
  to typed numbers; the selection draws itself into a `UDOverlay`.

### GUI scripts (`rvGEScript`, `rvGEScriptStatement`) and windows (`rvGEWindowWrapper`)
- **Knows:** `rvGEScript`: the script language (its commands, their
  parameters and help, the events), a script's key ("onTime 500") and a
  variable's ("definefloat\t\"name\"") made and taken apart, the variable
  kinds, the variables every window has that scripts set. A statement: its
  command and parameters, or an if's condition and blocks.
  `rvGEWindowWrapper`: a window's state, variables and scripts as the
  editor keeps them.
- **Decides:** a statement's parameters by the rows they show in and back
  (resetTime's time, set "cmd"'s row more, the empty ones it may go without
  off the end), an empty condition as 1, whether an else may be added,
  where a moved statement goes; an event's parameter as entered (a time
  not below 0, a name event1); a new event's key (a time 1 s after the
  last, a name not used) and a new variable's; what a command's parameter
  names (a window, a variable, a sound).
- **Does:** reads and writes a script as statements; makes a window's
  scripts or variables anew with one changed, added, renamed or taken out
  (`-scriptsWith:text:renamedTo:`, `-variablesWithPart:ofIndex:text:message:`),
  for the workspace's one edit (`-setScripts:variables:of:named:message:`);
  lists the windows from one down.

### GUI editor and its scripts pane (`UDGuiEditorViewController`, `UDGuiScriptsController`, `UDGuiItemPropertiesController`)
- **Does:** runs a GUI (`UDGuiPlayer`) or designs it on the canvas, keeps
  the run's windows mapped to the design's; the scripts pane shows the
  window's events, variables and the chosen event's statements (an
  outline, an else a row of its if's) and turns the user's changes into
  the statements' and the wrapper's, applied as one workspace edit each;
  the item properties pane (rvGEItemProps' pages) edits the selected
  window's state keys.
- **Collaborates with:** `rvGEWorkspace` (its `rvGEModifierStack`,
  `rvGESelectionMgr`), `rvGETransformer`, `rvGEWindowWrapper`, `rvGEScript`,
  `UDGuiView`, `UDGuiEditorOptionsController`, `UDReferencePicker`,
  `UDExpressionEditor`, `UDTransportController`.

### Language servers (`UDGameLanguageServer`, `UDScriptLanguageServer`, `UDWolfScriptLanguageServer`, `UDEffectLanguageServer`, `UDExtDataLanguageServer`, `UDIcarusLanguageServer`)
- **Role:** interfacers: LSP in, the languages' objects asked, LSP out.
- **Knows:** the texts as open or in the game's file system, the objects
  read from them (until a file changes), the project's file system.
- **Does:** turns a position into a byte and asks the library what is
  there (`UDWolfScriptPlace`, `UDIcarusText`'s places, `UDGPPlace`,
  `UDExtSource`'s places), what it is and names (`UDWolfScriptParam`,
  `UDIcarusLanguage`, `UDEffectDialect`, `UDExtKey`; idScript's
  definitions and events, `UDScriptIndex`, `UDScriptEvents`), where its files are;
  lists the files it is told of from the file system; turns the answers
  into completion items, hover text, locations, and problems into
  diagnostics (the base class: positions, publishing).
- **Decides:** nothing of a language: no tokenizing, no argument roles,
  no paths; only how an answer is shown (an item's kind, its range).
- **Collaborates with:** LSPServerKit (`UDLanguageServer`: the lifecycle
  and the open documents, over `UDJSONRPCConnection`), the libraries' objects, the game's
  file system, given by its `projects` (`UDGameLanguageServerProjects`:
  the file system of the project in a folder; `udscript-lsp`'s
  `UDProjectWorkspaces` starts and holds the workspace). The folders and
  extensions it lists are the libraries' (`UDScriptIndex`'s
  `+scriptFolders`, `UDEffectDialect`'s), the words it offers theirs
  (`UDEffectKnownWord`).
