# Selective native numeric binding

Current integration: The reviewed binder now emits native compiler output through the preserved real-BDOS callback. See [native-numeric.md](native-numeric.md).
Isolated component sizes/results below retain their original qualification scope.

The unlinked compiler-private binder streams selected immutable native modules,
rebinding their internal absolute address words. It is not PRL, a COM relocation
loader, BASIC line-target fixups or a general compiler framework. The output
remains a fixed-address standalone COM. This proof selects only wide147 and
formatter769 bytes, then emits128 canonical zero bytes of runtime workspace.
Decimal, arithmetic and integer groups are omitted. These 1,044 bytes are a
module contribution, not a complete generated program or its resource budget.

The initial measured format used a 94-byte streamer and418 metadata bytes,
512 resident bytes. The reviewed packed format uses173 instruction bytes,
three private state bytes and140 metadata bytes,316 total:196 bytes (38.3%)
less. Native output is unchanged. Observed stack is16 bytes, including fixture
calls/callbacks; production file emission has additional stack requirements.
The retained baseline sources/evidence distinguish measurements from estimates.

NMSTREAM receives HL=immutable source, BC=length, IX=packed fixups and IY=an
owned little-endian class-delta directory. It preserves IX/IY/all alternates;
main registers and flags are scratch. NMZERO emits BC zero bytes, changing
AF/BC only. Zero counts emit no bytes and need no source/metadata/delta reads.
Both use NM_BYTE(A), which must preserve BC/DE/HL/IX/IY/all alternates; AF is
scratch. That callback owns sequential output and any I/O errors. The binder
owns no FCB, disk buffer, image buffer or publication protocol.

All source/metadata/delta/state spans are admitted, nonwrapping, below the
applicable memory ceiling and disjoint from the binder/live CPU stack. Source
modules are immutable; three private bytes NMNEXT/NMKIND exclude all inputs.
Calls are nonreentrant. The callback's owned output must exclude live inputs,
code and CPU stack. Source words and their rebound references must already fit
admitted source/target layouts. The binder performs modular16 arithmetic under
those preconditions; it does not validate arbitrary user-controlled metadata.

Records identify a word's low-byte offset and class. Words are sorted, disjoint
and wholly inside the source. A nonzero low-six-bit gap advances from the prior
word's start (initially zero); high two bits select class0..3. Byte00 terminates.
Byte40 escapes to an absolute u16 offset and u8 class;80/C0 are invalid escapes.
The directory admits at most128 classes so doubling the index fits one byte.
This bounds an internal metadata representation, not BASIC source capacity.
The escape handles offset0, long gaps and classes beyond3. There is no63-byte
source/module limit.

`numeric-binding-format.mjs` strictly admits records, rejects missing/trailing
terminators, unknown/truncated escapes, out-of-range or overlapping words and
unbound classes. Encoder/decoder round trips and malformed controls are host
metadata checks, not native compilation. The generated include is built-in
compiler data; generated programs do not read it or use a relocation loader.

`prepare-numeric-binding.mjs` uses pinned native TAS to vary each address class
independently. Only actual symbol-dependent word changes become metadata; a
numeric constant matching an address is not sufficient. Further native builds
at non-page, distant and lower placements verify the complete transformed byte
image and every export. Fifteen builds produce zero wide fixups and138 formatter
fixups (96work,18self,16wide,8quantity). The final include has1+139 bytes. Source
and payload hashes bind the manifest; decode must recover every admitted row.

`qualify-numeric-binding.mjs` builds a native emitter fixture twice, compares
its streamed results to independently native-assembled target modules and then
executes the emitted formatter. Three placements, two fatal-hook targets, two
resident poison/record-offset states and fourteen raw inputs give168 cases
(144 success/24 quantity faults). It verifies840 public binder returns,
168 empty source calls with zero data reads, owned code/source/metadata/delta/
state/stack read domains, output guards, canonical runtime workspace, unchanged
400-byte poisoned resident workspace, immutable resident code/metadata and
emitted formatter ABI/results. A512-byte synthetic stream exercises offset0,
gap63/64, offset510, all four classes and a word crossing a128-byte boundary.

Six native instruction mutations must fail: low, kind, empty, index, escape
and zero. They detect wrong output, register restoration, empty reads, dropped
escape high bytes and dirty-resident-state reads. Host admission checks include
seven valid boundaries, ten malformed decode cases and five malformed encoder
cases. Independent review reproduced metadata round trips/admission separately.
These controls do not close full compiler mutation acceptance.

The first packed fixture mistakenly requested256 rather than512 synthetic
bytes; the model rejected it. The observer also initially treated NMZERO's
loopback as a nested call; the entry observer was corrected. Review identified
and closed a real empty-input metadata read by moving admission before the
first decoder call. These retained failures do not represent passing evidence.

The callback in this component proof captures RAM and counts record crossings.
It does not qualify BDOS output. Emitted code runs in the fixture's machine,
with fixture fatal hooks; this is not fresh standalone BAZC compilation.
Production EMIT only promises main-register preservation across BDOS, so
NM_BYTE must save index/alternate registers around it. Real file flushes,
three-scan layout consistency, error timing, fresh COM execution and unchanged
non-numeric output remain integration gates. No delivered compiler size or
formal language acceptance changes from these component tests.
