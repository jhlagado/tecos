# Hot fixed-size Save from the localized document

The separate `vjprobe.asm` connects the localized owned-text map and original
record provider to the existing hot journal, rollback and completion-witness
code. `VJSAVE` can now update the ordinary source through native TEC-OS file
operations without writing the whole document for a small edit. Logical length
and physical record count must stay fixed. Existing TED, earlier probes and
public bundles are unchanged. This is an exported-entry diagnostic, not a public
interactive editor or qualified general Save/recovery implementation.

## Save contract and read adaptation

`VJSAVE` checks append/provider ownership and refuses an existing append or
read scope. It holds `VAACT` during the transaction, then releases only the flag
it acquired. The read-only internal `EDREAD` adapter uses `VTREAD` under that
ownership; public `VAREAD` continues to refuse reentry. The adapter accumulates
up to 128 contiguous logical bytes across span and backing-record boundaries,
restores input position and withholds the entire accumulated result on error.
Save also restores the caller's original position on success or failure.

The localized engine does not maintain the mature engine's `EDDIRTY` flag.
Using that flag for fast no-op detection would silently miss later edits.
The wrapper therefore forces `JPOPT=0` and a dirty comparison request for every
Save. An unchanged document is established by the complete verified comparison;
only then can it return no-op. Raw `JSAVE` and other low-level diagnostic entries
are not supported application alternatives to this wrapper.

The hot transaction still freshly validates the latest saved source, prepares
current before/after images of touched 512-byte groups, certifies both journal
copies, protects first-original records, applies eligible source records and
verifies the resulting whole physical source before commitment. Initial
original snapshots and latest-saved rollback before-images remain separate.
The working root/private log are not rebased or discarded by Save, preserving
retained roots and later edits. Size-changing documents refuse before source
writes; this slice does not implement append/truncate/rename transactions.

The existing `JSKIP` policy is compared at equal binary/RAM: zero writes all
valid records in dirty groups; one skips unchanged records. Neither rewrites
unaffected groups. Private journal/original/witness writes and full-source
verification still contribute to total cost. No atomic physical sector, rename
or directory update assumption is introduced.

## Actual native evidence

**52 native cases pass**: 25 transaction cases in `evidence/vjsave.json` and
27 adapter/layout cases in `evidence/vjread.json`. They are explicit native
assertions, not the imported Node fixture's zero-test summary or the older host
suite. Reports retain exact source, runner, fixture, ROM and load-image hashes.

The main cases compare every physical source byte after first commit, unchanged
Save and a later changed commit on 4/64-KiB documents. They read complete accepted
and retained-root streams against independent byte models after source changes.
A deliberately stale clean flag cannot suppress a later edit. Partial/empty/
record-aligned cases check exact first-SUB and physical padding behavior.

Selected prepare/read/backup failures make zero source writes and retain all
accepted logical bytes. Apply failures roll back to the **latest saved source**,
retaining the newer accepted document. First-marker uncertainty freezes retry;
verified first-copy commitment permits the existing degraded-success path and
subsequent retirement. Real full working media, foreign journal names, existing
ownership and size-change refusal are covered. Foreign files are preserved.

The adapter suite creates a fragmented source/private map and checks complete
128-byte aggregation, endpoints, invalid requests and whole-result withholding
on metadata/source/private read failure, including a failure after earlier bytes
have already accumulated. It checks selected read-buffer and stack canaries
through a fragmented Save, and verifies every declared live interval is disjoint.
These are selected status/returned-effect cases, not arbitrary physical cuts or
independent human review.

The fixture permits physical source changes only through named native `VJSAVE`
or the existing control entry. Every test separately compares the whole actual
source with an independent expected result; other calls retain the unchanged
source sentinel. No host filesystem rewrite stands in for a source transaction.

## Complete-operation timing and traffic limits

Guest cycles divided by 4 MHz; single functional samples, not hardware wall
time or distributions. Timings include the complete wrapper transaction,
freshness, comparison, preparation, apply/verification and applicable retirement.
Setup, edits and subsequent oracle reads are excluded. Lower ROM caches are
warmed, not independently normalized. Both policies pay the same memory budget.

| Source / policy | First Save seconds / source record writes | Unchanged Save seconds / source writes | Later Save seconds / source record writes |
| --- | ---: | ---: | ---: |
| 4 KiB, all valid records | 12.829654 / 8 | 4.436804 / 0 | 12.746908 / 8 |
| 4 KiB, skip unchanged | 12.550928 / 3 | 4.436804 / 0 | 12.409625 / 2 |
| 64 KiB, all valid records | 54.554711 / 8 | 34.280539 / 0 | 53.906868 / 8 |
| 64 KiB, skip unchanged | 54.276000 / 3 | 34.280539 / 0 | 53.569265 / 2 |

Source record writes are 128-byte BDOS calls, not total controller-sector
traffic. Private/journal/witness writes, directory updates and repeated source
reads are additional. The inherited report field `nodeWrites` counts aggregate
BDOS random writes in this fixture, not just metadata nodes. The separate
`sourceWrites` field identifies the source FCB.

The first 64-KiB sample reduces source calls 8→3 but time only about **0.5%**.
The later sample reduces 8→2 with about **0.6%** improvement. Zero source writes
still cost 34.28 seconds for unchanged Save with verified comparison/retirement.
**These costs reject practical adoption.** Continue measuring source/private/
journal/controller traffic and total read/verification cost; fewer source writes
alone do not establish practical Save performance. A root-aware no-op design
must preserve freshness and transaction ownership before enabling the old shortcut.

## Disjoint RAM and high code

The original marker buffer conflicted with original-record hints. `vjlayout.asm`
relocates journal buffers to `5000H..59FFH`. A copy of original-provider source
moves its packet/filter/cache declarations into external RAM without changing
the algorithm or disk serialization. Frozen journal algorithms remain unchanged;
`vjio.asm` moves only buffer constants into the early layout include so forward
constant definitions are known to TAS.

| Region | Use |
| --- | --- |
| `0100H..3B31H` | 14,898 bytes low code/state |
| `3D00H..3EFFH` | 512-byte reserved stack |
| Existing sparse `4000H..487FH` arenas | Node/path/structural/text/append input and record buffers |
| `4A00H..4A7FH` | Fixture writer DMA, 128 bytes |
| `4B00H..4B7FH` | Read accumulation, 128 bytes |
| `5000H..59FFH` | Five 512-byte journal buffers |
| `5A00H..5BFFH` | Original packet, 512 bytes |
| `5C00H..5C7FH`, `5C80H..5CFFH` | Original filter/cache, 128 bytes each |
| `6800H..6FFFH` | Original lookup hints, 2,048 bytes |
| `7000H..73FFH` | CRC table, 1,024 bytes |
| `7400H..7DD4H` | 2,517 bytes high code/state |

Live code/state totals **17,415 bytes**, external arenas **9,045 bytes**:
**26,460 total reserved bytes**. The contiguous **31,957-byte load image** also
contains zero-filled address gaps; its length is not the live-code count.
Load-image SHA-256 is
`151a26854c9f0e057085131df9005ab089304ee3d311d68a9c518bf5adf9314d`.
Low-code/stack and high-code/8000H guards are enabled. Static checking covers
52 sources without exceptions. Selected canaries and interval checks do not
prove worst-case stack or platform-specific memory compatibility.

The window, admission diagnostic and cold parser/repair are not linked here.
Their prior addresses cannot simply be added: the old window overlaps these
journal buffers. Repack/share only with explicit lifetime proof and equal-budget
measurements before integrating an interactive editor.

Run serially from Thorium:

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-vjsave.mjs
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-vjread.mjs
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
```

## Remaining gates

The separate [cold-reader compatibility checks](vjcold.md) now exercise selected
transactions produced by this linked executable, with a fresh recovery process.
Cold code is still not linked into this hot probe; preserved formats alone are
not a substitute for broader recovery qualification. Source-data tear/reset, directory/controller/power faults, private/session
ownership, cleanup/retry, complete capacity accounting, undo/GC, size-changing
Save, larger Save qualification, required-console UI, hardware performance,
independent review and controlled distribution remain open. Preserve the older
fixed-size reference and complete these gates before promotion. W06/W07 and the
full roadmap remain unfinished despite this first localized source-Save link.

The native reports retain execution-source identity at Thorium `d0a0635`.
A subsequent removal of one final blank line in `vjlayout.asm` is recorded in
`evidence/vjformat.json`: reassembly yields the identical complete load image
with unchanged fixture/ROM identities. This is assembly equivalence, not an
additional native assertion run.
