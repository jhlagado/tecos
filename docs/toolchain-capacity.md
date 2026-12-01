# Toolchain capacity and the next TAS/TED work

18 November 2026. This study prioritizes TAS improvement, retains Baza as the
current compiler baseline, and derives the editor architecture from the tools.
It supersedes the earlier RAM-only clipboard/whole-file TED proposal. No new
TAS or Baza production change is made by this study; the prior local TAS
animation remains present. No fixed 48 KiB document target was agreed.

## Current scope decision

The user accepts TAS's present capacity as adequate for now, given successful
real builds and stress cases beyond normal source/output sizes. Do not make
another representative 22–32 KiB benchmark a mandatory prerequisite, and do
not start a disk-backed symbol/fixup or two-pass redesign merely to maximize
capacity. Retain existing evidence and limits. Revisit capacity if an actual
useful workload fails or source organization becomes an unreasonable burden.
This is a practical scope decision, not a claim that all possible programs fit.
The latest owner direction prioritizes the experimental disk-backed TED
successor now. Known TAS reliability repairs remain separate backlog.
The capacity investigations below remain optional background, not committed
implementation work.

## The answer: useful tools, with different capacity constraints

Both tools already accept source much larger than TED's current text buffer.
Neither needs to keep the complete source in RAM. TAS is useful for native
utilities, drivers and substantial applications: it builds TAS, TED and TDB.
Baza is useful for games, numerical/text programs and hardware applications:
Caverns is a substantial working example, not just HELLO. Its lack of native
BASIC files/channels remains a limitation for file-oriented applications; TAS
can use CP/M and TEC-OS interfaces directly. This is not a claim that every
classic BASIC program or arbitrary third-party assembly source is compatible.

There are three separate budgets:

1. **Source text:** streamed from files. Text length does not directly equal
   memory needed to build it.
2. **Build-time state:** assembler symbols/fixups; compiler line/symbol tables,
   parser state and temporary runtime-module loads.
3. **Runnable output:** code, static data, selected runtime, stack and dynamic
   data must fit the target memory map. A buildable binary need not be a
   runnable COM in the current TPA.

An editor limited to 20–25 KiB would constrain these tools unnecessarily.

## Measurements from this working tree

TAS is local candidate SHA-256
`00e34db203603062c985c31ee53bdd21cb505281d388c8d64155d31cd9b6ccc4`,
11,098 bytes, including the earlier animation. Baza is checked-out `eee4ee6`:
compiler SHA-256 `f8d4b8944be95451faa7aa0bc99e611f6793b7d4a8e413344e951e26ede07498`,
13,440 file bytes; matching RTL SHA-256
`29c07740630069921f93581c8527d5db057c63a073a95b37c7a020df92ae5e38`.
The native integration probes use the current TEC-OS `c02f4f1` build, ROM
SHA-256 `35893cab810bf6757e5992ec492ec37a113828674e33d10da2e48dfa706b0bc8`.
These identities matter: older README figures and older Baza qualification
reports describe other compiler/runtime versions.

| Probe | Source | Result |
| --- | ---: | --- |
| TAS, 15,000 NOPs plus RET, with ordinary inline comments | 420,005 bytes; 15,001 lines | 15,001 output bytes, successful host assembly |
| TAS assembling its own current sources on TEC-OS | 253,611 bytes across 23 ASM files | 11,098-byte image reproduced, 11,136 record bytes; padding checked |
| TAS flat image near the documented address limit | 23 source bytes | 65,279 output bytes assembled in the host harness |
| TAS, 2,000 distinct eight-character globals | 28,000 source bytes | Success |
| TAS, 2,500 distinct eight-character globals | 35,000 source bytes | Out of memory at global 2,234 |
| TAS, 1,500 forward words before their definitions | 40,500 source bytes | Out of memory at unresolved use 1,210 |
| Baza HELLO, shell resident | 34 source bytes | 512-byte COM; ran and printed its greeting |
| Baza, 2,048 long REM lines plus PRINT/END | 224,211 bytes; 2,050 lines | 512-byte COM; ran and printed LARGE SOURCE OK |
| Baza, current TEC-OS Caverns, shell resident | 18,405 bytes; 285 lines | 29,056-byte COM; startup, LOOK, QUIT and N returned to shell |

The large BASIC source probe establishes streaming, not the complexity of a
224 KiB active BASIC program: REM text emits no corresponding application code.
The TAS instruction probe is likewise a low-symbol synthetic workload. The
small-source dense-symbol failures show why a source-byte limit alone is a
poor measure of assembler usefulness. TAS's current self-build DBG reports
580 global symbols; this is appreciably below the synthetic dense-global limit.

The native probes ran through real ROM BDOS/filesystem execution in emulation,
with no recorded memory violations. They are functional integration checks,
not the full Baza pinned qualification suite or a hardware/performance claim.
The imported TEC-OS fixtures emit Node's zero-test summary; that summary is not
counted as test evidence. The explicit compilation, byte comparison and
execution assertions are the checks. The short Caverns route is not a new
full-game qualification for this compiler.

Reproduce from Thorium:

```sh
node tools/qualification/tas-capacity.mjs
node tools/qualification/tool-capacity-native.mjs ../tecos ../baza build/tool-capacity-native.json
```

The second command requires the previously prepared TEC-OS build/dependencies.
It creates fresh in-memory cards and writes only its host report. Inputs and
outputs are identified in [retained results](evidence/tool-capacity/native-results.json).
[Host capacity results](evidence/tool-capacity/tas-results.json) use the existing
BDOS shim at B806h; their symbol limits must not be presented as universal TPA
limits. Host cycle counts exclude actual disk and console execution.

## December 2026: BAZC's symbols

Baz's compiler, about 1,474 symbols, assembled with only about 12 symbols
to spare under `0dc08fd`. Its peak heap was about 26.7 KB: 16.7 KB of
symbols and about 920 pending references, most of them to the workspace
equates that `DATA.ASM` defines last. Three changes raised the spare to
about 310, with the same output bytes:

- A later word field on a symbol that already has a pending chain takes a
  6-byte entry with no error place (`PSHORT`, marked by `PKSHORT` in
  `PKIND`, on its own free list `PFREES`). The chain's first entry keeps
  its place, so an undefined symbol is still reported at its first use. A
  word range error on a short entry is reported at the definition.
- When the heap meets the image and only `WINTAIL` is left, `slide` keeps
  `MINTAIL`, 256 bytes, instead of failing. Far fields are patched in the
  work file, so a short tail costs only speed near capacity.
- `BSS0` moves from 3000h to 2D00h, a page past the code.

Measured on Tecos with Baz `main`'s compiler: about 12 spare symbols
before and about 310 after. When `DATA.ASM`'s equates are defined before
the code, as TAS's own `data.asm` already is, the figure is about 734.
On the host runner, N routines each called before being defined fit up
to 1,238 before and 1,447 after.

Pending entries still grow with forward references, and symbols still
live in RAM. Capacity for still larger sources is a design question:
symbols or fixups streamed to the work file, or a second pass.

## What bounds TAS

TAS reads a 1 KiB source window, emits in one pass, and keeps symbols and pending
references in an arena above its workspace. Flat images can spill to a work
file; the current retained image tail is 4 KiB. SVC output stays resident.
A defined eight-character global consumes 13 symbol bytes. Each unresolved use
adds an 11-byte pending record until definition. Local scopes and resolved
pending records can release/reuse storage. Source ordering and name lengths
therefore matter, as do the number of simultaneously live references and the
TPA entry supplied by TEC-OS.

The [language contract](language.md#limits) documents eight-character names,
128 characters of active code per line, 255 distinct source parts, nine include
levels and 16-bit source line numbers. Source over 65,535 bytes is accepted;
line numbers over 65,535 wrap in debug information. The source record counter
is also a word: the documentation's “any size” is not a qualified promise of
unbounded correct source metadata/resumption. Test large-file coordinates and
include resumption before extending that claim. Flat output approaching 64 KiB
is meaningful for ROM/HEX/data generation, but exceeds the ordinary runnable
TPA. COM execution additionally needs its own stack/workspace. There is no
existing automatic linker/overlay manager to assume for a large editor.

## What bounds Baza, without another squeezing campaign

The packed 13,440-byte compiler expands to a **20,679-byte memory image**,
including its workspace and 768-byte private stack, according to the matched
`dist/compiler-build.json`. Smaller disk size is not that same RAM saving.
It reads 128-byte source records into a physical-line buffer of at most 255
bytes, and makes two source passes with consistency checks. Its source byte
count is 32-bit with a 2^31 guard; that is an implementation guard, not a
capacity or performance guarantee for gigabyte BASIC programs.

It streams generated output rather than retaining the complete output image.
Numbered-line entries use four RAM bytes each and symbol records use eight;
these grow towards one another above the compiler. Runtime modules also need
temporary load space there. Thus 2,048 lines alone cost 8 KiB in line entries,
and variables/features reduce remaining capacity. There is no honest universal
maximum source size in bytes or BASIC lines independent of program contents.

The compiler requires the emitted image plus a minimum 768-byte runtime stack
to fit below the actual BDOS entry. Arrays, strings and runtime evaluation need
additional headroom. Our two-volume shell configuration had 42,752 TPA bytes.
The current Caverns logical image was 28,946 bytes, leaving 13,038 bytes above
it after that minimum stack reservation, **before dynamic allocations**.
That is substantially healthier than the older builds' few-KiB figures, but
is not a guarantee that arbitrary arrays or input strings will fit. The game
has 54 rooms; the observed short play/exit route confirms practical usefulness.

Retain this matched compiler/library pair and its documented limitations.
Additional Baza compression is not the next prerequisite for useful editing.

## TAS first: a bounded improvement sequence

1. **Reliability before expansion.** Address the [review findings](tas-review.md):
   checked publication/rollback, correct source-read status handling, and a
   meaningful close/rename/read-fault harness. Include the separately documented
   work-file and diagnostic failure cases when defining the repair's scope.
   Do not relabel unsuccessful output as written or discard its previous good
   copy. Keep build/self-host and generated-byte checks.
2. **Capacity reporting and a real corpus.** Measure symbol bytes, pending-record
   peak, image-window size, I/O and available TPA on TAS/TED/TDB, TEC-OS ROM and
   relevant Baza assembly inputs. Include early-defined and forward-heavy
   versions, source over 64 KiB, line/record counter boundaries, SVC, HEX and
   memory-starved profiles. Report which resource exhausted memory rather than
   promising a single “maximum source file”.
3. **Recover space with measured, conservative changes.** Current code ends at
   2C5Ah while BSS starts at 3000h. A scratch-only BSS=2D00h experiment reclaimed
   768 bytes: the eight-character-global failure moved from 2,234 to 2,293.
   Also reducing the retained image tail to 1 KiB moved it to 2,391. These are
   small feasibility probes, **not adopted or fully validated candidates**;
   no correctness, speed or disk-write trade-off is inferred from that one
   test. [Recorded variants](evidence/tool-capacity/tas-variants.json).
4. **Use evidence to choose a larger metadata change.** Only if worthwhile
   real workloads still fail, compare streamed fixups/disk-backed symbol data
   or a two-pass strategy with the current one-pass arena. Include source
   consistency, diagnostics, debug sorting and I/O costs. Do not first grow
   the in-RAM source window or revive rejected restart-vector compression.

Keep the current instruction/language surface stable during this work. Optional
new assembler features and a general linker are separate proposals, not
prerequisites smuggled into the capacity investigation.

## Editor requirements derived from these results

The revised [TED design](ted-next-editor.md) uses a disk-backed document and
file-based block import/export. Its first acceptance corpus must include the
measured **420 KB ASM file**, **224 KB BASIC file**, ordinary module-sized
sources and multi-file projects. A 512 KiB stress fixture is a reasonable first
engineering test beyond those examples, not a newly agreed product ceiling.
Use wider offsets and disk-backed indexes so a hidden 16-bit offset or an
all-lines-in-RAM index does not recreate the old limit.

Give RAM to executable code, a useful working window and bounded caches.
Choose window/overlay sizes after latency and I/O measurements on real source;
do not pre-allocate an arbitrary full-document buffer. Treat saved binary
capacity and free disk space as distinct from editing/source capacity.

Required consoles remain PICO9918, serial and character LCD 20x4. GLCD alone is
optional. Shift-arrow is primary selection with mark-mode fallback. Files are
the core clipboard/export/import mechanism. Use the maximum *safe* TPA by
releasing expendable residents through supported OS paths; never overwrite
resident services or appropriate TEC-OS's EXPAND 1 cache. The current shell
provides TED's chained workflow, so removing it requires a tested launcher and
return contract. Warm boot alone does not prove it reinstalls removed services.

The order is therefore **TAS reliability and capacity → measured disk-backed
TED storage/launch prototype → full editing features and required consoles**.
Baza remains a useful fixed baseline throughout. No application changes are
needed just to express this revised order.


## Program termination belongs to the OS

Checked against current TEC-OS source and three native-emulator probes:
`RET`, `JP 0000h` and BDOS function 0 each entered WBOOTR once, returned to
`A:SYSTEM>` and recorded no memory violations. This is already transparent
for an ordinary COM: CMDRN1 pushes 0000h as the initial return word
(`tec-os/src/cpm/ccp.asm`, lines 452–481). RET does not currently jump straight
back into a resident shell. Programs that replace SP must restore a valid
entry stack before their top-level RET; they can instead use JP 0 or BDOS 0.
Subroutine RET and service INIT/REMOVE returns remain ordinary returns.

The proposed maximal-TPA launcher should retain these existing termination
conventions, converging through the OS's termination/hook path. Record any
resident eviction/recovery obligation in OS-owned state outside the released
TPA. Programs should not choose a different exit instruction based on whether
eviction occurred. A normal path may reuse an intact command environment;
an evicted environment requires reconstruction/reload before resuming its
shell or command continuation. Never return to an address in released RAM.

Do not equate “no eviction” with “no cleanup”. Current WBOOTR disables IRQs,
normalizes banking and the stack, releases hardware ownership, rebuilds/sweeps
page zero and hooks, resets CP/M state, restores the video console and attempts
the pending-write flush before CCP entry. Existing BIOS warm-boot hooks,
BDOS 108 status, error/abort versus normal chain continuation, user/drive/DMA
semantics and retained dirty data on flush failure need preservation. Other
unsafe states can also require recovery without an eviction. A fast path
must prove those invariants, not bypass the warm-boot hook because a flag is
clear. TEC-OS's existing warm boot is ROM-resident cleanup, not a disk reload
of the OS, and does not automatically reinstall evicted services.

Measure the current exit cost before introducing a fast path. Validate all
three program exits with and without supported eviction, including replaced
stacks, console/vector ownership, MON3 hooks, disk failures and TED's chained
build return. No termination/eviction implementation is changed by this study.


The subsequent agreed [launch/recovery plan](launch-recovery-plan.md) specifies
explicit EVICT pre-load handoff, startup replay after eviction, and protected-RAM
shell suspend/resume contract. It supersedes tentative chain-ownership options
and proposals to restore arbitrary manually loaded services.

The subsequent COM-format decision rejects embedded eviction descriptors.
COMs stay raw; explicit EVICT provides pre-load space, and a callable OS
operation can provide workspace to an already loaded program. See the launch
plan for immediate-target versus post-recovery continuation ordering.


Subsequent editor sizing decision: the user now specifies **64 KiB text as the
minimum editing target**. The larger 420 KB/224 KB tool probes remain scaling
evidence, not the first editor acceptance requirement. The TED design records
a measured-to-be paged-gap candidate with small transfers and a larger RAM
working set; earlier statements that no size target was agreed are historical.
