# Private f32 source port

The files under `src/runtime/f32/` adapt the numerical closure from
[jhlagado/vea](https://github.com/jhlagado/vea/tree/1ad187cfcfbd1e14678076b950059d944e8991e6/runtime/cpm22),
commit `1ad187cfcfbd1e14678076b950059d944e8991e6`, under GPLv3. Baza's existing
GPLv3 licence is preserved. These are modified source files: instructions and
operands are unchanged except equivalent scoped-label renaming; comments,
layout and module splitting follow the pinned TEC-OS policy. Attribution and
original source hashes are retained in `test/f32-source.json`.

Seventeen modules contain 851 code bytes and 24 scratch bytes. Numeric private
scratch is exclusive to one operation; interrupt/callback reentry is forbidden.
The core uses DEHL and alternate DE'HL' operands. It may clobber IY and alternate
registers. Routine headers describe individual contracts. It is not the public
Baza helper ABI and is currently unlinked from the compiler and generated
programs. No compiler size or formal BASIC coverage increase is claimed.

`tools/qualify-f32-core.mjs TECOS_ROOT PACKET_OUTPUT CPM22.VRL VEA_ROOT REPORT.json`
checks the exact pinned upstream source and library hashes, assembles the local source twice using
native TAS under TEC-OS, checks reproducibility, and compares every closure
byte and each module address with the linked released library. This establishes
source-to-release parity without a host assembler. It does not execute BASIC
or prove all arithmetic inputs. Existing BZ1 isolated arithmetic observations
remain separate evidence with their stated limits.

The separate [arithmetic adapter component](f32-adapter.md) now implements
finite-value validation, canonical positive zero and public register
preservation for four binary operations. It remains unlinked. BASIC floor
conversions and generated-program error mapping are still required.
The private comparison routine does not normalize raw subnormal bit patterns.
Its integer conversions truncate toward zero, which is unsuitable for BASIC
INT and percent assignment without an adapter. Arithmetic overflow/division and
narrowing paths jump to supplied nonreturning trap entries; those entries are
not yet the generated-program diagnostic integration.

Exact decimal input now has an unlinked [native kernel](decimal-kernel.md).
Seven-digit display and mathematical functions remain implementation work. This port selects no new numerical semantics,
module loading interface, compiler ceiling or external runtime dependency.
