# TAS's language

`TAS` takes the language of Atom's CP/M assembler, and what both accept
assembles to the same bytes. This page is what differs and what `TAS` adds.

## Command line

```
A>TAS NAME            NAME.ASM to NAME.COM and NAME.DBG
A>TAS NAME OUT.TYP    NAME.ASM to OUT.TYP and NAME.DBG
```

A type of `SVC` makes a service for TEC-OS; any type but `COM` and `SVC` makes a
flat image. A source of type `DBG`, or an output of type `DBG` or of a type
starting with `$`, is refused with the usage line, since the debug file or a work
file would take its place. The debug file goes on the source's drive under the source's name.
Output and debug file are built under work names, `NAME.$$$` and `NAME.$$D`, and
renamed at the end. Apart from the known limits below, a failed build leaves
earlier outputs in place and no work file, and ends with FF00h by BDOS function
108, so a `:` piece of a chained line stops. A read-only output or debug file is
refused with `read-only`, and earlier files stay. With `THOR.SES` in the area, a
failure writes its printed line to `THOR.ERR`, one record, and a good build
deletes that file. A read-only `THOR.ERR` stays as it is. With no `THOR.SES`,
`THOR.ERR` is not touched.

Known limits, kept in release 1:

- An output named `THOR.ERR` is not kept by a failed build when `THOR.SES`
  is present: the failure's record replaces it. Name outputs otherwise.
- A work file left as `NAME.$$$` or `NAME.$$D` and marked read-only stops
  the build at the BDOS's `File R/O` message; a key then warm boots to the
  CCP, not FF00h, and a `NAME.$$D` can be left behind. Remove the read-only
  mark or the files and build again.
- On a full disk the record can't be written, and `THOR.ERR` can be left
  empty. With a full directory no `THOR.ERR` is made and the record is lost.
  Either way the build still ends with FF00h.

## What is not accepted

| Refused | Use instead |
| --- | --- |
| `IN A,n`, `OUT n,A` | `IN A,(n)`, `OUT (n),A` |
| `LD BC,DE`, `LD HL,DE` and the like | Two 8-bit loads |
| Undocumented instructions: `SLL`, `IN (C)`, `OUT (C),0`, `IXH` and its kind | The documented forms |
| `INCBIN`; `%LINE`, in a branch not taken too | Nothing |
| `ORG` below the cursor, even over bytes only reserved by `DS` | A forward `ORG` |
| `%DEFINE`, and a name over 8 characters in `%IF` | `EQU`, and a name of 8 |
| An unknown `%` word in a branch not taken, so a misspelt `%ELSE` is an error | The word spelt right |
| A space after the `%`, as in `% ELSE`, which Atom takes | `%ELSE` |
| A `^Z` first on a line in a branch not taken: it ends the file, so `unbalanced %IF`. Atom takes it | Nothing after the `^Z` until its `%ENDIF` |

In a driver, any address arithmetic the relocation can't follow is refused:
`LABEL*2` and `LABEL/256` assemble in a `.COM` and are refused in a `.SVC`.

## Several statements on a line

A backslash separates statements on one line:

```
  ld a,1 \ inc b \ ret          ; three statements
LOOP:
  djnz LOOP \ ret               ; a label stands alone, or begins the line
```

- After a statement, a `\` starts the next one. `ret \ nop` is two statements:
  an instruction with no operand stops at a `\` as at the line's end.
- Inside quotes `\` is still an escape, so `ld a,'\\' \ nop` is two
  statements. In a comment it does nothing. A colon keeps its one meaning, a
  label's end.
- The first statement is anything a line may hold: a label and its operation,
  an `EQU`, `LABEL: EQU`, an instruction or a directive. Each later one is an
  instruction or a directive, `ORG`, `DS` and `ALIGN` included.
- Refused after a `\`: a label, an equate or a symbol, as `unknown instruction
  or directive`; a `%` word, a `.name` or nothing, as `expected a label,
  instruction or directive`. Nothing counts as a statement, so a `\` first on
  a line, `\\`, `\ \` and a trailing `\` are refused the same way.
- A `%` line holds one directive, with no `\` after it. `%IF 1 \ nop` is
  refused as `unexpected text`, at the value's column (1:5).
- An error names the line, and the column of the failing place in that
  statement.
- Labels on their own lines, at most three statements a line and a comment
  ending each are the recommended style, not rules. `TAS` accepts either
  layout; no checker enforces the style, and the compact checker doesn't
  apply to a source written in it.

## What is accepted beyond Atom

- `%INCLUDE` at any line start, under a body `%IF` as well, and with any
  directory in the name ignored.
- `%IF` takes any known expression, an `EQU` or a label, true when not zero, with
  an optional `==` between two expressions. `%ELSE` and `%ENDIF` balance per file,
  as in Atom. There is no `>`: `%IF N` says what `%IF N > 0` would for a count.
- In a branch not taken, `%INCLUDE` is passed over, so that `%IF` can choose
  between two includes, after code too and with a bad name. Nested conditions
  there are counted, to 255 deep with the 256th refused, and not read, so a bad expression, anything
  after a nested `%IF`, `%ELSE` or `%ENDIF`, and a second nested `%ELSE` all pass.
  A well-formed `%INCLUDE` there may be followed by `%ELSE` and code, which Atom
  refuses at that code.
- A `%` word ends at the first character that can't be in a name, so `%IF(1)`,
  `%IF-1`, `%IF$FF`, `%IF%1` and `%INCLUDE"B.ASM"` are taken, in a branch not taken
  too. Atom ends the word only at a blank or `;`.
- Blanks after a directive to any length. Atom refuses a directive's line over 64
  characters, blanks counted.
- A bare CR doesn't end a line. In a branch not taken, a `%ELSE` or `%ENDIF` after
  one is passed over with that line, so `%IF 0`, ` DB 1`, a CR, `%ELSE`, ` DB 3`,
  `%ENDIF` is taken and gives no bytes. Atom refuses it.
- Files over 65,535 bytes.
- Expressions as deep as the stack holds; strings a little longer once escapes are
  counted; a bare CR inside a comment.

Error messages are `TAS`'s own wording. Refusals name the line Atom names; the
column can differ.

## Limits

| Limit | Value |
| --- | --- |
| A name | 8 characters |
| Image | To the top of memory: 65,279 bytes from `0100h` |
| Symbols and pending references | about 2,750 symbols alone on the full TPA |
| Includes | 9 files deep |
| Source files | 255 in a build; the 256th is refused as `includes too deep` |
| Lines | 65,535 in a file; past that the debug file's line numbers wrap |
| A line's code, before its comment | 128 characters, blanks counted: those before the comment, trailing ones and a line of blanks only. The 129th is refused as `line too long` at column 129. A line in a branch not taken, a `%INCLUDE` line, a false `%IF` and an active `%ELSE` aren't measured. A line much longer than 128 can be cut by the source window first and gives the error of its cut text instead; either way it is refused. A comment may be any length |

Symbols come down from the top of the TPA and the image goes up from the code.
When they meet, the image's old records go to the work file and the last 4K stays
in memory, so only symbols and pending references can fill the arena: the refusal
is `out of memory` at the line that met it. A forward reference waits in 11 bytes
until its label is defined, so a source costs less the more of its callees come
first. A large `DS` or `ORG` gap takes arena in the same way as bytes. A driver
stays wholly in memory, and fills the arena with an error of the same words.

## Drivers

A `.SVC` is the image for page 0, its relocation gaps and its dependencies, as
TEC-OS's `docs/drivers.md` describes. `TAS` fills in the header from `INIT`,
`REMOVE` and `DEPS`.

**Dependencies.** A driver with dependencies ends with a label `DEPS`, and what
lies after that label is the dependency list: whole 9-byte entries in `DB`. They
are not part of the image, and their bytes are not relocated. No `DEPS` label
means no dependencies.

**Widths and other variants.** There is no command-line definition. A short root
file sets the values and includes the driver, one root for each build:

```
; R40.ASM
COLS     EQU 40
%INCLUDE "PICO.ASM"
```

```
A>TAS R40 PICO40.SVC
```

`%IF COLS == 40` chooses in the driver.
