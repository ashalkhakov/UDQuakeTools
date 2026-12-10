# tree-sitter-efx

Jedi Academy's effect files (`effects/<name>.efx`), single player's and
multiplayer's: a tree-sitter grammar written here. The extension compiles
`src/parser.c` in (`UQExtension`'s `efx` language);
`UDCodeExtension/Resources/highlights-efx.scm` is its highlights query,
`outline-efx.scm` its outline's.

`grammar.js` reads a file as Raven's GenericParser2 does (`CGPGroup::Parse`,
`CGPValue::Parse`, `GetToken`): groups, lists and pairs, each a name (a word
or a quoted string) and what follows it. What follows a name is the rest of
its line, across blank lines: a lone `{` opens a group, a lone `[` a list
whose values are a line each to a lone `]`, and anything else is the pair's
value. `{ ` with a blank after it is a value, as in the game. Which names
there are is left to the effects systems, ported in UDEffects
(`UDEffectFile`).

The generated `src/` is committed. After changing `grammar.js`:

```bash
tree-sitter generate --abi 14   # rewrites src/
tree-sitter test                # test/corpus, original snippets
```

`tree-sitter parse --quiet --stat` over a retail install's `.efx` files,
unpacked somewhere outside the repository, checks that every one parses.
