# Native variable identity scanner

`src/compiler/names.asm` implements NAMEKEY for the native parser. It scans at most255
zero-ended transient body bytes at HL, skips the selected space/TAB whitespace,
folds returned ASCII characters without changing source, consumes a full
alphanumeric spelling and optional suffix, and leaves the next nonspace byte
unconsumed. E is the first significant ASCII letter and D the second character
or zero. A returns0=f32,1=signed16,2=string with carry clear; A3/carry set means
an invalid initial byte left unconsumed. AF/DE/HL change; BC, IX/IY and alternate
registers survive. Temporary CPU call frames are the only writes.

The name and kind tuple matches the approved eight-byte compiler symbol model:
two canonical characters and a separate kind. It does not copy historical scalar
storage layouts or require historical float representation. Scalar/array namespace,
reserved ST/TI/TI$ ownership, cell allocation, initialization and expression typing
remain the caller's responsibilities. Reserved lookup is kind- and namespace-sensitive:
STf32 is channel status in D2, while ST%/ST$ and TI% are ordinary variables;
TI/TI$ time exceptions must not blanket-ban every kind sharing the two letters.
Historical array dispatch precedes scalar reserved-identity handling; preserve
that separate namespace rather than rejecting arrays solely by scalar spelling.
An opening parenthesis is a returned
boundary, never consumed as part of a name. Repeated suffixes leave the second
suffix for grammar validation rather than silently extending the name.

The scanner consumes already-crunched transient text. Historical keyword tokens
terminate an ASCII name and cannot start one; it never rematches raw keyword
spellings. Synthetic direct helper tests covering all26first letters,37second
characters (including absent) and3kinds qualify key mechanics, not the lexical
legality of names such as GO or OR. Native CRUNCH and the eventual parser remain
responsible for the surrounding grammar. Raw REM/DATA text is not a new name
namespace, and this helper does not enable variable expressions yet.

Root qualification reads120actual first scalar-cell name bytes using BASIC PEEK
in the pinned historical-derived reference. The host only separates the two
historical type bits from the observed characters; no host name parser supplies
significance outcomes. Observations cover all first letters, both suffixes,
second letters/digits, long spellings and internal whitespace. Separate profile
cases cover lowercase/TAB and structural input boundaries. The historical probe
is not raw ROM or native Baza variable-allocation qualification.

The native helper passes3170cases:120historical observations,2886synthetic key/
kind combinations,152token-boundary cases and12profile/buffer cases. Source
and guards remain unchanged, reads stop at the first zero, BC/index/alternate
registers and alternate flags survive, and CPU stack is balanced. The helper is
85instruction bytes with zero scratch; observed helper stack use is6bytes.
The shared SPACES/UPPER routines are already resident in BAZC. Factoring SPACES
into space.asm retains its original link position and compiler bytes exactly.

This is an unlinked parser component. Delivered compiler6632logical/6784file and
HELLO418logical/512file bytes stay unchanged; full variable/runtime gates remain
open. Native helper execution does not increase the formal260case language
qualification count.

```sh
python tools/observe-name-identities.py PINNED_CBMBASIC REFERENCE.json
node tools/qualify-name-identities.mjs TECOS_ROOT PACKET_OUTPUT REFERENCE.json REPORT.json
```
