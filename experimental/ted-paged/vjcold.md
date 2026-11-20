# Cold reader checks for the localized Save writer

The new runner produces transactions with `vjprobe.asm` and boots the separate,
unchanged `rprobe.asm` recovery executable against the resulting card. The
localized writer's high code and relocated buffers are not linked into recovery.
This checks their on-disk interoperability with the existing journal parser,
source reconstruction, repair and completion-witness reader.

No live editor root, original count, current identity or transaction-ready state
is copied into recovery. Each cold machine asserts those baseline fields are
zero. The caller supplies the fixture's expected nonce/sequence, source name/
drive/user context and work drive B. This is explicit diagnostic pinning, not
automatic transaction discovery or a production session-ownership protocol.

## Producer, independent decoding and boundaries

The producer opens the localized document, makes balanced-size edits and calls
the public `VJSAVE` wrapper. A host decoder independently validates both journal
header CRCs, before/after source CRCs, lengths, source/work/transaction pins,
aggregate body CRC, packet CRCs and exact per-group payload bytes against flat
physical before/after models. RAM addresses are not part of the disk format.

Selected process stops occur before apply, after an actual complete source
SD-sector write, before the first terminal receipt and before the second receipt
after the first was fully verified. The card snapshot contains the sectors
observed by the emulator at that point; no source write or marker is fabricated
by host file editing. A sector-stop case must contain a genuine old/new mixture.
These are complete-write/process-boundary snapshots, not arbitrary torn-sector,
controller-cache or physical power-failure simulations.

Other producers complete commit, abort, degraded commitment or journal retirement
to witnesses. A second-transaction case first saves one version and then stops
with a later uncommitted version applied. Cold rollback must restore the latest
saved version, not the immutable initial original.

## Recorded checks and measurements

**23 native cases pass**, retained in `evidence/vjcold.json`. Nine 4-KiB
producer outcomes include prepared, actual mixed source-sector persistence,
applied-but-uncommitted, first verified receipt, normal commit, retired witness,
verified abort, degraded commit and a second uncommitted transaction. A 64-KiB
applied-but-uncommitted case also restores exact source bytes. Other cases cover
four wrong caller pins, unknown touched-group/unaffected bytes, two damaged
committed mates, contradictory valid receipts and four repair errors after effects.

| Card snapshot | Recovery outcome | Source record writes first / second | Seconds at 4 MHz first / second |
| --- | --- | ---: | ---: |
| 4 KiB, prepared / unchanged source | Certify abort | 0 / 0 | 6.092223 / 5.388933 |
| 4 KiB, first complete source-sector write | Restore before, certify abort | 8 / 0 | 7.116423 / 5.388933 |
| 4 KiB, all writes before receipt | Restore before, certify abort | 8 / 0 | 7.116450 / 5.388933 |
| 4 KiB, first verified commit receipt | Preserve commit | 0 / 0 | 5.394318 / 5.394318 |
| 4 KiB, both journals retired to witnesses | Preserve commit | 0 / 0 | 3.559733 / 3.559733 |
| 4 KiB, second transaction before receipt | Restore latest saved version | 8 / 0 | 7.125695 / 5.398562 |
| 64 KiB, all writes before receipt | Restore before, certify abort | 8 / 0 | 32.906184 / 18.947051 |

Timings are single `RCRECOV` guest-cycle samples divided by 4 MHz. They include
inspection/reconstruction, required repair, verification and terminal handling,
but exclude ROM boot/program loading and separate read-only inspection calls.
They are not hardware wall times or statistical distributions. The report's
`sectors` fields count `SDREAD`/`SDWRITE` routine entries, not calibrated physical
controller traffic. Slow full-source verification remains a performance issue.

The hot load image remains **31,957 bytes**, SHA-256
`151a26854c9f0e057085131df9005ab089304ee3d311d68a9c518bf5adf9314d`.
The separate frozen cold binary is **13,134 bytes**, SHA-256
`f2b03723d16422c13c2f636bbb15e692202379961e8d92c863708eb9377bb19a`.
No assembler source changes are made in this slice. Both exact source sets,
runner/producer-fixture and ROM identities are recorded. Existing static catalogs
pass for 52 localized and 19 cold-reader source files without exceptions; these
counts do not represent new source edits or additional native assertion cases.

Every cold inspection compares the entire card byte-for-byte before/after and
forbids mutating BDOS functions. Every successful recovery compares every physical
source byte against the expected saved outcome. Recovery repeats with another
fresh ROM; the second run must issue zero source-record writes.

Working `VINDEX.VXP`, `VLOG.VXP`, `EDIT.OVB` and unrelated keeper files on both
drives are hashed before/after recovery. They remain intact. This preserves
uninterpreted working files; it does not recover their missing in-RAM current
root or make the unsaved document reopenable.

Negative cases change caller pins or introduce unknown bytes inside a touched
group or outside all touched groups. They must refuse without changing the card.
Committed-survivor cases damage one mate header through native BDOS and preserve
that damaged mate while validating the other. Native-generated contradictory
commit/abort receipts refuse. Selected cold API errors after real effects retain
both journals and permit a new fresh-ROM repair attempt.

Native control writes use the cold probe's existing BDOS invocation entry. Host
code prepares initial fixtures and compares/decodes results; it does not repair
the card. All program loading and post-boot file operations use the pinned ROM.

Run from Thorium with the prepared runtime:

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-vjcold.mjs
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
node tools/fmtcheck.mjs experimental/ted-paged/rc-style.dat
```

## Remaining qualification

Follow-up [localized source-sector cuts](vjcuts.md) test selected persisted
old/new subsets during apply, rollback and cold repair. The complete-sector
snapshots above remain historical evidence with their original runner hashes.

This qualifies selected source-file recovery paths for the localized hot writer's
unchanged serialization. No implementation change to the cold reader is claimed.
It does not finish arbitrary source-data tear/reset, directory/controller/power
faults, session ownership/discovery, size-changing Save, original/private-data
reopen/authentication, cleanup, undo/GC, required-console UI, hardware, independent
review or controlled distribution. Working-root recovery and source-file recovery
are separate obligations. Existing TED and public bundles remain unchanged;
W06/W07 and the complete roadmap remain open.
