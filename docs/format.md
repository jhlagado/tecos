# The debug file, format version 2

Provisional, 31 October 2026. This is the contract between the writer in
`TAS.COM` and the readers of the file. A reader decodes a whole file from this
document alone. `TDB` reads version 1 ([format-1.md](format-1.md)) until its
own stage, which may still change this format; the writer follows if it does.
It is fixed when `TDB` has read it.

`TAS` writes one file, `NAME.DBG`, on the source's drive under the source's name,
whatever the output is called and wherever it goes. It is a CP/M file of whole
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
| 8 | 2 | The image's end, exclusive; 0 for an image that ends at 10000h |
| 10 | 2 | Sum of the image's bytes, modulo 65,536 |
| 12 | 2 | The record the sorted globals start in, counted from 0 |
| 14 | 2 | Number of globals |
| 16 | 112 | Zeros |

The image is the output from its first address to its end, reserved bytes
included. A reader sums the image it holds and refuses a file whose sum differs.

For a `.DRV` the image is the assembled 0100h image, not the file. The sum and end
are taken before the driver's last step, so the header's fields at offsets 2 (a
byte, changed only if there is a `DEPS` label) and 4, 6, 10 and 15 (words) are as
the source left them, no byte has been relocated, and the
dependency entries after `DEPS` are included. A reader checks a `.DRV` against
this sum only by rebuilding that image.

## The stream

The stream starts at offset 0 and runs to its end entry. It keeps two values,
the address and the line, both 0 at the start, and a current part.

### Statements

A **statement** is a run of emitted bytes at consecutive addresses from one
source line. A line that emits nothing has none: a label alone, an `EQU`, `ORG`,
a `DS` that only reserves. A line in an inactive `%IF` branch has none.
On a chained line, after an `ORG` or a `DS` with no fill, even one that moves
nothing, the next emitted byte starts another statement with the same line.
A reader that maps a line to an address takes its first statement.

A byte `b` other than 00h is a statement. Its high nibble `a` and low nibble `l`
say where it is:

| Nibble | Meaning |
| --- | --- |
| `a` 1 to 15 | Add `a` to the address |
| `a` 0 | The next two bytes are the address |
| `l` 1 to 15 | Add `l` to the line |
| `l` 0 | The next two bytes are the line, after the address if that follows too |

When `a` and `l` are both 0 the byte is 00h, so that case is the tagged entry
below with tag 01h. Lines count from 1, per part, and a file's lines must stay
under 65,536: the line is a word and wraps with no error.

Gaps have no entry. A statement's bytes run from its address, and in the stream
nothing says where they stop. What a reader can decide:

- The address, part and line of each statement, in source order.
- That a statement ends no later than the next statement that lies above it, or
  the image's end.
- A byte's kind, if it was emitted.

What a reader can't decide: where a statement stops when reserved bytes follow it,
and so whether a byte between two statements was emitted or only reserved. Reserved
bytes have no kind: the region rule below gives them the kind of the region they
fall in, which says nothing about them. A reader treats the region that starts
just after a gap as a sign of one, not as its size. This is an open item for
`TDB`'s stage, when the format may change.

### Tagged entries: 00h, then a tag

| Tag | Then | Meaning |
| ---: | --- | --- |
| 01h | address (2), line (2) | A statement at this address and line in the current part |
| 10h | part (1), address (2), line (2) | A statement that starts a run in this part. Written whenever the part changes, the first statement included |
| 20h + k | address (2) | A region of kind `k` starts here |
| 30h | count (2), then that many symbol records | The private symbols of one scope |
| 50h | count (1), then that many 11-byte names | The parts, at most 255 |
| 60h | part (1), length (3) | The part's length in bytes, as under **Part lengths** |
| FFh | nothing | The stream ends |

**Regions.** From a region's address, bytes are of kind `k` until the next
region or the end of the image. Bytes before the first region are kind 1. A region
entry does not move the stream's address: the next statement still counts from
the last statement's address.

| `k` | Kind |
| ---: | --- |
| 0 | code |
| 1 | bytes: `DB` items, `DS` with a fill, `ALIGN` padding |
| 2 | words: `DW` items |
| 3 | text: the strings of `DB`, `CSTR`, `PSTR` and `ISTR` with their terminators and length bytes |

A region starts wherever a byte's kind differs from the byte before it, or its
address does not follow it. It may start inside a statement. After an `ORG` or a
`DS` with no fill, even one that moves nothing, such as `DS 0` or `ORG $`, the next
emitted byte starts a region, which can be of the same kind as the one before.

**Private symbols.** The private names of one scope, labels and equates alike,
written when the scope closes: at the next global label, and for the last scope
at the end of the source. An equate, global or private, closes no scope. A group
holds its names newest first, by each name's first mention in the scope, so a
forward reference fixes a name's place before its definition does.

The file does not name a group's owner. Its place in the stream shows where in
the source the scope ended. By value, the owner is usually the global label with
the greatest value not above the lowest label in the group, but that is a
heuristic. It fails for a group's equates, whose values need not be addresses; for
ties, where several global labels have one value and the scope may belong to any
of them; and after an `ORG`, which can leave a scope's labels below its owner's
value. These cases are an open item for `TDB`'s stage, when the format may change.

**Parts.** 8 bytes of name and 3 of type, space-padded, in the order the source
files were first opened, part 0 the root. A name carries no drive. There are at
most 255 parts, and the 256th file is refused. Written once, after the last
statement.

**Part lengths.** Written as each source file ends: the records read, less what
lies after the first `^Z` in the last source window read. A file with no `^Z`, or
one padded with `^Z` after a final line ending, gets its text's length. It reads
high in two cases: a `^Z` inside a comment in an earlier window, and a last line
that is a comment with no line ending, running through the padding to the end of
a window, which gives the whole number of records. A `^Z` inside a comment doesn't
end assembly, so with one in the last window the length is short of the file's
text and statements can follow past it. A reader that finds a file of another
length treats that part's lines as stale, so all of these read as stale and no
worse.

**End.** Zeros pad the stream to a record boundary and the globals start there.
Zeros pad them to a record boundary, and the header record follows.

## Symbol records

Eight bytes: six of packed name, then the value.

| Byte 5 bit | Meaning |
| --- | --- |
| 7 | Private |
| 6 | Defined, always set |
| 5 | A negative equate: the value is less 65,536 |
| 4 | A label; clear for an equate |
| 3 | Zero |
| 2–0 | The name's high bits |

The name is three RADIX-40 words over ` ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_`,
in that order from 0: characters 1–3, 4–6, and 7–8 in the third word, each word
`c1 × 1600 + c2 × 40 + c3` and the third `c7 × 40 + c8` in 11 bits. The words
take bytes 0–1, 2–3 and 4–5 with the high bits of byte 5 as above. A shorter name
is padded with 0. A private's name has no leading `.`.

The globals are sorted by value as an unsigned word, so a negative equate sorts
high. Equal values keep no particular order.

## What a reader does

A reader passes over the stream once at load. It keeps the regions and the
private groups, and from the statements any index it wants: the address of a
line, the line of an address. For a listing it reads the part's file and counts
lines. A comment comes from the same line of source. Files that have changed
show in the part lengths.

## Sizes

A statement is 1 byte in the common case. It is 3 when the address or the line
does not fit a nibble, 6 when neither does, and 7 when its part changes. A global is 8 bytes. A private group adds 4 for all its symbols. A region
is 4 bytes.
