# Assembly source style

TAS's sources are written in one house style, the one a source read back
from its TBG takes: [tbg4.md](tbg4.md#the-house-style) gives its rules. There is
no other layout, and no exception: a source in the house style is the same
source when it goes through the TBG and back.

`node tools/house.mjs FILE ...` checks files against it, and the build checks
`tas/src/` first. Beyond the house style it checks:

- Each file holds at most 24,576 bytes, so that TED can edit it.
- A comment line ends by column 40, for the 40-column display. Code may run
  past it where a string needs the room.

## Comments

A routine header explains its purpose, inputs, results and changes in plain
English. Keep details beside the operation they explain. Delete a header that
adds no useful information rather than expanding it into a mechanical template.
Comment decisions, state, order and assumptions instead of restating opcodes.

Break prose at phrases that read sensibly alone. A comment block at column 0
has a blank line on either side; a code label has a blank line above it.
Where code leaves too little room for a trailing comment, put the note in the
prose above.

## Names

Keep each name's spelling, including small letters and private names. A
label can resemble an opcode or register; resolve its role before renaming it.

## CP/M filenames

Source files use lowercase 8.3 names: one to eight letters, digits or
underscores, a dot and an extension of one to three. CP/M command and FCB
spelling remains in capitals. TAS's sources are in `tas/src/`.

## Messages

The error and status texts in `msg.asm` are coded with a dictionary of 32
repeated strings. Each message keeps its plain text in quotes in the comment
above its `DB` line. Edit that text, then run `node tools/msgs.mjs`, which
rewrites the dictionary and every `DB` line to match. The build runs
`node tools/msgs.mjs --check` and stops if `msg.asm` is stale.
