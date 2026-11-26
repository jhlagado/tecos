# Benchmarks against an interpreter

These programs run unchanged under Baza and under Microsoft BASIC-80
(`MBASIC.COM`), the usual interpreted BASIC for CP/M. `tools/bench-mbasic.mjs`
runs each one both ways on the emulated TEC-1G under TEC-OS and prints the
cycles each took, less the time to load and print a single line.

    node tools/bench-mbasic.mjs TECOS-ROOT PACKET BAZA.COM MBASIC.COM [names]

`MBASIC.COM` is Microsoft's and is not kept in this repository. Give the
path to a copy. Without one, pass `-` and only Baza is timed.

| File | What it measures |
| --- | --- |
| `b1.bas` | An empty `FOR` loop on an f32 variable |
| `b2.bas` | f32 arithmetic: divide, multiply, add, subtract |
| `b3.bas` | An integer addition in an integer loop |
| `b4.bas` | An integer `IF` and addition |
| `b5.bas` | An f32 array element read and written |
| `b6.bas` | `GOSUB` and `RETURN` |
| `b7.bas` | String slicing and joining |
| `b8.bas` | `SIN`, `SQR` and `LOG` |
| `b9.bas` | A sieve of the primes to 1000, in integer arrays |
| `b10.bas` | An integer expression with `*`, `+` and `AND` |
| `b11.bas` | Integer array elements added and subtracted |
| `b12.bas` | An `IF` on an integer `AND` |
| `b13.bas` | Integer `*`, `\`, `-` and `MOD` |
| `b14.bas` | Nested integer loops and a `MOD` test |
