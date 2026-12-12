# Editing and debugging in one SHELL session

I use the optional development card to edit an ordinary COM project and
debug the assembled bytes in RAM. SHELL owns the sequence. TEA owns the
saved project. TBUG owns a fresh execution of that image. The three
repositories retain their existing standalone builds.

## Reproduction

Use sibling checkouts of Tecos on `direct-service-loader`, TEA on
`managed-handoff` at `6d04a9d`, TBUG on `managed-handoff` at `12cd4aa`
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
2. The first line should show `LD A,41`. Press Enter, Backspace, 2 and
   Up to commit `LD A,42`. Fn+5 saves and enters TBUG at 0100h.
3. Fn+8 steps to 0102h. Fn+5 runs through the BDOS call. The program
   prints B and the LCD shows that the program ended.
4. Fn+2 returns to TEA. Repeat the edit with 3. Ctrl+Q saves and leaves.
5. Reopen with `LIVE HELLO.ENV`. Check `LD A,43`. Fn+5 enters TBUG.
   Press Q and confirm with Y. `SERVICES` should match the original list.

F9 exports a COM separately. The demonstration starts with no HELLO.COM.
Fn+2 returns the program to TEA. When only literal DB or DW data
changed, **Y** adopts those values for the next save or export. **N**
reloads the saved image. **Q** ends the session without saving. If
code or a line containing references changed, only N and Q are
available. Each F5 starts at 0100h with a fresh CPU context.

## Following the data through a call

Run `npm run test:develop` and boot a copy of `build/develop/sum.img`
with the same ROM. The test recreates this card. It uses the same
HELLO.ENV route with a 19-line project. COUNT is 3. START loads HL
with TABLE at 0121h and B with COUNT. LOOP adds each table byte to E.
The program stores DE in TOTAL at 0124h and calls SHOW to print the sum
through BDOS. The table contains 1, 2 and 3.

1. Enter `LIVE HELLO.ENV`. TEA shows COUNT EQU 0003, START and
   LD HL,TABLE. Press Fn+5. TBUG shows LD HL,0121 at 0100h. Managed
   TBUG has the bytes and numeric addresses. Symbol names stay in TEA.
2. Press Fn+8 once to reach LD B,03 at 0103h. Press it 18 more times
   to reach CALL $+4 at 0112h. TOTAL now holds 0006h. One more step
   enters SHOW at 0116h with return address 0115h on the guest stack.
3. Press Fn+2 while stopped there. Press Y to keep TOTAL at 6.
   Press Fn+5 and check the new stop at 0100h. Fn+5 again runs to
   completion and prints 6.
4. Press Fn+2. TOTAL is still 6 so no question appears.
   On COUNT press Enter, Backspace, 2 and Up. Fn+5 saves
   and updates the instruction operand at 0104h. Step once to see
   LD B,02. Run with Fn+5 and check for 3.
5. Press Fn+2, Y then Ctrl+Q. Boot the edited copy again and reopen it.
   COUNT should still be 0002. TOTAL now starts at 3.

The emulator also repeats the two completed runs with 192 lines and
326 bytes, then 833 lines and 1,560 bytes. The larger fixtures append
instructions after the data to cross records and pages. Each contains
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
generation check. Only the published image is compared. A guest stack,
registers and data beyond the image have no preservation guarantee.

## Ownership

The starter sequence installs SHELL first, then tries VDP and GLCD.
Finish installing any further persistent services before LIVE. The
environment file's stem names the project on the current drive and user.
Its contents are the [ordered route](supervisor.md#changing-the-order)
`TEA TBUG`. The first entry must produce an image before TBUG can run.
Use only trusted, compatible builds. Service INIT runs before the registry
check. The separate colour demo uses a different entry record and layout.

LIVEDEV v1 uses a registry record and entry routine in the child's
first page. IX points at 6000h on entry. The first 55 bytes retain the
supervisor context. Offset 55 is reserved for visits, 56–91 hold the
service FCB, 92–99 the padded project name, 100–101 the little-endian
exclusive end and 102–166 the route and terminator. The last 89 bytes
hold the surviving SHELL stack. Zero end means no runnable image.

TEA checks work placement before switching stacks. It accepts only
0100h projects. On F5 it checks faults and length, saves and publishes
the end. TBUG checks the end before vector takeover. It starts with no
arguments and initialises its own guest context without CCP chaining.
A tool restores SP and returns ASCII N for next, Q for quit or zero for
failure. SHELL checks ownership and removes the newest child before
acting. A refused removal stops the route with that child still resident.
A failed successor load stops after the predecessor has gone.

## Memory and evidence

| Build | Image bytes | Extra | Pages | Slack | Separate RAM |
| --- | ---: | ---: | ---: | ---: | --- |
| SHELL with LIVEDEV | 1,386 | 150 | 6 | 0 | 256 during session |
| Managed TEA | 10,926 | 0 | 43 | 82 | 6,740 below image |
| Managed TBUG | 9,198 | 0 | 36 | 18 | Guest jump and stack below session |

TEA saves 176 image bytes and one page over standalone. TBUG saves
668 bytes and three pages. They alternate. The ROM stays at 16,252
bytes used and 132 free. A VDP card starts at B000h after the residents.
TEA takes the ceiling to 8500h and work starts at 6AACh. TBUG takes it
to 8C00h. With GLCD each of those addresses is a page lower.

The editable range is 0100h–5EFFh, **24,064 bytes**. The 256 bytes from
5F00h to 5FFFh separate it from SHELL. TBUG puts its guest BDOS jump at
5FFDh, with the stack growing down from there. The tested path reached
32 of 89 SHELL stack bytes, 48 of 128 TEA stack bytes, 36 of 64 TBUG
command stack bytes and 20 guest bytes. These are observed paths. There
is no hardware protection from a guest that exceeds the agreement.

`test/develop.mjs` runs the sequence above, traces the return to SHELL
and checks saved bytes, vectors, resident ownership and the absence of a
COM. It also covers F9, clipboard, search, completion, both displays,
exact fit, one byte too much, wrong origin, overlapping work, empty and
unresolved projects and a missing image end. Setup uses SHELL's ordinary
overlay before TEA opens the project. No target survives arbitrary CCP
commands by virtue of this protocol.

## Roadmap beyond the review build

1. **Independent review and hardware.** Check the image and workspace
   boundaries, private stacks, callback exits, removal refusal and vector
   restoration. Repeat the keyboard and display workflow on a physical
   board. Record the reviewed revisions and rerun strict qualification
   before any integration decision.
2. **Stopped execution.** Give the coordinator an explicit saved CPU
   context, interrupt state, guest stack, DMA and page-zero ownership.
   Demonstrate a stop inside a nested call, an unchanged round trip
   and a return to the same PC and SP with identical live data.
3. **Edits during a stop.** Distinguish saved instructions from mutable
   guest data. Track changed ranges and relocated labels, return addresses
   and breakpoints. Refuse ambiguous resume and offer restart. Verify both
   a same-size patch and an edit that moves the next instruction.
4. **Symbols and additional tools.** Qualify TEAX separately, match
   TBG v3, TAS and TBUG, reject stale files and test export and import
   without overwrite. Decide what managed help, breakpoints, command
   tails, BIN and MON3 support require. Keep TED's use of 0100h explicit.
5. **Size experiments later.** Clipboard, completion and find span
   428, 415 and 345 bytes respectively between assembled section labels.
   Those are gross sizes including shared helpers. Measure relocation,
   disk reads, dispatch and peak scratch before claiming savings. Keep
   the current features available for comparison.
6. **Distribution.** Keep starter-card selection separate from these
   experiments. Qualify matched artifacts, hashes, capacity, A: fallback,
   persistence and help before proposing any pin or release change.
