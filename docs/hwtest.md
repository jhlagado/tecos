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
| T3 | `T3SDINIT.HEX` | SD card start-up, read only | Planned |
| T4 | `T4SDREAD.HEX` | SD block reads, read only | Planned |
| T5 | `T5SDWRIT.HEX` | One scratch block written and put back | Planned |

## Building

`npm run hwtest` writes `build/hwtest/`: each test's `.HEX` (Intel HEX for
MON3's serial load) and `.BIN`, and `hwtest.json` with each one's size, image
ID and SHA-256. The serial routines are the ROM's own: the build copies
`IFFGET` (`src/bios.asm`), `RXBITS` and `TXBYTE` (`src/console.asm`) into
`hwtest/gen/serial.asm`, with the ports from `src/layout.asm` and the delays
`tools/build.mjs` gives the ROM. `test/hwtest.test.mjs` checks that their
bytes are the ROM's.

## Memory

| Range | Use |
| --- | --- |
| `0800h-0FFFh` | MON3's own, not touched |
| `1000h-10FFh` | The test's stack (MON3's SP is kept and printed as `sp=`) |
| `1100h-11FFh` | Variables, and T2's line buffer at `1180h` |
| `4000h-` | The program: T1 813 bytes, T2 1,156 bytes |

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

## Emulator evidence

`test/hwtest.test.mjs` runs T1 and T2 on the Debug80 model with a stand-in for
MON3 (`test/programs/mon3stub.asm`). It checks T1's whole report byte for byte,
that a transmit delay 15% slow garbles it, T2's reports for typed, pasted,
over-long and binary lines, and that both carry the ROM's own serial code. It
proves the programs' logic. It says nothing about a board's serial line: that
is what the board run is for.
