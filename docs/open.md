# Open work

What TED has still to do, for its own sake, beside the roadmap in
`docs/ted-next-editor.md`.

## Names sweep (standing)

Every source in `ted/src` is to follow Names (Origo MD-16; `docs/source-style.md`).
A file is done when it is listed in `tools/fmtdata/names.json` under
`swept`, after which `tools/fmtnames.mjs`, run by the build, keeps it there.

Done: the case of every name, in all 30 sources, all listed as swept. Code
labels are camel case, data labels and workspace variables Pascal case,
constants capitals, with the word breaks taken from Edit's names
(`ted/src/editor-symbols.json`) and the routine comments. `TED.COM` built to
the same bytes and the same symbol map before and after; TAS writes the map's
names in capitals, so TEC-OS's tests, which read it, see no change.

Done too: every branch inside a routine is a private label (474 of the 874
code labels). A label stays global when it is a routine (a `;@ROUTINE`
annotation), a file's first, named by TEC-OS's tests, referenced from
another file or by anything but a jump, unreferenced (a marker or a table's
entry), before data, or jumped to from another global's scope. `TED.COM`
built to the same bytes; its symbol map is the one before less those 474.

Still to do, each its own change with its callers, tests and documents:

- Names whose letters are clipped consonants, to whole short words where
  eight characters allow (`pdEdone` to `pdEDone` is case only; `selBef` to
  `selBefore` is not).
- The checker holding branches private: it checks a private label's form,
  not that a global label is needed.
- TEC-OS's tests are keyed to three names: `reaBytLo` (the read loop, whose
  12 bytes S2-11 checks), `Cursor` (with the document length the word before
  it) and `TexCap`. A letter-changing rename of any of them goes to TEC-OS
  with the pin.

## Deferred

- Undo: deferred to a later release by the owner, 26 November 2026.
- A full repaint, as a page key makes, takes about 1.3 s at 40 columns:
  the cost of rendering, spread over many routines.
