# BASEC sources

| Directory | Contents |
| --- | --- |
| [token](token/) | BASE.COM, in the parts described below |
| [base](base/) | The baseline editor and interpreter, kept for comparisons |
| [compiler](compiler/) | BASEC.COM, from [bazc.asm](compiler/bazc.asm) and the editor and channel integration |
| [runtime](runtime/) | Z80 routines linked into compiled programs |
| [generated](generated/) | Assembly includes generated from the runtime and its metadata |

[resident.mjs](../tools/resident.mjs) builds BASE.COM from token, which
has a folder for each part. [core](token/core/) serves the editor and a
running program, [edit](token/edit/) is the editor, [run](token/run/) is
the interpreter and [maths](token/maths/) holds SQR, SIN and the like.
[layout.inc](token/layout.inc) has the names and work areas they share.
Each part is assembled alone.

Only one of the editor and the interpreter is in memory. Both start where
the core ends. [switch.asm](token/core/switch.asm) loads the interpreter
at Run, with maths above its stack for a program that uses it, and loads
the editor again after the run. [session.asm](token/run/session.asm)
starts and leaves a program and [return.asm](token/edit/return.asm) shows
how it ended. What must outlive a load is in
[state.asm](token/core/state.asm). Every part begins with a stamp of the
whole build, and the loader refuses a part whose stamp differs from the
core's. A table of jumps follows the stamp, and the core reaches a part
only through it.

[token-parts.mjs](../tools/token-parts.mjs)
lists every name that one part takes from another outside the core, and
the build fails on any other. The float routines are those of
[runtime](runtime/).

The baseline editor holds its text as ASCII. Its sources also serve the
compiler's channel support.

The program ends at the top of memory, with its names below it. What is
free lies below the names, down to the clipboard and the work areas. A
row that grows moves the rows before it down. During a run the clipboard
waits under the names, and variables grow up from the stack of the
interpreter or from the end of maths.

Start with
[editor.asm](token/edit/editor.asm) for input and Run, [bztoken.asm](token/edit/bztoken.asm)
for tokenisation and [bzexec.asm](token/run/bzexec.asm) for execution.
[docs.asm](token/edit/docs.asm) handles documents and
[channels.asm](token/run/channels.asm) BASIC's files.

Ctrl-B saves the source and starts the compiler. [bridge.asm](compiler/bridge.asm)
handles both editor and shell invocations. [compiler.mjs](../tools/compiler.mjs)
checks the [original inputs](compiler/compiler-build.json) and assembles
the integrated compiler in a temporary directory. [channels.mjs](../tools/channels.mjs)
and [watch.mjs](../tools/watch.mjs) build the modules of BASEC.RTL for files,
`ON CHANGE` and `KEY`. The file modules reuse the editor's file routines and
the library's own console, error and `INPUT` modules, with a list of words to
change in those for a program that opens files.
The editor links to the compiler's copy of [upper.asm](compiler/upper.asm).

See the [build instructions](../docs/guide.md#build-and-test).
The retired interpreter lives under [oracle](../oracle/).
