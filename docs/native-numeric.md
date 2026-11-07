# Native numeric literal and scalar increment

Current integration supersedes the unlinked status and compiler/coverage figures
in this historical component record; see [native expressions](native-expressions.md).

BAZA.COM now compiles finite-f32 literals and default numeric scalar LET/copy/
PRINT under the pinned TEC-OS harness. The compiler executes native Z80 code;
its generated COM includes selected helpers and runs without compiler/source.
The approved complete BASIC contract remains controlling. This increment does
not implement general expressions or the remaining language/runtime gates.

Supported numeric primaries are decimal literals, including E exponents, and
chains of unary plus/minus on numeric literals. Unary variable/string/function
expressions remain pending. Spaces join digits; source TAB and tokenized
exponent signs use the approved scanner. Sign folding follows literal rounding
and preserves canonical positive zero. Seven significant display digits use
ties-to-even, carry before notation selection and the approved decimal/scientific
thresholds. Numeric PRINT adds the historical trailing blank.

For example, the tested program `10 LET A=2:PRINT A` prints ` 2 ` then CRLF.
Default numeric cells use four bytes, scalar string descriptors three. Names
retain two-character significance and distinct type namespaces. Numeric and
literal-backed string copies, including self-copy, are supported. Simple
cross-type assignments raise TYPE MISMATCH only when executed. Literal overflow
is emitted as a runtime fault at evaluation, preserving prior output and taking
precedence over a later assignment type check. Unreachable overflow compiles
successfully; ignored transfer/REM tails are not eagerly evaluated.

Default float ST is a reserved, read-only status cell, initialized0 in this
current no-channel subset. ST aliases cannot be assigned: deferred SYNTAX occurs
before RHS evaluation. ST$ remains ordinary; integer kinds and arrays remain
pending separately. Future D2 operations must update the unique status cell.
TI/TI$ retain their approved unsupported time-feature diagnostic.

General binary expressions, nonliteral unary, integer cells, arrays, dynamic
strings/GC, FOR/NEXT, DATA, functions and D2 channels still require work. Valid
unsupported forms are explicitly refused; this is not a new language dialect.
Scalar numeric copies currently rely on the closed subset's canonical stores.
Before POKE/SYS or any raw-memory writer is enabled, add canonical/invalid-value
load checks and preserve their error ordering, including cross-type RHS reads.

## Native architecture and selection

The compiler reuses the exact decimal kernel, one wide helper module and one
formatter source. Its400-byte numeric work is separate from executable bytes.
Sparse binding metadata selects wide+formatter for numeric display; decimal,
arithmetic, integer and compiler binder/metadata are omitted from that output.
Every emitted128-byte work span is canonical zero, never dirty compiler state.

The existing error/GOTO module supplies terminal diagnostics. A38-byte quantity
hook (11instructions+27message bytes) follows it. Wide147, formatter769
(748instructions+21constants) and128work follow. Numeric display's selected
runtime prefix totals1,610bytes including the console/error modules. With
GOSUB/RETURN it totals2,010bytes: the unchanged397-byte control module plus a
three-byte trampoline that skips numeric code/work before entering the app.
The existing control arena still excludes the whole final image.

NM_BYTE wraps the actual compiler EMIT, saving IX/IY/all alternate registers
including AF'. This is required because real BDOS flushes may clobber those
banks. File ownership, source revalidation, three scans, record buffering,
checked writes/closes/rename and protection of existing output are retained.
The tests intentionally inject allowed register clobbers after real BDOS
returns; their counts are ABI stress, not naturally observed ROM clobbers.
A write-status fault injected inside this wrapper terminates without publishing
a COM, preserves unrelated files and reports both owned recovery temporaries.

## Measured resources

| Compiler allocation | Bytes |
| --- | ---: |
| Instructions | 7,280 |
| Embedded console/transfer/control templates | 925 |
| Constants and numeric binding metadata | 1,070 |
| Mutable workspace, including numeric work/checkpoints | 1,271 |
| Reserved CPU stack | 768 |
| Logical total | 11,314 |
| Development receipt outside logical image | 70 |
| Record padding | 8 |
| BAZA.COM file | 11,392 |

Growth from the prior delivered compiler is3,682logical/3,712file bytes.
No numerical compiler-size ceiling is selected. The packed binder itself costs
316resident bytes,196less than its tested initial representation. Compiler
stack use observed in this increment is42 of768reserved bytes; this is not a
future expression/FN stack bound.

HELLO remains418logical/512file bytes and byte-identical. `PRINT 2` produces
1,668logical/1,792file bytes. The tested numeric GOSUB example is
2,138logical/2,176file bytes. Numeric control exhaustion is detected exactly at
6,343seven-byte frames for its2,095logical-byte program on the starter profile.

The combined2,048line/256string-scalar capacity case still passes on the smaller
profile: exclusive CPU ceiling46,820, peak compiler address27,954 (27,698bytes
from0100h), leaving18,866bytes below that ceiling. Its output is28,774logical/
28,800file bytes. File-load bytes and discarded development receipt are separate
from logical resident measurements. All figures are scenario measurements,
not promises for arbitrary programs or a full-language capacity ceiling.

## Qualification boundary

The candidate passes all24 currently qualified frozen formal cases, including
the formerly blocked numeric LET and TYPE MISMATCH cases:24/233active inventory
cases (10.30%). The other209 are not qualified by these results. The ten-item
execution checklist remains4fully closed items,40% by unweighted item count,
not effort. BZ2 and full-language acceptance remain open.

Qualification includes real native TAS builds, fresh standalone executions,
exact generated module/address/zero-work checks, mixed type and name aliases,
long literals, normalization/selection omission, nested control, exact control
exhaustion, both TPA/card profiles and reproducible output. An independent
49-case selection gives33native program executions and16honest feature
refusals. Separate regressions cover strings, transfers/control, deferred
syntax, normalized source, file failures and127/128/129record output boundaries.

Native byte hashes, per-case memory guards, source/compiled/loaded identities,
BDOS traces, deliberate failures and independent review are in Origo P7
`evidence/bz2/`. Host `npm test` validates retained evidence and structural/
metadata controls; it does not execute the emulator. Physical hardware remains
deferred by the owner.
