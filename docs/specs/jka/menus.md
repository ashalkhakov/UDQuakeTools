# UDMenus: Jedi Academy's menus — specification

## (a) Scope and the clean-room note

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
UI; RTCW's additions, from iortcw) stays as it is, and so do the renderer
(`docs/specs/jka/renderer.md`), the menu editor (`Sources/Quarry/MenuEditor`)
and the editing of a menu's text (`UDMenuEditing`). There is no menu
language server in `udscript-lsp` and no menu case in `Tests/LSPServerKit`.

This document and `Sources/Libraries/UDMenus/Data/jka-menus.json` (the data
file, section (j)) are the only description of Jedi Academy's menus the
implementer gets. They were written from the behaviour of the earlier
implementation, checked against the games and their shipped files where it
mattered; they carry no code of it. The keyword, command, cvar, feeder,
ownerdraw and animation names, the file and folder names and the numbers are
what the games' files use and are given as data. Every message in section
(h) is a new wording: use them as given. Every description in the data file
is ours.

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

## (b) The files and the API to keep

### Classification of the earlier files

A: derived from OpenJK (translated logic, tables, comments or messages) —
delete, then rewrite from this document. A-ok: derived from ioquake3
(GPL-2.0-or-later) or iortcw (GPL-3.0) — keep; the source is given. B: our
own design — keep. C: mixed — the ranges given are as the detail says; the
rest is as the class before the slash says.

| File | Class | Detail |
|---|---|---|
| `UDMenuDefs.h` (1–144) | A-ok / C | ioquake3's `code/ui/ui_shared.h` (limits, window flags) and `ui/menudef.h` (item types, alignments, text styles, borders, window styles); the RTCW lines from iortcw's `ui_shared.h` and `menudef.h`. Derived (A): lines 3–10 (header comment), 19–20 (the text scroll's line limit and the comment on the multi-list limit), 50, 52, 54–56 (the window flags Jedi Academy adds), 63 (`CVAR_SUBSTRING`), 66–70 (the model item flags), 93–94 (item types 14 and 15 of Jedi Academy), 109–110 (the font style bits): the values are data (section c, the data file); rewrite the comments. |
| `UDMenuDialect.h` (1–161) | B | Ours. Comments at 3–13, 25–26, 74–91, 135–157 name OpenJK's files and functions: rewrite them. Keep every declaration. |
| `UDMenuDialect.m` (1–872) | C | Lines 24–86: ioquake3's `itemParseKeywords` (A-ok). 87–94: iortcw's additions (A-ok). 95–119: Jedi Academy's item keywords (A). 123–151: ioquake3's `menuParseKeywords` (A-ok). 152–155: iortcw's (A-ok). 156–164: Jedi Academy's (A). 168–189: ioquake3's `commandList` (A-ok), but which of these Jedi Academy has (the `UDMenuJAMP`/`UDMenuJASP` bits on them) is derived: take it from the data file. 190–195: iortcw's (A-ok). 196–216: Jedi Academy's commands (A). 220–236: single player's name tables (A). 238–587: the animation table (A). 20–23: the comment on the keyword tables (A: rewrite). 589–800 (`UDMenuList`, the dialects, their factories, lookups): ours (B); the Jedi Academy factories' values are data (the data file's `dialects`). 804–870: ours over the A tables. |
| `UDMenuSource.h` (1–109) | B | Ours. Comments at 1–15, 77–85, 97 name OpenJK's functions: rewrite them. |
| `UDMenuSource.m` (1–451) | A-ok / C | ioquake3's `PC_*` readers (`PC_Float_Parse`, `PC_Int_Parse`, `PC_Rect_Parse`, `PC_String_Parse`, `PC_Script_Parse`, `ui_shared.c`). Derived (A): lines 5–7, 51–55, 71–80, 111–125, 142–147, 188–220 (single player's word reading), 225–228, 235–237, the word-reading branches of 239–241, 274–282 and 331–339 (with their messages), 387–389, 410–411, 418, and the word branches of 426 and 434. 82–93 and 151–152 (multiplayer's global defines and `@` names): small, derived facts — rewrite from section (c). |
| `UDMenuWindow.h`, `.m` (1–76, 1–74) | B | Ours: the keyword dispatch, the problem recording, reading a value by name. Lines 38–40 of the header (the delayed script's time and text) hold single player's state: keep the declarations, rewrite their comments. |
| `UDMenu.h` (1–71) | C | ioquake3's `menuDef_t` (A-ok) and iortcw's `onKey`, `onROQDone` (30–32, A-ok). 33–43: Jedi Academy's fields (A; their comments). Keep the declarations used by tests (section b, API). 3–5: header comment, rewrite. |
| `UDMenu.m` (1–458) | A-ok / C | ioquake3's `MenuParse_*` and `Menu_Parse` (A-ok). 305–352: iortcw's `execKey`, `execKeyInt`, `onROQDone`, `modal` (A-ok). Derived (A): 84–89 (the font registration's Jedi Academy branch), 110–118 (style by name, its warnings), 175–179 (a negative forecolor), 299–301, 354–414 (Jedi Academy's menu keywords), 423–424, 429, 436, 445–449 (single player's messages). 284–285 (the item limit from the dialect): ours. |
| `UDMenuItem.h` (1–198) | C | ioquake3's `itemDef_t` and its type data (A-ok); 80–89 iortcw's model animation fields (A-ok). Derived (A): 43 (`scrollhidden`'s comment), 90–95 (the Ghoul2 fields), 99–112 (the text scroll's data), 145–163 (Jedi Academy's item fields), 189 (`textScroll`). Keep the declarations listed under API. |
| `UDMenuItem.m` (1–1229) | A-ok / C | ioquake3's `ItemParse_*`, `Item_Parse`, `Item_ValidateTypeData`, `Item_InitControls`, `Item_SetScreenCoords` (A-ok); iortcw's: 209–215, 316–338, 910–940, 983–1041 (A-ok). Derived (A): 3–17 (header comment; it names OpenJK functions), 132–141, 191–208, 222–314, 418–430, 467–479, 491, 504, 597–604, 644–648, 798–804, 811, 824–827, 835, 884, 1043–1193, 1202–1222. |
| `UDMenuDisplay.h` (1–250) | B | Ours (the display, its assets, its font and string lookups). Comments at 20–22, 49–55, 59–61, 134–137, 165–172, 179–184 name OpenJK's functions: rewrite them. |
| `UDMenuDisplay.m` (1–1398) | A-ok / C | ioquake3's `Asset_Parse`, `UI_ParseMenu`, `Load_Menu`, `UI_LoadMenus`, `CG_Load_Menu`, `CG_LoadMenus`, `Text_Width`, `Text_Height`, `Text_Paint`, `Text_PaintWithCursor` (A-ok); iortcw's: 269–275, 884–900, 1109–1111, 1178–1185 (A-ok). Derived (A): 62–68, 76–77, 99, 166–207, 220, 224, 233, 237–239, 242, 255–260, the single player warnings at 332, 340, 348, 356, 364, 372, 379–422, 430–432, 437–478, 486–503, 540–541, 578, 602–604, 614–617, 660–686, 702–704, 743–744, 775, 909–1050, 1064–1068, 1101–1105, 1157–1163, 1220–1239, 1310–1327. 690–693: ours. |
| `UDMenuPainting.h` (1–62) | A-ok | ioquake3's painting functions' declarations. |
| `UDMenuPainting.m` (1–1726) | A-ok / C | ioquake3's `Window_Paint`, `Item_Paint` and the item painters, `Menu_Paint` (A-ok); iortcw's: 264, 323–326, 399–402, 570–574, 780–782, 1046–1049, 1434–1459, 1575–1582 (A-ok). Derived (A): 131–149, 259–260, 293–318, 335–336, 356–365, 456–457, 496–502, 528–529, 535–538, 559–568, 593–599, 613, 624–632, 693–697, 725–726, 734–751, 756–757, 1051–1053, 1079–1430, 1486–1500, 1549–1563, 1571–1574, 1631–1650, 1656, 1666–1670, 1681–1713. `UD_String_Parse` (1718–1726): ours over ioquake3's. |
| `UDMenuScripting.h` (1–71) | A-ok | ioquake3's. |
| `UDMenuScripting.m` (1–1309) | A-ok / C | ioquake3's `Item_RunScript` and `Script_*`, `Menus_*` (A-ok); iortcw's: 278–397 (`Clipboard`, `NotebookShowpage`, `AddListItem`, `ClearCvar`, `CheckAutoUpdate`, `GetAutoUpdate`, A-ok). Derived (A): 67–77, 81–85, 103–122 (a command stopping the script; the skipping of the game's own commands' arguments to their `;` is ours, keep it), the Jedi Academy branches of `close` (167–180), `setitemcolor`, `setplayermodel`, `setcvar`, 398–756 (Jedi Academy's commands), 813–852, 1240–1253. |
| `UDMenuCapture.h`, `.m` | A-ok | ioquake3's `Item_StartCapture`, `Scroll_ListBox_AutoFunc`, `Scroll_ListBox_ThumbFunc`, `Scroll_Slider_ThumbFunc`. |
| `UDMenuKeyHandling.h`, `.m` | A-ok | ioquake3's `Menu_HandleKey`, `Item_HandleKey` and the item key handlers; no Jedi Academy code. |
| `UDMenuKeyBindings.h`, `.m` | A-ok | ioquake3's `cl_keys.c` names and `ui_shared.c`'s bindings table. |
| `UDMenuKeyCodes.h` | A-ok | ioquake3's `keycodes.h`. |
| `UDMenuConsole.h`, `.m` | A-ok | ioquake3's `cmd.c` and `common.c` pieces. |
| `UDMenuFontInfo.h`, `.m` | A-ok | ioquake3's `fontInfo_t` (`tr_font.c`'s file). |
| `UDMenuRenderer.h` | A-ok/B | Ours over ioquake3's font registration. |
| `UDMenuRendering.h` (1–45) | B | Ours. 28–34 (the optional Jedi Academy font registration): keep the declaration, rewrite its comment. |
| `UDMenuRenderer.m` (1–182) | C | Ours over ioquake3's. Derived (A): 31–32, 51, 135–154 (registering a Jedi Academy font): rewrite from section (e). |
| `UDMenuJAFont.h` (1–62) | A | The font's layout and measures, with OpenJK's names and comments. Delete; write the class anew from section (e) with the API below. |
| `UDMenuJAFont.m` (1–123) | A | Delete; rewrite from section (e). |
| `UDStringEdPackage.h` (1–36) | B | The API is ours: keep it. Its comments name OpenJK's functions: rewrite them. |
| `UDStringEdPackage.m` (1–400) | A | The string files' parse, ported. Delete; rewrite from section (f). |
| `UDMenuEditing.h`, `.m` | B | Ours. |
| `UDMenuScriptCommands.h`, `.m` | B | Ours. The Jedi Academy rows of the command signature table (`.m` 64–84) are interoperability data with our summaries: keep them, or take them from the data file's `scriptCommands`. It includes `UDMenuGameTables.inc`. |
| `UDMenuGameTables.inc` (1–1658) | C | Generated. The `UDMenuJAMP`/`UDMenuJASP` bits on every row, and the rows only Jedi Academy has (110 commands, 566 cvars; 375 shared cvars carry Jedi Academy bits), come from OpenJK's sources; their argument names are OpenJK's variable names. The Team Arena and RTCW rows (ioquake3's `ui_main.c`, iortcw's) are A-ok. Regenerate (section j). |
| `Scripts/gen-menu-game-tables.py` (1–146) | C | Lines 6–7 (docstring naming OpenJK) and 38–45 (the two Jedi Academy entries, reading OpenJK's UI, cgame, game and engine sources and its cvar macro) are derived; the header and printed comment naming OpenJK too. The rest (reading ioquake3 and iortcw) is ours: keep it and add the data file (section j). |
| `Sources/Libraries/UDIdLib/idLexer.h` 49–53, `idLexer.m` 871–876 | C (outside this library) | The `@`-name flag: ours in design; the comments cite OpenJK's files and functions. Rewrite the comments only. |
| `Sources/Quarry/MenuEditor/*` | B | Ours (`UDMenuCanvas`, `UDMenuEditorViewController`, `UDMenuPlayer`, `UDMenuScriptsController`, `UDMenuView`) and the XIB's tooltips. Nothing to change. |
| `Tests/UDMenus/UDMenuDialectTests.m` | B | Ours; two asserted wordings and three comments to change (section g). |
| `Data/jka-menus.json` | new | The data (section j). |

### `UDMenuDialect.h` (keep every declaration)

`UDMenuDialects` (options): `UDMenuTA` = 1, `UDMenuWolfSP` = 2,
`UDMenuWolfMP` = 4, `UDMenuJAMP` = 8, `UDMenuJASP` = 16; `UDMenuWolf`,
`UDMenuJA`, `UDMenuAll` the unions. `UDMenuModule`: `UDMenuModuleUI`,
`UDMenuModuleCGame`. `UDMenuList`: `path`, `module`, `-initWithPath:module:`.

`UDMenuDialect`: `+teamArena`, `+wolfSinglePlayer`, `+wolfMultiplayer`,
`+jediAcademyMultiplayer`, `+jediAcademySinglePlayer` (one shared object
each), `+dialectsOfGame:` (Jedi Academy: single player first),
`+dialectOfFormat:` (`jka.menu` single player, `jka.mpmenu` multiplayer),
`+dialectOfGame:path:` (Jedi Academy: a path starting `ui/jamp/`, case
ignored, is multiplayer's, any other single player's); `bit`, `-isOneOf:`,
`game`, `name`, `readsWithPrecompiler`, `readsStringEdKeys`,
`globalDefinesFile`, `scriptLength`, `maxMenus`, `maxMenuItems`,
`maxMultiCvars`, `maxMenuDefFile`, `menuLists`, `defaultMenuList`,
`defaultHUDList`, `testHUDMenu`, `itemKeywords`, `menuKeywords`,
`scriptCommands` (each a list of names in table order),
`-itemKeywordParser:`, `-menuKeywordParser:`, `-scriptCommand:` (a keyword's
or command's method, looked up with case ignored; `NULL` for one the dialect
lacks), `-nameOfItemType:`, `-itemTypeHasEditField:`,
`-itemTypePaintsMaxEditField:`, `-itemTypeHasModel:`,
`-itemTypeHasTextScroll:`, `-readsValueByNameOfKeyword:`,
`-itemTypeNamed:`, `-windowStyleNamed:`, `-alignmentNamed:`,
`-itemFlagNamed:`, `-animationNamed:` (each −1 for an unknown name).

The selectors the tables give are the method names the tests see:
`menuKeywordParser:"IGNOREESCAPE"` is `MenuParse_ignoreescape:` in single
player (a test asserts it). Keep the `MenuParse_<keyword>:`,
`ItemParse_<keyword>:` and `Script_<Command>:display:` naming (ioquake3's
convention) for the Jedi Academy methods too.

### `UDMenuDefs.h`

Keep every name; the Jedi Academy values are the data file's
(`windowFlags`, `cvarFlags`, `modelItemFlags`, `itemTypes`, `fontStyles`):
`WINDOW_INACTIVE` 0x8, `WINDOW_PLAYERCOLOR` 0x01000000,
`WINDOW_SCRIPTWAITING` 0x02000000, `WINDOW_INTRANSITIONMODEL` 0x04000000,
`WINDOW_IGNORE_ESCAPE` 0x08000000, `CVAR_SUBSTRING` 0x10, `ITF_G2VALID` 1,
`ITF_ISCHARACTER` 2, `ITF_ISSABER` 4, `ITF_ISSABER2` 8, `ITF_ISANYSABER`,
`ITEM_TYPE_TEXTSCROLL` 14, `ITEM_TYPE_INTSLIDER` 15,
`UD_JA_STYLE_DROPSHADOW` 0x80000000, `UD_JA_STYLE_BLINK` 0x40000000,
`UD_MAX_TEXTSCROLL_LINES` 256, `UD_MAX_MULTI_CVARS` 64 (the largest dialect's;
each dialect's own is `maxMultiCvars`). These names are the header's kept
API (the tests use `WINDOW_PLAYERCOLOR`, `WINDOW_FORECOLORSET`,
`WINDOW_IGNORE_ESCAPE`, `WINDOW_STYLE_FILLED`, `ITEM_ALIGN_CENTER`,
`ITEM_ALIGN_RIGHT`, `ITEM_TYPE_BUTTON`): keep them as they are. Several share a bit with another
game's flag (0x01000000 is RTCW's `WINDOW_IGNORE_HUDALPHA`, 0x02000000 RTCW
multiplayer's `WINDOW_MODAL`, 0x10 RTCW's `CVAR_NOTOGGLE`); the dialect says
which a file means.

### `UDMenu.h`, `UDMenuItem.h`

Keep: `UDMenu` — `-initWithAssets:dialect:`, `-initWithAssets:`,
`dialect`, `-is:`, `assets`, `items`, `-parse:`, `-postParse`,
`-updatePosition`, and the fields Jedi Academy adds: `onAccept`, `descX`,
`descY`, `descColor[4]`, `descAlignment`, `descScale`, `descTextStyle`,
`appearanceIncrement`, `appearanceTime`, `appearanceCnt`, and the
window's `delayTime`, `delayedScript`. Tests read `descX`, `descColor`,
`descAlignment`.

`UDMenuItem` — `-init`, `-parse:`, `dialect`, `-is:`, `-validateTypeData`,
`-initControls`, `listBox`, `editField`, `multi`, `model`, `textScroll`,
`-setScreenCoordsX:y:`, `-updatePosition`, and the fields: `font`, `accept`,
`text2`, `text2alignx`, `text2aligny`, `descText`, `itemFlags`,
`selectionNext`, `selectionPrev`, `appearanceSlot`, `invertYesNo`,
`xoffset`, `disabled`, `value`; the list box's `scrollhidden`; the model's
`g2mins[3]`, `g2maxs[3]`, `g2scale[3]`, `g2skin`, `g2anim`. Tests read
`descText`, `text`, `type`, `textalignment`. `UDMenuTextScroll` (the text
scroll's data): its fields may be renamed; it needs the first line shown,
the last line shown, the line height, the longest line in characters, the
padding left below the last line, and the lines.

### `UDMenuDisplay.h`

Keep every declaration. The ones this document concerns:
`UDMenuFont` (`Text`, `Small`, `Big`, `Small2`, `Handwriting`, `Count`;
`Medium` = `Text`); `UDMenuAssets`' `fontName[]`, `fontPointSize[]`,
`fontRegistered`, `sounds` (a dictionary from the asset keyword to the
sound named), `-registerFont:pointSize:as:`; the single player font list
(`registeredFonts`, `-uiRegisterFont:`: rename them, for instance
`listedFonts` and `-listFont:`; only the library uses them);
`-initWithFileSystem:module:dialect:`, `module`, `dialect`, `-is:`,
`fileSystem`, `assets`, `menus`, `problems`, `-loadMenus:reset:`,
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

Keep every declaration: `UDMenuProblem` (`file`, `line`, `message`,
`isError`), `UDMenuKeyword`, the six initializers (file or text, with or
without dialect and module), `fileName`, `dialect`, `fileSystem`, `module`,
`problems`, `-readToken:`, `-readWord:`, `-parseFloat:`, `-parseColor:`,
`-parseInt:`, `-parseRect:`, `-parseString:`, `-parseScript:`, `-error:`,
`-warning:`, `tokenStart`, `tokenEnd`, `line`; `UDMenuWindow`'s
`-parseName:into:lookUp:warning:` and
`-parseKeyword:start:line:from:unknownFormat:failedFormat:`,
`+parserForKeyword:dialect:`, `+keywordsOfDialect:`.

### `UDMenuRendering.h`, the font and the strings

`-registerJAFont:` (optional in the protocol): the font of a name, read
once per name, its shader registered; a font of no glyphs where the file is
not there. `UDMenuRenderer` implements it.

`UDMenuJAFont` (only the library uses it; write it anew): `-initWithData:name:`
(the file's bytes, or nil), the shader's name, `pointSize`, `height`,
`ascender`, `descender`, whether it is the alien alphabet, `shader`
(settable), the glyph of a byte, the advance of a byte, the width of a text
at a scale, the height at a scale. Name the methods and the glyph struct's
fields as section (e) and the data file (`fonts.fontdat.glyph`) name them.

`UDStringEdPackage` (keep): `-initWithFileSystem:language:`,
`-loadText:fileName:` (nil where the text read, else its message),
`-stringOf:` (case ignored; "" for none), `count`, `problems`.

### `UDMenuScriptCommands.h` (keep every declaration)

`UDMenuArgumentKind`, `UDMenuScriptArgument` (`name`, `kind`, `wordCount`,
`optional`), `UDMenuScriptCommand` (`name`, `arguments`, `summary`, `games`,
`syntax`), `UDMenuCvar` (`name`, `defaultValue`, `module`),
`UDMenuScriptStatement`, `UDMenuScript`, and the dialect's
`menuScriptCommands`, `gameScriptCommands`, `gameScriptWord` (`uiScript`),
`-commandOfStatement:argumentStart:`, `-menuScriptCommandNamed:`,
`-gameScriptCommandNamed:`, `menuScriptKeywords`, `itemScriptKeywords`,
`cvars`, `-cvarNamed:`, and the display's `cvarsNamedInMenus`.

### Callers

- `Sources/Quarry/Extension/UQFileFormat.m`: the formats `jka.menu` and
  `jka.mpmenu` (game profile `Sources/Libraries/UDCommon/Games/jka.json`:
  `ui/jamp/*.menu` is `jka.mpmenu`, other `ui/*.menu` `jka.menu`) open the
  menu editor.
- `Sources/Quarry/MenuEditor`: `UDMenuPlayer` (a display per dialect, the
  lists loaded, `+dialectOfFormat:`, `+dialectOfGame:path:`), the editor
  (`nameOfItemType:`, `readsValueByNameOfKeyword:`, `itemKeywords`,
  `menuKeywords` to show a row only where the dialect has the keyword),
  `UDMenuScriptsController` (`menuScriptCommands`, `gameScriptCommands`,
  `gameScriptWord`, `commandOfStatement:argumentStart:`, `cvarNamed:`,
  `cvars`, `menuScriptKeywords`, `itemScriptKeywords`).
- Tests: `Tests/UDMenus/*`, `Tests/Quarry/UDMenuViewerTests.m`,
  `Tests/Extension/UQExtensionTests.m` (section g).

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
file that says it gets Team Arena's unknown-keyword error). Leave it out of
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
the next `;` (ours, kept).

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
  in its *height* and down by half the change in its *width* (the game's
  arithmetic, kept).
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
(a cvar holding a list). The earlier implementation set the flag and did
not use it; implementing the comparison is wanted, no test depends on it.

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
A name's number is its place in the list, from 0. The earlier
implementation used a table that lacked four names (`BOTH_GEARS_OPEN`,
`BOTH_GEARS_CLOSE`, `BOTH_WINGS_OPEN`, `BOTH_WINGS_CLOSE`) and numbered
single player as multiplayer; nothing uses the number but the stored
model, and no test depends on it.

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
- Any other word is passed over, in both games (the earlier
  implementation's behaviour; whether single player's game fails the assets
  instead is undetermined).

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
are read and kept for the editor; the menu player does not act on them (as
the earlier implementation). Where the player does act on them later: the
game runs `onAccept` on Enter in the menu, an item's `accept` on Enter on
the item, does not close a menu with `ignoreescape` on Escape, and gives no
focus to an inactive item.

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

Each item below is a test's assertion on Jedi Academy's parts; keep them
all passing.

`Tests/UDMenus/UDMenuDialectTests.m`:

- `testEachGameHasItsDialectsAndAFilesFolderPicksOne`: `ui/main.menu` in a
  Jedi Academy game is single player's; `ui/jamp/main.menu` multiplayer's;
  multiplayer's lists are `ui/jampmenus.txt`, `ui/jampingame.txt`,
  `ui/jahud.txt`.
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

`Tests/UDMenus/UDMenuScriptCommandsTests.m`:

- `testAScriptsStatementsAreItsWordsBetweenItsSemicolons`: a single player
  script's statements (`{ open main; close intro ; }` is one statement
  `open`, `main;`, `close`, `intro`): ours, unchanged.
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

`Tests/Extension/UQExtensionTests.m` (about line 497): `ui/jamp/main.menu`
in a Jedi Academy project is a menu (`UQSourceKindMenu`).

No test covers the `.fontdat` reading, the drawing of Jedi Academy text or
the StringEd files.

### Tests to update

- `UDMenuDialectTests.m`, `testJediAcademySinglePlayerReadsWordsAndNamesAndWarns`
  (lines 155–156): the expected messages become M3's and W1's wordings,
  `udunknown: no such menu keyword` and `WINDOW_STYLE_UD: no such window
  style`. These are the only assertions of wordings taken from OpenJK.
  (Line 77's `unknown menu keyword modal` is ioquake3's and stays.)
- `UDMenuDialectTests.m` comments: the header (lines 3–6) names OpenJK's
  folders; line 104's message names an engine function; line 154 names
  another. Rewrite them in our words.

### Tests to add (recommended)

With content of our own (never the game's files): a `.fontdat` of 7180
bytes built in the test (two or three glyphs, the rest 0) read and measured
(width with a line feed and a `^1`, height, the full stop's advance for a
glyph without one, a zero-height header); a short `.str` (`VERSION`,
`REFERENCE`, `LANG_ENGLISH` with `\n` and a 0x92, `ENDMARKER`) looked up
case ignored, and one without `ENDMARKER` giving E7; single player's
`cvarSubString`.

## (h) Messages

All wordings are new. Severity: W warning, E error. Where: S, the source
(`UDMenuProblem` at the file and line being read); D, the display's
`print:file:isError:` (a `UDMenuProblem` for the file). `%k` is a keyword
or word as read; `%v` a value; `%f` a file; `%n` a number.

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
item`, `menu file not found: %s, using default`, …) are ioquake3's and stay
for Team Arena, RTCW and multiplayer. Where a multiplayer warning above
(M6, W3, I5) precedes a keyword's failure, Team Arena's failure error
follows it as before. In E1–E7, `%f` is the strings file's path (the
`.str`'s, also where its `.ste` failed). `-loadText:fileName:` returns the
message; `UDStringEdPackage`'s `problems` collect them; the display prints
each as an error with no file of its own (the message names it).

## (i) What the kept code relies on

- `UDIdLib`: `idParser` (the precompiler, `loadFile:`, `loadMemory:`,
  `setFlags:`, `freeSource:`, diagnostics) and `idLexer`'s
  `LEXFL_ALLOWATSIGNNAMES` (an `@` starts a name token) for multiplayer;
  `idToken`.
- `UDQShared` (ioquake3's `q_shared.c`): `UD_COM_ParseExt`,
  `UD_COM_ParseExtIn`, the parse session and its line count, for single
  player's words and the scripts' words; `Q_IsColorString`, `ColorIndex`,
  `g_color_table` for colour codes.
- `UDCommon`: `UDGameType` (`UDGameTypeJediAcademy`), the game profile's
  formats (`jka.menu`, `jka.mpmenu`), `idFileSystem`'s
  `listFilesTree:extension:sorted:inGameDir:error:` (the strings), the
  `idFileSystemReading` protocol (`readFile:…`, `freeFile:`).
- `UDRenderer` through `UDMenuRendering`: `registerShaderNoMip:`,
  `setColor:`, `drawStretchPicX:y:w:h:s1:t1:s2:t2:shader:`, and the optional
  `registerJAFont:`.
- The display's methods the painting uses: `realTime`, `cursorY`,
  `captureItem`, `waitingForKey`, `focusedMenu`, `menuNamed:`,
  `openMenuNamed:`, `closeAll`, `closeMenuNamed:`, the scroll bar and slider
  shaders, `whiteShader`, `nameOfBinding:`, `ownerDrawVisible:`.
- The items' Team Arena helpers: `itemsMatchingGroup:`, `itemNamed:`,
  `toWindowCoordsX:y:`, `updatePosition`, `enableShowViaCvar:display:`,
  `fade:…`, `paint:fadeAmount:…`, `clearFocus:`; `UD_String_Parse`,
  `Rect_Parse`, `Int_Parse`, `Float_Parse`, `Color_Parse` (ioquake3's) over
  script text.
- `UDMenuScriptCommands`: the command signature table (ours) and the
  generated tables (section j), by dialect bit.

## (j) The data file and the generated tables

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

Compile it into the library with a script, as `Scripts/gen-icarus-tables.py`
does for ICARUS: `Scripts/gen-menu-game-tables.py` keeps reading ioquake3's
and iortcw's sources for Team Arena and RTCW, and takes the Jedi Academy
rows from the data file instead of OpenJK's sources (an argument
`name:kind` from each `uiScripts` argument; the dialect bits from `games`),
merging rows of the same name and arguments across dialects as now; the
same or a second script writes the Jedi Academy keyword, command, name,
flag and animation tables (the animations from UDExtData's data file, read
at generation time: no library depends on another for them) into an
`.inc` the dialect includes. The generated files say they were generated
from ioquake3, iortcw and the data file.
