# Cold fixed-size source recovery

`src/rprobe.asm` adds disk-derived inspection and repair to the live journaled
Save fixture. It is not a public command or automatic session restart. Recovery
requires explicit caller pins: `RCSEQ`, nonzero `RCNONCE`, `IDDRIVE`/`IDNAME`,
current user and `JWORK`. Test pins are supplied independently by the fixture,
not adopted from whichever file happens to have an expected private filename.
A production persistent session-ownership protocol remains W09 work.

`RCINSPEC` performs **no card mutation**. It opens both named journal copies,
checks CRCs, schema bounds, source/context/transaction pins, complete ordered
packet bodies and exact physical file sizes. Checksummed incompatible headers
or contradictory valid commit/abort receipts refuse recovery. Receipts are
checked independently of their copy's body: a damaged payload must not hide a
valid commitment or a contradiction. A matching fully checked mate can supply
the bound body. A copy with a
bad checksum can be unavailable; actual I/O errors stop rather than becoming
absence. An ordinary missing file is distinguished from an xxFFh disk error.

Two complete copies with blank terminal slots permit a rollback decision. One
surviving valid commit or abort receipt can select its bound target despite an
unavailable mate. If a copy is unavailable and there is no surviving terminal
receipt, the missing copy might have recorded commitment: inspection reports
uncertainty. A nonblank invalid marker with no surviving valid receipt requires
[exact-snapshot certification](sourcecuts.md) or remains frozen if source is mixed. This is intentionally conservative; the expected transaction pin alone
cannot prove that lost terminal information was never committed.

The inspector reads every current physical source record without using live
`IDBASE`, PG1 cached text, accepted edit roots or the current first-SUB length.
For touched groups, every current byte must equal its before or after value.
It reconstructs both complete virtual source CRCs from the checked journal plus
unaffected current groups. Both must match the pinned header; changes outside
touched groups and unknown touched bytes refuse repair. Physical record count
must match too. This is a non-adversarial integrity/ownership model, not a
cryptographic proof of identity. An external edit that exactly reproduces a
journal's old/new byte is intrinsically indistinguishable; independent session
ownership and invalidation rules remain necessary.

`RCACTION`: 1 uncommitted/restore before, 2 committed/finish after, 3 abort receipt/
restore before. Action 3 does not assert that the current source is already old.
`JERR` uses the live fixture's statuses, including 3 conflict, 6 uncertainty and
7 invalid/no valid journal. Inspection does not make an uncertain case writable.

`RCRECOV` first performs all inspection. It writes only checked existing source
records from the selected valid journal, closes/flushes and verifies complete
source CRC, physical count and logical EOF. A source that already exactly matches
the selected target needs no source write. An uncommitted rollback writes and
checks bound abort receipts only after source verification (or an already exact
before-state). Existing valid commit/abort receipts are retained without
rewriting them. Any repair/barrier/verification failure preserves journals and
returns recovery-required; fresh inspection determines the retry.

The recovered source is ordinary text. The original backup and private edit
files remain untouched; this does **not** reopen an unsaved editing session,
recover volatile accepted edits, reclaim scratch or authorize deleting journals.

## Qualification scope

Run with prepared TEC-OS and Node 24:

```sh
node tools/fmtcheck.mjs experimental/ted-paged/rc-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-cold.mjs
```

The runner boots a new machine from the persisted card bytes, reloads the
candidate and proves live source/edit/transaction roots start empty. Inspection
is repeated with byte-identical card assertions and no mutation BDOS calls.
Repair runs through two fresh ROM boots; the second recovery must write zero
source records. Selected checkpoints include prepared, fully applied but
uncommitted, committed, partial old/new source, a later transaction, damaged/
missing copies, conflicting receipts, unexpected source bytes and repair API
errors reported after real effects. Fixture source/journal changes after boot
also use native BDOS; the host never repairs the filesystem.

These are selected persisted-state/process-reset and API-error tests. The
manually constructed old/new source mixtures are not a physical raw-SD torn-write
experiment. This does not qualify interruption at every publication boundary,
raw sector timing, arbitrary byte damage, directory-sector tearing, neighboring
file damage, controller persistence or hardware power loss. A valid marker
observed on a fresh emulator boot is evidence for this persisted-card model,
not proof of a physical controller's flush semantics.

[Live retirement](retirement.md) now preserves the verified receipt and has
selected allocated marker-sector cut qualification. Raw source-data-sector and
arbitrary directory/controller faults remain separate work. [Completion records](witness.md) now verify the exact source after both journals
are deleted; production ownership and private creation intent remain open. Full
allocation/failure matrices, changed Save on a full data area, W08 resizing,
production lifecycle, independent review and promotion remain open.

The current combined probe is 13,134 bytes; external buffers/table/hints total 9,984 bytes
(core 3,328 + journal 2,560 + cold 1,024 + CRC 1,024 + hints 2,048), plus 256 stack = 23,374 reserved bytes
before window/UI/undo. The diagnostic address span extends to 7400h including the CRC table. Cold
validation scans full source data and CRCs; it is a correctness baseline with
known efficiency costs, not the selected final interactive design.

Retained initial `cold.json` functional-case samples (illustrative 4 MHz, excluding boot and
program load; lower ROM caches not normalized):

| Operation | Emulated seconds | Source record writes | SDREAD / SDWRITE entries |
| --- | ---: | ---: | ---: |
| Inspect 65,537-byte prepared source | 41.483 | 0 | 161 / 0 |
| Restore applied 8,193-byte source and abort receipt | 17.246 | 13 | 49 / 24 |
| Second fresh-boot recovery of that restored source | 12.467 | 0 | 46 / 0 |

These full scans and checks are still costly. Neither sparse source writes nor
zero writes on repeated recovery establish practical interactive latency.

Current helper regressions are retained in `evidence/cold-retire.json` (30 cases);
`evidence/cold.json` preserves the earlier exact source/binary run.

Current witness-enabled helper regression is `evidence/cold-witness.json`. The
explicit-pin completion fallback and its limits are described in [witness.md](witness.md).

[Source-sector qualification](sourcecuts.md) adds the exact-snapshot receipt rule
and valid-but-unbound terminal refusal. Current regressions are retained as
`cold-sourcecuts.json`, `retire-sourcecuts.json` and `witness-sourcecuts.json`.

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
