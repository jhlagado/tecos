# Native source normalization implementation

The approved BZ-14 loading policy treats source text as successive numbered
line insertions, replacements and deletions, then compiles the final logical
program in numeric order. The implementation is being added in independently
qualified components before enabling it in BAZA.COM.

`src/normal.asm` implements the bounded sorted index. Each retained entry has
line u16, raw-source record u24, byte offset u8 and physical length u16,
in that order. It preserves all eight locator bytes on insertion/replacement.
The caller supplies a disjoint arena and its exclusive ceiling. The module
has no BDOS dependency, hidden heap, fixed line ceiling or separately installed
runtime. A new entry needs eight bytes; replacing or deleting an existing line
works in a full arena. Missing-line deletion succeeds without changing entries.
Capacity and invalid-input refusals leave the entire arena and end pointer
unchanged. Invalid initialization also preserves previous state.

The initial lookup is linear and suffix movement is bounded in place. Search
cost is proportional to retained lines; reverse insertion copies a triangular
suffix total. This follows the approved raw-M/peak-N model without claiming an
unmeasured edit-stream time limit. A later measured search improvement can
replace this implementation without changing its contract.

Native qualification builds a small component driver twice through TAS under
the pinned whole TEC-OS ROM/card model. A host supplies edit records and checks
all retained bytes against an independent sorted-map model after each native
operation. Boundary fixtures include zero/partial-entry arenas, exact fit,
replacement while full, missing deletion, unsigned line ordering, invalid
operation/line, randomized edits and reverse insertion of 2048 retained lines.
Canaries and instruction-origin memory watches check arena bounds; failure
checks snapshot the entire arena, including the unused suffix. These are
component tests, not Baza compilations or full capacity-gate acceptance.

```sh
node tools/qualify-normal-index.mjs TECOS_ROOT PACKET_OUTPUT REPORT.json
```

The source reader, raw-file identity checks, random reads spanning three disk
records, canonical temporary publication/cleanup and compiler integration are
still required. The current delivered BAZA.COM continues to diagnose unordered
source until that integration is qualified. Passing the index test does not
claim a working source normalizer or a full-language compiler.
