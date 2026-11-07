# Numeric comparison and Boolean helpers

BASIC comparisons return -1 for true and zero for false. Boolean operations
first floor each numeric value to a signed 16-bit integer. The result is
promoted back to f32 after the bit operation.

These helpers are qualified components. The compiler frontend does not yet
emit calls to them. String comparisons and mixed-type error checkpoints remain
separate work. No formal language case is credited to these component tests.

## Calling convention

HL points to the left value and result. DE points to the right value. Each
value is a readable four-byte little-endian f32 span. The left span must also
be writable. Inputs may overlap in either direction. NOT uses only HL and
ignores DE.

The spans must fit below the memory ceiling without wrapping. They must be
disjoint from code, private work and the live CPU stack. Successful calls
preserve IX, IY and every alternate register. Main registers and flags are
scratch. `TRAP_IQ` is fatal and does not return.

| Entry | A | Result in the left span |
| --- | --- | --- |
| F32CMP | Relation mask1–7, greater=1, equal=2, less=4 | f32 -1 or canonical +0 |
| F32LOG | 0=NOT, 1=AND, 2=OR | Exact f32 promotion of the signed16 result |

The selector values apply only to these helper entries. An invalid operation
traps before either pointer is read. Exponent0 inputs
become canonical zero. Exponent255 is invalid. Comparisons validate the left
value then the right value. Comparisons validate both inputs even for an all-true mask.

AND and OR convert the right value before the left value, matching the pinned
historical `code10.s:andop` sequence. Each conversion floors the value and
requires -32768 through32767. NOT converts only the left value. This conversion
order follows evaluation of both BASIC operand expressions. It does not provide
short-circuit evaluation.

Public result storage changes only after all checks succeed. Comparisons use
no workspace. F32LOG uses four exclusive bytes at `LOGWORK` and is nonreentrant.
An error may change private work but leaves the public result unchanged.
No helper allocates memory or calls user code.

## Native qualification

The measured helper code is114bytes for F32CMP and78bytes for F32LOG. The test
fixture includes the checked loader34bytes and full conversion closure259bytes.
Those293dependency bytes are not a final selective-linking budget. Maximum
observed stack use is16bytes including CALL. Private Boolean work is4bytes.

Root qualification runs11,085raw-input cases under pinned TEC-OS with native
TAS builds and execution. The cases cover all seven relation masks, normal and
invalid representations, zero canonicalisation, floor/range boundaries and
unaligned or overlapping views. A separate script computed expected results for34 independent cases with
exact Fraction arithmetic and integer bit packing. All three deliberate native
instruction mutations failed the result checks.

The observer checks loaded-image hashes, repeated builds, complete operand
arenas, four public result writes on success and none on failure. It also checks
register preservation, read/write ownership, four guard spans and conversion
order. The observer prohibits Boolean workspace access during comparisons. Invalid dispatch and
NOT's unused right pointer includeFFFFh probes.

The historical reference confirms eager operand evaluation. `0 AND 1/0` and
`-1 OR 1/0` raise DIVISION BY ZERO. `32768 AND 1/0` raises that error before
integer conversion. These observations guide future compiler integration.
They are not native BASIC acceptance results for this component.

Run `tools/qualify-logic-compare.mjs TECOS_ROOT PACKET REPORT all` through the
bounded runner. `vectors:FILE` executes independent expected rows. Mutation
names are `compare-negative`, `compare-truth` and `logic-or`.
