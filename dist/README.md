# BASEC files for Tecos

Install these three files together on the BASIC volume.

| File | Bytes | Purpose |
| --- | ---: | --- |
| [BASE.COM](BASE.COM) | 20,480 | Full-screen editor and interpreter |
| [BASEC.COM](BASEC.COM) | 28,672 | Native compiler for Ctrl-B and the shell |
| [BASEC.RTL](BASEC.RTL) | 13,824 | Runtime modules used during compilation |

Keep the filenames intact. The editor reloads part of BASE.COM for
Ctrl-B. The compiler looks for BASEC.RTL on the current drive and
then the drive it launched from. The generated COM runs independently.

See the [guide](../base/README.md) for editing, compiling, building
from source and verifying a development card.
