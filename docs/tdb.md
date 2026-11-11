# TDB: how it is built

`TDB.COM` is a debugger for TEC-OS programs, run from the CCP as `TDB NAME
[tail]`. This document is how it is built: its memory, its parts and the
interfaces between them. The debug file it reads is
[format.md](format.md)'s version 1.

## Memory

At TEC-OS's classic BDOS (`B406h`), with the default arena of 4,096 bytes:

| Range | Holds |
| --- | --- |
| `0000h–00FFh` | Page zero. `TDB` sets `0006h` to its arena's base, `0030h` to a jump to its breakpoint handler, and, while the program runs, the RAM BIOS table's warm-boot entry at `B503h` to a jump to its own. All three are restored at `Q`. |
| `0100h` up | The program, up to the arena's base less one: what `0006h` tells it |
| arena base | A jump to the BDOS filter, then the debug arena: the regions, the indexes built at load, and a cache of 128-byte records |
| body base | `TDB`'s body, page-aligned, ending at or below `B400h` |
| `B400h` up | TEC-OS |

`TDB.COM` is a loader, the body assembled at `0200h`, and a relocation
bitmap. The loader computes the body's base, the highest page below
`B400h` that holds the body and its variables, and the arena's base, the
arena's size below the body. It moves the body there with `TRELOC`, adding
the page difference to every byte the bitmap marks, clears the variables,
and jumps into it. The bitmap comes from assembling the body at `0200h` and
at `0300h` and marking every byte that differs; a byte that differs by
anything but 1 is a build error. [tools/build-tdb.mjs](../tools/build-tdb.mjs)
builds it.

Two options come before the program's name, and the loader blanks them out
of the command tail: `TDB /Vnn NAME` takes `RST nnh` as the breakpoint
vector, one of `08h`-`30h` (TH-2), by adding `nn - 30h` to each of the
body's vector bytes, which the build lists; `TDB /Ahhhh NAME` sizes the
arena, `hhhh` bytes in hex, rounded up to a page, at least `0400h`.

The arena, from its base: a jump to the BDOS filter; the stream's block
table and the regions, growing up; the resident globals, when they fit
with a record to spare; the scratch space the privates of the scope being
listed are read into; the downward list of private groups and part
lengths; the globals' index, a record's first value each; and the record
cache, four 128-byte records, through which every read of the debug file
and of the source parts goes.

## Parts

| Part | Source | Interface |
| --- | --- | --- |
| `TDECODE`, the decoding table | `tdb/src/decode.asm` | Below |
| `TSUCC`, the successor decoder | `tdb/src/succ.asm` | Below |
| `TRELOC`, the relocator | `tdb/src/reloc.asm` | Below |
| The loader | `tdb/src/loader.asm` | `TDB.COM`'s start |
| Run control: filter, breakpoint handler, exits | `tdb/src/run.asm` | Below |
| The debug file: load scan, indexes, record cache | `tdb/src/file.asm`, `tdb/src/syms.asm` | |
| The listing: rebuilding rules, comments | `tdb/src/list.asm`, `tdb/src/oper.asm` | The rebuilding rules of format.md |
| Commands | `tdb/src/main.asm`, `tdb/src/cmds.asm`, `tdb/src/expr.asm`, `tdb/src/con.asm` | `G T U B L D S X F R Q` |

## Run control

- **Start.** `TDB NAME [tail]` loads `NAME.COM` at `0100h` and
  `NAME.DBG`, builds the program's command tail at `0080h` and its default
  FCBs at `005Ch` and `006Ch` from the tail, as the CCP would, and stops at
  `0100h` with the program's SP at the arena's base and a return address
  into `TDB` on it.
- **Going.** Breakpoints are written (`RST 30h`, one byte, saving the
  original), the RAM BIOS warm-boot entry is pointed at `TDB`, the registers
  are loaded and control passes to the program's PC.
- **Stopping.** At a breakpoint the handler swaps to `TDB`'s stack, saves
  every register (AF, BC, DE, HL, IX, IY, SP, the alternate set, I, IFF2),
  backs PC up over the `RST`, removes every breakpoint and restores the
  warm-boot entry. Through the return address, `JP 0` and BDOS function 0
  it does the same with PC set to where the program left.
- **Stepping** uses `TSUCC`: temporary breakpoints at every successor inside
  the program's memory; a call or jump outside it is stepped over through
  the return address on the stack; a successor equal to PC is the case of
  `DJNZ $` and `JR $`, which `TDB` executes itself; `HALT` and an `RST` on
  the breakpoint vector are reported, not taken.

## The three parts' interfaces

### TDECODE

```
@does   decode the instruction at HL into the 17-byte record at IX
in      HL = the instruction's address, which is also its PC
in      IX = the record
out     A = the length, 1 to 4, or 0 when the bytes are none of the forms below
out     carry set when A is 0, clear otherwise
out     the record, every one of its 17 bytes written
preserves IX, IY
clobbers AF, BC, DE, HL, alternate registers not used
reads   4 bytes from HL, wrapping at FFFFh
writes  the record only
```

The record:

| Offset | Bytes | Field |
| ---: | ---: | --- |
| 0 | 1 | Length, 0 for no form |
| 1 | 1 | Mnemonic number, 1–68, alphabetical (below) |
| 2 | 1 | Flow class: 0 seq, 1 jp, 2 jpcc, 3 jr, 4 jrcc, 5 djnz, 6 call, 7 callcc, 8 rst, 9 ret, 10 retcc, 11 retn (RETN and RETI), 12 jpind, 13 halt |
| 3 | 1 | Condition 0–7 (NZ Z NC C PO PE P M) for jpcc, jrcc, callcc, retcc; 0 HL, 1 IX, 2 IY for jpind; otherwise 0 |
| 4 | 1 | Operand count, 0–3 |
| 5, 9, 13 | 4 each | Operand: kind, register, value low, value high |

Operand kinds: 1 fixed (the register byte is its fixed number, below), 2
imm8, 3 imm16, 4 addr `(nn)`, 5 port `(n)`, 6 disp `(IX+d)` or `(IY+d)` (the
register byte is 0 for IX, 1 for IY; the value is d sign-extended to 16
bits), 7 rel (the value is the target), 8 rst (the value is the address), 9
number (a bit number or IM mode). Unused bytes are 0. The record of a
non-form is all zeros.

Mnemonics, numbered from 1: ADC ADD AND BIT CALL CCF CP CPD CPDR CPI CPIR CPL
DAA DEC DI DJNZ EI EX EXX HALT IM IN INC IND INDR INI INIR JP JR LD LDD LDDR
LDI LDIR NEG NOP OR OTDR OTIR OUT OUTD OUTI POP PUSH RES RET RETI RETN RL RLA
RLC RLCA RLD RR RRA RRC RRCA RRD RST SBC SCF SET SLA SLL SRA SRL SUB XOR.

Fixed operands, numbered from 1: A B C D E H L I R AF AF' BC DE HL SP IX IY
IXH IXL IYH IYL (BC) (DE) (HL) (SP) (C) (IX) (IY) NZ Z NC PO PE P M 0. The
condition C is fixed operand C.

Operands are in source order. `ADD`, `ADC` and `SBC` take `A` as their first
operand; `SUB`, `AND`, `XOR`, `OR` and `CP` do not. The forms are a fixed set:
no `ED` form of `LD (nn),HL` or `LD HL,(nn)`, no duplicate `NEG`, `RETN` or
`IM` encodings, no `LD IXH,n`, no prefix that changes nothing, and `DD CB`
register-copy forms for the shifts, `RES` and `SET` but not `BIT`. An
undocumented form among them, such as `SLL` or `IXH`, is how TDB lists those
bytes; `TAS` takes it only as `DB`.

### TSUCC

```
@does   list where control can go after the instruction at PC
in      IX = TDECODE's record of the instruction
in      IY = the register image: F A C B E D L H IXl IXh IYl IYh SPl SPh PCl PCh
in      DE = the 8-byte successor record
out     the successor record
preserves IX, IY, the register image
reads   the record, the image, and the word at the image's SP
```

The successor record: +0 the count, 0 to 2; +1 flags, bit 0 a call or
`RST` (+6 is the step-over address, PC plus the length), bit 1 `HALT`; +2
successor 0; +4 successor 1; +6 the step-over address or 0.

| Flow | Successors |
| --- | --- |
| seq | PC + length; a repeating block instruction, `LDIR` and its kind, counts as one step to its end |
| jp, jr | the target |
| jpcc, jrcc, djnz | the target, PC + length |
| call | the target; step-over PC + length |
| callcc | the target, PC + length; step-over PC + length |
| rst | the address; step-over PC + length |
| ret, retn | the word at SP |
| retcc | the word at SP, PC + length |
| jpind | HL, IX or IY from the image |
| halt | none; flag bit 1 |

### TRELOC

```
@does   copy BC bytes from HL to DE, adding A to each byte the bitmap marks
in      HL = source, DE = destination, BC = length (0 allowed), IX = bitmap,
        A = the page difference
out     BC bytes at DE
requires the source and destination do not overlap
reads   the source and ceil(BC/8) bitmap bytes; bit 7 of the first byte
        marks the source's first byte
writes  BC bytes at DE and nothing else
```
