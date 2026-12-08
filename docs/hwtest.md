# Hardware tests

Small programs, each of its own, that the TEC-1G's monitor MON3 loads and runs
at `4000h`. Each tests one thing on a real board with Tecos's own code and
sends a report on the serial line, to be captured and pasted back. They are
small so that a load takes seconds, and separate so that one that fails can be
fixed and sent again on its own.

The full diagnostics program ([diagnostics.md](diagnostics.md)) tests much more
in one run. These come first: they prove the serial line, then the SD card,
one step at a time.

| Test | File | What it proves | State |
| --- | --- | --- | --- |
| T1 | `T1SEROUT.HEX` | Tecos's serial transmit | Ready |
| T2 | `T2SERIN.HEX` | Tecos's serial receive | Ready |
| T3 | `T3SDINIT.HEX` | SD card start-up, read only | Ready |
| T4 | `T4SDREAD.HEX` | SD block reads, read only | Ready |
| T5 | `T5SDWRIT.HEX` | One scratch block written and put back | Ready |

Run them in order. Each one relies on the one before: T2, T3 and the rest
report through the transmit T1 proves, T4 needs the start-up T3 proves, and T5
writes only once T4's reads are clean.

## Building

`npm run hwtest` writes `build/hwtest/`: each test's `.HEX` (Intel HEX for
MON3's serial load) and `.BIN`, `hwtest.json` with each one's size, image ID
and SHA-256, and `HWTEST.ZIP`, which holds all of them with this guide as
`README.md`. The serial routines are the ROM's own: the build copies
`IFFGET` (`src/bios.asm`), `RXBITS` and `TXBYTE` (`src/console.asm`) into
`hwtest/gen/serial.asm`, with the ports from `src/layout.asm` and the delays
`tools/build.mjs` gives the ROM. `test/hwtest.test.mjs` checks that their
bytes are the ROM's. T3, T4 and T5 include the ROM's SD driver, `src/sd.asm`, as it is; T4 and T5
share `hwtest/sdcommon.asm`, which counts and checks around the driver's own
routines.

## Memory

| Range | Use |
| --- | --- |
| `0800h-0FFFh` | MON3's own, not touched |
| `1000h-10FFh` | The test's stack (MON3's SP is kept and printed as `sp=`) |
| `1100h-11FFh` | Variables, and T2's line buffer at `1180h` |
| `1200h-123Fh` | The SD driver's variables, and T3's, T4's or T5's |
| `2000h-25FFh` | T4's and T5's three block buffers |
| `4000h-` | The program: T1 813 bytes, T2 1,156, T3 2,411, T4 3,154, T5 3,232 |

## What you need

- The TEC-1G with MON3 in the ROM socket.
- The FTDI adapter, and a terminal program on the computer that can send a
  text file and log to a file.
- The terminal at **4800 baud, 8 data bits, no parity, 2 stop bits, no flow
  control**.
- The `.HEX` files from `npm run hwtest`, or from whoever sent them.

## Loading a test

1. In MON3's main menu choose **Intel HEX Load**.
2. Send the `.HEX` file from the terminal as plain text (no XMODEM).
3. The digits show `PASS` when the load is good. Press a key.
4. If they show `FAIL`, or nothing happens, set the terminal to wait a few
   milliseconds after each character, or after each line, and repeat. MON3
   receives bit by bit and can drop characters sent back to back.

Each test then starts from MON3's data entry mode: `AD`, `4000`, `AD`, `GO`.
The LCD shows the test's name and waits; nothing is sent until `GO`, so start
the terminal's log first. `AD` at any LCD prompt returns to MON3.

## T1: serial out

1. Load `T1SEROUT.HEX` and start it. The LCD reads `T1 SEROUT v1.0` and
   `Log on? GO=send`.
2. Start the terminal's log and press `GO`. The LCD reads `Sending...`. The
   report is about 8,600 characters and takes about 20 seconds.
3. The LCD reads `Sent. GO=again`. Press `AD` to return to MON3, or `GO` to
   send it again.

The report, in order:

- `BEGIN T1 SEROUT v1.0 id=...`: the build's image ID.
- `T1 INFO`: the timing it sends with (`bit=833T`, the delays) and MON3's SP.
- `T1 U`: 64 `U` characters. `U` is `55h`, 0 and 1 bits in turn, the pattern
  most sensitive to timing.
- `T1 ASCII`: the 95 printable characters, three times.
- `T1 L001` to `T1 L100`: 64 characters between brackets, each line starting
  one character later than the last, then the sum of the 64 in hex. A dropped
  or wrong character shows on its line, and the sum shows which.
- `T1 SUM bytes=... sum=...`: the count and sum of every byte from `BEGIN` to
  the end of `L100`, to show whether anything was lost.
- `END T1`.

**Send back** the log from `BEGIN T1` to `END T1`, as it was captured, and say
if anything on the LCD differed from the above. If the terminal shows nothing
at all, say so: that is a result too.

## T2: serial in

Run T2 after T1 is clean: T2 reports through the same transmit.

1. Load `T2SERIN.HEX` and start it. The LCD reads `T2 SERIN v1.0` and
   `Log on? GO=start`.
2. Start the log and press `GO`. The report begins, and the LCD reads
   `Waiting for lines`.
3. At each `T2 READY`, send one line and wait for the next `T2 READY` before
   sending another. Send these four, in this order:
   1. Type `hello` and press Enter.
   2. Paste `The quick brown fox jumps over the lazy dog 0123456789` and press
      Enter.
   3. Paste the 95 printable characters and press Enter:
      ``` !"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\]^_`abcdefghijklmnopqrstuvwxyz{|}~```
      (it starts with a space).
   4. Type `abcdefghij` slowly, a key a second, and press Enter.
4. Press Esc on its own. T2 prints `END T2 lines=004` and asks again; press
   `AD` to return to MON3.

For each line T2 sends back:

- `T2 RX n=... sum=... ferr=... hi=... after=...`: the bytes received, their
  sum, how many had a low first stop bit (a timing error), how many had bit 7
  set (none should), and how many bytes arrived just after the line's end (1
  if the terminal sends CR and LF for Enter, 0 for CR alone). `full` means
  128 bytes came without a line end.
- `T2 HEX`: the bytes in hex, 16 to a row.
- `T2 TXT`: the bytes as text, anything unprintable as a dot.

A line ends at CR or LF; an empty line is passed over. The test reads one line
at a time: while it sends its report it is not listening, so a second line
sent at once is lost or garbled. If nothing comes back after a line, receive
is not working: press RESET to return to MON3.

**Send back** the log from `BEGIN T2` to `END T2`, the terminal's settings for
Enter (CR, LF or both), and anything the LCD showed that differs from the
above.

## T3: SD card start-up

Run T3 after T1 is clean. It reads from the card and writes nothing, so any
card will do; the Tecos starter card is the one that matters. If you have
more than one make of card, run it with each.

1. Fit the card. Load `T3SDINIT.HEX` and start it. The LCD reads
   `T3 SDINIT v1.0` and `Log on? GO=start`.
2. Start the log and press `GO`. The LCD reads `Testing the card...`. It
   takes a second or two.
3. The LCD reads `Done. GO=again`. Press `AD` to return to MON3, or change
   the card and press `GO` to test it.

The report, in order:

- `T3 INFO`: the ROM's bounds, which the counts below are measured against:
  10 CMD0 tries, 16 polls for each command's answer (R1), 256 ACMD41 tries
  and 65,536 polls for a data token.
- `T3 MISO high=n/16`: the card's data line read 16 times while deselected.
  16 is usual. Fewer is not a failure: some card modules leave the line
  driven, and the start-up below is what decides.
- Three counted runs, `T3 RUN 001` to `003`, each starting the card the way
  the ROM's `SDINIT` does, with the ROM's own command routines:
  - `T3 CMD0 tries=.. r1=.. polls=..`: the reset. `r1=01` is right.
  - `T3 CMD8 r1=.. r7=..`: the voltage check. A newer card answers `r1=01`
    and `r7=000001AA`; an old version 1 card refuses it, and the ROM goes on.
  - `T3 ACMD41 tries=.. cmd55=.. r1=..`: waiting for the card to finish
    starting. `tries` matters most: how close the card comes to the ROM's 256.
  - `T3 CMD58 ... ocr=.. type=..`: the card's operating conditions, and SDHC
    (block addresses) or SDSC (byte addresses).
  - `T3 CMD16 r1=..`: SDSC cards only, setting 512-byte blocks.
  - `T3 CMD9` and `T3 CMD10`: the CSD and CID registers, 16 bytes each, not
    part of the ROM's start-up. They give the card's size, maker and name,
    which I decode from the log.
  - `T3 RUN n err=..`: `00` if the card started. Any other code is the one
    the ROM would give (`01` no card answered, `02` never ready, `03` the OCR
    refused, `04` CMD16 refused, `0B` a wrong voltage answer).
- `T3 SDINIT n err=.. sdbyte=..`: the ROM's own `SDINIT`, three times. `err=00`
  is a start; `sdbyte=00` is block addressing (SDHC), `01` byte (SDSC).
- `END T3 runs=n/3 sdinit=n/3`.

**Send back** the log from `BEGIN T3` to `END T3` for each card, and each
card's make, size and markings as printed on it (for example "SanDisk Ultra
16 GB microSDHC I").

## T4: SD block reads

Run T4 after T3 starts the card cleanly. It reads and writes nothing, so any
card will do, but the Tecos starter card shows the most: T4 checks its header
and its container's last block.

1. Fit the card. Load `T4SDREAD.HEX` and start it. The LCD reads
   `T4 SDREAD v1.0` and `Log on? GO=start`.
2. Start the log and press `GO`. The LCD reads `Reading the card...`. It takes
   about ten seconds.
3. The LCD reads `Done. GO=again`. Press `AD` to return to MON3.

Every read but the ROM's own `SDREAD` goes along `SDREAD`'s path with the
ROM's routines (`LBAARG`, `SDCMD`, `SPIR`, `SDRBLK`), counting as it goes, and
checks the CRC the card sends after each block. The ROM ignores that CRC; a
read that differs from it means a bit was read wrong.

The report, in order:

- `T4 INFO latch=.. sp=..`: the system latch as MON3 left it, rebuilt as the
  full diagnostics program does. The ROM's block reads write it back to port
  FFh, so it must match the latch as it is; a wrong value here explains any
  odd behaviour after a read.
- `T4 SDINIT err=.. sdbyte=..`: the ROM's start-up, as in T3.
- `T4 CSD err=.. data=.. blocks=..`: the CSD register and the card's size in
  512-byte blocks, in hex, worked out from it.
- `T4 B0 FIRST`: block 0 read once, with the counts every read line carries:
  `err` (00 is a read), `r1` and `polls` (the command's answer and how many
  bytes it took, of 16), `tpolls` (bytes before the data, of 65,536), `crc`
  (the CRC of the bytes read) and `card` (the CRC the card sent). `crc` and
  `card` should match.
- `T4 B0 reads=016 ...`: block 0 read 16 times more: how many failed, how many
  matched the first, how many CRCs matched, the most R1 polls and the fewest
  and most data polls.
- `T4 B0 head=.. sig=..`: block 0's first 32 bytes and its last two (`55AA`
  on a card with a partition table).
- `T4 VOL TECOSVOL major=.. minor=.. blocks=..`: the Tecos header and the
  container's size in blocks, or `T4 VOL none`.
- `T4 SPAN 0-63 ...`: blocks 0 to 63, each read with the ROM's own `SDREAD`
  and again with the counted read: how many failed, how many matched both
  ways, how many CRCs matched, and the sum of all 32 KB.
- `T4 MID`, `T4 LAST` and `T4 VEND`: the card's middle and last blocks and the
  container's last, each read twice: the first read's counts and sum, the
  second's code (`again`) and whether the two matched (`same`).
- `T4 PAST lba=.. err=..`: a read one block past the card's end, which must
  fail: any code but `00`.
- `END T4 bad=.. crcbad=..`: how many checks failed, and how many CRCs
  differed. Both should be 0.

**Send back** the log from `BEGIN T4` to `END T4` for each card, with its make
and size.

## T5: one block written and put back

Run T5 only after T4 is clean on the same card. T5 writes to the card, but
only to its last block, and only after asking: it saves the block, writes
test patterns over it, and puts it back. Use a card whose contents you have a
copy of; the Tecos starter card is fine, since its image can be written again.

1. Fit the card. Load `T5SDWRIT.HEX` and start it. The LCD reads
   `T5 SDWRIT v1.0` and `Log on? GO=start`.
2. Start the log and press `GO`. T5 starts the card and reads its size.
3. The LCD reads `Write last block?`. The log's `T5 SCRATCH` line shows the
   block. Press `GO` to write it, or `AD` to write nothing (`T5 SKIPPED`).
4. The LCD reads `Done. GO=again`. Press `AD` to return to MON3.

T5 writes nothing (`T5 REFUSED`) if the Tecos container in block 0 reaches the
last block, or if the block cannot be read twice alike before writing.

The report, in order:

- `T5 INFO`, `T5 SDINIT` and `T5 CSD`, as in T4.
- `T5 VOL blocks=..`: the Tecos container's size, `00000000` if none.
- `T5 SCRATCH lba=.. free`: the card's last block, outside the container.
- `T5 SAVE`: the block read twice and kept, with T4's counts.
- `T5 W 00`, `FF`, `55` and `AA`: the block written with each byte along the
  ROM's `SDWRITE` path (`SDCMD`, `SPIW`, `SDWBLK`), then read back:
  - `resp`: the card's answer to the data, `05` or `E5` when accepted, and
    `rpolls`, the bytes before it, of 16.
  - `busy`: how many bytes the card stayed busy writing, of 65,536.
  - `werr`: the write's code, `00` written.
  - `rerr`, `crc`, `card`: the read back, as in T4.
  - `same`: whether it read back as written.
- `T5 W ADDR rom`: the block written by the ROM's own `SDWRITE` with each
  byte's place in it, which shows bytes that land in the wrong place, then
  read back.
- `T5 RESTORE rom`: the saved block written back by `SDWRITE` and checked. If
  it does not read back alike, T5 tries once more (`T5 RESTORE again`), and if
  that fails too, sends the saved block as 32 `T5 SAVED` lines of hex, so it
  can be put back by hand.
- `END T5 bad=.. crcbad=..`: both should be 0.

**Send back** the log from `BEGIN T5` to `END T5`, with the card's make and
size.

## Emulator evidence

`test/hwtest.test.mjs` runs the tests on the Debug80 model with a stand-in for
MON3 (`test/programs/mon3stub.asm`). It checks T1's whole report byte for byte,
that a transmit delay 15% slow garbles it, T2's reports for typed, pasted,
over-long and binary lines, T3's whole report on an SDHC card, and T3 on an
SDSC card and with no card, and that each carries the ROM's own serial code.
It checks T4's whole report on a 16 MB SDHC card with a Tecos header and on an
SDSC card without one, and with no card. The model sends `FFFF` where a card
sends each block's CRC, so `crcbad` counts every read there; one run patches
the model to send the right CRCs, and every one matches. It checks T5's whole
report, that it writes only the last block and leaves the card as it was,
that `AD` at its prompt writes nothing, that it refuses a block inside the
container, and, on a card that stores every byte inverted, that each pattern
fails, the restore is tried twice and the saved block is sent in hex. The
model's card answers at once and is ready on the second ACMD41. It
proves the programs' logic. It says nothing about a board's serial line: that
is what the board run is for.
