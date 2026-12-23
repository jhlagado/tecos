# Calling machine code: CALL, DEF CALL and REG

A Baza program can call machine code: the Tecos ROM's services, a service
loaded into memory, or a routine at an address. This is how a BASIC program
reaches hardware such as the VDP, the TMS9918A video display processor, without new graphics
statements in the language. `examples/BOUNCE.BAS` is a complete example.

## Naming a routine: DEF CALL

```basic
10 DEF CALL vi = ROM 3
20 DEF CALL vw = "VDP", 3, 10
30 DEF CALL my = 40000
```

- **`ROM n`** is the Tecos service numbered n, 0 to 255, called through
  the ABI 6 RAM entry at BF40h with n in C. The services include 0
  `TN_INFO`, 3 `TN_VIDEO`, 6 `TN_KEYS` and 17 `TN_GLYPH` (Tecos
  `docs/rom-services.md`).
- **`"NAME",version,entry`** is entry number `entry`, counting from 0, in
  the entry table of the service record NAME, of that version or later.
  The ROM's `TN_FIND` service finds the record when the `DEF CALL` runs. If
  there is none, the `DEF CALL` stops the program with UNDEF'D FUNCTION.
  The VDP console's record is `VDP`. Its entries 8 to 11 write a VDP
  register, fill VRAM, copy RAM to VRAM and copy VRAM to RAM.
- **An expression** is an address, -32768 to 65535, as for `POKE`. With
  `VARPTR`, a routine can live in an array:

  ```basic
  10 dim m%(20): a = varptr(m%(0))
  20 for i = 0 to 4: read b: poke a + i, b: next
  30 def call ad = a
  40 data 120, 129, 71, 35, 201
  ```

  An array is the right home for machine code: it never moves once
  dimensioned. A string's bytes can move when strings are collected.

A call name follows the rules of a variable name, two significant
characters, and has its own name space. `DEF CALL` must run before the
first `CALL` of the name, or that `CALL` is UNDEF'D FUNCTION. A name must
not contain a keyword: `TONE` contains `TO`, and `FONT` contains `ON`.

## Calling: CALL

```basic
100 CALL vi, b = 1
110 CALL vw, hl = 6144, de = t$, bc = LEN(t$)
```

Each argument after the name sets one register:

- **`A`, `B`, `C`, `D`, `E`, `H` or `L`** takes a byte, 0 to 255.
- **`BC`, `DE` or `HL`** takes a word, -32768 to 65535, so -1 is FFFFh.
- A word register can also take an address:
  - **`S$`**, a string variable alone, gives the address of its bytes.
  - **`T%()`** or **`T()`**, an array name with empty brackets, gives the
    address of its first element. The array must be dimensioned, or it is
    ILLEGAL QUANTITY.

These addresses are taken just before the call, after every other
argument, so nothing moves them first. Registers not named hold no
particular value. The routine may change any register but must return
with the stack as it found it. It has about 700 bytes of stack, in BASE and
in a compiled program.

A program that has run `DEF CALL` may hold the display: Tecos hides the
console while the VDP is claimed. So when such a program stops on a
run-time error, the error exit asks Tecos whether the display is claimed
and, if it is, gives it back before printing the message, so the message is
seen. An error that `ON ERROR` traps changes nothing.

In BASE the routine must not write over BASE itself, which can include an
editor that waits in memory. The guide has [the addresses](guide.md#memory-a-program-must-leave-alone).

## Results: REG

```basic
110 DEF CALL nf = ROM 0
120 CALL nf: f = REG("B")
```

After a `CALL`, `REG("r")` is the value the routine left in register r:
`A`, `F`, `B`, `C`, `D`, `E`, `H` or `L` as 0 to 255, `AF`, `BC`, `DE` or
`HL` as a word, -32768 to 32767, and `CY` the carry, 1 or 0. A routine that
reports failure, by carry or a status in A, is checked with `REG`: `CALL`
itself raises no error.

## What it costs

A program that uses any of these carries one support block of 124 bytes:
the register save, the step from an array to its elements, two error hooks
and the argument and result words. Each `CALL` is the argument code, a check
that the name is defined, the register loads and two calls.

## VARPTR

`varptr(v)` is the address of variable v, as Level II gives it: a signed
number, -32768 to 32767, so an address above 32767 comes back negative,
which `PEEK`, `POKE` and `CALL` all accept. For a number it is the address
of its four f32 bytes, for an integer its two bytes, for a string its
three-byte descriptor, the length then a pointer to the text, and for an
array element that element. An array is made if it does not exist yet.
Anything but a variable or an array element is SYNTAX.
