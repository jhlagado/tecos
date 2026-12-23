# TED after the toolchain-capacity investigation

20 November execution update: [current work-item roadmap](https://github.com/jhlagado/origo/blob/ted-paged-roadmap/studies/p2-thorium/stages/ted-paged/roadmap.md).
PG1 and the first PG2 native span prototype have retained evidence. Saved
documents must remain ordinary text files; private working/index state is not
a new required document format. Compare selective block and affected-suffix
saves with full replacement using verified platform capabilities and recovery
tests. Current TED remains unchanged.

Updated 18 November 2026. This replaces the earlier proposal to retain the
whole-file gap buffer and an in-RAM clipboard. It records the subsequent user
direction: a CP/M file-oriented workflow, larger documents, TAS improvement
first, Baza retained as the current baseline, and GLCD as the only optional
console. It is a design, not implemented or hardware-qualified behavior.

The measurements and TAS work sequence are in
[Toolchain capacity](toolchain-capacity.md). TAS already assembles a 420,005-byte
single source and rebuilds itself from 253,611 bytes across 23 files. Baza
compiled and ran a 224,211-byte REM-heavy source and compiled the useful
18,405-byte Caverns game to a 29,056-byte COM. TED should support the sources
these tools accept, rather than impose a 20–25 KiB document ceiling.

## Order and compatibility

1. Develop the experimental paged TED successor now, with a minimum 64 KiB
   document target. PG1's native read cache is implemented under
   `experimental/ted-paged`; editable pages and safe Save are next. Retain the
   existing TED executable and source until comparison and review.
2. Measure memory, I/O and edit response before choosing the working-set size
   or additional overlays. Tecos eviction/recovery work is separate and is
   not a dependency of this editor prototype.
3. Add the complete selection/undo/navigation/help workflow on all required
   consoles, then source-editing conveniences.

TAS capacity is accepted as adequate. Its known reliability issues remain
separate backlog; capacity redesign and further Baza squeezing are deferred.
The active [Origo tracker](https://github.com/jhlagado/origo/blob/777a2e3a4bc58252d9c25b11480d8af52cd90a6c/studies/p2-thorium/stages/ted-paged/plan.md)
records the owner direction and implementation stages.

Required: **PICO9918 at 32/40/80 columns, serial ANSI and HD44780 character
LCD 20x4**. Optional: GLCD 21x8. Required-console behavior is part of completion,
not a deferred enhancement. GLCD availability must not determine core commands.

Preserve TED's semantic edit boundary, incremental presentation and useful
build/run/error-return workflow where their contracts fit. Replace the document
backend behind a revised interface. Logical offsets remain appropriate, but
current 16-bit offsets, arena pointers, scratch contracts and one-splice change
records are not automatically a sufficient interface for a disk-backed document.
The old gap buffer can inform a local editing window; it must no longer define
maximum document size.

## Documents live on disk; RAM provides the working set

Use a private working snapshot plus append-only inserted text/edit records,
with a disk-backed sequence/index describing the current logical document.
Prototype this approach before committing the exact record/index layout. The
original named source must not be modified during editing. A failed or cancelled
edit leaves the previously committed logical document intact.

Cache the current editing neighborhood and a bounded portion of its index in
RAM. Small documents can fit wholly in the cache; larger documents use the
same commands. Do not store a descriptor or line-index entry for every edit or
every line permanently in RAM. Use wide offsets and spill index pages as well
as text; otherwise metadata becomes the new file-size ceiling. Cache physical
pointers cannot survive eviction or mutation.

Local typing/navigation should normally hit RAM. Crossing a cached boundary,
long-distance Go To, search and bulk operations can read disk in blocks, with
visible progress and cancellation at safe boundaries. Coalesce typing and
batch sequential I/O; a disk write for every character would be unacceptable.
Specify when dirty cache contents are flushed. Do not claim crash-proof editing
merely because some work records have reached disk.

The agreed minimum is now **editing a 64 KiB text file**, including growth,
save and block operations across the old RAM ceiling. This supersedes the
previous lack of an agreed size target. Larger measured tool inputs (420 KB
ASM, 224 KB BASIC) are useful later scaling probes, not prerequisites for the
first 64 KiB milestone. Do not impose an arbitrary 48 KiB ceiling. Use wide
logical offsets: 65,536 bytes and its exclusive EOF do not fit in a 16-bit
length even though local RAM addresses do.

Free disk space is a real budget. Working snapshots, clipboard, undo retention
and save temporaries may exceed a small SYSTEM volume even when each source
fits. Select a work drive/volume with adequate space, show its location and
handle exhaustion before changing state. Do not assume drive B always maps to
WORK, or silently fill the source volume. Document both RAM and disk requirements.

## File-based blocks, clipboard and import/export

The core commands are **write selected block to a named text file** and
**insert a named text file into the document**. Copy/Cut/Paste use these with
a default clipboard file. The clipboard is a persistent snapshot, not a live
reference to the original source and not a large reserved RAM block. Ordinary
CP/M tools and other applications can read/write the text-file convention.
Named block files also provide several reusable snippets without a GUI.

Define clipboard location (drive/user context), ownership, text termination,
record padding and safe replacement. Keep exported payload ordinary source
text; do not require another program to understand a private clipboard format.
If exact-length metadata is needed internally, keep it separate from exported
text. Preserve the previous clipboard until its replacement is complete, and
never silently overwrite an unrelated existing file chosen as a default.

Cut writes and verifies the clipboard before committing deletion. Paste/import
streams validated text into private working storage, then commits the new
sequence only when complete; disk/read failure must not leave half an insertion.
Replacing a selected range is the same atomic logical operation. Preserve
selection, dirty state and the old clipboard on rejection. Pasting changes the
working document, not the source file on disk until Save.

These operations need a small transfer buffer. They may take visible time for
large blocks, but should not require a document-sized temporary RAM allocation.
Copying from a file also being edited must operate on a defined stable snapshot.

## Selection, undo and source editing

Shift-arrow is the primary selection control. Tecos's matrix scanner already
detects Shift plus an arrow but emits an ordinary arrow sequence. Add opt-in
modified-key reporting, enlarge its sequence queue and decode standard modified
CSI sequences in TED. Preserve older applications' input behavior. Three-key
chords need additional scanner work and are not assumed available.

Ctrl-B mark mode plus ordinary movement remains the serial/keyboard fallback.
Use anchor and active end as logical offsets with a half-open range; support
selection in either direction, across cache boundaries and past the viewport.
Whole-line selection and Select All are conveniences over the same range model.
Never split a CRLF pair; keep tabs as bytes and support an unterminated last line.

Proposed control surface, preserving current save/quit/find/replace and the
function keys (F1 help, F3 open, F5 run, F9 build; `^T` is retired):

| Input | Action |
| --- | --- |
| Shift-arrow | Move active selection end |
| Ctrl-B | Begin/freeze mark selection using ordinary movement |
| Ctrl-L / Ctrl-A | Select line / select all |
| Ctrl-C / Ctrl-X / Ctrl-V | Copy / cut / paste through default block file |
| Delete / Backspace | Delete selection, or ordinary character operation |
| Ctrl-Z / Ctrl-U | Undo / redo |
| Ctrl-Y | Delete current logical line |
| Go-to key, to choose | Go to source line; `$` for end of document |
| Keys to choose | Line home/end and page up/down fallbacks |
| Escape | Cancel prompt or selection; preserve document and clipboard |

The Ctrl-U redo choice keeps TECM8's useful Ctrl-Y delete-line convention.
Ctrl-G, Ctrl-N and Ctrl-P are retired and ring. Ctrl-Down and Ctrl-Up go to the
next and previous match, and on the matrix Right then Backspace deletes forward.
Copy clears the selection after committing its snapshot; subsequent editing
cannot change what Paste inserts. Typing/Newline/paste replace a nonempty
selection. An empty selection is harmless. Keep command policy centralized and
discoverable.

Undo belongs in the disk-backed edit history with a bounded RAM cache. Retain
references to the original/inserted snapshot data rather than duplicating large
removed text in RAM. Coalesce adjacent typing/backspacing into useful actions;
break groups at movement, commands, Newline and changes of edit kind. Cut,
paste, indentation and replacement are atomic history actions. New edits after
Undo discard the redo branch. Dirty state tracks the saved revision, not just
whether Undo occurred. Evict/compact complete history actions only, preserving
live document and clipboard data. If history is deliberately bounded, disclose
its limit and never silently offer an unavailable undo.

Saving streams the logical document to a new file, checks writes/close and
publishes safely. Preserve old backing data still referenced by undo, including
after Save; overwriting that data would corrupt history. A separate working
snapshot avoids treating the source pathname as immutable after publication.
Restore history across a tool chain only when document identity/content and
version checks match. A changed external file invalidates it visibly. Corrupt
or missing work files must not be treated as an empty successful document.

Then add block indent/outdent, optional autoindent, backward search and a
query-replace loop (Replace/Skip/All/Cancel). Search/replace must traverse disk
windows correctly. Preserve existing tabs and literal text. Avoid a giant
in-RAM transaction for Replace All: prepare a new logical version/work stream
and publish it only on success. Defer rectangular selection, syntax colouring,
macros, BASIC renumbering and multi-buffer resident UI until the core workflow
is reliable and measured.

## Full TPA and executable/overlay trade-offs

Current TED's built boundaries are resident end 23FFh below 2400h (one byte
spare), workspace end 2684h at its limit, and the text base at 35EAh. RST 1
to RST 5, with each routine's first instructions in its slot, paid for the
function keys and put the workspace back at 2400h. They require a
planned re-layout; they are not evidence that the machine is out of all RAM.
The old whole-document capacity is no longer the design objective.

Use maximum safe TPA through supported release of expendable residents,
preserving essential disk and active-console services. Never overwrite a live
resident, borrow Tecos's EXPAND 1 block cache or require extra banks for basic
editing. The shell currently provides TED's command chaining. Reclaiming its
RAM requires a tested launcher, service-unload ordering, build/run handoff and
return/reload contract. Ordinary COM RET, JP 0 and BDOS 0 already converge
on the warm-boot path; retain that transparency. The OS must choose reuse
or reconstruction from its own eviction/recovery state, without requiring
a special program exit convention. Normal cleanup remains required even
without eviction. Current warm boot alone does not establish that removed
services are reinstated; see the termination analysis in the capacity study.

Cost resident code, workspace, terminal screens, stack, disk buffers, index
cache and text cache together. Compare sensible cache sizes after measuring;
more executable code can reduce cache without shrinking the document ceiling.
Keep input, mutation, window management and incremental redraw resident where
needed for responsiveness. Consider overlays for cold help/file-management
paths only if measured savings outweigh loading/state complexity. Existing
startup overlay reuse is useful, but not proof of a general runtime overlay
manager. Do not revive rejected restart-vector compression.

## Presentation on required consoles

PICO and serial can display selection through reverse video; keep the cursor
visible within highlighted text and invalidate old/new selection rows even
when no document byte changed. Show off-screen selection state in the status
row. Help should occupy a temporary screen and page at the actual geometry.

Serial is a required target with the same commands. Accept standard modified
arrows and appropriate Home/End/page-key variants. Parse complete bounded
escape sequences, including delayed input; parameters from unknown sequences
must never leak into source. Some terminal software intercepts Shift-arrows,
so keep mark-mode fallback. Tecos currently polls serial without a receive
buffer: test fast terminal paste separately and design supported pacing,
buffering or flow control before promising reliable bulk terminal input.

For character LCD 20x4, use three text rows and one compact status/prompt row,
with horizontal scrolling, hardware cursor where appropriate and explicit
selection markers/range information. HD44780 has no general inverse-video
attribute. Prototype marker legibility without assuming graphical-LCD features.
Its current driver is status-only, not CON; it lacks clipped terminal writes.
Provide a proper Tecos backend/service with matrix input, 20x4 geometry,
addressing, clear-to-EOL and required scroll/redraw semantics. Define routing
without stealing an existing IOBYTE meaning. Coordinate boot/volume/status and
fatal-message ownership; restore normal LCD use on exit. Avoid whole-screen
clear/redraw on every key. GLCD support remains optional.

## Acceptance evidence

- Open, navigate, search, edit and save documents larger than the RAM cache;
  compare complete saved bytes. Include many short lines, long comments,
  CRLF split at disk boundaries, tabs and unterminated EOF.
- Copy/export/import/cut/paste beyond cache size; replace shorter/equal/longer
  selections, paste repeatedly, cancel and inject read/write/close/full-disk
  failures. Old source/clipboard and committed document survive rejection.
- Undo/redo across cache eviction, Save and tool return, grouping and redo
  invalidation; verify saved-revision dirty state and history compaction.
- Check normal/modified/delayed/incomplete escape input, all four Shift-arrows,
  help/prompts and highlight/cursor behavior on every required console.
- Retest TED→TAS→TED failure/fix/build/run and Baza's existing build protocol,
  with maximal-TPA launch and realistic resident-service configurations.
- Measure code/RAM/disk budgets and worst-case search/window/edit latency;
  verify recovery and safe exit before accepting an overlay scheme.

This is an ordered implementation design. It does not claim the storage,
launcher, console changes or new editor features are already built.


The subsequent agreed [launch/recovery plan](launch-recovery-plan.md) specifies
explicit EVICT pre-load handoff, startup replay after eviction, and protected-RAM
shell suspend/resume contract. It supersedes tentative chain-ownership options
and proposals to restore arbitrary manually loaded services.

The subsequent COM-format decision rejects embedded eviction descriptors.
COMs stay raw; explicit EVICT provides pre-load space, and a callable OS
operation can provide workspace to an already loaded program. See the launch
plan for immediate-target versus post-recovery continuation ordering.


## Paged-gap working-set candidate for the 64 KiB milestone

Recommended starting architecture, pending measurement: preserve a local gap
for responsive edits, use a disk-backed ordered sequence of small logical text
pages, and retain a generous neighborhood of pages in RAM. A 12–16 KiB working
set and 1–2 KiB logical pages are sizing experiments, not finalized allocations.
They distinguish cache size from disk transfer size: do not load/evict a whole
20 KiB region on crossing one boundary. Keep neighboring/recent pages and use
hysteresis so moving back one line cannot immediately demand the old region
again. Basic typing/navigation within resident pages does no filesystem I/O.

Use page IDs, used lengths and line counts to describe logical order. Splitting
an overfull page changes only local pages/index entries; it must not shift the
rest of the disk file. Support lines/CRLF spanning pages. Empty and underfull
page handling prevents unlimited fragmentation. Versioned work pages or staged
writes must keep failed I/O from publishing half an edit; the current named
source changes only through Save. Sequential Save removes gaps/page structure
and emits normal CP/M text. This can implement the prior working-snapshot
model without requiring a complicated general piece tree up front.

The 64 KiB target permits a small current-page index: for example, 64 eight-byte
entries cost 512 RAM bytes, excluding lookup scratch, versions and cache state.
That example assumes bounded occupancy/merging and does not establish a final
record format or a 64-page maximum. Disk-spill/cache metadata if larger targets
are later supported; do not reintroduce an all-lines-in-RAM index.

Tecos currently provides **30 cached 512-byte sectors (15,360 data bytes)** in
EXPAND 1, with additional metadata. Treat that as shared OS caching for data,
directories and other users, not another guaranteed 16 KiB TED buffer. TED's
logical edit cache avoids repeated BDOS/document work as well as physical I/O.
OS write-behind may flush at console reads/API boundaries, so stage/coalesce
edits in TED RAM rather than relying on the OS to defer every keystroke write.

At the user's hypothetical 10 KiB/s, a 20 KiB transfer alone takes about two
seconds; 1 KiB about 0.1 seconds; 2 KiB about 0.2 seconds. Dirty eviction plus a
read may incur both costs, and real filesystem/card overhead adds more. These
are arithmetic illustrations, not measured SD throughput. Compare 512-byte,
1 KiB and 2 KiB paging, cold/cache-hit reads, dirty writes and reverse scrolling.
Measure on the actual bit-banged path before selecting a page size. Read-ahead
must be bounded and input-safe; serial is currently polled without a receive
buffer, so an apparently idle blocking prefetch cannot simply be assumed safe.

Acceptance must measure ordinary local typing, slow scrolling, repeated motion
across a boundary, Go To/search far away, page splits, large paste and Save,
on required consoles. The goal is RAM-speed local editing with occasional
small predictable I/O, not a claim of zero pauses or a proven optimal layout.
