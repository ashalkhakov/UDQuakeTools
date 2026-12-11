# tree-sitter-wolfscript

Return to Castle Wolfenstein's scripts: a map's AI script (`maps/<map>.ai`)
and its entity script (`maps/<map>.script`), single player's and
multiplayer's: a tree-sitter grammar written here. The extension compiles
`src/parser.c` in (`UQExtension`'s `wolfscript` language);
`UDCodeExtension/Resources/highlights-wolfscript.scm` is its highlights
query, `outline-wolfscript.scm` its outline's.

`grammar.js` reads a file as iortcw's game code does (`AICast_ScriptParse`,
`G_Script_ScriptParse`): blocks of a name and a braced body of events; an
event's name and params, and a braced body of actions; an action's name and
the params on its line. Its tokens are `COM_ParseExt`'s: quoted strings, and
words that run up to whitespace. An action's params end at the line's end,
so newlines are tokens. Which events and actions there are is left to each
parser, ported in UDWolfScripts (`UDWolfScript`).

The generated `src/` is committed. After changing `grammar.js`:

```bash
tree-sitter generate --abi 14   # rewrites src/
tree-sitter test                # test/corpus, original snippets
```

`tree-sitter parse --quiet --stat` over a retail install's `.ai` and
`.script` files, unpacked somewhere outside the repository, checks that
every one parses.
