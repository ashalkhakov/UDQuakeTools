# UDIcarus: Jedi Academy's ICARUS scripts — specification

## (a) Scope

UDIcarus reads and writes Jedi Academy's ICARUS scripts: the source text
(`scripts/…/NAME.txt`) compiled to the `.IBI` file the game runs, exactly as
the command-line compiler that made the retail game's scripts (IBIze) compiled
them, so that every retail `.IBI` made source again (by `UDIcarusSource.m`)
compiles back to the same bytes; and an `.IBI` read as the game reads it.

This specification is written from the games' behaviour and is what the code
implements. The keyword spellings, directive names, the codes in `.IBI` files,
the byte layout, the `SET_` key names and value-name lists are given here or in
`Sources/Libraries/UDIcarus/Data/icarus.json` (the data file, section g).

Where this document says "the compiler" it means `+[UDIcarusScript
compileText:]`. Where it says "the game" it means the retail games' reading of
`.IBI` files and their handling of `set`.

Terms: a *byte* of the text is an 8-bit value; the text is not decoded (Latin-1
where a string must be made of it). *Location* is a byte offset from the start
of the text. *Line break* is the byte 0x0A.

## (b) The API

### Files

| File | What it is |
|---|---|
| `UDIcarusBlock.h`, `.m` | The `.IBI` file's blocks and members (section e). |
| `UDIcarusScript.h`, `.m` | The compiler (sections c, d, e). |
| `UDIcarusTokenizer.h`, `.m` | The tokenizer and the preprocessor (section c); private to the library but for `float UDIcarusFloatOfDigits(const char *text)`, which the tests and `UDIcarusSource.m` use. |
| `UDIcarusSource.m` | Decompiling, `UDIcarusScript (UDIcarusSource)` (section f). |
| `UDIcarusLanguage.h`, `.m` | The commands, the `set` keys and their value names, the script paths (section g). |
| `UDIcarusText.h`, `.m` | A script's calls, places and warnings, for the editor and the language server; built on `tokensOfText:`, the token types and `compileText:` (section c, "Tokens as `tokensOfText:` gives them"). |
| `UDIcarusTables.inc` | The set keys and the value tables, generated from `Data/icarus.json` by `Scripts/gen-icarus-tables.py` (section g). |
| `Data/icarus.json` | The data (section g). |

The library depends on `UDIdLib` and `UDConfigs` (for `UDConfigProblem`:
`-initWithMessage:location:error:`, `message`, `location`, `isError`,
`-lineIn:` which gives the 1-based line of `location` in a text, and
`+sortStably:` which orders problems by location, keeping the order of those
at one location).

### `UDIcarusBlock.h`

`typedef NS_ENUM(int, UDIcarusID)` with these constants and values (the
numbers are the game's; `icarus.json` lists them as `tokens`, `ids`, `types`
without the `UDIcarus` prefix):

| Constants | Values |
|---|---|
| `UDIcarusTK_EOF` | −1 |
| `UDIcarusTK_UNDEFINED`, `_COMMENT`, `_EOL`, `_CHAR`, `_STRING`, `_INT`, `_FLOAT`, `_IDENTIFIER` | 0 … 7 |
| `UDIcarusTK_USERDEF` | 8 (equal to `UDIcarusTK_BLOCK_START`) |
| `UDIcarusTK_BLOCK_START`, `_BLOCK_END`, `_VECTOR_START`, `_VECTOR_END`, `_OPEN_PARENTHESIS`, `_CLOSED_PARENTHESIS`, `_VECTOR`, `_GREATER_THAN`, `_LESS_THAN`, `_EQUALS`, `_NOT` | 8 … 18 |
| `UDIcarusNUM_USER_TOKENS` | 19 |
| `UDIcarusID_AFFECT`, `_SOUND`, `_MOVE`, `_ROTATE`, `_WAIT`, `_BLOCK_START`, `_BLOCK_END`, `_SET`, `_LOOP`, `_LOOPEND`, `_PRINT`, `_USE`, `_FLUSH`, `_RUN`, `_KILL`, `_REMOVE`, `_CAMERA`, `_GET`, `_RANDOM`, `_IF`, `_ELSE`, `_REM`, `_TASK`, `_DO`, `_DECLARE`, `_FREE`, `_DOWAIT`, `_SIGNAL`, `_WAITSIGNAL`, `_PLAY`, `_TAG`, `_EOF` | 19 … 50 |
| `UDIcarusNUM_IDS` | 51 |
| `UDIcarusTYPE_WAIT_COMPLETE`, `_WAIT_TRIGGERED`, `_ANGLES`, `_ORIGIN`, `_INSERT`, `_FLUSH`, `_PAN`, `_ZOOM`, `_MOVE`, `_FADE`, `_PATH`, `_ENABLE`, `_DISABLE`, `_SHAKE`, `_ROLL`, `_TRACK`, `_DISTANCE`, `_FOLLOW`, `_VARIABLE`, `_EOF` | 51 … 70 |
| `UDIcarusNUM_TYPES` | 71 |

`UDIcarusMember` — one member of a block: an ID and its bytes.
- `-initWithID:(int)memberID data:(NSData *)data` — the bytes as given (copied).
- `+memberWithID:float:` — 4 bytes, the IEEE-754 single, little endian.
- `+memberWithID:int:` — 4 bytes, the 32-bit integer, little endian.
- `+memberWithID:string:` — the string's Latin-1 bytes (characters outside
  Latin-1 replaced lossily), then one zero byte.
- `memberID`, `data` (read-only).
- `floatValue`, `intValue` — the first 4 bytes read little endian (as a
  single / a signed 32-bit integer); 0 where `data` is shorter than 4 bytes.
- `stringValue` — the bytes before the first zero byte (or all of them),
  decoded as Latin-1; `@""` where that fails.

`UDIcarusBlock` — a block: an ID, a flags byte, members in order.
- `-initWithID:(int)blockID`; `blockID` (read-only); `flags` (read-write,
  `unsigned char`, 0 by default); `members` (read-only array).
- `-addMember:`; `-writeID:float:`, `-writeID:int:`, `-writeID:string:` add a
  member made as the three `+memberWithID:` methods make it.

`UDIcarusBlockStream` — the `.IBI` file (layout in section e).
- `+dataOfBlocks:(NSArray<UDIcarusBlock *> *)blocks` → the file's bytes.
- `+blocksOfData:(NSData *)data problem:(NSString **)problem` → the blocks the
  game reads, or nil with one of three reasons (section e, "Reading"):
  - not starting with the 4 header bytes:
    `This is no ICARUS script the game reads: it does not start with IBI.`
  - wrong version: `This is no ICARUS script the game reads: its version is
    %g, not 1.57.` (`%g` of the version read, as a double; 0 when the file has
    fewer than 8 bytes)
  - truncated: `Block %lu runs past the file's end.` (`%lu` the 1-based number
    of the block being read)
- `+isBlockStream:(NSData *)data` → whether `data` has at least 4 bytes and
  they are `I`, `B`, `I`, 0.

### `UDIcarusScript.h`

`UDIcarusToken` — a token as the tokenizer reads it.
- `type` (`int`): a `UDIcarusID` token value: `TK_EOL`, `TK_CHAR`,
  `TK_STRING`, `TK_INT`, `TK_FLOAT`, `TK_IDENTIFIER`, or a symbol's value
  (`TK_BLOCK_START` … `TK_CLOSED_PARENTHESIS`, `TK_EQUALS`, `TK_NOT`).
- `text`: a string's content (no quotes, escapes resolved, `#` not
  translated), a name as written, a symbol's character, an integer's decimal
  text (`%d`), a decimal number's `%g` text, a character literal's text
  (section c), `@"\n"` for a `TK_EOL` (callers skip them).
- `range`: its bytes in the text (section c).

`UDIcarusCompilation` — what compiling a text gives.
- `blocks`: the blocks written, in order — all of them on success; on failure
  those written before the compiler stopped.
- `data`: the `.IBI` (`+[UDIcarusBlockStream dataOfBlocks:blocks]`) when
  `badBlock` is 0, else nil. It is non-nil when only "read-on" errors occurred
  (section d) even though `problems` then has errors.
- `problems`: every problem reported (compiler and tokenizer), all with
  `error` YES, each at its location (section d), sorted with
  `+[UDConfigProblem sortStably:]`. No message has a trailing line break.
- `badBlock`: 0 on success; otherwise the number described in section d.

`UDIcarusScript`
- `+compileText:(NSData *)text` → `UDIcarusCompilation`.
- `+tokensOfText:(NSData *)text` → the tokens (section c), line breaks among
  them, the end of text not among them.

`UDIcarusScript (UDIcarusSource)` — implemented by `UDIcarusSource.m`
(section f): `+sourceOfData:problem:`, `+sourceOfBlocks:problem:`,
`+isSourcePath:`, `+isCompiledPath:`, `+compiledPathOfSource:`.

### `UDIcarusLanguage.h`, `UDIcarusText.h`

`UDIcarusLanguage` (`+language`) has `commands` and `commandNamed:`
(`UDIcarusCommand`: `name`, `syntax`, `summary`, `isValue`), `setKeys` and
`setKeyNamed:` (case ignored), `wordsOfArgument:ofCommand:`,
`summaryOfWord:ofCommand:`, what an argument is (`keyArgumentOfCommand:`,
`argument:ofCommandNamesScript:`, `makerOfArgument:ofCommand:…`,
`commandTakesValueFunctions:`, `filesFolderOfArgument:ofCommand:`), and the
script paths (`+compiledPathOfScriptNamed:`, `+sourcePathOfScriptNamed:`,
`+pathsOfScriptNamed:`, `+scriptsFolder`, `+scriptFileExtensions`,
`+scriptNameOfPath:`). `UDIcarusSetKey` has `name`, `kind`, `table`,
`defaultValue`, `files`, `summary`, `section`, `games`, `valueNames`,
`valueDescription`, `namesScript`, `filesFolder`, `filesExtension`,
`documentation`; `UDIcarusGame` is `SinglePlayer` = 1, `Multiplayer` = 2,
`Both` = 3. Section g says how the set keys are filled from the data file.

`UDIcarusText` (`+textOfData:`) has `data`, `tokens`, `calls`
(`UDIcarusCall`: `name`, `nameRange`, `parenthesisRange`, `arguments` of
`UDIcarusArgument`, `parent`, `stringArgument:`), `compilation`, `problems`
(the compiler's and its own warnings), `placeAt:` (`UDIcarusPlace`: `kind`,
`range`, `text`, `call`, `argument`, `isString`), `stringArguments:ofCalls:`,
`setKeyOfCall:`, and a place's role: `isKeyAt:`, `keyAt:`, `keyOfValueAt:`,
`namesScriptAt:`, `makerOfNameAt:`, `madeNamesAt:`.

### Callers

- `UQProject` (`compileScriptText:atPath:error:`, `contentsOfURL:`,
  `writeContents:toURL:`): compiles Latin-1 text, writes `data` beside the
  source as `.IBI` when non-nil; opens an `.IBI` as `sourceOfData:`; refuses
  to save an `.IBI` whose text has no `data`, quoting the first problem's line
  and message.
- `UQCommands` (`compileScriptDocument:error:`): each problem becomes a
  diagnostic at `[problem lineIn:source]`, error or warning by `isError`.
- `udscript-lsp` (`UDIcarusLanguageServer`): `UDIcarusText`'s `problems`,
  `placeAt:`, `calls`, `stringArguments:ofCalls:`, `setKeyOfCall:` and the
  language's tables.

## (c) The script text as the compiler reads it

### Characters and tokens

The text is read byte by byte. These rules make tokens:

1. **Whitespace.** Any byte from 0x00 to 0x20 separates tokens and is
   otherwise ignored — except a line break, which is a `TK_EOL` token when
   line-break tokens are wanted (the compiler's top level and
   `tokensOfText:` want them; a statement reading its arguments does not, so
   arguments may span lines).
2. **Comments.** `//` skips everything up to and including the next line
   break (so that line break makes no `TK_EOL` token). `/*` skips up to and
   including the next `*/`, or to the end of the text. A `/` followed by
   anything else is an ignored byte (rule 9) and the byte after it is read
   again normally.
3. **Strings.** `"` starts a string; its content is the bytes up to the next
   `"`, which may be lines away. A backslash and the byte after it become one
   content byte: `\n` line break, `\\` backslash, `\'` quote, `\?` question
   mark, `\a` 0x07, `\b` 0x08, `\f` 0x0C, `\r` 0x0D, `\t` 0x09, `\v` 0x0B,
   `\0` 0x00. A backslash before any other byte is kept as a content byte and
   that next byte is read again as the following content byte (so `\"` is a
   backslash and then the end of the string: no quote can be escaped). The
   token's text stops at its first 0x00 byte (bytes after it up to the closing
   quote are lost). A string of more than 255 content bytes: when the 256th
   content byte has been read without a closing quote, the tokenizer reports
   T1 (section d), drops what it read, and goes on reading tokens from the
   byte after it (the rest of the would-be string is read as ordinary text). A
   string the text ends inside makes no token and no problem.
4. **Character literals.** `'` then one byte (or a backslash escape as in
   strings) then `'` is a `TK_CHAR` token. Its text is the byte itself, except
   these, written as two characters: 0x00 `\0`, line break `\n`, backslash
   `\\`, quote `\'`, `?` `\?`, 0x07 `\a`, 0x08 `\b`, 0x0C `\f`, 0x0D `\r`,
   0x09 `\t`, 0x0B `\v`. If the text ends after the `'` or after the byte, the
   tokenizer reports T4 and makes no token. If the byte after it is not `'`,
   it reports T4, makes no token, and reads the (escaped) byte and then that
   following byte again as ordinary text.
5. **Names** (`TK_IDENTIFIER`). A letter (A–Z, a–z) or `_` starts a name; it
   goes on over letters, digits, `_` and `-`. A name has at most 127 bytes:
   when 128 name bytes have been read, the tokenizer reports T2, drops those
   128 bytes, and goes on with the next byte. There are no keywords at the
   tokenizer level: every name is a `TK_IDENTIFIER` (or a define's expansion,
   below).
6. **Numbers.**
   - A digit, or `-` followed by a digit or by `.`, starts a number. A `-`
     followed by anything else (or by nothing) is an ignored byte; the next
     byte is read again normally.
   - A first digit `0` starts the octal/hex form: `0` alone (followed by a
     non-octal byte or the end) is the integer 0 and the following byte is
     read again; `0x`/`0X` then hex digits (either case) is a hexadecimal
     integer, ending at the first non-hex byte; `0` then octal digits 0–7 is
     an octal integer, ending at the first non-octal byte (so `08` is the
     integer 0 and then the integer 8; `010` is 8). `0.` goes to the decimal
     point rule below, with integer part 0.
   - Otherwise decimal digits make the integer part. If they are followed by
     `.`, the number is a decimal (`TK_FLOAT`), else an integer (`TK_INT`). A
     `.` right after the integer part (even with no digit after it, `5.`)
     makes a decimal.
   - A `.` that starts a token (or follows `0` or `-`) makes a decimal only
     when a digit follows it; otherwise: after `0` the `0` is lost too and
     no token is made; after `-` the `-` and the `.` are both ignored bytes;
     a lone `.` is an ignored byte. In each case the byte after it is read
     again normally.
   - Integers are 32-bit two's complement: each digit is added to ten (eight,
     sixteen) times the value so far, wrapping modulo 2^32; the sign is
     applied at the end by negation (also wrapping).
   - A decimal's value is computed exactly so (this is what makes round trips
     byte-identical): `sum` starts as the integer part (32-bit, as above)
     converted to single precision; `step` starts at 1.0 (single). For each
     digit after the point, in order: `step` becomes the single-precision
     rounding of (`step` as double) / 10.0; `sum` becomes the
     single-precision rounding of (`sum` as double) + (digit × `step` as
     double), computed in double. The digits end at the first non-digit,
     which is read again. Then a leading `-` negates the result (so `-0.0`
     is negative zero). `UDIcarusFloatOfDigits(text)` must return exactly
     this sum for `text` of the form digits, optionally `.` and digits (no
     sign): e.g. it returns 1500.5 for `"1500.5"`.
   - `e`/`E` exponents do not exist: `5e3` is the integer 5 and the name
     `e3`.
7. **Symbols.** `{` `}` `<` `>` `(` `)` `=` `!` are tokens with the types
   `TK_BLOCK_START`, `TK_BLOCK_END`, `TK_VECTOR_START`, `TK_VECTOR_END`,
   `TK_OPEN_PARENTHESIS`, `TK_CLOSED_PARENTHESIS`, `TK_EQUALS`, `TK_NOT`.
   `<` and `>` are the same tokens whether they bracket a vector or compare.
8. **Directives.** `#` outside strings and comments starts a directive
   (below).
9. **Every other byte** outside strings and comments is ignored without a
   problem: `,` `;` `$` `@` `[` `]` `+` `*` `&` `|` `%` `^` `~` `` ` `` `?`
   `:` `\`, a lone `.`, `-` or `/`, and any byte 0x7F–0xFF. Commas and
   semicolons are therefore optional: `wait ( 10, 20 )` and
   `wait ( 10 20 )` read alike.

### The preprocessor

`#` is followed by the directive's name: the next token, read with the same
line-break setting as the token that met the `#` (so at the compiler's top
level a line break right after `#` is a token). If that token is the end of
the text, the directive does nothing. If it is not a name, the tokenizer
reports T5 and skips to the end of the line (through its line break). Names
are matched case-sensitively; anything other than the seven below reports
T5 and skips the line. After a directive (other than `#define` and the
error cases) the rest of its line is read as ordinary text.

- `#define NAME VALUE` — NAME is the next token and must be a name (else T6,
  skip the line). VALUE is every byte after NAME up to, not including, the
  line break, which is consumed (so it makes no `TK_EOL`); at most the first
  127 bytes are kept. VALUE keeps its leading blanks and any 0x0D. If NAME is
  already defined, the old definition stays and this one is ignored.
- `#undefine NAME` — NAME must be a name (else T6, skip the line); its
  definition, if any, is removed. (`#undef` is not a directive: T5.)
- `#ifdef NAME` / `#ifndef NAME` — NAME must be a name (else T6, skip the
  line). Opens a conditional group that skips tokens when NAME is not
  defined (`#ifdef`) / is defined (`#ifndef`).
- `#else` — in the innermost open group, the first `#else` turns skipping
  into reading and reading into skipping; a further `#else` in the same group
  does nothing. With no open group: T7.
- `#endif` — closes the innermost group. With no open group: T7.
- `#include "FILE"` — the next token must be a string (else T8, skip the
  line). Included files are never read by this library: the tokenizer reports
  T9 and reading continues after the file name.

The tokens a directive reads after its name (NAME, the file name) are read
with the same line-break setting, so at the top level they must be on the
directive's line. They are also subject to expansion (below), like every name
the tokenizer reads, the directive's own name included. Consequences, all
deliberate: `#ifdef X`, `#ifndef X`, `#undefine X` and a second `#define X`
for an `X` that is defined read X's VALUE instead of X — an empty VALUE makes
them read the following token (at the top level the line break: T6), a VALUE
starting with a number or a symbol gives T6, a VALUE starting with a name
makes that name the one tested, removed or defined. So `#ifdef` of a name
defined with an empty or numeric VALUE does not work; scripts in practice use
no directives.

While a group skips, every token read is discarded (line breaks too), but
directives are still obeyed: a group opened inside a skipping group skips
regardless of its condition and its `#else` does not change that;
`#define`, `#undefine` and `#include` in a skipping region do nothing (their
names and values are then read and discarded as ordinary tokens). Strings,
comments and tokenizer problems inside skipped text behave as anywhere else.
At the end of compiling, each group still open reports T10.

**Expansion.** When a name token equals a defined NAME (case-sensitive) and
that definition's VALUE is not already being read (its bytes not yet all
consumed), the name is replaced by the
tokens read from VALUE, as if VALUE's bytes stood in the text in its place
(so a VALUE may leave a string open that the following text closes); inside
its own expansion a NAME is an ordinary name. An empty VALUE makes the name
vanish. Tokens read from a VALUE have the name's range.

### Tokens as `tokensOfText:` gives them

`tokensOfText:` reads the whole text with the rules above, line-break tokens
wanted, conditional groups and defines obeyed, no problems reported, and the
line pre-read of the compiler (below) not applied. It returns every token in
order and stops at the end of the text.

A token's `range` runs from its first byte to just after its last byte in the
text: a string's or character literal's includes both quotes; a negative
number's includes the `-`; a `TK_EOL`'s is its one line break byte; a name or
number ends before the byte that ended it. Tokens made from a define's VALUE
have the range of the name that was expanded. Example: in
`wait ( "x" );\n` the tokens are `wait` (0, 4, `TK_IDENTIFIER`), `(`
(5, 1), the string `x` (7, 3), `)`, and the line break; `;` makes none.

### Statements: how the compiler reads a text

The compiler reads statements at the *top level*. The text is read with
line-break tokens wanted; at the start of the text and after each top-level
`TK_EOL`, the compiler *pre-reads* the line that follows (edge rules below).
It keeps a statement count `n` (starting at 0), a brace level and a
parenthesis level (both starting at 0). It takes tokens one by one while any
of the text remains unread:

| Token at top level | What happens |
|---|---|
| line break | pre-read the next line |
| end of text | nothing |
| name | `n` += 1; the statement of that name is read (below). If it fails, compiling stops. |
| string or character literal | stop: E21 |
| integer | stop: E22 |
| decimal | stop: E23 |
| `{` | if the parenthesis level is above 0, stop: E24; else the brace level += 1 (no block is written) |
| `}` | if the parenthesis level is above 0, stop: E24; else a block `ID_BLOCK_END` with no members is written and the brace level −= 1 (it may go below 0) |
| `(` | the brace level += 1 and the parenthesis level += 1 |
| `)` | the brace level −= 1 and the parenthesis level −= 1; if the parenthesis level is now below 0, stop: E25 |
| `<` or `>` | stop: E26 |
| `=` or `!` | ignored |

At the end of the text: if the brace level is not 0, stop with E27; else if
the parenthesis level is not 0, stop with E28; else success. (Top-level
parentheses are thus allowed in balanced pairs: `else (  )` reads as `else`
and an ignored pair.)

"Any of the text remains unread" counts bytes not yet read and bytes given
back to be read again; a number, string or character token the compiler read
ahead and gave back does not count, so if the text ends while such a token is
waiting, compiling ends without reading it.

**Line pre-read (edge rules).** When the compiler pre-reads a line (the bytes
up to, not including, its line break):
- a 0x00 byte in it hides the rest of that line from the compiler (the line
  break is still read);
- a line of 2047 bytes or more: its first 2047 bytes are skipped, the
  tokenizer reports T3, and reading resumes at its 2048th byte.
A line break consumed elsewhere (inside a statement's arguments, a string, a
comment, a directive) does not start a pre-read.

### Statement names

The statement name is matched against this list with case ignored:
AFFECT, SOUND, MOVE, ROTATE, WAIT, SET, LOOP, PRINT, TAG, USE, FLUSH, RUN,
KILL, REMOVE, CAMERA, GET, RANDOM, IF, ELSE, REM, FLOAT, VECTOR, STRING,
TASK, DO, DECLARE, FREE, DOWAIT, SIGNAL, WAITSIGNAL, PLAY
(`statementWords` in the data file). A name not in it, and RANDOM, stop with
E1 (RANDOM is a value, never a statement). GET stops with E2, TAG with E3.

### Reading arguments

Inside a statement, tokens are read without line-break tokens. "Read X" below
means: take the next token; on failure, unless said otherwise, the token is
consumed (not given back). "Look at the next token" reads it and gives it
back. "Expect `(`": the next token must be `(`, else E4 (the token is given
back). "Expect `)`": the next token must be `)`, else E5 naming the statement
or value being read (the token is given back). The *words* below are matched
against `typeWords` (case ignored) and give the codes in the table of section
e.

The argument kinds (the data file's `argumentKinds`):

- **value function check.** Several kinds first look at the next token: if it
  is the name `get` (case ignored) it is consumed and a `get` value is read;
  likewise `random` and `tag` where listed.
- **string**: `get` → get value; `random` → random value; else a string or
  character literal: a `TK_STRING` member holding its text with every `#`
  replaced by a line break byte, then a zero byte; else E6.
- **number**: `get` → get value; `random` → random value; else an integer
  (converted to single precision, round to nearest) or a decimal: a
  `TK_FLOAT` member; else E7.
- **name**: `get` → get value; else a name: a `TK_IDENTIFIER` member holding
  it (no `#` translation) and a zero byte; else E8.
- **vector**: `tag` → tag value; `get` → get value; else if the next token is
  `<`: a `TK_VECTOR` member holding the float 14.0, then three **number**s —
  a failure of any of the three is reported but does not stop the vector,
  the next one is read anyway — then `>` is expected, else E9 (the token is
  given back); else E29 (the token is given back).
- **word**: a name, its text taken (else E10); the caller checks it.
- **any** (both sides of `if`): `get` → get; `random` → random; `tag` → tag;
  else by the next token: integer or decimal → number; `<` → vector; string
  or character literal → string; name → name; anything else E30 (the token
  is consumed).
- **operator** (`if`): if the next token is the name `get` or `random` it is
  consumed and the operator fails with E31; else the next token:
  `=` → `TK_EQUALS`, `!` → `TK_NOT`, `<` → `TK_LESS_THAN`, `>` →
  `TK_GREATER_THAN`; anything else E11. The member written has that ID and
  holds the 32-bit integer 0.

The value functions, each appending members to the block being built:

- **get** `get ( TYPE , NAME )`: first a member `ID_GET` holding the float
  36.0 (appended before anything is checked); expect `(`; a word, which must
  be FLOAT, INT, VECTOR or STRING, else E12; a `TK_FLOAT` member holding the
  word's code (6, 5, 14, 4) as a float; NAME as a **string**; expect `)`.
- **random** `random ( LOW , HIGH )`: first a member `ID_RANDOM` holding the
  float 16777216.0 (2^24, the value the retail scripts carry); expect `(`;
  two **number**s; expect `)`.
- **tag** `tag ( NAME , PART )`: first a member `ID_TAG` holding the float
  49.0; expect `(`; NAME as a **string**; a word — if that fails (E10) the
  word is taken as empty and the tag goes on; the word must be ORIGIN or
  ANGLES, else E13 (naming the word, possibly empty); a `TK_FLOAT` member
  holding its code (54 ORIGIN, 53 ANGLES) as a float; expect `)`.

A value function that fails makes its caller fail (except where a statement
below ignores it).

### The statements

Each statement builds one block and, when it has read all of it without a
failure, writes it. "Fails" stops compiling (the statement is the `n`th; see
section d), except for the *read-on* statements, marked †, whose failures are
reported and then ignored: compiling goes on with the next token.

| Statement | Reads | Block written |
|---|---|---|
| `affect ( NAME , MODE )` | expect `(`; NAME **string**; the next token must be a name, else E14; if it is `get`, it is consumed and E15; MODE **word**, FLUSH or INSERT, else E16; expect `)`; the next token must be `{` (looked at, not consumed), else E17 | `ID_AFFECT`: NAME's members, `TK_FLOAT` (56 FLUSH / 55 INSERT) |
| `sound ( CHANNEL , FILE )` | expect `(`; CHANNEL **name** (any name: channels are not checked); FILE **string**; expect `)` | `ID_SOUND` |
| `move ( ORIGIN [, ANGLES] , DURATION )` | expect `(`; ORIGIN **vector**; if the next token is `<` or any name (including `get`, `tag`, `random`), ANGLES **vector**; DURATION **number**; expect `)` | `ID_MOVE` |
| `rotate ( ANGLES , DURATION )` | expect `(`; **vector**; **number**; expect `)` | `ID_ROTATE` |
| `wait ( X )` | expect `(`; if the next token is a string literal (not a character literal), X **string**, else X **number**; expect `)` | `ID_WAIT` |
| `set ( KEY , VALUE )` | expect `(`; KEY **string**; then: next token `get` → get value; else by the next token: integer or decimal → **number**; string literal → **string**; `<` → **vector**; otherwise `tag` → tag value, or `random` → random value — a failure of these two is reported and ignored, the statement goes on; anything else E18; expect `)` | `ID_SET` |
| `loop ( [COUNT] )` | expect `(`; if the next token is `)`, a `TK_FLOAT` member −1.0; else COUNT **number**; expect `)` | `ID_LOOP` |
| `print`, `use`, `run`, `kill`, `remove`, `task`, `do`, `free` `( S )` | expect `(`; S **string**; expect `)` | `ID_PRINT`, `ID_USE`, `ID_RUN`, `ID_KILL`, `ID_REMOVE`, `ID_TASK`, `ID_DO`, `ID_FREE` |
| `signal ( S )` †, `waitsignal ( S )` † | as above | `ID_SIGNAL`, `ID_WAITSIGNAL` |
| `flush ( )` | expect `(`; expect `)` | `ID_FLUSH`, no members |
| `camera ( COMMAND , … )` | expect `(`; COMMAND **word**; then by its code: PAN **vector**, **vector**, **number**; ZOOM, SHAKE, ROLL, DISTANCE **number**, **number**; MOVE **vector**, **number**; FADE **vector**, **number**, **vector**, **number**, **number**; PATH **string**; TRACK, FOLLOW **string**, **number**, **number**; ENABLE, DISABLE nothing. Each known COMMAND first appends a `TK_FLOAT` member holding its code. Any other word (BOGUS, ORIGIN, FLOAT …) appends nothing and reads nothing more. Expect `)` | `ID_CAMERA` (no members for an unknown word) |
| `if ( A OP B )` | expect `(`; A **any**; OP **operator**; B **any**; expect `)` | `ID_IF`: A's, OP's, B's members |
| `else` | reads nothing (no parentheses) | `ID_ELSE`, no members |
| `rem ( [S] )` † | expect `(`; if the next token is `)` it is consumed and the statement ends; else S **string** (a failure is reported and ignored); expect `)` | none, ever |
| `declare ( TYPE , NAME )` | expect `(`; TYPE **word**, FLOAT, VECTOR or STRING, else E19; a `TK_FLOAT` member with its code; NAME **string**; expect `)` | `ID_DECLARE` |
| `dowait ( S )` † | expect `(`; S **string**; expect `)` | two blocks: `ID_DO` with S's members; then `ID_WAIT` with one `TK_STRING` member whose bytes are the `ID_DO` block's first member's bytes up to and including their first zero byte (for a literal string: the same bytes; for a `get` or `random`: a single zero byte) |
| `play ( KIND , FILE )` † | expect `(`; **string**; **string**; expect `)` | `ID_PLAY` |
| `float NAME` †, `vector NAME` †, `string NAME` † | NAME is the very next token, of any kind; its text (section b's token text, for the end of the text an empty string) is the variable's name. A name already used by such a statement earlier in this compilation (exact case) is E20 and nothing is written | `TYPE_VARIABLE`: `TK_FLOAT` member with the code (6 FLOAT, 14 VECTOR, 4 STRING) as a float, `TK_STRING` member with the name (no `#` translation) |

Notes:
- Statements are not checked against blocks: `affect`, `task`, `loop`, `if`
  and `else` simply precede a `{` that the top level counts; the game opens a
  block after them. Only `affect` insists on the `{`. `}` writes
  `ID_BLOCK_END`; `{` writes nothing; `ID_BLOCK_START`, `ID_LOOPEND`,
  `ID_REM`, `ID_DOWAIT`, `ID_EOF`, `TYPE_WAIT_*` are never written.
- `declare` does not register a name for the duplicate check; only the
  `float`/`vector`/`string` statements do. The check is per compilation.
- A statement's own block is written only after its closing `)` matched, but
  a `set` whose `tag`/`random` value failed half-way still writes its block
  with the members appended so far if its `)` then matches.

## (d) Errors

### What failing does

- A failure inside a non-read-on statement stops compiling: `badBlock` = `n`
  (the 1-based number of the statement: names read at the top level so far,
  including this one).
- A stop at the top level (E21–E28): `badBlock` = −`n`; but when `n` is 0 it
  is 1 instead.
- IBIze stops without a message where a vector, an **any** or an
  **operator** fails (E29–E31); the compiler stops there too, with
  `badBlock` = `n` and `data` nil, and reports the problem at its line.
- Read-on failures (†, the vector components, `set`'s `tag`/`random`,
  `tag`'s word) add their problem and compiling continues; if nothing stops
  it later, `badBlock` is 0 and `data` is written.
- Tokenizer problems (T1–T10) never stop compiling and never change
  `badBlock`.

### Where a problem is

- A compiler problem (E1–E28) is at the first byte of the last token the
  compiler read before reporting it — including a token it only looked at and
  gave back. For a string that is its opening quote; for a token from a
  define, the defined name; for the end of the text, the text's length. So
  an unknown statement is reported at its name, a missing `)` at the token
  found instead, a type mismatch at the offending token, E16 at the mode word,
  E15 at `get`, and E27/E28 at the end of the text (at the last token when the
  text does not end with a line break and the last token used it up).
- A tokenizer problem is at the last byte of the text the tokenizer had read
  when it found it (bytes read from a define's VALUE do not count; the
  location stays where it was).
- The tests check that errors in one-line scripts are on line 1, and an
  unknown statement on the second line on line 2.

### Messages

KIND in a message is the kind of token found: `a string` (string literal),
`a character` (character literal), `a name`, `a decimal number`,
`an integer`, otherwise `something else` (a symbol, the end of the text).
NAME, WORD are as written in the text.

| # | Condition | Message |
|---|---|---|
| E1 | unknown statement name (also `random`, `int`, …) | `unknown statement 'NAME'` |
| E2 | `get` as a statement | `get ( … ) is a value, not a statement` |
| E3 | `tag` as a statement | `tag ( … ) is a value, not a statement` |
| E4 | `(` missing after a statement or value function | `STATEMENT: expected '(' after its name` |
| E5 | `)` missing where the arguments should end | `STATEMENT: expected ')' after its arguments` |
| E6 | string expected | `expected a string, found KIND` |
| E7 | number expected | `expected a number, found KIND` |
| E8 | name expected | `expected a name, found KIND` |
| E9 | `>` missing after a vector's three numbers | `expected '>' to end the vector` |
| E10 | word expected | `expected a word, found KIND` |
| E11 | comparison operator expected | `expected =, !, < or >, found KIND` |
| E12 | bad `get` type | `get: 'WORD' is not FLOAT, INT, VECTOR or STRING` |
| E13 | bad `tag` part | `tag: 'WORD' is neither ORIGIN nor ANGLES` |
| E14 | `affect`: no name where the mode goes | `affect: expected FLUSH or INSERT` |
| E15 | `affect`: `get` where the mode goes | `affect: the mode cannot be a get ( … )` |
| E16 | `affect`: other word | `affect: 'WORD' is neither FLUSH nor INSERT` |
| E17 | `affect` not followed by `{` | `affect: expected '{' after it` |
| E18 | `set` value of another kind | `set: the value must be a number, a string, a vector, get, tag or random` |
| E19 | bad `declare` type | `declare: 'WORD' is not FLOAT, VECTOR or STRING` |
| E20 | variable declared twice | `variable 'NAME' is declared twice` |
| E21 | string or character literal at the top level | `a string cannot start a statement` |
| E22 | integer at the top level | `an integer cannot start a statement` |
| E23 | decimal at the top level | `a decimal number cannot start a statement` |
| E24 | `{` or `}` while a top-level `(` is open | `a brace inside parentheses` |
| E25 | top-level `)` closing none | `')' closes no '('` |
| E26 | `<` or `>` at the top level | `a vector cannot start a statement` |
| E27 | end of text, brace level not 0 | `the braces do not balance: a '{' is not closed or a '}' closes none` |
| E28 | end of text, parenthesis level not 0 | `a '(' is not closed` |
| E29 | vector expected | `expected a vector, found KIND` |
| E30 | `if`: value expected | `if: expected a value, found KIND` |
| E31 | `if`: `get` or `random` where the operator goes | `if: the comparison cannot be a get ( … ) or a random ( … )` |
| T1 | string of more than 255 bytes | `string longer than 255 characters` |
| T2 | name of 128 bytes or more | `name longer than 127 characters` |
| T3 | pre-read line of 2047 bytes or more | `line longer than 2046 characters: its first 2047 are skipped` |
| T4 | malformed character literal | `a character literal needs one character between single quotes` |
| T5 | `#` not followed by a directive name, or an unknown one | `unknown directive` |
| T6 | `#define`, `#undefine`, `#ifdef`, `#ifndef` without a name | `#DIRECTIVE needs a name` (DIRECTIVE as written) |
| T7 | `#else` or `#endif` with no open group | `#else or #endif without #ifdef or #ifndef` |
| T8 | `#include` without a quoted file name | `#include needs a quoted file name` |
| T9 | `#include "FILE"` | `#include "FILE": included files are not read` |
| T10 | group still open at the end (one each) | `#ifdef or #ifndef not closed by #endif` |

STATEMENT in E4/E5 is the statement's or value function's lower-case name
(`affect`, `get`, `random`, `tag`, `dowait`, `float` …).

Covered by `Tests/UDIcarus/UDIcarusScriptTests.m`: `testTheFirstErrorStopsIt`
(E1, `badBlock` 2), `testErrorsOnTheFirstLineAreOnIt` (E5, E6, E16, E21, line
1, `badBlock` 1), `testAnUnbalancedBraceIsAfterTheBlocks` (E27, `badBlock`
−2 and −1), `testWhatFailsSilentlyHasAMessageOfItsLine` (E29–E31),
`testSomeStatementsReadOnFromAFailure` (read-on failures, E20),
`testDirectivesAreObeyed` (T9, T10), `testTooLongIsReported` (T1, the zero
byte), `testTheStreamIsReadAsTheGameReadsIt` (the three reasons of
`blocksOfData:problem:`); and by
`Tests/LSPServerKit/UDIcarusLanguageServerTests.m`
(`testProblemsAreWhatIBIzeStopsAtAndWhatTheGamesDoNotKnow`: E1 as a
diagnostic on its line).

## (e) The `.IBI` format and what compiling writes

### Layout

All integers are 32-bit two's complement and all floats IEEE-754 single
precision, both little endian. No padding anywhere.

| Offset | Size | Content |
|---|---|---|
| 0 | 4 | `I` `B` `I` 0x00 |
| 4 | 4 | version: the float 1.57 (bytes C3 F5 C8 3F) |
| 8 | … | blocks, one after another, to the end of the file |

A block:

| Size | Content |
|---|---|
| 4 | block ID (int) |
| 4 | number of members (int) |
| 1 | flags (0 as the compiler writes them) |
| … | the members |

A member:

| Size | Content |
|---|---|
| 4 | member ID (int) |
| 4 | data size in bytes (int) |
| size | data |

There is no block count, no trailer. An empty script is the 8 header bytes.

Member data as the compiler writes it: a float member 4 bytes; an operator
member the int 0 (4 bytes); a string or name member its bytes and one zero
byte (size = length + 1).

### Reading (as the game reads it)

`blocksOfData:problem:`: the first 4 bytes must be `I B I 0` (else the first
reason); the float at offset 4 must equal 1.57f exactly (else the second);
then, while the position is before the end: read the ID, the count and the
flags (any of them past the end → the truncation reason for this block); a
negative count ends the reading successfully (that block is not returned);
then each member's ID, size and data (past the end → truncation reason);
members keep their data as written. (The game itself ignores the size field
of an `ID_RANDOM` member and takes 4 bytes; the compiler always writes 4.)

`dataOfBlocks:` writes the header and each block as above with its `flags`
and its members' data. Reading then writing a file gives the same bytes.

### Codes written

| Name | Code | | Name | Code |
|---|---|---|---|---|
| TK_STRING | 4 | | TYPE_ANGLES | 53 |
| TK_INT | 5 | | TYPE_ORIGIN | 54 |
| TK_FLOAT | 6 | | TYPE_INSERT | 55 |
| TK_IDENTIFIER | 7 | | TYPE_FLUSH | 56 |
| TK_VECTOR | 14 | | TYPE_PAN | 57 |
| TK_GREATER_THAN | 15 | | TYPE_ZOOM | 58 |
| TK_LESS_THAN | 16 | | TYPE_MOVE | 59 |
| TK_EQUALS | 17 | | TYPE_FADE | 60 |
| TK_NOT | 18 | | TYPE_PATH | 61 |
| ID_AFFECT | 19 | | TYPE_ENABLE | 62 |
| ID_SOUND | 20 | | TYPE_DISABLE | 63 |
| ID_MOVE | 21 | | TYPE_SHAKE | 64 |
| ID_ROTATE | 22 | | TYPE_ROLL | 65 |
| ID_WAIT | 23 | | TYPE_TRACK | 66 |
| ID_BLOCK_END | 25 | | TYPE_DISTANCE | 67 |
| ID_SET | 26 | | TYPE_FOLLOW | 68 |
| ID_LOOP | 27 | | TYPE_VARIABLE | 69 |
| ID_PRINT | 29 | | ID_IF | 38 |
| ID_USE | 30 | | ID_ELSE | 39 |
| ID_FLUSH | 31 | | ID_TASK | 41 |
| ID_RUN | 32 | | ID_DO | 42 |
| ID_KILL | 33 | | ID_DECLARE | 43 |
| ID_REMOVE | 34 | | ID_FREE | 44 |
| ID_CAMERA | 35 | | ID_SIGNAL | 46 |
| ID_GET | 36 | | ID_WAITSIGNAL | 47 |
| ID_RANDOM | 37 | | ID_PLAY | 48 |
| ID_TAG | 49 | | | |

(The full lists, the unused codes too, are in the data file and the header.)
Type words used as member values are written as floats: e.g. `FLUSH` in
`affect` is a `TK_FLOAT` member holding 56.0; `FLOAT` in `declare`/`get` is a
`TK_FLOAT` member holding 6.0.

### Statements to blocks

Members of a block are flat: a value function's members are appended to the
block of the statement that reads it, in reading order. Each value encodes as:

| Value | Members |
|---|---|
| string literal | `TK_STRING` (text, `#` → line break, zero byte) |
| number literal | `TK_FLOAT` (the single) |
| name | `TK_IDENTIFIER` (name, zero byte) |
| vector `< a b c >` | `TK_VECTOR` (14.0), then a, b, c each as a number value |
| `get ( T , N )` | `ID_GET` (36.0), `TK_FLOAT` (T's code), N as a string value |
| `random ( L , H )` | `ID_RANDOM` (16777216.0), L, H as number values |
| `tag ( N , P )` | `ID_TAG` (49.0), N as a string value, `TK_FLOAT` (P's code) |
| operator | its ID, data int 0 |

Example: `if ( get( FLOAT, "count" ) = 0 )` writes one block `ID_IF` (38) with
members `ID_GET` 36.0, `TK_FLOAT` 6.0, `TK_STRING` "count", `TK_EQUALS` int 0,
`TK_FLOAT` 0.0. `set ( "SET_ORIGIN", < 10 -20.25 30 > )` writes `ID_SET` with
`TK_STRING` "SET_ORIGIN", `TK_VECTOR` 14.0, `TK_FLOAT` 10.0, −20.25, 30.0.
`dowait ( "walkdone" )` writes `ID_DO` "walkdone" and `ID_WAIT` "walkdone".
`rem` writes nothing; `declare ( FLOAT, "count" )` writes `ID_DECLARE` with
`TK_FLOAT` 6.0 and `TK_STRING` "count"; `print ( "Opening#the door" )`
writes the string "Opening\nthe door".

## (f) Decompiling

`UDIcarusSource.m` turns blocks back into source that compiles to the same
bytes. Covered by `UDIcarusRetailTests`
(`testTheGamesScriptsCompileFromTheirSourceToTheSameBytes`, Jedi Academy at
`$UD_JKA_PATH`) over every retail `.IBI`, `testItsSourceCompilesToTheSameBytes`,
and `testNumbersAreWrittenAsTheyReadBack` over 20 000 random floats. It uses:

- `blocksOfData:problem:` as above; `UDIcarusMember`'s `memberID`, `data`,
  `floatValue`, `stringValue`; the constants' values.
- The type words by code: 53 ANGLES, 54 ORIGIN, 55 INSERT, 56 FLUSH, 6 FLOAT,
  5 INT, 14 VECTOR, 4 STRING, 57 PAN … 68 FOLLOW (as in `typeWords`), and the
  statement names by block ID (lower case); it writes them back and the
  compiler accepts them (case ignored).
- `UDIcarusFloatOfDigits` giving exactly the compiler's decimal sum
  (section c, numbers). The source writes a whole float within the 32-bit
  range as an integer (`%d`), negative zero as `-0.0`, other floats as the
  shortest decimal (digits, a point, digits, optional leading `-`, a leading
  `0` before the point when below 1) that the compiler sums back to the same
  float. So `0.5`, `-3.75`, `0.0001` read as decimals via the `0.` rule, and
  an integer literal becomes `(float)int` (16777217 → 16777216).
- `dowait` merging: an `ID_DO` with one `TK_STRING` member followed by an
  `ID_WAIT` with one `TK_STRING` member of the same bytes is written as
  `dowait ( "…" );`, which compiles back to those two blocks.
- `TYPE_VARIABLE` written as `float "name";` (`vector`, `string`), which
  compiles back via the variable statements.
- `else` written as `else` alone, then `{`; `if` as `if ( A OP B )` with OP
  one of `=`, `!`, `<`, `>`; every other statement as `name ( v, v, … );`
  with `;` and `,` ignored by the tokenizer; strings quoted with a line break
  written as `#` and a backslash as `\\`.
- `random` members written back as `random( L, H )`, which compiles to the
  marker 16777216.0 again (the retail files hold that value).

A `camera` block with no members (an unknown camera word) cannot be made
source again.

## (g) The game's `set` keys and name lists

`Data/icarus.json` holds, as data:

- `ibi`: the header bytes, version, the `random` marker.
- `tokens`, `ids`, `types`: every code with its name (section b's constants
  without `UDIcarus`); `use` notes where the compiler uses it.
- `symbols`, `statementWords`, `typeWords`, `directives`: the words above
  and the codes they map to.
- `argumentKinds`, `commands`: each statement, variable statement and value
  function with its block or member code, whether it opens a block, and its
  arguments (kind, words, optional ones).
- `setKeys` (266, in order): `name`; `kind` (`s` string, `d` integer, `f`
  number, `v` vector, `t` a name from `table`, or null); `table`; `default`
  (a value BehavEd offered, where it is one; else null); `files` (the files a
  value names, e.g. `scripts/*.txt`, `sound/*.*`, `video/*.roq`); `games`
  (`sp` when single player's game handles the key, `mp` when multiplayer's
  does; empty when neither does); `section`; `description`.
- `valueTables`: each table's `description` and `names` (an array, or
  null where the games keep no list: `TACTICAL`, `MENUSCREENS`; `EVENT_NAMES`
  is an empty array — the games list no event).

`UDIcarusLanguage` builds its `UDIcarusSetKey`s from `setKeys` in order:
`name`; `kind` the character (0 for null); `table`, `defaultValue`, `files`
(nil for null); `summary` = `description`; `section`; `games` the
`UDIcarusGame` mask (`sp` → SinglePlayer, `mp` → Multiplayer); `valueNames`
= the table's `names` when `kind` is `t` and the table has a names array
(an empty array stays empty), else nil. The data is compiled into the
library, since a library has no resource bundle of its own on both
platforms: `Scripts/gen-icarus-tables.py` writes `UDIcarusTables.inc`'s rows
(`UDIcarusSetKeyTable` in the data's order, `UDIcarusValueTables` without
the tables the games keep no list of), included by `UDIcarusLanguage.m`;
rerun it after editing the JSON. Covered by `UDIcarusTextTests`
(`testTheKeysAreTheGames` and others): more than 250 keys; `SET_BEHAVIOR_STATE` kind `t`, table
`BSTATE_STRINGS`, both games, `BS_CINEMATIC` and `BS_FLEE` among its names;
`SET_ORIGIN` kind `v`, default `0.0 0.0 0.0`; `SET_SPAWNSCRIPT` files
`scripts/*.txt`, `SET_USESCRIPT` likewise; `SET_UNDYING`'s names exactly
`true`, `false`; `SET_NAVGOAL` known.

How the games treat `set ( KEY , VALUE )` (what `UDIcarusText`'s warnings
model):
- KEY is looked up in the game's key list with case ignored. A KEY the game
  does not list — including a `SET_…` name declared for the editor but handled
  by neither game (`games` empty) — sets the script variable of that name.
- VALUE of a `t` key is looked up in its table with case ignored; a name not
  in it does nothing useful. `BOOL_TYPES`: `true` (case ignored) switches the
  key on, any other value off. `LEAN_TYPES`: `right`, `left`, anything else
  stops leaning. `FORCE_LEVELS` and `SABER_STYLES` are read as numbers, so no
  name check applies.
- `get ( TYPE , KEY )` reads a key's value or a variable.

The name lists (`valueTables`): `BOOL_TYPES`, `BSTATE_STRINGS` (both games'
behaviour states), `ANIM_NAMES` (both games' animations, 1544),
`TEAM_NAMES`, `WEAPON_NAMES` (both games' weapons and `drop`),
`ITEM_NAMES`, `EVENT_NAMES`, `MUSIC_STATES`, `HIT_LOCATIONS`, `OBJECTIVES`,
`MISSIONFAILED`, `STATUSTEXT`, `SABER_COLORS`, `SABER_STYLES`,
`LEAN_TYPES`, `FORCE_LEVELS`, `TACTICAL`, `MENUSCREENS`.

The words of `UDIcarusLanguage`'s `wordsOfArgument:ofCommand:` (affect's
FLUSH/INSERT, declare's and get's FLOAT/VECTOR/STRING, tag's ORIGIN/ANGLES,
camera's commands, sound's channels, play's `PLAY_ROFF`) are in
`UDIcarusLanguage.m` with their summaries. The compiler does
not check sound channels or play's first string.
