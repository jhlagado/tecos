# Compiler-private numeric literal bridge

Current integration: NLPARSE is now connected to native BASIC literal compilation. See [native-numeric.md](native-numeric.md).
Isolated component sizes/results below retain their original qualification scope.

NLPARSE in numlit.asm connects counted source prefixes to the same exact decimal
kernel intended for runtime VAL/INPUT/READ. It is an unlinked compiler component:
58 instruction bytes and eight static bytes (SP checkpoint, IX checkpoint and
four-byte NLVALUE), sharing the existing 1,149-byte decimal kernel/400-byte work.
Observed stack use is fourteen bytes including the outer caller's CALL.

Input is HL=counted source, B=length0..255. Only an initial ASCII digit or dot
enters decimal conversion. Leading unary signs remain the expression parser's
responsibility; that parser must first handle source whitespace and source
grammar. This entry test is not a complete BASIC grammar or permission to treat
arbitrary identifiers as zero. Decimal mode3 handles source TAB and tokenized
exponent signs using the existing scanner.

| A / carry | Result |
| --- | --- |
| 0 / clear | NLVALUE contains exact-once rounded f32; HL/B identify unconsumed tail |
| 1 / set | Deferred OVERFLOW; HL/B still identify exact tail; old NLVALUE unchanged |
| 2 / set | Not a literal; original HL/B and NLVALUE unchanged |

The helper is nonreentrant. IX, IY and all alternate registers are preserved;
other main registers and flags are scratch. Owned source, bridge state and
DWORK spans must be disjoint, nonwrapping, below the memory ceiling and exclude
executable code/live CPU stack. No input bytes are written.

NLPARSE checkpoints SP before calling F32DEC. On decimal OVERFLOW, NLFOV uses
DINPUT/DREM, resets SP to that checkpoint and restores IX before returning to
the original caller. Prefix lexing is already complete before rounding can
raise OVERFLOW; these cursor fields remain intact through that phase. This is
a compiler-private recovery binding, not a change to the runtime kernel's
nonreturning error ABI. Only the resident decimal kernel's overflow hook may
use NLFOV. An impossible integer-buffer overflow remains TRAP_IQ/invariant
failure; ordinary arithmetic faults must not enter this bridge.

Future statement lowering must emit a runtime OVERFLOW at the literal's actual
evaluation point, preserve preceding output/effects and retain its source line.
It must not reject unreachable overflowing literals during compilation, eagerly
parse ignored transfer/REM tails, fold unary signs into primaries or reuse stale
NLVALUE after failure. These integration obligations remain open.

Root qualification runs 168 native counted-input cases under the pinned TEC-OS
ROM/CCP/BDOS harness, with two identical native TAS builds and loaded-image
identity. An independent review adds 21 manually specified cases, including
255-byte overflow, exact range boundaries, spaces/TAB/token exponent signs,
NUL/delimiter tails, zero with huge exponent and initial-admission rejection.
Every status path must return through the same native continuation with exact
SP, IX/IY/alts, cursor/count/carry, output atomicity and guarded owned writes.

Six actual Z80 mutations must fail: cursor, count, index, atomic, admission and
invariant. The last redirects decimal overflow to the separate invariant hook,
which must never be mistaken for ordinary deferred literal overflow. These
controls do not close the full compiler mutation gate.

Run `tools/qualify-literal-bridge.mjs TECOS_ROOT PACKET REPORT.json`; a final
`vectors:PATH.json` selects independent rows, or a named mutation requests an
expected-failing native control. This does not yet compile BASIC expressions,
change BAZA.COM or increase formal language coverage.
