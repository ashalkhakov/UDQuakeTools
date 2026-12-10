/**
 * Jedi Academy's effect files (effects/<name>.efx), as both of its effects
 * systems read them: Raven's GenericParser2 (CGPGroup::Parse,
 * CGPValue::Parse, GetToken). A file is a group's body: pairs, lists and
 * groups, each a name and what follows it.
 *
 * GetToken reads a name as a word (up to whitespace) or a quoted string;
 * what follows a name it reads to the line's end (readUntilEOL), across the
 * blank lines before it: that line is a "{", a group's, a "[", a list's, or
 * else the pair's value, all of it. A list's values are a line each, to a
 * line that is "]". So "{ " with a blank after it is a value, not a brace,
 * as the game reads it: tree-sitter's lexer takes the longer token there too.
 * '//' and '/* *\/' comments end a line. Which names there are is each
 * system's (UDEffects ports them); here a pair is a name and its line.
 */

module.exports = grammar({
  name: 'efx',

  // GetToken: everything up to ' ' is space; a NUL ends the text.
  extras: $ => [/[\x00-\x20]/, $.comment],

  rules: {
    source_file: $ => repeat($._item),

    _item: $ => choice($.group, $.list, $.pair),

    // "<name> {": a primitive (Particle, Line, ...) or a value group
    // (rgb, alpha, size, ...).
    group: $ => seq(field('name', $._name), '{', repeat($._item), '}'),

    // "<name> [": its values a line each.
    list: $ => seq(field('name', $._name), '[', repeat(field('value', $._value)), ']'),

    // "<name> <the rest of the line>"
    pair: $ => seq(field('name', $._name), field('value', $._value)),

    _name: $ => choice($.word, $.string),

    _value: $ => choice($.line, $.string),

    comment: $ => token(choice(
      seq('//', /[^\n]*/),
      seq('/*', /[^*]*\*+([^/*][^*]*\*+)*/, '/'),
    )),

    // A quoted string runs to the next '"' or the text's end, across lines.
    string: $ => /"[^"]*"?/,

    // A word: up to whitespace. A "}" alone is a group's end.
    word: $ => /[^\x00-\x20"][^\x00-\x20]*/,

    // The rest of a line, to its end or a comment.
    line: $ => /[^\x00-\x20"\/]([^\n\r\/]|\/[^\/*\n\r])*/,
  },
});
