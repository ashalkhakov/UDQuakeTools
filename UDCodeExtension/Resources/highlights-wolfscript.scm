; RTCW script highlights, in the capture names TreeSitterTheme styles: a
; block's name (the character's or entity's), each event's name and each
; action's, and the tokens. Which names the game knows is its parser's
; (udscript-lsp reports the others).

(comment) @comment
(string) @string
(number) @number

(block name: (_) @type)
(event name: (_) @function)
(action name: (_) @keyword)

["{" "}"] @punctuation.bracket
