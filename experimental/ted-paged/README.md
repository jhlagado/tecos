# Experimental paged TED

**Close-out, 23 November 2026:** [handover and actual status](HANDOVER.md).
Since then: the editor's Save is the [classic `$$$`/`BAK` Save](clsave.md),
30 KiB in 28 s at 4 MHz with recovery after any reset.
This run is rounded off at my request. The W01–W12 roadmap remains
unfinished; no interactive successor or resizing source Save is released.

Execution order: [W01–W12 work-item roadmap](https://github.com/jhlagado/origo/blob/ted-paged-complete/studies/p2-thorium/stages/ted-paged/roadmap.md).
Current execution evidence: [progress](https://github.com/jhlagado/origo/blob/ted-paged-complete/studies/p2-thorium/stages/ted-paged/progress.md).
W01–W03 cover the contract, platform audit and buffered native window. Saved files stay plain text; block/sector access is the I/O model.

Owner authorization: 18 November 2026. Tracking lives in the
[Origo project plan](https://github.com/jhlagado/origo/blob/ted-paged-io-native/studies/p2-thorium/stages/ted-paged/plan.md). TEC-OS eviction design is parked in
P3 and is not a dependency. Existing `ted/src`, `dist/TED.COM`, build pins and
TDB remain unchanged.

The first slice, PG1, is a native read-only document cache, not a complete new
editor. It uses two LRU slots of 1 or 2 KiB and scans a source to establish its
exact text length. Logical offsets and counters are 32-bit; this prototype
explicitly rejects offsets >=16 MiB. Cache-page IDs are 16-bit. No whole-file
RAM copy is retained. The native program uses real TEC-OS BDOS open/sequential
read/random read; the host only prepares cards and calls exported probe entries.

PG2 now adds the native span-edit prototype described below. A live fixed-size [journaled Save probe](journal.md) and a separate
[cold validation/repair fixture](cold.md) now exist. Full recovery qualification,
[Live retirement hardening](retirement.md) preserves terminal proof during
mate-sector cuts. [Completion witnesses](witness.md) survive deletion of both
journals. [Source-sector interruption checks](sourcecuts.md) cover selected
write/rollback/repair boundaries; persistent creation ownership, reclamation and
interactive integration remain later slices. [Localized writer sector cuts](vjcuts.md)
check selected persisted old/new data-sector subsets with a separate fresh cold
reader. Do not promote the read cache or this editing probe as a complete editor.

A [new-file text export reference](xport.md) now renders growing/shrinking owned
documents and verifies every output byte. It preserves source names/content and
does not yet implement size-changing Save or recoverable replacement.
[Multi-entry rename checks](renparts.md) now characterize split namespaces and
controlled continuation; [replacement intent work](replace-next.md) remains
separate from that capability audit.
[Native catalog pages](dirpage.md) now avoid shared-search-cursor loss with
bounded restarted reads, selected failure checks and equal-RAM capture timings.
Persistent replacement intent remains unimplemented.
A [native same-volume catalog stream](dstream.md) now captures and verifies a
reserved diagnostic body without rescanning each page. Its checked reservation
header is not prepared replacement intent.
[Guarded capture entries](dguard.md) now audit the reservation's complete
allocation against every live directory entry before body writes.
[Native creation](dcreate.md) now certifies the diagnostic reservation; durable
replacement intent remains open.
A [read-only creation preflight](dalloc.md) now proves current-user name absence
and reconciles the complete allocation bitmap before reservation creation. The
factory consumes that gate through allocation/readback and header verification.

Owner clarification, 20 November: read/write efficiency is a continuing design
requirement, not work deferred until the editor functions. Measure native
sequential read/copy baselines before settling the editable-page layout, then
benchmark full document export including close, flush and replacement costs.
Use 64/128/256 KiB workloads and equal total RAM when comparing caches or
transfer buffers. Retain I/O counts, write amplification, temporary storage,
failure behavior and alternatives such as span-based or versioned working
storage. A full sequential export is the safety baseline, not a fixed final
architecture. Save timings below are provisional; no accepted latency target exists yet.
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

## Native I/O baseline and PG2 editing probe

Correctness and data preservation rank first, efficiency second.
`test/native-io.mjs` runs native sequential reads and copies at 64/128/256 KiB,
with 128/512/2048-byte batching but the same reserved 2048-byte buffer. It
observes actual ROM BDOS calls and sector-routine entries, verifies every
successful read and completed output, and measures through close and function
48 flush. It includes failure returns after real I/O, actual disk-full,
existing-target preservation, a partial final record, and fragmented input.
It is a copy-to-new-file baseline, not safe replacement or hardware timing.

`src/edit.asm` combines PG1 with `src/spans.asm`. PG2 references unchanged
source spans and appends inserted bytes to an owned `EDIT.$$$`. A separate
inactive on-disk map is published only after index/data close and flush succeed. Deletions
trim spans without copying the remaining file. Adjacent spans from contiguous
backing bytes merge. W04 streams descriptors through two 128-byte pages and alternates two
owned index files; there is no 64-descriptor RAM ceiling. Each insert accepts at most
1024 bytes; positions/lengths are 32-bit with an explicit <16 MiB bound.

Twenty-seven native assertion cases cover growth beyond 64 KiB, record/page/CRLF
boundaries, full byte comparisons against an independent model, seeded mixed
edits, range rejection and growth beyond 64 descriptors, working-store offsets beyond 64 KiB, existing
workspace preservation, disk-full, returned read/write/close/flush failures
and retry. The original source stays unchanged. These are explicit harness
assertions, not the zero-test summary emitted by imported Node fixtures.

The first correct reader took 39.795 emulated seconds at 4 MHz to validate a
65,557-byte edited document. Bounded range copies from cached pages reduce
that to 10.294 seconds with the same document and correctness checks. Both
results are retained in `evidence/pg2-byte-read.json` and `evidence/pg2.json`.
This is a native-cycle comparison, not host wall time or a physical board test.

This is still a probe called at exported native entry points, not a user
command. PG2 alone has no Save, undo or restart recovery; the active index identity
and accepted counts still live in RAM. Close retains scratch for inspection,
not a recoverable session. Original input ends at the first SUB; direct
insertion rejects SUB and preserves all other bytes. W03's private editable
window coalesces ordinary typing, including a 100-character burst without
BDOS calls. W04 reuses inactive index records, but insertion-store compaction
and persistent version ownership remain work. See [engine contract](engine.md).

With prepared TEC-OS fixtures and their pinned host runner:

```sh
node tools/fmtcheck.mjs experimental/ted-paged/io-style.dat
node tools/fmtcheck.mjs experimental/ted-paged/edit-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=/path/to/tas-host node experimental/ted-paged/test/native-io.mjs
TECOS=/path/to/tec-os TECOS_TAS_HOST=/path/to/tas-host node experimental/ted-paged/test/native-edit.mjs
```

`IO_SMOKE=1` selects a smaller timing matrix; correctness/failure checks still
run. Full I/O results are `build/ted-paged/io.json`; PG2 results are
`build/ted-paged/pg2.json`. Selected results are retained under `evidence/`.

Run the bounded editable window and paged-index probes separately:

```sh
node tools/fmtcheck.mjs experimental/ted-paged/win-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=/path/to/tas-host node experimental/ted-paged/test/native-window.mjs
TECOS=/path/to/tec-os TECOS_TAS_HOST=/path/to/tas-host node experimental/ted-paged/test/native-index.mjs
```

The index stress probe performs 2048 mixed edits with fixed descriptor-buffer
RAM, verifies every final byte, and checks independent index/data failure
boundaries. Its whole-index rebuild is deliberately reported as a performance
limitation rather than adopted silently. Saved documents must remain ordinary
text; neither the index nor working data is a new public document format.

W05 now includes the [read-only record planner](saveplan.md) and design-time
[cost/reservation comparison](cost.md), checked against native allocations on
both A and B. W06 starts with a [fresh physical-source identity primitive](identity.md).
These are references/building blocks; the combined [journaled Save probe](journal.md)
adds live fixed-size transactions. The [cold fixture](cold.md) validates and
repairs selected persisted states; full restart/fault qualification remains open. W06 also has a tested [original-record
view](original.md) that protects individual records before controlled source
overwrites, with a fixed-RAM lookup cache. It is not a source Save entry.
Full roadmap execution status is
kept in Origo, including the measured index/fingerprint performance limits.

[Live unchanged-save proof](noop.md) retains completed journals without mutation
after a fresh full-source fingerprint. Twelve new cases and the `*-noop.json`
regressions retain exact identities. The 65,537-byte comparison improves from
54.535 to 21.423 emulated seconds at 4 MHz with equal binary/RAM; this remains
a performance problem, not practical latency acceptance.

[Actual journal budgets](group-cost.md) now reconcile the implemented file format
with native allocations through preparation, commitment, witness peak and
retirement. Dense Save's roughly ten-times-text private peak and slow CRC/
verification baseline require redesign; historical W05 packet proposals remain
separate comparisons.

[Measured planar CRC](crc.md) keeps the bitwise reference in the same binary
and reserves 1 KiB explicitly for both modes. Source freshness and serialized
checksums stay unchanged. Full source verification improves 21.438 to 11.945
emulated seconds; sparse 65,537-byte Save improves 78.074 to 47.549 seconds.
These are improvements to the baseline, not accepted interactive latency.

[Selective live record replay](skip.md) avoids unchanged source neighbors while
keeping complete recovery images. Same-binary/RAM dirty-mask cases verify source
sector callbacks and all physical bytes; rollback and cold repair keep complete
groups. Journal/backing space is unchanged, and broad qualification remains open.

[Compact hint layout and linked engine](layout.md) move the existing 2-KiB hint
array into the cache/insert gap. Total RAM and the 7400h span stay unchanged;
live/cold COM files shrink by 2,048 bytes. The linked window/live/cold diagnostic
now fits, with native typing/spill/Save/recovery checks and explicit later gates.

[Isolated localized index reference](vindex.md) now checks immutable chunk nodes,
u32 seek and exact-leaf path replacement with retained roots. Forty-seven native
checks pass; general splicing, compaction, full-engine integration and an
equivalent RAM-controlled performance comparison remain open. Its per-node
barriers and retained-node growth are measured reasons not to adopt it yet.

[Whole-path publication comparison](vbatch.md) reduces the isolated candidate's
median replacement sample from 2.119 to 1.564 emulated seconds with one versus
nine explicit flushes, at identical binary/RAM. Node images/growth are unchanged;
packing, general splicing, byte integration and broader qualification stay open.

[Packed immutable leaves](vpack.md) reduce the controlled index median from
1.632 to 0.885 emulated seconds and allocated history from 120 to 32 KiB after
32 updates, at the same binary/RAM. The 43 new/100 regression checks do not
complete general splicing, byte integration, compaction or editor qualification.

[Local descriptor-count edits](vsplice.md) now insert/delete at known boundaries
within a packed leaf, including inclusive insertion EOF and empty roots. Older
roots stay immutable; leaf overflow and nonroot underflow refuse before writes.
General splicing/rebalancing, byte backing and full qualification remain open.

[Structural descriptor edits](vstruct.md) add immutable AVL join, full-leaf
splitting and parent removal/rebalancing. Structural operations use verified
per-node barriers; normal within-leaf changes retain whole-path batching.
Actual text backing, arbitrary byte/range splicing, coalescing and broader
qualification remain open; no incumbent or distribution change.

[Private arbitrary-byte split](vsplit.md) returns verified prefix/suffix roots
without selecting or changing the active document. It adjusts backing-reference
intervals inside spans and rejoins AVL paths, reusing endpoint handles without
allocation. Actual text backing, range composition, coalescing and broader
qualification remain open.

[Atomic range metadata edits](vrange.md) compose byte-range insertion/deletion/
replacement with private splits/joins and optional packing/boundary coalescing.
The paired workload restores one descriptor instead of 65 and saves 7.5% of
allocated history, but its coalescing mode is slower; per-node barriers remain
an adoption blocker. [Same-writer provisional reads](vstaged.md) work on the
pinned ROM as a capability experiment; a checked native staging path is not
implemented. Real text backing and broader qualification remain open.

[Checked bounded staging](vchunk.md) adds an optional owned range-operation mode
with 1–32-node chunks, expected-CRC checks before provisional metadata use and
native close/flush/readback barriers before publication. Public guards stay busy
across checkpoints. The default per-node reference remains available at the same
binary/RAM budget; real text backing and broader qualification remain open.

The separate [read-only byte-backing diagnostic](vtext.md) now follows localized
index references into ordinary source/insertion text files. It validates backing
ranges and supports bounded native reads. Append ownership, source identity,
Save/recovery and integrated editor qualification remain separate open work.

[Optional bounded read caches](vtcache.md) compare a checked immutable-root span
finger and one backing record with the uncached reference at identical RAM.
Mode zero remains the default; complete editor/Save qualification stays open.

[Explicit retained reader scopes](vhread.md) compare backing open/close reuse
with the per-read reference, including final checked cleanup. Retained chunks
remain provisional until end; no Save or incumbent promotion is included.

The separate [owned append candidate](vappend.md) now accepts new RAM text,
verifies private log records before range publication, and preserves accepted
bytes on selected failures. Integration, admission/reclamation and Save stay open.

The [owned-map RAM window](vwwindow.md) now binds the unchanged W03 window to
verified byte appends, with bounded contiguous-read adaptation and a disjoint
16,682-byte declaration. Source Save, lifecycle and full qualification stay open.

The [changed-range spill comparison](vdiff.md) measures whole-window versus
checked prefix/suffix trimming with the same binary and 18,628-byte RAM budget.
Insert/delete/no-op benefits and replacement overhead remain separate evidence;
the default stays whole-window and no production adoption is claimed.

The [optional private-spill space preflight](vspace.md) measures per-file block
and directory rounding before append/index writes. It preserves accepted state
on selected failures, but full directory scans and coarse early refusals make
it unsuitable for default adoption; production admission stays open.

The [single-span budget comparison](vbudget.md) corrects the optional preflight's
nonempty-log refusal and compares a restricted seven-node allocation bound
with conditional directory scan elision. Packed/branch roots keep the coarse
bound; complete production admission and Save qualification remain open.

The [small packed-leaf admission comparison](vleafbd.md) extends the restricted
seven-node bound to validated leaves of at most nine spans, with explicit
count/branch fallbacks and identical RAM. General-tree admission stays open.

The [localized original-record bridge](voriginal.md) now preserves retained
source references across controlled source overwrites and current-identity
refreshes. Source Save remains unconnected; measured 39/77-second opens require
redesign before practical adoption.

The [optional open-pass fusion](vfopen.md) reuses the logical length from fresh
identity capture while retaining both full physical identity scans. Equal-RAM
64/128/256-KiB opens improve about 37%; remaining latency still blocks adoption.

The [localized fixed-size Save link](vjsave.md) now connects the owned map to
hot journal/rollback/witness code, with physical source and retained-root byte
oracles. It uses a checked high-code layout; broader recovery, resize, UI and
practical performance remain unqualified.

[Cold-reader compatibility](vjcold.md) now checks cards produced by the localized
Save link using the separate frozen recovery executable. Selected fresh-boot
source repair passes; unsaved editor-session recovery and broad qualification
remain open.

[Native reservation creation](dcreate.md) now completes the diagnostic factory
through preallocation, persisted readback, map audit and typed-cookie checks.
Block-start allocation reduces A/B sector writes from 69/134 to 9/10 at equal
RAM, preserving uncertain partial files. Prepared intent and source replacement
remain open; a reservation cookie is not a Save receipt.

[A persisted catalog seal](cseal.md) now binds the snapshot body to a distinct
checked header and verifies it on a fresh boot independently of unrelated
current directory changes. The cold path performs no mutating service calls.
Source/output identities, redundant intent and native partition recovery remain
open; a catalog seal does not authorize source publication.

[Proposed old/new identity binding](ribind.md) now checks a sealed/current
catalog fingerprint, global allocation/ALV agreement, dense selected families
and fresh physical identities/rereads without card changes. The result is RAM
only. Full scans cost 41–153 emulated seconds in the representative samples,
rejecting practical adoption; persistent intent and native recovery stay open.

[Recorded requests and pristine inspection](rrecord.md) now persist caller-pinned
old/new identities in single-copy RPI1 metadata and read them on a fresh boot.
All 107 native cases pass. Flag 0 grants no replay authority; redundant proof,
partial-partition recovery and source publication remain open. See the handover
before continuing development.

[Partial-partition inspection](ppart.md) now rebuilds both recorded versions from
exact captured slots and block maps through BIOS record reads, after renames have
split extent zero or later extents across names. All 114 native cases pass with
zero card writes, including native renames stopped mid-way and refusal of two
SOURCE families, aliases, damaged rows and changed content. It classifies the
ordered partition but grants no replay authority; redundant prepared/terminal
proof, native moves and source publication remain open.

[Prepared forward replacement](ppmove.md) now adds the moves. `PPPREP` flags a
pristine request prepared; `PPMOVE` renames old SOURCE to PRIOR and new EXPORT to
SOURCE, re-inspecting after each, and marks the record complete after full
verification. All 56 native cases pass, including a cold resume after every
completed sector write of a move. Editor integration and PRIOR cleanup remain
open.
