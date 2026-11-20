# Immutable original-record view reference

W06 building block, not Save or restart recovery. Original spans must keep
reading the bytes seen at open after the named source is updated. `orig.asm`
protects individual original records in an owned append-only `EDIT.OVB` log;
it does not copy the entire source or write source data. Competing source writes
exist only in the disposable native fixtures through an explicit BDOS wrapper.

After PG1 open, EDINIT and source identity capture, `OVINIT` verifies identity
afresh, checks the source against PG1's name/drive/logical length, refuses any
pre-existing backing file, and installs the optional PG1 record provider.
Source and backup FCBs are explicitly bound. A new PGOPEN clears the provider.
`OVBACK` takes an unsigned physical source record number in `OVREC`; callers
must establish fresh source identity/ownership before preparing a batch.
It rejects changed user/work-drive context, closed sessions and out-of-range
records. Error codes are 1 range, 2 I/O/integrity, 3 context, 4 existing/active
workspace and 5 closed.

Each aligned 512-byte backup packet contains:

- Header record: `OVB1`, source record number, original physical-source CRC,
  packet sequence, payload CRC and CRC over the first 28 meaningful header bytes.
- Payload record: all 128 original physical bytes, including any SUB/padding.
- Two reserved records. Reserved bytes are not meaningful recovery state.

Write all four records, close, flush, read back and validate header/payload
before publishing count/tail/filter/cache state. A returned error leaves the
accepted log prefix unchanged; uncommitted private tail bytes may exist and are
overwritten on retry. Old accepted packets are never rewritten. Repeated backup
retains the first original bytes, even after a second source overwrite or a
refresh of the current-source identity baseline.

The 128-byte negative filter uses record number modulo 1024. A clear bit skips
log I/O; collisions require a checked header scan. One verified 128-byte payload
cache accelerates repeated access. A failed/corrupt header cannot be treated as
absence and fall through to a source that may already have changed. The PG1
provider reads the protected payload when present, otherwise the bound source.
Private edits still combine original spans and inserted working bytes normally.

Twenty-four native cases verify whole 64-KiB original views after actual ROM
source overwrites, private insertion beyond 64 KiB, repeated overwrite, identity
refresh, filter collisions above 128 KiB, 129 backups crossing the log's 64-KiB
boundary, source/log read/write/close/flush errors, corrupt returned header/
payload, actual full-card, foreign names, B-backed/A-source access, context
conflicts and closed/reopened source behavior. Corruption injection changes a
returned RAM buffer; it is not physical torn-sector or controller evidence.

The baseline probe is 6157 bytes including code/state/buffers, plus 3328 external
core-buffer bytes and a 256-byte stack: **9741 total**, without window/UI.
Original-view readback is 10.249 emulated seconds unbacked and 11.753 with eight
backups, at 4 MHz. Eight backups take 3.876 seconds to prepare. The 129-backup
linear scan takes **538.803 seconds** to read 64 KiB: this is a serious measured
limitation requiring a lookup redesign before qualification, not an adopted
interactive backend. These are emulator cycles, not physical-card timings.

Counts/filter/root live in RAM. No session or Save recovery follows merely from
the existence of these packets. First-original backups cannot substitute for
the current before-image when rolling back a later Save. Source journal ordering,
rollback/restart, cleanup, undo retention, medium-change detection and physical
directory/controller guarantees remain open. No source-write entry is exposed
by this module. Linear lookup and fixed-RAM alternatives must be measured.

`idcore.asm` and register-only `crc32.asm` are shared with the standalone identity
probe. The retained native reports record actual source/binary hashes. A blank
line added between shared CRC labels was checked by reassembly to produce
exactly the tested target binaries; the format-equivalence addendum retains the
prior CRC source and report hashes. No new native execution is claimed for a
format-only source change.

```sh
node tools/fmtcheck.mjs experimental/ted-paged/ov-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=/path/to/tas-host node experimental/ted-paged/test/native-original.mjs
```
