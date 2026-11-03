# The TED and TAS loop on TEC-OS

Two commands, from the repository's root, after `tools/build-ted.sh` and with TEC-OS's
checkout at `~/projects/tec-os` (or `TECOS=`) and its dependencies installed:

```sh
tools/demo-card.sh
node demo/loop.mjs
```

The first makes `build/demo/card.img`: TEC-OS at its latest commit, copied from its git
objects into `build/demo/tec-os`, built and its starter card made by its own `npm run build`
and `npm run media`, then `TED.COM` and the project in [project](project/) put on drive A
with its `tools/tecvol.mjs`. The card stays out of git; [card.txt](card.txt) gives the
hash of the one made here.

The second runs the loop on TEC-OS's emulator with the PICO9918 and the matrix keyboard and
prints each screen: `TED HELLO.ASM`, an error typed at the top, `^T B` back at the error's
line and column with `TAS`'s message, the fix, `^T B` again, `^T R` running `HELLO` and
waiting for a key, and `TED` back at the same place. [loop.txt](loop.txt) is its output.

It drives TEC-OS's `Machine` directly, as `tools/capture.mjs --board pico --screen` does.
`capture.mjs` itself waits for the CCP's prompt after every line it types, `^T` included, and
`TED` shows none. The matrix keyboard has no Delete key, so the fix is a `;` typed at the
cursor, which makes the bad line a comment. `TED`'s status row still says `EDIT`, Edit's own
prefix.
