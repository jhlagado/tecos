# Checked changed-range spills versus whole windows

The separate `vdprobe.asm` compares whole-window (`VDMODE=0`, default) and
changed-interval (`VDMODE=1`) private spills in one binary with identical RAM.
It keeps the earlier append, window and adapter sources unchanged. The new
`vdadapt.asm` binds the same frozen W03 window to `VDREPL`; `vdiff.asm` supplies
checked public editing wrappers and the optional interval transformation.
This is a controlled functional comparison, not an adopted editor/Save policy.

## Exact clean baseline and bounded comparison

Both modes capture up to 1,024 clean window bytes into `VDBUF`, together with
backing root, document length, window base and old window length. Further dirty
edits require matching tags and keep that original baseline. Capture occurs
before the first actual edit of a clean window, after any required load. It is
not a document-sized table and does not read the source while typing.

Mode 1 scans equal prefix bytes, then equal suffix bytes only within the two
remaining ranges. The scans cannot overlap. The old differing length becomes
the backend cut, the new differing length becomes the append payload, and the
backend position advances by the prefix length. The wrapper restores the full
window input/position/cut/count after the backend returns. Neither the accepted
window nor baseline is modified on a failed spill. The baseline refreshes only
after success; the frozen window then updates its own old length/dirty flag.

If all bytes and lengths match the baseline, the private spill is a RAM-only
no-op: no metadata root change, append, read, flush or context query. Pure
deletion requires no new private payload. Shortened writes retain the existing
append/write/flush/exact-readback and checked index publication contracts.

A no-op is not external-context/content revalidation and does not heal a frozen
private backend. It can clear restored RAM dirtiness while leaving the backend
frozen. External source/media changes and arbitrary RAM corruption remain
unsupported. Tag perturbation tests demonstrate selected identity rejection,
not general memory-corruption safety or permanent private-data authentication.

## Public operations and failure behavior

Use `VDOPEN`, `VDMOVE`, `VDINS`, `VDDEL`, `VDBACK`, `VDREAD`, `VDSPILL`, `VDCLOSE`.
Lower-level window/backend entries remain trusted diagnostics. The wrappers
capture the right clean neighborhood before changing it, including automatic
capacity spills, delete-at-window-end and backspace across a boundary. Known
SUB and document-domain errors reject before a possible dirty-window eviction.
All state remains nonreentrant; public operations refuse while a spill owns its
comparison/backend state. Modes may switch while dirty because both capture
the same baseline; invalid modes reject before I/O.

Selected shortened-spill errors retain accepted RAM, cursor, baseline, old root
and logical length. A private or index uncertainty still freezes further
mutation; a pre-append read error can retry. Real full-card failures preserve the
complete virtual stream. Clean capture and successful publication do not provide
general reopen, abandon, restart recovery, undo ownership or reclamation.

## RAM and comparison method

Code/state is **12,399 bytes**, 922 beyond the prior window probe. The new clean
baseline is `6000H..63FFH` (1,024 bytes), disjoint from all earlier sparse arenas
and bracketed by selected canary checks. Existing external reservations remain
5,205 bytes: **18,628 reserved bytes** total. Both modes pay for the baseline,
code and checks. The linear code ends at `316EH`, with the existing final guard
preserving a 512-byte stack reservation. No worst-case stack or final Save/UI
headroom claim is made.

This is not a best-budget comparison against spending that extra 1 KiB on a
node cache or a different streaming index. It also does not prove a tracking-
only interval implementation could not use less RAM. The byte copy was chosen
for a first bounded comparison that can detect exact restoration, rather than
assuming an edit event was reversed correctly.

The seven paired functional comparisons use full native virtual reads before
and after spilling against the same independent flat-byte model. Sources are
64/128/256 KiB; the 64-KiB cases also cover middle insertion, deletion,
replacement and restoration. Source/unused insertion-file sentinels check every
native call. Explicit private/index calls and actual per-file allocated blocks
are counted separately. Guest spill cycles include the comparison, backend
certification and baseline refresh, but exclude setup, edits and oracle reads.
ROM caches are warmed, not independently cold-normalized; these are single
functional samples at 4 MHz, not hardware latency distributions.

The state suite uses explicit SUB for non-record-aligned small files; zero
padding without SUB would be logical text under the contract. Both policies
cover empty/small/record boundaries, 64-KiB capacity/cursor movement, repeated
bytes, mode switches, failure/freeze and selected baseline-tag refusal. It does
not silently redefine physical EOF to match a short host buffer.

## Recorded results

**48 new native cases** pass: seven paired comparisons, 36 state/failure cases
and five allocation/context/arena checks. Reports are `vdcompare.json`,
`vdstate.json` and `vdguard.json` in Thorium's `experimental/ted-paged/evidence/`,
with exact source, runner, fixture and ROM identities. Binary SHA-256 is
`24aff3d37edd154946e9154671f3de1687c0cf42f2f6d2c6d62cfbb657fc5a8b`.
The first 9,898 bytes retain the frozen owned-append hash and all its 21 sources
are unchanged. W03 window source is unchanged. Earlier reports are historical
identities, not counted as reruns of this different adapter/probe.

| 64-KiB source, 100-byte operation | Whole spill seconds | Changed-range seconds | Private writes whole/range | Index writes whole/range |
| --- | ---: | ---: | ---: | ---: |
| end burst | 1.176749 | 1.027195 | 5 / 1 | 4 / 5 |
| middle insert | 1.176749 | 1.027201 | 5 / 1 | 4 / 5 |
| delete | 1.100734 | 0.863916 | 4 / 0 | 4 / 5 |
| replace | 1.104757 | 1.229545 | 4 / 1 | 4 / 7 |
| restore original | 1.104757 | 0.018110 | 4 / 0 | 4 / 0 |

At 4 MHz, the measured insert benefit is about **12.7%**, deletion **21.5%**.
The replacement is about **11.3% slower**: private writes fall 4→1 but index
writes rise 4→7 and index reads 17→26. Aggregate record writes remain eight.
Restored original bytes need no BDOS calls or new root, taking 18.110 ms for
the checked RAM-only spill instead of about 1.105 seconds. The unsaved-document
flag still stays set; no source Save or conflict verification is implied.

| End burst on source | Whole seconds | Changed-range seconds |
| --- | ---: | ---: |
| 64 KiB | 1.176749 | 1.027195 |
| 128 KiB | 1.172842 | 1.023464 |
| 256 KiB | 1.175555 | 1.026363 |

Both policies' 100-character end bursts take 235,510 cycles (**58.878 ms**) with
zero BDOS calls. Their common baseline/tag checks are charged to both, so this
is not the earlier leaner 17.525-ms/16,682-byte configuration. Middle edits also
shift RAM bytes; their CPU cost is separately recorded in the report.

For insertion, log record lengths fall **640→128** but log allocation remains
**4 KiB in both modes**; index record lengths grow 640→768, still 4-KiB allocated.
For pure deletion, log allocation falls 4 KiB→0 while index allocation stays
4 KiB. Replacement has the same 8-KiB combined allocation and same 1,152 record
bytes overall despite a smaller payload. Restoring original bytes retains the
initial 128-byte index record and no log allocation.

On the deliberately full card, **both policies accept six spills before failure**.
Whole-window fails private append (private frozen, metadata still ready);
changed-range instead exhausts index mutation (private data certified, metadata
frozen). Both retain all 4,103 accepted virtual bytes, including dirty RAM.
Payload reduction alone therefore does not establish more usable capacity.
These are selected returned-error cases, not arbitrary physical fault evidence.

## Remaining decisions

The whole-window default remains. Shortening a payload can add descriptors,
index writes and checked reads; a blanket changed-range choice is not justified.
Consider a measured policy using total metadata/payload CPU, I/O and allocation,
including the cost of planning. Compare complete workloads with the streaming
reference at genuinely equal RAM, and evaluate shared staging or bounded index
caching before treating this extra baseline buffer as the best use of memory.

Production space/directory reservation, registered roots/undo and reclamation,
general retry/lifecycle, source-before-image and size-changing Save integration,
required-console UI, practical/hardware evidence, independent review and
controlled distribution remain open. Existing TED and public bundles stay
unchanged; W04 and the complete roadmap remain unfinished.
