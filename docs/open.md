# Open work

What TED has still to do, for its own sake, beside the roadmap in
`docs/ted-next-editor.md`.

## Names sweep (standing)

Every source in `ted/src` is to follow Names (Origo MD-16; `docs/source-style.md`).
The sweep goes module by module. A file is done when it is listed in
`tools/fmtdata/names.json` under `swept`, after which `tools/fmtnames.mjs`,
run by the build, keeps it there.

- A case-only respelling must build to the same `TED.COM` bytes and the
  same symbol map, checked against the build before it.
- A rename that changes letters is its own change, with its callers, the
  tests that use the name and the documents that quote it.
- TEC-OS's tests read TED by address from `build/ted/ted.sym` at each pin,
  keyed to three names: `REABYTLO` (the read loop, whose 12 bytes S2-11
  checks), `CURSOR` (with the document length the word before it) and
  `TEXCAP`. A rename of any of them goes to TEC-OS with the pin; a case-only
  sweep changes nothing for them.

Swept: none yet. To sweep: all 30 sources.

## Deferred

- Undo: deferred to a later release by the owner, 26 November 2026.
- A full repaint, as a page key makes, takes about 1.3 s at 40 columns:
  the cost of rendering, spread over many routines.
