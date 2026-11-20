# Durable source-completion witnesses

`JRETIRE` now publishes and verifies `EDIT.WT0` and `EDIT.WT1` before deleting
either journal. This closes the selected cleanup gap where the last deletion
takes effect but reports an error: cold recovery can confirm completion even
when neither disposable journal remains. Existing TED and production pins are
unchanged. This is a fixed-size native fixture, not a production session owner.

The certificate comes only from the live session's complete checked journals
and bound terminal receipt. It records a source version already verified at
commit or rollback; it does not assume an external actor has left that source
unchanged since. Cold acceptance reads every current physical source record and
requires matching drive/user/name, explicit caller transaction pins, physical
count, logical EOF and full physical CRC32. A mismatch refuses recovery without
writing source. A witness contains no source data and never repairs changed text.

## Compact checked record

Each file contains exactly one 128-byte CP/M record. Separate files occupy
different allocated sectors. At A's 2 KiB allocation size this still consumes
4 KiB and two directory entries; at B's 4 KiB size it consumes 8 KiB. The small
payload reduces transfer work, not CP/M's allocation granularity. Comparing a
single preallocated file with separated slots is later ownership/space work.

| Offset | Field |
| --- | --- |
| 0..3 | `WIT1` magic |
| 4, 5 | Version 1, outcome 1 committed / 2 verified abort |
| 6..18 | Source drive/user/canonical 8.3 name |
| 20..27 | Transaction sequence and owner nonce |
| 28..47 | Physical count, before/after logical lengths and physical CRCs |
| 48..55 | Journal group count and body CRC |
| 56..68 | Original-view owner/count/tail and work drive |
| 72..75 | Original journal header CRC |
| 76..123 | Reserved inherited zero fields |
| 124..127 | CRC32 of the first 124 record bytes |

The record preserves the journal header's relevant first 124 bytes with a
changed magic/outcome and the original header CRC in its reserved field.
Validation also reconstructs the original 512-byte `TJH1` header, restores ready
state, zeros reserved witness/checksum fields and verifies its CRC binding.
Publication checks this representability before writing. Future nonzero header
fields outside this representation require a new format; they cannot silently
lose binding. CRC32 detects accidental damage and is not authentication.

The initial 512-byte-per-copy candidate required four 128-byte BDOS writes
per copy. The retained compact format uses one; the device trace observes one
512-byte write carrying each record. Creation/directory traffic is additional. Host byte-model decoding checks both the compact CRC and complete
reconstructed original header independently with zlib CRC32.

## Ordering and generation handling

1. Validate both journals and the known terminal receipt as in
   [retirement hardening](retirement.md). Refuse changed user/work drive and
   contradictory receipts before mutation.
2. Inspect **both** witness names before creating/updating either. A valid
   existing record must be an identical current certificate or this session's
   immediate predecessor, with matching source context, original owner and
   predecessor target CRC equal to the new transaction's before CRC. Unknown,
   foreign, future or incompatible state refuses reuse.
3. Publish each missing/prior copy with checked close/flush and exact readback.
   Skip any already matching current copy, preserving it while updating its
   mate. Recheck both current records before deleting a journal. Failure retains
   the journal pair; accepted editor data and original view are untouched.
4. Delete/flush disposable journals only after that proof. The next transaction
   can replace the predecessor certificate under the same checked chain rules.

The writer borrows `JPACK` and `JBEFORE` only after all journal bodies are checked;
it does not borrow accepted window/edit buffers. No additional buffer reservation
is needed. The live-only probe is 11,163 bytes (20,379 including buffers/table/hints/stack).
The cold probe is 13,134 bytes (23,374 including buffers/table/hints/stack), before window/UI/
undo. Its diagnostic buffers end at 6E00h; the CRC table extends reservation to 7400h.

## Cold fallback and fault scope

`RCINSPEC` first inspects the journal pair. Only when **both names are absent**
does it use the witnesses. One checksum-valid matching copy can confirm the
exact source if its mate is absent or checksum-damaged. Valid conflicting pins/
generations/outcomes refuse. Actual I/O errors and unexpected sizes stop rather
than becoming ordinary absence. `RCRECOV` returns that verified completion
without source or witness writes; repeat fresh-boot recovery is read-only.
Unexpected present journals are not silently ignored. Full arbitration/cleanup
of partial or stale files and automatic current-transaction discovery are W09
work, not implied by this explicit-pin fallback.

`test/native-witness.mjs` covers commit/abort, both deletions after effects,
allocation/write/close failures, actual full data area and directory, later
transaction reuse/retry, foreign names, stale/conflicting records, one damaged/
missing copy and changed source. Device callbacks persist specified 512-byte
old/new subsets or checksum damage during each witness copy's write; both
journals must still exist, and fresh-ROM source recovery runs twice. A separate
whole-directory-write cut after removing the last journal exercises the fallback;
it does not tear directory metadata. A 65,537-byte case verifies counters/padding
across 64 KiB with both journals deleted.

These are selected emulator/API/data-sector/process-reset cases, not arbitrary
directory/controller/hardware power-loss guarantees. A successful model flush is
not proof of a physical controller's persistence. The fixed diagnostic nonce and
caller pin are not production ownership or session discovery. A failed first
creation may leave a short/unvalidated witness: cold source recovery still uses
retained journals, but cleanup/retry cannot claim that file merely by its name.
Persistent creation intent and safe reclamation remain W09 work.

Root publication consumes space on first retirement. If that space is unavailable,
journals remain and source stays saved; a later Save can be blocked on cleanup.
A synchronized unchanged repeat Save now keeps the pair and verifies fresh source
identity without mutation, including full-card/directory cases; see [noop.md](noop.md).
Initial/edited/unsynchronized Save still uses the complete comparison path. Safe
reservation and lifecycle qualification remain W07/W09 work. No fast/practical Save
claim follows from compact metadata: full-source checks and the measured index
rebuild costs remain efficiency gates.

Run with prepared TEC-OS and Node 24:

```sh
node tools/fmtcheck.mjs experimental/ted-paged/js-style.dat
node tools/fmtcheck.mjs experimental/ted-paged/rc-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-witness.mjs
```

Original `save.json`, `cold.json` and `retire.json` reports remain historical.
Current regressions are retained separately as `save-witness.json`,
`cold-witness.json` and `retire-witness.json`, with new cases in `witness.json`.
Source/runner/ROM/binary identities are explicit; source static checks are not
independent review or permission to promote this fixture as an editor.

The retained run contains 37 new native cases, plus 31 Save, 30 cold and 36
retirement regressions. Of 14 witness-sector cut images, 8 contain actual old/new
mixtures, 2 are all-old, 2 all-new and 2 deliberately damaged. They are labeled
separately in the evidence. Initial private allocations for the 1,025-byte
fixture are measured at 16 KiB before witness publication; a card prepared with
exactly that remaining space reaches actual zero free bytes and rejects witness
allocation while keeping both journals.

Single functional samples at illustrative 4 MHz, excluding boot/program load:

| Operation | Emulated seconds | Source write attempts |
| --- | ---: | ---: |
| Retire completed 65,537-byte source, publish witnesses and delete journals | 4.732 | 0 |
| Cold verify that source from witnesses with both journals absent | 21.917 | 0 |
| Sparse 64 KiB first Save | 97.809 | 16 |
| Unchanged second Save including first witness publication | 58.602 | 0 |

These are unnormalized functional samples, not hardware/statistical latency or
accepted budgets. Compact metadata does not solve the full-scan performance
problem. A future same-RAM comparison must preserve current freshness checks.

The cold-only [source-sector recovery rule](sourcecuts.md) is now qualified
separately; `witness-sourcecuts.json` reruns these 37 cases on the current binary.
Historical `witness.json` retains its exact source identity.

Current-source regressions after [unchanged Save](noop.md) use `*-noop.json`;
earlier reports/timings retain their original identities. Current probe sizes
and unchanged-save behavior are specified in `noop.md`.

[Planar CRC](crc.md) adds an explicit 1-KiB RAM reservation and reduces checksum
CPU cost while keeping the file format and fresh scans. Current regressions use
`*-crc.json`; earlier measurements and identities remain historical.

[Selective live record replay](skip.md) now omits identical before/after source
records while retaining complete journals, rollback and cold repair. Current
combined regressions use `*-skip.json`; prior reports keep their original hashes.

[Compact hint layout](layout.md) relocates the existing 2-KiB hints to the
cache/insert gap, reducing COM size without increasing total RAM or address
span. Current regressions use `*-layout.json`; prior footprints/hashes remain
historical. The linked window/live/cold probe is still an engine diagnostic.
