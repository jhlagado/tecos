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
prints each screen: `TED HELLO.ASM`, an error typed at the top, F9 (Fn+9) back at the error's
line and column with `TAS`'s message, the fix, F9 again, F5 (Fn+5) running `HELLO` and
waiting for a key, and `TED` back at the same place. [loop.txt](loop.txt) is its output,
recorded with an earlier TED that took `^T B` and `^T R` for these keys; the scripts now press
the function keys and have not been recorded again since.

It drives TEC-OS's `Machine` directly, as `tools/capture.mjs --board pico --screen` does.
`capture.mjs` itself waits for the CCP's prompt after every line it types, and `TED` shows
none. The matrix keyboard has no Delete key, so the fix is a `;` typed at the
cursor, which makes the bad line a comment. `TED`'s status row still says `EDIT`, Edit's own
prefix.

## Logged on to B:

```sh
TECOS_COMMIT=ks36a-model PROJECT_DRIVE=B tools/demo-card.sh
node demo/loop-b.mjs
```

The tools stay on A: and the project goes on B:. From B:, `A:TED HELLO.ASM` starts it, and each
chained line names its program bare, so the CCP has to find `TAS` and `TED` on A: when they aren't
on B:. TEC-OS's KS36a does ([loop-b.txt](loop-b.txt)). Before it, at `718c01b`, the chain stops
at `TAS?` ([loop-b-718c01b.txt](loop-b-718c01b.txt)). [card-b.txt](card-b.txt) gives both cards'
hashes. Every wait is bounded at 100 seconds of the machine, and a screen that never comes ends the
run with the screen printed.

