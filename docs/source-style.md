# Assembly source style

CP/M assembly source uses compact layout for a 40-column display. Historical
source and results remain at their original inputs. The current source migration
and checker still need independent verification before a passing result is recorded.

## Comments

A routine header explains its purpose, inputs, results and changes in plain
English. Keep details beside the operation they explain. Delete a header that
adds no useful information rather than expanding it into a mechanical template.
Comment decisions, state, order and assumptions instead of restating opcodes.
Aim for a comment on nearly every code line, saying what it does in the
program's terms (Origo MD-16); a line with nothing to add beyond its
neighbour's may go without. A checker's floor is a minimum, never a reason
for filler.

Ordinary prose fits within 40 columns, including the semicolon and indentation.
Break at phrases that read sensibly alone. Margin blocks start with `;` in column 1
and have a blank line on both sides. File boundaries need no extra blank line.
A code label has its own blank line above, including after a routine header.

An inline comment starts with `;` at column 18. Leave at least two spaces after
the code and a space after the semicolon. Attached continuation comments start
at the same column. Move a note to preceding margin prose when the code leaves
too little room. Preserve its attachment and meaning.

Keep meaningful paragraphs, lists, tables, examples, notices and annotation bytes.
Human review checks the contract, clobbers and necessary deletions. Formatting
alone does not establish that a comment describes the code correctly.

## Code and declarations

CPU instructions have exactly two leading ASCII spaces and one space between
the mnemonic and operands. CPU mnemonics, registers and condition codes are
lowercase. A code label stands alone in column 1 with a blank line above.
TAB bytes and trailing spaces are prohibited. Each assembly/include file has
a maximum size of 24,576 bytes.

Same-line data declarations and EQU definitions have three fixed fields:

- The label or name starts at column 1.
- The uppercase directive starts at column 11.
- The operand starts at column 17.

A data colon belongs to the label field. EQU names have no colon. These columns
apply to DB/DW/DS, DEFB/DEFW/DEFS/DEFM and string directives ISTR/CSTR/PSTR.
Unlabelled data continuations retain their recorded layout. Declaration notes
use blank-separated margin blocks because a column 17 operand leaves too little
room for an inline comment. A long data label takes a separate line. A long EQU
name needs an exact named layout exception.

## Names

Names follow Origo MD-16. A name is never all capitals: TAS takes names in
any case, so case costs nothing and shows where the words are. A label, an
address of code or data, is camel case, a short lowercase prefix for its
module and then capitalised words (`selCopy`, `rmPresent`). A constant
(`EQU`) is Pascal case (`PageSize`). A routine's own branches use private
labels (`.loop`, `.done`). Spend the eight characters on words, and keep
names unique ignoring case. Directives stay uppercase.

New code follows this. Existing code moves when it is next reworked: a
case-only respelling must assemble to the same bytes and symbol map, and a
rename that changes letters is its own change, with its callers. Until then,
preserve existing identifier spelling in declarations and references. A label
can resemble an opcode or register; resolve its role before changing case. An
ambiguous role is INCOMPLETE.

Preserve literal contents, escapes, expressions and ordered code. A semicolon
inside a literal is data. The prime in `af'` belongs to the register token.
Machine-readable `;@` annotations retain their exact fields and case. Generated
byte-table layout retains its producer's separate qualification until that
producer is explicitly migrated.

## Exact exceptions

Current exception catalogs identify the path, line, text, hash, rule and reason.
A protected data or annotation row does not waive every layout rule. A width
exception applies only to that exact row. Changed, stale or unused exceptions
are errors. TAB, file size, filename and CPU rules have no general waiver.

Earlier P2 recut and P5 width/header/density schedules remain historical evidence
at their own inputs. The current catalogs bind the newly transformed product
source. Their records do not transfer old layout exemptions to new rows.
Catalog row hashes cover Latin1 text plus LF. Whole-file hashes also bind the
actual line endings and all other bytes.

## CP/M filenames

CP/M source payloads use lowercase 8.3 basenames: one to eight ASCII letters,
digits or underscores, a dot and a one-to-three-character lowercase extension.
This includes source INCLUDE targets, associated INCBIN payloads and copied TED
dependencies. TED's sources are in `ted/src/`; TAS's are in jhlagado/tas.
The host project descriptor is `demo/project/thor.prj`. CP/M command
and FCB/map spelling remains uppercase, including `THOR.PRJ`.

Shortened names require an explicit old-to-new map and consistent live include,
build and media references. Check exact spelling and existence instead of relying
on a case-insensitive host lookup. Check collisions after casefolding within each
CP/M source namespace. A disk combining namespaces needs a combined check.
Preserve original upstream and frozen evidence. Identify renamed or formatted
copies as derived sources.

Modern host metadata, documentation and immutable evidence retain their own
paths. New checker and preview helper filenames also use short lowercase names.

## Checking

`tools/source-check.mjs` remains the legacy checker for tabs, columns 9/17/33,
80 columns and its original comment heuristics. It does not enforce these rules.
Its old results retain their original scope.

`tools/fmtcheck.mjs` checks static text, fixed declaration fields, exact protected
rows, filenames and declared include links. Its manifests in `tools/fmtdata/`
resolve relative to the clone. `source.dat` covers the complete product source.
`tas.dat` and `ted.dat` cover the respective self-contained build inputs.
Missing generated TDB inputs remain errors until their reviewed build supplies
them. They are not replaced with placeholders.

The checker imports only Node builtins. Its source and finite controls need
independent review and separately allocated verification. A static result does
not establish comment quality, full symbol/token preservation, native bytes,
reserved addresses or regenerated debugger coordinates. Those require their
separate reviews and qualifications.
