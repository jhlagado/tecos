# The debug file, format version 2

Provisional, 31 October 2026. This is the contract between the writer in
`TAS.COM` and the readers of the file. A reader decodes a whole file from this
document alone. `TDB` reads version 1 ([format-1.md](format-1.md)) until its
own stage, which may still change this format; the writer follows if it does.
It is fixed when `TDB` has read it.

`TAS` writes one file, `NAME.DBG`, beside its output. It is a CP/M file of whole
128-byte records: a stream of entries in source order, the global symbols sorted
by value from a record boundary, and a header in the last record. Multi-byte
values are little-endian.

Against version 1 the operand hints and comment pointers are gone. A source map
takes their place, so a reader takes comments and line text from the source
itself, and names an operand by its value.

## Header: the last record

| Offset | Bytes | Field |
| ---: | ---: | --- |
| 0 | 4 | `TDBG` |
| 4 | 1 | Version, 2 |
| 5 | 1 | Flags, 0 |
| 6 | 2 | The image's first address |
| 8 | 2 | The image's end, exclusive |
| 10 | 2 | Sum of the image's bytes, modulo 65,536 |
| 12 | 2 | The record the sorted globals start in, counted from 0 |
| 14 | 2 | Number of globals |
| 16 | 112 | Zeros |

The image is the output from its first address to its end, reserved bytes
included, with no driver header or relocation data removed: for a `.DRV` it is
the 0100h image, before any byte is relocated. A reader sums the image it holds
and refuses a file whose sum differs.

## The stream

The stream starts at offset 0 and runs to its end entry. It keeps two values,
the address and the line, both 0 at the start, and a current part.

### Statements

A **statement** is a run of emitted bytes at consecutive addresses from one
source line. A line that emits nothing has none: a label alone, an `EQU`, `ORG`,
a `DS` that only reserves. A line in an inactive `%IF` branch has none.

A byte `b` other than 00h is a statement. Its high nibble `a` and low nibble `l`
say where it is:

| Nibble | Meaning |
| --- | --- |
| `a` 1 to 15 | Add `a` to the address |
| `a` 0 | The next two bytes are the address |
| `l` 1 to 15 | Add `l` to the line |
| `l` 0 | The next two bytes are the line, after the address if that follows too |

When `a` and `l` are both 0 the byte is 00h, so that case is the tagged entry
below with tag 01h. Lines count from 1. A statement's bytes end where the next
statement starts, or at the next gap in the image.

### Tagged entries: 00h, then a tag

| Tag | Then | Meaning |
| ---: | --- | --- |
| 01h | address (2), line (2) | A statement at this address and line in the current part |
| 10h | part (1), address (2), line (2) | A statement that starts a run in this part. Written whenever the part changes, the first statement included |
| 20h + k | address (2) | A region of kind `k` starts here |
| 30h | count (2), then that many symbol records | The private symbols of one scope |
| 50h | count (1), then that many 11-byte names | The parts |
| 60h | part (1), length (3) | The part's length in bytes, up to its first `^Z` |
| FFh | nothing | The stream ends |

**Regions.** From a region's address, bytes are of kind `k` until the next
region or the end of the image. Bytes before the first region are kind 1.

| `k` | Kind |
| ---: | --- |
| 0 | code |
| 1 | bytes: `DB` items, `DS` with a fill, `ALIGN` padding |
| 2 | words: `DW` items |
| 3 | text: the strings of `DB`, `CSTR`, `PSTR` and `ISTR` with their terminators and length bytes |

A region starts wherever a byte's kind differs from the byte before it, or its
address does not follow it. It may start inside a statement.

**Private symbols.** The labels of one scope, written when the scope closes: at
the next global label, and for the last scope at the end of the source. The
scope's owner is the global label with the greatest value not above the group's
lowest.

**Parts.** 8 bytes of name and 3 of type, space-padded, in the order the source
files were first opened, part 0 the root. Written once, after the last statement.

**Part lengths.** Written as each source file ends. A reader that finds a file
of another length treats that part's lines as stale.

**End.** Zeros pad the stream to a record boundary and the globals start there.
Zeros pad them to a record boundary, and the header record follows.

## Symbol records

Eight bytes: six of packed name, then the value.

| Byte 5 bit | Meaning |
| --- | --- |
| 7 | Private |
| 6 | Defined, always set |
| 5 | A negative equate: the value is less 65,536 |
| 4 | A label; clear for an equate or a `%DEFINE` |
| 3 | Zero |
| 2–0 | The name's high bits |

The name is three RADIX-40 words over ` ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_`,
in that order from 0: characters 1–3, 4–6, and 7–8 in the third word, each word
`c1 × 1600 + c2 × 40 + c3` and the third `c7 × 40 + c8` in 11 bits. The words
take bytes 0–1, 2–3 and 4–5 with the high bits of byte 5 as above. A shorter name
is padded with 0. A private's name has no leading `.`.

The globals are sorted by value. Equal values keep no particular order. Names
over 8 characters can't reach the file: they are valid in `%DEFINE` and `%IF`
only.

## What a reader does

A reader passes over the stream once at load. It keeps the regions and the
private groups, and from the statements any index it wants: the address of a
line, the line of an address. For a listing it reads the part's file and counts
lines. A comment comes from the same line of source. Files that have changed
show in the part lengths.

## Sizes

A statement is 1 byte in the common case, 3 or 5 otherwise, and 6 when its part
changes. A global is 8 bytes. A private group adds 4 for all its symbols. A region
is 4 bytes.
