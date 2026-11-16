# Next native emission increment: proposed, not implemented

The qualified first increment remains unchanged. The next targets are small
shared native print helpers, not an interpreter or compressed BASIC listing.
The [binary scan](evidence/compact-emission/next-opportunities.json) checks the
qualified game and compiler identities before counting the actual call sites.
Reproduce it with `node tools/caverns-emission-opportunities.mjs` beside TEC-OS.

Caverns contains 194 eleven-byte literal-print setups, including 96 CR/LF
newlines. A CALL plus inline length/text can replace the eleven setup/jump
bytes with four. A twelve-byte shared helper would save 1,346 logical bytes.
A dedicated newline call would save another three bytes at each of 96 sites;
a nine-byte helper would leave another 279-byte net saving. Combined estimate:
1,625 logical bytes, for a 36,623-byte image and 36,736-byte COM. These are
estimates to test by native assembly and execution, not achieved results.

There are only four existing sixteen-byte numeric-print setups in this game;
that sharing opportunity is smaller than the literal/newline work. Integer
arithmetic and array setup need separate measurements. The integer DATA payload
opportunity remains 528 bytes before decoder costs and preserving READ-to-string
spelling. The game prose and rules stay fixed.

The next validation must preserve empty literals, separators, 80-column wrapping,
newlines, strings containing code-like text, diagnostics, registers, return
continuations and exact allocation boundaries. Recalibrate only output-size
fixture padding; keep the same free-space, cache-write and speed gates.

The development scenario launcher should first be decoupled from banner size.
A candidate design appends its code before a relocated runtime footer, updates
the checked footer pointer/end, and patches a three-byte jump at the banner.
It would preserve public game code/data/scalar addresses and the CVB2 semantic
state while consuming extra memory only in the development executable. This
needs footer/stack/memory guards and fresh-machine state comparisons. Do not
pad the production game or shrink its descriptions to make room for the loader.

Implement and qualify one bounded increment at a time, publish each completed
increment on main, and obey the owner's 30-minute remote-checkpoint policy.
