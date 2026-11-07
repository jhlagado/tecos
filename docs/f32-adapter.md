# Finite-f32 arithmetic adapter component

`src/runtime/f32/f32bin.asm` preserves the109-byte contiguous adapter layout by including75 operation bytes (`f32oper.asm`) and34 shared checked-load bytes (`f32load.asm`). The original qualification used851 private-core instruction bytes plus24 scratch bytes. Basic add/subtract/multiply/divide need only f037–f03d:646 code bytes plus24 scratch. Their complete callable binary closure is755 code bytes,205 fewer than the original960-byte core+adapter closure. Unary alone needs99 code bytes and no core scratch.

Both the original full-core placement and the minimal closure pass the1,784-vector native suite; the extracted full fixture remains byte-identical to its previously qualified artifact. Sparse native binding preparation derives61 metadata bytes for four separate loader/unary/core/binary groups across30 native TAS builds and three independent layouts. Admission checks preserve source hashes, exact exports, class/word bounds and the registered layout coverage; malformed metadata is rejected by host development tools. See `test/arithmetic-binding.json`. This is preparation, not native emitter or BASIC expression acceptance. The arithmetic adapter remains unlinked from BAZA.COM and generated programs.

F32BIN takes operation A (0 add, 1 subtract, 2 multiply, 3 divide), HL pointing
to a four-byte left/result buffer and DE to a four-byte right buffer. Each
span must be owned, valid without address wrap and below the applicable
memory ceiling. Spans must exclude executable code, FP_VAR and live CPU stack.
Operand spans may overlap in either direction, including unaligned views.
Calls are nonreentrant because the private numerical scratch is shared.

It loads and validates left then right before arithmetic or destination
publication. Every exponent-zero payload becomes positive zero. Exponent255
payloads raise ILLEGAL QUANTITY. Arithmetic uses nearest/ties-even and the
approved subnormal rounding then flush policy. Returned zero is canonical
positive zero. Overflow and division by zero leave operand memory untouched.
On success only the four destination bytes change. Main registers and flags
are scratch; IX, IY and all alternate registers are preserved on return.

Invalid operation IDs jump to the quantity hook before reading operands. The
nonreturning TRAP_IQ, TRAP_FOV and TRAP_DIV hooks still need integration with
generated-program diagnostics and source context. Fixture hooks record errors
and reset fixture SP for the next case; they do not implement BASIC error
reporting. No preservation promise applies after a fatal nonreturning hook.

`tools/qualify-f32-adapter.mjs TECOS_ROOT PACKET_OUTPUT REPORT.json` assembles
the fixture twice using native TAS, then boots its COM under real TEC-OS. It
checks the loaded fixture hash, actual calls, native-seeded index/alternate
register preservation, writable regions, stack guard, results and all eight
operand-buffer bytes. It compares exact-ratio arithmetic against the approved
host reference, including error classification and failure atomicity.

The root suite contains 1,784 vectors: boundary crosses, seeded normal values,
invalid raw representations, both overlap directions, unaligned views and
explicit rounding ties/underflow/overflow boundaries. It observed 1,441
successful returns, 214 quantity faults, 72 division faults and 57 overflows.
The fixture observed 18 CPU stack bytes including the caller's CALL. This is
component evidence, not a full expression/BASIC stack bound. Independent review
adds 902 vectors and separate register-restoration rejection evidence.

Optional final CLI argument `zero`, `quantity` or `preservation` deliberately
mutates native adapter source. Normal validation must reject these runs; an
exit1 at the expected result/error/ABI assertion is rejection evidence, not a
passing positive run. These scoped controls do not close the registered full
mutation gate.

Exact decimal parsing now has a separate [native kernel](decimal-kernel.md).
Seven-digit display has a separate [native formatter](formatter.md).
Exact floor/signed16 conversions have a separate unlinked
[native component](integer-conversions.md). Boolean operations, expressions, mathematical functions
and their runtime inclusion remain implementation work. Decimal/display integration is
now documented in [native-numeric.md](native-numeric.md); the arithmetic adapter
itself remains unlinked.

The selective groups now have separate [native stream/emission execution evidence](native-arithmetic-binding.md). This uses a RAM callback; arithmetic compiler/BDOS integration remains open.
