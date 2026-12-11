/**
 * Jedi Academy's ext_data and siege files: an NPC's, a saber's, a
 * vehicle's and a vehicle weapon's blocks (ext_data/npcs/*.npc,
 * sabers/*.sab, vehicles/*.veh, vehicles/weapons/*.vwp), single player's
 * weapons.dat and items.dat, and the siege classes, teams and maps
 * (ext_data/Siege/Classes/*.scl, Siege/Teams/*.team, maps/*.siege).
 *
 * Their games read them a token at a time (COM_ParseExt): a word up to a
 * blank, a quoted string, '//' and '/* *\/' comments between them; a key's
 * values are the tokens on its line (COM_ParseExt without line breaks), so
 * a line break here is a token, not a blank. A block is a name and its
 * braces (weapons.dat's and items.dat's have no name); a siege group is
 * one too. Which keys there are, and what their values are, is each
 * game's (UDExtData reads them as the games do); here a pair is a key and
 * the tokens after it on its line.
 */

module.exports = grammar({
  name: 'extdata',

  // the blanks, a line break excepted
  extras: $ => [/[\x00-\x09\x0b-\x20]/, $.comment],

  conflicts: $ => [[$.block, $.pair]],

  rules: {
    source_file: $ => seq(repeat($._item), optional($.pair)),

    // a pair ends its line (or the block, or the file)
    _item: $ => choice($.block, seq($.pair, $._newline), $._newline),

    _newline: _ => '\n',

    // "<name> {": an NPC, a saber, a vehicle, a siege group; "{" alone:
    // a block of weapons.dat or items.dat
    block: $ => seq(
      optional(seq(field('name', $._name), repeat($._newline))),
      '{', repeat($._item), optional($.pair), '}',
    ),

    // "<key> <values>", the values to the line's end
    pair: $ => seq(field('key', $._name), repeat(field('value', $._value))),

    _name: $ => choice($.word, $.string),

    _value: $ => choice($.number, $.word, $.string),

    // COM_ParseExt passes over them wherever a token may start.
    comment: $ => token(prec(1, choice(
      seq('//', /[^\n]*/),
      seq('/*', /[^*]*\*+([^/*][^*]*\*+)*/, '/'),
    ))),

    // A quoted string runs to the next '"' or the text's end.
    string: $ => /"[^"]*"?/,

    number: $ => /-?([0-9]+(\.[0-9]*)?|\.[0-9]+)/,

    // A word: up to a blank. "{" and "}" alone are a block's braces.
    word: $ => /[^\x00-\x20"]+/,
  },
});
