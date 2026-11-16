# Next native emission increment: implementation under qualification

The qualified first increment remains unchanged. The next targets are small
shared native print helpers, not an interpreter or compressed BASIC listing.
The [binary scan](evidence/compact-emission/next-opportunities.json) checks the
qualified game and compiler identities before counting the actual call sites.
Reproduce it with `node tools/caverns-emission-opportunities.mjs` beside TEC-OS.

Caverns contains 194 eleven-byte literal-print setups, including 96 CR/LF
newlines. A CALL plus inline length/text can replace the eleven setup/jump
bytes with four. A seven-byte helper can use PRBYTES returning HL past its text and then JP (HL),
saving 1,351 logical bytes. Popping the inline address before calling PRBYTES
keeps the previous peak stack depth.
A dedicated newline call would save another three bytes at each of 96 sites;
a nine-byte helper would leave another 279-byte net saving. Combined estimate:
1,630 logical bytes, for a 36,618-byte image and 36,736-byte COM. These are
estimates to test by native assembly and execution, not achieved results.
The console core grows by 16 bytes in every compiled program, including those
that never print. A one-literal/one-newline program saves only one logical byte;
a no-print program grows by 16. Each helper adds a small execution cost which
will be measured separately from console I/O. Matching templates, fixups and
BAZA.RTL must be rebuilt together; consumers of old print patterns must update.

There are only four existing sixteen-byte numeric-print setups in this game;
that sharing opportunity is smaller than the literal/newline work. Integer
arithmetic and array setup need separate measurements. The previously quoted 528-byte integer DATA opportunity is unmeasured here;
it needs a reproducible inventory and must preserve READ-to-string spelling. The game prose and rules stay fixed.

The next validation must preserve empty literals, separators, 80-column wrapping,
newlines, strings containing code-like text, diagnostics, registers, return
continuations and exact allocation boundaries. Recalibrate only output-size
fixture padding; keep the same free-space, cache-write and speed gates.

The development scenario launcher should first be decoupled from banner size.
The qualified TEC-OS development launcher now appends its code before a relocated runtime footer, updates
the checked footer pointer/end, and patches a three-byte jump at the banner.
It would preserve public game code/data/scalar addresses and the CVB2 semantic
state while consuming extra memory only in the development executable. Its footer guards, memory checks, 480-command differential comparison and
fresh-browser restoration passed before the compiler work. Exact records live
in TEC-OS docs/evidence/caverns-appended-loader/. Do not
pad the production game or shrink its descriptions to make room for the loader.

Implement and qualify one bounded increment at a time, publish each completed
increment on main, and obey the owner's 30-minute remote-checkpoint policy.
