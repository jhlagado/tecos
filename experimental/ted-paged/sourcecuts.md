# Source-sector interruption qualification

`test/native-sourcecuts.mjs` drives the real fixed-size `JSAVE`, rollback and
cold-recovery paths, with independent ordinary-file byte oracles. Its fixture
includes unchanged NUL/high-byte/CRLF data, cross-record edits and partial EOF.
The prepared journals are decoded against actual current-before and accepted
after bytes before a source write is allowed. Second-Save cuts compare rollback
with the first saved version, not the immutable original.

A read-only CP/M allocation map locates existing source records on actual SD
sectors. The pinned SdSpi CMD24 callback runs after each model sector update and
before its data-response token. At selected writes, the test persists a stated
old/new byte subset and abandons the machine. Recovery boots a new ROM with no
restored transaction/edit roots and runs twice. The second completed recovery
must make zero source-record writes. Source physical count, all source bytes,
physical padding and an unrelated binary file are checked.

The small fixture has nine source-sector writes: four per full touched group
and one for the final existing record. Cuts cover every such write, prefix/
alternating byte subsets, live rollback and a second reset during cold repair.
Selected CPU boundaries cover source verification, first receipt publication and
a verified first commit copy. A separate cut is asserted to hit source record
512 (beyond 64 KiB), with a 65,537-byte logical source and a short final group.

## Certify an exact checked snapshot after an invalid receipt

A single interrupted terminal write happens only after the source is already
verified as a complete before or after snapshot. The earlier cold policy froze
on any nonblank invalid terminal. The new rule preserves that caution for mixed
source while allowing an exact snapshot to be certified without changing text:

- A valid bound commit/abort receipt keeps its existing target-selection policy.
- With no valid receipt, both journal bodies must still be complete and checked.
  Two blank terminals keep the existing uncommitted rollback policy.
- For a nonblank checksum-invalid terminal, inspect every physical source record,
  validate both reconstructed full-source CRCs and require per-byte membership
  in the known before/after images. If the entire source is exactly before,
  record a verified abort without source writes. If it is exactly after, record
  a verified commit without source writes. If it is mixed, freeze.
- A checksum-valid but unexpected/unbound terminal is a conflict, not a torn
  marker to overwrite. Contradictory valid receipts remain conflicts.

`RCINSPEC` stays read-only. `RCACTION` selects before/after, and `RCCERT=1` records
an exact-after certification decision without an initial valid receipt.
`RCRECOV` drains/read-checks the selected new receipt before reporting success;
no existing valid receipt is replaced. The flag describes the inspection path,
not a promise that inspection alone persisted commitment. A second fresh boot
recognizes the bound terminal. This rule does not choose a target for ambiguous
mixed source or unknown touched bytes.

## Preserved refusals and limits

A deliberately damaged unchanged neighbor byte is outside the known old/new
set. Recovery refuses without writing source and retains both checked journals.
A competing real-ROM edit in an unaffected group also refuses before any source
write. Mixed source plus an invalid ambiguous terminal freezes. A correctly
checksummed terminal bound to another transaction refuses mutation. These are
safe refusals, not successful arbitrary-corruption repair claims; a later manual/
owned recovery-to-another-file facility remains possible work.

This is selected persisted source/receipt data-sector and process-reset evidence.
Old/new byte subsets are not arbitrary bit damage, directory-sector tearing,
allocation corruption, controller persistence or hardware power loss. Source
metadata is unchanged in this fixed-size path. The record/sector mapping is
checked, not an assertion of atomic record writes. No hardware, independent
review or promotion gate is completed by these cases. Production session/private
creation ownership and automatic discovery remain open.

Run with prepared TEC-OS and Node 24:

```sh
node tools/fmtcheck.mjs experimental/ted-paged/rc-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-sourcecuts.mjs
```

The report records exact source, binary, runner, ROM, Node and relevant host/
SdSpi helper hashes. Static source identity is separate from independent review.
Earlier reports are retained; helper regressions use `cold-sourcecuts.json`,
`retire-sourcecuts.json` and `witness-sourcecuts.json`. The live Save binary is
unchanged by the cold-only rule and is checked against its prior exact binary.

The cold fixture grows from 14,767 to 14,827 bytes; with existing buffers/stack
it reserves 21,995 bytes before window/UI/undo. Full scans/CRC, per-record physical
write amplification and the current streaming index remain efficiency work.
These single functional cases do not set a hardware or accepted latency budget.

Retained result: 36 new cases plus 30 cold, 36 retirement and 37 completion-record
regressions. The 31-case live Save build remains byte-identical to its prior
qualification. A fresh assembly matches all current recorded cold binaries.

Single functional samples at illustrative 4 MHz, excluding boot/program load:

| Operation | Emulated seconds | Source record writes/attempts |
| --- | ---: | ---: |
| Complete small (1,025-byte) fixture Save | 19.582 | 9 |
| Restore prior 65,537-byte source after final partial-group cut | 67.001 | 13 |
| Second cold recovery of that restored source | 41.689 | 0 |

The small trace also records 104 journal record-write attempts; creation and
original-view/metadata traffic are separate. Four of the nine physical source
writes change no sector bytes. These measured costs are design inputs, not
practical-latency acceptance. Compare logical dirty-record apply masks while
retaining full 512-byte before/after protection and whole-group rollback, plus
equal-RAM CRC/bulk-I/O strategies. The source format stays ordinary text.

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
