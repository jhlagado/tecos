# Exact floor and signed16 conversion components

INT is now integrated through a selective121-byte closure; see [native INT](native-int.md).
The full259-byte conversion fixture remains byte-identical after source splitting.
Historical unlinked labels below apply to integer storage/Boolean frontend work.

The unlinked f32int.asm module adds 259 native code bytes, zero static data and
zero shared workspace. It calls no arithmetic core. These helpers implement
approved numeric-contract.md rules needed by INT, integer storage and Boolean
operands; they do not yet compile those BASIC operations.

All public entries preserve IX, IY and every alternate register. Other main
registers and flags are scratch. Owned input/output spans must be nonwrapping,
below the applicable memory ceiling and disjoint from executable code and live
CPU stack. Read all input before any result write. TRAP_IQ is nonreturning.

| Entry | Inputs | Success | Failure |
| --- | --- | --- | --- |
| F32FLO | HL=read/write f32 span4 | Exact mathematical floor, stored as f32 in place | Raw exponent255 raises ILLEGAL QUANTITY, unchanged destination |
| F32I16 | HL=readable f32 span4, DE=writable signed16 span2 | Floor first, require -32768..32767, store little-endian integer | Invalid representation or out-of-range floor raises ILLEGAL QUANTITY before destination mutation |
| I16F32 | HL=readable signed16 span2, DE=writable f32 span4 | Exact promotion | No value-domain failure |

The conversion entries permit any input/output overlap direction and unaligned
views. F32FLO accepts an unaligned in-place value. Caller admission of spans is
required; these routines do not discover available allocation or validate raw
pointers. Observed maximum stack is eight bytes including CALL (four bytes for
promotion alone), not a general BASIC expression stack budget.

FLCALC loads the complete raw f32 into DEHL. Exponent0 becomes canonical +0;
exponent255 traps. Values at unbiased exponent23 or above are already integral.
Magnitude below one yields +0 or -1 according to sign. For the remaining
range, shift the whole raw word right by the fraction width while accumulating
sticky bits. A negative discarded fraction increments the shifted magnitude;
shift back with zeros to restore the exponent/sign and integer result. This
also handles carry into the next binade. No approximate f32 arithmetic or
truncation-toward-zero shortcut is involved.

F32I16 checks the floored raw value before writing. Biased exponent142 admits
only exact -32768; smaller integral exponents fit and larger ones fail. Thus
32767.9 floors and fits; -32768.5 floors to -32769 and fails atomically. Integer
promotion takes the unsigned magnitude, normalizes it into a 24-bit significand
and packs the exact exponent/sign, including -32768 and canonical zero.

Qualification uses pinned TEC-OS native TAS builds and execution through the
real ROM/CCP/BDOS harness. Root tests exercise 6,763 cases with all normal
exponents, signed boundaries, random raw inputs, invalid/FTZ representations,
and complete source/destination view combinations in an eight-byte arena.
Separate sign groups exhaustively promote all 65,536 signed16 values. An
independent exact Fraction/integer reference supplies 2,834 additional cases,
including 26 manually derived expectations. Observers verify exact full-arena
results/error atomicity, source read count, index/alternate preservation,
stack/data guards and memory-ceiling writes/reads. Two fixture builds and the
loaded image must match. These tests use host-authored raw data, not host
compiled BASIC or host conversion results substituted for native execution.

`tools/qualify-integer.mjs TECOS_ROOT PACKET OUT all` runs the root cases.
`promote-positive` and `promote-negative` run the exhaustive halves;
`vectors:PATH.json` runs independently authored rows. Optional final mutation
arguments negative, zero, limit and sign alter actual Z80 instructions and must
be rejected by the result/error observers. These are scoped controls, not the
full registered compiler mutation gate.

The first fixture attempt aliased two observer guard spans; a separate QIPAD
reservation corrected the harness before successful qualification. Independent
review also required reverse-overlap coverage and corrected a shift-count note
from 8..23 to 9..23. Neither finding changed numeric semantics. The combined
numeric assembly check now includes this module and rejects namespace clashes.

The delivered compiler and 22/233 formal native language matches remain
unchanged while these helpers are unlinked. Eager signed16 AND/OR/NOT, numeric
comparison, expression evaluation and BASIC INT/% integration remain work.
