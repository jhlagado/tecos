# Prepared forward replacement

`PPPREP` and `PPMOVE` complete the name changes of a growing or shrinking Save,
over one [RPI1 recorded request](rrecord.md) and the
[partial-partition inspector](ppart.md). After `PPMOVE` succeeds, `SOURCE` holds
the new version, `PRIOR` holds the old one, and `EXPORT` is gone. Both versions
are read in full once, when the request is recorded; every later step checks
the names and block maps.

A reset at any point is recoverable: a fresh `PPMOVE` finds the recognised
partition and finishes. Nothing is deleted. `PRIOR` stays as the retained old
version. Editor integration, cleanup of `PRIOR`, and engine rebinding remain
open. Existing TED and public bundles are unchanged.

## The record's flag

Header byte 7 of the RPI1 record now carries a lifecycle:

| Flag | Meaning | Written by |
| ---: | --- | --- |
| 0 | Recorded request. No authority to change names | `RPWRITE` |
| 1 | Prepared: the moves are authorised | `PPPREP` |
| 2 | Complete: both moves done and verified | `PPMOVE` |

The RPI1 entries (`RPWRITE`, `RPLOAD`, `RPFRESH`) still accept flag 0 only, so
they refuse a prepared or complete record. `RPHEAD` checks the flag against
`RPFMASK`, which the RPI1 entries set to flag 0 alone. The partition entries
widen it to all three for their own run and restore it afterwards. `PPCHECK`
reports the flag in `PPFLAG`.

## Why one header copy is enough

The handover asked for redundant prepared and terminal proof. This design avoids
needing a second copy by ordering the writes so that losing the header is always
safe:

- The flag 0→1 write happens before any name changes. If it tears, the record
  is unreadable and `PPMOVE` refuses, but the namespace is pristine: `SOURCE` is
  the old version and `EXPORT` the new, both intact. Save has simply not
  happened.
- No header write happens while names are moving. The header stays flag 1, and
  every reset during the moves resumes forward.
- The flag 1→2 write happens after the moves are complete and verified. If it
  tears, the namespace is already complete: `SOURCE` is new and `PRIOR` old.

So a lost header never leaves names in a state that needs the record to
interpret them. That holds under the stated model: a header write lands whole or
leaves an invalid CRC. It does not cover controller faults that corrupt other
sectors.

## Ordering

`PPPREP` runs the inspection. It needs flag 0 and the pristine partition
(state 1). It then writes the header with flag 1, closes and flushes, and
reloads the record to confirm flag 1.

`PPMOVE` runs the inspection, then:

1. Flag 0 refuses: no authority. Flag 2 needs state 5 and changes nothing.
2. With flag 1, in state 1 or 2, it renames `SOURCE` to `PRIOR` (BDOS 23). In
   state 3 or 4 it renames `EXPORT` to `SOURCE`. TEC-OS renames each matching
   entry in turn, so the same call also finishes a partial move. A BDOS 48 flush
   follows each rename.
3. It re-inspects after each rename, and the state must advance. A rename's
   return code is not trusted either way. If the state did not advance, a
   returned error gives `DPERR` 2 and silence gives 3. If it did advance despite
   a returned error, the move counts, because the inspection proved it.
4. Inspections skip the content reread. A rename changes only name bytes, and
   the partition pass proves every other byte of every slot unchanged.
5. At state 5 it writes flag 2 and reloads the record to confirm it.

`PPPREP`, `PPMOVE` and `PPRETIRE` all inspect this way: the partition pass
over the directory and the captured catalog, without reading either version.
The contents were read in full by `RPWRITE`, against the caller's identities.
After it, only directory names and the record's header change, and each pass
proves every block map, record count and unrelated slot as captured, so no
version's blocks can have moved or been reused. This holds under the same
exclusive-caller model: no other program writes the card during a Save, and
controller faults that corrupt other sectors are not covered. `PPCHECK` still
reads both versions in full.

`PPWSTATE` is 0 when nothing was written, 1 when effects may exist, and 2 after
the final write was verified. `PPRENS` counts renames.

## Retained checks and cost

[Native report](evidence/ppmove.json) records **56 passing native cases** with
exact source, runner, image, ROM and runtime identities:

- Prepare and move on both EXM layouts, with host checks that `SOURCE` and
  `PRIOR` hold exactly the new and old bytes, `EXPORT` is gone, and the other
  user's `SOURCE` is untouched. A successful prepare or move changes only the
  directory and the carrier's header record. A repeated `PPMOVE` issues no
  rename and no write.
- Refusals: flag 0, prepare twice, prepare from a split partition, two
  `SOURCE` families, and busy owners. Every one makes no write.
- **A stop after every completed sector write** of a prepare (2 on each drive)
  and of a full move (10 on A, 7 on B), each followed by a cold `PPMOVE` on a
  fresh machine. Every move cut finishes correctly. The prepare cuts showed
  flag 1, since the header lands in the first write.
- Invalid header records (simulated tears) before the moves and after them:
  `PPCHECK` and `PPMOVE` refuse, and the namespace is pristine or complete,
  with both versions intact.
- Resume from split partitions under a prepared record (extent zero, later
  extents, new partly moved, all moved but unmarked).
- Rename and flush errors returned before and after their effects, then a
  fresh `PPMOVE`.
- A B 128/256-KiB pair.

| Layout | Old/new logical bytes | `PPPREP` s | `PPMOVE` s | Sector writes (move) | Repeat `PPMOVE` s |
| --- | --- | ---: | ---: | ---: | ---: |
| A | 65,537 / 32,769 | 7.39 | 15.69 | 10 | 4.83 |
| B | 65,537 / 32,769 | 19.73 | 42.14 | 7 | 13.43 |
| B | 131,073 / 262,145 | 20.26 | 41.17 | — | — |

These are guest-cycle seconds at 4 MHz on freshly booted machines. A move
inspects names three times: at the start and after each rename. None of these
reads either version, so the cost no longer grows with file size. Before this
change each step reread both versions in full: `PPPREP` took 25.34 s and
`PPMOVE` 55.47 s on A, and 87.52 s and 186.98 s for the B 128/256-KiB pair.

The standalone image is **11,056 bytes** (SHA-256 in the report). Static checks
cover eighteen sources without exceptions.

```sh
TECOS=../tec-os TECOS_TAS_HOST=<pinned host> node experimental/ted-paged/test/native-ppmove.mjs
node tools/fmtcheck.mjs experimental/ted-paged/pp-style.dat
```

## Repeated Saves: retirement and the lifecycle

`PPRETIRE` ends a Save. It needs flag 2 and the complete partition, found by
its own inspection. It then deletes `CATALOG.DAT`, flushes, and
checks that a fresh search no longer finds it. `PRIOR` stays as the backup of
the version before the Save. The next Save deletes that backup first, as an
editor replaces its `.BAK`, because binding a new request requires `PRIOR` to
be absent. A stop after retirement's one directory write leaves `SOURCE` new,
`PRIOR` old and no record; a later `PPRETIRE` refuses (there is no record) and
changes nothing, and the next Save works from there.

A full Save is then, all through native entries:

1. delete the previous `PRIOR` backup, if there is one;
2. write `EXPORT.TXT` (supplied by the host in these tests; the
   [checked export](xport.md) is qualified separately);
3. `DCCREATE`, `DGCAP`, `SCSEAL`: reserve, capture and seal the catalog;
4. `RPWRITE` with the caller's expected old and new identities;
5. `PPPREP`, `PPMOVE`, `PPRETIRE`.

[The lifecycle report](evidence/pplife.json) records **12 passing native
cases**: three resizing Saves in a row on each drive (A: 64→32→96→1 KiB;
B: 64→32→128→1 KiB), each on a freshly booted machine and checked on the host
byte for byte (`SOURCE` new, `PRIOR` previous, no `EXPORT` or `CATALOG.DAT`,
the other user's file untouched); `PPRETIRE` refusing flag 0 and flag 1 records
with no write; and a stop after retirement's write on each drive, followed by a
cold check and a further Save.

| Save | A seconds | B seconds | Before (A / B) |
| --- | ---: | ---: | ---: |
| 64 → 32 KiB | 90.2 | 175.3 | 165.2 / 254.1 |
| 32 → 96 (A) / 128 (B) KiB | 102.3 | 196.5 | 200.0 / 320.1 |
| 96 / 128 → 1 KiB | 90.6 | 184.9 | 166.4 / 286.8 |

These are guest-cycle seconds at 4 MHz for the whole native sequence above,
excluding the export. "Before" is with full content reads in `PPPREP`,
`PPMOVE` and `PPRETIRE`. Recording (`RPWRITE`, 47–59 s on A, 57–81 s on B)
now dominates: it reads each version twice, once to capture its identity and
once more after the catalog checks. Reservation, capture and sealing take 16
seconds on A and 50 on B. The prepare, move and retire steps take 27 seconds
on A and 68 on B whatever the file sizes, mostly loading and checking the
record and catalog.

## Next

Wire the live editor's Save path to the lifecycle above: its own export, the
expected identities from the editor's source version, and the entries in
order. Bind the
live engine's original backing to the first original, distinct from `PRIOR`
and the new `SOURCE`, and prove retained roots across two resizing Saves. Then
qualify cleanup of `PRIOR`. Latency is still the blocker. The editor reads
the whole file at load and nothing else runs while it does, so rereading the
old version at Save adds nothing; a simpler `$$$`/`BAK` Save, as current TED
has, is being weighed against this lifecycle.
