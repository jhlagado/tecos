# Assembly source style

The rule for this repository's Z80 source.

## Comments

The aim is a source that can be read through. A reader should follow what a
routine does, and why, from the comments and the labels, without working out
each instruction. A comment says what the code means in the program's terms.

- **Every routine has a header:** what it does, what it takes, what it returns
  and what it changes, in plain English, in a block above its label.
- **About half of the code lines carry a comment.** Comment each step of the
  logic, not each instruction: a comment often covers the two or three lines
  after it. A file below 40 percent is too sparse. No more than four code lines
  in a row go without one.
- **Always comment** what the reader could not recover from the line itself:
  what a branch decides, what a flag means here, a magic number, a trick, an
  order that matters.
- **Never restate the instruction.** `INC HL ; Add one to HL` says nothing.
  Filler is worse than no comment: "Yes.", "In HL.", "Done.".
- **A comment that needs more room breaks at a phrase.** Each line reads
  sensibly alone. A continuation sits at the comment column, either on a line
  of its own or beside the code it describes. Two fragments that only make
  sense together are not a comment.

## Layout

- Tabs, never runs of spaces. The stops are every 8 columns, as the editor on
  the machine has them.
- Label at column 1, mnemonic at 9, operand at 17, comment at 33. Every comment
  beside code starts at column 33.
- A comment ends by column 80, which leaves 47 characters after the `;`.
- An operand has 15 characters at most, so that one tab reaches column 33.
  Shorten a name that does not fit. A `DB` of text is the exception: it takes
  no comment beside it.
- A label that does not leave the mnemonic at column 9 takes a line of its own.

## File size

A file is at most 24,576 bytes, a limit in bytes because the editor's text arena
on TEC-OS is what binds it: 34,208 bytes at the full TPA and 29,344 at the
smallest. File splits follow the code's own groupings.

## Checking

`node tools/source-check.mjs` covers what a machine can decide. Whether a comment
means anything is read, not checked.
