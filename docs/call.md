# Calling machine code: CALL, DEF CALL and REG

A Baza program can call machine code: the TEC-OS ROM's services, a service
loaded into memory, or a routine at an address. This is how a BASIC program
reaches hardware such as the PICO9918 video processor without new graphics
statements in the language. `examples/BOUNCE.BAS` is a complete example.

## Naming a routine: DEF CALL

```basic
10 def call vi = rom 3
20 def call vw = "PICO", 3, 10
30 def call my = 40000
```

- **`ROM n`** is the ROM service numbered n, 0 to 255, called through the
  ROM's entry at C008h with n in C. The TEC-OS services include 3 `VIDEO`,
  4 `TONE`, 5 `JOY`, 6 `KEYS` and 15 `TNFONT` (TEC-OS
  `docs/rom-services.md`).
- **`"NAME",version,entry`** is entry number `entry`, counting from 0, in
  the entry table of the service record NAME, of that version or later.
  The ROM's `TNFIND` service finds the record when the `DEF CALL` runs. If
  there is none, the `DEF CALL` stops the program with UNDEF'D FUNCTION.
  The PICO9918 console's record is `PICO`. Its entries 8 to 11 write a VDP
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
100 call vi, b = 1
110 call vw, hl = 6144, de = t$, bc = len(t$)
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
with the stack as it found it.

A program that has run `DEF CALL` may hold the display: TEC-OS hides the
console while the PICO9918 is claimed. So when such a program stops on a
run-time error, the error exit asks TEC-OS whether the display is claimed
and, if it is, gives it back before printing the message, so the message is
seen. An error that `ON ERROR` traps changes nothing.

## Results: REG

```basic
120 call jo: j = reg("B")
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
