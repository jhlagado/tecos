# Live fixed-size journaled Save

`src/jsprobe.asm` combines the edit engine, immutable original view and the
first real source transaction. This is an exported-entry native test fixture,
not an interactive editor or a distributed replacement for TED. Existing TED,
its binary and all production build pins are unchanged.

The supported transaction keeps both logical length and physical record count
fixed. `JPREP` refuses size changes, source identity conflicts, read-only source
and foreign journal names before source mutation. It reads **current saved
source** for before-images; EDREAD still reads the initial immutable original
plus accepted insertion spans. `IDBASE` advances only after verified commitment;
original identity and original backups do not advance.

Each changed aligned 512-byte logical source group gets a 1536-byte packet:
a checked 512-byte group header and complete before/after images. Only existing
128-byte records are written, including physical neighboring bytes; a final
short group is never extended. A logically unchanged Save preserves physical
padding. A changed Save canonicalizes a partial final logical record with SUB
padding; later physical records retain their bytes. Other bytes and text
conventions remain untouched.

Two `EDIT.JA0`/`EDIT.JA1` copies each contain a 512-byte prepared header, all
packets and a 512-byte terminal slot. The complete prepared files are closed,
flushed and read back before any source write. Touched original records are
also backed up and verified before preparation is published. A successful
source close/flush and fresh complete source scan precede a bound commit marker.
A checked successful marker close/flush/readback is the live commit point.
The checksum is CRC32 for accidental damage detection, not authentication.

A source write/close/flush failure before the terminal phase replays current
before-images, drains and verifies the complete prior source, then records an
abort receipt. Accepted edits and the immutable original remain readable. If
rollback cannot be verified, destructive retry freezes. If the first terminal
write/barrier is uncertain, no blind rollback is allowed; recovery is required.
One successfully drained and checked commit copy permits completed Save with
cleanup pending when the second marker copy fails. A later changed/unsynchronized Save repairs, checks and retires this session's
terminal journal pair before name reuse. A synchronized unchanged repeat instead
uses the fresh-source proof in [noop.md](noop.md) and retains the pair.

`JERR`: 0 success, 1 outside fixed-size scope, 2 I/O, 3 identity/context conflict,
4 busy/foreign, 5 closed, 6 recovery required, 7 journal integrity, 8 read-only.
`JRESULT`: 1 unchanged, 2 committed, 3 failed but verified restored, 4 uncertain.
`JDEGRADE=1` records completed commitment with the second marker unqualified.
Callers must preserve error/results and must not bypass the freeze with lower
level exports. An unsuccessful preparation may leave private files; name reuse
then refuses them. Automatic lifecycle/reclamation is not implemented.

## Native evidence and limits

Run with a prepared TEC-OS tree (Node 24 for the zlib CRC oracle):

```sh
node tools/fmtcheck.mjs experimental/ted-paged/js-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-save.mjs
```

The runner prepares the initial card, then uses real native ROM file operations,
including competing writes and directory exhaustion. Host inspection decodes
both serialized journal copies and compares their checksums/before/after bytes
against an independent byte model. It is not an independent human review.
Retained results and exact source/runner/ROM hashes are in `evidence/save.json`.
Fixture imports print a zero-test Node summary; explicit native assertion cases
are counted separately in that report.

This is **live-session API-error qualification**, including errors returned after
real operations took effect. It does not prove restart recovery, physical
persistence after a failed barrier, atomic sectors, filesystem directory
power-loss safety, controller behavior or hardware timing. A separate [cold fixture](cold.md) now validates and repairs selected persisted
states across fresh boots with explicit fixture pins. FCB/drive/user binding
for the entire edit lifecycle, production session ownership, size-changing
transactions, full interruption/failure matrices and independent review remain
open. The fixed nonce is a diagnostic default, not a production
session ownership protocol. Recovery must not infer ownership from filenames.

The current source guard, preparation/comparison and final verification scan
whole-file data. Selective source writes therefore do **not** imply fast saves.
First measurements put sparse 64 KiB Save near 98 emulated seconds at 4 MHz,
and unchanged second Save near 58 seconds including journal retirement. These
are unacceptable as an adopted interactive design; no latency target or hardware
result is claimed. Retain this checked implementation as the correctness
baseline while comparing equal-RAM CRC acceleration, fused passes, localized
indexing and a verified source ownership/change-generation mechanism. A failed
freshness check cannot be skipped to obtain better timing.

RAM for the current 11163-byte combined probe includes 3328 external core-buffer
bytes, 2560 journal-buffer bytes, 2048 external hint bytes, 1024 CRC-table bytes
and 256 stack bytes: 20379 reserved
bytes total, before editable-window/UI/undo state. Sparse addresses extend to
7400h including the CRC table; this is not the final editor memory map. The earlier W05 record-packet
proposal is not the group writer's budget. [Actual group accounting](group-cost.md)
now checks successful file/allocation/write counts; full failure storage bounds
and production admission/reservation remain open before W06/W07 qualification.

[Retirement hardening](retirement.md) adds checked mate-only repair and explicit
sector-cut tests. Current 31-case Save regression is retained separately in
`evidence/save-retire.json`; `save.json` preserves the original run.

[Durable completion records](witness.md) are now published before deleting the
journal pair. Current Save regression is `evidence/save-witness.json`; prior
reports retain their original source and binary identities.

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
