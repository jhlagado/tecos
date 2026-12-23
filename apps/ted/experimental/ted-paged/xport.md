# Size-changing ordinary-text export reference

This is the first W08 rendering/reference slice. `vxprobe.asm` links the existing
localized owned-text engine and fixed-size source Save with `xport.asm`. The
new `XPORT` entry streams the current document into a new ordinary text file,
closes/flushes it, reopens it, checks its exact physical record count and compares
every output byte against a second native rendering of the same immutable root.

It is **not size-changing Save**: `SOURCE.TXT` keeps its current contents, source
identity is not rebased, and no replacement/rename/delete is attempted. The
output filename is deliberately fixed to diagnostic `A:EXPORT.TXT`, in the
captured current user. This is not a general filename UI or production ownership
protocol. The source and working files remain ordinary source plus private work
state as before; no record headers are introduced into the exported text.

## Interface and ordering

`XPORT` first checks append/read ownership and original-provider bindings, then
freshly verifies the current source. It probes the exact target through directory
search and open before creating anything. A found target is refused. The two
probes cover the selected single false-absence error in the native tests; they
are **not atomic create-if-absent**, an absence certificate under arbitrary
multiple I/O errors, or a concurrent-directory lock. The caller must provide the
experiment's exclusive, stable drive/user/name context. The pinned ROM's make,
like rename, does not enforce destination uniqueness. A future publication
protocol must address that capability explicitly.

After beginning creation, the exporter owns the append busy flag until exit.
It accumulates up to 128 bytes through the existing checked `EDREAD` adapter,
which spans fragmented source/private backing and does not use a whole-document
RAM buffer. Each sequential output write resets DMA because intervening native
reads may change it. Empty output has zero records. Partial final records contain
SUB immediately after the last text byte and SUB through the physical record
end; a record-aligned logical EOF needs no extra record. NUL, high bytes, CRLF,
LF and missing final newline remain unchanged within logical text.

Close and function-48 flush precede reopening. The reopened file must have the
expected 24-bit physical record count, every record must compare exactly,
sequential EOF must follow the last expected record, and readback close/flush
must succeed. A final fresh source identity check is required before reporting
verified output. Source checking before/after is not a filesystem lock.

`XERR=0` indicates this invocation verified its output; ordinary guard errors
are preserved, code 2 covers output I/O/readback mismatch, and code 3 covers a
found destination or identity conflict. `XSTATE` describes this invocation:

| State | Meaning |
| --- | --- |
| 0 | Creation was not attempted |
| 1 | Make was attempted and may have effects; output is unverified |
| 2 | Complete output was closed, flushed and independently rerendered/read back |

State 2 is a RAM result, not a persistent commit/ownership record. On failure,
partial or even complete target files remain in place. The exporter does not
claim ownership sufficient to erase them, and retries refuse a found target.
No general cleanup/retry or reset-discovery service is implemented. Accepted
root, logical length, private tail, cursor and private file bytes are preserved.
On paths it owns, the exporter restores the cursor and releases its busy flag;
it never releases a busy flag held before entry.

## Checks, resources and reproduction

The runner uses independent flat byte models and real ROM BDOS file operations.
It checks canonical empty/partial/aligned files, growing and shrinking edits at
start/middle/end, balanced-size shifting, complete wide-offset exports,
preexisting-file refusal, selected before/after-effect API failures, failed fresh
source checks, actual output data/directory exhaustion and a readback mismatch.
No mutating random source writes, delete, rename or attribute changes are allowed
during export. Every failure retains the accepted document for full byte reads.

A second runner exercises fixed-size source Save followed by growing export in
the same load image, then reads the current and two retained roots completely.
This checks the newly occupied address gap against the frozen journal/original
provider integration. It is selected regression evidence, not a complete repeat
of all historical fault suites.

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-xport.mjs
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-xlink.mjs
node tools/fmtcheck.mjs experimental/ted-paged/x-style.dat
```

Reports are retained as `evidence/xport.json` and `evidence/xlink.json`, with exact
source, runner, fixture, load-image and ROM hashes. Times are single guest-cycle
samples divided by 4 MHz, including both source checks, output close/flush and
complete native readback, but excluding opening the editing session, making the
edits, ROM boot/loading and the separate host byte-oracle/retained-read calls.
`actualCardSectorWrites` counts actual CMD24 callbacks across all file/metadata
writes during export; it is not just output data writes. BDOS counts and their
128-byte output record writes remain separate. No physical board timing or
accepted latency budget is implied.

## Measured reference result

Both retained reports pass: **44 export cases plus two linked Save/export
regressions**. The linked cases require actual source writes and nonzero
original-record backups before growing export, then compare all three retained
root versions. Their 64-KiB changed source Save takes 50.176 seconds and the
subsequent growing export 90.040 seconds; these are different workloads from
the table below, not an equal-workload strategy comparison.

The export matrix passes **44 native cases**. It includes three complete
wide-offset byte comparisons with net growth of five bytes across the source
size boundary. The reference is deliberately not adopted as the normal Save
path: its full verification/rendering passes remain expensive.

| Source bytes → exported logical bytes | Physical output bytes | Output record writes | Actual whole-card CMD24 writes | Seconds at 4 MHz |
| --- | ---: | ---: | ---: | ---: |
| 65,536 → 65,541 | 65,664 | 513 | 523 | 89.818568 |
| 131,072 → 131,077 | 131,200 | 1,025 | 1,043 | 179.029079 |
| 262,144 → 262,149 | 262,272 | 2,049 | 2,083 | 359.856730 |

These are full new-file export costs, not comparable selective-save changes or
hardware timings. Actual CMD24 traffic is about four times the physical output
byte count, including metadata/repeated sector persistence. Application record
writes alone would hide that cost. Equal-budget suffix/replacement comparisons
must retain the same verification and failure obligations.

The exporter occupies **606 code/state bytes** at `5D00H..5F5DH` and a separate
**128-byte verification buffer** at `6700H..677FH`. Both are in previously unused
gaps of the hot layout, disjoint from original hints, CRC table and journal
buffers. Reserved live code/state/arenas rise from 26,460 to **27,194 bytes**;
load-image length stays 31,957 bytes because these gaps were already zero-filled.
The new image SHA-256 is
`e9999806fd3bd84f8b2b32dcc540169c879080a1b988872cacb666b4b56dfac7`.
The original hot and cold probes remain unchanged. Static checks pass for 54
catalogued files without exceptions. This does not qualify worst-case stack,
console memory maps or interactive integration.

## Remaining W08 work

The [native rename capability audit](renparts.md) now checks split directory
partitions. The [replacement implementation brief](replace-next.md) defines
persistent intent, native inspection, ordered moves and original-view binding;
those are requirements, not implemented source replacement.

Compare suffix updating with this complete-to-new-file reference at equal total
RAM and identical final text. Design persistent replacement ownership/intent,
source freshness, old-source/original-backing preservation and cold recovery
before changing source allocation or names. Qualify multi-extent transitions,
partial creation, false absence, full space/directory, repeated restart and
commit/cleanup uncertainty without assuming atomic rename or directory writes.
Then integrate safe shrinking and growing Save; export alone does not satisfy
that gate. Unsaved-session reopen, undo/GC, required consoles, ordinary-tool
compatibility runs, hardware, independent review and distribution remain open.
Existing TED and public bundles are unchanged.
