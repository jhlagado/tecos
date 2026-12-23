# Fresh source identity reference

W06 building block, not completed Save/recovery. `ident.asm` reads the named
source afresh through real BDOS sequential reads. It captures explicit drive,
current user, canonical eleven-byte FCB name, physical record count, first
SUB/logical EOF and CRC32/ISO-HDLC of **all physical bytes**, including padding
and data after SUB. CRC detects accidental changes; it is not an adversarial
identity proof. No cached PG1 bytes substitute for the fresh scan.

`IDCAP` publishes the 25-byte `IDBASE` only after a successful complete scan
and close. Failed recapture preserves an existing baseline. `IDVERIFY` rejects
drive/name/user changes before source open, freshly scans, then compares the
complete identity. `IDERR` reports 0 success, 1 invalid input, 2 I/O, 3 conflict,
5 missing baseline. `IDOK=1` requires success; a failed operation clears it.
Names must already be canonical; wildcards are refused. Input drive is explicit
1..16 and must be mounted. Physical scan sizes >=16 MiB are rejected.

Seventeen native cases verify the target CRC against Node zlib (or an independent
lookup-table oracle on older supported Node), including the canonical CRC check
vector. They cover empty physical/text files, exact 64 KiB, record/extent/SUB
boundaries, opaque bytes, B binding with default A, real-BDOS external writes,
padding-only changes and physical extension without changing logical text,
context conflicts, failed capture/retry and invalid baseline/name. The identity
operations leave the whole card byte-identical; competing writes occur only in
disposable fixtures and use actual ROM services.

The shared-CRC probe's code/state/buffers occupy 776 bytes, plus a reserved 256-byte diagnostic stack.
The table-free CRC reference verifies 64 KiB plus a SUB record in **21.431
emulated seconds at 4 MHz** in the initial 772-byte reference; sharing the CRC
routine gives 21.434 seconds. This is a material Save design cost, not a hardware
measurement or an accepted latency target. Compare a faster CRC at equal RAM
and fuse validation/planning/preparation reads where correctness permits. Avoiding
the full check needs a verified ownership/change-generation mechanism, as W01
requires; do not silently skip it for speed.

This primitive is not yet integrated with editor open/Save/run-return or an
original-record overlay. A completed Save must preserve original span/undo
backing, bind the journal to source identity, implement restart recovery and
handle medium changes. Controller/torn-directory and hardware power-loss claims
remain unqualified.

```sh
node tools/fmtcheck.mjs experimental/ted-paged/id-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=/path/to/tas-host node experimental/ted-paged/test/native-identity.mjs
```

The shared routine now defaults to a checked [planar-table update](crc.md). It
adds 113 code/state bytes and a separately reserved 1-KiB table. The same-binary/
RAM 65,537-byte comparison verifies source in 21.438 versus 11.945 emulated
seconds, retaining all 514 fresh reads. Earlier table-free figures above remain
historical. Current identity regressions are `evidence/identity-crc.json`.
