# Hardware tests: the reports

What each hardware test does and what every line of its report means. The
steps for running the tests are in [hwtest.md](hwtest.md), which testers
read; this page is for whoever reads the logs they send back.

The tests are small programs, each of its own, that the TEC-1G's monitor MON3
loads and runs at `4000h`. Each tests one thing with Tecos's own code and
sends its report on the serial line. They are small so that a load takes
seconds, and separate so that one that fails can be fixed and sent again on
its own. The full diagnostics program ([diagnostics.md](diagnostics.md))
tests much more in one run; these come first.

## Building

`npm run hwtest` writes `build/hwtest/`:

- each test's `.HEX` (Intel HEX for MON3's serial load) and `.BIN`;
- `testcard.img`, the test card (below);
- `T2LINE.TXT`, the line testers send to T2;
- `hwtest.json`, each test's size, image ID and SHA-256;
- `HWTEST.ZIP`, all of the above with [hwtest.md](hwtest.md) as `README.md`
  and this page as `REPORTS.md`;
- `HWTEST.tar.gz`, the same files in a folder `HWTEST`, for where a zip is
  refused, as some messaging apps refuse one.

Run from the command line, it also copies the zip to `hwtest/HWTEST.ZIP`,
which is committed so that testers can download it from GitHub. Commit it
again after any change that reaches the tests: `test/hwtest.test.mjs` fails
while the committed zip differs from the build's.

The serial routines are the ROM's own: the build copies `IFFGET`
(`src/bios.asm`), `RXBITS` and `TXBYTE` (`src/console.asm`) into
`hwtest/gen/serial.asm`, with the ports from `src/layout.asm` and the delays
`tools/build.mjs` gives the ROM. `test/hwtest.test.mjs` checks that their
bytes are the ROM's. T3, T4 and T5 include the ROM's SD driver, `src/sd.asm`,
as it is; T4 and T5 share `hwtest/sdcommon.asm`, which counts and checks
around the driver's own routines.

## The test card

`testcard.img` (`tools/lib/testcard.mjs`) is about 1 MB. A tester writes it to
any SD card with balenaEtcher or Raspberry Pi Imager; only the image's own
blocks are written, and the rest of the card is left as it was.

- Block 0: a partition table with one 8 MB FAT16 partition from block 2048
  (`0800h`), so a computer sees an ordinary drive named `TECOS TEST` holding
  `README.TXT`, and does not offer to format the card.
- Blocks 1 to 2047: the test pattern, each block its own: `TECOSTST`, the
  block number, the number inverted, then each byte's place (its low byte,
  XOR `A5h` in the second half) plus the number's low byte plus 59 times its
  high byte.
- From block 18432 (`4800h`), past the partition, the card is unused. T5
  writes there.

Because every block differs, a read of the wrong block, or of bytes out of
place, shows as a mismatch, which the CRC cannot show: a wrong block read
cleanly still has a good CRC.

## Memory

| Range | Use |
| --- | --- |
| `0800h-0FFFh` | MON3's own, not touched |
| `1000h-10FFh` | The test's stack (MON3's SP is kept and printed as `sp=`) |
| `1100h-11FFh` | Variables, and T2's line buffer at `1180h` |
| `1200h-123Fh` | The SD driver's variables, and T3's, T4's or T5's |
| `2000h-25FFh` | T4's and T5's three block buffers |
| `4000h-` | The program, under 4 KB (`hwtest.json` lists each size) |

## T1: serial out

About 8,600 characters, some 20 seconds. In order:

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

A log with nothing in it is a result too: transmit does not work.

## T2: serial in

T2 receives with the ROM's `RXBITS`, polling as the ROM's `CINLP` does. At
each `T2 READY` it takes one line; testers type `hello`, then send
`T2LINE.TXT`, the 95 printable characters and a CR, back to back. For each
line:

- `T2 RX n=... sum=... ferr=... hi=... after=...`: the bytes received, their
  sum, how many had a low first stop bit (a timing error), how many had bit 7
  set (none should), and how many bytes arrived just after the line's end (1
  if the terminal sends CR and LF for Enter, 0 for CR alone). `full` means
  128 bytes came without a line end.
- `T2 HEX`: the bytes in hex, 16 to a row.
- `T2 TXT`: the bytes as text, anything unprintable as a dot.

A line ends at CR or LF; an empty line is passed over. Esc alone ends the
test: `END T2 lines=...`. While T2 sends its report it is not listening, so a
second line sent at once is lost or garbled. If nothing comes back after a
line, receive does not work.

## T3: SD card start-up

Reads only; any card will do. In order:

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
    part of the ROM's start-up. They give the card's size, maker and name.
  - `T3 RUN n err=..`: `00` if the card started. Any other code is the one
    the ROM would give (`01` no card answered, `02` never ready, `03` the OCR
    refused, `04` CMD16 refused, `0B` a wrong voltage answer).
- `T3 SDINIT n err=.. sdbyte=..`: the ROM's own `SDINIT`, three times. `err=00`
  is a start; `sdbyte=00` is block addressing (SDHC), `01` byte (SDSC).
- `END T3 runs=n/3 sdinit=n/3`.

## T4: SD block reads

Reads only; on the test card it checks every byte it reads. Every read but
the ROM's own `SDREAD` goes along `SDREAD`'s path with the ROM's routines
(`LBAARG`, `SDCMD`, `SPIR`, `SDRBLK`), counting as it goes, and checks the CRC
the card sends after each block, which the ROM ignores. In order:

- `T4 INFO latch=.. sp=..`: the system latch as MON3 left it, rebuilt as the
  full diagnostics program does. The ROM's block reads write it back to port
  FFh, so it must match the latch as it is.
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
  on a card with a partition table, as the test card has).
- `T4 VOL`: a Tecos header and its container's size, or `none`, as on the
  test card.
- `T4 CARD test` or `T4 CARD other`: whether block 1 holds the test card's
  pattern.
- `T4 SPAN 0-63 ...`: blocks 0 to 63, each read with the ROM's own `SDREAD`
  and again with the counted read: how many failed, how many matched both
  ways, how many CRCs matched, on the test card how many of blocks 1-63 were
  exactly right (`exact=063`), and the sum of all 32 KB.
- `T4 BITS ... exact=012/012`: test card only. Blocks 1, 2, 4 and so on to
  1024, one for each address bit, and 2047, all of them, each checked
  exactly. Each one that is not right shows as `miss=` and its number, which
  points at the address bit at fault.
- `T4 MID`, `T4 LAST` and, on a Tecos card, `T4 VEND`: the card's middle and
  last blocks and the container's last, each read twice: the first read's
  counts and sum, the second's code (`again`) and whether the two matched
  (`same`).
- `T4 PAST lba=.. err=..`: a read one block past the card's end, which must
  fail: any code but `00`.
- `END T4 bad=.. crcbad=..`: how many checks failed, and how many CRCs
  differed. Both should be 0.

## T5: one block written and put back

T5 writes only to the test card, and only to its last block, past the test
card's drive, after the tester presses `GO`. In order:

- `T5 INFO`, `T5 SDINIT` and `T5 CSD`, as in T4.
- `T5 CARD test`. On any other card: `T5 CARD other`, `T5 REFUSED`, nothing
  written.
- `T5 SCRATCH lba=.. free`: the card's last block.
- `T5 SAVE`: the block read twice and kept, with T4's counts. If the two
  reads differ, `T5 REFUSED` and nothing is written.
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
  that fails too, sends the saved block as 32 `T5 SAVED` lines of hex.
- `T5 SKIPPED`: the tester pressed `AD` at the prompt; nothing written.
- `END T5 bad=.. crcbad=..`: both should be 0.

## Emulator evidence

`test/hwtest.test.mjs` runs the tests on the Debug80 model with a stand-in for
MON3 (`test/programs/mon3stub.asm`). It checks:

- T1's whole report byte for byte, and that a transmit delay 15% slow garbles
  it;
- T2's reports for typed, pasted, over-long and binary lines;
- T3's whole report on an SDHC card, and T3 on an SDSC card and with no card;
- that each test carries the ROM's own serial code;
- T4's whole report on the test card, on a Tecos card and on an SDSC card,
  and with no card;
- T5's whole report on the test card, that it writes only the last block and
  leaves the card as it was, that `AD` at its prompt writes nothing, that it
  refuses any other card, and, on a card that stores every byte inverted,
  that each pattern fails, the restore is tried twice and the saved block is
  sent in hex;
- the test card's partition table, FAT16 drive and patterns, and the zip's
  contents.

The model sends `FFFF` where a card sends each block's CRC, so `crcbad`
counts every read there; one run patches the model to send the right CRCs,
and every one matches. The model's card answers at once and is ready on the
second ACMD41. These runs prove the programs' logic. They say nothing about a
board: that is what the board runs are for.
