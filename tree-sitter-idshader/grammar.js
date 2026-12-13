/**
 * idTech 3's shader files (Quake 3, Return to Castle Wolfenstein, Jedi
 * Academy), as the renderer reads them (ioq3's code/renderergl1/tr_shader.c,
 * iortcw's and Jedi Academy's alike): ScanAndLoadShaderFiles takes a shader's
 * name and its braced text; ParseShader reads the text a line at a time,
 * a keyword and its arguments, and a '{' starts a stage, which ParseStage
 * reads the same way up to its '}'.
 *
 * The tokens are COM_ParseExt's: a quoted string, or a word that runs up to
 * whitespace; '//' and '/* *\/' comments. A keyword's arguments are read with
 * allowLineBreaks false, so they end at the line's end: newlines are tokens
 * here, not extras. Which keywords there are is each game's parser's
 * (UDShaderParser reads them); here a line is a keyword and its arguments.
 */

module.exports = grammar({
  name: 'idshader',

  // SkipWhitespace: everything up to ' ' but '\n' is space; a NUL ends
  // the text.
  extras: $ => [/[\x00-\x09\x0b-\x20]/, $.comment],

  rules: {
    source_file: $ => repeat(choice($.shader, $._newline)),

    // "<name> {": a file whose shader's name is not followed by a '{', or
    // whose braces do not close, is ignored as a whole.
    shader: $ => seq(
      field('name', $._token),
      repeat($._newline),
      field('body', $.shader_body),
    ),

    shader_body: $ => seq('{', repeat(choice($._newline, $.stage, $.directive)), '}'),

    stage: $ => seq('{', repeat(choice($._newline, $.directive)), '}'),

    // A keyword (read with line breaks allowed) and what it reads after it
    // on the same line. A '}' ends the section even there.
    directive: $ => prec.right(seq(field('keyword', $._token), repeat(field('argument', $._argument)))),

    _argument: $ => choice($._token, $.paren),

    _token: $ => choice($.word, $.number, $.string),

    _newline: $ => /\r?\n/,

    comment: $ => token(choice(
      seq('//', /[^\n]*/),
      seq('/*', /[^*]*\*+([^/*][^*]*\*+)*/, '/'),
    )),

    // A quoted string runs to the next '"' or the text's end, across lines.
    string: $ => /"[^"]*"?/,

    // ParseVector's parentheses, words of their own when spaced out.
    paren: $ => /[()]/,

    // atof's: a number that is a whole word.
    number: $ => /[-+]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][-+]?[0-9]+)?/,

    // Any other word. The longest match wins; where a comment, a parenthesis
    // or a number is as long, it is that. A '{' or '}' at a word's start is
    // a brace of its own (ParseShader looks at a token's first character).
    word: $ => /[^\x00-\x20{}"][^\x00-\x20]*/,
  },
});
