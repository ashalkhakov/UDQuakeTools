# tree-sitter-icarus

Jedi Academy's ICARUS scripts (`scripts/…/*.txt`, and an `.IBI` opened as
the source UDIcarus makes of it): a tree-sitter grammar written here. The
extension compiles `src/parser.c` in (`UQExtension`'s `icarus` language);
`UDCodeExtension/Resources/highlights-icarus.scm` is its highlights query,
`outline-icarus.scm` its outline's (the affects and the tasks).

`grammar.js` reads a script as IBIze's tokenizer does: the symbols
`{ } < > ( ) = !`, strings, numbers and words, with commas, semicolons and
BehavEd's `$` dropped, and words matched case ignored. A statement is a
name and its arguments in parentheses; `affect`, `task`, `loop`, `if` and
`else` take a block after them, and `if`'s `<` and `>` are operators. What
IBIze accepts, and what it writes, is its interpreter's, ported in UDIcarus
(`UDIcarusScript`); its errors are udscript-lsp's (`--language icarus`), so
the mode does not report the grammar's.

The generated `src/` is committed. After changing `grammar.js`:

```bash
tree-sitter generate --abi 14   # rewrites src/
tree-sitter test                # test/corpus, original snippets
```

Retail Jedi Academy ships its scripts compiled only. UDIcarus' sources of
them (`UDIcarusScript`'s `sourceOfData:`), written somewhere outside the
repository, and `tree-sitter parse --quiet --stat` over them check that
every one parses.
