# Experimental paged TED

Owner authorization: 18 November 2026. Tracking lives in the
[Origo project plan](https://github.com/jhlagado/origo/blob/777a2e3a4bc58252d9c25b11480d8af52cd90a6c/studies/p2-thorium/stages/ted-paged/plan.md). TEC-OS eviction design is parked in
P3 and is not a dependency. Existing `ted/src`, `dist/TED.COM`, build pins and
TDB remain unchanged.

The first slice, PG1, is a native read-only document cache, not a complete new
editor. It uses two LRU slots of 1 or 2 KiB and scans a source to establish its
exact text length. Logical offsets and counters are 32-bit; this prototype
explicitly rejects offsets >=16 MiB. Cache-page IDs are 16-bit. No whole-file
RAM copy is retained. The native program uses real TEC-OS BDOS open/sequential
read/random read; the host only prepares cards and calls exported probe entries.

Next slices add editable/versioned pages, split/merge and safe Save, then
integrate the existing presentation/command structure into a separate TED
candidate. Do not promote a read cache as proof of insertion/undo/save behavior.

Owner clarification, 20 November: read/write efficiency is a continuing design
requirement, not work deferred until the editor functions. Measure native
sequential read/copy baselines before settling the editable-page layout, then
benchmark full document export including close, flush and replacement costs.
Use 64/128/256 KiB workloads and equal total RAM when comparing caches or
transfer buffers. Retain I/O counts, write amplification, temporary storage,
failure behavior and alternatives such as span-based or versioned working
storage. A full sequential export is the safety baseline, not a fixed final
architecture. No save timings or accepted latency target exist yet.
The detailed [benchmark/design plan](https://github.com/jhlagado/origo/blob/ted-paged-io-design/studies/p2-thorium/stages/ted-paged/io-plan.md)
tracks comparisons and their practical consequences. Existing TED is unchanged.

Run from Thorium (Node >=20, prepared sibling TEC-OS or `TECOS=/path`):

```sh
node tools/fmtcheck.mjs experimental/ted-paged/style.dat
node experimental/ted-paged/test/native-cache.mjs
```

The generated report is `build/ted-paged/pg1.json`; a retained run is under
`evidence/pg1.json`. The harness intentionally parks PGPROBE.COM and calls its
exported routines; it is not an interactive editor or a useful standalone
command yet. The old TED binary, source and session layout are untouched.

PG1 checks every cached byte in a 65,536-byte source, cross-record/page/extent
access, both sides of 64 KiB EOF, 32-bit counters, two-slot LRU, reverse movement,
empty/partial/SUB-ended files, missing files, close/reopen and failure/retry.
The failure probe overrides a returned status after a real BDOS random read;
it is not a physical-card fault qualification. Node's fixture import emits a
zero-test summary; the 14 reported cases are the runner's explicit assertions,
not a claim of 14 Node test-runner tests. Source, runner, ROM, assembler and
assembled probe hashes are retained with the result.

At an illustrative 4 MHz, the observed cold reads cost about 140 ms (1 KiB)
and 274 ms (2 KiB), with 2/4 SDREAD entries; a hot byte read costs about
0.25 ms and no disk read. These are native instruction/SPI-emulator cycles,
not physical hardware or GUI latency. The two configurations have different
cache budgets (2/4 KiB), so this comparison does not select an optimal page size.
The next comparison must also keep total cache memory constant.

The COM is 771 bytes including request/state/FCB/scan-buffer storage. For
this diagnostic only, its stack is fixed at 3F00h and cache slots at 4000h;
the required address span therefore reaches 4800h/5000h, despite the small
file. This sparse test layout is not the successor editor's final RAM budget.
No editable pages, gap movement, split/merge, undo or Save is implemented in
PG1. The exact existing text before the first SUB is read without newline
normalization; text validation/import policy belongs to the next slices.
