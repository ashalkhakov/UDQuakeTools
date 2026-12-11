/**
 * Jedi Academy's ICARUS scripts (scripts/…/*.txt), as IBIze reads them:
 * statements, a name and its arguments in parentheses, affect's, task's,
 * loop's, if's and else's with a block in braces after them.
 *
 * IBIze's tokenizer knows the symbols { } < > ( ) = ! alone; a comma, a
 * semicolon or a '$' (BehavEd's) it drops, so here they are blanks. Its
 * words are matched case ignored. An argument is a string, a number, a
 * word, a vector (< x y z >), or a value's function (get, random, tag);
 * if's arguments are two values and the operator between them, where < and
 * > are operators, not a vector's. Which statements there are, and what
 * their arguments are, is IBIze's (UDIcarus compiles them as it does; its
 * errors are udscript-lsp's).
 */

/** A word as IBIze matches it: case ignored. */
function word(name) {
  const pattern = name.split('').map(c => `[${c.toLowerCase()}${c.toUpperCase()}]`).join('');
  return alias(token(prec(1, new RegExp(pattern))), name);
}

module.exports = grammar({
  name: 'icarus',

  extras: $ => [/[\s,;$]/, $.comment],

  rules: {
    source_file: $ => repeat($._item),

    _item: $ => choice(
      $.affect_statement, $.task_statement, $.loop_statement, $.if_statement, $.else_statement,
      $.statement, $.variable, $.block,
    ),

    block: $ => seq('{', repeat($._item), '}'),

    _arguments: $ => seq('(', repeat(field('argument', $._value)), ')'),

    // affect ( "name", FLUSH|INSERT ) { … }
    affect_statement: $ => prec.right(seq(word('affect'), $._arguments, optional(field('body', $.block)))),
    // task ( "name" ) { … }
    task_statement: $ => prec.right(seq(word('task'), $._arguments, optional(field('body', $.block)))),
    // loop ( count ) { … }
    loop_statement: $ => prec.right(seq(word('loop'), $._arguments, optional(field('body', $.block)))),
    // if ( value operator value ) { … }
    if_statement: $ => prec.right(seq(
      word('if'), '(',
      optional(seq(field('left', $._value), optional(seq($.operator, optional(field('right', $._value)))))),
      ')', optional(field('body', $.block)),
    )),
    // else ( ) { … }: its parentheses are optional
    // (a block after a statement is its body, as IBIze reads it)
    else_statement: $ => prec.right(seq(word('else'), optional(seq('(', ')')), optional(field('body', $.block)))),

    // any other: set, wait, print …
    statement: $ => seq(field('name', $.identifier), $._arguments),

    // float "name": a variable
    variable: $ => seq(field('type', $.identifier), field('name', $.string)),

    _value: $ => choice($.string, $.number, $.identifier, $.vector, $.call),

    // get( TYPE, "name" ), random( low, high ), tag( "name", ORIGIN|ANGLES )
    call: $ => seq(field('name', $.identifier), $._arguments),

    vector: $ => seq('<', repeat(choice($.number, $.call)), '>'),

    operator: _ => choice('=', '!', '<', '>'),

    comment: _ => token(choice(
      seq('//', /[^\n]*/),
      seq('/*', /[^*]*\*+([^/*][^*]*\*+)*/, '/'),
    )),

    // a string runs to the next '"' (a backslash escaping what follows)
    string: _ => /"([^"\\]|\\.)*"/,

    number: _ => /-?([0-9]+(\.[0-9]*)?|\.[0-9]+)/,

    identifier: _ => /[A-Za-z_][A-Za-z0-9_]*/,
  },
});
