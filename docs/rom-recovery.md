# ROM inventory and recovery choices

I am aiming for 1–2 KiB of free ROM while preserving a useful TPA. I will
compare structural changes and temporary service lifetimes before moving
established functionality out of the core. The present CCP/SHELL split already
reflects work to save TPA, so I will preserve it in the first comparisons.

## Measured account

The direct-loader checkpoint at `1632fca` uses 16,256 of 16,384 bytes, leaving
128 free. The BIOS entry layout experiment recovers 43 bytes, leaving 171 free.
It changes no workspace, service allocation or TPA boundary. Its 45 focused
housekeeping and video checks pass. No larger move has been made.

| Source area | Current ROM bytes | Main responsibilities |
| --- | ---: | --- |
| Boot, ABI and BIOS | 1,182 | Reset, recovery, page zero and CP/M hardware entries |
| Tables, font, geometry and messages | 1,244 | Dispatch tables, packed font, disk geometry and text |
| Console, keyboard and display handling | 2,283 | Serial, matrix input, LCD fallback and terminal operations |
| Card, volumes, cache and housekeeping | 3,298 | SPI/SD, container validation, mounting, cached I/O and persistence |
| Command processor | 2,607 | Prompt, launching, recovery commands, scripting and shared UI helpers |
| BDOS | 3,663 | CP/M file, record, directory, user and console operations |
| Numbered hardware and registry dispatch | 594 | ABI dispatch, device calls, glyph decoding and registration |
| Service loader | 1,342 | Validation, transfer, relocation, INIT, registry and removal |
| **Total** | **16,213** | **171 bytes free** |

These are source-area accounts, not independently removable components. Some
responsibilities cross their boundaries. Moving the BIOS entry calls changes
which source file owns bytes without moving them into RAM. Code occupies
14,958 bytes, read-only data 1,244 and reset/ABI entries 11.

Fixed workspace remains 1,480 bytes, excluding the card-dependent allocation
vectors and entry stub below it. Bare TPA remains 47,093 bytes on the reference
card, 47,157 on the starter and 46,389 with four G8M drives. The cache separately
holds thirty 512-byte lines in EXPAND 1. Its declared spare region is 768 bytes;
executing services there would require a banking and call-stack design.

The exact module extents, source identities and ROM hashes are in
[the census](rom-recovery-census.json). With the layout saving, another
853 bytes would give 1 KiB free, or 1,877 bytes would give 2 KiB.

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
853-byte minimum. Reaching the target through offloading requires a combination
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
| SHELL | 1,021 | 149 | 1,170 | 1,280 (5 pages) | 110 |
| VDP | 749 | 0 | 749 | 768 (3 pages) | 19 |
| GLCD | 918 | 0 | 918 | 1,024 (4 pages) | 106 |

SHELL therefore has 110 bytes of real headroom before its resident allocation
grows. Any transferred code, constants, dispatch entries and new persistent
state must fit together in that space. A move that remains within five pages
has no additional resident TPA cost while the shell is installed. The same
arithmetic applies to the display services, but their optional lifetimes limit
which responsibilities they can own.

The current command boundary is:

| ROM | SHELL |
| --- | --- |
| ECHO, PAUSE, CD, basic DIR, CON, UNLOAD, CLS, launching and scripts | COPY, TYPE, ERA/DEL, REN, SERVICES, sized DIR and command chaining |

Rename and erase are already in the shell. Small convenience commands such as
ECHO and CLS are worth costing against the 110-byte gap. Their command records,
strings, completion behaviour and case handling count as well as their handler
instructions. PAUSE also cancels ROM-owned script state on control-C, so moving
it requires a cancellation interface or a change in ownership. No transfer is
implemented or priced as a confirmed saving yet.

The six larger shell commands are already an on-demand overlay in the shell's
file. Extending that overlay can avoid resident code growth, but the dispatch
glue still consumes resident headroom and a larger overlay increases temporary
TPA use during commands. The service's 2,942-byte file is therefore distinct
from its 1,280-byte resident allocation. This existing mechanism is relevant to
the smaller dynamic-service goal; it does not justify changing the bare-ROM
command set without a separate decision.

## Decision point

I will use this inventory to choose a bounded experiment with a measurable net
ROM saving and an explicit lifetime or RAM cost. The 43-byte layout change is
the only implementation change so far. Shell-default boot, moving CCP features,
banked execution and offloading the facilities above remain design choices.
Comprehensive regression qualification remains deferred while that choice is
being made.
