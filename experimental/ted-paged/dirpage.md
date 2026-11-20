# Native restarted catalog pages for replacement intent

This W08 slice adds a separate native raw-directory page reader. It is a
primitive for bounded manifest capture/inspection, **not persistent replacement
intent, source Save or native recovery authority**. Existing TED and the hot,
cold and export candidates remain unchanged.

## Why restarting is necessary

`native-dircursor.mjs` uses the unchanged 43-byte BDOS capability probe. It opens
an already allocated writer, starts raw search on a directory with distinguishable
entries, consumes eight slots, writes a record, optionally closes/flushes, then
tries to continue the search. Both source/work-drive combinations are tested.

On the pinned ROM, only the same-drive write without close preserves the expected
next slot. Cross-drive writes lose the position; close/flush ends continuation.
Six of eight continuation attempts therefore fail the expected-next-slot check.
Every complete fresh raw restart still reproduces the entire directory exactly.
A file FCB does not imply an independent directory search cursor. This rejects
an unqualified search-next/write/search-next manifest loop.

## Native `DPREAD` interface

`dprobe.asm` combines the frozen BDOS invocation probe with `dirpage.asm`.
`DPREAD` accepts explicit `DPDRIVE=1/2`, zero-based word `DPFIRST` and word
`DPCOUNT=1..16`. It returns `DPERR=0` and `DPN=DPCOUNT` only after the complete
requested page is copied to `DPOUT`. Each entry is exactly 32 raw directory bytes,
including deleted slots and all user areas. `DPTOTAL` reports DRM+1.

The routine selects the source drive, checks the resident DPB pointer and a
nonzero total of at most 4096 slots, validates the requested range, and starts a
new raw search every time. It skips to the requested first slot and checks the
returned slot modulo four, status and count while copying. A page ending at
DRM+1 must also observe exact normal EOF. This is checked enumeration, not
validation of file ownership, extent maps, content fingerprints or attributes.

The caller's logical default drive is restored before publication. A returned
restore error leaves `DPPEND=1` and publishes `DPN=0`, even if the restore actually
completed. The next call must resolve that pending context before inspecting new
parameters; an invalid request cannot bypass cleanup. Repeated restore failure
blocks new scanning. An existing busy flag is refused without releasing it.

| Result | Meaning |
| --- | --- |
| `DPERR=0`, expected nonzero `DPN`, no pending cleanup | Page is available |
| `DPERR=1`, `DPN=0` | Unsupported drive/count/geometry or invalid range |
| `DPERR=2`, `DPN=0` | Read/setup/order/EOF/restore failure |
| `DPERR=4`, `DPN=0` | Caller already owns the busy flag |

A failed read can leave an untrusted prefix in the buffer. Callers must check
status/count and never consume that prefix. DMA is clobbered; the API does not
pretend to restore a DMA address that BDOS cannot query. The implementation is
currently limited to A/B and resident DPB pointers at or above 8000H on the pinned
ROM. Broader platform/address qualification is open.

The helper issues no mutating file calls. Tests compare the whole card before
and after each page. The pipeline drains its writer before the next page; this
is not a promise to suppress ROM housekeeping of arbitrary caller-pending writes.

## Fixed memory and capture pipeline

The standalone probe reserves a 512-byte stack, 128-byte raw DMA at
`4500H..457FH` and 512-byte output at `4600H..47FFH`. Code/state is guarded below
the stack reserve. The host-driven pipeline uses an additional 36-byte writer
FCB and reuses the DMA buffer after each completed page. Both request profiles
reserve the same complete 512-byte output buffer. These addresses overlap other
candidates' arenas; no naive live-editor link is claimed.

`native-dirpipe.mjs` alternates native page calls with actual native random
writes and close/flush to a **trusted fixture-preallocated other-drive file**.
A subsequent native random read compares every captured record; a separate
host oracle also compares the complete source volume and captured bytes/tail.
The target is not a serialized journal and is not automatically discovered or
owned by the new helper. The loop/policy remains in the host driver.

Restarting makes capture robust against shared search state, but rescanning
from slot zero for every page is quadratic in directory size. Larger requests
reduce that cost and the number of per-page durability barriers. This remains
a conservative reference; it is not a selected practical intent writer.

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-dirpage.mjs
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-dirpipe.mjs
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-dircursor.mjs
node tools/fmtcheck.mjs experimental/ted-paged/d-style.dat
```

Reports are `evidence/dirpage.json`, `evidence/dirpipe.json` and
`evidence/dircursor.json`, with exact source, runner, binary, ROM and runtime
implementation hashes. Pipeline timings are single guest-cycle samples divided
by 4 MHz. They include native page calls, caller file operations and per-page
close/flush, excluding boot/setup and the separate final readback/oracle pass.
`actualCardSectorWrites` counts CMD24 callbacks across all card writes, not just
output data records. These are not hardware times or a whole replacement-Save
measurement.

## Retained checks and measurements

The retained runs pass **32 native page cases**, **four native page/write
pipeline cases** and **eight cursor characterization cases**. Full catalogs
include 256 slots on A and 512 on B. Page tests cover all bytes, unaligned and
last-slot requests, invalid inputs, before/after-effect setup/read failures,
early silent EOF, wrong slot order, excess final slots, pending/restoration
failures and busy ownership.

| Catalog | Slots per request | Search calls | Pipeline seconds at 4 MHz | Actual card sector writes |
| --- | ---: | ---: | ---: | ---: |
| A → preallocated B | 4 | 8,321 | 30.770698 | 128 |
| A → preallocated B | 16 | 2,177 | 12.259179 | 80 |
| B → preallocated A | 4 | 33,025 | 109.739268 | 256 |
| B → preallocated A | 16 | 8,449 | 40.542094 | 160 |

At equal RAM, the larger requests reduce these single-sample pipeline costs by
60.2%/63.1%, and actual card writes by 37.5%. The B result still rejects treating
restarted capture as an efficient final writer. The source/target roles and
catalog sizes differ between A/B; this is not a same-geometry drive comparison.

The new probe contains **504 bytes** of code/state, SHA-256
`3254a532bdb61c1d49dd7eef67ba6e1cbdf96c5a65ebc0c3dd1674bb76ce8da3`.
With 640 buffer and 512 stack bytes it reserves **1,656 bytes**; the pipeline's
extra writer FCB raises its corresponding budget to **1,692 bytes**. These are
standalone totals, not additions already fitted into the full editor. Static
checks pass for three declared source files without exceptions.

The same-drive single-write cursor result suggests a further comparison:
preallocate/certify complete journal extents, write a catalog body within one
already-open extent without close during enumeration, then seal/flush/read back
only after the raw scan ends. It must be tested across all records and extent
boundaries, metadata stability and failures; the single-record capability does
not qualify this algorithm. Catalog size/header placement and multiple copies
must not silently introduce an extent transition that destroys the cursor.

## Next obligations

[Replacement intent work](replace-next.md) still needs autonomous native capture,
versioned serialization, checked owner/sequence/name/geometry bindings, fresh
source/output identity, allocation/alias validation, dual-copy preparation and
native cold inspection. A sequence of pages is not an atomic catalog snapshot;
exclusive context and complete verification before source mutation remain required.
Same-volume journal allocation changes must be accounted for explicitly. No new
rename, source replacement, persistent cleanup, unsaved-root recovery, required
console, hardware, review or distribution gate is completed by this slice.
