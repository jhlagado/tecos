# The program file, NAME.TBG, version 3

Version 3 of `NAME.TBG` describes a program's source completely: every
statement, the name each operand used, the private names, how each number was
written, where lines were laid out, every comment, and the files the source
was read from. With the program's image, the COM, it gives back every source
file exactly, and it is what a PRN listing shows, as records instead of text.
It replaces format 2, described in [format.md](format.md), which holds only
the globals.

The file is read in parts, never whole. Each section starts on a record and
the header says where, so a reader goes straight to the part it needs with a
random read. TBUG reads the header and the names it needs, and the statements
and comments of the lines it shows; TEA reads the whole file once, when it
imports.

The reference writer and reader are the host model in TEA,
`model/tbg3.mjs`, with `test/tbg3.mjs` checking it on TAS's, TEA's and TBUG's
sources.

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
| 5 | 1 | Flags: bit 0, instructions are written in small letters; bit 1, directives are |
| 6 | 2 | The image's first address |
| 8 | 2 | The image's end, exclusive; 0 for an image that ends at 10000h |
| 10 | 2 | Sum of the image's bytes, modulo 65,536 |
| 12 | 1 | Number of sections |
| 13 | 3 | Zeros |
| 16 | 8 each | The sections, as below, then zeros to the end of the record |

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
| 4 | Statements | A record a statement, in source order |
| 5 | Comments | The comments, in the same order |
| 6 | Files | The files read, in the order they were included |
| 7 | Index | From address to statement |

A reader skips a section of a kind it does not know, so sections can be added
without a new version. The sections may come in any order. TAS writes the
comments first, as it reads them, and the header last.

## Names

Sixteen bytes a global, globals numbered from 0 in the order the source first
names them, by use or by definition.

| Offset | Bytes | Field |
| ---: | ---: | --- |
| 0 | 8 | The name in capitals, padded with zeros |
| 8 | 2 | Its value |
| 10 | 1 | Flags, below |
| 11 | 3 | The place of the statement defining it; FFFFFFh for none |
| 14 | 1 | Its case: bit *n* set when character *n*, from 0, is a small letter, as first written |
| 15 | 1 | Zero |

| Flag bit | Meaning |
| ---: | --- |
| 0 | A label; clear for an equate |
| 1 | A data label, as in format 2 |
| 2 | A negative equate: the value is less 65,536 |
| 3 | Defined, always set |

Global number *n* is at byte 16*n* of the section, record *n*/8, so a reader
fetches a name with one random read.

## Values

Four bytes a global: its value, then its number. Sorted by value as an unsigned
word, equal values by number. TBUG searches this to name an address, then
reads the name.

## Privates

The private names, sixteen bytes each, laid out as names are, without the
leading `.`. A scope's privates are together, numbered from 0 in the order the
scope first names them, and the scopes follow one another in source order. A
scope starts at each global label; names before the first global label are a
scope too. The statement record of a global label holds where its scope's
privates start, so a private's number in its scope finds it.

## Statements

A record a statement, in source order, and a record where a file is included
and where one ends. A line with several statements, separated by `\`, has a
record for each.

| Bytes | Field |
| --- | --- |
| 1 | The record's length, this byte included; 0 means a word follows holding the length, the three bytes included |
| 1 | Kind, bits 0-3, and flags, below |
| count | The bytes the statement places in the image |
| 1 | Only with flag bit 7: more flags, below |
| 2 | Only with layout: the columns of the operation and of the first operand, FFh for none |
| text | Only with a whole line: the line as it was, comment included |
| reference | Only when the statement defines a name |
| 2 | Only when that name is a global label: where its scope's privates start |
| 1 | Only for kinds 12 and 13: the file's number in the Files section |
| fields | To the end of the record |

| Kind | Statement | Fields |
| ---: | --- | --- |
| 0 | An instruction | One for each operand value, by its offset in the instruction |
| 1 | `DB` | One for each item, by offset; a string is one field |
| 2 | `DW` | One for each item, by offset |
| 3, 4, 5 | `CSTR`, `PSTR`, `ISTR` | None: the text is the image's bytes |
| 6 | `DS` | Its count and fill, as operands 0 and 1 |
| 7 | `ALIGN` | Its boundary, as operand 0 |
| 8 | `ORG` | Its address, as operand 0 |
| 9 | `END` | None |
| 10 | `EQU` | Its value, as operand 0 |
| 11 | A label alone | None |
| 12 | `%INCLUDE`: the file starts | None |
| 13 | The file ends | None |

| Bit | Flag |
| ---: | --- |
| 4 | Defines a name: a label or an equate |
| 5 | Follows the one before on the same line, after `\` |
| 6 | Has comments: the next group in the Comments section is its |
| 7 | More flags follow |

| More-flags bit | Meaning |
| ---: | --- |
| 0 | Layout: the line is not laid out as below, and the record gives its columns |
| 1 | Whole line: the record holds the line as it was |

Every record holds its length and its bytes in the image, so a reader can step
over a record of a kind it does not know and still keep the address. The
statement's address is the image's first address plus the bytes of the records
before it.

### References

A word: bits 0-13 the global's number, or with bit 15 set the private's number
in its scope. With bit 14 set a byte of case follows, as in a name record, when
this use spells the name otherwise than its record does.

### Fields

| Bytes | Field |
| --- | --- |
| 1 | The field's offset in the statement's bytes; for operands of a directive, the operand's number |
| 1 | Form, bits 0-3; the field's kind, bits 4-6; bit 7, its text follows |
| ... | By form, below |
| text | Only with bit 7: the field as written, which a reader shows instead |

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
| 2 | A name and a constant, `NAME+n` or `NAME-n` | A reference and the constant, a signed word |
| 3 | `LOW(` a name, or a name and a constant `)` | As 2 |
| 4 | `HIGH(` ... `)` | As 2 |
| 5 | An expression of numbers alone | Its text |
| 6 | Any other expression | Its text |
| 7 | A string, in a `DB` | Its length; the characters are the image's bytes |

A reader that meets a form it does not know skips the rest of the record.

A number's byte: bits 0-2 how it is written, `$` hex 0, `h` hex 1, `%` binary
2, `b` binary 3, decimal 4, a character 5; bit 3, its letters are small; bit 4,
a minus before it; bits 5-7, the zeros written before its digits, where 7 means
a byte follows with the whole count of digits. A number's value is the field's,
from the image, and with a minus it is that value less 65,536, or 256 for a
byte, unless it is 0.

A writer may give any field its text, and must when the forms above would not
write it as it was. TAS gives the text when an operand is written otherwise
than plainly, such as with spaces, as `8*256+NAME`, or with a constant in
another base.

### Laying out a line

Without layout a line is written as: a label and `: `, or two spaces, then the
operation, a space and the operands separated by commas; an equate is written
`NAME EQU value`, a space each side of `EQU`. With layout the operation and the
first operand start at the record's columns. Statements after `\` are joined
with ` \ `. Instructions and directives are in capitals unless the header's
flags say small letters.

A writer may keep any line whole, and must when its records would not give it
back as it was: a tab, a mnemonic in mixed case, spaces where the layout has
none. The line's comment stays in the Comments section as well, for readers
that show comments.

## Comments

A group of items for each statement record that has the comments flag, in
the same order as the records. A group ends with item 0.

| Item | Meaning | Then |
| ---: | --- | --- |
| 0 | End of the group | Nothing |
| 1 | Blank lines before the statement | A byte, how many |
| 2 | A comment line before the statement | A byte of the column of its `;`, and its text after the `;` |
| 3 | The statement's trailing comment | As 2 |
| 4 | A line as it was | Its text: a comment line with a tab, a `%IF`, `%ELSE` or `%ENDIF` line, or a line of a branch not assembled |

Items 5 and up are a text each, which a reader that does not know them skips.
The records where a file is included and where it ends carry the comments
before the `%INCLUDE` line and those at the end of the file.

## Files

An entry for each time a file is read, the root first, in the order they are
included.

| Bytes | Field |
| --- | --- |
| 1 | The entry's length, this byte included |
| 1 | Flags: bit 0, lines end in CR LF; bit 1, the file does not end with a line ending |
| 1 | The entry of the file that includes it; FFh for the root |
| 3 | The place of the record where it starts; 0 for the root |
| 3 | The place of the record where it ends |
| text | The file's name |
| text | The `%INCLUDE` line as written; empty for the root |

## Index

Sixteen bytes an entry: one at the first statement, and one at the next
statement that starts a line after every 32 statements. Addresses never
decrease through a source, so the entries are sorted by address.

| Offset | Bytes | Field |
| ---: | ---: | --- |
| 0 | 2 | The statement's address |
| 2 | 3 | The place of its record |
| 5 | 3 | The place of the next group in the Comments section |
| 8 | 2 | Where the current scope's privates start |
| 10 | 2 | The statement's number, from 0 |
| 12 | 1 | The file entry being read |
| 13 | 3 | Zeros |

To show the source at an address, a reader searches the index for the last
entry at or before it, then reads statement records from that place, counting
addresses, and takes each one's comment group from the comments place as it
goes.

## Sizes

Measured with the model, in bytes:

| | TAS | TEA | TBUG |
| --- | ---: | ---: | ---: |
| Source | 249,930 | 120,437 | 133,761 |
| Comments | 143,875 | 34,369 | 73,072 |
| Statements | 37,964 | 42,402 | 31,386 |
| Privates | 4,992 | 7,632 | 4,624 |
| Index | 3,104 | 3,616 | 2,368 |
| Files | 852 | 640 | 1,084 |
| Names | 9,360 | 8,768 | 9,712 |
| Values | 2,340 | 2,192 | 2,428 |
| The file, in whole records | 203,136 | 100,224 | 125,184 |
