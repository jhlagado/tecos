# Native read-only partial-partition inspector

`PPCHECK` is the read-only inspector named as the next step in the
[close-out handover](HANDOVER.md). It loads one [RPI1 recorded request](rrecord.md),
then rebuilds **both complete recorded versions** from the exact captured
directory slots and block maps, even when extent zero or later extents now sit
under different names. It classifies the namespace against the ordered
replacement policy and refuses unknown, conflicting or damaged states.

It changes nothing on the card. No entry renames, deletes, writes, resumes moves
or grants replay authority. RPI1 flag 0 is still not a prepared certificate.
Redundant prepared/terminal proof, ordered native moves, source publication,
editor integration and practical qualification remain open. Existing TED and
public bundles remain unchanged.

## Why BIOS record reads

The pristine inspector (`RPFRESH`) reads `SOURCE.TXT` and `EXPORT.TXT` by name.
That cannot work once a rename has split a version across two names: BDOS opens
and sequential reads follow one name, and the handover records that close/flush
and cross-drive operations destroy BDOS directory-search continuation.

`PPCHECK` avoids both problems. After the frozen RPI1 metadata load, it reads
every record it needs by **volume record number** through the ROM BIOS jump
table: the current directory, the captured catalog body inside the carrier file,
and every data record of both versions, located through captured block maps.
It makes no name lookup and no directory search during the partition pass, so
it does not depend on BDOS cursor state. It never reaches BIOS `WRITE` or any
mutating BDOS service, so it cannot issue the close-time directory write.

The BIOS path is kept consistent with BDOS explicitly:

- The target drive is bound as the BDOS default first (the existing
  `RPSETUP`/`SCGEOM` path, with pending default restoration), so BIOS `SELDSK`
  names the drive BDOS already has bound. The DPH's DPB pointer must equal the
  BDOS 31 DPB.
- BDOS 26 sets the DMA to the inspector buffer before any BIOS read, so BDOS
  `CURDMA` and the BIOS DMA agree throughout. The caller's DMA is clobbered, as in
  every other entry here.
- The DPB must give SPT 64, OFF 0, BLM matching BSH, and EXM/DSM matching the
  record. Record = track*64+sector is the pinned TEC-OS version 1 mapping; other
  geometries refuse with a range error rather than guessing a translation.
- The final default-drive restore goes through BDOS 14, which rebinds BIOS
  selection when the default differs. A retained case inspects B from default A
  and then searches the default directory, which must find `A:PP.COM`.

Reads use the TEC-OS block cache that BDOS also uses, so they observe the same
bytes. This depends on the pinned ROM's BIOS contract; another ROM is a new
qualification target.

## Ordering

1. Busy/pending checks, as for RPI1. `PPACT` and `RPACT` are both held.
2. `RPREAD`, unchanged: header schema/CRC/pins, captured body structure and
   allocation against the resident vector, exact current carrier slot. This
   already succeeds after native renames, as the RPI1 evidence shows.
3. Rebind geometry and the BIOS path as above.
4. **Partition pass.** For every directory record, read the captured body record
   through the carrier's block map and the current directory record. The
   captured body CRC is recomputed from these BIOS reads and must equal the
   header's. Then, slot by slot:
   - A captured row belongs to the old family if it has the recorded user and
     the exact recorded old name (`SOURCE  TXT`), or to the new family with the
     exact recorded new name (`EXPORT  TXT`). Family membership always comes
     from the captured row, never from current names or suffixes.
   - Every non-family slot, including deleted and other-user slots, must be
     **byte-identical** to its captured slot. This is the strict variant that
     [replace-next](replace-next.md) allows: unrelated catalog changes refuse.
   - A family slot must keep its user, extent, S1/S2, record count and complete
     block map exactly. Only bytes 1–11 may change, and only to the allowed
     destination: old → recorded prior name (`PRIOR   TXT`), new → recorded old
     name (`SOURCE  TXT`). Attribute bits, other names and aliases refuse.
   - Each family slot is indexed by its physical entry number. Repeats refuse.
5. **Classification** of the counts old-under-SOURCE (oS), old-under-PRIOR
   (oP), new-under-EXPORT (nE) and new-under-SOURCE (nS):

   | `PPSTATE` | Meaning | Counts |
   | ---: | --- | --- |
   | 1 | Pristine | oP = 0, nS = 0 |
   | 2 | Old moving to PRIOR | oS > 0, oP > 0, nS = 0 |
   | 3 | Old complete under PRIOR, new unmoved | oS = 0, nS = 0 |
   | 4 | New moving to SOURCE | oS = 0, nE > 0, nS > 0 |
   | 5 | Both moved | oS = 0, nE = 0 |
   | refuse | Two SOURCE families | oS > 0, nS > 0 |

   This encodes "finish old-to-prior before any new-to-source". A visible new
   SOURCE is classified, not treated as a commit receipt.
6. **Version reconstruction.** For old, then new: walk physical entries 0..n−1
   (all must be present), reread each captured row from the carrier body, check
   that all but the last entry are full, and read every record through the
   captured map. CRC32 over every physical record, record count, and logical
   length to the first SUB must equal the persisted tuple in the RPI1 header.

`PPOK=1` and a nonzero `PPSTATE` are reported only after both versions match and
the caller's default drive is restored. On any error both are cleared. `PPCNT`
holds the four counts as diagnostic scratch. `DPERR` keeps the 1 range,
2 I/O/context, 3 foreign/integrity and 4 busy classes.

## Flags

`PPCHECK` accepts an RPI1 record with header flag 0, 1 or 2 and reports it in
`PPFLAG`. The prepared and complete flags are written only by
[the forward mover](ppmove.md); the RPI1 entries still accept flag 0 alone.

## What a result means

A result says that, under the exclusive-caller contract, the current namespace
is one of five recognised ordered partitions of the recorded request and both
recorded versions are intact, byte for byte, at their captured locations.

It does **not** say which forward action is safe now, that a move may resume,
or that any state is committed. Those need the redundant prepared/terminal proof
that this slice does not implement. It also does not certify allocation outside
the captured maps beyond the frozen RPI1 metadata checks, or protect against
controller faults between reads.

## Retained checks and cost

[Native report](evidence/ppart.json) records **114 passing native cases** and pins
exact source, runner, image, ROM and runtime identities. Each card is recorded
natively with `RPWRITE` from independent caller identities before the partition
is constructed. Every `PPCHECK` invocation asserts an unchanged card, zero SD
writes, zero BIOS `WRITE` entries and no BDOS 16/19/21/22/23/30/34/40/45/48
calls. Every case is also classified by an independent host oracle that compares
raw captured/current rows and rebuilds both versions from captured maps; the
native state and all four counts must equal it.

Coverage:

- **All allowed ordered partitions on both EXM layouts** (A: 5+3 entries,
  B: 3+2): pristine, extent zero only moved, last extent only, all later
  extents with extent zero still under SOURCE, sparse old extents, old complete,
  new extent zero or last extent under SOURCE, and both complete. Each is
  inspected twice on the same machine with identical results.
- **Native renames:** BDOS 23 SOURCE→PRIOR and then EXPORT→SOURCE, complete and
  stopped at the first completed directory-sector write. The stopped native
  renames leave genuinely split versions (states 2 and 4) that are recognized
  and fully reconstructed.
- Physically empty old/new files, a B 128/256-KiB pair with new extents 0 and 2
  moved, and user 15 beside other-user SOURCE/PRIOR names.
- **Refusals (error 3):** two SOURCE families (both orders), new extent under
  PRIOR, old extent under the EXPORT alias or an unknown name, renamed extent
  with a read-only attribute, swapped map cells, changed RC/extent/user bytes,
  an unrelated slot renamed, a deleted slot reused as an aliasing PRIOR extent,
  changed content bytes (including padding after SUB), and resealed stored
  CRC/count/length that disagree with the captured-map content.
- Native BIOS read errors at selected reads (1, 2, 3, 70, 200), selected BDOS
  rebind/geometry/DMA errors, invalid inputs, wrong pinned nonce, seven busy
  owners with pending context preserved, and BDOS/BIOS selection consistency
  after inspecting B from default A.

| Layout | Old/new logical bytes | `PPCHECK` seconds | BIOS record reads | `RPFRESH` pristine seconds |
| --- | --- | ---: | ---: | ---: |
| A | 65,537 / 32,769 | 21.944 | 906 | 41.085 |
| B | 65,537 / 32,769 | 30.387 | 1,031 | 47.967 |
| B | 131,073 / 262,145 | 80.906 | 3,344 | — |
| A / B | empty / empty | 4.829 / 13.469 | 130 / 258 | — |

These are single guest-cycle samples at 4 MHz on freshly booted machines,
excluding boot. Partition shape does not change the cost: every accepted shape
reads the same records. Of the A total, 128 reads are the directory/body pass,
8 are captured rows and 770 are data records. The rest of the time is the frozen
RPI1 metadata load. On pristine cards the inspector is 46.6%/36.6% cheaper than
`RPFRESH`, because it reads each data record once by block instead of through two
complete named identity passes. It is still a correctness reference, not a
practical Save path. Actual SD read command counts are not collected.

The inspector's first image was **10,519 bytes**. It now links with the
[forward mover](ppmove.md) in one 10,972-byte image (SHA-256 in the report),
and the 114 cases pass unchanged against it. With the external 640 scratch,
1,024 CRC-table and 512 stack bytes the first image reserved **12,695 bytes**. The inspector adds 1,854 image bytes over RPI1, including
two 128-byte entry tables, a 128-byte captured-record copy and a 128-byte BIOS
buffer. Static checks cover seventeen sources without exceptions. These are
bounded emulator observations on the pinned ROM. They do not qualify arbitrary
controller or power-loss faults, hardware, review or promotion.

## Next

Specify and qualify redundant prepared/terminal proof, so that a recognised
partition can be tied to a permitted forward action. Only then add controlled
native moves that use this inspector before every destructive phase. Measuring
BDOS directory-cursor preservation is no longer a prerequisite for this
inspector, because it does not use BDOS search. It remains relevant to any future
BDOS-based streaming writer. W08 and the overall roadmap remain open.

```sh
TECOS=../tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-ppart.mjs
node tools/fmtcheck.mjs experimental/ted-paged/pp-style.dat
```
