# Cooperative service supervisor

I have added an optional, one-page `SUPV.SVC` on `direct-service-loader`.
One foreground program can keep its image, stack and workspace live while
loading subordinate services and removing them in reverse order. The ROM
still owns file transfer, validation, relocation, INIT, registry publication,
rollback and removal. This is an experimental increment for review.

## Configurable SHELL demo

Build the ROM with `npm run build` and the disposable cards with
`npm run demo:supervisor`. Boot `build/tecos/tecos.rom` with
`build/supv/live.img`. At the prompt try these commands.

```text
SERVICES
TYPE DEMO.ENV
LIVE DEMO.ENV
```

Press N three times and Q once, without Return. The default order is
RED 1, BLUE 2, GREEN 3, RED 4, then the prompt. Run `SERVICES` again.
The list should match the first one. SHELL itself coordinates the
session. This card needs neither SUPV nor a COM launcher.

### Changing the order

Edit [programs/DEMO.ENV](../programs/DEMO.ENV) as plain text. For example,

```text
GREEN RED BLUE RED
```

With the image detached, copy just the edited file to A.

```sh
node tools/tecvol.mjs put build/supv/live.img A programs/DEMO.ENV DEMO.ENV --text
```

Mount it again and run `LIVE DEMO.ENV`. Four presses of N now give
GREEN → RED → BLUE → RED → GREEN. Q works at any step. Use a different
destination filename and pass it to LIVE to keep several configurations.
The demo build recreates the card from the source file.

Each LIVE invocation reads one 128-byte CP/M record. Supply one to eight
names of one to eight ASCII letters or digits separated by spaces, tabs
or line breaks. Case folds to capitals. Ctrl-Z, zero or record end ends
the list. Names omit the SVC extension. The demo uses the current drive
and user for tools. The first slot starts the session and N advances by
one slot, wrapping at the end. Repeated names are distinct visits.
Malformed lists fail before the first load.

### Ownership and limits

Startup uses the usual SHELL, VDP and GLCD lines. Finish installing other
persistent services before LIVE. Only then does SHELL take the current
resident head and generation. The active child always loads last. It
restores the surviving stack and returns to resident SHELL before SHELL
checks ownership and unloads it. Only a successful pop allows the next
load or a successful Quit. A refused removal leaves its owner installed.
A missing successor leaves its predecessor unloaded. Failure skips a
conditional continuation on the command line.

Use the supplied cooperative tools on this trusted demo card. The loader
runs INIT before SHELL can check the HANDOFF v1 record and entry page.
A configuration file cannot establish whether a service is safe to run.
The colour builds on this card omit the standalone SUPV dependency.
Arbitrary COM execution, managed TEA or TBUG, warm-boot recovery and
branching on other actions remain outside this demo.

| Component | File bytes | Image | Extra | Pages | Slack |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ordinary SHELL | 3,070 | 1,081 | 150 | 5 | 49 |
| SHELL with LIVE | 3,572 | 1,386 | 150 | 6 | 0 |
| One active colour | 199 | 192 | 0 | 1 | 64 |

The optional build adds 305 resident bytes. The existing 49 spare bytes
absorb part of that growth. The overlay grows from 14 to 16 records at
2300h during setup. Configuration parsing ends before the live interval.
The ROM and fixed OS workspace are unchanged.

A separate session page at 7900h–79FFh holds 55 bytes of ownership and
vector state, one visit digit, a 36-byte FCB, 65 bytes of route storage
and 99 bytes of stack. The service floor is 7A00h. The loader protects
the caller's return frame, so a stack up in SHELL would prevent a child
loading below it. The serial run reached 32 bytes on the surviving stack
and two on the child's 64-byte stack inside its image.

On the serial card the ceiling moves from B300h to B200h and back.
The active service leaves 45,312 bytes above 0100h below that ceiling.
Only 0100h–78FFh (30,720 bytes) form the contiguous protected target in
this experiment. The emulator fills that range on entry to the resident
loop, overwriting the setup overlay and old prompt stack, and compares
it on return. Setup and ordinary prompts can reuse low memory. A program
already occupying that range before LIVE would need a different entry.

## Managed handoff demo

Build with `npm run build` and `npm run demo:supervisor`. Boot
`build/tecos/tecos.rom` with `build/supv/handoff.img` and use the serial
console. Startup installs the extended SUPV. Type `HANDOFF` and press
Return. Press N twice and Q once, without Return after each key.

```text
RED     1 N next  Q quit N
BLUE    2 N next  Q quit N
RED     3 N next  Q quit Q
COM resumed
```

The digit counts visits modulo ten. It survives because the live COM owns
the counter. RED and BLUE share a source template and have distinct names
and prompts. Only one occupies the child page at a time. Both restore the
saved SP and return to an address in resident SUPV. SUPV checks ownership,
pops the child and either loads the other file or returns to the COM.
The COM prints the outcome and warm boots. SUPV stays installed.

The optional SUPV record version 2 keeps the three version 1 words and adds
SUP_RUN at offset 6. Enter once from a quiescent foreground caller with
interrupts disabled. HL addresses 128 protected bytes, comprising the
55-byte prefix below, one visit digit and two 36-byte FCBs at offsets 56
and 92. Set SUP_LIM to cover the caller, context and reserved stack.
SUP_RUN begins its own session and preserves IX. Carry signals failure.
The demos require SUPV version 2 and publish HANDOFF version 1 with the
relocated entry address. SUPV checks the record and entry page against the
new child. IX points to the context on entry. A returns ASCII N or Q.

Use only these cooperative one-page tools. An invalid record or result
causes a pop attempt and failure. A refused removal stops the switch and
leaves the child installed. If the next file is missing, the old tool has
already gone and the COM receives failure. There is no automatic reload,
arbitrary program suspension, shell overlay protection or warm-boot resume.
The COM supplies the surviving stack. Real tool integration remains open.

| Component | File bytes | Resident bytes | Pages | Slack |
| --- | ---: | ---: | ---: | ---: |
| Extended SUPV | 409 | 391 | 2 | 121 |
| RED or BLUE | 208 | 192 | 1 | 64 |

The 349-byte COM includes 128 bytes of context and 128 bytes of stack.
Each child includes its 64-byte stack. The emulator measured 42 caller
stack bytes and two private stack bytes on the switch path. The single
volume demo has B700h as its ceiling with SUPV installed and B600h while
a child runs, leaving 46,336 bytes from 0100h including the COM. The ROM
is unchanged. The one-page measurements below apply to version 1.

## Original LIFO demonstration

Run `npm run build`, `npm run demo:supervisor` then use the matching ROM and
`build/supv/demo.img` in the emulator. At the prompt, enter `SUPDEMO`.
The card installs SUPV at startup. The COM loads two inert removable v4
services, continues after each load and removal, prints `Supervisor OK` and
waits for a key before ordinary warm boot. It leaves SUPV resident.
The card and binaries stay under `build/`; they are separate from the starter
card. `test/supervisor.test.mjs` executes this disk-based workflow as well as
sentinel and failure cases.

`services/supv.inc` describes the version-one registry table. Find `SUPV`
with `TN_FIND`, minimum record version 1. HL addresses a writable, caller-owned
55-byte context. Set its first word, `SUP_LIM`, to the exclusive protected end
of **all** live target memory, including the context, return frames, planned
stack reserve and workspace. The bound stays fixed throughout a session.

| Table offset | Operation | Additional input |
| --- | --- | --- |
| 0, `SUP_INIT` | Establish the starting resident head and generation | None |
| 2, `SUP_LOAD` | Load a child beneath the protected target | DE points to a readable 36-byte FCB |
| 4, `SUP_POP` | Remove the newest child, never the starting residents | None |

Each operation returns carry clear on success or set on refusal. Other flags
are unspecified. Precondition
refusals return `TN_EBAD`; DE then has no outcome meaning. After a ROM load
attempt, E returns the loader result and D holds INIT's A where that outcome
defines it. IX is preserved; other ordinary
registers, IY and alternates are scratch. Warm boot abandons the call.
The context holds a two-byte bound, two-byte root, two-byte accepted top,
one-byte removal generation and 48 saved bytes for program RST 1 through 6.
RST 7 remains under the loader's ownership. The vectors are restored on both
ordinary success and failure, then the actual resident top and generation are
recorded. A failed publication that retains pages remains visible as an owned
allocation; a removal-disabled allocation cannot be popped.

## ROM bridge and bounds

ABI 6.8 appends selector 29, `TN_RES`. Selectors 0 through 28 retain their
numbers and behaviour, the v4 service format stays unchanged and existing
services need no rebuild. SUPV refuses an earlier minor version.

For `TN_RES`, B selects load (0), unload (1) or query (2). Load takes the FCB
in DE and protected end in HL. Unload requires the expected current top in HL.
Every ordinary result returns actual top HL and removal generation B, with
A=0/NC or `TN_EBAD`/carry. Load additionally returns E/D as described above.
Load and unload may change IX, IY and alternates; query preserves them.
This is a housekeeping entry, so normal dispatcher maintenance can run.

The bridge captures its entry SP before calling the common protection check.
For a TPA stack, both bytes of that entry return frame contribute to the
effective protected end. SP at or above `WSBASE` is the fixed OS-stack class,
which preserves ordinary loading capacity. The explicit bound must still
cover earlier frames, the program's future stack and every other live byte.
The loader chooses pages below the actual current ceiling, using image plus
declared extra bytes, the service floor and that effective end. Equality at
the lower allocation boundary fits. With one byte of overlap, the loader
rejects the load before image DMA. Metadata and final partial records retain
the existing scratch handling.

## Measured costs

The comparable branch baseline is `b6c983b`, after the BIOS-entry and shell
command savings. The source, hashes and measurements are in
`qualification-recovery-evidence.json`. The initial prototype and recovery
checkpoints remain in `supervisor-evidence.json` and `rom-recovery-census.json`.

| Account | Before | With bridge | Difference |
| --- | ---: | ---: | ---: |
| ROM used | 16,166 | 16,252 | +86 |
| ROM free | 218 | 132 | -86 |
| Fixed RAM workspace | 1,480 | 1,480 | 0 |
| Reference bare TPA | 47,093 | 47,093 | 0 |
| Starter bare TPA | 47,157 | 47,157 | 0 |

The bridge costs 86 ROM bytes. Restoring the former caller-IY scope adds four
bytes; joining the single-caller image transfer to its caller saves four.
The ROM has 132 bytes free, above the unchanged 128-byte reserve.
Compared with original main's 15,770-byte ROM and 614 free bytes, the whole branch now
uses 482 more ROM bytes. No resource limit or input pin has been relaxed.

SUPV has 256 resident image bytes, one occupied page, zero page slack and no
declared extra workspace. Its 268-byte file includes 12 relocation bytes that
are streamed rather than allocated. The caller context costs another 55 bytes.
On the two-volume reference, first loading SUPV also loses the existing
245-byte ceiling fragment: the new top is B700h and remaining TPA is 46,592
bytes. That 501-byte reduction comprises one page plus ceiling alignment;
it is not all supervisor code. Loading above an already page-aligned resident
costs one page.

For the same 130-byte child and cold child-file cache, native load takes
289,692 T-states and session load 293,276: 3,584 more, about 0.90 ms at 4 MHz.
Native removal takes 3,315 and session removal 6,909: 3,594 more, about 0.90 ms.
The project stack watcher is active in this comparison. Caller-stack peaks,
including the return word, are 20 versus 26 bytes for load and 8 versus 16
for removal. These are measured fixture paths, not universal callback bounds.
The same comparison shows no increase in any fixed OS-stack peak. Existing
callback allowances and stack reservations are unchanged.

## Existing tools and remaining limits

The refreshed, clean main checkouts are TEA `82cd9d3` and TBUG `661083c`.
Their unchanged `dist` binaries are copied into disposable inputs; pins stay
as they were. Each installs and removes individually beneath the same live
session, with target sentinels intact. TEA remains 11,102 image bytes,
44 pages and 162 page-slack bytes. TBUG remains 9,866 image bytes, 39 pages
and 118 page-slack bytes. These figures match the previous measurements.
With SUPV installed on the reference layout, their respective remaining TPA
figures are 35,328 and 36,608 bytes. They do not fit together.

TEA separately uses 6,740 bytes below its service: 4,704 for symbol values and
checkpoints and 2,036 for work, including its stack. Its header declares no
extra allocation for that space. A smaller resident image therefore does not
by itself give those bytes back to a live program. At the measured SUPV/TEA
placement, that external workspace would extend below the demo's 8100h bound.
The tests execute INIT and REMOVE, not an interactive TEA session. Interactive
entry needs a separate compatible workspace contract before it can preserve
that target. TEA's service-only top is 8B00h, but its external work starts at
70ACh, leaving 28,588 bytes above 0100h before caller context and stack costs.
TBUG's source has a 312-byte arena and 614-byte variable region,
including its 64-byte command stack, within its image. Other embedded mutable
state also occupies image bytes; these named regions are not an additional
allocation. Its interactive guest launch separately requires a three-byte
BDOS jump and a 128-byte stack gap below the service. The resulting image-end
limit in this layout would be 8F7Dh. These tests do not execute that takeover.
Neither service declares header extra bytes.

This is one cooperative foreground session with interrupts disabled, entered
only while quiescent. The ROM rejects enabled interrupts, active worker and
INIT/REMOVE entry. It does not provide a general BDOS/BIOS re-entry detector;
calling from those operations or console callbacks violates the contract.
There is no scheduler, private process registry, independent stack switch or
command-processor ownership transfer. Contexts are not resumable after warm
boot, and restart-vector restoration is for ordinary returns only. Existing
INIT side effects, retained failed allocations and loader rollback semantics
remain in force. Session checks use the existing eight-bit removal generation;
after 256 foreign removals it can wrap, so it is not a durable ownership ID.
Do not modify or reinitialise an active context or mix uncoordinated owners.

## Review and merge criteria

The focused strict checks cover the new session, both return-frame boundary
bytes, target sentinels, ownership refusal, exact fit, overlap, failed and
retained publication, ordinary COM loading and warm boot. Existing loader
checks cover dependencies, relocation damage, truncation, direct-read failure
and callback depth. This evidence is emulator execution and host testing;
physical hardware has not been qualified.

The affected strict run passes all 282 tests, peaking at 249 MB. Four selected
ABI and registered-resource checks pass separately. The final supervisor rerun
passes all 11 tests after the source formatting and full-target sentinel check.
These reruns overlap with the affected tests and are not an additive test total.

The complete `d09f825` strict run found 18 failed checks. The IY correction
and current fixture/qualification evidence are recorded in
`supervisor-qualification.md`. The corrected clean `87a4394` checkpoint passes all 1,590 strict checks
across 101 files, with no failures, cancellations or skips; peak host memory
is 742 MB under the unchanged 768 MB guard. Before a later merge I need independent correctness review of the appended ABI, stack
capture, context lifetime and every failure exit, followed by complete required
strict runs on the reviewed tree. Interactive tool workspace, command processor,
stack and warm-boot ownership need explicit agreements before extending this
increment. Main, releases, deployment and input pins remain untouched.
