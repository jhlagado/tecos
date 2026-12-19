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
  starter card with nothing loaded, its four drives' vectors taken. The
  card's `STARTUP.CMD` starts the transient shell, `SHELL.COM`, which keeps
  no resident pages, so the TPA stays 47,157 bytes with the LCD's console or
  the serial terminal, 46,336 with the VDP's driver and 46,080 with the
  GLCD's. `SHELL.COM` is the only shell on new starter cards.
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

On SYSTEM, type `LIVE HELLO` to debug the supplied example or `LIVE MARK`
to create a project. Press E to edit, Esc to return to Debug, S to save
and Q to quit. Keep the COM and TBG files together. Every A: volume holds
LIVEX for exporting assembly. The starter uses the TAS build
that writes LIVE metadata. The ROM build keeps its own assembler pin.

## Build and test

Node.js 20 or later.

```sh
(
  set -eu
  tas_stage=
  trap 'if [ -n "$tas_stage" ]; then rm -rf "$tas_stage"; fi' EXIT
  npm ci
  npm run inputs   # fetch the pinned applications and LIVE files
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
npm run transient # SHELL.COM and a copy of the starter card in build/transient/
npm run web      # the browser page in web/dist/
npm test         # host and emulator tests, several minutes
```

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
by repository, commit, path, size and SHA-256. For a tecos-mon3 update run

```sh
npm run pin -- <commit> MON3.SVC MRUN.COM
npm run inputs -- --refresh MON3.SVC MRUN.COM
npm run media
```

The tests that measure a pinned file's size, pages or screens follow it: run
`npm run test:strict` and update only the figures the new binary changed.

TAS assembles the main ROM, the diagnostics, VDP.SVC,
SHELL.SVC, SHELL.COM, DEMO.COM, and the tests' programs and services. The distributed
MON3.SVC and MRUN.COM are pinned builds from [tecos-mon3](https://github.com/jhlagado/tecos-mon3). TAS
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
the card's `STARTUP.CMD`, after its shell line: `CON VDP 80`, `CON VDP
40` or `CON VDP 32` for the VDP, `CON GLCD` for the GLCD, and none for the
LCD (`host/card.mjs`). The shell line is the one the card already names,
`SHELL.COM` on a starter card from revision 42 and `SHELL.SVC` on an earlier
one, so a saved card keeps its startup shell.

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
At power on the page brings the card's programs and services up to the
current starter card's and writes the display line into its `STARTUP.CMD`
(`prepareCard` in `host/card.mjs`). On each writable volume the card shares
with the starter card, by label, a `.COM`, `.SVC`, `.HLP` or `.RTL` file the
starter card ships is written in user area 0 where the card lacks it or holds
other bytes. Files in other user areas are left alone. A file that can't be
read or written is skipped, and the note names it. Sources,
text files, `STARTUP.CMD`, LIVE's `HELLO.COM` and `HELLO.TBG`, read-only
files and the user's own files are left as they are, so a developer keeps a
build of their own, `TED.COM` say, by marking it read-only. A program that doesn't
fit is skipped, and the page's note names it. A card with two volumes named
alike but for case keeps its programs as they are, and the note says why. A
card that can't take the display's line still gets its programs. A `SHELL.SVC` its user erased
stays erased. To boot to the bare CCP, remove the shell line from `STARTUP.CMD`.
Type `A:SHELL.COM` to start it again. Cards that already use `SHELL.SVC`
keep their own copy and startup choice. Files can be copied onto and off the card from the page,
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
CP/M commands in ROM: `DIR`, `CON`, `CD`, `B:`, `CLS`, `ECHO`, `PAUSE` and
`UNLOAD`, which removes the last service loaded, with the line editor, the
history on Up and Down, `[more]` and `.CMD` scripts. The starter card starts
the transient shell, `SHELL.COM` ([docs/shell.md](docs/shell.md)), which adds
`TYPE`, `ERA`, `REN`, `COPY`, `DEL` (another name for `ERA`), `SERVICES`,
which lists the services loaded, `DIR` with each file's size, and lines of
several commands. `EXIT` returns to the ROM's prompt and `A:SHELL.COM` starts
it again. The starter card has four drives.
A: holds a bootable volume, SYSTEM at boot, ASM or BASIC, each with the same
core set: `STARTUP.CMD` and the shell, `VDP.SVC`, `GLCD.SVC`, `MON3.SVC` and
`MRUN.COM`, TAS, TED, TC, and LIVE's services, help and `LIVEX.COM`. SYSTEM
adds `SAMPLE.ASM` with `DIGTONE.INC` and the LIVE HELLO example. ASM holds
the assembly examples `SAMPLE.ASM`, `DEMO.ASM`, `LIFE.ASM` and `SNAKE9.ASM`,
the MON-3 examples `HELLO3.ASM` and `M3DEMO.ASM`, and the includes they use.
BASIC holds BAZ, BAZC and its runtime with the sources `TIMES.BAS`,
`LIFE.BAS`, `BOUNCE.BAS` and `CAVERNS.BAS`, and `CAVERNS.TXT`. Every
program built from a source on the card is built there by its user. Apart
from `CAVERNS.TXT`, the adventure's rules and commands, every file on the
card is source, a program or a service.
B: holds WORK, the 2 MiB work disk, and C: and D: are spares. `CD ?` lists the volumes, `CD NAME`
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
`abi.inc`'s names. `TIMES.BAS` on BASIC is a first BASIC program, with its
keywords in capitals and its names in lower case: it asks a name and a number
and prints that number's times table.
`BAZC TIMES` compiles it with the card's `BAZC.COM` and `BAZC.RTL` and `TIMES`
runs it; in `TED TIMES.BAS`, Fn+9 builds it with BAZC as it builds an `.ASM` with
TAS, and Fn+5 runs the source under `BAZ.COM`, the interpreter, a preview that
runs Caverns' 26.8 KB source with the shell resident and stops a statement it
doesn't run yet with `NOT IMPLEMENTED`.

BASIC holds Caverns' author-refined BASIC source and `CAVERNS.TXT`.
There, select `CON VDP 80`, compile with `BAZC CAVERNS`, then run
`CAVERNS`. The separate assembly comparison remains development-only. [Caverns](docs/caverns.md) records the
current rules, qualification and provenance.

`DEMO.ASM` on ASM is a tour of the hardware: `TAS DEMO` builds
`DEMO.COM` and `DEMO` runs it, showing the LCD, the 7-segment digits, the
8 × 8 LEDs and the VDP in Graphics I, and `TED DEMO.ASM` reads it.

The standalone `MON3.SVC` supplies BIN and Intel HEX loading and the MON-3
`RST 10h` API for a compatible runner. Installing it returns to the Tecos
prompt. On ASM, build the source-only example with
`TAS HELLO3 HELLO3.BIN`. There, `TAS SNAKE9 SNAKE9.BIN` builds Snake9, and
`MON3.SVC` then `MRUN SNAKE9.BIN` plays it on the 8 × 8 LEDs. See the [standalone service](https://github.com/jhlagado/tecos-mon3)
for its client interface.

`BOUNCE.BAS` on BASIC is Baza's sprite
game: `BAZC BOUNCE` compiles it, showing a spinner while it works, and
`BOUNCE` takes the VDP in Graphics I through `CALL`; tap W, A, S and D,
or the arrow keys, to steer the ship, and Q gives the display back. The
game is silent, by design, until BAZ BASIC has a sound design. A BASIC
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
