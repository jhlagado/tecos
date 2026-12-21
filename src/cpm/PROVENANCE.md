# CCP and BDOS provenance

`ccp.asm` and `bdos.asm` are adapted from Portable CP/M
(`github.com/jhlagado/portable-cpm`, commit
`3beed4e60a10b3f68a68e8da0f3851946b2e96a4`), an original GPL-3.0-or-later
implementation of the documented CP/M 2.2 interfaces written for ATOM. No
Digital Research source is used.

Changes made for ROM residency in Tecos:

- The `ORG CCPBAS` and `ORG BDOSBAS` placements became labels; the build
  places both components in ROM after the BIOS.
- Every variable, buffer and stack moved from the code extent into a RAM block
  at the end of each file (`ORG CCPRAM`, `ORG BDOSRAM`), reserved with `DS`
  and therefore never emitted into the ROM. The BIOS clears both blocks at cold
  and warm boot, sets `CURDMA` to `0080h`, sets the command buffer length to
  127 and refills the CCP stack guard with `A5h`, reproducing the state of a
  fresh disk load.
- The fixed padding to the next component (`DS BDOSBAS-$`, `DS BIOSBAS-$`) was
  removed.
- The CCP's duplicate `CR`, `LF` and `SPACE` equates were removed, its stack
  labels were renamed `CSTKBAS` and `CSTKTOP` to avoid clashing with the BDOS,
  and the BDOS's `IOBYTE` equate now comes from `src/layout.asm`.
- The transient load ceiling uses the page of the BDOS entry jump, the byte
  at `0007h`, instead of the CCP origin. The `SAVE` built-in is removed.
- The `USER` built-in is removed: the CCP works in user area 0 only. It keeps
  the drive at `0004h` with the user bits zero through `SAVEDRV`, which also
  puts the BDOS back in user area 0 before each prompt.
- `LOGIN` no longer rescans the directory when the BDOS rebinds a drive that
  is already logged in. Portable CP/M rescanned on every change of drive,
  which is correct but cost 32 SD block reads per switch on an 8 MiB volume.
  The directory high-water mark `DIRUSED` is now kept per drive in the third
  DPH scratch word (`DUSAVE`, `LOGFAST`), as DR's BDOS keeps its equivalent.
  The allocation vector was already per drive and is maintained by the BDOS
  between logins.
- `DIR` is rewritten for Tecos's displays: `NAME.EXT` entries packed a
  space apart, a new row when the next would not fit the console width at
  `VWID` (`PUTTRIM`), and `NO FILE` when none is listed. It still hides
  system files and uses no TPA memory. Sizes and free space are the shell's.
- `DIR`, and the shell's `TYPE` by `TN_PAGE`, print through a pager (`PGINIT`, `PGPUT`, `PGCRLF`,
  `PGNEWL`) that counts lines, including wrapped ones, against the console
  size and pauses with `[more]`; ^C, Esc or Q stops the listing.
- `CHKKEY` keeps any key that arrives during console output, ^C, ^S and ^P
  among them, as the pending character for the next read. Portable CP/M
  discarded it, so typing while a program was drawing its screen was lost.
  CP/M 2.2 kept it but paused on ^S, ended the program on ^C after ^S and
  toggled printer echo on ^P. Tecos does none of these: output never pauses
  or warm boots. ^C warm boots at the prompt and at the start of a function
  10 line, as CP/M 2.2 does. Functions 6 and 11 read the kept key, where
  CP/M 2.2's function 6 bypassed it.
- The BDOS's check for a key during output (`CHKKEY`) calls the
  BIOS's `BCONST` directly through `CONSTQ`. The BIOS table's `CONST` entry
  draws the video cursor when no key is waiting, because a program that polls
  is waiting for a key; the check made for every printed character must not.
- The CCP has a built-in `CON` command that reports or sets the IOBYTE
  `CON:` field (TTY, CRT, BAT or UC1).
- `TYPE`, `ERA` and `REN` left the ROM for `SHELL.SVC`'s overlay, beside
  `COPY`; the ROM refuses them with no shell.
- The ROM runs `.CMD` scripts (`SCROPEN`, `SCRLINE`): `A:STARTUP.CMD` after
  a reset, and `NAME` or `NAME.CMD` when typed, read by record number into
  `LOADBUF` a line at a time. `ECHO` and `PAUSE` are its commands.
- Function 10 (`FNLINE`) is a line editor: Left and Right move the cursor,
  a key goes in at it, and BS or DEL takes the byte before it. While the
  CCP's `HFLAG` is set, at a prompt, Up and Down recall the lines kept in
  `HistBuf` (`hstKeep`); for a program there is no history.
- `DIV16` divides HL by DE, giving the quotient in DE and the remainder in
  HL, by shifts and trial subtractions, for divisors from 1 to 8000h. The
  BDOS uses it to split a record number into track and sector, where
  Portable CP/M subtracted the sectors per track once a track: up to 1,023
  times at the end of an 8 MiB volume.
- The CCP's reset at its entry (`WRFLAG` with function 13) keeps each logged
  drive whose allocation vector nothing has changed since its last scan and
  that still sums as it did then (`WRESET`, `ALVSUM`); `LOGINV` lives in the
  BIOS's workspace so that it survives the warm boot. A drive that has
  changed (`ALFOUND`, or the BIOS's mark on a directory write, both in the
  DPH's second scratch word) is rebuilt at its next selection from the
  entries up to its directory mark (`WARMV`); `DUSAVE` keeps the higher of
  the two marks. Function 13 from a program and function 37 are CP/M 2.2's.
