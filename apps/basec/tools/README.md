# BASEC tools

Run `npm run build` after [preparing TAS](../docs/guide.md#build-and-test).
The editor build uses `build.mjs`, runtime packaging uses `build-rtl.mjs`
and the native compiler uses `compiler.mjs` with `channels.mjs` and `watch.mjs`.
`compiler.mjs` also writes BASEC.RTL, with the modules it adds, over the one that
`build-rtl.mjs` wrote. `res-same.mjs` compares what two compilers write.
See [test](../test/) for the card and emulator checks.

## Reference tools

`check-spec.mjs` checks inventory/case linkage; `model.mjs` reports layout arithmetic and I/O lower bounds. Neither executes BASIC. Node 20+, no dependencies. Test omission, duplicate and false-pass fixtures demonstrate the structural checker can fail.

Completion tools: `numeric-reference.mjs` is an exact-rational host model of the proposed numerical profile; `math-oracle.py OUT` needs Python3 and mpmath1.3.0 and produces108 independent high-precision seed targets. `observe-historical.py EXE test/historical-probes.json OUT` records15 external-reference runs; `audit-historical-corpus.py EXE test/cases.json OUT` audits eligible historical fixtures. Build the pinned external cbmbasic with `make` (gcc); no downloaded source or binary is distributed here. Kernel adaptations and exclusions are in qualification.md.

Existing-tool parity reproduction (Node24+ for type erasure): materialize pinned z80-runtime source and run `node tools/prepare-f32-study.mjs RUNTIME_SOURCE GENERATED`; materialize Vea tests/harness/cpm.ts, run `node tools/prepare-existing-harness.mjs CPM_TS GENERATED/z80/runtime.js HARNESS_MJS`; run `node tools/qualify-existing-tools.mjs HARNESS_MJS TAS_COM TAS_SOURCE_DIR CPM22_VRL VEA_RUNTIME_DIR OUT`. Pins and hashes are the P7 existing-tools qualification evidence. TAS source directory includes all22 src/tas files. No instruction-semantic patches or Baza bodies occur. CP/M harness limitations prohibit treating this as real-BDOS acceptance.
