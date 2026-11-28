# Format manifest helpers

TED's format check (`tools/fmtcheck.mjs`) holds each source to exact rows in
`tools/fmtdata/ted.dat` and `source.dat`: file hashes, protected rows and width
exceptions, keyed by line. After a source edit these bring the manifests back
in step. Run them from the repository root.

- `repin.py MANIFEST FILE...` re-hashes the files and moves their protected
  rows and exceptions to the lines where their text now is; it prints the rows
  it could not place.
- `addrows.py MANIFEST tools/fmtcheck.mjs` adds a protected row for each
  `protected-row` fault the check still reports, with the file's usual reason.
- `addwidth.py MANIFEST` adds a width exception for each `;@ROUTINE`
  annotation past column 40.
- `fixbuild.py [FILE...]` re-pins both manifests for the files, builds, and
  turns each out-of-range `jr` into `jp` until TED assembles, re-pinning after
  each change; it prints any other fault or error.

They only bring the record in step with a reviewed edit. They do not decide
that an edit is right: read the faults they print, and the diff.
