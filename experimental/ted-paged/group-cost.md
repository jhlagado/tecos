# Actual fixed-size journal space budget

`group-cost.mjs` accounts for the writer implemented by `JPREP`/`JSAVE`/`JRETIRE`.
It replaces neither `cost.mjs`'s historical proposal comparisons nor native
reservation. It cannot authorize writes, establish ownership or discover a
session. Its caller supplies actual physical record differences, retained
original-record identities, accepted edit-store/index high-water lengths and
explicit per-drive geometry. No source bytes are changed by this host model.

## Format and lifecycle

A changed group consists of up to four existing 128-byte source records. The
current writer backs **every valid original record in that group once**, not
just changed records. It then writes two identical current-before/accepted-after
journal copies. Originals and current-before bytes differ after repeated Saves;
retiring a transaction does not discard session-original backing.

| File | Logical records (128 bytes) | Lifetime |
| --- | ---: | --- |
| Ordinary source | Existing physical count | No growth/truncation in this path |
| `EDIT.$$$`, `EDIT.IXA`, `EDIT.IXB` | Actual accepted-state high-water counts | Supplied separately; no assumed undo reclamation |
| `EDIT.OVB` | 4 per distinct original record backed so far | Retained across Saves |
| Each `EDIT.JA0` / `EDIT.JA1` | 8 + 12 per touched group | 4-record header, 12-record before/after group packets, 4-record terminal |
| Each `EDIT.WT0` / `EDIT.WT1` | 1 | Both checked before journal deletion; retained for completion verification |

Empty owned names still consume directory entries. Round each nonempty file
individually to allocation blocks; directory extents are also per file. The
retirement peak includes **both journals plus both completion records**. Keeping
only the after-deletion footprint would underbudget the first retirement.
Existing valid completion records require writes for the next certificate but
no additional allocation. No unknown or partial file is credited as reusable.

The model begins after any previous completed journal pair has been retired.
It reports before/prepared/committed/retirement-peak/retired states and incremental
allocation/directory demand by drive. Source and edit scratch need not share the
journal/original backing drive. Space on one drive cannot cover another's
requirement. It is not a complete card-capacity bound: other files already
consume free space, and undeclared undo/failed-session data cannot be reclaimed.

Unchanged synchronized repeat Save is separately qualified in [noop.md](noop.md):
it retains any completed pair and requires no allocation. This model does not
attempt to infer that live proof from an empty logical edit list. Its no-change
case starts with no prior journals and preserves any existing witnesses.

## Why text differences alone are insufficient

Input `dirtyRecords` describes **physical before/after differences** after
canonical EOF handling. A tiny replacement in the middle of a partial final
record can also change its padding. An edit across two neighboring groups can
therefore dirty a third EOF group. First-SUB logical length and existing physical
record count are different quantities; beyond-EOF records remain preserved.
Record 512 is valid beyond 64 KiB and counters must not wrap there.

For a 513-record source and one changed full group, new private peak demand is
14 KiB on A (2-KiB blocks): originals 2 KiB, two journals 8 KiB, two witnesses
4 KiB. This excludes already allocated source/edit scratch. The historical group-write reference makes four source writes for one dirty
record. [Selective live replay](skip.md) now writes only physically different
records, while rollback/cold repair retain whole-group restoration. For a short
one-record final group, it backs/writes only that existing record, while keeping
the fixed 12-record serialized journal group size.

For 512 changed source records in 128 groups, journal copies each need 1,544
logical records. New peak private allocation is 663,552 bytes on A or 671,744
on B (4-KiB blocks), excluding source and edit scratch. This is about ten times
the 64-KiB text size. The native comparison below checks the actual B result;
A dense rounding is an explicit model boundary check. This is evidence against
adopting this layout for dense saves without a better qualified path. A complete
new-file replacement remains a candidate, requiring its own safe filesystem
publication/recovery protocol. No unsafe rename shortcut is implied.

## Native verification

`test/native-budget.mjs` uses real ROM file operations, with source/edit scratch
on A and journal/backing on A or B. Read-only allocation inspection observes:

- Preparation immediately before the first source-data write, with original
  source bytes still intact and the journal pair drained/checked.
- Successful commitment, comparing every physical output byte with an independent
  byte model and its CRC with the native source identity.
- The retirement peak immediately before the first journal deletion, after both
  completion records were drained/checked.
- Completed retirement, with both journals absent, source intact and original
  backing/certificates retained.

For every phase, check actual record lengths, allocated block pointers, directory
entries, per-drive free-space deltas, unrelated file preservation and volume
consistency. Count source/journal/original/witness random-record writes separately.
The successful Save performs two times `(journalRecordsEach + 8)` journal record
writes: the extra initial placeholder, final header and commit replacement are
writes beyond the final file length. Each newly backed original costs four more
private record writes. These logical counts are not physical-sector bounds.
SDREAD/SDWRITE counts are routine entries, not independent hardware observations.

Scenarios include two-group edits plus EOF canonicalization, reuse of old backups
with a newly touched group, retained witnesses, no change, empty text, a sparse
change beyond 64 KiB, and a dense 64-KiB replacement. The host checks separately
exercise exact rounding, same/separate-drive allocation, retained originals,
empty-file directory entries and invalid/range-exceeding inputs.

Run with prepared TEC-OS/Node 24:

```sh
node experimental/ted-paged/test/group-cost.mjs
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-budget.mjs
```

The retained 10-case run is `evidence/group-budget.json`, including exact native
source, runner, model, allocation-helper, runtime-helper and ROM identities.
For the dense B case, 512 source-record writes require 3,104 journal-record and
2,048 original-backing record writes, before the two retirement certificate
writes. Actual incremental peak is 671,744 bytes and 23 directory entries on B;
source/edit scratch stay on A. The Save sample takes 893.373 emulated seconds at
4 MHz and explicit retirement another 201.014 seconds. These samples exclude
boot/load and accepted-edit construction; no cache normalization or statistical
latency claim is made. Unchanged engine/native binaries make this a measurement
of the existing baseline, not a new writer implementation.

The 14 invalid-input host cases and explicit size/rounding assertions pass.
The final native matrix also checks that repeated Save both reuses retained
originals and adds four newly touched originals, rather than incorrectly
counting every before-image as a new original backup.

## Limits and next work

This reconciles successful fixed-size transaction allocation, not all W05/W06
qualification. Persistent creation intent, production ownership, pre-existing
partial files, full interruption/directory/controller coverage, retained undo
roots and store compaction remain open. The model checks current random-file/
original-backing limits and refuses impossible inputs; it does not extend those
native limits. The diagnostic work files and source name are not a public format.

The writer materializes and verifies recovery data before mutating source, but
it does not reserve future first-retirement witness capacity in advance. Known
completed source can therefore remain saved with cleanup blocked on a full card;
unchanged repeat Save avoids that mutation as documented separately. Production
admission/reservation must address actual peak allocation, directory capacity and
failure cleanup rather than treating this cost report as a reservation.

Native code/RAM and incumbent TED are unchanged by this accounting slice. Timing
samples describe the existing correctness baseline, not accepted latency or a
hardware result. W08 resizing, undo, console UI, independent review and controlled
distribution remain separate gates.

[Planar CRC](crc.md) adds an explicit 1-KiB RAM reservation and reduces checksum
CPU cost while keeping the file format and fresh scans. Current regressions use
`*-crc.json`; earlier measurements and identities remain historical.

The v2 accounting and current `*-skip.json` evidence distinguish selective live
source writes from full-group reference/rollback counts. Storage sizes above
remain unchanged; earlier reports retain their v1 model/source identities.

[Compact hint layout](layout.md) relocates the existing 2-KiB hints to the
cache/insert gap, reducing COM size without increasing total RAM or address
span. Current regressions use `*-layout.json`; prior footprints/hashes remain
historical. The linked window/live/cold probe is still an engine diagnostic.
