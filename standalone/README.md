# Standalone BAZ

This build runs a numbered BASIC source file on TEC-OS. Copy
`build/BAZ.COM` to a test disk and save the following as `TRIANGLE.BAS`.

```basic
10 DEF FNH(X)=SQR(X^2+9)
20 INPUT "SIDE";A
30 PRINT FNH(A)
```

Run `BAZ TRIANGLE`. Enter 4 to print 5. The interpreter reads the file
once, tokenises it and runs it. A runtime diagnostic includes the BASIC
line number. The shell regains control on exit.

## Language

The [BAZ language list](../README.md) applies with these limits.

* SWAP is unavailable. The interpreter has no TED session or error file.
  BASIC programs can use ON ERROR GOTO, ERR, ERL and RESUME with a line
  number. Bare RESUME and RESUME NEXT raise SYNTAX.
* PEEK and POKE use memory. INP, OUT and WAIT use Z80 I/O ports.
  `WAIT p,m,f` reads port p until the byte XOR f ANDed with m is
  nonzero. The optional flip mask f defaults to zero.
* Decimal input accepts at most nine significant digits, including
  trailing zeros, and three exponent digits. Longer fields raise
  OVERFLOW. This applies to literals, VAL, DATA read as numbers and
  numeric INPUT. Results use 32-bit floating point with seven displayed
  digits. See [maths accuracy](../docs/differences.md#d7-maths-functions-bz-14-bz-31-bz-32).
  Whole powers of exact powers of two also use repeated squaring for
  exponents beyond 64. Large trig arguments lose accuracy above about
  6,400 radians.
* Each DEF reserves 18 token bytes for its body. A nested function call
  must leave 2,048 bytes of CPU stack for evaluating its body. Expressions
  have 32 value slots. Exhausting either guard raises OUT OF MEMORY.

## Build and test

Use Node 20 or later with the TAS and Tecos checkouts and their
dependencies installed. Run these commands from the BAZ repository root.
The assembler comes from the TAS revision used for this build.

```sh
mkdir -p standalone/build
git -C ../tas show f3c4001f2610017dacbac2b2cd5093ccf3e75a9b:dist/TAS.COM > standalone/build/TAS.COM
node standalone/build.mjs ../tas standalone/build/TAS.COM
node standalone/test.mjs ../tecos
node standalone/maths.mjs ../tecos
```

The build assembles twice, compares bytes and checks the memory layout
and 16 KiB ceiling. The output sits under `standalone/build/`. The tests
boot disposable copies of the Tecos starter disk, exercise BASIC programs
and time statements. A simulated port supplies changing input for WAIT.
The maths test runs the project's 108 reference vectors through the Z80
routines. It compares extreme trig inputs beyond the documented accuracy
range with the distributed BAZ. It reports those results separately.

This build keeps the existing BAZ and BAZC files in `dist/` intact.
