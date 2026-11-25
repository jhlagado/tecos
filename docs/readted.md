# Reading TED

Start with [ted.asm](../ted/src/ted.asm) to see the assembly include order.
For the editor's behaviour, begin at `ENTRY` in [main.asm](../ted/src/main.asm)
and follow a key through the command loop. The route below separates text
changes, presentation and file handling so that each routine's role is easier
to recognise.

1. Read [memory.asm](../ted/src/memory.asm), then
   [prologue.asm](../ted/src/prologue.asm). They define the memory partition,
   entry jump and patchable `CONFIG` block. The stack takes its top from the
   BDOS address and the text arena ends below it. Keep
   [abi.inc](../ted/src/abi.inc) and [bdos.asm](../ted/src/bdos.asm) nearby for
   TEC-OS service definitions and CP/M calls. `CALLBDOS` preserves IX and IY.
2. Read `ENTRY`, `RUN` and `MAINLOOP` in [main.asm](../ted/src/main.asm), then
   [session.asm](../ted/src/session.asm). `SESEXE` accepts one semantic command,
   dispatches it through `SESDIS` and records what changed. Console input,
   rendering and file operations sit outside that command boundary.
3. Read [pdoc.asm](../ted/src/pdoc.asm) before
   [buffer.asm](../ted/src/buffer.asm) and [navigate.asm](../ted/src/navigate.asm).
   The document uses logical offsets over a piece table, the file on the card
   and the added text in RAM ([document.md](document.md)). `DOCSPL` validates and
   applies a splice, while the buffer routines add cursor and editor-state
   policy. Navigation uses document reads and layout information to find the
   next position. Follow [search.asm](../ted/src/search.asm) and
   [replace.asm](../ted/src/replace.asm) next for matching and replacement
   through the same document interface.
4. Read [layout.asm](../ted/src/layout.asm), [screen.asm](../ted/src/screen.asm)
   and [terminal.asm](../ted/src/terminal.asm) together. Layout maintains row
   information and reports the affected area. `PRESENT` turns that information
   into screen updates, then calls `TRMFLU`. The terminal layer compares wanted
   and shown screen contents before sending output. `RENDER` forces a repaint
   by resetting layout and screen state.
5. Read [command.asm](../ted/src/command.asm), [load.asm](../ted/src/load.asm)
   and [save.asm](../ted/src/save.asm) for filename parsing and file contents.
   Loading feeds the document interface. It runs only at the start, so
   [ted.asm](../ted/src/ted.asm) includes it in the startup overlay. A file
   ends at `^Z` or at `00h` padding in its last record (`LOANUL`), and a bad
   byte's line and column go to `LOAWHR`, which `RUNERROR` prints. Saving
   uses temporary and backup names, so read its error branches alongside the
   rename sequence. [data.asm](../ted/src/data.asm) holds resident strings and
   tables, including status text, the language table `LANTAB` and the build
   templates. Workspace addresses are in `memory.asm`.
6. Return to `STARTUP` in [start.asm](../ted/src/start.asm), then read
   [startprj.asm](../ted/src/startprj.asm),
   [startses.asm](../ted/src/startses.asm),
   [startpro.asm](../ted/src/startpro.asm) and
   [startplc.asm](../ted/src/startplc.asm). They cover project recovery and
   parsing, saved session and build-result reads, pending `MAIN` promotion and
   file choice and position. This startup code occupies the future shadow
   screens and is overwritten by the first draw.
7. Finish with [project.asm](../ted/src/project.asm), which includes the
   resident [prjbuild.asm](../ted/src/prjbuild.asm) and
   [prjfiles.asm](../ted/src/prjfiles.asm). Follow `COMBLD` and `BLDGO` to see
   how a build key saves the buffer, records the pending build and chains the
   next program. `BLDSEL` chooses the source, and `LANFND` looks up its type
   in `LANTAB`, a row for each language with its build line and, for an
   interpreted one, its run line. `COMRUN` is F5, and `RUNINT` chains the
   run line. `SESLAN` asks
   the same of the buffer, since only a source becomes the work file. These
   resident routines remain available after startup.

For a small end-to-end trace, follow an ordinary character from `COMINS` in
`main.asm` to `SESEXE`, `SESINS` and `BUFINSBY`, then into `DOCSPL`. On return,
`COMREN` calls `PRESENT`, which uses the document's change record through layout
and flushes the screen updates. Read the full document contract before calling
`DOCSPL`: its logical offsets should not be treated as physical buffer addresses.

Most modules use recognisable label groups. The longer `Editor...` comments
beside many short labels provide readable names, such as `EditorDocumentReadByte`
beside `DOCREABY`. Calls still use the short assembly label.

| Labels | Role in the current source |
| --- | --- |
| `DOC` | Document access, splices and change records. |
| `BUF` | Buffer command adapters and edit outcomes. |
| `NAV`, `MOVE` | Navigation helpers and movement entry points. |
| `LAY` | Layout cache, visible rows and damage information. |
| `TRM` | Shadow-screen state, terminal sequences and output flushing. |
| `LOA`, `SAV` | Loading and saving. The load entry is `LOADFILE`, the save entry `SAVE`. |
| `SEA`, `REP` | Search and replacement. |
| `COM` | Command entry points and command-name handling. |
| `BLD` | Build selection, command text and chaining. |
| `LAN` | The language table and its lookup. |
| `ST` | Many startup routines and their temporary state. |

`SES` needs context. `SESEXE` and `SESDIS` implement the semantic command
boundary in `session.asm`. `SESWRI` writes the saved session in `prjbuild.asm`,
while `STSES` reads it during startup. Likewise, look up a `ST...` label before
assuming it is startup code: status constants such as `STASES` share those
initial letters.
