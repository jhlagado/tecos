# Assembly source style

## Names

Names lead this guide. Their source of truth is Origo's
`bindings/z80-cpm/assembly-style.md`, Names (MD-16, as refined at Origo
`7ad0035`); this is TED's summary of it. A name's case shows what kind of
thing it names, and its words show what it is.

| Kind of name | Case | Examples |
| --- | --- | --- |
| Code: a routine, an entry, a shared tail | camel case, lowercase for one word | `seek`, `selCopy`, `rmPresent` |
| A branch inside a routine | private, lowercase | `.loop`, `.next`, `.done` |
| Data: a variable, table, buffer or string | Pascal case | `SelAnchor`, `HelpPage` |
| A constant defined by `EQU` | capitals, `_` between words | `PAGE_SIZE`, `PD_MAX`, `CR` |

- The first letter tells the kind: lowercase is code, a capital is data, and
  all capitals is a constant. TED places its workspace variables by `EQU`;
  they are data, so Pascal case.
- A code label shared across a module starts with the module's short
  lowercase prefix. Spend the eight characters on whole short words, and
  where letters must go, shorten the later words first.
- Where eight characters can't hold a constant's underscores, drop them and
  keep the capitals.
- Names are unique ignoring case, since TAS takes them in any case.
- Published names, those TEC-OS publishes in `abi.inc`, keep their letters.
- Directives stay uppercase.

New and changed code follows Names now. The sweep of the existing sources
is open work until every file is done (`docs/open.md`). A case-only
respelling must assemble to the same bytes and symbol map; a rename that
changes letters is its own change, with its callers, tests and documents.
`tools/fmtnames.mjs` holds every source listed as swept in
`tools/fmtdata/names.json` to Names, and the build runs it. Until a file is
swept, preserve its identifier spelling. A label can resemble an opcode or
register; resolve its role before changing case. An ambiguous role is
INCOMPLETE.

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

An inline comment starts with `;` at column 18. Where the code runs past column
15, so two spaces before 18 can't be had, it starts at column 21 instead, and
code past column 18 takes no inline comment (Origo MD-19). Leave at least two
spaces after the code and a space after the semicolon. Attached continuation comments start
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
