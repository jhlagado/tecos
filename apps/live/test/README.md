# The tests of LIVE

```sh
export TECOS_ROOT=/path/to/tecos TAS_ROOT=/path/to/tas
npm run build
npm test
```

One command runs every test on the services in `build/live`. TECOS_ROOT needs
its built starter image. Words after the script choose jobs, `JOBS` sets how
many run at once and each job's log is in `build/test`.

```sh
JOBS=2 node test/run.mjs EDGE power
```

- `rows NAME` types, pastes and cuts on the matrix, makes the same change
  to the source and compares memory after each Esc, the saved pair and the
  reopened pair with what TAS builds. It also holds the refusals and limits.
- `cut`, `power` and `reads` stop the power or fail card reads in a Save, an
  import and an edit.
- `tables`, `proof`, `stale`, `flip`, `find` and `guest` check that no
  stale or damaged table is used.
- `views`, `consoles`, `guest-lcd`, `missing-writer` and `bank-retry` drive
  the views, the displays and the panels.

`projects.mjs` opens, edits and saves the programs for the first three
groups, with `row-edits.mjs`, `shared-tables.mjs` and `table-proof.mjs`.
`watch-banks.mjs` checks every change of the Editor's banks in every test, and
`model` reads a TBG and writes source from it.

A new test must name a product fault that no kept test catches and it must
run the product. A slow one replaces another. Tools, evidence and paperwork
have no tests. The whole set stays within five minutes.

## Expressions in general editing

The import takes every operator, literal and name that TAS takes in an
expression: `%`, `<<`, `>>`, `^`, `LOW()` and `HIGH()`
inside a larger expression, hex, binary and character literals with their
escapes, blanks and private names. The Editor works each one out again with 24 signed bits
and refuses what TAS refuses.

An expression that loses its value when a row changes, such as one that
divides by a name set to 0, is a fault of its row on Esc. So are an
equate, a reserve or an ORG that the change leaves without a value, or
with one its rows cannot take. Y then discards the change.
A DS keeps its size, so a new count from a name is out of range there.
The Editor has no DS to type: put the name back, or delete the row.

TAS files an expression that names nothing as one of numbers alone, also
when it holds `$`. The import keeps the expression wherever `$` appears.

Known limits:

- A project holds 2,304 bytes of compiled expressions.
- A DS whose count is one plain name, with or without a constant, is
  refused at opening.
- A gap keeps its length. When the rows above change length, `DS $2000-$` is
  out of range on Esc, and Save refuses a project with a second ORG or with
  an ALIGN whose filler no longer ends on its boundary. Such a
  project saves while the rows above keep their length.
- A data row without a label straight after a `DS 255` is taken for the
  rest of a longer DS. `DS 255` and then `DB 1,2,3` cannot have a row put
  between them, nor can the DB be typed over. The panel says
  `Edit not supported`, and a label on the DB avoids it.

## What Save and the Editor refuse

A paste keeps the value of an expression, not its text, and gives a label
a row of its own. So does a move, which is a cut and a paste. A moved
`EQU $` is then a fixed address, and a moved `WIDE EQU ROWS+92` no longer
follows ROWS.

`$` typed alone or with a number, as in `JP $`, `LD HL,$+3` and `DW $,$-2`,
stays `$` and moves with its row. A copy of such a
row has the `$` of its new place. An equate still takes a number only, so
`X EQU $` cannot be typed.

Save refuses five kinds of project that run but whose source TAS would not
take, or would take to mean something else. The pair stays as it was and
the panel names the first name in the way.

- `Cut off: NAME`. A global label has come between a private name and an
  expression that uses it, or the label between two scopes that both have
  privates has gone, or no global label is left above a private one.
- `Twice: NAME`. A private label or equate has come into a scope that has one
  of the same spelling, which LIVE shows by another name.
- `Too late: NAME`. A name is defined below a row that uses it in more than
  a plain operand. TAS takes a name defined further down alone or with a
  displacement of -128 to 127, and an equate or a DS needs its names above
  it.
- `%IF uses: NAME`. A project built with TAS's `/C` keeps its `%IF` lines.
  LIVE does not work them out again, so each name in one, and `$`, must have
  the value it had and be defined above. This also refuses a change that
  would leave the answer the same.
- `TAS word: NAME`. LIVE shows a name such as `P` or `B` as `P1` or `B_`. TAS
  takes it for the register as the operand of an instruction, though not in
  an expression after a number. Any name of one or two characters that LIVE
  shows by another, and does not end in a digit, is refused there. So is an
  equate made of a global label that LIVE shows by another name, as TAS
  takes `ADD:` for a label and `ADD EQU 5` for an instruction.

Save compares names as the source spells them, which are in the TBG, and
not as LIVE shows them. The Editor refuses a name when it is typed if TAS has
it as a register or condition, or as `IXH`, `IXL`, `IYH` or `IYL`, and an
equate named as an instruction or directive. `LOW:`, `EQU:` and `ORG:` are
labels to TAS and are taken.

TAS takes 0 to 255 for the byte of an instruction and refuses a negative
one, though it takes one in DB and as the displacement of IX and IY. Esc
reports `out of range` for such a row, as for any other.

## The tables the Editor and the Debugger share

The values and states of the names, the checkpoints of the rows and the
header words are at one address counted from the end of the session
(`SESSION+512`, 4,080 bytes across 32 records).

- The Disk writes the same block to `X15` (or `X35` for the alternate set) at
  import and clears it on cleanup. LIVESAV erases it on Save and quit and
  clears `SESSION+217` if a Save fails.
- The Editor reads the copy in place of checking `X02` to `X04`. When the
  state does not vouch for the copy, or the header words disagree, E walks
  every row and writes a fresh copy.
- `pjPass` rebuilds the checkpoints on exact 128-row boundaries, so the copy
  keeps matching the packed directory after insertions.
- Find's table is at the end of bank 3 as uninitialised room that is not
  stored in `LIVEOV3.SVC`.
- LIVE.SVC refuses to start when the largest child has no room, before the
  Disk creates any working files. `MinPage` in `live.asm` says how much.
- `SESSION+217` holds the table state: `0` while rows or names change or
  when a change of them has failed, `1` when `SESSION+218..219` holds the
  sum of the tables belonging to the rows and `FFh` when the sum is right
  but a run may have changed the working files, so the next E walks every
  row. The Disk writes the sum with its first copy. A 0 never becomes FFh, for
  the old `X15` would then pass for the tables of rows it does not match.
- The Debugger checks memory first against the sum and reads `X15` (or
  `X35`) when memory has been overwritten by the Disk, LIVESAV or a guest
  run. Labels, Names and Find read values and states straight from the
  shared tables, and Find's pairs lie over `LinBuf+2`.
