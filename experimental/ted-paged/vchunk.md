# Checked bounded staging for range metadata

The isolated candidate now offers `VQMODE=1` for bounded, checked staging during
`VEDIT`. `VQMODE=0` remains the per-node reference/default. `VQSIZE` selects
1–32 nodes per chunk (default eight); its validated value is captured in
`VQCAP` for the operation. The binary reserves all 32 expected-CRC slots in
both modes. These are metadata operations, not real source/insertion-byte
backing, an interactive editor or a promoted runtime.

## Ownership and publication

The public range entry validates inputs, geometry, context and conservative ID
admission before starting owned interior work. Explicit no-op and whole deletion
still allocate nothing. Whole replacement starts ownership only when its new
leaf is required. Opening a writer is lazy, after the node-ID limit check;
caller payload is preserved across opening.

Trusted internal leaf/branch/join/split/coalescing entries construct inside the
owner operation without re-entering public guards. Public constructors and
selection/seek calls continue to return busy while `VQOWNER` is set, including
between checkpoints when the older phase flag is zero. They do not clear an
outer result/work state. The internal entries are not additional public APIs or
a concurrent/reentrant editor interface.

At a full chunk, the existing close/flush/native-readback barrier checks every
record plus the expected aggregate of first-124-byte payloads. The old root and
document length stay active. The next writer opens only when another node is
needed. A partial last chunk receives the same barrier before final root-length
certification. Ownership remains held through final publication and position
restoration, then is released. Verified earlier chunks cannot authorize an
intermediate public root.

Every generated node still appends one record; this mode does not introduce
reclamation or a persistent root registry. Chunking removes repeated barriers
and reader opens/closes, not the need for admission, durable ownership or undo-
aware compaction.

## Checked provisional reads

The intended node checksum is recorded **before** its write in a bounded
128-byte expected-CRC array. The pending count advances only after a successful
write. Reads of current-chunk IDs use the still-open writer FCB and compare its
returned checksum field against the saved expected value before metadata can
be consumed. Normal node-body CRC, self-ID, shape, range and packed-entry checks
still follow. A changed body with the old checksum fails the body check; a
self-consistent unexpected body with a different checksum fails the expected
identity check first. These checks use the existing noncryptographic CRC32
assumptions; they do not establish collision-proof authentication.

Index/count/capacity checks prevent reading unwritten slots or indexing past the
32-entry table; explicit guard bytes bracket it. Only the current unverified
chunk uses that table. Earlier certified or preexisting nodes retain the
existing CRC-protected known-handle read contract. Final chunk verification
still compares the expected operation/chunk payload digest, rather than trusting
individual CRC codewords with a fixed residue.

Each checkpoint verifies ascending contiguous IDs, leaving the last written
payload in the node buffer and preserving its result handle. Reusing existing
buffers must not overwrite a caller's new payload when a lazy open occurs.
Exact native node-file byte comparisons against the per-node reference test
these contracts, not merely final logical length.

## Failure and context handling

Owned operations recheck captured drive/user context before file I/O. Failed
writes, provisional reads, barriers or final checks retain the accepted root/
length, consume attempted IDs and freeze uncertainty. All owner/count/phase/
writer state is cleared before the public failed operation returns. The range
operation restores its original position and exposes no successful result.

An abort closes an owned writer in the captured user area/drive, then restores
the caller's observed user area. It must not close a same-named foreign-user
file after a context change. Tests seed a foreign workspace under user 7, change
user during a trusted owned component sequence, reject the read before node I/O,
abort safely and check every foreign byte unchanged. Both an open pending chunk
and a completed checkpoint are tested. This is not arbitrary media/session-owner
discovery, concurrent user switching support or restart recovery.

## Declared budget and native verification

Code/state is **7,471 bytes**, up 725 from the previous range slice, including
128 expected-CRC bytes and the guard/state fields. Existing external reservations
remain 256 node buffers, 96 path bytes, 117 structural bytes, 1,024 CRC bytes
and 512 stack: **9,476 reserved bytes**. Both reference/chunk modes use the same
binary and RAM declaration. No document-sized table is introduced. This remains
a sparse standalone layout, not integrated editor/Save RAM accounting.

`test/native-vchunk.mjs` compares the per-node reference with chunks of eight
and 32 on the same original reference and identical 32 patches/32 restores,
all with coalescing enabled. It requires exact node-file bytes after every
operation, independent interval/tree/native mapping checks, prior prefixes and
retained roots. Every new ID must have reached native final-barrier verification
before publication. Cache/model work is excluded from operation samples; ROM
caches are warmed, not independently cold-normalized.

The paired functional observations are:

| Median at 4 MHz | Per node | Chunk 8 | Chunk 32 |
| --- | ---: | ---: | ---: |
| Patch seconds | 6.188974 | 4.563729 | 3.880300 |
| Restore seconds | 7.668134 | 5.571183 | 5.084403 |
| Node writes, both phases | 21 | 21 | 21 |
| Explicit flushes, both phases | 21 | 3 | 1 |
| Patch node reads | 163 | 163 | 163 |
| Restore node reads | 213 | 213 | 213 |

Chunk 32 reduces these patch/restore medians about **37.3%/33.7%**; chunk eight
reduces them about 26.3%/27.3%. Reads/writes and exact stored node bytes stay
unchanged; fewer barriers and provisional-reader opens/closes account for this
particular improvement. Final histories in every profile are 151,552 logical/
allocated bytes, 1,184 records, five directory entries and one live descriptor,
starting from one 128-byte node in a 4-KiB allocation. History is not reclaimed.
This remains a functional metadata benchmark, not a best-budget, real-byte,
working-editor/Save or hardware performance acceptance. Several-second edits
still need practical evaluation and more complete-operation measurements.

Additional checks use actual preexisting records to cross sector/block/extent
boundaries with chunk sizes 1/2/8/32, inspect every expected-CRC slot and guard,
reject unwritten/out-of-range IDs, reject a checksum-valid provisional substitute
before the common node validator, preserve all public busy guards, exercise
foreign-user aborts and snapshot the active capacity. Selected writes/closes/
flushes and provisional/final reads fail before/after effects or return damaged/
unexpected data. Selected persisted-sector old/new-prefix cuts require old
physical prefixes and an unpublished RAM root; no restart/import is inferred.

The new chunk suite passes **248** checks; the focused coalescing-off/on ×
chunk-size 1/8/32 cross-product passes **30** paired model/history checks.
The prior candidate suites pass **1,955** regression checks, plus **32**
legacy-writer characterization checks: **2,265** total reported cases. Reports
are `evidence/vchunk.json`, `vqmode.json` and the nine `*-chunk-ref.json` files.
Each records exact source, runner, shared fixture and ROM identities. Binary
SHA-256 is `d8c89e1cc378979749d280ca723b409f70238d3ecf0e42676dd1e2e02bbbcccc`.
Maximum observed main-suite stack use is 52 bytes and join depth six; neither
is a proven worst-case bound or justification to reduce the 512-byte reserve.

The broad prior candidate suites are rerun with these exact source and fixture
identities. Historical reports stay unchanged. Mature editor/Save source and
incumbent TED are unchanged. Shared test-service builds must initialize serially
before parallel native loops: initial unrestricted startup exposed a shared
`build/svc` output race before tests ran. Those failed starts were discarded;
serialized initialization uses the same native scripts/bytes and changes no
repository build service.

```sh
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-vchunk.mjs
```

## Remaining work

The measured comparison and exact reports accompany the implementation; this
mode is not selected for production merely because metadata checks pass. Attach
real source/insertion backing and compare every materialized byte through
thousands of mixed edits and 64/128/256 KiB growth. Compare complete working-
window/spill/Save operations with equal total RAM and actual allocation/I/O.
Avoid constructing discarded range-split pieces where measurements justify it.

Production space/directory reservation, persistent root/undo ownership,
compaction, qualified source Save/recovery integration, required consoles,
practical/hardware measurements, independent review and controlled distribution
remain open. No public bundle or incumbent editor changes here.
