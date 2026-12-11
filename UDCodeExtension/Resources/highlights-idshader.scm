; Shader highlights, in the capture names TreeSitterTheme styles: the
; shader's name, each line's keyword, and the tokens. What a keyword makes of
; its arguments is the game's parser's.

(comment) @comment
(string) @string
(number) @number

(shader name: (_) @type)
(directive keyword: (_) @keyword)

["{" "}"] @punctuation.bracket
(paren) @punctuation.bracket
