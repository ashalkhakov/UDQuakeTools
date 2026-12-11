; Effect file highlights, in the capture names TreeSitterTheme styles: a
; primitive's type (a group at the top), a value group's name (rgb, size,
; ...), each pair's and list's name, and the values. Which names the game
; knows is its effects systems' (udscript-lsp reports the others).

(comment) @comment
(string) @string

(source_file (group name: (_) @type))
(group (group name: (_) @property))
(pair name: (_) @keyword)
(list name: (_) @keyword)
(pair value: (line) @constant)
(list value: (line) @string)

["{" "}" "[" "]"] @punctuation.bracket
