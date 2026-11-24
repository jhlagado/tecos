# Original-record backing for the localized document

The separate `voprobe.asm` links the existing localized owned-append engine to
frozen `idcore.asm` and `orig.asm`. It adds fresh initial source identity and
routes ordinary-source record reads through the checked first-original ledger.
Private insertion reads retain the existing backing path. Incumbent TED and
earlier diagnostic sources remain unchanged. This is a necessary source-Save
integration primitive, not a source writer, transaction or editor Save command.

## Open and immutable original ownership

`VOOPEN` requires an uninitialized text/append/provider session. It captures
fresh physical source CRC, record count, first-SUB/EOF logical length, user,
drive and name, opens the owned append backing, then lets `OVINIT` freshly
revalidate source identity and match its name/logical length. The original
provider keeps its initial owner/size when later controlled saves refresh the
current identity. A source record's first preserved version is never replaced
by a newer saved version.

The frozen original log uses checked 512-byte packets containing record key,
owner CRC, sequence, payload CRC and header CRC. Write/close/flush/readback
precedes publication of count/filter/hints/cache. Lookup uses the existing
verified hints and full checked fallback. The original count/filter/tail remain
RAM session state; this file is not a restart journal or automatic session
recovery format. The initial/current source must be exclusively controlled;
no arbitrary external source/media modification is supported.

The fixture calls the original `OVBACK` entry after establishing fresh current
identity/ownership and before a controlled source overwrite. After the batch,
it intentionally refreshes current identity. The original provider owner does
not change. This is not permission for a future Save implementation to capture
an unknown externally modified source as its new baseline: it must establish
its own complete transaction/verification/commit rules.

## Read path and caches

`vofast.asm` is a separate copy of the read accelerators. Its miss goes through
`VOLLOAD`, which converts source byte offset to physical record and calls the
unchanged `OVREAD`. A preserved record comes from checked original backing;
an unpreserved record comes from the still-original source. Private log reads
continue through the existing retained/per-read provider. Read bounds still use
the initial source length and certified private append ceiling.

`VOARM` is set only after successful provider initialization. Before every
record-cache hit or miss, `VOCHK` checks armed readiness, captured user/work
binding, original-log drive, and source FCB name/drive agreement. Losing the
provider must refuse rather than fall through to the changed physical source,
even if a cached record could otherwise satisfy the request. Existing public
read/context/reentrancy guards still run. Selected tag checks are not general
RAM corruption detection or cryptographic authentication.

A failed provider read or returned header/payload corruption withholds output
and record-cache publication. Original binding/context error maps to localized code
6; failed I/O or returned packet CRC stays 2 and busy/closed/range preserve their corresponding codes. Source
reads are not silently substituted when original backing is unusable. Cached
verified original bytes remain valid across controlled physical-source changes.

## Native checks and measurements

**73 native cases pass**: 43 enabled-provider cases in `vo.json` and 30
unarmed owned-append regressions in `voref.json`. Enabled cases preserve complete
64/128-KiB original and edited streams across two controlled source versions,
retain old roots, append further edits after the writes, and verify partial/
SUB/record boundaries. Six source records are preserved in each large case;
refreshing current identity leaves the original owner unchanged. The unarmed
regressions include 192 arbitrary-position mixed edits and complete 64/128/256-KiB
byte comparisons, plus selected append/full-card failures.

Other enabled cases cover selected backup write/read/close/flush failures and
retry, provider read failures, corrupt returned header/payload, twelve binding
perturbations across cached/uncached reads, a foreign original-log name, full
work data/directory, work drive A/B and failed initial identity reads. The fixture
checks its three-byte FCB cursor setup preserves adjacent provider state. Partial
initialization is exposed, not labelled a safe generic reopen/cleanup path.

| Initial source / read profile | Open seconds | Edited-view read after first source batch | After second source batch |
| --- | ---: | ---: | ---: |
| 64 KiB, uncached/per-read | 38.788737 | 19.428661 | 19.411894 |
| 64 KiB, span+record cache/retained | 38.788737 | 11.204180 | 11.264900 |
| 128 KiB, span+record cache/retained | 77.023118 | 21.853643 | 21.915302 |

These are single guest-cycle samples divided by 4 MHz, not board timings or
statistical distributions. Open charges fresh identity capture, source logical
scan, original-provider fresh verification and private initialization. Full
edited-view reads include begin/end and clear the frontend record/span and
original payload caches first; lookup hints/lower ROM caches remain warm.
Both cache and reader policy change between the two 64-KiB profiles, so this
comparison does not isolate either optimization individually. CRC table mode
is enabled in all enabled-provider profiles, with its RAM charged to all.

**The 39/77-second open cost rejects practical adoption.** Reduce redundant
initial source passes by integrating logical scan and identity capture while
retaining the required ownership/freshness checks. Measure the full accepted
open contract at equal RAM; do not remove checks merely to improve the timing.
These are original-view costs, not source Save or rollback costs.

Code/state is **13,061 bytes**, SHA-256
`e7b0ff4599eed54646dec663352912301f3ea0fc0dc23d1cbe12f2486d21e927`.
External owned-append reservations remain 3,413 bytes. Original hints occupy
`6800H..6FFFH` (2,048 bytes), ending before the existing CRC table at `7000H`;
the fixture-only writer DMA is `5000H..507FH` (128 bytes). Total reservations
are **18,650 bytes** including the existing 512-byte stack. The window and
admission diagnostics are not linked into this probe, so this smaller total
is not an equal-feature comparison with them. Static checking covers 39 source
files with no exceptions. Original/identity source hashes remain unchanged.

All post-boot source changes occur through `VOCTRL`, a fixture-only jump to the
existing native BDOS invocation entry. The test reads a physical record natively,
changes two RAM bytes, and writes/closes/flushes it using the real ROM. It then
compares the complete physical source with an independent expected buffer.
The fixture updates its expected physical-source sentinel only at this named
control entry; every document/provider call still proves it did not write the
source. The unused insertion file remains a sentinel on every call. Host file
editing does not simulate a Save or controlled overwrite.

New integration cases use the real `VOOPEN`/provider. The separately reported
owned-append regressions leave the bridge unarmed and test the original API on
this exact binary. Earlier published counts are not relabelled as fresh reruns.

Run serially from Thorium because imports build shared service artifacts:

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-vo.mjs
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-voref.mjs
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
```

Node's imported zero-test summary does not count these explicit assertions.
Reports retain exact new source, runner, fixture, ROM and binary identities.

## Limits before Save integration

The current fixture has no source-Save API, current-state rollback transaction,
cold discovery/repair, size-changing source Save, undo/session lifecycle or
cleanup integration. Initial original backups protect retained root reads;
a later Save must roll back to its latest saved before-images, which are a
different version. A fixed diagnostic owner CRC is not production session
ownership or an exclusive filesystem lock.

If original-provider creation fails after append initialization, the created
private append file/state is preserved and the error is exposed. Blind reopen,
cleanup or deletion is not attempted. A failed packet append has the frozen
module's uncommitted-tail retry contract, not arbitrary torn-sector recovery.
Injected provider-read failures in this slice occur outside an active retained
scope. Provider-error poisoning/cleanup within a retained scope remains to be
qualified; callers must inspect every read status, not infer a successful batch
from final cleanup alone.
The selected status/returned-buffer checks do not qualify physical power loss,
controller/directory damage, external changes or a full original-log lifecycle.

The native sparse memory arrangement is a bridge probe, not the final combined
journal/window/UI layout or a worst-case stack proof. Share/repack verified
buffers/code before linking all mature Save/recovery modules. Measure complete
source Save with freshness, original protection, current journal, apply,
verification and retirement charged to it; original-view timings alone cannot
establish practical Save speed. Required consoles, hardware, independent review
and controlled distribution remain open; no public bundle is changed.

The separate [open-pass fusion comparison](vfopen.md) removes the redundant
logical scan while retaining both physical identity passes. This bridge's
original source and recorded three-pass timings remain historical evidence.
