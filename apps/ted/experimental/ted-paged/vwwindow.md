# Bounded RAM window over the owned byte map

`vwprobe.asm` now links the **unchanged W03 `window.asm`** through `vwadapt.asm`
to the localized index and owned private append engine. It is a separate native
API diagnostic, not an interactive editor or source Save. Source remains ordinary
text; new text is private until a later qualified Save implementation.

## Adapter and accepted-state contract

`WOPEN` creates the separate owned backing and source root through `EDINIT`.
The window still loads a 512-byte neighborhood into a 1,024-byte RAM buffer.
`WMOVE`, `VWINS`, `WDEL`, `WBACK`, `WREAD`, `WSPILL` and `WCLOSE` are
the candidate window interfaces. `VWINS` wraps the frozen insertion routine with
RAM-only document-domain admission; raw `WINS` and underlying backend functions
remain trusted internal diagnostics. `WGETLEN` computes `WDOC` as a helper and
does not clear a previous error status. All state is nonreentrant.

The adapter aliases the window's backing length, positions, cut and put request
to the new engine. A spill copies the accepted window into the existing 1-KiB
append input and atomically replaces its old backing range through `VAEDIT`.
The original window buffer is separate and survives any failed private write or
index construction. `WDIRTY` tracks pending RAM spill; `WUNSAVE` remains set after
successful private spill because source Save has not occurred. Cursor positions
and document lengths stay 32-bit; local window offsets are bounded 16-bit values.

The read adapter is essential: `VAREAD` returns at most one span/backing record,
but frozen `WLOAD` expects up to its requested 128 bytes or EOF. `EDREAD` now
loops over those smaller pieces into a separate 128-byte accumulation buffer,
restoring caller position/request on return. It exposes zero count on failure.
This ensures 512-byte staging cannot overshoot when backing spans have irregular
lengths. `WREAD` then overlays accepted RAM bytes on the backing map, adjusting
suffix positions for insertion/deletion. It does not spill merely to read dirty
text. Its existing range-read error contract may report prior successful chunks;
callers must check `WERR`, not treat a partial buffer as a complete read.

Window error codes retain SUB input as **6**, map backend context conflicts to
**8**, and retain **7** for frozen mutation. Range/I/O/corrupt/busy/closed are
1/2/3/4/5. Backend `VERR` is preserved separately; it is not the window result.
Typing inside a usable window and cursor motion inside it require no BDOS calls.
Known document-size admission is also RAM-only. The common fast path is safe
because base length below `FF0000H` plus a maximum 1,024-byte window delta cannot
reach `FFFFFFH`; near that boundary it computes the full virtual length. These
limit checks are not evidence of a real 16-MiB file on this ROM.

## Failure, retry and close

A clean load failure leaves the accepted neighborhood and cursor intact. Staging
can retry without modifying the source or accepted window. A metadata read error
before private append likewise preserves dirty RAM and can retry the spill.
If a dirty spill succeeds but the following load fails, the old RAM neighborhood
and cursor remain accepted over the newly certified map; retry must not append
the same spill again. That transition has separate native byte checks.

Private append uncertainty intentionally **freezes further spills** in this
backend; it is not the general retry behavior of the earlier streaming reference.
The accepted RAM buffer, cursor, virtual length and old backing root survive;
full virtual reads remain available. Additional typing within RAM capacity can
still be accepted without I/O. A subsequent spill returns frozen status, and
Close refuses to discard dirty RAM. There is no qualified abandon/export/new-
workspace recovery workflow or arbitrary reset qualification yet.

A successful `WCLOSE` spills pending RAM and detaches the window. It retains
private files and the unsaved-document flag; it does not Save the named source,
reclaim history or implement general reopen/resume. Returning from shell or
changing source/media still needs future ownership/content revalidation. The
RAM path deliberately does not query external context for every character;
backing I/O checks it and refuses conflicts before accessing foreign files.

## Declared memory map

Code/state is **11,477 bytes**, 1,579 beyond the frozen append prefix. External
reservations total **5,205 bytes**, giving **16,682 reserved bytes**. The new
window/staging/output/read-accumulation reservations add 1,792 bytes. No document-
sized table or new append input buffer is introduced.

| Arena | Address range | Bytes |
| --- | --- | ---: |
| Code/state | `0100H..2DD4H` | 11,477 |
| Stack | `3D00H..3EFFH` | 512 |
| Node/check buffers | `4000H..40FFH` | 256 |
| Path | `4100H..415FH` | 96 |
| Structural scratch | `4200H..4274H` | 117 |
| Backing scratch/output | `4300H..43FFH` | 256 |
| Append input | `4400H..47FFH` | 1,024 |
| Append expected record | `4800H..487FH` | 128 |
| Contiguous read accumulation | `4880H..48FFH` | 128 |
| Accepted window | `5600H..59FFH` | 1,024 |
| New-neighborhood staging | `5A00H..5BFFH` | 512 |
| Virtual read output | `5C00H..5C7FH` | 128 |
| CRC table | `7000H..73FFH` | 1,024 |

This is a disjoint sparse map for this candidate, not integration with mature
before-image/journal Save arenas or a proven final UI/stack budget. The final
assembly guard preserves the 512-byte stack reservation; no new worst-case stack
proof or general application headroom claim is made.

The first **9,898 binary bytes** retain the owned-append SHA-256
`742b5e6b4f9a9a7efcc95de6ec9f4b1e8ff4e0bc38a5ba64b89fde686cd58716`. All 21
prior sources are unchanged. Frozen W03 source SHA-256 is
`0aa8b8314abbca2052767d130b4bc38f10b66f5647533645d5b297bdcc59b4f0`; its relocated
instructions intentionally bind to the new adapter. Historical reference and
append reports remain scoped to their prior probes, not relabelled as reruns.

## Evidence method and remaining gates

Native workloads compare complete virtual text against independent flat byte
buffers at 64/128/256 KiB, before/after spills and after arbitrary cursor edits.
They measure a 100-character zero-BDOS burst per file, capacity rollover, EOF,
backspace, NUL/high-bit/terminator preservation and SUB rejection. Every native
call checks source and unused insertion-file bytes unchanged. Adapter checks
cross 24 one-byte private spans with exact counts, input restoration and staging
canaries, plus selected failure/retry. Synthetic limit cases are labelled as
such, not claimed large-file capacity evidence.

Selected backing open/read failures, private write/close/flush/readback damage,
metadata-read preflight failure and real constrained-card exhaustion check
accepted RAM/cursor/map preservation. Explicit context-error mapping, further
RAM typing after frozen spill and refusal to close dirty failed state are
separate cases. Fault checks remain selected returned-error/read-damage evidence;
external replacement, raw controller/directory faults and resets remain outside
qualification. Initialization is serialized before parallel native loops to
avoid shared build-service output races without changing guest code.

## Recorded results

**31 new native cases** pass: four prefix/large-workload cases, 16 failure and
boundary cases, seven adapter cases and four context/state-transition cases.
The large histories contain **588 accepted character edits** (three 100-character
bursts and three 96-operation cursor-edit sequences), with complete virtual-byte
comparisons around spills. Reports are `vwwindow.json`, `vwfailure.json`,
`vwadapter.json` and `vwcontext.json` in Thorium's
`experimental/ted-paged/evidence/`; each pins source/runner/fixture/ROM identities.
Binary SHA-256 is
`1114efef6365d136682e517772499c017d693b79c6a2e9104013585ef799df29`.
Earlier append/reference cases retain their historical identities and were not
counted as reruns of this larger window probe.

| Initial source | Final virtual bytes | 100-character cycles | BDOS calls | Initial 612-byte spill seconds |
| --- | ---: | ---: | ---: | ---: |
| 64 KiB | 65,668 | 70,100 | 0 | 1.168202 |
| 128 KiB | 131,204 | 70,100 | 0 | 1.164267 |
| 256 KiB | 262,276 | 70,100 | 0 | 1.177607 |

Typing takes **17.525 ms total at 4 MHz**, without a backing call. The spill is
one complete native private append plus checked index publication: **1.16–1.18
emulated seconds**, not source Save. It appends 640 record bytes for the combined
612-byte window. After each 196-edit history, private log tails are 57,344 /
57,984 / 57,984 bytes. These tails are CP/M record lengths, not total allocated
blocks, source writes or controller traffic. Native timings are warm functional
samples excluding opening/model/verification reads, not physical-card latency
or a best-budget comparison with the streaming reference. Spill and movement
latency remain practical qualification work.

The actual full-card case retains a **4,613-byte accepted virtual document**
with no free allocation, private append frozen and metadata reads still ready.
The accepted dirty RAM buffer/cursor/map remain intact and the complete virtual
stream compares correctly. Close refuses to discard dirty frozen state. The
separate post-spill load-failure case confirms that retry does not duplicate the
already certified private payload. These do not qualify arbitrary resets or
controller/directory failures.

A specific efficiency alternative remains open: track the changed interval
inside the RAM window and spill only that insertion/deletion/replacement, rather
than copying unchanged neighboring text into every private payload. For example,
the current 100-character end burst spills a 612-byte window (640 private record
bytes); a checked interval path could append 100 bytes (128 record bytes) but
may require more index descriptors. Pure deletion could avoid appending text.
Measure total metadata/payload I/O, CPU, RAM and failure behavior before adopting
that extra bookkeeping; no speedup is claimed from this design observation.

Next compare complete window spills and allocation/history cost with the
streaming-index reference under genuinely equal total RAM and qualified failure
contracts. The current candidate still needs production space reservation,
registered root/undo ownership and reclamation, general retry/abandon/reopen,
source-before-image and size-changing Save integration, required-console UI,
practical/hardware measurements, independent review and controlled distribution.
Typing-speed evidence alone does not qualify spill latency or finish W04/W10.
Existing TED and public bundles remain unchanged.
