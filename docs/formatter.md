# Native seven-digit formatter

Current integration: F32FMT is now used by the native compiler and selected standalone numeric output. See [native-numeric.md](native-numeric.md).
Isolated component sizes/results below retain their original qualification scope.

The unlinked F32FMT component implements the approved finite-f32 display
profile. It adds 748 instruction bytes and 21 constant bytes, uses the existing
147-byte wide helper module, and needs 128 caller-owned workspace bytes.
Observed component CPU-stack use is eight bytes including the caller's CALL.
This is not a BASIC expression-stack bound or delivered compiler size forecast.

HL points to an owned, readable, four-byte little-endian value. FWORK names a
128-byte writable span disjoint from input, executable code and live CPU stack.
All spans must be nonwrapping and below the applicable memory ceiling. Calls
are nonreentrant. The caller may overlay FWORK on the 400-byte decimal workspace
when their lifetimes do not overlap. Core FP_VAR scratch remains separate.

Success returns HL=FTEXT (FWORK+112), B=length 2..13. A convenience NUL follows
the counted text; it is not included in B. The pointer is valid only until
numeric workspace reuse. IX, IY and every alternate register are preserved;
other main registers and flags are scratch. No allocation or external output
buffer is required. Exponent-zero representations, including negative zero and
subnormals, produce ` 0`. Exponent255 invokes nonreturning TRAP_IQ and leaves
all fourteen prior FTEXT bytes untouched. This isolated hook does not yet emit
a BASIC error or implement PRINT/STR$.

Normal values become exact integer numerator/denominator ratios. Decimal
normalization puts the ratio in [1,10), then exact multiplication by 10^6 and
integer division produce seven significant digits. The exact remainder resolves
nearest ties to even. A rounded 10,000,000 carries into the decimal exponent
before notation selection. Decimal exponents -2 through 6 use ordinary form;
others use E followed by a sign and two digits. Positive text starts with a
space, negative text with a minus. Fractional trailing zeros and the leading
zero before a decimal point are omitted. PRINT's trailing spacing is a future
caller responsibility.

Three 32-byte buffers hold exact integers. Before decimal normalization the
numerator has at most 128 bits and denominator at most 150; normalized N<10D.
Precision multiplication and the shifted trial denominator need at most 174
bits, below the 256-bit buffer capacity. State occupies offsets96..109 and text
112..125; bytes126..127 remain unused. No arithmetic-core call is needed.

The shared wide module exposes DMCOUNT: HL points to B bytes (1..128), A is an
addend0..9; multiply that unsigned little-endian span by ten and add A. Return
carry on overflow, with the low span result retained. Clobbers AF/BC/DE/HL/IX;
preserves IY/alternate registers. DM128 remains the fixed128-byte entry with
the same contract as before; its reordered entry has no size increase. The
formatter uses DMCOUNT with B=32. All existing fixed helpers remain available.

Qualification uses real pinned TEC-OS ROM/CCP/BDOS and native TAS builds, with
host-seeded raw values only. `tools/qualify-formatter.mjs TECOS_ROOT PACKET OUT
all` executes 2,110 cases: normal exponent boundaries, both signs, raw zeros,
subnormals, invalid values, rounding/notation edges and seeded random normals.
The observer checks exact counted/NUL text, preserved registers, immutable input,
atomic invalid output, owned workspace/stack writes, counted input reads and
TPA/guard boundaries. Two native fixture builds must match and the loaded
image must have the expected hash. A two-billion-cycle observation allowance is
not a per-call timing promise.

An independent Python Fraction oracle supplies 2,052 additional cases, including
29 manually derived expectations. The qualifier accepts `vectors:PATH.json`
for these rows (expected null means ILLEGAL QUANTITY). Six optional final
arguments deliberately alter native instructions: tie, zero, notation,
preservation, span and atomic. Each must fail at its intended observer assertion;
these controls do not close the broader registered mutation gate.

`tools/qualify-numeric-join.mjs` builds all arithmetic, decimal and display
components together twice to reject namespace collisions and verify size.
Their combined code/constants are 2,878 bytes, plus 24 core-static scratch and
400 shared caller workspace bytes. This assembly coexistence check does not
execute the components together, select a linker or prove BASIC integration.
The review caught and corrected the formatter's FDIV name collision with the
private arithmetic core; the loop is now FQDIV.

These components remain unlinked. Delivered BAZA.COM stays 7,680 file bytes /
7,632 logical bytes; active native language coverage remains 22/233. Numeric
expressions, conversions, math functions and selective runtime inclusion still
require implementation and native BASIC acceptance.
