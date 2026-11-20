# Selective live source-record writes

`JSAVE` now defaults to omitting an existing source record when its complete
checked 128-byte before/after payloads are identical. It still prepares, drains
and validates the same complete group journal copies and backs every valid
original record in a touched group. No file format, freshness check, source
size rule or recovery target policy changes. Incumbent TED and production pins
are unchanged.

## Scope and invariant

`JREPLAY` uses the new path only for its after-image direction with `JSKIP=1`.
After `JREADP` checks the group and both full images, `JSPARSE` compares each
valid record byte-for-byte. Different records go through the existing `JWRITE`;
identical records advance the source record/payload pointers without a write.
The decision uses full verified bytes, not a CRC equality shortcut or a logical
edit hint. Partial final groups never grow to include nonexistent records.

Rollback's before-image direction always uses the full group. Cold repair is
unchanged and writes its selected complete group target after inspection. Thus
an interrupted destructive write does not cause recovery to skip neighbors that
were logically unchanged but share the affected sector. Full physical source
verification remains mandatory after replay. A failed or unknown terminal still
freezes under the existing rules; this optimization grants no source lease.

`JSKIP=0` keeps the group-write reference path in the **same binary and total
RAM**. The implementation adds 95 code/state bytes, including four scalar state
bytes, with no extra external buffer reservation. At the selective-write slice, the live probe is 13,211 bytes
(20,379 with existing buffers/table/stack); combined cold is 15,182 (23,374).
External address span stays 7400h; only 434 low-code bytes remained before the
3E00h guard. Layout redesign is still required for later integration.

## Native checks

`test/native-skip.mjs` compares all 16 dirty-record masks in an existing four-
record group using independent native machines in both modes. It asserts:

- Exactly the expected source record numbers are attempted, and actual SD source
  sector write callbacks match them. A one-record edit takes one write instead
  of four; an entirely dirty group still takes four; unchanged text takes zero.
- Entire saved physical bytes and accepted-document readback match independent
  byte models. Both modes produce byte-identical complete serialized journals,
  including checked before/after images and terminal receipts.
- A returned error after either the first or last dirty write restores **all**
  four group records, including unchanged neighbors. Accepted text remains
  readable and retry saves successfully with two selective writes.
- A damaged replay packet refuses before any source write. Short final groups,
  including a record beyond 64 KiB, preserve physical length and exact padding.

The source-sector/reset fixture follows the new actual writes. Its small
baseline has five writes rather than nine: the four eliminated callbacks are
no longer interruption boundaries. Every remaining forward source write is cut
with old/new byte subsets and followed by two fresh-ROM recoveries. The big
fixture's sixth actual write targets record 512 beyond 64 KiB. Rollback and cold
repair interruption tests keep complete group recovery. Unknown neighbor damage,
external changes and ambiguous/conflicting receipts still refuse.

The Save returned-status regression now injects its second source-write error
after the last actual dirty record, instead of requesting a fourth write that
no longer occurs. These are explicit boundary changes, not passing an unfired
fault. Both injected errors must be observed. Tests remain selected API/sector/
reset qualification, not arbitrary directory/controller/hardware power loss.

The paired one-record mask sample takes 6.804 versus 6.635 emulated seconds at
4 MHz (about 2.5% faster), with four versus one physical source-sector callbacks.
The all-dirty mask takes 6.818 versus 6.821 seconds: comparison has a small CPU
cost when nothing can be omitted. These deterministic samples include Save's
preparation and verification, exclude boot/load/edit setup, and do not normalize
lower ROM caches independently. They do not claim a four-times whole-Save
speedup or physical hardware timing.

The 21 new cases and 188 relevant regressions pass: 31 Save, 30 cold,
36 retirement, 37 completion-record, 32 source-sector/reset, 12 unchanged-Save
and 10 actual allocation/lifecycle cases. Both affected static manifests pass;
the six host accounting scenarios and 14 invalid inputs also pass. The 32-case
source matrix replaces 36 prior cases because four source-write callbacks were
eliminated, with every remaining forward boundary still interrupted.

## Accounting and limits

`group-cost.mjs` is now `fixed-group-v2`. Successful live source-write count is
the number of physically dirty records. `referenceSourceRecordWrites` and
`rollbackRecordWrites` retain the full valid touched-record count. Allocation,
original backing, complete journal sizes, witness peak and directory counts
are unchanged. The host model still cannot reserve space or authorize mutation.

This reduces source record/sector writes for sparse groups. It does not reduce
journal/backing traffic or dense-save storage and cannot by itself deliver
practical latency. Full-source scans, full index generation and recovery-file
verification remain measured costs. Keep dense replacement/layout alternatives
and checked scan/transfer fusion in the comparison. Existing reports remain
historical and retain their original hashes.

Retained new evidence is `evidence/skip.json`; relevant regressions use
`*-skip.json`. The current cost-boundary checks are `group-cost-skip.json`.
These are independent byte/oracle assertions, not independent human review.

```sh
node tools/fmtcheck.mjs experimental/ted-paged/js-style.dat
node tools/fmtcheck.mjs experimental/ted-paged/rc-style.dat
node experimental/ted-paged/test/group-cost.mjs
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-skip.mjs
```

Production ownership/creation intent, admission/reservation and broad failure
coverage remain open. W08 resizing, W09 undo/lifecycle/blocks, required-console
UI, hardware, independent review and controlled distribution remain separate
roadmap gates. Ordinary source files remain directly readable text.

[Compact hint layout](layout.md) relocates the existing 2-KiB hints to the
cache/insert gap, reducing COM size without increasing total RAM or address
span. Current regressions use `*-layout.json`; prior footprints/hashes remain
historical. The linked window/live/cold probe is still an engine diagnostic.
