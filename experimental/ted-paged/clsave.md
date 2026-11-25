# Classic Save

`CLSAVE` saves the edited document the way current TED does:

1. The document goes to `NAME.$$$`, rendered once from the engine. A CRC is
   kept as each record is written.
2. `NAME.$$$` is closed, flushed and read back once. Its record count and CRC
   must match what was written.
3. `NAME.$SV`, a marker, is made. It holds two copies of one 128-byte record:
   the next phase, a sequence number, the new file's CRC and record count, and
   the name, each copy under its own CRC.
4. Phase 1: `NAME.BAK` is deleted. Phase 2: `NAME.TXT` is renamed to
   `NAME.BAK`. Phase 3: `NAME.$$$` is renamed to `NAME.TXT`. Each phase is
   flushed and checked by a fresh search. The marker moves to the next phase,
   written into the copy the new sequence picks and read back, before that
   phase starts.
5. The marker is deleted.

I chose this over the [recorded-request lifecycle](ppmove.md). The editor
reads the whole file at open and is the only program running while it edits,
so the old version is never read again at Save. Nothing captures or seals
the directory. The lifecycle stays as the reference the native tests were
built against.

## A reset at any point

`CLRECOV` runs where a Save may have been cut short. It is meant to run when
the editor starts.

- No marker: any `NAME.$$$` is a write that was cut short. It is deleted, and
  `NAME.TXT` is the old file.
- A marker with a whole copy: `NAME.$$$` was complete and checked before the
  marker was made. The phase in the newer whole copy is repeated, then the
  rest follow, so the Save finishes.
- A marker with no whole copy was cut as it was made, before any name
  changed. It and `NAME.$$$` are deleted.

Each phase can be repeated. Deleting again removes whatever a cut delete
left. TEC-OS renames every entry that still has the old name, so a repeated
rename finishes a cut one. The marker always moves on before the next phase
starts, so a name never holds pieces of two files. A cut marker update leaves
the other copy, one phase behind, and repeating that phase is harmless.

Searches use `?` for the extent byte. A rename cut between entries can leave
a file's later entries without its first. A search for extent 0 alone would
miss them, call the file gone, and the next rename would put new and old
entries under one name. The cut tests below found exactly that.

`CLSAVE` refuses while a marker is on the card.

## Results

[The report](evidence/clsave.json) records **16 passing native cases**. The
host checks every file byte for byte.

| Save | A seconds | B seconds | Sector writes |
| --- | ---: | ---: | ---: |
| 30 KiB, with a previous backup | 28.49 | 28.46 | 259 / 256 |
| 64 KiB, with a previous backup | 59.38 | 59.37 | 543 / 537 |

These are guest-cycle seconds at 4 MHz, from the document in the engine to
the marker deleted. They include the edited document's rendering, which reads
the source's unchanged spans. The render runs in one read scope, so the
source stays open throughout: without it the reader opened and closed the
source for every record, 240 more open and close pairs for 30 KiB, 2 s. A first Save, with no old file, and the
refusal with a marker present pass too. So does a stale `NAME.$$$` with no
marker, which a Save replaces.

The stop tests save 30 KiB with a previous backup, on each drive. They copy
the card after every sector write once `NAME.$$$` is checked, and after every
eighth write before that. A cold machine then runs `CLRECOV` on each copy. On
A, 44 stops: 33 leave the old file and the previous backup as they were, and
11 finish the Save. On B, 42 stops: 33 and 9. No stop leaves any other state.
A torn marker with a `NAME.$$$` beside it is dropped, the old file kept.

Writing dominates. TEC-OS writes one 512-byte card sector for each 128-byte
record written in sequence, because its housekeeping on the next call writes
the dirty line at once. A Save of 30 KiB writes about 243 records and 259
sectors. Writes held until a line fills would cut that about fourfold. It is
a ROM decision, with TEC-OS.

## Opening, closing and reopening

The classic Save never writes into the source while it is open, so this
build has no original-record backup and no journal: `clbridge.asm` opens the
source and reads its unchanged spans straight from it. The session's two
private files on the work drive are `TED.IDX`, the node index, and
`TED.ADD`, the added text.

`CLOPEN` opens `NAME.TXT`: `CLRECOV` finishes or drops an interrupted Save,
the last session's private files go, the index and the added text open, and
the whole file becomes one span.

After a Save the engine still reads unchanged spans from the old file, now
`NAME.BAK`, which the next Save deletes. `CLAGAIN` closes and opens again on
the new `NAME.TXT`, keeping the cursor. `CLCLOSE` puts each module's state
back as a fresh load has it, one section per module: the node store, the
batch writer, the CRC cache, the text reads and their read accelerators, the
file handles, the added text, the identity and the binding. Scratch written
before it is read in each call is left.

A host test checks the close. One machine edits, saves, closes and reopens;
another boots fresh and opens the same saved file. Every engine variable is
compared: every `DB`, `DS` and `DW` label in the build's sources, each up to
the next symbol. The ones that differ must each be in a named group with its
reason: the kept cursor, the Save's and export's own working values, read
accelerators the close marks empty, a CRC cache whose count the close zeroes,
file control blocks cleared before each open, and per-call scratch. Any
other difference fails the test.

Three Saves in a row, each followed by a reopen, read the whole document
back through the engine, and each Save keeps the one before as `NAME.BAK`.
A reopen of 30 KiB takes 0.58 s and reads none of the new file. The Save
reads `NAME.$$$` back through the engine's own identity reader, so what it
checks is the identity `NAME.TXT` has once the names move. When that Save
completed, the reopen's `VOOPEN` takes that identity, once, for the same
drive and name, in place of a full read; otherwise it reads the source as
before. The test counts the reopen's reads of the source and requires none. Dropping the backup and the journals took the image
from 31,957 to 25,920 bytes.

## Not yet

- The marker and the files are on the source's drive; the name is the
  fixture's `SOURCE`.

```sh
TECOS=../tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-clsave.mjs
node tools/fmtcheck.mjs experimental/ted-paged/cl-style.dat
```
