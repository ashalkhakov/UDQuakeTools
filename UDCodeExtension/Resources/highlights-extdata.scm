; Jedi Academy's ext_data and siege highlights, in the capture names
; TreeSitterTheme styles: a block's name (an NPC's, a saber's, a vehicle's,
; a siege group's), a group's in it, each pair's key, and the values. Which
; keys the games know is their readers' (udscript-lsp reports the others).

(comment) @comment
(string) @string
(number) @number

(source_file (block name: (_) @type))
(block (block name: (_) @property))
(pair key: (_) @keyword)
(pair value: (word) @constant)

["{" "}"] @punctuation.bracket
