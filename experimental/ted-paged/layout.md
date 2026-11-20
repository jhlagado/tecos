# Compact hint arena and linked native engine probe

The immutable-original lookup hints now occupy an explicit 2-KiB arena at
4800h–4FFFh, between the two 1-KiB source-cache slots and `PUTBUF`. Previously
those same 2,048 bytes were emitted as zero-filled data inside the executable.
This relocates RAM use rather than adding another cache: total reserved RAM and
the highest address remain unchanged. Existing TED, public bundles and pins are
unchanged.

## Declared layout

`OVHINT = CACHE1 + PAGESIZE`; `OVHEND = OVHINT + 2048`. The arena must end at or
before `PUTBUF`. A native `DS` range guard rejects the incompatible two-2-KiB-slot
configuration instead of allowing hints to overlap the insert buffer. Changing
cache size requires a deliberate layout change; the original hint hash still
has 512 slots and checked collision fallback, not a document-size cap.

`OVINIT` already clears all 2,048 hint bytes before publishing `OVREADY` and
installing the original-read hook. That clear is now essential: external arena
RAM is not initialized by loading the COM file. No stale post-reset hint state
is trusted. Hint creation/lookup/validation logic and private formats do not
change. Cold recovery does not depend on any live hint contents.

The linked diagnostic uses these disjoint arenas (end addresses excluded):

| Start | End | Owner |
| --- | --- | --- |
| 0100h | 391Ah | Linked code/state, including embedded small buffers |
| 3E00h | 3F00h | Reserved diagnostic stack |
| 4000h | 4400h | Source cache slot 0 |
| 4400h | 4800h | Source cache slot 1 |
| 4800h | 5000h | Original-record hints |
| 5000h | 5400h | Insert/spill input |
| 5400h | 5480h | Core read record |
| 5480h | 5500h | Index write record |
| 5600h | 5A00h | Editable RAM window |
| 5A00h | 5C00h | Window stage |
| 5C00h | 5C80h | Window output record |
| 6000h | 6A00h | Five distinct journal buffers |
| 6A00h | 6E00h | Two distinct cold-recovery buffers |
| 7000h | 7400h | CRC table |

Unlisted gaps are not promised to another live component. Aliases within the
code/state region are not counted again as external buffers. Source cache/hint/
insert boundaries have no spare byte between them. The linker/symbol test checks
all boundaries and the actual reference TPA limit read from 0006h; the declared
span stays below 7400h. This is a diagnostic layout on the pinned reference card,
not a startup-memory validator for arbitrary resident-driver configurations.
No EXPAND banking, TEC-OS eviction or continuation capability is required here.

| Probe | COM/code-state bytes | External buffers/table/hints + stack | Reserved total | Low-code headroom to 3E00h |
| --- | ---: | ---: | ---: | ---: |
| Original view | 6,415 | 6,656 | 13,071 | 9,201 |
| Live Save | 11,163 | 9,216 | 20,379 | 4,453 |
| Combined cold | 13,134 | 10,240 | 23,374 | 2,482 |
| Linked window/live/cold | 14,362 | 11,904 | 26,266 | 1,254 |

The live and cold totals are the same as before relocation; their COM files
shrink exactly 2,048 bytes. Cold low-code headroom rises from 434 to 2,482 bytes.
The linked root includes the unchanged 1,228-byte window code and explicitly
reserves its 1,664 buffer bytes. It now fits under the low-code guard without
padding a COM file across the high-address buffers. More engine/UI integration
still needs budgeting; this does not claim the final editor will fit unchanged.

## Native integration evidence

`src/allprobe.asm` links the RAM window, live journal Save and cold recovery.
`test/native-layout.mjs` records ten layout/integration checks:

- Assemble live, cold and linked probes; check actual symbols and every declared
  arena for bounds/overlap, including the true linked code end.
- Poison hints and adjacent bytes after window open/source capture. `OVINIT`
  clears the arena without changing adjacent cache/insert bytes or source.
- Check hint-address bounds for low, last-slot, colliding and high record inputs;
  perform an actual checked record-511 backup and verify the last slot/end guard.
- Replace 100 characters within the loaded window using delete/insert pairs.
  Net document size stays 65,537 bytes, with **zero BDOS calls while typing**
  and no source changes. The document includes opaque NUL/high-byte/CRLF bytes.
- Explicitly spill the dirty window, Save, verify every physical source byte and
  source CRC, and read the complete accepted document back through the window.
- Read original records 0/512 through the hook after Save to exercise relocated
  hint collision handling and preserve the original/current-before distinction.
- Replace the final character beyond 64 KiB, spill/Save again and compare all
  bytes. The second journal uses the latest saved before-image.
- Boot two fresh linked probes with poisoned live hints. Pinned cold recovery
  verifies committed text without changing the card or hint RAM.
- Assemble a disposable incompatible cache configuration. The new guard rejects
  `ORIG.ASM`'s overlapping layout; that expected negative build is not a pass for
  the incompatible configuration.

The retained report is `evidence/layout.json`, including exact source/runner/ROM
hashes, all symbol-derived ranges and binary identities. The first fixture
attempt used the wrong low-level hook arguments; the corrected run supplies
FCB random-record fields and a DMA destination. Failed attempts are not counted.
Existing regressions retain current identities in `*-layout.json`; historical
reports keep their earlier hashes and footprint assumptions.

`test/layout-compat.mjs` also compares actual native outputs with the published
pre-relocation selective-write evidence: 36 source hashes and 34 nonempty
journal hashes remain identical. Live code shrinks by exactly the newly external
2,048-byte hint reservation, preserving the declared total budget. The retained
comparison is `evidence/layout-compat.json`; it records both input-report hashes.
These are byte/footprint checks, not hardware or independent human review.

This is an engine-link/integration check, not an interactive editor. The caller
still must spill before core `JSAVE`. `WUNSAVE` is window-owned status and is not
automatically cleared by the core API; a future editor controller must update it
only after a qualified successful Save. Dirty-window refusal/status handling,
lifecycle, external run return and UI behavior remain later work.

```sh
node tools/fmtcheck.mjs experimental/ted-paged/all-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-layout.mjs
node experimental/ted-paged/test/layout-compat.mjs
```

All 235 relevant native regressions pass: 26 original-view, 21 selective-write,
31 Save, 30 cold, 36 retirement, 37 completion-record, 32 source-sector/reset,
12 unchanged-Save and 10 actual allocation/lifecycle cases. The three affected
static manifests plus the new 21-file linked manifest pass. These checks are
separate from the ten new layout/integration cases and host compatibility proof.

## Remaining gates

No source-save/recovery ordering or file format changed. Program-file allocation
and cache warmup can change when COM files shrink; old/new latency samples are
not automatically equal-layout measurements. File/budget regressions observe
actual allocation and source locations rather than assuming old LBAs. The new
explicit hint reservation must appear in every combined footprint calculation.

Next implement and compare localized persistent indexing within this budget;
the current whole-generation index remains a measured latency problem. W06/W07
ownership/creation/reservation and broader faults, W08 resizing, W09 retained undo
and file blocks, required-console UI, hardware, independent review and controlled
distribution remain open. This does not qualify unsaved-session restart recovery
or promote a candidate over incumbent TED.
