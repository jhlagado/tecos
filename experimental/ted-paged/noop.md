# Unchanged Save without retiring a completed journal

`JSAVE` can now return unchanged after a fresh source fingerprint when its live
accepted document is still the version last verified saved. It leaves the
completed journal pair in place, allocates no completion records and performs
no mutation BDOS calls. This also works with an actual full data area or full
directory. Existing TED and production pins are unchanged.

## Live proof and invalidation

The engine starts `EDDIRTY=1` (unverified for this optimization). Every accepted
insert/delete/replace, including a window spill, sets it to 1 at the common map
publication point. Failed operations do not set it; their accepted document is
unchanged. Equal-byte replacements are conservatively dirty until a complete
comparison proves no change. The flag has no rollover counter.

Only verified source commitment or a complete logical no-op comparison records
`JSBASE` (the 25-byte current source identity), sets `JSYNC=1` and clears the flag.
The optimized path requires the saved identity still equal `IDBASE`, the document
length equal the saved length, valid source/editor/work/user context and no
recovery-required phase. It then runs full `IDVERIFY` against fresh physical
source reads. A mismatch or read/close failure refuses. An out-of-band `IDCAP`
recapture cannot silently bless old document bytes: a changed baseline fails the
saved-identity equality test and falls back to full comparison/preparation.

The flag is an internal validation state, not a user-facing dirty indicator;
initial 1 does not mean loading a source changed its text. `JSYNC` starts zero
on a new process. No document equality is inferred after reset or from filenames.
Future undo/import/root restoration must invalidate this proof when publishing
accepted content. A save caller must spill the editable RAM window before
`JSAVE`, as the existing save contract already requires; unspilled window bytes
are not represented by the core map.

Edited/unknown documents keep the checked retirement, current-source comparison,
journaling and save path. Failed edits can use the old live proof because no
accepted bytes changed. Known degraded-commit replica status remains visible
when an unchanged call defers repair. A later changed Save validates/repairs the
completed pair before reuse. A frozen recovery phase cannot use this path.
There is no cached freshness handoff or assumed source lease: every optimized
call still fingerprints all physical source records.

`JPOPT=0` retains the reference ordering; `JPOPT=1` enables the optimized branch.
Both modes reserve exactly the same code and RAM. The new proof adds one engine
flag plus one synchronization flag and a 25-byte identity snapshot. The live
probe is 13,003 bytes (19,147 including buffers/stack); the combined cold probe
is 14,974 bytes (22,142 including buffers/stack), before window/UI/undo.

## Native comparison and limits

`test/native-noop.mjs` starts independent machines on the same prepared card
shape and completes the same first Save. Only the flag differs for the measured
repeat. PG1/original payload caches are cleared equally and pending fixture
metadata is drained before measurement. Lower ROM caches are not independently
reset. This is a same-binary/total-RAM functional comparison, not hardware or a
statistical latency benchmark. Whole-card hashes and observed mutation BDOS/
sector callbacks check the optimized call's read-only behavior.

| Source length | Reference seconds at 4 MHz | Optimized seconds | Ratio | Optimized source fingerprint records |
| --- | ---: | ---: | ---: | ---: |
| 1,025 | 4.683 | 0.253 | 18.52x | 10 including EOF |
| 65,537 | 54.535 | 21.423 | 2.55x | 514 including EOF |

The optimized measurements have zero source/journal write attempts, zero
mutation BDOS calls and zero physical sector-write callbacks. Reference calls
also write no source data, but perform six mutation calls/eight sector writes
for witness publication and journal deletion. Actual full-card and full-directory
repeat calls succeed without mutation. Changed text still commits, equal-byte
replacement falls back to full comparison, failed edits preserve the proof,
external source changes are detected before retirement, changed baseline/context
is not trusted, and pending replica repair is retained.

The retained run has 12 new native cases. An initial harness run was discarded
after memory exhaustion; fixture pending metadata is now drained and whole-card
equality uses fixed-size hashes instead of generating huge assertion diffs.
No interrupted or failed run is counted as passing evidence.

A 21-second unchanged Save is still a practical performance problem at this
illustrative clock. Changed Save, opening, full-source CRC and whole-index
rebuild need measured redesign. This optimization does not avoid the initial
full comparison, detect semantic undo equality cheaply, claim a production
lease, recover unsaved RAM text or complete W06/W07/W09/W11 gates.

Run with prepared TEC-OS/Node 24:

```sh
node tools/fmtcheck.mjs experimental/ted-paged/js-style.dat
node tools/fmtcheck.mjs experimental/ted-paged/rc-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-noop.mjs
```

Retain prior reports as history; current proof is `evidence/noop.json` and
regressions use the `*-noop.json` reports. Static identities and native byte
oracles are not independent human review or permission to promote the fixture.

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
