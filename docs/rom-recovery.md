# ROM inventory and recovery choices

I am aiming for 1–2 KiB of free ROM while preserving a useful TPA. I will
compare structural changes and temporary service lifetimes before moving
established functionality out of the core. The present CCP/SHELL split already
reflects work to save TPA, so I will preserve it in the first comparisons.

## Measured account

This is the recovery checkpoint before the optional
[supervisor bridge](supervisor.md). That subsequent increment costs 86 ROM
bytes. Preserving caller IY adds four bytes and joining the single-caller
image transfer saves four, leaving 132 free with the same workspace and TPA.

The direct-loader checkpoint at `1632fca` uses 16,256 of 16,384 bytes, leaving
128 free. The BIOS entry layout experiment recovers 43 bytes, leaving 171 free.
It changes no workspace, service allocation or TPA boundary. Its 45 focused
housekeeping and video checks pass. Moving ECHO and CLS into SHELL then saves
another 47 bytes, leaving 218 free. SHELL grows by 61 bytes within its existing
five pages, so TPA remains unchanged. All 164 affected tests pass; comprehensive
qualification remains deferred.

| Source area | Current ROM bytes | Main responsibilities |
| --- | ---: | --- |
| Boot, ABI and BIOS | 1,182 | Reset, recovery, page zero and CP/M hardware entries |
| Tables, font, geometry and messages | 1,223 | Dispatch tables, packed font, disk geometry and text |
| Console, keyboard and display handling | 2,283 | Serial, matrix input, LCD fallback and terminal operations |
| Card, volumes, cache and housekeeping | 3,298 | SPI/SD, container validation, mounting, cached I/O and persistence |
| Command processor | 2,581 | Prompt, launching, recovery commands, scripting and shared UI helpers |
| BDOS | 3,663 | CP/M file, record, directory, user and console operations |
| Numbered hardware and registry dispatch | 594 | ABI dispatch, device calls, glyph decoding and registration |
| Service loader | 1,342 | Validation, transfer, relocation, INIT, registry and removal |
| **Total** | **16,166** | **218 bytes free** |

These are source-area accounts, not independently removable components. Some
responsibilities cross their boundaries. Moving the BIOS entry calls changes
which source file owns bytes without moving them into RAM. Code occupies
14,932 bytes, read-only data 1,223 and reset/ABI entries 11.

Fixed workspace remains 1,480 bytes, excluding the card-dependent allocation
vectors and entry stub below it. Bare TPA remains 47,093 bytes on the reference
card, 47,157 on the starter and 46,389 with four G8M drives. The cache separately
holds thirty 512-byte lines in EXPAND 1. Its declared spare region is 768 bytes;
executing services there would require a banking and call-stack design.

The exact module extents, source identities and ROM hashes are in
[the census](rom-recovery-census.json). With the layout saving, another
806 bytes would give 1 KiB free, or 1,830 bytes would give 2 KiB.

## Core dependencies

The current loader depends on BDOS file reads, which depend on BIOS, mounted
volume state, cache and SD access. Moving that chain wholesale into a service
would need a different bootstrap. The ordinary service loader cannot load its
own prerequisites.

Cold boot and recognised-reset recovery also share volume code with runtime
administration. Of the 425 bytes in `volsvc.asm`, the first 156 implement
reselection and descriptor checks used by reset. The later 269-byte region
contains runtime volume operations and shared helpers. Its whole-module count
therefore overstates the possible saving from an administration service.

The 810-byte terminal implementation serves the ROM's fallback LCD as well as
loaded display drivers. Its 580-byte escape-handling region also contains
scrolling helpers used by plain line feed. An extended-terminal service needs
an explicit split between basic output and optional editing operations.

The packed font occupies 392 data bytes and its decoder 81 code bytes. These
473 bytes are already compact. VDP font upload has a bounded operation lifetime,
but GLCD redraw fetches glyphs during ordinary console output. A font service
could be transient for one device and remain resident for the other. Loading
it through BDOS during an active BDOS console call would violate nonreentrancy.

## Wider choices

| Area | Measured boundary | Possible experiment | Cost or dependency to resolve |
| --- | ---: | --- | --- |
| Runtime volume operations | 269 code bytes, gross | Load an administration service for a foreground request, then unload it | Retain reset/bootstrap helpers and price the call interface; insufficient alone for the target |
| Font provision | 473 code/data bytes, gross | Supply font data during driver setup and release temporary loading code | GLCD's continuing glyph use, existing ABI callers and any added resident pages |
| Extended terminal | 580-byte region including shared helpers | Separate optional terminal editing from fallback-console output | Retain scrolling, define service lifetime and preserve drawing/stack contracts |
| Cache and housekeeping | 1,240 bytes including relocated BIOS entry calls | Review representations and shared paths before changing policy | Acknowledged writes, retry fairness, bank ownership and performance remain observable requirements |
| BDOS | 3,663 code bytes | Analyse shared filesystem paths and rarely used operations | Preserve CP/M calls; dynamic loading must happen outside an active BDOS operation |
| Boot/container handling | 760-byte boot and 750-byte container modules | Identify cold-only work and assess a staged bootstrap | Missing-card and failed-load recovery must remain available |

The rows overlap through shared helpers and public interfaces. Their gross
counts must not be added and reported as recovered space. No net saving is
claimed for the service or bootstrap experiments.

None of the three smaller service candidates alone covers the remaining
806-byte minimum. Reaching the target through offloading requires a combination
with low interface costs, or a larger structural redesign. The larger BDOS and
storage accounts identify where to investigate; they do not establish waste.

## Service lifetime accounting

A temporary service should hold memory only for its operation and release it
afterward. I will count its image, extra RAM, stack, loader/call-interface cost
and rounded allocation, then prove that unload restores the previous ceiling.
An image plus workspace uses whole 256-byte pages. The first resident also
consumes the unaligned ceiling tail, 245 bytes on the reference card. Idle
TPA, peak TPA and permanently resident service memory are different accounts.

The private direct loader proves transfer and protected-bound behaviour. Public
live-application integration and ownership still need implementation before
arbitrary ROM facilities can become on-demand services. In particular, a
program whose stack reaches the current ceiling may leave no safe allocation
gap. A supervisor must establish that gap through a real memory contract.

## Existing service page capacity

The current generated service files give these allocation figures. The image
includes its 25-byte service header; relocation lists and appended overlays
are outside the resident image.

| Service | Image | Extra RAM | Total used | Allocated | Spare |
| --- | ---: | ---: | ---: | ---: | ---: |
| SHELL | 1,081 | 150 | 1,231 | 1,280 (5 pages) | 49 |
| VDP | 749 | 0 | 749 | 768 (3 pages) | 19 |
| GLCD | 918 | 0 | 918 | 1,024 (4 pages) | 106 |

SHELL had 110 bytes of real headroom before the command move and now has 49.
Any transferred code, constants, dispatch entries and new persistent
state must fit together in that space. A move that remains within five pages
has no additional resident TPA cost while the shell is installed. The same
arithmetic applies to the display services, but their optional lifetimes limit
which responsibilities they can own.

The current command boundary is:

| ROM | SHELL |
| --- | --- |
| PAUSE, CD, basic DIR, CON, UNLOAD, launching and scripts | ECHO, CLS, COPY, TYPE, ERA/DEL, REN, SERVICES, sized DIR and command chaining |

Rename and erase were already in the shell. ECHO and CLS now use 61 bytes of
the gap: 60 bytes of code/data and one byte of state. Their records, strings,
completion behaviour and case handling are included. PAUSE also cancels
ROM-owned script state on control-C, so moving it requires a cancellation
interface or a change in ownership. The [paired command evidence](shell-command-move-evidence.json)
retains the unchanged outputs, operands and stack peaks; only the shell's line
input buffer moves 61 bytes within the same allocation.

The six larger shell commands are already an on-demand overlay in the shell's
file. Extending that overlay can avoid resident code growth, but the dispatch
glue still consumes resident headroom and a larger overlay increases temporary
TPA use during commands. The service's 3,070-byte file is therefore distinct
from its 1,280-byte resident allocation. This existing mechanism is relevant to
the smaller dynamic-service goal; it does not justify changing the bare-ROM
command set without a separate decision.

## Decision point

I will use this inventory to choose a bounded experiment with a measurable net
ROM saving and an explicit lifetime or RAM cost. The 43-byte layout change and
47-byte optional-command move recover 90 bytes so far. The shell is the intended
home for the supervisor, through resident entries independent of its prompt
overlays. Shell-default boot, banked execution and further offloading remain
design choices.
Comprehensive regression qualification remains deferred while that choice is
being made.

## Focused console and loader assessment

I inspected the console, keyboard, terminal, loader and table implementations
at `39ca8ce`. I have not changed their behaviour in this assessment.

The most coherent smaller terminal boundary is character and line editing:

| Region | Bytes | Responsibility |
| --- | ---: | --- |
| `VTNC` through before `VTNR` | 132 | Character-edit bounds, buffer addressing, insert/delete characters and blanking |
| `VTNR` through before `VTILR` | 44 | Line-edit bounds and insert/delete command entries |
| `VTILR` through before `VTDLR` | 34 | Insert-line row movement |
| Four `VTFTAB` records | 12 | CSI `@`, `P`, `L` and `M` dispatch |
| **Gross boundary** | **222** | **Before replacement dispatch and interfaces** |

Basic output, cursor positioning, erase, reverse video and ordinary scrolling
are outside this boundary. `VTDLR` and `VTCLRN` must remain available for line
feed scrolling. These are source extents, not a measured replacement saving.
Moving this code requires an explicit extension interface and a decision about
when full terminal editing must be available. Existing programs can use these
operations without shell, so silently removing them is not compatible.

Shell has 49 spare resident bytes. A 222-byte extension plus its interface would
probably require a sixth page if placed there; I have not assembled that
replacement. A separately loaded extension could release its pages after the
application session, but it cannot safely initiate ordinary BDOS loading from
inside a BDOS console-output call. Loading must happen before that call path,
through the supervisor. Calling something temporary does not remove the RAM
cost while its application is running.

The loader's 1,342-byte account also needs a narrower interpretation. The
current unload routine is 57 bytes, the registry lookup/list region is 73,
service command execution and installed-name lookup are 127 and the display
load wrappers are 33. The remaining 1,052 bytes include transfer, validation,
relocation, publication, callback recovery and shared helpers. These partitions
sum to the whole loader account but are not independent removal candidates.
Moving policy into shell does not itself eliminate the installation mechanism
needed to load shell, nor the existing bare-ROM service commands. I will price
a complete bootstrap and supervisor split rather than describe 1.3 KiB as
recoverable space.

For the font, I checked two possible compression assumptions against all 96
glyphs. All glyphs are distinct and eleven use the eighth row, so neither
whole-glyph deduplication nor discarding the bottom row preserves the font.
The four main columns have 63 distinct eight-bit patterns. A column dictionary
with four six-bit indices per glyph would use 288 index bytes plus 63 dictionary
bytes, versus the current 384 main-font bytes: only 33 data bytes saved before
replacing the decoder. The eight fifth-column exception bytes are additional
in both forms. This is a possible bounded codec experiment, not a claimed ROM
saving; transpose and index decoding may consume the whole benefit.

The straightforward terminal call/return tail census found no `CALL` followed
by an unconditional `RET` in the inspected console, keyboard, terminal, video,
VDP-reset, service-dispatch and loader source files. Larger recovery therefore
needs a better representation or an explicit responsibility split, alongside
any smaller instruction improvements. No additional ROM saving or RAM cost is
claimed by this read-only assessment.
