# BASEC files for Tecos

Install these three files together on the BASIC volume.

| File | Bytes | Purpose |
| --- | ---: | --- |
| [BASE.COM](BASE.COM) | 23,275 | Full-screen editor and interpreter |
| [BASEC.COM](BASEC.COM) | 28,672 | Native compiler for Ctrl-B and the shell |
| [BASEC.RTL](BASEC.RTL) | 13,824 | Runtime modules used during compilation |

Keep the filenames intact. The compiler looks for BASEC.RTL on the
current drive and then the drive it launched from. The generated COM runs independently.

The editor holds each program as tokens. The CAVERNS sample does not
yet fit in the editor. It is about 2.5 KB short and will return after
the size work. `BASEC CAVERNS` still compiles it from the shell.

See the [guide](../docs/guide.md) for editing, compiling, building
from source and verifying a development card.
