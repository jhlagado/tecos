# Tecos

Tecos is a ROM-resident operating system for the TEC-1G. It runs CP/M 2.2
programs from SD-card volumes and gives them the TEC-1G's hardware through a
ROM table at `C003h`.

- 16 KiB ROM at `C000h–FFFFh`, entered through the 2 KiB boot overlay at
  reset. It holds the BIOS, the CCP and BDOS, the SD and console drivers and
  the hardware services. It is laid out as a jump to cold boot at `C000h`,
  the table at `C003h`, one block of read-only data, one block of code and
  the free space at the end. `dist/abi.inc` gives programs the table's
  addresses.
- 64 KiB of RAM: 32 KiB fixed at `0000h–7FFFh` and a 32 KiB chip in U9
  whose two halves, EXPAND 0 and EXPAND 1, share the window at
  `8000h–BFFFh`. CP/M programs get a TPA from `0100h` of 47,157 bytes on the
  starter card with nothing loaded, its four drives' vectors taken; the card's
  `STARTUP.CMD` loads the shell, `SHELL.SVC`, which leaves 45,824 with the
  LCD's console or the serial terminal, 45,056 with the VDP's driver too and
  44,800 with the GLCD's.
  EXPAND 1 is Tecos's own: its block cache. Tecos says so at boot and stops if either half
  is missing.
- An SD card holding a container of CP/M volumes, built and edited on a PC
  with `tecvol`.
- A console that is one device at a time, chosen by the CP/M IOBYTE: the
  20 × 4 character LCD with the matrix keyboard, the ROM's own; the 128 × 64
  GLCD or the 80-column VDP (a TMS9918A-compatible card such as the PICO9918)
  with the matrix keyboard, each through a service loaded from the card; or a
  serial terminal. `CON` shows or changes it. Without the matrix keyboard the
  LCD shows boot status.
- A web page that runs the whole system in a browser.

Everything described here has run only in the Debug80 TEC-1G model; it has
not yet run on a physical board.

## Build and test

Node.js 20 or later.

```sh
(
  set -eu
  tas_stage=
  trap 'if [ -n "$tas_stage" ]; then rm -rf "$tas_stage"; fi' EXIT
  npm ci
  npm run inputs   # pinned TED.COM, TAS.COM, BAZC.COM, BAZC.RTL and BOUNCE.BAS
  mkdir -p .inputs
  if [ -d .inputs/tas-host ]; then
    node --input-type=module -e 'import { tasAssembler } from "./tools/lib/tas-rom.mjs"; await tasAssembler();'
  else
    tas_stage=$(mktemp -d "$PWD/.inputs/.tas-host.XXXXXX")
    git clone https://github.com/jhlagado/tas.git "$tas_stage"
    git -C "$tas_stage" checkout --detach e153f0ba9a7034210cb7e1efa2f85d5ac2e830de
    (cd "$tas_stage" && npm ci)
    TECOS_TAS_HOST="$tas_stage" node --input-type=module -e 'import { tasAssembler } from "./tools/lib/tas-rom.mjs"; await tasAssembler();'
    mv "$tas_stage" .inputs/tas-host
  fi
)
```

After setup, the normal commands need no toolchain environment variables.

```sh
npm run build    # main ROM, map and census
npm run diag     # board diagnostics for MON3: DIAG.HEX and DIAG.BIN
npm run media    # ROM, programs, recipe and starter card in dist/
npm run web      # the browser page in web/dist/
npm test         # host and emulator tests, several minutes
```

`npm run demo:supervisor` builds the optional [cooperative supervisor](docs/supervisor.md)
and three disposable cards under `build/supv/`. Boot `live.img` with the matching
ROM and type `LIVE DEMO.ENV`. N follows the [configured order](programs/DEMO.ENV)
through RED, BLUE and GREEN. Q removes the current tool and returns to SHELL.
For the separate COM demo, boot `handoff.img` with the matching
ROM and type `HANDOFF`. N switches between RED and BLUE. Q unloads the tool
and resumes the COM. The starter card stays unchanged.
The [lifecycle proposal](docs/service-lifecycle.md) describes the remaining managed
entry, stack ownership and tool-return agreement.

For strict qualification with a fresh process and retained log per test file,
use `node tools/qualify.mjs build/qualification/run-name`. The
[qualification record](docs/supervisor-qualification.md) describes its memory settings.

The host is pinned to the KS42 runner and its locked Z80 runtime. Setup
verifies the runner, lock, runtime and TAS executable before moving the
temporary host into place. Repeating setup verifies the prepared host
without reinstalling it. `npm run inputs` validates the application pins
and fetches missing inputs into verified temporary files before replacement.
A failed preparation keeps previous verified files. A file in `.inputs/`
that isn't the pinned one, such as one left from an earlier pin, is refused
rather than replaced; `npm run inputs -- --refresh` moves it aside as
`NAME.unpinned-HASH` and fetches the pinned file. Assembly uses local inputs
and makes no downloads.

The web page's browser tests moved to Tecos Viewer (KD-239), which owns the
page; no test here drives a browser. `playwright` stays pinned in
`package.json` (KE-157) so that a browser can be driven against the local
`web/` page that `npm start` serves; `npx playwright install chromium` fetches
the browser that version expects.

Assembly, media and tests select each application input, TED from TED, TAS
from TAS and `BAZC.COM`, `BAZC.RTL` and `BOUNCE.BAS` from BAZ, from an
explicit `TED_COM`, `TAS_COM`, `BAZC_COM`, `BAZC_RTL` or `BOUNCE_BAS`, then
`.inputs/NAME`, then the sibling paths `../ted/dist/TED.COM`,
`../tas/dist/TAS.COM`, `../baz/dist/BAZC.COM`, `../baz/dist/BAZC.RTL`
and `../baz/examples/BOUNCE.BAS`. `npm run media` needs these and the other
pinned inputs in `test/inputs.json` to build the card; `npm run inputs`
fetches them. BAZ's repository is private: without access to it, put its
pinned files, from someone who has it, in `.inputs/`. A selected override
or local file must match its pin and cannot fall through to another file.
Input setup fetches the pinned local binary when a legacy sibling is stale.

### Moving a pin

Every input from another repository is pinned once, in `test/inputs.json`,
by repository, commit, path, size and SHA-256. To move TBUG to a new
build, commit the build to TBUG's `dist/` there
(`node tools/build.mjs --preview --refresh-dist --tecos <this checkout> --tas <TAS 9f3fa5c>`),
push it, and then run here:

```sh
npm run pin -- <tbug commit or branch> TBUG.SVC TBUG.HLP
npm run inputs -- --refresh TBUG.SVC TBUG.HLP
npm run media
```

MON3.SVC and MRUN.COM move the same way, from a tecos-mon3 commit. The
tests that measure a pinned file's size, pages or screens follow it: run
`npm run test:strict` and update only the figures the new binary changed.

TAS assembles the main ROM, the diagnostics, VDP.SVC,
SHELL.SVC, DEMO.COM, and the tests' programs and services. The distributed
MON3.SVC and MRUN.COM are pinned builds from [tecos-mon3](https://github.com/jhlagado/tecos-mon3),
and TBUG.SVC and TBUG.HLP are TBUG's 40-page Preview build, committed to
TBUG's `dist/`. TAS
runs on the host from TAS's runner (jhlagado/tas), selected from `TECOS_TAS_HOST`, then
`.inputs/tas-host`. The starter holds HELLO3 as source; TAS builds its
binary on the card.

The stage models, `tools/ks30-model.mjs` to `tools/ks36a-model.mjs`,
`tools/ks38b-model.mjs`, `tools/ccp-model.mjs`, `tools/ccp-call-model.mjs` and
`tools/bdos-model.mjs`, and the records under `test/model/`, are history. A
model rebuilds an older tree from git with this checkout's `node_modules`, so a
tree from before TAS built the ROM needs atom-z80 0.3.7 installed here by hand:
it is no longer a dependency. `tools/ks32-model.mjs` also needs `ATOM.COM`,
which is no longer a pinned input.
There is one image for every board,
`build/tecos/tecos.rom`, published as `dist/tecos.rom`. The
LCD's console is in the ROM, at 20 × 4 (KD-488). The GLCD's console is a
driver, `A:GLCD.SVC`, at 21 × 8, which `CON GLCD` loads and switches to, and
the VDP's another, `A:VDP.SVC`, at 80 columns, 40, or 32 in Graphics I, which
`CON VDP 40` and the like load and switch between; it starts at 40 (KD-485).
`CON LCD` goes back to the LCD. A web page writes its display as one line in
the card's `STARTUP.CMD`, after its `SHELL.SVC` line: `CON VDP 80`, `CON VDP
40` or `CON VDP 32` for the VDP, `CON GLCD` for the GLCD, and none for the
LCD (`host/card.mjs`).

## In a web page

```sh
npm run build && npm run media && npm run web
npm start
```

For an existing build, just run `npm start`. This uses the installed esbuild
development server; Python is not needed.

Open `http://localhost:8765`. The page runs the same Debug80 TEC-1G model
the tests use, at 4 MHz, with a TMS9918 screen, the 7-segment digits, the
20 × 4 LCD, the 8 × 8 RGB LEDs, the GLCD and a serial terminal. The Display
choice is the VDP card, the GLCD, or the LCD alone. Click the
screen, the GLCD or the LCD and type on the matrix keyboard; after `CON TTY`,
type in the serial terminal instead. The card lives in the browser's IndexedDB and survives reloads.
"New starter card" builds one from `starter.recipe.json`, checking every
file's SHA-256: the same card as `dist/starter.img`, for there is one card.
At power on the page brings a card made from an older starter card up to
date and keeps its user's own files (`needsUpgrade` and `prepareCard` in
`host/card.mjs`). On each volume the card shares with the starter card, by
label, a file the starter card ships that the card lacks is added; one byte
for byte an earlier starter card's is replaced; one its user changed, or
marked read-only, is kept, and the page's note names it with the files added
and replaced. `STARTUP.CMD` is left to the page's display line, and every
other file is the user's. Which bytes an earlier starter card held is in
`host/starter-history.mjs`, built from git history by `node
tools/starter-history.mjs --rebuild` (starter card 27 on) and brought up to
date by `npm run media` for the card it builds. So a card from starter card 39
gets the `GLCD.SVC` that `CON GLCD` loads and the current `VDP.SVC`. A card
saved before the shell, with no `SHELL.SVC` and either no `MON3.SVC` or the
pre-shell version, also gets the starter card's `SHELL.SVC`, and its
`MON3.SVC` in place of the old one. `SHELL.SVC` goes first in its
`STARTUP.CMD`, and the card's later lines there, which the ROM alone never
ran, now run under the shell. On a newer card a `SHELL.SVC` its user erased
stays erased. If the files can't all be written, for a full volume or
directory, none is, the card gets its display line alone and the page says
why. Files can be copied onto and off the card from the page,
which resets the TEC-1G so CP/M sees the change.

## Cards

```sh
node tools/tecvol.mjs create card.img --volume G1M:SYSTEM:A --volume G8M:WORK:B
node tools/tecvol.mjs put card.img A HELLO.COM
node tools/tecvol.mjs put card.img A NOTES.TXT --text
node tools/tecvol.mjs dir card.img A
node tools/tecvol.mjs get card.img B RESULT.TXT result.txt --text
node tools/tecvol.mjs recipe dist/starter.recipe.json card.img
node tools/tecvol.mjs install card.img /dev/rdiskN --yes
```

`install` overwrites the device from its first block; the card is dedicated
to Tecos. `put` over, or `era` of, a file with the read-only attribute is
refused, as Tecos refuses it, unless `--force` is given. Never change a card on the PC while the TEC-1G is using it.

## Using it

Tecos starts on the 20 × 4 LCD when the board's Matrix switch is on, from
the banner on, with no file needed. The starter card's `STARTUP.CMD` then
moves the console to the VDP where there is one, else to the GLCD where there
is one. With the Matrix switch off it starts and stays on the serial terminal,
the LCD left clear: connect
the FTDI port at 4800 baud, 8 data bits, no parity, 2 stop bits. `CON TTY`
moves the console to the serial terminal; `CON VDP` loads `VDP.SVC` and moves
it to the VDP, `CON GLCD` loads `GLCD.SVC` and moves it to the GLCD, and
`CON LCD` moves it back to the LCD.
CP/M commands in ROM: `DIR`, `CON`, `CD`, `B:`, `PAUSE` and
`UNLOAD`, which removes the last service loaded, with the line editor, the
history on Up and Down, `[more]` and `.CMD` scripts. The starter card loads the
shell, `SHELL.SVC` ([docs/shell.md](docs/shell.md)), which adds `ECHO`, `CLS`, `TYPE`, `ERA`,
`REN`, `COPY`, `DEL` (another name for `ERA`), `SERVICES`, which lists the
services loaded, `DIR` with each file's size, and lines of several commands. The starter card has four drives:
A: holds a themed system volume, SYSTEM at boot or ASM, BASIC, MON3 or GAMES,
each with the shell, `VDP.SVC`, `GLCD.SVC`, TED and the TBUG debugger; B: holds WORK, the
2 MiB work disk; and C: and D: are spares. `CD ?` lists the volumes, `CD NAME`
selects one on the current drive and `CD A:NAME` on another. A bare command
name tries the current drive, then A:, for a COM file, so programs on A: run
from B:. These commands work at the bare ROM prompt too, and each themed
volume's `STARTUP.CMD` loads the shell after a reset. The shell prompt shows the selection,
`A:SYSTEM>`. OS calls prioritise pending writes; required input drains them
before waiting, with failed data retained and reported for retry. If disk
state cannot be rebuilt, `Disk reset failed` / `Enter retries` waits for an
Enter retry before normal commands resume
([docs/recovery.md](docs/recovery.md)). Under the
shell a line joins commands with `!`, which always runs the next, and `&` after
a blank, which runs it only if the last command succeeded, as in
`TED X.ASM!TAS X &X`. TED, from TED `28d9cc7` (`TED.COM`
`6a462b5b`, 12,356 bytes), stops a file name and `TED.PRJ`'s `ARGS` at the
same `!` and `&`, so a project's `ARGS X &Y` gives Fn+5's program the tail
` X` and runs nothing after it.
`SAMPLE.ASM` on the starter card is a first program to build and read:
`TAS SAMPLE` assembles it and `SAMPLE` runs it, printing the screen's size,
writing the LCD, lighting the digits and beeping through the ROM's services by
`abi.inc`'s names. `TIMES.BAS` beside it is a first BASIC program, with its
keywords in capitals and its names in lower case: it asks a name and a number
and prints that number's times table.
`BAZC TIMES` compiles it with the card's `BAZC.COM` and `BAZC.RTL` and `TIMES`
runs it; in `TED TIMES.BAS`, Fn+9 builds it with BAZC as it builds an `.ASM` with
TAS, and Fn+5 runs the source under `BAZ.COM`, the interpreter, a preview that
runs Caverns' 26.8 KB source with the shell resident and stops a statement it
doesn't run yet with `NOT IMPLEMENTED`.

The starter card also includes the author-refined Caverns BASIC source and
`CAVERNS.TXT`. Select `CON VDP 80`, compile with `BAZC CAVERNS`, then run
`CAVERNS`. Its executable is created by the user; the separate assembly
comparison remains development-only. [Caverns](docs/caverns.md) records the
current rules, qualification and provenance.

`DEMO.ASM` is a tour of the hardware: `TAS DEMO` builds
`DEMO.COM` and `DEMO` runs it, showing the LCD, the 7-segment digits, the
8 × 8 LEDs and the VDP in Graphics I, and `TED DEMO.ASM` reads it.

The standalone `MON3.SVC` supplies BIN and Intel HEX loading and the MON-3
`RST 10h` API for a compatible runner. Installing it returns to the Tecos
prompt. TBUG runner integration is pending. Build the source-only example
with `TAS HELLO3 HELLO3.BIN`. See the [standalone service](https://github.com/jhlagado/tecos-mon3)
for its client interface.

`BOUNCE.BAS` is Baza's sprite
game: `BAZC BOUNCE` compiles it, showing a spinner while it works, and
`BOUNCE` takes the VDP in Graphics I through `CALL`; tap W, A, S and D,
or the arrow keys, to steer the ship, and Q gives the display back. A BASIC
program that has claimed the display and stops on an error gives it back
first, so its message shows. A command that names a `.COM` file runs it, and
`NAME.SVC` installs a service.
`A:STARTUP.CMD` runs after a reset, recognised or not, and never on an ordinary
exit, from the volume selected as A:: the ROM runs every line, with or
without a shell; a keypad key held from reset until the
prompt skips it, and the console stays where cold boot put it. If the card is
missing or invalid a diagnostic prompt on the console, the LCD or the serial
terminal, shows the error code and offers a retry.

Do not press the hex keypad while a CP/M program is running; see
[docs/compatibility.md](docs/compatibility.md).

## Documents

The books, tutorials first, are published at [tec-os.org](https://tec-os.org/)
from jhlagado/tecos-books. The notes below are Tecos's own design records.

- [Memory map](docs/memory-map.md), generated from the build
- [Container format](docs/container-format.md)
- [The ROM table](docs/rom-services.md) (the table at `C003h` and the 9 hardware services)
- [Console](docs/console.md)
- [CP/M compatibility](docs/compatibility.md)
- [Write policy and recovery](docs/recovery.md)

## Sources

[Reading the source](docs/reading.md) gives a file order, call paths and symbol prefixes.

`src/` holds the ROM. `src/cpm/` holds the CCP and BDOS adapted from Portable
CP/M ([provenance](src/cpm/PROVENANCE.md)). `format/` holds the container and
geometry definition, which both the ROM build and the host tools read, and
the console font, from which the build makes the ROM's copy. `services/` holds
the services built here: the VDP's driver, the shell and MON3. `tools/` holds the build, `tecvol` and the media script.
`test/` holds the tests, their harness and the test programs.

[Assembly source style](docs/assembly-style.md) describes the current compact
layout, comment contracts, 8.3 names and retained test profiles.

Tecos is licensed under GPL-3.0-or-later.

Font sources, deliberate edits and legacy provenance limits are in [FONT-NOTICES](format/FONT-NOTICES.txt).
The VDP starts at 40 columns when its driver loads. Use `CON VDP 80` or `CON VDP 32` for another width. Bare `CON CRT` and `CON VDP` keep the selected width.

## Optional development card

[Build and run the managed TEA and TBUG session](docs/development-session.md)
to edit a COM project, debug its bytes in RAM and return to the saved
project. The disposable card uses separate managed builds of both tools.
