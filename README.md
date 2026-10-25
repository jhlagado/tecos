# Thorium

Assembly tools for TEC-OS on the TEC-1G: assemble, run and debug Z80
programs on the machine itself, from the CCP.

| Program | What it is |
| --- | --- |
| `TED.COM` | Edit, built as it is with one addition: open at a line |
| `TAS.COM` | Atom's CP/M assembler, whole, with a writer for debug files |
| `TDB.COM` | A debugger that loads a `.COM` and its debug files and shows a listing rebuilt from the bytes |

- **Specification:** [docs/brief.md](docs/brief.md). Its amendments and the
  decisions taken since are in [docs/decisions.md](docs/decisions.md), and
  where the two differ the decisions win.
- **Method:** Thorium is run by Origo's method, contract-driven regeneration
  under measured gates. It shares the method and nothing else with any other
  project.

## Layout

| Path | Holds |
| --- | --- |
| `docs/` | The brief, the decisions, the debug-file format, stage reports |
| `upstream/` | Thorium's own clones of Atom and Edit (not tracked; their commits are pinned in `pins.json`) |
| `tdb/` | The debugger's source |
| `tools/` | The TEC-OS binding, the census, the host-side rebuilder and the oracles |
| `corpus/` | The pinned corpus and the debugger suite |
| `evidence/` | Each stage's measurements |
