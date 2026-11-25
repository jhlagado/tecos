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

[The report](evidence/clsave.json) records **10 passing native cases**. The
host checks every file byte for byte.

| Save | A seconds | B seconds | Sector writes |
| --- | ---: | ---: | ---: |
| 30 KiB, with a previous backup | 28.35 | 28.21 | 259 / 256 |
| 64 KiB, with a previous backup | 59.07 | 59.03 | 543 / 537 |

These are guest-cycle seconds at 4 MHz, from the document in the engine to
the marker deleted. They include the edited document's rendering, which reads
the source's unchanged spans. A first Save, with no old file, and the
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

## Reopening after a Save

After a Save the engine still reads unchanged spans from the old file, now
`NAME.BAK`, which the next Save deletes. `CLAGAIN` reopens on the new
`NAME.TXT`. For now it reloads the program from its COM file, which puts every
variable back as loaded, through a 62-byte loader copied to 8000h. It then
deletes the session's private files and opens the document again. Three
Saves in a row, with a reopen after each, read the whole document back
through the engine, and each Save keeps the one before as `NAME.BAK`. A
reopen of 30 KiB takes 16.6 s: the reload, and two full reads of the new
file as it opens.

The loader is a stopgap. It is replaced next by an explicit close in each
module, private files named `TED.xxx`, and no original-record backup or
journal, which the classic Save does not need because it never writes into
the source.

## Not yet

- `CLRECOV` is a separate entry, not yet called when the editor opens.
- The marker and the files are on the source's drive; the name is the
  fixture's `SOURCE`.

```sh
TECOS=../tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-clsave.mjs
node tools/fmtcheck.mjs experimental/ted-paged/cl-style.dat
```
