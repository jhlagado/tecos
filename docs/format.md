# The symbol file, NAME.TBG

`TAS` writes one file, `NAME.TBG`, under the source's name, beside the COM: on the
output's drive when the command names one, otherwise on the source's drive. It is
written for every output type, the same as the COM. The debugger, TBUG, reads
it; the extension and format are unchanged. It is a CP/M file of whole
128-byte records: the global symbols sorted by value from record 0, then a header
in the last record. Multi-byte values are little-endian. `tools/dbg-sym.mjs`
makes a host symbol list from it.

The file is written on every assembly that succeeds, built under the work name
`NAME.$$D` and renamed only with the output.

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

The globals start in record 0, and offset 12 says so. A reader follows that
field rather than assuming 0. Files from earlier TAS versions had a statement
stream before the globals, and the field pointed past it. The header and the
globals have the same meaning in both, so such a file reads the same way.

The image is the output from its first address to its end, reserved bytes
included. A reader sums the image it holds and refuses a file whose sum differs.

For a `.SVC` the image is the assembled 0100h image, not the file. The sum and end
are taken before the driver's last step, so the header's fields at offsets 2 (a
byte, changed only if there is a `DEPS` label) and 4, 6, 10 and 15 (words) are as
the source left them, no byte has been relocated, and the
dependency entries after `DEPS` are included. A reader checks a `.SVC` against
this sum only by rebuilding that image.

For a HEX output the address fields and sum describe the logical image the
records were made from, reserved spans included, not the ASCII HEX text.

After the globals, zeros pad to a record boundary, and the header record follows.

## Symbol records

Eight bytes: six of packed name, then the value. Every defined global, label or
equate, has one. Private (local) names are not in the file.

| Byte 5 bit | Meaning |
| --- | --- |
| 7 | Zero. Earlier versions set it for a private, written only in the stream |
| 6 | Defined, always set |
| 5 | A negative equate: the value is less 65,536 |
| 4 | A label; clear for an equate |
| 3 | A data label: its bytes are data. Clear for code, unclassified labels and equates |
| 2–0 | The name's high bits |

A label is data when the next statement that places bytes is a data directive
(`DB`, `DW`, `DS`, `ISTR`, `CSTR`, `PSTR`), across any `ORG`. `DS 0`, `DB ""`
and `ISTR ""` leave the label waiting. An instruction
makes its labels code, and a label with no such statement after it, such as one
at the end of the file, stays clear, which reads as code. A run of more than
eight labels with no statement between them reads as code past the eighth. An
equate is never data. Earlier files, which have bit 3 clear, read as all code.

The name is three RADIX-40 words over ` ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_`,
in that order from 0: characters 1–3, 4–6, and 7–8 in the third word, each word
`c1 × 1600 + c2 × 40 + c3` and the third `c7 × 40 + c8` in 11 bits. The words
take bytes 0–1, 2–3 and 4–5 with the high bits of byte 5 as above. A shorter name
is padded with 0.

The globals are sorted by value as an unsigned word, so a negative equate sorts
high. Equal values keep no particular order.

## Sizes

A global is 8 bytes, so a file is `ceil(8 × globals / 128) + 1` records.
