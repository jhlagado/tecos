# Localized Save: persisted source-sector cuts

This extends [cold-reader interoperability](vjcold.md) with persisted-sector
faults in cards produced by public `VJSAVE`. The hot localized executable and
separate frozen cold recovery executable are unchanged. This is an explicit
emulator fault model, not hardware power-loss qualification.

## Fault model and byte oracles

The runner observes actual CMD24 writes to the allocated data sectors of
`SOURCE.TXT`. It maps file records through the real directory/block allocation,
including extents, rather than assuming contiguous files or fixed sector numbers.
A complete shadow card tracks the preceding persisted contents after every
noninterrupted sector write. At the selected write, the model persists a prefix
of new bytes with the remaining old bytes, or alternating old/new bytes, and
stops the machine. It does not repair the filesystem, fabricate a journal or
write a source byte outside that selected 512-byte data sector.

Before the first source write, a separate host decoder verifies both prepared
journal headers, CRCs, transaction pins and source/work drive pins, physical lengths and exact
before/after group payloads against flat byte models. The source includes NUL,
a high byte, CRLF, a partial final record and deliberately noncanonical padding.
Successful Save must match every expected physical source byte, including the
specified canonical SUB padding, without converting the logical text.

The baseline determines the actual source-sector write count. Each apply write
is cut with alternating bytes; first and last writes additionally use prefixes
0, 1, 31, 127, 128, 255, 511 and 512. A prefix of 0/512 tests the fully old/new
endpoints; some subsets can equal an endpoint because unchanged bytes are
identical. The report records the actual classification and old/new/persisted
sector hashes rather than calling every cut a genuine mixture.

A third-value byte in the first touched sector must refuse both inspection and
recovery, issue no source writes and leave the entire card unchanged. This
checks the boundary of repair authority: arbitrary damage cannot be repaired
merely by choosing the closest old/new image.

Other selected cuts interrupt a second transaction, live rollback after a real
source write followed by an injected error return, and cold source repair itself.
The second transaction must restore the first saved version, not the initial
original. After a reset during cold repair, two further fresh boots must still
restore and certify the exact source. A 65,537-byte document cuts the partial
final source group beyond the 64-KiB boundary.

Every normal recovery starts a new ROM and loads the separate cold executable.
Only explicit diagnostic owner/sequence/source/work pins are supplied. No hot
root or transaction-ready RAM is reused. Read-only inspection compares the
entire card and forbids mutating file calls. Recovery compares every physical
source byte and hashes the private index, append log, original ledger and keeper
files on both drives. A second fresh recovery must issue zero source-record
writes. Preserving those private files does not reconstruct the unsaved root.

## Retained result

**28 native cases pass**, recorded in `evidence/vjcuts.json`: one completed
baseline, three alternating apply cuts, sixteen first/last prefix cuts, one
unknown-byte refusal, two later-transaction cuts, two live-rollback cuts, two
cold-repair resets and one 65,537-byte partial-final-group cut.

The 1,025-byte baseline performs three actual source-data-sector writes and
completes in 13.777 emulated seconds at 4 MHz. The 65,537-byte torn-final-group
case restores nine physical records in 33.983 seconds, then certifies again
with zero source writes in 19.698 seconds. These single samples establish no
latency budget; full-source checking remains expensive.

The hot load image is unchanged at 31,957 bytes, SHA-256
`151a26854c9f0e057085131df9005ab089304ee3d311d68a9c518bf5adf9314d`.
The separate cold binary remains 13,134 bytes, SHA-256
`f2b03723d16422c13c2f636bbb15e692202379961e8d92c863708eb9377bb19a`.
No assembler source changes are made. Both static source catalogs pass, with
52 localized and 19 cold files and no exceptions; these are static checks, not
additional native cases. The incumbent TED binary and source are unchanged.

## Reproduction and limits

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-vjcuts.mjs
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
node tools/fmtcheck.mjs experimental/ted-paged/rc-style.dat
```

The retained report is `evidence/vjcuts.json`. It identifies both assembled
executables, both source sets, the runner/producer fixture, ROM and the fixture,
machine, filesystem and SD-emulator implementation files. Cycle-derived times
in recovery rows exclude boot/loading and separate inspection. `sourceWrites`
counts 128-byte BDOS writes; recovery `sectors` counts routine entries. Neither
is a hardware throughput measurement or a complete controller-traffic profile.

The model permits only old/new subsets within the selected source data sector.
It does not qualify arbitrary corruption, journal/marker/directory/controller
tears, lost/reordered device writes, physical power loss, automatic session
ownership/discovery, unsaved-root recovery, resize, cleanup, undo/GC, console UI,
independent review or controlled distribution. W06/W07 and the full roadmap
remain open. Existing TED and public bundles are unchanged.
