# UDMenus: Jedi Academy's menus — specification

## (a) Scope

UDMenus reads, paints and runs the menu files of Team Arena (the language
the others grew from), Return to Castle Wolfenstein's two games and Jedi
Academy's two games, as each game reads and runs them, and keeps where each
keyword is in the text so that the menu editor changes a value without
touching anything else. This document covers what Jedi Academy adds to
that, or does differently:

- reading a menu file in each of Jedi Academy's games: multiplayer (jamp)
  reads it as Team Arena does, with the precompiler; single player (jasp)
  reads it a word at a time, names in place of numbers, and warns rather
  than fails;
- the keywords, item types, script commands, assets, fonts, feeders and
  ownerdraws Jedi Academy adds, and the defaults it changes;
- how its menus paint, run their scripts and are loaded;
- its fonts (`fonts/*.fontdat`) and its strings (`strings/<language>/*.str`,
  the StringEd files a menu's `@NAME` text refers to);
- the tables the menu editor and its script editor show for Jedi Academy:
  the UI module's own commands (`uiScript …`) and the cvars each game
  registers.

The rest of the library (Team Arena's language, from ioquake3's Team Arena
UI; RTCW's additions, from iortcw), the renderer
(`docs/specs/jka/renderer.md`), the menu editor (`Sources/Quarry/MenuEditor`)
and the editing of a menu's text (`UDMenuEditing`) are outside this
document. There is no menu language server in `udscript-lsp` and no menu
case in `Tests/LSPServerKit`.

This document and `Sources/Libraries/UDMenus/Data/jka-menus.json` (the data
file, section (i)) are written from the games' behaviour and their shipped
files, and are what the code implements. The keyword, command, cvar,
feeder, ownerdraw and animation names, the file and folder names and the
numbers are what the games' files use and are given as data. Every
description in the data file is ours.

Words used here:

- *Multiplayer*, *single player*: Jedi Academy's two games, the dialects
  `jediAcademyMultiplayer` (bit `UDMenuJAMP`) and `jediAcademySinglePlayer`
  (bit `UDMenuJASP`). *Jedi Academy* alone: both (`UDMenuJA`). *Team Arena's*:
  what Team Arena does, which is also what Jedi Academy does unless this
  document says otherwise.
- *The UI*, *the cgame*: the two modules that read menus (`UDMenuModuleUI`,
  `UDMenuModuleCGame`); the cgame reads the HUD's.
- *Text*: a file's bytes, Latin-1, a byte to a character. *Case ignored*:
  compared with ASCII letters folded.
- *A word* (single player): what Team Arena's shared tokenizer
  (`UD_COM_ParseExt`, ioquake3's) returns: a run of characters up to a blank,
  or a quoted string without its quotes, `//` and `/* */` comments skipped.
- *Message*: a `UDMenuProblem` (file, line, message, error or warning) in the
  display's `problems`. IDs (M3, I2, …) are section (h)'s.
- *Screen units*: the 640 × 480 space menus are laid out in.

## (b) The API

### `UDMenuDialect.h`

`UDMenuDialects` (options): `UDMenuTA` = 1, `UDMenuWolfSP` = 2,
`UDMenuWolfMP` = 4, `UDMenuJAMP` = 8, `UDMenuJASP` = 16; `UDMenuWolf`,
`UDMenuJA`, `UDMenuAll` the unions. `UDMenuModule`: `UDMenuModuleUI`,
`UDMenuModuleCGame`. `UDMenuList`: `path`, `module`.

`UDMenuDialect`: `+teamArena`, `+wolfSinglePlayer`, `+wolfMultiplayer`,
`+jediAcademyMultiplayer`, `+jediAcademySinglePlayer` (one shared object
each), `+dialectsOfGame:` (Jedi Academy: single player first),
`+dialectOfFormat:` (`jka.menu` single player, `jka.mpmenu` multiplayer),
`+dialectsOfFormat:inProfile:` (the dialects a file of that format may be
read in: the format's first, then those of the profile's other menu
formats, each once; empty where neither names a menu format); `bit`,
`-isOneOf:`, `game`, `name`, `readsWithPrecompiler`, `readsStringEdKeys`,
`warnsInsteadOfErrors`, `globalDefinesFile`, `scriptLength`, `maxMenus`,
`maxMenuItems`, `maxMultiCvars`, `maxMenuDefFile`, `menuLists`,
`defaultMenuList`, `defaultHUDList`, `testHUDMenu`, `itemKeywords`,
`menuKeywords`, `scriptCommands` (each a list of names in table order),
`-itemKeywordParser:`, `-menuKeywordParser:`, `-scriptCommand:` (a keyword's
or command's method, looked up with case ignored; `NULL` for one the dialect
lacks), `-nameOfItemType:`, `-shortNameOfItemType:` (without `ITEM_TYPE_`),
`-itemTypeHasEditField:`, `-itemTypePaintsMaxEditField:`,
`-itemTypeHasModel:`, `-itemTypeHasTextScroll:`,
`-readsValueByNameOfKeyword:`, `-itemTypeNamed:`, `-windowStyleNamed:`,
`-alignmentNamed:`, `-itemFlagNamed:`, `-animationNamed:` (each −1 for an
unknown name), `-gameFillsFeeder:`, `-deferReasonNamed:` (−1 for none),
`-cvarOfDeferReason:`, `-deferReasonTakesMenu:`.

The selectors the tables give are the method names the tests see:
`menuKeywordParser:"IGNOREESCAPE"` is `MenuParse_ignoreescape:` in single
player (a test asserts it). The methods are named `MenuParse_<keyword>:`,
`ItemParse_<keyword>:` and `Script_<Command>:display:` (ioquake3's
convention), Jedi Academy's included.

### `UDMenuDefs.h`

The Jedi Academy values are the data file's (`windowFlags`, `cvarFlags`,
`modelItemFlags`, `itemTypes`, `fontStyles`): `WINDOW_INACTIVE` 0x8,
`WINDOW_PLAYERCOLOR` 0x01000000, `WINDOW_SCRIPTWAITING` 0x02000000,
`WINDOW_INTRANSITIONMODEL` 0x04000000, `WINDOW_IGNORE_ESCAPE` 0x08000000,
`CVAR_SUBSTRING` 0x10, `ITF_G2VALID` 1, `ITF_ISCHARACTER` 2, `ITF_ISSABER`
4, `ITF_ISSABER2` 8, `ITF_ISANYSABER`, `ITEM_TYPE_TEXTSCROLL` 14,
`ITEM_TYPE_INTSLIDER` 15, `UD_JA_STYLE_DROPSHADOW` 0x80000000,
`UD_JA_STYLE_BLINK` 0x40000000, `UD_MAX_TEXTSCROLL_LINES` 256,
`UD_MAX_MULTI_CVARS` 64 (the largest dialect's; each dialect's own is
`maxMultiCvars`). The tests use `WINDOW_PLAYERCOLOR`, `WINDOW_FORECOLORSET`,
`WINDOW_IGNORE_ESCAPE`, `WINDOW_STYLE_FILLED`, `ITEM_ALIGN_CENTER`,
`ITEM_ALIGN_RIGHT`, `ITEM_TYPE_BUTTON`. Several share a bit with another
game's flag (0x01000000 is RTCW's `WINDOW_IGNORE_HUDALPHA`, 0x02000000 RTCW
multiplayer's `WINDOW_MODAL`, 0x10 RTCW's `CVAR_NOTOGGLE`); the dialect says
which a file means.

### `UDMenu.h`, `UDMenuItem.h`

`UDMenu` — `-initWithAssets:dialect:`, `-initWithAssets:`, `dialect`,
`-is:`, `assets`, `items`, `-parse:`, `-postParse`, `-updatePosition`, and
the fields Jedi Academy adds: `onAccept`, `descX`, `descY`, `descColor[4]`,
`descAlignment`, `descScale`, `descTextStyle`, `appearanceIncrement`,
`appearanceTime`, `appearanceCnt`, and the window's (`UDMenuWindow`)
`delayTime`, `delayedScript` (single player's waiting script: its time and
the rest of the script). Tests read `descX`, `descColor`, `descAlignment`.

`UDMenuItem` — `-init`, `-parse:`, `dialect`, `-is:`, `-validateTypeData`,
`-initControls`, `listBox`, `editField`, `multi`, `model`, `textScroll`,
`-setScreenCoordsX:y:`, `-updatePosition`, and the fields: `font`, `accept`,
`text2`, `text2alignx`, `text2aligny`, `descText`, `itemFlags`,
`selectionNext`, `selectionPrev`, `appearanceSlot`, `invertYesNo`,
`xoffset`, `disabled`, `value`; the list box's `scrollhidden`; the model's
`g2mins[3]`, `g2maxs[3]`, `g2scale[3]`, `g2skin`, `g2anim`. Tests read
`descText`, `text`, `type`, `textalignment`. `UDMenuTextScroll` (the text
scroll's data): `startLine` (the first line shown), `endLine` (the last
line shown), `lineHeight`, `maxLineChars` (the longest line in characters),
`drawPadding` (what is left below the last line), `lines`.

### `UDMenuDisplay.h`

The declarations this document concerns: `UDMenuFont` (`Text`, `Small`,
`Big`, `Small2`, `Handwriting`, `Count`; `Medium` = `Text`);
`UDMenuAssets`' `fontName[]`, `fontPointSize[]`, `fontRegistered`, `sounds`
(a dictionary from the asset keyword to the sound named),
`-registerFont:pointSize:as:`, single player's font list (`listedFonts`,
`-listFont:`); `-initWithFileSystem:module:dialect:`, `module`, `dialect`,
`-is:`, `fileSystem`, `assets`, `menus`, `problems`, `-loadMenus:reset:`,
`-parseMenuFile:`, `-parseMenuText:name:`, `-menusOfFile:`,
`-replaceMenusOfFile:withText:`, `-reset`, `-menuNamed:`, `renderer`,
`realTime`, `-cvarString:`, `-cvarValue:`, `-setCvar:value:`, `-hasCvar:`,
`-print:file:isError:`, `deferredScript`, `deferredScriptItem`,
`-textWidth:font:scale:limit:`, `-textHeight:font:scale:limit:`,
`-drawTextX:y:font:scale:color:text:adjust:limit:style:`,
`-drawTextWithCursorX:y:font:scale:color:text:cursorPos:cursor:limit:style:`,
`-stringEdString:` (the string of a reference, "" for none) and
`-resolvedText:` (a text, its `@` reference resolved in Jedi Academy).

### `UDMenuSource.h`, `UDMenuWindow.h`

`UDMenuProblem` (`file`, `line`, `message`, `isError`), `UDMenuKeyword`,
the six initializers (file or text, with or without dialect and module),
`fileName`, `dialect`, `fileSystem`, `module`, `problems`, `-readToken:`,
`-readWord:`, `-skipNumberOnLine` (single player: a number left on the line
read and dropped), `-parseFloat:`, `-parseColor:`, `-parseInt:`,
`-parseRect:`, `-parseString:`, `-parseScript:`, `-error:`, `-warning:`,
`tokenStart`, `tokenEnd`, `line`; `UDMenuWindow`'s
`-parseName:into:lookUp:warning:` and
`-parseKeyword:start:line:from:unknownFormat:failedFormat:`,
`+parserForKeyword:dialect:`, `+keywordsOfDialect:`.

### `UDMenuRendering.h`, the font and the strings

`-registerJAFont:` (optional in the protocol): the font of a name, read
once per name, its shader registered; a font of no glyphs where the file is
not there. `UDMenuRenderer` implements it.

`UDMenuJAFont` (only the library uses it): `UD_JA_FONTDAT_SIZE` (7180),
`UD_JA_GLYPH_COUNT` (256), the glyph struct `UDMenuJAGlyph` (`width`,
`height`, `advance`, `xOffset`, `baseline`, `s1`, `t1`, `s2`, `t2`);
`-initWithData:name:` (the file's bytes, or nil), `name`, `shaderName`,
`+shaderNameOf:`, `+fileNameOf:`, `pointSize`, `height`, `ascender`,
`descender`, `isAlienAlphabet`, `shader` (settable), `-glyphOf:`,
`-advanceOf:`, `-widthOf:scale:`, `-heightAtScale:`.

`UDStringEdPackage`: `-initWithFileSystem:language:`,
`-loadText:fileName:` (nil where the text read, else its message),
`-stringOf:` (case ignored; "" for none), `count`, `problems`.

### `UDMenuScriptCommands.h`

`UDMenuArgumentKind`, `UDMenuScriptArgument` (`name`, `kind`, `wordCount`,
`optional`), `UDMenuScriptCommand` (`name`, `arguments`, `summary`, `games`,
`syntax`), `UDMenuCvar` (`name`, `defaultValue`, `module`),
`UDMenuScriptStatement`, `UDMenuScript`, and the dialect's
`menuScriptCommands`, `gameScriptCommands`, `gameScriptWord` (`uiScript`),
`-commandOfStatement:argumentStart:`, `-menuScriptCommandNamed:`,
`-gameScriptCommandNamed:`, `menuScriptKeywords`, `itemScriptKeywords`,
`cvars`, `-cvarNamed:`, and the display's `cvarsNamedInMenus`. The command
signature table (ours) and the generated tables (section i) are selected by
dialect bit.

### Callers

- `Sources/Quarry/Extension/UQFileFormat.m`: the formats `jka.menu` and
  `jka.mpmenu` (game profile `Sources/Libraries/UDCommon/Games/jka.json`:
  `ui/jamp/*.menu` is `jka.mpmenu`, other `ui/*.menu` `jka.menu`) open the
  menu editor.
- `Sources/Quarry/MenuEditor`: `UDMenuPlayer` (a display per dialect, the
  lists loaded, `+dialectsOfFormat:inProfile:`), the editor
  (`nameOfItemType:`, `readsValueByNameOfKeyword:`, `itemKeywords`,
  `menuKeywords` to show a row only where the dialect has the keyword),
  `UDMenuScriptsController` (`menuScriptCommands`, `gameScriptCommands`,
  `gameScriptWord`, `commandOfStatement:argumentStart:`, `cvarNamed:`,
  `cvars`, `menuScriptKeywords`, `itemScriptKeywords`).
- Tests: `Tests/UDMenus/*`, `Tests/Quarry/UDMenuViewerTests.m`,
  `Tests/Extension/UQExtensionTests.m` (section g).

### What the library uses

- `UDIdLib`: `idParser` (the precompiler) and `idLexer`'s
  `LEXFL_ALLOWATSIGNNAMES` (an `@` starts a name token) for multiplayer;
  `idToken`.
- `UDQShared` (ioquake3's `q_shared.c`): `UD_COM_ParseExt`,
  `UD_COM_ParseExtIn`, the parse session and its line count, for single
  player's words and the scripts' words; `Q_IsColorString`, `ColorIndex`,
  `g_color_table` for colour codes.
- `UDCommon`: `UDGameType` (`UDGameTypeJediAcademy`), the game profile's
  formats (`jka.menu`, `jka.mpmenu`), `idFileSystem`'s
  `listFilesTree:extension:sorted:inGameDir:error:` (the strings), the
  `idFileSystemReading` protocol.
- `UDRenderer` through `UDMenuRendering`: `registerShaderNoMip:`,
  `setColor:`, `drawStretchPicX:y:w:h:s1:t1:s2:t2:shader:`, and the optional
  `registerJAFont:`.

## (c) Jedi Academy's menu language

### Reading a file

**Multiplayer** reads a menu file as Team Arena does (the precompiler:
`#include`, `#define`, `#if…`), with two differences:

- When the UI reads a file, it first reads `ui/jamp/menudef.h` (the
  dialect's `globalDefinesFile`) through the same precompiler and keeps its
  defines for the file: a menu says `type ITEM_TYPE_BUTTON` and gets 1. The
  defines file's own messages are dropped. The cgame reads no defines file,
  so the same menu read by the cgame fails where it uses a define (a test
  asserts that the cgame's reading has problems). A source made from text
  with no file system (an editor's buffer with none) reads no defines file.
- A name may start with `@`: `@MENUS_PLAY` is one name token, the `@`
  included (the lexer's `LEXFL_ALLOWATSIGNNAMES`, set for both modules).
  Such a token is a StringEd reference (section f) wherever a string is read.

Its messages are Team Arena's (errors), but for the few section (h) gives
it.

**Single player** reads the file a word at a time; there is no precompiler,
no `#include` and no `#define`:

- *A token* (`readToken:`): the next word, across line breaks.
- *A string* (`readWord:`, `parseString:`): the next word that is not
  empty, across line breaks (an empty quoted string is passed over).
- *A number* (`parseInt:`, `parseFloat:`): the next word *on the same line*,
  converted as C's `atoi`/`atof` convert it (leading digits; 0 for a word
  that is not a number). No word left on the line: warning P1, and the
  keyword fails. A sign is part of the word.
- *A colour*, *a rect*: four numbers so read.
- *A script*: a word whose first character is `{`, then words up to one
  whose first character is `}`; the script kept is Team Arena's form (each
  word longer than one character in quotes, each followed by a space), cut
  to the dialect's `scriptLength` less one byte.
- Braces are recognized by a word's first character, so `{a` is a brace.
- Every message is a warning (the dialect's `warnsInsteadOfErrors`).
- Where the text ends, every read fails (the game would read empty words for
  ever; the reader stops).
- A keyword's place (`UDMenuKeyword`) runs from the keyword's first byte to
  the end of the last word it read, as with the precompiler.

### Limits and lists

| | Multiplayer | Single player |
|---|---|---|
| A script's bytes | 2048 | 4096 |
| Menus | 128 | 64 |
| Items in a menu | 512 | 150 |
| Rows of a cvar list | 64 | 64 |
| A HUD list file's bytes | 8192 | 4096 |
| Menu lists (UI, UI, cgame) | `ui/jampmenus.txt`, `ui/jampingame.txt`, `ui/jahud.txt` | `ui/menus.txt`, `ui/ingame.txt`, `ui/jahud.txt` |
| Default menu list, HUD list | `ui/jampmenus.txt`, `ui/jahud.txt` | `ui/menus.txt`, `ui/jahud.txt` |
| HUD menu read when one is missing | `ui/testhud.menu` | `ui/testhud.menu` |

Past the item limit, an `itemDef` is read as Team Arena's is (its words
then read as the menu's keywords); single player also warns M5.

### Keywords

Every Team Arena menu and item keyword is in both games' tables. The
keywords Jedi Academy adds, which game has each, and what its value is,
are the data file's `menuKeywords` and `itemKeywords`. A keyword is looked
up with case ignored. Besides the RTCW keyword `accept` (single player
only), there are:

- menu: `appearanceIncrement`, `descAlignment`, `desccolor`, `descX`,
  `descY`, `descScale`, `onAccept` (both); `descTextStyle`, `ignoreescape`
  (single player);
- item: `appearance_slot`, `desctext`, `flag`, `font`, `isCharacter`,
  `isSaber`, `isSaber2`, `model_g2mins`, `model_g2maxs`, `model_g2skin`,
  `model_g2anim`, `text2`, `text2alignx`, `text2aligny`, `lineHeight`,
  `invertyesno`, `scrollhidden` (both); `model_g2scale`, `rectcvar`,
  `maxLineChars` (multiplayer); `selectNext`, `selectPrev`,
  `cvarSubString`, `xoffset` (single player).

Multiplayer's game has an `xoffset` entry whose name ends in two tab
characters, which no word matches: multiplayer has no `xoffset` keyword (a
file that says it gets Team Arena's unknown-keyword error), and it is not in
multiplayer's table.

How each reads (the value kinds are the data file's `valueKinds`):

- `appearance_slot`, `isCharacter`, `isSaber`, `isSaber2`, `invertyesno`,
  `descX`, `descY`, `descTextStyle`, `lineHeight`, `maxLineChars`,
  `xoffset`, `font`: a whole number. `isCharacter`, `isSaber`, `isSaber2`
  set (not 0) or clear (0) the item's `ITF_ISCHARACTER`, `ITF_ISSABER`,
  `ITF_ISSABER2`. In multiplayer the cgame does not know `isSaber` and
  `isSaber2`: they fail there (Team Arena's failure error follows).
  `lineHeight` and `maxLineChars` first make the item's type data; with
  none (an item whose type has none) they fail; they set the text scroll's
  values only where the type data is a text scroll, but pass for any type
  data. `font` makes the type data first.
- `text2alignx`, `text2aligny`, `descScale`, `appearanceIncrement`: a number.
- `desctext`, `text2`, `model_g2skin`: a string (kept as written: an `@`
  reference stays one; it is resolved where painted). `model_g2skin` makes
  the type data first; an empty skin is accepted, and in single player
  clears the model's skin.
- `desccolor`: four numbers.
- `onAccept`, `accept`, `selectNext`, `selectPrev`: a script.
- `scrollhidden`: no value; a list box (type 6 with its data) hides its
  scroll bar; any other item passes.
- `cvarSubString`: no value; adds `CVAR_SUBSTRING` to the item's cvar flags.
- `ignoreescape`: a number; not 0 adds `WINDOW_IGNORE_ESCAPE`.
- `model_g2mins`, `model_g2maxs`, `model_g2scale`: three numbers, after the
  type data is made; any of them unreadable fails the keyword; they are
  kept where the item is a model.
- `model_g2anim`: a string, after the type data is made; empty: accepted,
  nothing set. Otherwise the name is looked up in the game's animation list
  (case ignored): found, the model's animation is its number; not found,
  warning I7 and the keyword still passes.
- `flag`: a string, looked up in `itemFlags` (case ignored; one name,
  `WINDOW_INACTIVE`, 8): found, its value is added to the item's window
  flags; not found, warning I6, and the keyword passes.
- `rectcvar`: reads one token and passes (the rect comes from the cvar only
  while the game runs).
- `descAlignment`: single player reads a name (below); multiplayer a
  number, and where it has none, warning M6 and the keyword fails.

Team Arena keywords that read differently:

- `forecolor` (menu and item): four numbers, but a negative one stops the
  reading there: the window's `WINDOW_PLAYERCOLOR` is set, the keyword
  passes, the numbers read before it are kept in the fore colour and
  `WINDOW_FORECOLORSET` is set only by those numbers already read (a first
  number negative sets neither the colour nor `WINDOW_FORECOLORSET`; a test
  asserts `forecolor -1` gives player colour and no fore colour set). What
  is left on the line is then read as the next keyword.
- `style` (menu and item), `type`, `textalign` (item), `descAlignment`
  (menu), `flag` (item): single player reads a *name*, not a number
  (`readsValueByNameOfKeyword:` is true for these five, case ignored, in
  single player alone; false for `textstyle`, `border` and the rest, and
  false in every other dialect). The names are the data file's
  `windowStyles`, `itemTypes` (the first fifteen, 0 to 14), `alignments`,
  `itemFlags`; a name is matched with case ignored. An unknown name:
  warning W1 (style), I4 (type), W2 (alignments), I6 (flag); the value is
  left as it was and the keyword passes. A `type` found also makes the type
  data.
- `style`, `textalign` in multiplayer: a number; where there is none,
  warning W3 (style) or I5 (text alignment), and the keyword fails.
- `elementwidth`, `elementheight` in multiplayer: fail where the item has no
  type data after it is made.
- `cvarStrList`: in Jedi Academy, a first word `feeder` (case ignored) on
  an item whose feeder (`feeder`, kept in `special`) is one the game fills
  (multiplayer 0x13 or 0x28, single player 0x10 or 0x17: the data file's
  `gameFilledFeeders`) means the list is the game's: the keyword passes,
  the list stays empty. In single player the end of the text inside the
  list is warning I1, not Team Arena's error; the same for `cvarFloatList`.
  A list holds up to the dialect's `maxMultiCvars` rows.
- `asset_model`: a string. In Jedi Academy, the word `ui_char_model` (case
  ignored), read by single player or by multiplayer's UI, stands for
  `models/players//model.glm` (the player's own model; the game fills in
  the cvar's value, which the editor does not have). Then: a name ending in
  `.glm` (case ignored) is a Ghoul2 model: it becomes the item's model and
  `ITF_G2VALID` is set; any other name, where the item has no model yet,
  becomes its model and `ITF_G2VALID` is cleared, and otherwise changes
  nothing. Team Arena's random angle is not given.
- The menu's `font`: in Jedi Academy it names the medium font, with point
  size 0, where no font was registered yet (single player also adds it to
  its font list, section e); Team Arena's registers point size 48.

### Item types

0 to 13 are Team Arena's. 14 is `ITEM_TYPE_TEXTSCROLL` in both games (it
gets a text scroll as its type data); 15 is `ITEM_TYPE_INTSLIDER` in
multiplayer, a name only (no type data, painted as nothing of its own).
`nameOfItemType:` gives these names in Jedi Academy (RTCW's 14 and 15 mean
other things). The types with an edit field are Team Arena's (edit field,
numeric field, yes/no, bind, slider, text); multiplayer's numeric field also
gets the longest edit field to paint (`itemTypePaintsMaxEditField:`), as the
edit field does.

### Script commands

Which commands each game has, their arguments and what they do are the
data file's `scriptCommands`. Team Arena's `conditionalopen` and
`setplayerhead` are in neither game; `setteamcolor`, `setplayermodel` and
`playlooped` only in multiplayer. Commands are looked up with case ignored.

A Jedi Academy command may *stop the script*: the rest of it is not run
(`defer`, `delay`). Every other command lets the script go on. A command the
dialect does not have is the game's own: its arguments are passed over up to
the next `;` (ours).

Arguments are read as Team Arena's commands read theirs (one script word at
a time; `*name` below means the value of the cvar `name`):

- `close <menu>`: in Jedi Academy the word `all` (case ignored) closes every
  menu (a test asserts it; in Team Arena it is a menu's name).
- `setitemcolor <item> <which> <r g b a>`: multiplayer's item may be
  `*name`. `which` is `backcolor`, `forecolor` (also sets
  `WINDOW_FORECOLORSET`) or `bordercolor`, case ignored.
- `setplayermodel <word>`: multiplayer sets the cvar `model`.
- `setcvar <cvar> <value>`: in single player the value `(NULL)` (case
  ignored) means the empty string.
- `setitemrectcvar <item> <cvar>`: the first item of the name in the
  script's menu gets the cvar's four numbers as its rect, x and y added to
  the menu's x and y (a test asserts the x). Where the cvar holds fewer than
  four, the item's rect is set to all zeros.
- `setitembackground <items> <shader>`: every matching item's background.
- `setitemtext <items> <text>`: for each matching item: a text starting `*`
  makes the item show the cvar named after the `*` (multiplayer first
  clears the item's text; the item's edit field, where it has one and is of
  an edit-field type — any type in single player — gets −1 as its minimum,
  maximum and default); any other text becomes the item's text (a test
  asserts it), and a text scroll goes back to its first line (single player
  takes the item's cvar's value instead where the item has a cvar;
  multiplayer builds its lines again where next painted).
- `setitemcolorcvar <items> <which> <cvar>`: multiplayer; the items may be
  `*name`; the colour is up to four numbers of the cvar's value, those
  missing 0.
- `setitemrect <items> <x y w h>`: each matching item's rect; in
  multiplayer relative to the menu (the menu's x and y added).
- `setcvartocvar <cvar> <from>`: the first cvar gets the second's value (a
  test asserts it).
- `scale <items> <factor>`: multiplayer; the items may be `*name`. Each
  matching item is moved at once (a transition of time 1 and amount 1) to
  a rect `factor` times as wide and high, shifted right by half the change
  in its *height* and down by half the change in its *width* (as the game
  does).
- `disable <items> <number>`: multiplayer; the items may be `*name`; the
  matching items *of the focused menu* are disabled (not 0) or enabled (0),
  and lose `WINDOW_MOUSEOVER`.
- `defer <reason> [<warning menu>]`: the reasons are the data file's
  `deferReasons`, case ignored. `VideoSetup <menu>`: where `ui_r_modified`
  is not 0, the warning menu is opened and the script stops; `RulesBackout`:
  where `ui_rules_backout` is not 0 the script stops; the cvar is set to 0
  either way. A reason missing, a `VideoSetup` without its menu, or an
  unknown reason: nothing happens and the script goes on. Where it stops,
  the display keeps the rest of the script (what follows the arguments, at
  most 1023 bytes) as `deferredScript` and the item as `deferredScriptItem`.
  A test asserts: with `ui_r_modified` 1, `defer VideoSetup ud_warning ;
  setcvar ud_applied 1` opens `ud_warning` and leaves `ud_applied` empty;
  `rundeferred` then sets it.
- `rundeferred`: runs the kept rest, as the kept item's script; nothing
  where there is none.
- `transition2 <items> <x y w h> <time> <amount>`: each matching item moves
  from where it is to the rect, Team Arena's transition otherwise; but
  every item starts from the *first* matching item's rect. Anything
  unreadable after the name: warning S1.
- `transition3 <items> <3 numbers> <3 numbers> <2 numbers> <time> <amount>`
  (single player): a model's view box and field of view animated. The
  editor reads the ten words and draws nothing of it; fewer than ten:
  warning S2.
- `activate <menu> <item>`: the item of that name in that menu loses
  `WINDOW_INACTIVE`.
- `openGoToMenu`, `stopVoice`, `incrementfeeder`, `decrementfeeder`: no
  arguments; nothing in the editor. `playVoice <sound>`: reads its sound.
- `setitemflag <item> <number>`: the first item of that name in the
  script's menu gets the number's bits (as C's `atoi`) added to its window
  flags.
- `showMenu <menu>`: the menu is made visible and focused (its `onOpen` not
  run) and each of its items' cvar flags become `CVAR_SHOW` alone. No such
  menu: warning S3.
- `delay <milliseconds>`: the script stops; the item running it gets
  `WINDOW_SCRIPTWAITING`, the time (the display's time plus the
  milliseconds) and the rest of the script. Painting runs the rest once the
  time has passed (section d). No number: warning S4, and the script stops
  anyway.

Opening a menu (Team Arena's: visible, focused, its `onOpen` run): in
single player, where the `onOpen` script stopped at a `delay`, the menu
itself takes the waiting state (its flag, time and rest); in both games the
menu's appearance time goes back to 0, and single player's appearance count
to 0 too.

### Cvar tests

`enableCvar`/`disableCvar`/`showCvar`/`hideCvar` with `cvarTest` are Team
Arena's: the cvar's value is compared, case ignored, with each word of the
list. Single player's `cvarSubString` turns it round: the item's *first*
listed word is compared, case ignored, with each word of the cvar's value
(a cvar holding a list).

### The UI module's commands and the cvars

`uiScript <command> …` runs the UI module's own command; Jedi Academy's,
with their arguments as each game reads them, are the data file's
`uiScripts` (the argument names are ours, after their kinds). The cvars
each game registers (name, default, the module registering it first) are
the data file's `cvars`. A test asserts multiplayer's `se_language`
defaults to `english` and Team Arena has none.

The keywords whose values are scripts (`menuScriptKeywords`,
`itemScriptKeywords`) are those of the dialect's tables among, in this
order: menu — `onOpen`, `onClose`, `onESC`, `onAccept`, `onROQDone`; item —
`action`, `accept`, `onFocus`, `leaveFocus`, `mouseEnter`, `mouseExit`,
`mouseEnterText`, `mouseExitText`, `selectNext`, `selectPrev`,
`doubleclick` (ours; tests assert multiplayer's menu list is `onOpen`,
`onClose`, `onESC`, `onAccept`).

### Feeders, ownerdraws, animations

The list feeders and ownerdraws of multiplayer are those of
`ui/jamp/menudef.h`, which the game ships; single player's menus write
numbers, and its feeders and ownerdraws are the numbers its retail menus
use (the data file's `feeders`, `ownerdraws`, `ownerdrawFlags`). They are
names for the editor to show; the menus' code paints no ownerdraw and fills
no feeder.

The animation names `model_g2anim` takes are each game's animation list,
which UDExtData's data file carries (`tables.animationsMP`,
`tables.animationsSP` in `Sources/Libraries/UDExtData/Data/extdata.json`).
A name's number is its place in its game's list, from 0; nothing uses the
number but the stored model.

### Assets

`assetGlobalDef` in Jedi Academy:

- Fonts: multiplayer's `font`, `smallFont`, `bigFont`, `small2Font` read a
  string and a number (both needed), the number not used (point size 0).
  Single player's `mediumFont`, `smallFont`, `bigFont` read a string (where
  missing: warning A1, naming `font` for `mediumFont`) and then a number on
  the same line if there is one, not used; each font named is added to
  single player's font list (no name twice; section e), and only
  `mediumFont` is kept as the medium font. Single player's `font` keyword is
  not a font. In the UI, the medium font marks the assets' font registered
  (so a menu's `font` registers none).
- The other Team Arena keywords: in single player a missing value is
  warning A1, and the assets fail.
- The UI's sounds (the UI module only): multiplayer's `moveRollSound`,
  `moveJumpSound`, `datapadmoveSaberSound1` to `6` read the next token
  where there is one, and go on either way; single player's
  `forceChosenSound`, `forceUnchosenSound`, `datapadmoveRollSound`,
  `datapadmoveJumpSound`, `datapadmoveSaberSound1` to `6` read a string
  (missing: A1, the assets fail). Each is kept in `sounds` under its
  keyword (a test asserts `sounds[@"forceChosenSound"]`).
- `precacheSound` (both, UI only): a script, read and not run.
- Any other word is passed over, in both games.

### Loading files

- *A menu file* (single player): the UI reads it as a source; where it is
  not there, message L1. The cgame: where the file is not there, message
  L2, then the dialect's test HUD menu, and where that is not there either,
  L3.
- *The file's top level* (single player): in the UI, a `{` is passed over,
  `}` ends the file, `assetGlobalDef` and `menudef` (case ignored) are read
  as Team Arena's, any other word is warning L4. Single player's cgame reads
  only `menudef`s: every other word, `assetGlobalDef` and braces included,
  is passed over silently.
- *A menu list* (UI): a missing list is Team Arena's message, then the
  default list. In single player a `{` is passed over and a word other than
  `loadmenu` is warning L5; the list ends at its end (the game would read
  empty words for ever).
- *The HUD list* (cgame) in Jedi Academy: where it is not there, a name that
  is a number (the game's way of asking for the default HUD) gives L6,
  another name L7; the default HUD list is read instead; where that is not
  there either, error L8, naming the default list. The cgame of Jedi Academy
  does not reset the display before reading (the menus already read stay).

## (d) Painting, running, displaying, keys

### Windows

- A shader-style window (`WINDOW_STYLE_SHADER`) with `WINDOW_PLAYERCOLOR`,
  in single player or in multiplayer's UI: it is tinted by the player's
  colour, the cvars `ui_char_color_red`, `_green`, `_blue` (each taken as a
  whole number) divided by 255, alpha 1. Its fore colour, where set, is
  then applied as in Team Arena, except in single player where the player's
  colour was used (one or the other).
- Single player draws nothing for the team-colour and cinematic styles.

### Item colours (the text colour)

Team Arena's (the focus pulse, blink, the cvar-disabled colour), and:

- Single player: an auto-wrapped text item does not pulse with the focus;
  nothing blinks.
- Multiplayer: a disabled item (`disable`) takes the menu's disabled
  colour; the ownerdraw colour too.
- Single player: an item with `WINDOW_INACTIVE` is grey (0.5, 0.5, 0.5, 1).

### Text

- The text shown is the item's text, `@` references resolved (section f);
  the text's extents are measured on the resolved text.
- `text2`: after the text, the second text (resolved) is drawn at the text's
  place plus (`text2alignx`, `text2aligny`), in the same colour, font,
  scale and style.
- A wrapped text (`WINDOW_WRAPPED`, lines at carriage returns): multiplayer
  puts 2 units between lines, not 5. An auto-wrapped text in multiplayer
  takes its line height from the font's height.
- An auto-wrapped text in single player: the item's `value`, where 0, is
  set once to how many box widths the whole text is (rounded); the text is
  broken at blanks into lines no wider than the box's width less
  `textalignx`, measured in the medium font at the item's scale (each line
  measured as it is built, including the character that made it too wide);
  lines up to the item's cursor position are skipped (its scroll), the
  first line shown then starting with an ellipsis (three full stops); each
  line is aligned on `textalignx` by `textalign` and drawn `height + 4`
  below the one before (height: the font's at the scale); where the next
  line would not fit (its bottom past the box's height less a line), the
  line drawn ends with an ellipsis, `special` is set to 1, and drawing
  stops. A line of 1023 bytes or more is cut there.

### Fields

- A text field: multiplayer shows the cvar's value with an `@` reference
  resolved. In Jedi Academy the field's painting limit is the item's rect
  width in pixels (section e), not characters; the value is drawn 8 units
  after the text in single player always, in multiplayer only where the
  item has a text.
- Yes/no: the words are the strings `MENUS_YES` and `MENUS_NO` (section f),
  swapped by `invertyesno`, in the item's text colour (not the focus
  colour).
- Multi: the cvar is read only where the item has one; a value matching no
  row shows `@MENUS_CUSTOM`, resolved; a setting starting `@` is resolved,
  and in multiplayer one starting `*` shows the cvar named after it; the
  text colour is used. Without a text, the setting is drawn `xoffset` units
  right of the text place.
- Slider (single player): the bar and the thumb are drawn 2 units lower
  (the thumb at y + 2, not y − 2).
- Bind with a text: in Jedi Academy the binding's name is drawn 8 units
  after the text, its scale lowered by 0.05 at a time (while above 0) until
  it ends before x = 640, and moved down by the difference between the
  text's height at the item's scale and at the lowered one (single player
  measures in the medium font, multiplayer in the item's font). Single
  player's colour without the focus is the text colour. A bind without a
  text in single player shows Team Arena's placeholder followed by a space
  and `1` or `0` (the cvar's value not 0, or 0).

### The text scroll (type 14)

- Its lines: the source text (`@` resolved) is broken into lines no wider
  than the item's width less the scroll bar's width less 10 units, measured
  in the item's font and scale: a blank at the start of a line is dropped; a
  line feed ends a line (and is not kept); where the line built so far is
  that wide or wider, it ends after the last blank or punctuation mark
  (`! ? , . ; :`) seen in it, or after the character before the one that
  made it too wide where there was none; at most 256 lines.
- Multiplayer: the lines are built from the item's text where it has none
  (where first painted, and again after `setitemtext` or a change of
  screen place, which also go back to the first line); where the item has a
  cvar, they are built again from the cvar's value each time it is painted.
  The scroll bar is always drawn.
- Single player: the lines are built each time it is painted, from the
  cvar's value where it has a cvar, else from its text (none: no lines);
  the scroll bar is drawn only where the lines are taller than the item
  less 2 units.
- The scroll bar: Team Arena's list box bar at the right edge (arrows,
  bar, thumb). The thumb's place is the bar's span times the first line
  shown over the most it can scroll (the line count less the lines that
  fit, plus one, at least 0); while dragged it follows the pointer within
  the bar.
- The lines from the first shown are drawn at (x + `textalignx` + 5,
  y + `textaligny` + 1), one `lineHeight` apart, in the fore colour, until
  the next would not fit; what is left below is kept as the padding.

### Descriptions

While the pointer is over a visible item with `desctext`, not waiting for a
key: in single player only where the item's cvar test enables it. The
resolved text is drawn in the second small font (font 4) at the menu's
(`descX`, `descY`), in the menu's description colour, at `descScale` (0
means 1), aligned on `descX` by `descAlignment`. Centred descriptions that
would run past x = 636 have their scale lowered by 0.001 at a time (while
above 0) until they fit; where the scale changed, they move down by the
difference between the text's height at the two scales, measured in the
medium font. Single player uses the menu's `descTextStyle`, multiplayer the
item's text style. The description is drawn before the item itself.

### Menus

- Single player, a menu or item with `WINDOW_SCRIPTWAITING`: when painted
  after its time, the flag is cleared and the rest of its script is run (a
  menu's as a script of an item of the menu with no flags; where that rest
  stops at another `delay`, the menu takes the new waiting state).
- Single player ignores a menu's `ownerdrawFlag`.
- A full-screen menu in single player is drawn in its back colour with its
  background, or the white shader where it has none.
- Appearance slots: items with no slot paint as usual. In multiplayer, for
  each slotted item painted, when the menu's appearance time has passed it
  is set to now plus `appearanceIncrement` and the count goes up by one; an
  item paints when its slot is not above the count. In single player, the
  slotted items that would paint are counted; an item paints when its slot
  is not above the count; after the items, where some would paint, the time
  has passed and the count is below the number of items, the time is reset
  and the count goes up by one.

### Keys

Key handling is Team Arena's in every dialect. Jedi Academy's `onAccept`,
`accept`, `selectNext`, `selectPrev`, `ignoreescape` and `WINDOW_INACTIVE`
are read and kept for the editor; the menu player does not act on them.
The game runs `onAccept` on Enter in the menu, an item's `accept` on Enter
on the item, does not close a menu with `ignoreescape` on Escape, and gives
no focus to an inactive item.

### Painting order

An item's paint in Jedi Academy: the waiting script (single player), the
orbit and transitions, visibility (Team Arena's), the description, the
window, then the item by type: a text scroll (14) as above; the others as
Team Arena's.

## (e) Fonts: `.fontdat`

### The file

A font named `name` is read from `fonts/<last path component of
name>.fontdat`, and its glyphs are in the picture of the shader
`fonts/<last path component of name>`. The file is 7180 bytes,
little-endian; one of another length (or none) gives a font with every
glyph and number 0, which draws nothing that shows.

- 256 glyphs, one per byte value, 28 bytes each, from offset 0:
  `width` (int16, pixels), `height` (int16, pixels), `advance` (int16, how
  far the next glyph starts), `xOffset` (int16, how far right of the pen
  the glyph is drawn), `baseline` (int32, how far above the line the
  glyph's top is), `s1`, `t1`, `s2`, `t2` (float32 each, the glyph's corners
  in the picture, 0 to 1).
- At offset 7168: `pointSize`, `height`, `ascender`, `descender` (int16
  each), an int16 not used, and 2 bytes of padding.
- Where `height` is 0: the height is the point size, the ascender is the
  point size less (point size / 10 + 2) rounded to the nearest whole
  number, and the descender is the height less the ascender.

The shipped fonts are `anewhope`, `arialnb`, `aurabesh`, `ergoec`, `ocr_a`.
`aurabesh` is the alien alphabet (a flag kept; nothing else changes). Each
name is read once (the renderer keeps it).

### Which font

- Multiplayer: an item's `font` 1 is the small font, 2 the medium, 3 the
  big, 4 the second small; any other number the medium.
- Single player: font n, from 1 to the number of fonts on its font list, is
  the n-th font on the list (the fonts the assets and the menus' `font`
  named, each once, in the order read); any other number, 0 included, the
  medium font.

### Measuring

- A glyph's advance is its `advance`, or the full stop's where it is 0.
- The width of a text at a scale: per line (a line feed starts a new one),
  the sum of the advances of its bytes times the scale, a `^` followed by a
  digit counted as nothing (both bytes); the widest line's, rounded up to a
  whole number. The `limit` argument is not used.
- The height at a scale: the point size times the scale, truncated.

### Drawing

`drawTextX:y:…` in Jedi Academy draws from the text's *top* at (x, y),
x and y truncated to whole numbers; `limit` 0 means no limit, otherwise the
most pixels drawn.

- Styles: the item's text style becomes the font's: 1 blinks in multiplayer
  (nothing in single player), 2 blinks, 3 to 6 drop a shadow, 0 nothing.
- Blink: nothing is drawn while the display's time in milliseconds,
  divided by 128, is odd.
- Drop shadow: the text is first drawn moved right and down by the point
  size times the scale times 0.075 (rounded), in (0.15, 0.15, 0.15) and the
  colour's alpha, with no style and its colour codes ignored; then the text.
- The pen starts at x and at y plus (height − descender / 2, the half
  rounded down as whole numbers) times the scale.
- Each byte: a line feed moves the pen back to x and down by the point size
  times the scale; a carriage return is passed over; `^` followed by a digit
  sets the colour of the following glyphs to that colour code's (ioquake3's
  colour table), with the given alpha (not in the shadow); any other byte
  (a `^` not followed by a digit included) is a glyph: one of width 0 is
  drawn as the full stop; where its advance times the scale would take the
  pen past the limit, drawing stops; otherwise it is drawn at
  (pen x + `xOffset` × scale, pen y − `baseline` × scale), `width` × scale
  by `height` × scale, from its corners in the picture, and the pen moves
  right by its advance times the scale. A blank moves the pen by its
  advance, and stops the drawing where the pen is then past the limit.
- With a cursor: the text, then the cursor character at x plus the width
  of the text's first `cursorPos` bytes (at most the limit, and 1023),
  drawn with the item's style and 1 (the blink style) both, so that it
  blinks.

Single player and multiplayer draw alike; only the font choice and the
blink style differ.

## (f) Strings: StringEd `.str`

### Where

A display reads its strings when first asked: every file under `strings/`
with the extension `.str` (any depth, sorted, as the file system lists
them) whose folder's name is the language (case ignored); the language is
`english` (the shipped folder is `strings/English`). After a file reads, a
file of the same name and path with the extension `.ste` is read too where
there is one (its absence is no problem). The cvar `se_language` is not
consulted.

### The format

Lines end at a line feed; carriage returns before the next line are
dropped, and blanks at a line's end. A `//` not inside double quotes (an
even number of `"` before it on the line) ends the line, and the blanks
before it go. Empty lines are passed over. Each other line starts (case
ignored) with:

- `VERSION "1"`: the number in quotes must be 1 (else E2).
- `CONFIG`, `FILENOTES`, `NOTES`: ignored.
- `REFERENCE <name>`: starts an entry named `<name>` (quotes and blanks
  round it dropped); its string is empty until set.
- `FLAGS …`: ignored, but an error (E3) before any `REFERENCE`.
- `ENDMARKER`: the file's end is there.
- `LANG_<language> "<text>"`: the current entry's text in that language (E4
  before any `REFERENCE`). The text: blanks and one quote dropped at each
  end; each two-character `\n` becomes a line feed; then, for English,
  French, German, Italian, Spanish, Polish and Russian (the line's language,
  case ignored), the plain punctuation of the data file's
  `stringEd.plainPunctuation`: byte 0x92 and 0x91 become `'`, 0x93 and 0x94
  `"`, 0x0B `.`, 0x85 three full stops, 0x96 and 0x97 `-`, each `?.` `? `,
  and tabs blanks.
- Anything else: E6.

Reading English, a `LANG_` line of any language sets the entry's string.
Reading another language, a `LANG_ENGLISH` line sets it and is kept as the
entry's English; the loaded language's line sets it too, its text `#same`
(case ignored) meaning the English kept; a line of a third language is E5.

The first error stops the file (the strings set before it stay); a file
with no `ENDMARKER` is E7. A file that cannot be read is E1. Each failure is
one entry of `problems`, which the display prints as errors.

### Looking up

An entry is known as `<FILE>_<NAME>`: the file's name without its
extension, an underscore and the entry's name, upper-cased. `stringOf:`
upper-cases what it is given; an unknown reference gives "".

A menu's text, `text2`, `desctext`, a multi's setting and, in multiplayer,
a text field's value that start with `@` are references: `@MENUS_PLAY` is
the string `MENUS_PLAY` (`resolvedText:`, in Jedi Academy only; other
dialects show the text as written). `MENUS_YES`, `MENUS_NO` and
`MENUS_CUSTOM` are the references the painting itself uses.

## (g) What the tests assert

`Tests/UDMenus/UDMenuDialectTests.m`:

- `testEachGameHasItsDialectsAndAFilesFormatPicksOne`: a `jka.mpmenu` file
  in the Jedi Academy profile is read in multiplayer's dialect first; a
  file no format takes, in the profile's menu formats' order; a profile
  that names no menu format gives none; multiplayer's lists are
  `ui/jampmenus.txt`, `ui/jampingame.txt`, `ui/jahud.txt`.
- `testAKeywordIsInTheTablesOfTheGamesThatHaveIt`: single player's
  `menuKeywordParser:"IGNOREESCAPE"` is `MenuParse_ignoreescape:`;
  multiplayer has no `ignoreescape`; multiplayer has `setitemrectcvar` and
  not `conditionalopen`; `nameOfItemType:14` is `ITEM_TYPE_TEXTSCROLL` in
  multiplayer.
- `testJediAcademyMultiplayersUIHasItsGlobalDefinesAndStringKeys`: with a
  `ui/jamp/menudef.h` defining `ITEM_TYPE_BUTTON` 1 and `UD_DESC_X` 320,
  the UI reads `descX UD_DESC_X` as 320, `descColor 1 .5 0 1`'s green 0.5,
  `forecolor -1` as `WINDOW_PLAYERCOLOR` without `WINDOW_FORECOLORSET`,
  `type ITEM_TYPE_BUTTON` as 1, `text @MENUS_UD_PLAY` and `descText
  @MENUS_UD_PLAY_DESC` as written, with no problem; the cgame's reading of
  the same file has problems.
- `testJediAcademySinglePlayerReadsWordsAndNamesAndWarns`: `name ud_main`,
  `style WINDOW_STYLE_FILLED`, `descAlignment ITEM_ALIGN_CENTER`,
  `ignoreescape 1`, the assets' `mediumFont "ud_medium" 20` (the medium
  font's name, the assets' font registered), `forceChosenSound`, the item's
  `type ITEM_TYPE_BUTTON`, `textalign ITEM_ALIGN_RIGHT`, `text "Play"`; the
  messages are exactly two warnings, in order: M3 for `udunknown` and W1 for
  `WINDOW_STYLE_UD`.
- `testJediAcademysCommandsAndTheirDifferences`: multiplayer's
  `setitemtext`, `setitemrectcvar` (x is the cvar's plus the menu's; w 70),
  `setcvartocvar`, `close all`; Team Arena passes over `setitemtext` and
  `close all` closes nothing named so.
- `testAJediAcademyDeferredScriptRunsLater`: single player's `defer
  VideoSetup` and `rundeferred`, as section (c) says.
- `testJediAcademySinglePlayerAloneReadsSomeValuesByName`: as section (c).
- `testAnItemTypesShortName`: `shortNameOfItemType:14` is `TEXTSCROLL` in
  multiplayer, none in Team Arena.

`Tests/UDMenus/UDMenuJATextTests.m` (fonts and strings built in the test):

- `testAFontdatIsReadAndMeasured`: a 7180-byte `.fontdat`: the shader and
  file names, the sizes of a zero-height header and of a full one, a glyph's
  fields, the full stop's advance for a glyph without one, widths (a colour
  code counted as nothing, the widest line, rounded up), heights
  (truncated); a file of another size is no font; `aurabesh` is the alien
  alphabet.
- `testJediAcademyTextIsMeasuredAndDrawnFromItsTop`: a display's widths and
  heights by font number; a glyph's place from the text's top; the limit in
  pixels; a line feed; the drop shadow's offset; blinking; single player's
  style 1 not blinking.
- `testSinglePlayersFontNumbersAreItsListedFonts`: the listed fonts, font n
  the n-th, past the list the medium font.
- `testStringEdTextIsReadAndLookedUp`: lookup with case ignored, `\n`, the
  plain punctuation, an unknown reference; E7 (what was read before stays),
  E3, E2, E6; another language's file with `#same` and a third language
  (E5).
- `testSomeOfJediAcademysKeywordsAndCommands`: single player's
  `appearance_slot`, `flag` (and I6), `isCharacter`, `xoffset`, `text2`,
  `text2alignx`, `desctext` kept as written, `selectNext`,
  `appearanceIncrement`; `activate`, `setitemflag`, `showMenu` (and S3);
  `delay` and the rest run once its time has passed.
- `testMultiplayersAnimationsAndDisable`: `model_g2anim` of an unknown name
  (I7), `model_g2mins`; `disable` with `*cvar` and 0.
- `testSinglePlayersCvarSubString`: `cvarSubString` sets `CVAR_SUBSTRING`;
  the item's word found among the cvar's words, against the whole value
  compared without it.

`Tests/UDMenus/UDMenuScriptCommandsTests.m`:

- `testAScriptsStatementsAreItsWordsBetweenItsSemicolons`: a single player
  script's statements (`{ open main; close intro ; }` is one statement
  `open`, `main;`, `close`, `intro`).
- `testEachDialectsCommandsHaveTheirArguments`: in both games every menu
  command has a summary; there are more than 30 game commands and more than
  300 cvars; Team Arena has no `defer`; single player's `defer`'s second
  argument is optional; `transition3`'s second argument is three words;
  single player's `addweaponselection` has seven arguments, the fourth an
  item and the seventh a sound; Team Arena has no `addweaponselection`.
- `testTheKeywordsWhoseValuesAreScripts`: multiplayer's menu script keywords
  are `onOpen`, `onClose`, `onESC`, `onAccept`; single player's item ones
  include `selectNext` and `accept`.
- `testTheCvarsEachGameRegisters`: multiplayer's `se_language` defaults to
  `english`; Team Arena has none.

`Tests/UDMenus/UDMenusRetailTests.m`, `testJediAcademysMenusLoad` (with a
retail install at `$UD_JKA_PATH`): each Jedi Academy dialect's lists load
more than 0 menus with no error (warnings allowed).

`Tests/Quarry/UDMenuViewerTests.m`: every inspector row is a keyword of
some dialect's tables (Jedi Academy's included); `text2` and `descX` rows
are hidden for Team Arena; `defer` is not offered in Team Arena's script
editor.

`Tests/Extension/UQExtensionTests.m`: `ui/jamp/main.menu` in a Jedi
Academy project is a menu (`UQSourceKindMenu`).

## (h) Messages

Severity: W warning, E error. Where: S, the source (`UDMenuProblem` at the
file and line being read); D, the display's `print:file:isError:` (a
`UDMenuProblem` for the file). `%k` is a keyword or word as read; `%v` a
value; `%f` a file; `%n` a number.

| ID | When | Message | Severity | Where |
|---|---|---|---|---|
| P1 | Single player: a number is read and the line has no word left. | `a number is missing at the end of the line` | W | S |
| M1 | Single player: a menu does not start with `{`. | `a menu starts with {` | W | S |
| M2 | Single player: the text ends inside a menu. | `the file ends inside a menu` | W | S |
| M3 | Single player: a menu keyword that is not in the table. The parse goes on. | `%k: no such menu keyword` | W | S |
| M4 | Single player: a menu keyword's value cannot be read. The menu ends there. | `%k: its value cannot be read` | W | S |
| M5 | Single player: an `itemDef` past the item limit. | `a menu holds at most %n items: this one is read as menu keywords` | W | S |
| M6 | Multiplayer: `descAlignment` without a number. | `descAlignment needs a number` | W | S |
| W1 | Single player: `style` (menu or item) names no window style. | `%v: no such window style` | W | S |
| W2 | Single player: `textalign` or `descAlignment` names no alignment. | `%v: no such alignment` | W | S |
| W3 | Multiplayer: `style` (menu or item) without a number. | `style needs a number` | W | S |
| I1 | Single player: the text ends inside an item or its list. | `the file ends inside an item` | W | S |
| I2 | Single player: an item keyword that is not in the table. The parse goes on. | `%k: no such item keyword` | W | S |
| I3 | Single player: an item keyword's value cannot be read. The item ends there. | `%k: its value cannot be read` | W | S |
| I4 | Single player: `type` names no item type. | `%v: no such item type` | W | S |
| I5 | Multiplayer: `textalign` without a number. | `textalign needs a number` | W | S |
| I6 | `flag` names no item flag (both games). | `%v: no such item flag` | W | S |
| I7 | `model_g2anim` names no animation of the game. | `%v: no such animation` | W | S |
| A1 | Single player: an asset keyword without its value. | `%k: its value is missing` | W | S |
| L1 | Single player's UI: a menu file named in a list is not there. | `%f: no such menu file` | W | D |
| L2 | Single player's cgame: a HUD menu file is not there. | `%f: no such HUD menu file; reading %f instead` | W | D |
| L3 | Single player's cgame: the test HUD menu is not there either. | `%f: no such HUD menu file either` | W | D |
| L4 | Single player's UI: a word at a menu file's top level other than `{`, `}`, `assetGlobalDef`, `menudef`. | `%k: not expected here (assetGlobalDef or menudef)` | W | S |
| L5 | Single player's UI: a word in a menu list other than `{`, `}`, `loadmenu`. | `%k: not expected in the menu list %f (loadmenu)` | W | D |
| L6 | Jedi Academy's cgame: the HUD list's name is a number. | `the HUD list is given as a number: reading the default one` | W | D |
| L7 | Jedi Academy's cgame: the HUD list is not there. | `%f: no such HUD list; reading the default one` | W | D |
| L8 | Jedi Academy's cgame: the default HUD list is not there either. | `%f: no such HUD list; no HUD menus read` | E | D |
| S1 | `transition2` cannot read its rect, time or amount. | `transition2 %v: its rect, time or amount cannot be read` | W | D |
| S2 | `transition3` has fewer than ten words after the item. | `transition3 %v: it needs ten numbers` | W | D |
| S3 | `showMenu` names no menu. | `showMenu %v: no such menu` | W | D |
| S4 | `delay` without a number. | `delay needs a number of milliseconds` | W | D |
| E1 | A strings file cannot be read. | `%f: cannot be read` | E | D (through `problems`) |
| E2 | A strings file's `VERSION` is not 1. | `%f: version %n, not 1` | E | D |
| E3 | `FLAGS` before any `REFERENCE`. | `%f: FLAGS before any REFERENCE` | E | D |
| E4 | `LANG_` before any `REFERENCE`. | `%f: a text before any REFERENCE` | E | D |
| E5 | A text in a language neither English nor the one loaded. | `%f: a text in %v in a file of %v` | E | D |
| E6 | A line that starts with no known word. | `%f: %v: not a StringEd line` | E | D |
| E7 | A strings file without `ENDMARKER`. | `%f: no ENDMARKER (the file may be cut short)` | E | D |

The Team Arena messages (`unknown menu keyword %s`, `couldn't parse menu
keyword %s`, `expected integer but found %s`, `end of file inside menu
item`, `menu file not found: %s, using default`, …) are ioquake3's and are
those of Team Arena, RTCW and multiplayer. Where a multiplayer warning above
(M6, W3, I5) precedes a keyword's failure, Team Arena's failure error
follows it. In E1–E7, `%f` is the strings file's path (the `.str`'s, also
where its `.ste` failed). `-loadText:fileName:` returns the message;
`UDStringEdPackage`'s `problems` collect them; the display prints each as an
error with no file of its own (the message names it).

## (i) The data file and the generated tables

`Sources/Libraries/UDMenus/Data/jka-menus.json` holds everything the
library needs to know of Jedi Academy that is not behaviour:

- `games`, `dialects`: each game's dialect values (format, folder, reading,
  defines file, limits, lists).
- `valueKinds`; `itemKeywords`, `menuKeywords` (name, games, value kind, our
  description); `scriptCommands` (name, games, arguments in the signature
  form `UDMenuScriptCommands` reads, description) and the two Team Arena
  commands Jedi Academy lacks; `deferReasons`.
- `itemTypes`, `windowStyles`, `alignments`, `itemFlags`,
  `namedValueKeywords`, `textStyles` (and how each is drawn per game),
  `fontStyles`, `windowFlags`, `cvarFlags`, `modelItemFlags`,
  `playerColorCvars`, `playerModelWord`, `gameFilledFeeders`.
- `feeders`, `ownerdraws`, `ownerdrawFlags` (per game).
- `assets` (font keywords per game, the UI sounds, `precacheSound`);
  `fonts` (the menu font numbers, the shipped fonts, the `.fontdat` layout
  and drawing constants); `stringEd` (folder, extensions, language, line
  keywords, `#same`, the plain punctuation and its languages, the
  references the painting uses).
- `animations`: where the animation lists are (UDExtData's data file).
- `uiScripts`: the UI module's commands (name, games, arguments: our name
  and the kind: `word`, `number`, `item`, `menu`, `cvar`, `sound`,
  `shader`). A name may have two rows where the games read different
  arguments.
- `cvars`: name, default, module (`ui`, `cgame`, `game`, `engine`), games;
  a name has a row per default where the games differ.

`Scripts/gen-menu-game-tables.py` compiles it into the library (rerun it
after editing the data file), writing two generated files:

- `UDMenuGameTables.inc`: the UI module's commands (`UDMenuGameScripts[]`)
  and the cvars each game registers (`UDMenuCvars[]`), each row's dialects
  as `UDMenuDialects` bits, rows of the same name and arguments (or default
  and module) merged across the games. Team Arena's and RTCW's rows are
  read from ioquake3's and iortcw's sources; Jedi Academy's from the data
  file (an argument `name:kind` from each `uiScripts` argument; the dialect
  bits from `games`). `UDMenuScriptCommands.m` includes it.
- `UDMenuJATables.inc`: Jedi Academy's keyword and command tables (which
  game has each), the names read in place of numbers, the item flags, the
  feeders the game fills, the defer reasons and the animation lists (read
  from UDExtData's data file at generation time: no library depends on
  another for them). The dialect includes it.
