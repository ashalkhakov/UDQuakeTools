/**
 * Return to Castle Wolfenstein's scripts: a map's AI script (maps/<map>.ai)
 * and its entity script (maps/<map>.script), as iortcw's game code reads
 * them (AICast_ScriptParse, G_Script_ScriptParse): blocks, each an AI
 * character's or a scripted entity's name and a braced body of events; an
 * event, its name and params (read with COM_Parse, across lines) and a
 * braced body of actions; an action, its name and the params that follow it
 * on its line (read with allowLineBreaks false). An AI's "attributes" block
 * reads as an event whose lines are a name and a value each.
 *
 * The tokens are COM_ParseExt's: a quoted string, or a word that runs up to
 * whitespace; '//' and '/* *\/' comments. Because an action's params end at
 * the line's end, newlines are tokens here, not extras. Which events and
 * actions there are is each parser's (UDWolfScripts ports them); here a
 * line is a name and its params.
 */

module.exports = grammar({
  name: 'wolfscript',

  // SkipWhitespace: everything up to ' ' but '\n' is space; a NUL ends
  // the text.
  extras: $ => [/[\x00-\x09\x0b-\x20]/, $.comment],

  rules: {
    source_file: $ => repeat(choice($.block, $._newline)),

    // "<name> {": a character's or an entity's.
    block: $ => seq(
      field('name', $._token),
      repeat($._newline),
      field('body', $.block_body),
    ),

    block_body: $ => seq('{', repeat(choice($._newline, $.event)), '}'),

    // An event's params run up to its '{', across lines.
    event: $ => seq(
      field('name', $._token),
      repeat(choice($._newline, field('param', $._token))),
      field('body', $.event_body),
    ),

    event_body: $ => seq('{', repeat(choice($._newline, $.action)), '}'),

    // An action and what follows it on its line.
    action: $ => prec.right(seq(field('name', $._token), repeat(field('param', $._token)))),

    _token: $ => choice($.word, $.number, $.string),

    _newline: $ => /\r?\n/,

    comment: $ => token(choice(
      seq('//', /[^\n]*/),
      seq('/*', /[^*]*\*+([^/*][^*]*\*+)*/, '/'),
    )),

    // A quoted string runs to the next '"' or the text's end, across lines.
    string: $ => /"[^"]*"?/,

    // atoi's and atof's: a number that is a whole word.
    number: $ => /[-+]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][-+]?[0-9]+)?/,

    // Any other word. A '{' or '}' at a word's start is a brace of its own
    // (the parsers look at a token's first character).
    word: $ => /[^\x00-\x20{}"][^\x00-\x20]*/,
  },
});
