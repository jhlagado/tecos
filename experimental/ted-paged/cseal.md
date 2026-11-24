# Native persisted catalog seal

`SCSEAL` converts a fully captured diagnostic reservation into a distinct DCS1
catalog seal. `SCCHECK` verifies its persisted body after a fresh boot without
requiring the current directory to match the snapshot. This supplies a checked
input for the future native partition inspector. It does **not** bind source/
output file identities or grant permission to rename, delete or recover files.

The preceding [factory](dcreate.md) creates a reservation; [capture](dstream.md)
checks its body against the current catalog. Its DCB1 header contains no persisted
body fingerprint, and `DGCHECK` depends on current catalog equality. DCS1 records
a body CRC so the original snapshot can remain independently checkable after
names change. These are different contracts and different magic/flag values;
legacy DCB1 readers reject DCS1, and the new checker rejects an unsealed DCB1.

## Format and native operations

DCS1 retains the fixed 64/128-record catalog body and one final header record on
A/B. The complete file still uses five blocks and one physical directory entry.
No allocation, extension or name change is performed while sealing.

| Header bytes | Meaning |
| --- | --- |
| 0–4 | `DCS1`, version 1 |
| 5–7 | Explicit drive, user, sealed flag 1 |
| 8–15 | Caller nonce and sequence, each nonzero 32-bit value |
| 16–21 | Directory slot count, body record count, total file record count |
| 22–25 | CRC32/ISO-HDLC of the complete persisted catalog body |
| 26–36 | Exact canonical 11-byte target name (`CATALOG DAT` in this probe) |
| 37–123 | Required zeros |
| 124–127 | CRC32/ISO-HDLC of header bytes 0–123 |

The harness selects BDOS 45 returned-error mode before calling the probes;
user-facing error-policy integration is still open.
The caller pins `DPDRIVE`, `DSNONCE` and `DSSEQ`; the current user is queried and
preserved. CRC32 detects the tested accidental corruption; it is not a security
signature. There is no automatic session discovery or suffix-based ownership.

`SCSEAL` first invokes the frozen guarded `DGCHECK`: the DCB1 header, current
target allocation ownership, complete persisted body and fresh raw catalog must
all agree. It refuses stale/uncaptured bodies, existing seals and software-readonly
volumes before a header write. Under the exclusive, quiescent caller contract,
it then replaces only the header, closes and flushes, and invokes the new fresh
checker. The only permitted byte differences are in the 128-byte seal header. Native
close does also rewrite an unchanged directory sector in these samples.
Ambiguous failures retain the file; no cleanup or guessed rollback is attempted.

`SCCHECK` freshly queries the A/B DPB profile, opens the explicit file, checks its
exact physical record count and header, and performs the complete current target
[allocation audit](dguard.md). It streams every body record through CRC32. While
reading, it requires exactly one captured owner entry whose complete 32 bytes
match the current audited user/name/attributes/extent/count/block map. This
rejects missing/duplicate captured owners, altered maps and relocation to a new
map even when the body and header CRCs have been recomputed.

The check binds owner entry **bytes/map**, not its current directory slot index.
Unrelated snapshot rows are retained bytes, not declarations independently
validated by this seal checker. It is not a whole-volume fsck or the planned
old/new partition classifier. A renamed source can leave a valid catalog seal;
that fact grants no authority to interpret or resume the rename.

The cold path calls no close, flush, allocation or mutation services. CP/M FCBs
are caller-owned records, not handles requiring release after a read-only scan;
the checker discards its private FCB state. Tests forbid BDOS 16/19/21/22/23/30/
34/48 and compare the complete card before/after every cold check. DMA and shared
scratch are clobbered; default-drive restoration follows the pending-context
protocol, including invalid-request cleanup. Both the outer latch and existing
page lock preserve a preexisting busy owner.

`SCOK=1` is the sole positive result for the current seal/check call. On a sealing
call, `SCSTATE=0` means no header write attempted, 1 means effects are uncertain,
and 2 means final verification/restoration succeeded. Fresh checks use state 0.
Busy refusal can retain the previous state value but clears `SCOK`. Old DCB body/
ready flags are cleared on exit. `DPERR` retains existing codes: 1 caller/profile,
2 I/O/context, 3 foreign/shape/integrity/open refusal, 4 busy. A failed open does
not establish absence and cannot authorize creation or deletion.

## Native evidence and cost

[Retained report](evidence/cseal.json) records **79 native cases** and includes exact image/source/runner/ROM and
runtime identities. The fixtures create and capture both baseline files through
native services before sealing. Independent host oracles check every format
field, both CRCs, complete bodies and unchanged bytes outside the 128-byte header.

Coverage includes native A/B create/capture/seal and repeated fresh checks,
legacy/new format refusal, caller identity/profile errors, high block numbers,
selected header/body corruption, and captured-owner damage with recomputed CRCs.
It also covers current cross-links and relocated target maps, stale/uncaptured
inputs, readonly media, busy owners, selected before/after-effect read/audit/
write/close/flush errors and repeated default-restoration failures. Selected
completed **header-sector** write stops are classified on a fresh boot without
hot success flags. Whole-card comparisons prove cold checks are read-only.

A separate native source-to-prior rename changes the current directory while
the original sealed snapshot remains verifiable. This is a capability check,
not a valid Save protocol or a tested native partition-recovery algorithm.
Arbitrary torn sectors, controller power loss, concurrency and hardware remain
unqualified. Only one sealed copy exists; redundant proof and terminal ordering
are still required before source publication.

| Layout | Seal + fresh verification, seconds at 4 MHz | Record reads | Record writes | Actual sector writes | Fresh cold check, seconds | Cold writes |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| A | 7.354980 | 131 | 1 | 2 | 2.158336 | 0 |
| B | 15.791170 | 259 | 1 | 2 | 8.261809 | 0 |

These are single guest-cycle samples, excluding boot, creation/capture and host
oracles. Repeated checks have different cache context and cost 2.941425/5.873719
seconds on A/B; both samples remain in the report. The checker has a different
contract from current-directory equality, so these numbers are not an equal-
safety speedup claim. Complete Save latency and practical adoption remain open.

Image SHA-256: `d71690d9f023c3ebaaab281b79a39c8db64224affeb18a5817d3e8bd438538ba`.
The image adds 926 code/state bytes to the factory probe. Its 5,013 image bytes,
640 buffer bytes, 1,024 CRC table and 512 stack give **7,189 standalone reserved
bytes**. The 32-byte reconstructed owner uses the existing output arena after
its previous lifetime; no extra buffer is reserved. Full-editor linking/memory
fit remains unproven. Static checks cover ten sources without exceptions.

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-cseal.mjs
node tools/fmtcheck.mjs experimental/ted-paged/cs-style.dat
```

Next: bind freshly verified old/new ordinary-file lengths/content identities,
exact owned slot positions and explicit names into distinct prepared intent;
qualify redundant copies and terminal proof; implement a native read-only
partition inspector before ordered namespace mutation. Existing TED and public
bundles remain unchanged. W08–W12 and the overall roadmap remain open.
