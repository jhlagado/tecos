# The program file, NAME.TBG, version 3

Version 3 of `NAME.TBG` describes a program's source: every statement, the
name each operand used, the private names, and, when asked for, every comment.
With the program's image, the COM, it gives back the source in one house style,
the names as they were spelt and the comments as they were written. Written back, that source
assembles to the same image, and gives the same file. It replaces format 2,
which held only the globals.

The file is read in parts, never whole. Each section starts on a record and
the header says where, so a reader goes straight to the part it needs with a
random read. TBUG reads the header, the names it needs and the records of the
lines it shows; TEA reads the whole file once, when it imports.

TAS writes the comments only when asked, with `/C` on the command line
(`TAS NAME /C`, `TAS NAME OUT.COM /C`): on the board each sector written costs
about 0.18 s, and comments are most of a commented source.

The reference writer and reader are the host model in TEA,
`model/tbg3.mjs`; `test/tbg3.mjs` checks it on TAS's, TEA's and TBUG's
sources and on one written to try everything else.

## The house style

The file keeps none of the layout the source was written in. Written back,
every program comes out in one style, TAS's own:

- An instruction two blanks in, in small letters, its registers too, one
  blank before its operands; no blanks among them but one either side of a
  `%` remainder and between two words. Instructions as the disassembler
  writes them: `sub b`, not `sub a,b`; `(ix+0)`, not `(ix)`; `rst 56`; a
  displacement in signed decimal.
- A directive two blanks in, in capitals, one blank before its operands.
  `LOW` and `HIGH` in capitals.
- A label alone on its line at column 0, with its colon; but a label of a
  `DB`, `DW`, `DS`, `CSTR`, `PSTR` or `ISTR` shares the line, the directive
  at column 10 and its operands at 16.
- An equate's name at column 0 without a colon, `EQU` at 10 and the value at
  16.
- A trailing comment's `;` at column 17, or at 20 when the code is 16 to 18
  characters; on an equate or a label's data, at 24; past any of those, two
  blanks after the code.
- A comment line at column 0; or, where it goes on a trailing comment, under
  that comment's `;`.
- `%INCLUDE` at column 0, in capitals; a `%IF`, `%ELSE` or `%ENDIF` line
  at column 0, the rest of it as written.
- Hex with `$` and capital digits, binary with `%`: two hex digits or eight
  binary for a byte, four or sixteen for a word or a jump's target; in a
  directive, two or eight, or four or sixteen when written wide or over
  255. Decimal without zeros before. A character with `\` only for what has
  no character of its own.
- One statement a line: a line with several, separated by `\`, is written
  as several lines.
- One blank line where there were several; a line of blanks is blank.
- Lines end in LF, the last one too. No tabs, no blanks at a line's end.

What the file keeps of how the source was written:

- Each name's spelling, its small and capital letters, at its definition
  and at each use.
- Each comment's text, from after its `;` to the end of the line, less
  blanks at its end; and whether a comment line went on the trailing
  comment before it.
- Where the blank lines were.
- Of each number, its kind, decimal, hex, binary or a character, and
  whether a minus was written before it; of a number in an equate or other
  directive, whether it was written wide; of a number added to a name,
  whether it was hex.
- The lines of a branch not assembled, as they were, less blanks at their
  end.
- The path each `%INCLUDE` gave.

## Conventions

- The file is whole 128-byte CP/M records. Words are little-endian.
- A *place* is a byte offset within its section, in three bytes.
- A *count* is one byte, or 255 and a word holding it.
- A *text* is a count and that many characters.
- A section starts on a record. Bytes after a section's length, to the next
  record, are zero.

## Header: the last record

| Offset | Bytes | Field |
| ---: | ---: | --- |
| 0 | 4 | `TDBG` |
| 4 | 1 | Version, 3 |
| 5 | 1 | Flags, below |
| 6 | 2 | The image's first address |
| 8 | 2 | The image's end, exclusive; 0 for an image that ends at 10000h |
| 10 | 2 | Sum of the image's bytes, modulo 65,536 |
| 12 | 1 | Number of sections |
| 13 | 3 | Zeros |
| 16 | 8 each | The sections, as below, then zeros to the end of the record |

| Flag bit | Meaning |
| ---: | --- |
| 0 | Comments are included |

A section entry:

| Offset | Bytes | Field |
| ---: | ---: | --- |
| 0 | 1 | Kind |
| 1 | 1 | Zero |
| 2 | 2 | The record it starts in, counted from 0 |
| 4 | 4 | Its length in bytes |

The image, sum and end mean what they mean in format 2. A reader sums the image
it holds and refuses a file whose sum differs.

| Kind | Section | Holds |
| ---: | --- | --- |
| 1 | Names | The globals, by number |
| 2 | Values | The globals' numbers, sorted by value |
| 3 | Privates | The private names, scope by scope |
| 4 | Statements | A record a statement, and for comments, in source order |
| 5 | Index | From address to statement |

A reader skips a section of a kind it does not know, so sections can be added
without a new version. The sections may come in any order; TAS writes the
statements from record 0 as it reads the source, then the privates and the
index from its work file, then the names and values from memory, then the
header.

## Names

Sixteen bytes a global, globals numbered from 0 in the order TAS first meets
their names: a label or an equate's name first, then each name its operands
use, from the left.

| Offset | Bytes | Field |
| ---: | ---: | --- |
| 0 | 8 | The name in capitals, padded with zeros |
| 8 | 2 | Its value |
| 10 | 1 | Flags, below |
| 11 | 1 | Its case as first written: bit *n* set when character *n*, from 0, is a small letter |
| 12 | 4 | Zeros |

| Flag bit | Meaning |
| ---: | --- |
| 0 | A label; clear for an equate |
| 1 | A data label: a global label whose next statement to place bytes is not an instruction |
| 2 | A negative equate: the value is less 65,536 |
| 3 | Defined, always set |

A statement places bytes when it is a `DB` with a value or a string not
empty, a `DW`, a `CSTR` or `PSTR`, an `ISTR` not empty, or a `DS` of more
than 0. `ALIGN` and `ORG` place none. As TAS keeps them, at most eight labels
wait for that statement; any after the eighth are not data.

Global number *n* is at byte 16*n* of the section, record *n*/8, so a reader
fetches a name with one random read.

## Values

Four bytes a global: its value, then its number, whose bit 15 is set for a
label and bit 14 for a data label, the flags the name has. Sorted by value as
an unsigned word, equal values by number. TBUG searches this to name an
address, then reads the name; it lists the labels in value order from this
section alone.

## Privates

The private names, sixteen bytes each, laid out as names are, without the
leading `.`. A scope's privates are together, numbered from 0 in the order the
scope first names them, and the scopes follow one another in source order. A
scope starts at each global label; names before the first global label are a
scope too. The record of a global label holds where its scope's privates
start, so a private's number in its scope finds it.

## Statements

A record a statement, in source order; a record where each file starts and
ends; and, with comments, a record for each comment line, trailing comment,
blank line and line kept as it was. The records follow the house style's
lines: a line with several statements, separated by `\`, has a record for
each, and a label beside anything but data has a record of its own, kind
11, before the statement's.

| Bytes | Field |
| --- | --- |
| 1 | The record's length, this byte included; 0 means a word follows holding the length, the three bytes included |
| 1 | Kind, bits 0-4; bit 5 set when the record defines a name, a label or an equate; bits 6 and 7 zero |
| count | The bytes the statement places in the image; 0 for the kinds that place none |
| reference | Only when the record defines a name |
| 2 | Only when that name is a global label: where its scope's privates start |
| ... | By kind: fields to the end of the record, or the kind's own bytes |

| Kind | Record | Then |
| ---: | --- | --- |
| 0 | An instruction | A field for each operand value but a number displacement, by its offset in the instruction |
| 1 | `DB` | A field for each item, by offset; a string is one field |
| 2 | `DW` | A field for each item, by offset |
| 3, 4, 5 | `CSTR`, `PSTR`, `ISTR` | Nothing: the text is the image's bytes |
| 6 | `DS` | Its count and fill, as operands 0 and 1 |
| 7 | `ALIGN` | Its boundary, as operand 0 |
| 8 | `ORG` | Its address, as operand 0 |
| 9 | `END` | Nothing |
| 10 | `EQU` | Its value, as operand 0 |
| 11 | A label on its own line | Nothing |
| 12 | A file starts: the source first, then each `%INCLUDE` | A byte, the file's number from 0 in the order read; its name, a text; the path the `%INCLUDE` gave, a text, empty without comments and for the source |
| 13 | A file ends | A byte, the file's number |
| 14 | A comment line | A byte, 1 when it goes on the trailing comment before it, else 0; its text after the `;` |
| 15 | The trailing comment of the line just before | Its text after the `;` |
| 16 | A blank line | Nothing |
| 17 | A line kept | Its text: a `%IF`, `%ELSE` or `%ENDIF` line, from its `%`, or a line of a branch not assembled, as it was |
| 18 | More of the text before | A text: a text over 240 characters goes on in records of this kind |

Kinds 14 to 18 come only with comments. The comments before a statement, and
those before an `%INCLUDE` line or at a file's end, come just before its
record; a trailing comment comes just after the line's last statement. A
comment line goes on the trailing comment before it when the line before had
one, or was such a comment line, and its `;` was right of where the code of
the line with the trailing comment started; any other comment line goes at
column 0.

Every record holds its length and its bytes in the image, so a reader can step
over a record of a kind it does not know and still keep the address. A
statement's address is the image's first address plus the bytes of the records
before it.

### References

A word: bits 0-13 the global's number, or with bit 15 set the private's number
in its scope. With bit 14 set a byte of case follows, as in a name record, when
this use spells the name otherwise than the name record does.

### Fields

| Bytes | Field |
| --- | --- |
| 1 | The field's offset in the statement's bytes; for operands of a directive, the operand's number |
| 1 | Form, bits 0-3; the field's kind, bits 4-6; bit 7, for forms 2 to 4, the constant was written in hex |
| ... | By form, below |

| Field kind | Meaning |
| ---: | --- |
| 0 | An operand of a directive: its number's value is held, not in the image |
| 1 | A word |
| 2 | A relative jump's offset: its value is the target |
| 3 | A byte |
| 4 | An index displacement, signed |

| Form | Written as | Then |
| ---: | --- | --- |
| 0 | A number | A byte of how it was written; for field kind 0, a word of its value |
| 1 | A name | A reference |
| 2 | A name and a constant, `NAME+n` or `NAME-n` | A reference and the constant, a signed word, not 0 |
| 3 | `LOW(` a name, or a name and a constant `)` | As 2, the constant perhaps 0 |
| 4 | `HIGH(` ... `)` | As 3 |
| 5 | An expression of numbers alone | Its text, in the house style |
| 6 | Any other expression | Its text, in the house style |
| 7 | A string, in a `DB` | Its length; the characters are the image's bytes |

The form is found from the operand's tokens, blanks aside: a number, perhaps
after a minus; a name; a name, `+` or `-`, and a number; `LOW` or `HIGH`, a
bracket, one of those two, a bracket; otherwise form 6 if a name is in it,
else 5. A name and `+0` is form 1. A reader that meets a form it does not
know skips the rest of the record.

A number's byte: bits 0-1 its kind, decimal 0, hex 1, binary 2, a character
3; bit 4, a minus before it; bit 5, in field kind 0, it was written wide:
with more than two hex digits or eight binary. A number's value is the
field's, from the image, and with a minus it is that value less 65,536, or
256 for a byte, unless it is 0. A byte field over 255 gives back its low
byte, as the image holds it.

## Index

Sixteen bytes an entry: one at the first statement, then one at the next
statement after every 32 statements, or sooner once 512 bytes of records
have passed. Addresses never decrease through a source, so
the entries are sorted by address.

| Offset | Bytes | Field |
| ---: | ---: | --- |
| 0 | 2 | The statement's address |
| 2 | 3 | The place of the first record of its line: the first of the comments before it, or its own |
| 5 | 2 | Where the current scope's privates start |
| 7 | 2 | The statement's number, from 0 |
| 9 | 1 | The number of the file being read |
| 10 | 6 | Zeros |

To show the source at an address, a reader searches the index for the last
entry at or before it, then reads records from that place, counting
addresses.

## Sizes

Measured with the model, in bytes:

| | TAS | TEA | TBUG |
| --- | ---: | ---: | ---: |
| Source | 249,930 | 120,437 | 133,761 |
| The file, with comments | 210,688 | 99,456 | 126,720 |
| The file, without comments | 56,704 | 63,488 | 49,408 |
| Lines the house style changes | 0 | 803 | 137 |

Reading it on Tecos, measured in the emulator, whose SD card is driven bit by
bit as on the board: a record in a sector not cached costs about 58 ms, one
in a cached sector 3.7 ms. A 4-line TBUG screen reads about 13 records; the
first costs under half a second, and each step after it about 64 ms.
