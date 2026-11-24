# Preserve terminal proof during live retirement

`JRETIRE` previously called the two-copy terminal writer before checking the
whole pair. That could rewrite the only verified receipt while its mate was
still blank or damaged. It could also modify a replaced/foreign mate's terminal
slot before discovering that its header/body did not belong to this transaction.

Retirement now checks user/work-drive binding, both complete headers/bodies,
exact sizes and the live expected header CRC before any marker mutation. The
cached terminal offset must agree with the checked body length. Copy 0 must
still contain the known terminal receipt. A valid contradictory mate receipt
refuses retirement. A checksum-failed or blank mate marker is repairable only
with both bodies checked and copy 0's receipt intact.

Only mate 1 is repaired. `JTERMONE` writes, closes/flushes and reads back that
selected marker; copy 0 is never rewritten. The repaired pair is checked again
before deletion. A healthy pair is already fully verified and goes directly
to deletion without rewriting either marker. Initial Save/abort still uses the
two-copy `JTERMIN`, now built from the single-copy helper.

A changed user or bound work drive refuses retirement before opening foreign
private files. This is not complete W09 lifecycle binding or production nonce
ownership. Invalid/truncated files, unavailable I/O and conflicting receipts
stop deletion; the enclosing Save freezes retry when retirement fails.

## Native and raw-device evidence

`test/native-retire.mjs` uses actual native Save/abort producers. To make a
real degraded live state, the fixture refuses the first mate-marker BDOS write
before effects; abort also injects a source error after the actual operation.
Those setup faults are explicitly distinct from the raw device cuts below.

For retirement, the runner maps the allocated marker record to its physical
sector through read-only CP/M inspection. The pinned SdSpi model invokes its
write callback after each actual 512-byte CMD24 sector update, before reporting
the data response to the CPU. At selected callbacks the fixture persists a
specified old/new byte subset, or deliberately damages marker checksum data,
and abandons the machine immediately. Recovery boots a new ROM instance from
those exact card bytes. No host filesystem routine repairs the card.

The native baseline performs four physical mate-sector writes. Tests cut at
all four with alternating byte selection, and at the first with prefix lengths
0, 1, 19, 255, 511 and 512 plus deliberately damaged checksum data. Both committed
and verified-abort live producers are exercised. The evidence classifies each
persisted sector as old, new, mixed or deliberately damaged; an unchanged/all-old
sample is not mislabeled a torn mixture. Every device callback asserts the
trusted receipt sector is byte-identical. Source and an unrelated binary file
must remain exact; two fresh-ROM recoveries select the proper terminal outcome
and perform no source writes.

The retained 36 cases include 22 device-callback cuts: 8 actual old/new mixtures,
6 all-old, 6 all-new and 2 deliberately damaged marker outcomes.
Other cases refuse changed/foreign headers or bodies, missing trusted receipt,
contradictory valid mate receipt and changed user/drive before receipt writes.
Close/flush/first-deletion errors after real effects retain terminal proof for
cold recovery. The report also retains the last-deletion limitation below.

Run with prepared TEC-OS (the reports record the exact pinned ROM):

```sh
node tools/fmtcheck.mjs experimental/ted-paged/js-style.dat
node tools/fmtcheck.mjs experimental/ted-paged/rc-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-retire.mjs
```

The existing 31 live Save and 30 cold-recovery cases are rerun after the helper
change. Retain the original `save.json`/`cold.json` evidence as history; current
regressions use `save-retire.json`/`cold-retire.json`, with retirement-specific
cases in `retire.json`. The current combined probe is 13,134 bytes; external
buffers/table/hints and stack add 10,240 bytes (23,374 reserved bytes before window/UI/undo).
The live-only probe is 11,163 bytes, 20,379 including buffers/table/hints/stack. The
native instruction/SPI samples are not physical hardware or statistical latency.

## Boundaries still open

This qualifies selected persisted allocated **marker-data sector** byte mixtures
and process resets at device callbacks. It does not qualify arbitrary directory
tearing, file allocation corruption, raw source-data-sector faults, controller
persistence, hardware power loss or every native interruption boundary. The
card model's successful response/flush is not proof of a real controller's
persistence contract. No production or independent-review gate is complete.

The earlier `retire.json` report demonstrates the last-deletion gap: source is
correct but both receipts can be absent after an error. [Completion witnesses](witness.md)
now close that selected case before deletion; `retire-witness.json` reruns the
36 cases with completion proof. Production ownership/creation intent and safe
partial-file reclamation remain open. Source completion is not unsaved-session
recovery or a physical power-loss guarantee.

In the earlier `retire.json` run, for the 1,025-byte source fixture, healthy retirement takes 12,517,317
cycles (3.129 emulated seconds at 4 MHz), with zero journal/source record-write
attempts. Degraded retirement takes 25,572,507 cycles (6.393 seconds) and four
journal record writes/four physical mate-sector writes, with no source writes.
These are single functional samples, not accepted latency budgets. The sparse
64 KiB first Save still takes 97.809 seconds; unchanged second Save including
healthy retirement takes 57.731 seconds. Avoiding unnecessary marker writes
addresses this correctness path, not the full-scan performance problem.

Current cold-only source-sector regressions are `retire-sourcecuts.json`; earlier
retirement evidence remains unchanged. See [sourcecuts.md](sourcecuts.md).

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
