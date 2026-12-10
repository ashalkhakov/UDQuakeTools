# tree-sitter-idshader

idTech 3's shader files (`.shader`: Quake 3, Return to Castle Wolfenstein,
Jedi Academy), and a shader's text in Quarry's editor: a tree-sitter grammar
written here. The extension compiles `src/parser.c` in (`UQExtension`'s
`idshader` language); `UDCodeExtension/Resources/highlights-idshader.scm`
is its highlights query.

`grammar.js` reads a file as the renderer does (`tr_shader.c`'s
`ScanAndLoadShaderFiles`, `ParseShader` and `ParseStage`): a shader's name
and a braced body of lines, a keyword and its arguments each, and stages in
braces of their own. Its tokens are `COM_ParseExt`'s: quoted strings, and
words that run up to whitespace. Arguments end at the line's end, so
newlines are tokens. Which keywords there are is left to each game's parser,
ported in UDDecls (`UDShaderParser`).

The generated `src/` is committed. After changing `grammar.js`:

```bash
tree-sitter generate --abi 14   # rewrites src/
tree-sitter test                # test/corpus, original snippets
```

Every shader file Quake 3, Team Arena and Jedi Academy ship parses without
an error. Return to Castle Wolfenstein's do too but three:
`scripts/common.shader` (`pak0`, `mp_pak0`), where a stage's `}` is
commented out, and `scripts/ui_wolf.shader`, which ends with two `}` too
many. `tree-sitter parse --quiet --stat` over a retail install's shader
files, unpacked somewhere outside the repository, checks that.
