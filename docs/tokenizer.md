# Transient native tokenizer

`src/compiler/lex.asm` crunches one validated, zero-ended source body in place. It is a
compiler component, not a runtime interpreter. The compiler calls it after
reading each canonical editor-normalized line in every source scan. Its
statement dispatcher consumes token bytes for PRINT, END, GOTO, GO TO and REM;
other language constructs still receive an explicit unsupported-slice refusal.

All76ASCII-source spellings from the historical80h..CBh vocabulary are matched
in token order, including operators/functions and embedded reserved words.
`?` becomes PRINT. Quoted text, REM tails and DATA fields retain their bytes;
unquoted DATA colon resumes keyword recognition. Unterminated quotes stop at
the physical line end. Other ordinary source folds ASCII case. Space/TAB bytes
remain in the transient representation so the grammar can apply the approved
whitespace profile. PI/tokenized PRG and PETSCII shifted abbreviations remain
outside the selected ASCII input profile.

`tools/keyword-table.mjs` renders the approved vocabulary as data. It neither
tokenizes BASIC nor compiles a program on the host. The native matcher preserves
source/destination bounds, never grows the body and uses one scratch byte. Its
buffer must be disjoint from code, immutable table, scratch and CPU stack; the
helper is nonreentrant. `src/compiler/upper.asm` shares the existing ASCII fold routine.
Extracting it from command.asm preserves the delivered compiler byte-for-byte.

Measured component costs are166instruction bytes,408vocabulary bytes and one
scratch byte. The9-byte shared fold routine already exists in the compiler;
integration removes the old matching routine and spelling constants. The
tokenizer integration milestone yielded5955logical/6016file bytes,471logical/384file bytes larger
than the prior compiler; generated HELLO remains391logical/512file bytes. Observed tokenizer CPUstack18bytes is a component result, not a whole
compiler bound. A255-byte all-z structural case takes4562820Z80T-states; record
that measured lookup price without inventing a compile-time ceiling.

Root tests compare190actual stored-line byte observations from the pinned
historical-derived reference, plus8explicit profile/structural cases. Independent
review adds275fresh historical observations and8profile cases. The reference
probe uses BASIC PEEK to read a sample stored line without executing it; it does
not use a host tokenization algorithm. Raw terminal bytes and the probe source
are retained alongside exact token bytes. This qualifies lexical byte facts,
not complete statement semantics, raw ROM identity or a native Baza language
acceptance case.

```sh
node tools/keyword-table.mjs
python tools/observe-tokenization.py PINNED_CBMBASIC REFERENCE.json
node tools/qualify-tokenizer.mjs TECOS_ROOT PACKET_OUTPUT REFERENCE.json REPORT.json
```

GOSUB continuation investigation makes raw regions significant: `GOSUB100REM:`
leaves text after REM uncrunched historically. Statement lowering must consume
the transient tokens, preserving that distinction, rather than recognize a new
keyword in those raw bytes. The integrated dispatcher consumes those tokens; the full parser remains work.
