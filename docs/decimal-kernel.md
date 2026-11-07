# Exact counted decimal conversion component

The unlinked F32DEC kernel implements the approved decimal-to-f32 profile in
1,057 native instruction bytes and exactly 400 caller-owned workspace bytes.
The code includes 140 bytes of private wide-integer helpers. It has no dependency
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

Five native source mutations must be rejected: wrong tie parity, negative zero,
a read beyond the counted span, broken register restoration and output mutation
before overflow. Optional final CLI arguments `all MUTATION` select `tie`,
`zero`, `counted`, `preservation` or `atomic`; expected assertion failures are
retained separately from passing runs. These controls do not close the full
registered BASIC mutation gate.

Observed component stack use is10bytes including the fixture CALL, not a full
BASIC stack guarantee. Baseline conversion of1 costs585,306observed T-states;
the largest tested long conversion costs10,823,592. Measurements include the
fixture status path described in each report. The2billion-T-state observation
allowance is not a latency SLA. This compact baseline favors fixed bounded
loops; active-span arithmetic is a candidate for measured optimization.

PRINT/STR$ display, integer/floor/Boolean conversions, expression emission,
INPUT/READ/VAL language wrappers and mathematical functions remain separate
implementation work. The component introduces no language exception or new
external runtime requirement.
