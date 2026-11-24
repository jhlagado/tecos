# Native diagnostic reservation creation

`DCCREATE` now creates the diagnostic catalog reservation using native BDOS
services. It consumes the [creation preflight](dalloc.md), allocates the complete
fixed-profile file, checks persisted size/map and initialized bytes, audits block
ownership, then writes and freshly verifies the typed DCB1 reservation header.
This closes the native creation gap for this diagnostic file. It does not create
prepared replacement intent or authorize a source rename, overwrite or deletion.

## Contract and ordering

The caller supplies explicit `DPDRIVE=1/2`, a nonzero `DSNONCE` and `DSSEQ`, and
`DCMODE=0/1`. The current user is queried and preserved. Only the pinned A/B
layouts are supported. One exclusive, quiescent caller must retain control from
absence checking through completion; these routines do not implement a lock
against another filesystem actor. Pending default-drive cleanup is completed
before creation, and the original default is restored before reported success.
DMA is clobbered. Existing busy owners are preserved.

1. Validate inputs and run the complete native `DACHECK`: exact-name absence,
   complete raw directory/allocation checks, resident ALV/free-space agreement,
   writable context, one free slot and five free blocks. A preexisting current-
   user `CATALOG.DAT` refuses, including an empty file or a valid reservation.
   The same name in another user area remains a distinct file.
2. Create the name with BDOS 22. Mark the operation uncertain before entering
   MAKE, because a returned error can occur after effects. Never delete a partial
   file or infer ownership from its spelling.
3. Random-write zeros either to every record (`DCMODE=0`) or to the first record
   of each allocation block (`DCMODE=1`). Include the final header record. Close
   and flush, reopen, check exact physical size and mapped body capacity, reread
   every initialized record and require every byte zero. Close/flush/reopen again.
4. Build the DCB1 header in RAM using the caller identity and checked geometry.
   Internally call the complete [ownership audit](dguard.md) against that fresh
   creation proof. Require exactly one owner entry, the exact five-block map and
   no other live reference to any body/header block before writing the cookie.
5. Write the header, close and flush. Invoke `DGPREP` to reopen and validate the
   persisted header CRC/identity/shape and audit ownership again. Only then, and
   after successful context restoration, publish `DCOK=1`, `DCSTATE=4`.

The reservation body is 64/128 records on A/B, plus one header record; both
layouts allocate five blocks and one physical directory entry. B exercises its
EXM=1 entry at random record 128. The DCB1 format remains unchanged: flag byte 7
is zero and denotes reservation only. A valid cookie does **not** certify the
catalog body, a transaction manifest, recovery permission or successful Save.
`DSREADY=1` and `DSGOOD=0` distinguish reservation from captured-body proof.
Subsequent `DGCAP` overwrites and verifies the entire body; `DGCHECK` separately
rechecks it after a fresh boot.

Block-start allocation does not scrub untouched records inside newly allocated
blocks. They can contain old free-space bytes. No body consumer may treat those
bytes as a captured catalog until complete capture/readback passes. Full filling
provides stronger zero-initialization, at extra I/O; it is retained as a measured
comparison. Neither policy reserves less physical storage.

| Field | Meaning |
| --- | --- |
| `DCOK=1` | This invocation completed verified reservation creation |
| `DCSTATE=0` | MAKE has not been attempted |
| `DCSTATE=1` | MAKE/allocation may have effects; no valid cookie promised |
| `DCSTATE=2` | Allocation, initialized bytes and ownership checked |
| `DCSTATE=3` | Cookie write attempted; final result uncertain |
| `DCSTATE=4` | Reservation verified and default context restored |

`DCOK` is cleared at each factory entry. Other public helpers have their own
results and do not update `DCOK`. Failure clears body/reservation/audit authority
and releases only owned locks. It preserves any uncertain partial file. A cold
`DGPREP` can accept a fully persisted valid reservation after an ambiguous error;
otherwise it refuses. A new factory invocation always refuses an existing name,
regardless of the cold classification. There is no automatic cleanup or reuse.
Errors retain existing `DPERR` codes: 1 inputs/profile, 2 I/O/context, 3 foreign/
structural/readonly, 4 busy and 9 capacity.

## Evidence and efficiency

The retained [native report](evidence/dcreate.json) records **63 native cases**, an independent host
header/CRC/map oracle and preexisting-file preservation checks. Every old live
raw directory entry and complete allocated block on A/B must remain identical;
the non-target volume is also compared completely. Refusals before MAKE compare
the whole card. No host mutation supplies allocation or repairs tested cards.

Coverage includes both modes/layouts, complete capture/cold-check roundtrips,
existing-name refusal, actual zero/four/exact-five free blocks, full directories,
readonly and busy inputs, invalid identities, and user 15 with other-user names.
Selected before/after-effect MAKE, allocation, close, flush, initialized-read,
raw-audit, context-restore and cookie-write/read errors withhold success. Successful
read statuses with corrupted initialized bytes also refuse cookie publication. Selected
stops after actual completed sector writes use a newly booted native classifier
and demonstrate refusal to overwrite an existing partial name. These are bounded
emulator observations, not arbitrary torn-sector/controller/power-loss evidence.
No claim is made that partial allocations can be automatically reclaimed.

| Layout | Mode | Creation seconds at 4 MHz | Record writes | Actual sector writes |
| --- | --- | ---: | ---: | ---: |
| A | Full fill | 8.158217 | 66 | 69 |
| A | Block starts | 3.518011 | 6 | 9 |
| B | Full fill | 21.946876 | 130 | 134 |
| B | Block starts | 12.091575 | 6 | 10 |

Both policies use the same executable, buffers, storage and post-allocation
ownership/header checks. Each rereads every record it initialized; block-start
mode intentionally leaves other body bytes unspecified until capture. Samples
include preflight, native creation, allocation, close/flush, readback, both map
scans, header verification and default restoration. Boot, later catalog capture
and host oracles are excluded. They are guest-cycle samples, not hardware Save
times. Full-fill to block-start creation improves 56.9% on A and 44.9% on B;
the B directory scans still dominate much of the remaining cost.

The linked image is **4,087 bytes**, SHA-256
`7aa2a31c30b928e3158a252cf1749c0d5d88150e83695993b0a4be6e55e5db47`.
The factory adds 605 code/state bytes to the preceding preflight image. Exact
source/runtime/ROM hashes are retained in the JSON report. Static checks cover
eight sources without exceptions. The **6,263-byte** standalone memory budget
includes the image, 640 buffer bytes, 1,024 CRC-table bytes and 512 stack bytes. The bitmap/header/output storage is reused only after
its prior lifetime ends. Full-editor linking and memory fit remain unproven.

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-dcreate.mjs
node tools/fmtcheck.mjs experimental/ted-paged/cr-style.dat
```

The next slice is distinct persistent prepared intent: bind complete old/new
ordinary-file identities and exact owned catalog slots, protect independently
checked copies, then implement a native cold partition inspector before any
source namespace mutation. Existing TED and public bundles are unchanged. W08
remains open, as do lifecycle/undo/GC, required consoles, practical/hardware
budgets, compatibility, independent review and controlled distribution.
