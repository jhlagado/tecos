# TAS's language

`TAS` assembles Z80 source for CP/M in one pass: the documented Z80
instructions, a few directives, conditional source and included files. This
page is the whole language.

## Command line

```
A>TAS NAME            NAME.ASM to NAME.COM and NAME.TBG
A>TAS NAME OUT.TYP    NAME.ASM to OUT.TYP and NAME.TBG
```

A type of `SVC` makes a service for TEC-OS. An explicit `HEX` output writes
Intel HEX; other types except `COM` and `SVC` make a flat image. A source of
type `DBG`, or an output of type `DBG` or of a type
starting with `$`, is refused with the usage line, since the debug file or a work
file would take its place. The debug file goes on the source's drive under the source's name.
Output and debug file are built under work names, `NAME.$$$` and `NAME.$$D`, and
renamed at the end. HEX conversion also uses `NAME.$$H`, after the complete
image and its forward references have been settled. Apart from the known limits below, a failed build leaves
earlier outputs in place and no work file, and ends with FF00h by BDOS function
108, so an `&` piece of a chained line is skipped. A read-only output or debug
file is refused with `read-only`, and earlier files stay. With `THOR.SES` in
the area, a failure writes its printed line to `THOR.ERR`, one record, and a
good build deletes that file. A read-only `THOR.ERR` stays as it is. With no
`THOR.SES`, `THOR.ERR` is not touched.

Known limits, kept in release 1:

- An output named `THOR.ERR` is not kept by a failed build when `THOR.SES`
  is present: the failure's record replaces it. Name outputs otherwise.
- A work file left as `NAME.$$$`, `NAME.$$D` or `NAME.$$H` and marked read-only stops
  the build at the BDOS's `File R/O` message; a key then warm boots to the
  CCP, not FF00h, and a `NAME.$$D` can be left behind. Remove the read-only
  mark or the files and build again.
- On a full disk the record can't be written, and `THOR.ERR` can be left
  empty. With a full directory no `THOR.ERR` is made and the record is lost.
  Either way the build still ends with FF00h.

An error names the file, the line and the column, in `TAS`'s own words, as
`T.ASM:2:5: undefined symbol FFH`.

## Lines

A line ends at a line feed, with or without a CR before it. A CR with no line
feed after it is refused, except inside a comment. A `^Z` ends the file. A
comment runs from a `;` outside quotes to the line's end.

A line holds one statement, or several with a `\` between them (below):

- `NAME:`, a label, alone or before an instruction or directive. A colon
  makes a label whatever the name spells, so `LD:` is one.
- `NAME EQU value` or `NAME: EQU value`, an equate. Its value must be known
  where it stands: `X EQU Y` before `Y` is defined is refused as `must be
  known here`.
- An instruction or a directive, with no label.
- A `%` word at the line's start: conditional source or an include (below).

Instructions, directives, `%` words and names are taken in any case: `Loop` and
`LOOP` are one name.

## Names

A name starts with a letter or `_` and goes on in letters, digits and `_`, to 8
characters; a ninth is refused as `name too long`. A name is defined once; a
second definition is refused as `symbol already defined`.

A name that starts with `.`, as `.next`, is private to the scope of the global
label before it. Each global label closes the scope before it and opens its
own; an equate leaves it open. A private name used in a scope and not defined
by the next global label is refused there, as `private label not defined
before this global label`.
A private name, defined or used, before the first global label is refused as
`private label before any global label`.

A label may be used before its line. Anything still undefined at the root
file's end is refused at its first use, the earliest first.

## Values

| Form | Example | Value |
| --- | --- | --- |
| Decimal | `12` | 12 |
| Hexadecimal | `$1F`, `0FFh` | A trailing `H` needs a leading digit: `FFh` is a name |
| Binary | `%101`, `101b` | 5 |
| Character | `'A'` | 65, with the escapes below |
| The location | `$` | The address of the item being assembled: in `DB $,$` each item has its own |
| A name | `LOOP` | A label's address or an equate's value |
| A byte of a value | `LOW(X)`, `HIGH(X)` | Its low or high byte |

A number is the whole run of name characters after its first digit, and its
last letter picks the base, so `12AB` is refused. A number over 16 bits is
refused as `invalid number`. An apostrophe straight after a name character is
punctuation, as in `AF'`, not a character.

Operators, from the loosest binding to the tightest; equal levels group to the
left, and brackets group as usual:

| Level | Operators |
| --- | --- |
| 1 | `\|` or |
| 2 | `^` exclusive or |
| 3 | `&` and |
| 4 | `<<`, `>>` shifts |
| 5 | `+`, `-` |
| 6 | `*`, `/`, `%` remainder |
| Prefix | `-` negation, `~` complement, `+` |

So `1|2^3&4<<1+1*2` is 3. A `%` straight before `0` or `1` after a value starts
a binary number, so `5%1` is refused: write `5 % 1`.

A value is worked in 24 bits, signed. A result must lie in -32768 to 65535, and
an operation that leaves the 24 bits is refused as `value out of range`: a
product too large, a shift by more than 23 or one that changes the sign.
Division by zero is refused. An expression may nest as deep as the stack
holds, and no deeper.

An expression may hold one name not yet defined, with a constant from -128 to
127 added: `JP Q+5` before `Q` is taken, and `Q+200` and `Q-R` with both
undefined are refused.

An instruction's byte operand is 0 to 255, so `LD A,-1` is refused; write
`LD A,255`. `DB` takes the low byte of any value in range, so `DB -1` is FFh.

## Instructions

The documented Z80 instructions, in Zilog's operand syntax: `LD A,(IX+5)`,
`EX AF,AF'`, `IN A,($10)`, `JP (HL)`. `ADD`, `ADC` and `SBC` name `A` as their
first operand; `SUB`, `AND`, `XOR`, `OR` and `CP` may name it or not.

| Refused | Use instead |
| --- | --- |
| `IN A,n`, `OUT n,A` | `IN A,(n)`, `OUT (n),A` |
| `LD BC,DE`, `LD HL,DE` and the like | Two 8-bit loads |
| Undocumented instructions: `SLL`, `IN (C)`, `OUT (C),0`, `IXH` and its kind | The documented forms, or the bytes in `DB` |
| A register in brackets no instruction takes: `(A)`, `(NC)` and the like | The form the instruction has |
| `JP (IX+0)`, `JP (IY+0)` | `JP (IX)`, `JP (IY)` |

In a driver, any address arithmetic the relocation can't follow is refused:
`LABEL*2` and `LABEL/256` assemble in a `.COM` and are refused in a `.SVC`.

## Directives

| Directive | Does |
| --- | --- |
| `ORG value` | Before any byte, sets the address the image starts at; there may be several. After a byte, moves forward only, the gap filled with zeros; one below the cursor, even over bytes only reserved by `DS`, is refused as `ORG goes backward` |
| `DB item,...` | Bytes: values and strings |
| `DW value,...` | Words, low byte first; no strings |
| `DS count` | A gap of `count` zeros |
| `DS count,fill` | `count` bytes of `fill` |
| `ALIGN n` | Zeros up to the next multiple of `n`, which must be positive |
| `CSTR "text"` | The text and a zero |
| `PSTR "text"` | A count byte, then the text |
| `ISTR "text"` | The text, bit 7 set on its last byte |
| `NAME EQU value` | An equate, as above |
| `END` | Compatibility no-op: emits no bytes and continues assembly, including the current include file. Takes no operand; comments and chained statements are allowed |
| `INCBIN` | Refused |

A string is in double quotes. Its escapes, which a character takes too, are
`\0`, `\n`, `\r`, `\t`, `\'`, `\"`, `\\` and `\xHH`, two hex digits; any other is
refused as `invalid string or character`.

A `.COM` must start at 0100h: an image that starts elsewhere is refused as
`COM output selected. COM must start at 0100H.`
With no input, TAS prints `usage: TAS INPUT.ASM [OUTPUT.TYP]`.
Without a second filename, TAS selects COM even when the source name ends in
`.ASM`. An explicit BIN output, such as `TAS SNAKE9.ASM SNAKE9.BIN`, permits
a flat image to start where its first `ORG` puts it. No image may pass the top
of memory.

### Intel HEX output

`TAS NAME OUT.HEX` writes uppercase Intel HEX data records (type 00), at most
sixteen data bytes per record, with 16-bit addresses and correct checksums,
CR/LF line ends and one final `:00000001FF` EOF record (type 01). CP/M pads
the last file record with `^Z`. An empty or entirely reserved image has only
EOF. There are no extended-address or entry records: TAS accepts bare `END`
only, not `END entry`, and a data origin does not invent an execution entry
address.

The usual origin rules apply, including several ORGs before any bytes and
forward-only ORG after bytes or reservations. In HEX, a forward ORG, `DS count`
without a fill and implicit `ALIGN n` padding leave addresses absent from the
data records. `DS count,fill`, including an explicit zero fill, remains data.
ALIGN has only its existing boundary operand; it does not accept a fill.
Raw COM/BIN and service output keep their existing zero-filled image rules.
The debug file retains that logical image's addresses, reserved spans and sum;
its checksum is not a checksum of the ASCII HEX file.

HEX uses the ordinary sliding image and fixup machinery, so a reference can
be patched after its raw record has slid to disk. Sparse gaps still consume
logical image space and raw work-file records. Each nonempty gap additionally
needs a six-byte heap descriptor for HEX; it is not a large-address format.
Existing arena and 16-bit overflow refusals still apply.

## Conditional source and includes

A `%` word stands at a line's start, alone on its line:

- `%INCLUDE "NAME.ASM"` reads the file there, at any line start, under a body
  `%IF` as well. Any directory in the name is ignored.
- `%IF value`, true when not zero, takes any known expression, an `EQU` or a
  label, with an optional `==` between two expressions. There is no `>`:
  `%IF N` says what `%IF N > 0` would for a count.
- `%ELSE` and `%ENDIF`, which balance per file. Conditions nest 16 deep; the
  17th is refused.

In a branch not taken:

- `%INCLUDE` is passed over, so that `%IF` can choose between two includes,
  after code too and with a bad name. A well-formed `%INCLUDE` there may be
  followed by `%ELSE` and code.
- Nested conditions are counted, to 255 deep with the 256th refused, and not
  read, so a bad expression, anything after a nested `%IF`, `%ELSE` or `%ENDIF`,
  and a second nested `%ELSE` all pass.
- A bare CR doesn't end a line: a `%ELSE` or `%ENDIF` after one is passed over
  with that line, so `%IF 0`, ` DB 1`, a CR, `%ELSE`, ` DB 3`, `%ENDIF` is taken
  and gives no bytes.
- A `^Z` first on a line ends the file, so `unbalanced %IF`: put nothing after
  the `^Z` until its `%ENDIF`.

A `%` word ends at the first character that can't be in a name, so `%IF(1)`,
`%IF-1`, `%IF$FF`, `%IF%1` and `%INCLUDE"B.ASM"` are taken, in a branch not taken
too.

| Refused | Use instead |
| --- | --- |
| `%DEFINE`, and a name over 8 characters in `%IF` | `EQU`, and a name of 8 |
| `%LINE`, in a branch not taken too | Nothing |
| An unknown `%` word, in a branch not taken too, so a misspelt `%ELSE` is an error | The word spelt right |
| A space after the `%`, as in `% ELSE` | `%ELSE` |

## Several statements on a line

A backslash separates statements on one line:

```
  ld a,1 \ inc b \ ret          ; three statements
LOOP:
  djnz LOOP \ ret               ; a label stands alone, or begins the line
```

- After a statement, a `\` starts the next one. `ret \ nop` is two statements:
  an instruction with no operand stops at a `\` as at the line's end.
- Inside quotes `\` is still an escape, so `ld a,'\\' \ nop` is two
  statements. In a comment it does nothing. A colon keeps its one meaning, a
  label's end.
- The first statement is anything a line may hold: a label and its operation,
  an `EQU`, `LABEL: EQU`, an instruction or a directive. Each later one is an
  instruction or a directive, `ORG`, `DS` and `ALIGN` included.
- Refused after a `\`: a label, an equate or a symbol, as `unknown instruction
  or directive`; a `%` word, a `.name` or nothing, as `expected a label,
  instruction or directive`. Nothing counts as a statement, so a `\` first on
  a line, `\\`, `\ \` and a trailing `\` are refused the same way.
- A `%` line holds one directive, with no `\` after it. `%IF 1 \ nop` is
  refused as `unexpected text`, at the value's column (1:5).
- An error names the line, and the column of the failing place in that
  statement.
- Labels on their own lines, at most three statements a line and a comment
  ending each are the recommended style, not rules. `TAS` accepts either
  layout; no checker enforces the style, and the compact checker doesn't
  apply to a source written in it.

## Limits

| Limit | Value |
| --- | --- |
| A name | 8 characters |
| Image | To the top of memory: 65,279 bytes from `0100h` |
| Symbols and pending references | about 2,750 symbols alone on the full TPA |
| Includes | 9 files deep: the root and eight |
| Source files | 255 in a build; the 256th is refused as `includes too deep` |
| A file | Any size; over 65,535 bytes is taken |
| Lines | 65,535 in a file; past that the debug file's line numbers wrap |
| Conditions | 16 deep where read; 255 in a branch not taken |
| A line's code, before its comment | 128 characters, blanks counted: those before the comment, trailing ones and a line of blanks only. The 129th is refused as `line too long` at column 129. A line in a branch not taken, a `%INCLUDE` line, a false `%IF` and an active `%ELSE` aren't measured. A line much longer than 128 can be cut by the source window first and gives the error of its cut text instead; either way it is refused. A comment may be any length |

Symbols come down from the top of the TPA and the image goes up from the code.
When they meet, the image's old records go to the work file and the last 4K stays
in memory, so only symbols and pending references can fill the arena: the refusal
is `out of memory` at the line that met it. A forward reference waits in 11 bytes
until its label is defined, so a source costs less the more of its callees come
first. A large `DS` or `ORG` gap takes arena in the same way as bytes. A driver
stays wholly in memory, and fills the arena with an error of the same words.

## Drivers

A `.SVC` is the image for page 0, its relocation gaps and its dependencies, as
TEC-OS's `docs/drivers.md` describes. `TAS` fills in the header from `INIT`,
`REMOVE` and `DEPS`.

**Dependencies.** A driver with dependencies ends with a label `DEPS`, and what
lies after that label is the dependency list: whole 9-byte entries in `DB`. They
are not part of the image, and their bytes are not relocated. No `DEPS` label
means no dependencies.

**Widths and other variants.** There is no command-line definition. A short root
file sets the values and includes the driver, one root for each build:

```
; R40.ASM
COLS     EQU 40
%INCLUDE "PICO.ASM"
```

```
A>TAS R40 PICO40.SVC
```

`%IF COLS == 40` chooses in the driver.
