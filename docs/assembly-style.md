# Assembly source policy

Baza follows the **same policy and checker as TEC-OS**. The authoritative
contracts are Origo's [assembly style](https://github.com/jhlagado/origo/blob/23d6ca77e471d3079b11623fab19ef73eb374ea6/bindings/z80-cpm/assembly-style.md)
and [compact layout](https://github.com/jhlagado/origo/blob/23d6ca77e471d3079b11623fab19ef73eb374ea6/bindings/z80-cpm/assembly-style-compact.md).
The implementation is TEC-OS [`style-compact.mjs`](https://github.com/jhlagado/tec-os/blob/962853f499f05faf281f6cdff1deca8959f58c2b/tools/lib/style-compact.mjs),
which uses `style.mjs`. Baza verifies both original Git blob hashes before
importing them; it does not maintain a divergent copy of the rules.

Use two literal spaces before instructions, lowercase mnemonics/registers
and uppercase identifiers. Preserve literal contents and include paths.
Use 40 columns, with inline comment semicolons at column 18. Give code
labels their own line and a preceding blank. Separate margin comment blocks
from surrounding source with blanks. Wrap prose at meaningful boundaries.
Keep each assembly file within 24,576 bytes and native filenames within 8.3.

Every routine needs a caller contract: purpose, inputs, results, flags,
clobbers, ownership and relevant failure behaviour. Explain why branch
conditions, flag lifetimes, magic values and operation ordering matter.
Comment at least 40% of instructions and allow no more than four consecutive
uncommented instructions. These are mechanical floors; review must reject
incorrect, redundant or misleading prose even when the checker passes.

`tools/assembly-routines.json` registers routine entries, distinguishing them
from internal labels. `tools/check-assembly-style.mjs` discovers every owned
`.asm` file under `src/` and `test/programs/` and rejects unregistered files.
`tools/assembly-exceptions.json` lists eleven exact, existing data declarations
whose literal/receipt rows exceed 40 columns. No instruction has an exception.
Generated `src/generated/runtime.inc` is data, not handwritten source: its
producer wraps byte rows to 40 columns; edit `src/runtime/console.asm` and
regenerate it. Pinned upstream sources and historical evidence are untouched.

Run:

```sh
npm run check:asm -- /path/to/pinned/tec-os [report.json]
```

`build:native` also applies this check before invoking native TAS. Changes to
routine boundaries or inputs/outputs must update both contracts and inventory.

The initial migration split the compiler into native 8.3 include files at
routine boundaries. Native TAS compared every compiler and runtime symbol
against corrected, unformatted commit `6049a21f723bd05182a7b92240a800e5c0c12f56`:
161 compiler symbols and 18 runtime symbols are identical, as are production
bytes. `tools/check-assembly-preservation.mjs` repeats that comparison against
a directory containing that commit's `baza.asm`, `console.asm`, `runtime.inc`.
The compiler SHA-256 is
`78b8a979005fd5bfab1f3bf9adacfefe0d9922435f9ae2be3570b70a5e232da8`.
A runtime pointer-borrow correction was committed separately before this
migration; it is not attributed to formatting.

Current implementation additions follow the same checker and caller-contract rules. Generated runtime includes also carry source, decoded-byte, complete declaration-payload and core-link hashes; builds reject stale or altered templates, including EQU edits and unexpected directives. These generation checks complement independent semantic review.
