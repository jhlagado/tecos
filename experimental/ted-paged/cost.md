# Save cost and reservation reference

W05 compares ordinary-text output strategies before source mutation. The
native record planner supplies classification, logical source/target lengths,
first difference and changed/output records. `cost.mjs` is a **design-time host
model**, not a native Save implementation or a writer authorization token.
Fifty-two native-plan/layout/drive combinations cover all thirteen planning
cases on same/separate A/B drives, with exact-capacity and invalid-input checks.

Both layouts below are historical proposals whose recovery protocol remains
unproved. They do **not** describe the implemented group writer. Its separately
checked [actual allocation model](group-cost.md) includes current-before/after
groups, retained original packets and completion-witness peak allocation.

The proposal comparison remains:

| Private file | Split markers | Append markers |
| --- | --- | --- |
| Two journal copies | Each has 512-byte header and one 512-byte packet per affected record | Each also reserves distinct 512-byte prepared/commit groups |
| State markers | Four separate 512-byte files | Included in the journals; no rewrite of earlier state groups is intended |
| Original-view backing | One 512-byte packet per first-overwritten record, conservatively every changed record | Same |
| Original-view map | Four-byte pointer per original physical record, 128-byte paged I/O | Same |

Packets have room for record identity, physical before/after bytes and checksums;
this model does not establish their serialization, checksums, torn-write
coverage or recovery validity. Allocation rounding does not establish that
particular state groups occupy independently durable physical sectors.

The model rounds **each file separately** using the observed DPB block/extent
sizes. It counts new directory entries, including zero-length files, and gives
no credit for existing private capacity or for deleting the original source.
Source/work requirements are combined only when they name the same drive.
For changed partial-record text, selective-write estimates include a canonical
EOF-record allowance unless the native stream proves that record is already
changed. Logical-byte equality alone does not prove physical SUB padding is
canonical. This allowance is conservative until preparation reads real padding.
Live undo/block backing already consumes free space; it cannot be credited as
reclaimable merely because the current document does not reference it.

Candidates include selective changed records, the affected suffix, and complete
replacement. Replacement budgets the new file while retaining the old source
as original/undo backing; it requires a separately proven multi-extent recovery
protocol. Suffix growth includes additional source allocation; shrink and growth
rollback cannot assume the unavailable BDOS 99 truncate service. Equal final
length alone does not qualify a stable-offset path.

Logical transfer counts separately list fresh source validation, before-images,
accepted-text fetches, private writes/readback, journal replay, source writes and
final verification. Minimum close/flush pairs and replacement directory-entry
renames are explicit. These are not physical-sector upper bounds or complete
latency predictions: allocation, directory scanning, cache/flush amplification,
failed-operation recovery and controller behavior must be measured in the final
writer. Already measured planning cycles are kept separately.

## Native allocation checks

`resv.asm` is a 927-byte native reservation probe, including FCBs, counters and
one 128-byte fixed-DMA buffer. Reserve another 256 bytes for its diagnostic
stack. It reads actual physical source size, free records and selected DPB,
restores the logical default drive, and refuses a changed drive/user context.
BDOS 35's normal `00FFh` completion is distinguished from high-byte errors.

`RRESERVE` accepts up to eight requested record counts. It checks every private
name before creation, writes only owned `RSV0.$$$`…`RSV7.$$$` files, checks
close/flush, then reads every byte back. Source data remains unchanged. Success
means allocated, zero-filled and verified space; these bytes are **not valid
journals**. Failed reservations retain partial owned files for inspection;
cleanup/lifecycle belongs to W09 and cannot delete foreign files.

Nine allocation/timing cases match predicted block and directory-entry counts,
including a 512-record affected set across many extents. Twelve failure cases
cover foreign names, full data area, full directory, returned open/create/write/
close/flush/read failures, oversize and changed drive/user context. Free blocks
alone do not guarantee available directory entries or a successful reservation.

For a 64-KiB source plus its physical SUB record, one changed record needs 53
logical private records in either layout. Allocation is **18 KiB vs 10 KiB** on
A (2-KiB blocks), and **32 KiB vs 16 KiB** on B (4-KiB blocks). On B, native
reservation/readback drops from 4.969 to 4.135 emulated seconds at 4 MHz, with
77 vs 65 SDWRITE routine entries. Actual hardware latency is unmeasured.

For 512 changed records, append-layout allocation is 798720 bytes and the
zero-fill/readback reservation costs 485.765 emulated seconds, with 6267
SDWRITE entries. This rejects any assumption that sparse-record journaling is
automatically economical for dense edits. Keep complete replacement in the
comparison. A final writer should populate actual journal packets while
reserving, rather than mandate an extra zero-fill pass plus a second write;
the probe measures the reservation reference, not final Save speed.

```sh
TECOS=/path/to/tec-os TECOS_TAS_HOST=/path/to/tas-host node experimental/ted-paged/test/native-saveplan.mjs build/ted-paged/saveplan-space.json
node experimental/ted-paged/test/save-cost.mjs
node tools/fmtcheck.mjs experimental/ted-paged/resv-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=/path/to/tas-host node experimental/ted-paged/test/native-reserve.mjs
```
