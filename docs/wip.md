# Release 1 history

This record describes earlier starter cards and their build commands.
For revision 51, use the [current instructions](../README.md). On BASIC,
`BASE TIMES` opens the editor and `BASEC CAVERNS` builds the adventure
from the shell. TED builds assembly.

## Earlier candidate

This branch was the Tecos release 1 candidate in Origo's release roadmap
(P3: KD-258, KD-259, KD-262). It combined the following changes.

- the debugger-support interfaces (KS40);
- the shorter assembly comments;
- the bare-VDP boot fix (XR-04);
- the Compact font with 40 columns by default;
- the owner's 40-column `SAMPLE.ASM`;
- BASIC and TED's language support (KD-262): BAZC's `BAZC.COM` and
  `BAZC.RTL` from Baza `9c6182d`, the sample `TIMES.BAS`, Baza's
  `BOUNCE.BAS` sprite game, steered by W, A, S and D or the arrow keys,
  and TED from Thorium `e5b72f4`, whose language table builds a `.BAS`
  with BAZC.
- One card (KD-278): the starter card is the Viewer's card too. It has four
  drives and six volumes (the card volumes proposal, approved 24 November
  2026): SYSTEM on A:, WORK (8 MiB) on B:, and the themed volumes ASM, BASIC,
  MON3 and GAMES for A:, with C: and D: spare. Every A: volume holds the core set,
  `STARTUP.CMD`, `SHELL.COM`, `VDP.SVC`, `GLCD.SVC`, `TED.COM`, `TBUG.SVC`,
  `TBUG.HLP` and `TAS.COM`. SYSTEM adds `BAZC.COM`, `BAZC.RTL`, `BAZ.COM`, `MON3.SVC`,
  `SAMPLE.ASM` and `TIMES.BAS`; ASM adds `DEMO.ASM` and `HELLO3.ASM`; BASIC
  adds `BOUNCE.BAS`, `CAVERNS.BAS` and `CAVERNS.TXT`; MON3 adds `SNAKE9.ASM`
  and `SNAKE9.BIN`; and GAMES holds `CAVERNS.COM` and `BOUNCE.COM`, compiled
  when the card is built, with `SNAKE9.BIN` and `MON3.SVC`. `TAS DEMO` builds
  `DEMO.ASM` into the demo, and `TAS HELLO3 HELLO3.BIN` builds the
  source-only example, then `MON3.SVC`, `LOAD HELLO3.BIN` and `GO` run a
  MON-3 program that writes the LCD (KD-277). Starter card 47 (KD-527)
  replaces these volumes and lists, below.
- A tidy starter card (KD-527, starter card 47): four volumes, SYSTEM on
  A:, WORK on B:, and ASM and BASIC for A:. SYSTEM, ASM and BASIC each hold
  the core set, `STARTUP.CMD`, `SHELL.COM`, `VDP.SVC`, `GLCD.SVC`,
  `MON3.SVC`, `MRUN.COM`, `TAS.COM`, `TED.COM`, `CMDR.COM` and LIVE's
  `LIVE.SVC`, `LIVEED.SVC`, `LIVEDBG.SVC`, `LIVEDSK.SVC`, `LIVEDBG.HLP` and
  `LIVEX.COM`, and WORK holds nothing. SYSTEM adds `SAMPLE.ASM`,
  `DIGTONE.INC`, `HELLO.COM` and `HELLO.TBG`. ASM adds `SAMPLE.ASM`,
  `DIGTONE.INC`, `DEMO.ASM`, `RTC.INC`, `LIFE.ASM`, `HELLO3.ASM`,
  `M3DEMO.ASM` and `SNAKE9.ASM`. BASIC adds `BAZ.COM`, `BAZC.COM`,
  `BAZC.RTL`, `TIMES.BAS`, `LIFE.BAS`, `BOUNCE.BAS`, `CAVERNS.BAS` and
  `CAVERNS.TXT`. Nothing on the card is compiled from a source it ships:
  `TAS SNAKE9 SNAKE9.BIN`, `BAZC CAVERNS` and `BAZC BOUNCE` build the games
  where their sources are. The card holds no text file but source, apart
  from `CAVERNS.TXT`, the adventure's rules and commands. TED's build key
  runs BAZC from A:, so BASIC is built from TED with the BASIC volume on A:.
  At power on the page brings a card's programs and services up to the
  current starter card's and leaves sources, text, LIVE's HELLO project,
  read-only files and the user's own files as they are. The starter history
  and the earlier-card upgrades are gone.
- Drives and volumes (KD-298, KD-299): `CD` selects a named directory on any
  of the three drives, including at the bare ROM prompt; the shell prompt shows
  that selection; `DIR` gives each file's
  size, and `CLS`, `ECHO` and `PAUSE` are built in. The drive you are on is
  written behind, every other volume coalesces, and every key wait writes the
  cache out. `MOUNT.COM` has left the card.
- Several statements on a line (KD-275): TAS from Thorium `f71cf3d` takes
  them with a `\` between. Tecos's own sources keep one statement a line.

The boot R1 policy is decided: with a VDP installed, real boot writes the
selected mode's R1 with the frame interrupt off (KD-258 D1). A ROM-owned
interrupt dispatcher is next-stage work (KD-259).

The generated ROM, maps and media are built from this source. The ROM is
`ac86ad23…`, 15,312 bytes used, and `docs/memory-map.md` and
`docs/rom-services.md` are generated from it. Strict test runs are recorded
in Origo. All evidence so far comes from emulation; a physical TEC-1G smoke
test is still owed before release 1 is declared, and KD-262 adds the D5
smoke test's BAZC build and run from TED, the book's BASIC page and the
Viewer's card. The viewer keeps its own
firmware pin and receiving checks.

## Open: the Names sweep (Origo MD-16)

Every source moves to Names (`docs/assembly-style.md`): camel case code,
Pascal case data, capital constants, private labels for a routine's
branches. The sweep stays open until every source under `src/`, `services/`
and `diag/` is listed in `tools/names-swept.json`, which `tools/style-check.mjs`
then holds to Names. It goes module by module, each step case-only and
checked to build the same ROM and the same symbol map; a rename that changes
letters is its own change. New and changed code follows Names from now on.
Swept so far: MON3.SVC's five sources, `services/mon3*.asm`, by the MON3 session; `src/cpm/ccpterm.asm`, written to Names when it was added.
