# Compact literal and newline native emission

The qualified increment keeps native machine code and unchanged BASIC semantics. Its
seven-byte inline-print helper pops the address of an inline length byte,
loads that count, calls PRBYTES, then jumps through HL past the printed text.
PRBYTES already returns HL at that continuation, including for an empty string.
Popping the inline address before the call retains the previous peak stack
usage. A separate nine-byte helper prints the shared CR/LF pair.

The [original scan](evidence/compact-emission/next-opportunities.json) recorded
194 eleven-byte literal-print setups in the qualified Caverns baseline, of
which 96 printed CR/LF. Its twelve-byte generic helper estimate was conservative.
The implementation uses seven bytes and measures exactly the revised saving:

| Measurement | Baseline | Candidate |
|---|---:|---:|
| COM file | 38,272 | 36,736 |
| Logical image | 38,248 | 36,618 |
| Console core | 354 | 370 |
| Old literal-print setups | 194 | 0 |
| Inline literal calls | 0 | 98 |
| Shared newline calls | 0 | 96 |

Net logical saving: 1,630 bytes. Disk saving: 1,536 bytes after 128-byte record
rounding. The BASIC source, game prose, rules and DATA representation stay fixed.
The [native audit](evidence/print-helpers/caverns-prints.json) records identities
and counts. Reproduce it using `tools/print-helper-audit.mjs OLD.COM
OLD-BUILD.json NEW.COM NEW-BUILD.json OLD-CONSOLE.json`; the last argument
supplies canonical START/print coordinates absent from the older build report.
Unlike the original estimate's scan, it includes the final application bytes.

Every compiled program carries the 16-byte core increase, even without prints.
A program with one literal and one newline saves only one logical byte; a
no-print program grows by 16. In native HELLO, the image shrank from 423 to
422 bytes, the file stayed 512 bytes, measured stack minimum stayed identical,
and execution increased by 19 cycles. Character output dominates the cost.
The helpers preserve C, index and alternate registers; inline output leaves
HL at the continuation and B zero. Native observers check these contracts.

Templates, relocation tables and the matching BAZA.RTL identity were rebuilt
with native TAS. Consumers that inspect emitted print patterns must use the
new helper coordinates instead of assuming the old setup. The public COM
still runs without the compiler, runtime library or BASIC source present.

Qualification covers empty literals, separators, wrapping at 80 columns,
newlines, code-like text, diagnostics, continuation/stack/register contracts,
and exact allocation boundaries. Only size-dependent fixture padding changes;
free-space, cache-write and speed limits remain unchanged. Native qualification
passed 714 cases, including 552 successful native compilations, plus all 49
independent control/arithmetic expectations. Retained proof artifacts and host
checks passed. A comment-only follow-up rebuilt the identical compiler.
See the [qualification record](evidence/print-helpers/qualification.json) and
[full native report](evidence/print-helpers/native-all.json.gz). Physical board
testing and public release are separate from this compiler qualification.

The development checkpoint loader prerequisite is qualified separately in
TEC-OS main: it appends its code before a relocated runtime footer and patches
only a three-byte banner jump plus the footer pointer. Public game addresses
stay fixed; only the development executable pays for the loader. Footer guards,
memory checks, the 480-command comparison and fresh-browser restoration passed.
Records are in TEC-OS `docs/evidence/caverns-appended-loader/`. No production
padding or prose shortening was used to make space for a checkpoint loader.

Further opportunities remain separate. There are only four sixteen-byte
numeric-print setups in this game. Integer/array setup needs its own native
measurement. The previously quoted 528-byte integer DATA opportunity is
unmeasured here; a reproducible inventory and preservation of READ-to-string
spelling are prerequisites before adopting it.
