# Baza and Microsoft BASIC-80

Microsoft BASIC-80 (`MBASIC.COM`) is the usual interpreted BASIC for CP/M.
It runs under TEC-OS on the emulated TEC-1G, so it serves as a baseline
for Baza: for speed, with the programs in `bench/`, and for the language.
This page records the comparison made for the first release and what was
decided from it. The copy used reports itself as BASIC-85 Rev. 5.29. It is
Microsoft's and is not kept in this repository.

Baza's reference is the 8K Microsoft BASIC, version 2, with TRS-80 Level
II additions. BASIC-80 version 5 is a later and larger language, aimed at
business programs on disk systems. Baza does not try to match all of it.

## Reaching the hardware

Both can drive the TEC-1G's hardware, the PICO9918 included. Tested on the
emulated machine:

| Ability | BASIC-80 | Baza |
| --- | --- | --- |
| Port input and output | `INP`, `OUT`, `WAIT` | `INP`, `OUT`, `WAIT` |
| Memory | `PEEK`, `POKE`, `VARPTR` | `PEEK`, `POKE`, `VARPTR` |
| Machine code at an address | `CALL name(arguments)`, `USR` | `DEF CALL name = address`, `CALL` |
| A TEC-OS ROM service | Only through a routine poked into memory | `DEF CALL name = ROM n` |
| A named service's entry | Only through a poked routine | `DEF CALL name = "SERVICE", version, entry` |
| Registers in | Pointers to the arguments in HL, DE and BC | Any of A, B, C, D, E, H, L, BC, DE, HL by name |
| Registers out | Stored by the routine, read with `PEEK` | `REG("HL")` and the rest |

BASIC-80's `CALL` cannot put a service number in C or read a register
back, so each ROM service needs a small hand-assembled routine, poked in
from `DATA` and protected with `CLEAR`. In Baza the same call is one
`DEF CALL` and one `CALL`.

Moving one sprite, by setting its two position bytes, costs BASIC-80
about 29,000 T-states with four `OUT` statements. Baza takes about 1,500
for the same four statements with integer arguments, the loop included.

## What BASIC-80 has that Baza does not

### Added after this comparison

These were small and useful on this machine, and were added:

| Feature | Use |
| --- | --- |
| `&H` constants and `HEX$` | Addresses, ports and VDP values in hexadecimal |
| `MOD` and `\` | Remainder and whole-number division, for wrapping and tables |
| `XOR` | Bit work for graphics and flags |
| `WAIT port, mask` | Wait for a port's bit, such as the 9918's frame flag |
| `SWAP a, b` | Exchange two variables, as sorts do |

### Worth considering later

Moderate work, and common in listings written for BASIC-80:

| Feature | Note |
| --- | --- |
| `RESUME` and `RESUME NEXT` | Baza has `RESUME n` only. A table of statement addresses, two bytes a statement and only in programs that use these forms, would let the error handler find the failing statement or the one after it. |
| `WHILE…WEND` | The one structured loop BASIC-80 has |
| `INSTR`, `SPACE$`, `FIX` | String and number helpers |
| `MID$` as a statement | Replaces characters in place |
| `LINE INPUT` | Reads a whole line, commas included |
| `DEF FN` with several arguments, or strings | Baza allows one numeric argument |

### Left out

Large, or aimed at business use, and outside what Baza is for:

| Feature | Why |
| --- | --- |
| Files: `OPEN`, `PRINT#`, `INPUT#`, `FIELD`, `GET`, `PUT`, `KILL` and the rest | BASIC-80's main strength under CP/M and a large piece of work. Sequential files could be a later project if programs need to keep data. |
| `PRINT USING` | Formatted columns and currency |
| Double precision: `#`, `DEFDBL`, `CDBL` | Accounting arithmetic |
| `LPRINT`, `LLIST` | No printer |
| `CHAIN`, `COMMON`, `MERGE` | Linking large programs |
| `LIST`, `EDIT`, `AUTO`, `RENUM`, `TRON` | Interactive commands. Baza is a compiler, and TED edits. |
| `EQV`, `IMP`, `OCT$`, `OPTION BASE`, `ERASE`, `NULL`, `WIDTH` | Rarely used |

### Names

BASIC-80 version 5 tells names apart up to 40 characters. Baza follows the
older rule: only the first two characters count, so `TOTAL` and `TOTAX`
are one variable. A listing written for BASIC-80 with long, similar names
can go wrong without any error. This is a known limit.

## What Baza has that BASIC-80 does not

- `DEF CALL`, `CALL` and `REG`, with ROM services and service entries by
  name.
- `CLS`, `RANDOM` and the Level II `IF…THEN…ELSE`.
- Compiled code. Integer programs run six to ten times as fast, and port
  and memory work nearer twenty. [speed.md](speed.md) has the figures.
