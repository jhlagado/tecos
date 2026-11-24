# Read-only byte backing for the localized candidate

This records the `160ebbe` baseline. [Optional bounded caches](vtcache.md) now
provide a same-binary/RAM comparison; mode zero remains the uncached default.

`vtprobe.asm` links the existing metadata candidate with `vtext.asm` as a
separate diagnostic. Existing `vprobe.asm`, its fixture and prior reports stay
unchanged. This slice follows index references into actual ordinary text files;
it does not implement new-byte appending, source Save or a replacement editor.

## API and backing contract

`VTOPEN` requires an initialized metadata workspace in its captured user/drive
context. It scans read-only `A:SOURCE.TXT` and work-drive `INSERT.TXT`, using
private FCBs and one 128-byte scratch buffer. These are fixed diagnostic names,
not a general session/name-allocation API. Both files must already exist. Ready
publishes only after both scans and closes succeed; repeated open returns busy.
No file is created, deleted, renamed or written by the adapter.

Sequential opening reads terminate at first SUB or sequential EOF. Random reads
are not used to discover EOF: on this ROM a missing extent can return status 4.
All other bytes, including mixed CRLF/LF/CR, NUL, high-bit bytes and unterminated
final lines are text. Exact-record EOF needs no SUB; partial files use the normal
CP/M record representation. Positions/lengths are 32-bit with the existing
less-than-16-MiB candidate limit. No record headers enter user text files.

`VTEDIT` accepts the existing `VPOS`, `VECUT`, `VEHAS` and `VSPEC` metadata inputs.
A supplied span must end within its scanned backing length before `VEDIT` can
allocate nodes. It references existing bytes only; there is no RAM-byte insertion
or append writer here. Initialize a root from the scanned source length and use
the checked wrapper for subsequent edits. Direct raw metadata APIs remain trusted
diagnostics and can construct spans with no backing; they are not promoted APIs.

`VTREAD` takes `VPOS` and `VTREQ=1..128`. It returns `VTN` bytes in `VTOUT`, bounded
by the request, current span and backing record. Call repeatedly to consume a
range; the caller advances position. Logical EOF returns zero bytes without
reading a node/backing record. Out-of-range positions and invalid sizes fail.
It checks the returned span's backing end before reading. The full output block
is withheld until backing open/read/close succeeds, so a selected returned error
exposes zero bytes and leaves the previous output buffer unchanged. Accepted
root, document length and requested position are not changed by reading.

This is deliberately an uncached baseline: each chunk seeks through the native
index and opens/reads/closes one backing file. The initial length scan uses
per-byte arithmetic. Neither path is a practical-performance conclusion. There
is no newly allocated document-sized RAM table or whole-file loading requirement.

## Identities, budget and verification

Code/state is **8,133 bytes**, including the existing metadata code and new
FCBs/state. The existing 2,005 external node/path/structural/CRC/stack bytes
plus 256 text scratch/output bytes give **10,394 reserved bytes**, 918 more
than the metadata-only chunk diagnostic. Text buffers occupy `4300H..43FFH`;
this sparse layout is not shared with the mature cache/Save engine. No new
worst-case stack bound or integrated editor headroom claim is made.

The new fixture is separate from the frozen metadata fixture, and links the
same metadata sources plus the two new files. Its source sentinel checks both
physical source and insertion-file bytes after every native call. The native
reader, not a host tree walk, supplies every byte used by the full comparisons.
The independent host model edits flat byte buffers directly.

The suite covers first-SUB and physical EOF, an empty file, exact/partial records,
mixed line terminators/NUL/high-bit bytes, and real 64/128/256 KiB backings. Each
large document receives 32 mixed range edits, with byte probes after every edit
and complete native byte comparisons initially, after 16 edits and after 32.
Source spans and existing insertion-file spans cross record and 64 KiB boundaries.
Invalid backing references refuse before node allocation. Selected returned
backing open/read/close failures are injected both before and after their effects.
A returned raw read is not independently authenticated by this adapter.

The separate guard suite passes 27 cases, including selected opening-scan
failures that withhold ready and succeed on retry without random writes.
See `evidence/vtext.json` and `evidence/vtext-guard.json` for exact source,
runner, fixture, ROM and binary hashes,
case counts and diagnostic read/edit cycle samples. Samples use warmed emulator
state, exclude opening scans and host oracle work, and include native index and
backing I/O. `allRandomReads` counts both index and backing calls, not just nodes.
These are baseline observations, not equal-budget strategy comparisons, console
latency limits or physical-card timings. Historical metadata reports remain
scoped to their original smaller binary; they were not relabelled as byte-backed
regressions of this larger diagnostic.

```sh
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-vtext.mjs
```

The main suite passes **23 reported cases**, including 96 mixed edits across
three large sources; the separate guard suite passes **27**: **50 total**. Binary
SHA-256 is `3cc776fc0c537f8582e081cdb23b6aaee5f811403d71e132342ec3dacd4bef75`.
Exact reports are `evidence/vtext.json` and `evidence/vtext-guard.json` in Thorium.

| Source | Initial full read, seconds | After 16 edits | After 32 edits | Random reads after 32 |
| --- | ---: | ---: | ---: | ---: |
| 64 KiB | 23.641209 | 64.680115 | 96.460495 | 4,387 |
| 128 KiB | 50.064970 | 112.382492 | 171.918394 | 7,774 |
| 256 KiB | 112.272560 | 267.123807 | 357.908054 | 15,731 |

These are complete native byte reads at 4 MHz, not Save times. Final logical
lengths are 65,275 / 130,915 / 262,211 bytes respectively. Repeated index seeks
and file opens/closes make this baseline **unsuitable for adoption**. Compare
sequential span traversal, retained readers and bounded record caching at the
same declared RAM before calling the read path practical. Source opening cost
is excluded, not claimed solved. No regression budget or hardware acceptance
is inferred from these numbers.

## Deliberate limits and next work

The caller must exclude external file/media/session changes. This slice captures
logical lengths, not a durable identity/content fingerprint or immutable before-
image view. A later source change, same-length replacement, raw damaged read or
medium swap is not detected here; it must not be connected to destructive Save.
No reset or fault-recovery claim follows from returned-error cases. A failed
open may leave ROM-internal state uncertain; this is not complete lifecycle
qualification. Read-only files are not a replacement for private append ownership.

Next add an owned insertion backing append path, with SUB rejection, checked
write/readback, allocation bounds and no root publication on failure. Extend
materialized-byte checks to thousands of mixed edits and retained-root/undo views.
Then measure bounded caching/retained readers and complete window/spill/Save
operations at equal total RAM, including allocation and admission costs. Mature
original-view/journal routines need a disjoint integrated memory layout before
reuse. Persistent session identity, undo-aware reclamation, source-change checks,
size-changing Save/recovery, required-console UI, hardware, independent review
and controlled distribution remain open. Incumbent TED stays unchanged.
