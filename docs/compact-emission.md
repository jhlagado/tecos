# Compact native emission: source coordinates

The first implementation replaces each nine-byte source-coordinate prefix with
a seven-byte CALL and two inline words. This preserves native execution and the
full BASIC line and statement identifiers; it does not strip error locations,
change game source, or introduce an interpreter.

The source recorder reads the two words and adjusts the existing return address
past them. DE and BC receive the same coordinate values as the former caller
loads. HL, AF and flags, index registers and alternate registers survive. The
helper grows from 9 to 19 bytes; it uses no additional CPU stack space.

## Measured Caverns result

The baseline is compiler commit `70ba7db` and the qualified game whose SHA-256 is
`841e208da7603054ed3e86d9f52a58c7de87f0a7a4c29e5d1f41599971733ee0`.
Both builds compile the identical `programs/CAVBASIC.BAS` from TEC-OS audit
commit `eb546f9`. Native TAS assembles the compiler and runtime templates; the
compiler executes under the pinned TEC-OS harness.

| Measurement | Baseline | Compact source coordinates |
|---|---:|---:|
| Game COM records | 39,680 bytes | 38,272 bytes |
| Logical game image | 39,576 bytes | 38,248 bytes |
| Source-coordinate sites | 669 | 669 |
| Bytes per site | 9 | 7 |
| Shared recorder | 9 bytes | 19 bytes |

Logical saving: `669 * 2 - 10 = 1,328` bytes. CP/M record rounding makes the
on-disk reduction 1,408 bytes. A tiny program with fewer than six sites can grow
slightly in logical size because it does not amortise the extra helper bytes.

With the audited 42,496-byte TPA and 768-byte CPU stack reservation, the space
remaining for dynamic arrays, strings and control grows from 2,152 to 3,480 bytes.
These figures are available dynamic space, not unused memory after initialisation.

## Performance and strings

The old recorder prefix and helper cost 87 Z80 T-states. The compact prefix and
helper cost 157: 70 more per executed statement, before platform wait states.
This is an explicit size/speed trade-off.

A paired 16-command walk under the current TEC-OS emulator produced identical
output and used 35,699,876 cycles before and 33,378,301 afterward, a 6.5% reduction.
The string collector ran 31 times before and five afterward. Extra free memory
reduces collection pressure on this route, despite the slower individual stamp.
This is not a general execution-speed guarantee or a hardware measurement.

Strings use a length/address descriptor. Literal bytes stay in the executable;
computed strings occupy a downward-growing heap. On allocation failure the
collector scans scalar, array and expression descriptors, moves live strings
together and updates their descriptors. If the subsequent allocation still
fails, the program reports OUT OF MEMORY. The selected 920-byte string module
includes both string functions and collection; 920 is not the collector alone.

## Qualification

The separate TEC-OS candidate checkout passed the existing differential test:
480 commands in 36 scenarios, comparing output, all 24 object locations, all
persistent scalar fields and RNG state after each command, including a complete
full-score treasure-return route. Its scenario loader recognises the compact
prefix and external scenario files are rebound to the candidate binary hash.

The compiler regression includes a 126-statement physical line, source-recorder
register/flag checks, and the existing error-location/control-flow tests. The
127/128/129-record output fixtures retain those same boundaries with their
source lengths recalibrated for the two-byte reduction per PRINT statement.
The full native regression passed 712 cases (550 successful native compilations),
and the separate compatibility corpus passed all 49 qualified expectations.
The four-case exact-memory-boundary group and native HELLO artifact checks passed.
`npm test` also passed against freshly retained native proof artifacts.
[Qualification and retained evidence](evidence/compact-emission/qualification.json)
include compressed full native reports, paired game results and timing records.
Physical TEC-1G testing and public release deployment are not claimed.

## Next candidates

Caverns has 194 literal-print sites with eleven setup/jump bytes apiece. A shared
inline-literal helper could reduce those to four bytes, saving up to 1,358 bytes
before helper cost. This is measured opportunity, not implemented behaviour.
The development CAVLOAD overlay is currently 348 bytes inside a 374-byte banner;
further banner compaction must also preserve or reduce that loader footprint.

Other candidates are repeated operand/array setup and more direct native integer
comparisons. Existing integer fast paths must be extended, not bypassed. DATA
integer payloads could save 528 bytes in Caverns before new reader code, while
retaining numeric spelling for READ into strings. Text compression remains a
separate option with decoder, working-memory and speed costs to measure.
