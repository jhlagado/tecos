# BASEC files for Tecos

Install these three files together on the BASIC volume.

| File | Bytes | Purpose |
| --- | ---: | --- |
| [BASE.COM](BASE.COM) | 25,086 | Full-screen editor and interpreter |
| [BASEC.COM](BASEC.COM) | 29,056 | Native compiler for Ctrl-B and the shell |
| [BASEC.RTL](BASEC.RTL) | 13,824 | Runtime modules used during compilation |

Keep the filenames intact. The compiler looks for BASEC.RTL on the
current drive and then the drive it launched from. The generated COM runs independently.

The editor holds each program as tokens. For a program too large to share
memory with both the editor and the interpreter, BASE.COM is read again at
each Run and each return, so leave the card in and the file in place while
BASE is open. The CAVERNS sample opens and runs in the
editor, and `BASEC CAVERNS` compiles it from the shell.

See the [guide](../docs/guide.md) for editing, compiling, building
from source and verifying a development card.
