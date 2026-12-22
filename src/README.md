# BASEC sources

| Directory | Contents |
| --- | --- |
| [token](token/) | BASE.COM, from [base.asm](token/base.asm) |
| [base](base/) | The baseline editor and interpreter, kept for comparisons |
| [compiler](compiler/) | BASEC.COM, from [bazc.asm](compiler/bazc.asm) and the editor and channel integration |
| [runtime](runtime/) | Z80 routines linked into compiled programs |
| [generated](generated/) | Assembly includes generated from the runtime and its metadata |

[resident.mjs](../tools/resident.mjs) builds BASE.COM from token. The
baseline editor holds its text as ASCII. Its sources also serve the
compiler's channel support.

The editor and interpreter share a program buffer. Start with
[editor.asm](token/editor.asm) for input and Run, [bztoken.asm](token/bztoken.asm)
for tokenisation and [bzexec.asm](token/bzexec.asm) for execution.
[files.asm](token/files.asm) handles documents and BASIC channels.

Ctrl-B saves the source and starts the compiler. [bridge.asm](compiler/bridge.asm)
handles both editor and shell invocations. [compiler.mjs](../tools/compiler.mjs)
checks the [original inputs](compiler/compiler-build.json) and assembles
the integrated compiler in a temporary directory. [channels.mjs](../tools/channels.mjs)
reuses the editor's file routines when building channel support.
The editor links to the compiler's copy of [upper.asm](compiler/upper.asm).

See the [build instructions](../docs/guide.md#build-and-test).
The retired interpreter lives under [oracle](../oracle/).
