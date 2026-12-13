# Editing and debugging in one SHELL session

I use the optional development card to edit an ordinary COM project and
debug the assembled bytes in RAM. SHELL owns the sequence. TEA owns the
saved project. TBUG owns the stopped or running program. The three
repositories retain their existing standalone builds.

## Reproduction

Use sibling checkouts of Tecos on `direct-service-loader`, TEA on
`managed-handoff` at `f620741`, TBUG on `managed-handoff` at `520b750`
and the TAS checkout matching TBUG's assembler hash. Follow each project's
normal build prerequisites. From Tecos run these commands in order.

```sh
npm run build
(cd ../tea && node tools/build.mjs --managed)
(cd ../tbug && node tools/build.mjs --managed)
npm run demo:develop
npm run test:develop
```

The two application builds also accept `--tas` and `--tecos`. Set
`TEA_ROOT` and `TBUG_ROOT` for other application paths. The integration
test and demo builder both recreate `build/develop/develop.img`.
Use a copy for work you want to keep.

Boot that image with `build/tecos/tecos.rom`, the matrix keyboard and
VDP or GLCD. Use the character LCD for the editor and debugger.

1. Type `SERVICES` and note the resident list. Try `TYPE HELLO.ENV`
   and then `LIVE HELLO.ENV`.
2. Look for `ORG 0100` above `LD A,41`. Press Enter, Backspace, 2 and
   Up to commit `LD A,42`. Fn+5 saves and enters TBUG at 0100h.
3. Fn+8 steps to 0102h. Fn+5 runs through the BDOS call. The program
   prints B and the LCD shows that the program ended.
4. Fn+2 returns to TEA. Repeat the edit with 3. Ctrl+Q saves and leaves.
5. Reopen with `LIVE HELLO.ENV`. Check `LD A,43`. Fn+5 enters TBUG.
   Press Q and confirm with Y. `SERVICES` should match the original list.

In TEA, press **Fn+4** (F4 in Workbench) while browsing to show
addresses. Press it again to restore the indented listing. The
selection and marks stay in place. The origin above the first line
is read-only and disappears when editing or moving down. Source view
leaves 19 columns for instructions, data, EQU and edits. The first
column holds the cursor or range mark, with + for both. Labels
start at the left edge. In either view the cursor skips an attached
label and selects its operation. Enter edits both together. A lone
label keeps its own selection at the right edge in source view.
Address view gives 14 columns for text. TBUG continues to show its own addresses.

F9 exports a COM separately. The demonstration starts with no HELLO.COM.
Fn+2 returns the program to TEA. When only literal DB or DW data
changed, **Y** adopts those values for the next save or export. **N**
reloads the saved image. **Q** ends the session without saving. If
code or a line containing references changed, only N and Q are
available. In TEA, F5 starts at 0100h with a fresh CPU context.
Fn+6 returns to an eligible stop without saving. TBUG shows the
instruction and waits for a command.

## Following the data through a call

Run `npm run test:develop` and boot a copy of `build/develop/sum.img`
with the same ROM. The test recreates this card. It uses the same
HELLO.ENV route with a 19-line project. COUNT is 3. START loads HL
with TABLE at 0121h and B with COUNT. LOOP adds each table byte to E.
The program stores DE in TOTAL at 0124h and calls SHOW to print the sum
through BDOS. The table contains 1, 2 and 3.

1. Enter `LIVE HELLO.ENV`. TEA shows COUNT EQU 0003, START and
   LD HL,TABLE. Press Fn+5. TBUG shows LD HL,TABLE at 0100h.
2. Press Fn+8 once to reach LD B,COUNT at 0103h. Press it 18 more times
   to reach CALL SHOW at 0112h. TOTAL now holds 0006h. One more step
   enters SHOW at 0116h with return address 0115h on the guest stack.
3. Press Fn+2 while stopped there. Press Y to keep TOTAL at 6.
   When TEA shows **F6 resume**, press Fn+6. Check TBUG returns
   to 0116h inside SHOW. Fn+5 finishes the call and prints 6.
4. Press Fn+2. Choose Y again because resume did not save TOTAL.
   After program exit Fn+6 says there is no stop.
   On COUNT press Enter, Backspace, 2 and Up. Fn+5 saves
   and updates the instruction operand at 0104h. Step once to see
   LD B,COUNT. Step again and press R to check B holds 02.
   Run with Fn+5 and check for 3.
5. Press Fn+2, Y then Ctrl+Q. Boot the edited copy again and reopen it.
   COUNT should still be 0002. TOTAL now starts at 3.

The emulator also repeats the two completed runs with 192 lines and
326 bytes, then 833 lines and 1,560 bytes. The larger fixtures append
instructions after the data to cross records and pages. Each test image contains
a stale HELLO.COM full of HALT instructions. The tests compare every
byte and monitor writes from the outgoing tool's removal to the next
entry. SHELL preserves all bytes, including the changed TOTAL. TBUG
accepts them without rewriting the image. TEA receives the live result.
The automated size cases choose N, restoring TOTAL to zero. A fresh
machine boots the saved card to check the edit independently of RAM.

Another project places a counter pair across 017Fh and 0180h. One
byte increases and the other decreases, leaving the checksum unchanged.
Keeping the first result, editing an instruction and running again
takes the pair from 0 and 9 through 1 and 8 to 2 and 7. Both the edit
and the final values survive Ctrl+Q and a cold boot.

On re-entry TEA compares through its existing 128-byte line buffer and
checks the saved checksum before accepting changes. Use trusted tools
and leave the project files alone during a session. There is no file
generation check. Only the published image is compared.

## Symbolic debugging and breakpoints

TBUG uses the project stem, launch drive and user from the LIVE
session. On each entry it reads the saved TEA header and payload,
checks the checksum, compares the image with RAM and permits changes
on literal DB or DW lines. It walks LIN once to build a label index
in address order. Each 32-line block has a checkpoint for its start
address and first reference. Each operand needs a matching REF
offset, encoding and SYM value. A literal with the same value as a
symbol stays numeric. Names come directly from SYM. The editor files
stay read-only during debugging. No COM or TBG export is needed.

Press L for Labels, F to find a name and Enter to follow it. Space
toggles a breakpoint. In GREET, press Space on AGAIN at 0105h.
Fn+2 saves the change, then Fn+6 returns from TEA. Fn+5 stops at
AGAIN. A cold start with the same files restores the breakpoint.
Press Space again and confirm Q to save the removal. Confirm Shift+Q
to discard unsaved breakpoint changes. Standalone TBUG keeps using
its BRK and TBG files. Source view and F1 help remain standalone.

NAME.LBP holds one 128-byte record. Little-endian words at offsets
0 and 2 contain 014Ch and the exact exclusive end. Eight breakpoint
words start at 4 with zero for unused entries. Offset 20 holds the
CRC of all active four-byte LIN entries, including sizes, flags and
definition slots. Offset 22 holds the CRC of bytes 0–21. Both use
polynomial 1021h and initial value zero, most significant bit first.
A changed layout invalidates the old addresses even at equal image
length. An in-place operand patch can retain them. Check the stops
after editing. The CRC cannot identify a different program with the
same layout or guarantee that a saved address still has the same
meaning. A single-record CP/M write offers no power-loss guarantee.

If layout validation fails the debugger can still run numerically.
Individual mismatched references stay numeric. Saving changed
breakpoints requires a valid project map. A failed save keeps the
debugger open. Shift+Q allows exit without saving. Leave the project
files unchanged during a visit. There is no shared generation number
that could detect every stale but internally consistent name.

## Changing the next character while stopped

Boot a copy of `build/develop/patch.img`, recreated by
`npm run test:develop`. The program prints ten characters. It
preserves the loop counter around each BDOS call.

1. Run `LIVE HELLO.ENV` and press Fn+5. Step once with Fn+8 to load B.
2. Step through five iterations. In each iteration use Fn+8 four
   times, Fn+7 once to step over CALL 0005, then Fn+8 twice.
   Check for `AAAAA` on the console.
3. Step once into the sixth iteration. Stop at 0103h on LD A,41.
   Press Fn+2. In TEA press Down twice to reach that instruction.
4. Press Enter, Backspace, 2 and Up. The LCD says **Patched. Ctrl+S F6**.
   Press Ctrl+S to save the project, then Fn+6 to return to TBUG.
   It should still be at 0103h, now showing LD A,42.
5. Press Fn+5. The console should finish with `AAAAABBBBB`.
   Quit with Q then Y. The next fresh run prints Bs from the start.

A patch changes future execution only. Replace one instruction with
another of the same encoded length. Keep its label, if any, unchanged.
Opcodes and operands can change. For example, HEAD: POP BC can become
HEAD: PUSH BC. The address stays fixed but the effect on SP reverses.
Check stack balance and control flow before continuing.

Ctrl+S saves the patch and any adopted data so the next comparison
with disk recognises the edited code. F6 becomes available after
a successful save with no assembly faults. Fix unresolved references
and save again if necessary.

For anything else, **End run? Y/N** asks before the operation.
N or Esc drops the proposed change. Y ends execution even if the
operation later fails. Use F5 to restart.

## Suspended execution

Use the matched LIVEDEV v2 builds together. SHELL clears offset 55
on each LIVE command. TBUG publishes S there for a valid stop. TEA
sends R for resume or zero for restart. A new TBUG consumes R once.
TEA marks a pending patch P until Ctrl+S succeeds and
restores S. Confirming other edits, choosing N at the runtime data
prompt or ending the program clears the stop. Quit ends the session.

The stack stays in place. Both suspension and resume check PC inside
the image, SP in 5F40h–5FFBh, the return to this debugger at 5FFBh,
the image end and the DI or EI instruction. The SP floor reserves
64 bytes below the stop. It cannot bound future guest stack growth.
A rejected resume ends the route and returns to SHELL.

The second page holds 197 bytes at 6100h–61C4h. Offsets 0–24 hold
PC, SP, AF, BC, DE, HL, IX, IY, alternate AF, BC, DE, HL and I.
Offset 25 holds DI or EI, 26–27 the DMA address, 28–30 the drive,
user and error mode, 31–32 the image end and 33–196 the guest bytes
from 005Ch through 00FFh. TEA uses 61C5h for the view (one for
source and zero for addresses) and 61C6h–61C9h for the top and selected
line numbers in little-endian order. That leaves 54 bytes unused.
TEA restores the position and view after a swap. A fresh LIVE
command starts in source view on the first line. Horizontal scroll
and a marked range stay local to one visit.

This is a cooperative pause between instructions. The refresh counter,
changes to interrupt mode, hardware state, open file transactions
and debugger views are outside this agreement. Breakpoints live in a
separate project file.
Keep the original card, program layout and resident services. The
record is transient trusted RAM. It has no integrity check against
arbitrary writes by a guest.

## Ownership

The starter sequence installs SHELL first, then tries VDP and GLCD.
Finish installing any further persistent services before LIVE. The
environment file's stem names the project on the current drive and user.
Its contents are the [ordered route](supervisor.md#changing-the-order)
`TEA TBUG`. The first entry must produce an image before TBUG can run.
Use only trusted, compatible builds. Service INIT runs before the registry
check. The separate colour demo uses a different entry record and layout.

LIVEDEV v2 uses a registry record and entry routine in the child's
first page. IX points at 6000h on entry. The first 55 bytes retain the
supervisor context. Offset 55 carries the stop tag, 56–91 hold the
service FCB, 92–99 the padded project name, 100–101 the little-endian
exclusive end and 102–166 the route and terminator. The last 89 bytes
hold the surviving SHELL stack. Zero end means no runnable image.

TEA checks work placement before switching stacks. It accepts only
0100h projects. On F5 it checks faults and length, saves and publishes
the end. TBUG checks the end before vector takeover. It starts with no
arguments or reinstates the suspended guest without CCP chaining.
A tool restores SP and returns ASCII N for next, Q for quit or zero for
failure. SHELL checks ownership and removes the newest child before
acting. A refused removal stops the route with that child still resident.
A failed successor load stops after the predecessor has gone.

## Memory and evidence

| Build | Image bytes | Extra | Pages | Slack | Separate RAM |
| --- | ---: | ---: | ---: | ---: | --- |
| SHELL with LIVEDEV | 1,386 | 150 | 6 | 0 | 512 during session |
| Managed TEA | 11,448 | 0 | 45 | 72 | 6,740 below image |
| Managed TBUG | 9,468 | 0 | 37 | 4 | 6,656 below image |

Source view and position retention add 225 bytes to the previous
managed image of 11,223 bytes. This costs one more 256-byte page.
The last 34 bytes for the single-column layout fit in that page.
The session and editor workspace allocations are unchanged.
Managed TBUG grows from 9,459 to 9,468 bytes after excluding unused
standalone paths. Both use 37 pages. The additional 26 pages of
temporary work take its total to 16,128 bytes. TEA and TBUG alternate,
so TEA still sets the peak at 18,260 bytes above the session.
The ROM stays at 16,252 bytes used and 132 free. A VDP card starts
at B000h after the residents.
TEA takes the ceiling to 8300h and work starts at 68ACh. TBUG takes it
to 8B00h and work starts at 7100h. With GLCD each of those addresses
is a page lower.

The TBUG workspace uses 2,048 bytes each for ordered label slots and
slot values, 1,028 for checkpoints, 144 for four file control blocks
and 1,300 for ten tagged records. The remaining 88 bytes are padding.
One LIN record, one REF record and eight SYM records stay cached.
A fresh visit rebuilds the index. Large projects pay for this even
when returning to an unchanged stop.

The emulator measured 2,798,425 T-states for the 15-line greeting
and 62,313,360 for the 8,192-line project with 8,191 references
and 896 names. These run from managed TBUG entry to the first
debugger title with the image and handoff already in place.
The first display took 9 and 520 logical BDOS reads respectively,
counted through settling. Down then Up on the first two instructions
required no extra reads in either case. Those counts exclude service
loading and do not predict physical card latency or long-distance
scrolling. The large case also jumped to the final labelled instruction.

The editable range is 0100h–5EFFh, **24,064 bytes**. The 256 bytes from
5F00h to 5FFFh separate it from SHELL. TBUG puts its guest BDOS jump at
5FFDh, with the stack growing down from there. The tests reached
32 of 89 SHELL stack bytes, 48 of 128 TEA stack bytes, 54 of 96 TBUG
command stack bytes and 20 guest bytes. These are observed paths. There
is no hardware protection from a guest that exceeds the agreement.

`test/develop.mjs` runs the sequence above, traces the return to SHELL
and checks saved bytes, vectors, resident ownership and the absence of a
COM. It also covers F9, clipboard, search, completion, both displays,
exact fit, one byte too much, wrong origin, overlapping work, empty and
unresolved projects and a missing image end. Setup uses SHELL's ordinary
overlay before TEA opens the project. Arbitrary CCP commands can overwrite
the program.

## Roadmap beyond the review build

1. **Independent review and hardware.** Check the image and workspace
   boundaries, private stacks, callback exits, removal refusal and vector
   restoration. Repeat the keyboard and display workflow on a physical
   board. Record the reviewed revisions and rerun strict qualification
   before any integration decision.
2. **Broader stop coverage.** Qualify device state and interrupt
   assumptions before extending this agreement to other programs.
3. **Edit boundary.** Keep instruction boundaries fixed. Exclude relocating
   a suspended program or interpreting saved pointers.
4. **Symbols and additional tools.** Qualify TEAX separately, match
   TBG v3, TAS and TBUG, reject stale files and test export and import
   without overwrite. Decide what managed help, command
   tails, BIN and MON3 support require. Keep TED's use of 0100h explicit.
5. **Size experiments later.** Clipboard, completion and find span
   428, 415 and 345 bytes respectively between assembled section labels.
   Those are gross sizes including shared helpers. Measure relocation,
   disk reads, dispatch and peak scratch before claiming savings. Keep
   the current features available for comparison.
6. **Distribution.** Keep starter-card selection separate from these
   experiments. Qualify matched artifacts, hashes, capacity, A: fallback,
   persistence and help before proposing any pin or release change.
