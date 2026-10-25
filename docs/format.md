# The debug file, format version 1

Drafted at T1 and fixed at T2, 26 October 2026, with the rebuilding rules
below. This is the contract between the writer in `TAS.COM`, the host reader
([tools/dbg.mjs](../tools/dbg.mjs)), the host rebuilder
([tools/rebuild.mjs](../tools/rebuild.mjs)) and `TDB`. A change to either is a
new version.

`TAS` writes one file, `NAME.DBG`, beside `NAME.COM`. It is a CP/M file of
whole 128-byte records: a stream of entries in the order the pass produces
them, the global symbols sorted by value from a record boundary, and a header
in the last record. Little-endian throughout.

## Header: the last record

| Offset | Bytes | Field |
| ---: | ---: | --- |
| 0 | 4 | `TDBG` |
| 4 | 1 | Version, 1 |
| 5 | 1 | Flags, 0 |
| 6 | 2 | The image's first address (Atom's output base, `0100h` for CP/M) |
| 8 | 2 | The image's end: Atom's high-water mark, exclusive |
| 10 | 2 | Sum of the image's bytes, modulo 65,536 |
| 12 | 2 | The record the sorted globals start in |
| 14 | 2 | Number of globals |
| 16 | 2 | Reserved, 0 |
| 18 | 2 | Reserved, 0 |
| 20 | 2 | Reserved, 0 |
| 22 | 2 | Reserved, 0 |
| 24 | 2 | Reserved, 0 |
| 26 | 102 | Undefined |

The sum is the 16-bit sum of every byte Atom emitted and every patch byte that
replaced a placeholder, which equals the sum of the image's bytes when no
`ORG` makes output overlap and placeholders are zero, as Atom's are. A reader
sums the loaded image from the first address to the end and refuses a file
whose sum differs.

## The stream

The stream starts at offset 0. Every entry either begins with an address,
or with `FEh` for a record that has none.

### Addresses

An entry's first byte `d` is:

| `d` | Meaning |
| --- | --- |
| `00h`–`FDh` | The address is the previous entry's plus `d` |
| `FEh` | No address: a tagged record follows |
| `FFh` | The address is the next two bytes |

The previous address starts at 0. The writer uses the delta when it is 0 to
253 and the absolute form otherwise, so an address that goes backwards, after
an `ORG` below the last, is always absolute.

The byte after the address is the entry's flags. Bits 7 and 6 give its type.

### Regions: type 2

`10000kkk`: from this address, bytes of kind `k` until the next region:

| `k` | Kind | Printed as |
| ---: | --- | --- |
| 0 | code | instructions |
| 1 | bytes | `DB` |
| 2 | words | `DW` |
| 3 | text | quoted `DB` |

A region begins wherever an emitted byte's kind differs from the byte
before it, or its address does not follow it. Instructions are code. `DB`
items are bytes, `DW` items words, and the strings of `DB`, `CSTR`, `PSTR`
and `ISTR`, with their terminators and length bytes, text. `DS` with a fill,
`ALIGN` and `INCBIN` are bytes. A `DS` that only reserves emits nothing: its
bytes, zeros in a COM, belong to the region before them, and the next byte
emitted opens a new region because its address does not follow. A region
costs two bytes in the common case and four at most.

### Hints: type 0

`00oo afff`, then the form's bytes. `oo` is the operand, 0 to 2, counted as
in the source: `LD (IX+d),n` has the displacement as operand 0 and `n` as 1.
A data item's hint is at the item's own address, operand 0. An
instruction's hints are at its first byte's address.

| `fff` | Form | Then |
| ---: | --- | --- |
| 1 | A name | its hash, 2 bytes |
| 2 | A name plus or minus a constant | the hash, then the addend: 1 byte signed, or 2 when `a` is set |
| 3 | A literal | nothing |

A hint says what the operand was in the source when the rebuilding rules
would print something else:

- **Form 1 and 2** name a symbol by value and hash. The symbol's value is
  the operand's value, read from the image, less the addend. For a 16-bit
  field that is exact. For a byte field the value is the byte, or the byte
  less 256 for a negative equate. The symbol is the one with that value whose
  name hashes to the hint's hash; when none does, as when the program has
  rewritten its own operand, the operand prints as its value in hex.
- **Form 3** marks a 16-bit literal, which prints as a number even when a
  label has its value.

The hash is over the six packed bytes of the name, with byte 5 masked to
`87h`: `h = 5381`, then for each byte `h = (h × 33 + byte) mod 65536`.

An operand gets a hint only where it can matter:

| Source operand | 16-bit field or relative target | Byte field or displacement |
| --- | --- | --- |
| A defined label, not an alias | none: rule 5 prints it | form 1 |
| Any other name: an equate, a forward reference, an alias | form 1 | form 1 |
| A name plus or minus a constant | form 2 | form 2 |
| A literal | form 3 | none |
| Anything else (`$`, `LOW`, `HIGH`, other operators, parentheses, a leading minus) | none: it prints as its value | none |

### Comments: type 1

`01kk0000`, then the part (1 byte) and the offset of the comment's `;` in
that part (2 bytes). The text runs from the `;` to the end of its line in the
source file as `TAS` read it, CR LF included. The part is an index into the
parts record.

| `kk` | Kind | Address |
| ---: | --- | --- |
| 0 | A line of its own | The next statement's |
| 1 | After a statement that emits | That statement's |
| 2 | After a statement that emits nothing: a label alone, `EQU`, `ORG` | That statement's |

A reader shows a comment only when its part's file has the length the parts
record gives and the byte at the offset is `;`. A `%` directive line reaches
the tokenizer as a comment, so its pointer lands on the `%`, and is skipped
by the same rule. An edit that keeps a part's length exactly is not seen.

### Private symbols: tagged record `FEh 20h`

`FEh`, `20h`, a 2-byte count and that many 8-byte symbol records: the
private labels of one scope, written as the next global label closes it, and
for the last scope at the end of the pass. The scope's owner is the global
label before them, which is the global label with the greatest value not
above the group's lowest.

### Parts: tagged record `FEh 50h`

`FEh`, `50h`, a 1-byte count and that many 11-byte CP/M names, 8 of name and
3 of type, space-padded: the source parts in Atom's order, part 0 the root.

### Part lengths: tagged record `FEh 60h`

`FEh`, `60h`, the part (1 byte) and its length in bytes (2), written as each
source file is assembled to its end. A reader refuses every comment from a
part whose file is not that length now, up to its first `^Z`.

### End: tagged record `FEh FFh`

The stream ends. Zeros pad it to a record boundary, and the globals start in
the record the header gives. Zeros pad them to a record boundary, and the
header follows. Every offset is within a record or a part, so a file is not
limited to 64 KB: Atom's own source gives 106,240 bytes.

## Symbol records

Eight bytes, Atom's own: six bytes of packed name and the value.

| Byte 5 bit | Meaning |
| --- | --- |
| 7 | Private |
| 6 | Defined (always set in the file) |
| 5 | A negative equate |
| 4 | A label; clear for an equate |
| 3 | An alias: a label declared when another label already had its value: the label declared just before it, or any global label |
| 2–0 | The name's high bits |

The name is three RADIX-40 words over ` ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_`:
characters 1–3, 4–6, and 7–8 in the third word, each word `c1 × 1600 +
c2 × 40 + c3`, the third `c7 × 40 + c8` in 11 bits.

The globals are heap-sorted by value at the end of the pass, after the
symbol file has been written from them in Atom's order. Equal values keep
no particular order.

## What a reader builds

A reader passes over the stream once when it loads the file. From that pass
it keeps the regions and the private groups, notes the start of every
512-byte block of the stream with the address in force there, and from the
sorted globals the value at the start of each block of them. Those are the
sparse indexes of A3 and A14: built at load, not written. Two globals with one
value and one hash are a collision, found by comparing the hashes in each
run of equal values; a hint naming one prints as its value in hex.

## Rebuilding rules, version 1

The rebuilder and `TDB` print a program from its image and this file. These
rules replace the brief's draft; the oracles of T2 hold the rebuilder to
them.

1. **Regions decide code or data.** A region runs to the next or to the
   image's end. Image bytes before the first region are bytes. Code decodes
   instruction by instruction; a byte that decodes to no form Atom emits, or
   to one that would run past the next label, the next region or the image,
   prints as `DB`. Bytes print as `DB` and words as `DW`, at most 16 items a
   line; text as `DB` with printable characters other than `"` and `\` in
   quotes and every other byte as a number, at most 48 bytes a line. A word
   region with one byte left prints it as `DB`. A data line ends before a
   label.
2. **Labels print at their address**, each on a line of its own before the
   line that starts there. Equates never print as labels. A label whose
   address starts no line, inside an instruction or outside the image,
   prints as an `EQU` when an operand names it.
3. **Private symbols.** A group's owner is the global label with the
   greatest value not above the group's lowest label. Among labels at one
   address the owner of a group prints last, so that its scope is the one
   in force after it. A private prints as `.name` where its owner's scope is
   in force: from the owner's line to the next global label's. Elsewhere a
   listing prints `Owner.name`.
4. **An operand with a hint prints as its hint says**: the symbol whose value,
   less the hint's addend, is the operand's and whose name hashes to the
   hint's hash; `name+n` or `name-n` with the addend. A byte field matches the
   symbol's low byte. With no such symbol, or one of a colliding pair, the
   operand prints as its value.
5. **An operand without a hint**: a 16-bit immediate, an address or a jump,
   call or relative target equal to a label's value prints as that label.
   Everything else prints as a value: `$xx` for a byte, `$xxxx` for a word,
   a signed decimal displacement in `(IX±d)`, a decimal `RST`, `IM` or bit
   number.
6. **Several labels with one value, and no hint**: a label that is not an
   alias, then an alias; a label wins over an equate.
7. **For reassembly** (A9), a name prints only where it reassembles: a global
   anywhere, a private only in its owner's scope, and otherwise the operand
   prints as its value. Every equate a hint names, and every label without a
   line that an operand names, gets an `EQU` line: globals before the first
   line, privates directly after their owner's label. A negative equate's
   value is written signed. An `ORG` starts the text and every jump in the
   addresses.
8. **One file and one image give one text.**

## Sizes

H2's size clause holds by this definition: a symbol is 8 bytes, a private
group adds 4 for all its symbols, and a region is 2 to 4 bytes, 2 in the
common case. Hints and comments are 2 to 6 bytes each and are reported, not
gated.
