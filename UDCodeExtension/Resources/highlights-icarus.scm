; Jedi Academy's ICARUS highlights, in the capture names TreeSitterTheme
; styles: the statements (affect, task, loop, if, else and any other's
; name), the values' functions (get, random, tag), the words an argument
; is (FLUSH, CHAN_VOICE …), a variable's type, and the values. Which
; statements and words there are is IBIze's (udscript-lsp reports the others).

(comment) @comment
(string) @string
(number) @number
(operator) @operator

["affect" "task" "loop" "if" "else"] @keyword.control
(statement name: (identifier) @keyword)
(call name: (identifier) @function.call)
(variable type: (identifier) @type.builtin)

(affect_statement argument: (identifier) @constant)
(statement argument: (identifier) @constant)
(call argument: (identifier) @constant)
(if_statement left: (identifier) @constant)
(if_statement right: (identifier) @constant)

["(" ")" "{" "}"] @punctuation.bracket
(vector ["<" ">"] @punctuation.bracket)
