# tree-sitter-extdata

Jedi Academy's ext_data and siege files: NPCs (`ext_data/npcs/*.npc`),
sabers (`*.sab`), vehicles (`*.veh`) and vehicle weapons (`*.vwp`), single
player's `weapons.dat` and `items.dat`, and the siege classes (`*.scl`),
teams (`*.team`) and maps (`maps/*.siege`): a tree-sitter grammar written
here. The extension compiles `src/parser.c` in (`UQExtension`'s `extdata`
language); `UDCodeExtension/Resources/highlights-extdata.scm` is its
highlights query, `outline-extdata.scm` its outline's.

`grammar.js` reads a file a token at a time, as the games do
(`COM_ParseExt`): words, quoted strings, and comments between them. A
block is a name and its braces (`weapons.dat`'s and `items.dat`'s have no
name; a siege group is a block too), and a pair is a key and the tokens
after it on its line, so a line break is a token here. Which keys there
are, and what their values are, is left to the games' readers, ported in
UDExtData (`UDExtFile`, `UDSiegeFile`).

The generated `src/` is committed. After changing `grammar.js`:

```bash
tree-sitter generate --abi 14   # rewrites src/
tree-sitter test                # test/corpus, original snippets
```

`tree-sitter parse --quiet --stat` over a retail install's files, unpacked
somewhere outside the repository, checks that every one parses.
