# Exact counted decimal conversion component

Current integration: F32DEC is now used by native compiler literal conversion; runtime VAL/INPUT/READ remain pending. See [native-numeric.md](native-numeric.md).
Isolated component sizes/results below retain their original qualification scope.

The unlinked F32DEC kernel implements the approved decimal-to-f32 profile in
1,149 native instruction bytes and exactly 400 caller-owned workspace bytes.
The code includes 147 bytes of private wide-integer helpers. It has no dependency
on the arithmetic core or its separate 24-byte scratch. The delivered compiler
and formal BASIC case coverage are unchanged until wrapper integration.

F32DEC receives HL=input, B=byte length (0..255), DE=four-byte result and C=mode.
Mode bit0 maps source keyword tokens AA/AB to plus/minus; bit1 also skips TAB.
ASCII spaces join digits in every mode. Runtime VAL uses mode0; source callers
can use mode3 after historical keyword crunching. This does not fold a source
unary operator into a literal: the expression parser controls its own entry
point and precedence.

Success returns the first unconsumed cursor in HL and remaining byte count in
B, preserving IX, IY and every alternate register. Other main registers/flags
are scratch. Input is readable and read-only; output is writable. Both spans are owned,
nonwrapping, below the applicable memory ceiling and disjoint from each other,
executable code and live CPU stack. The 400-byte DWORK span must exclude all
those spans. Calls are
nonreentrant. Workspace addresses are bound by the component fixture; final
runtime inclusion/address binding is separate work.

This is a prefix conversion kernel. Empty prefixes, bare signs/points and
missing exponent digits follow the approved numeric contract. It does not
perform full-field delimiter validation. INPUT/READ must preserve assignment
before acting on trailing junk; source expressions must retain their own error
timing. Those language wrappers remain unimplemented. Overflow jumps to a
nonreturning TRAP_FOV hook before modifying output. TRAP_IQ identifies an
impossible internal buffer overflow under the valid255-byte preconditions;
no valid input in the registered tests reaches it. Generated-program diagnostic
integration remains pending.

The scanner accumulates the integer significand exactly. Explicit exponents
saturate only beyond values already sufficient to prove overflow/underflow.
After decimal-order checks, powers of ten form an exact numerator/denominator.
Their bit lengths and one exact comparison determine the binary exponent.
Twenty-five quotient bits and the exact remainder determine one ties-even
rounding. No iterative floating-point accumulation or host representation is
part of native conversion.

Three 128-byte buffers and 16 bytes of phase-dependent state fit the400-byte
contract. At most 255 significant digits require at most 848 bits; denominator
10^293 requires 974 bits. A numerator shift by 149 needs at most
997 bits, and the aligned trial divisor at most 998 bits. All fit 1024 bits.
Values with binary exponent below-127 necessarily flush to zero. Exponent-127
uses subnormal precision and retains the smallest normal only if rounding
reaches it. Signed zero is always canonicalized positive.

`tools/qualify-decimal.mjs TECOS_ROOT PACKET_OUTPUT REPORT.json` assembles the
fixture twice using native TAS and executes it under real TEC-OS. The168root
cases check exact values, cursor consumption, lexical options, long fields,
exponent saturation, ties, overflow thresholds and the smallest-normal boundary.
They also check source immutability, counted reads, the full400-byte work bound,
output atomicity, register preservation and stack guards. The fixture supplies
host-authored input data; it supplies no machine code or expected results to
the native kernel. Independent review adds37cases, including19hand-classified
rounding boundaries and17manual prefix/cursor cases.

Six native source mutations must be rejected: wrong tie parity, negative zero,
a read beyond the counted span, broken register restoration, output mutation
before overflow, and an undersized division span. Optional final CLI arguments
`all MUTATION` select `tie`, `zero`, `counted`, `preservation`, `atomic` or `span`;
expected assertion failures are
retained separately from passing runs. These controls do not close the full
registered BASIC mutation gate.

Observed component stack use is 12 bytes including the fixture CALL, not a full
BASIC stack guarantee. The 2 billion T-state observation allowance is not a
latency SLA. Each report defines its CALL-to-status timing boundary.

## Measured active-span optimization

The initial 1,057-byte implementation remains retained baseline evidence. The
optimized kernel adds 92 code bytes and two observed stack bytes, with the same
400-byte workspace. Fixed 128-byte helper entry contracts remain unchanged.

Division compares, subtraction and right shifts now use only the byte span
covering the aligned divisor and numerator. The span is
`ceil((denominator bit length + 24) / 8)`. Shift spans independently use
`ceil((operand bit length + shift count) / 8)`. Zero initialization, full buffer
copies and bounded operations preserve zero bytes above each span. State DOPT
changes from lexical flags to scale direction to active division width after
those earlier lifetimes end. Leading zero digits skip multiplication of zero,
while cursor, fractional count and significant-digit accounting still advance.

| Input | Baseline T-states | Optimized T-states | Speedup |
| --- | ---: | ---: | ---: |
| 0 | 26,567 | 7,832 | 3.39x |
| 1 | 585,306 | 125,284 | 4.67x |
| .1 | 714,189 | 159,028 | 4.49x |
| 16777217 | 728,607 | 270,470 | 2.69x |

All 168 native values, errors and cursor/remaining results match the baseline.
Twelve early-return cases are about 0.1% slower; this is not a universal speedup.
The wide-helper suite has 1,137 native cases, including every span width 1..128.
Independent review adds 1,664 adversarial helper cases and repeats all 37
independent conversion cases. A deliberately undersized span is rejected by an
actual numerical mismatch. No numerical semantics, input limits or workspace
capacity changed.

PRINT/STR$ display, integer/floor/Boolean conversions, expression emission,
INPUT/READ/VAL language wrappers and mathematical functions remain separate
implementation work. The component introduces no language exception or new
external runtime requirement.
