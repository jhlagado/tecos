# Compiler output files

Compilation uses a new temporary file on the source drive. Existing files
remain intact after a failed build. The final COM name is assigned after the
last scan, source close and output close succeed. A final-name check precedes
the rename.

`MAKETEMP` copies the source drive into `OUTFCB`. It searches from
`BZ000000.$$$` upwards and closes each existing candidate before continuing.
Six decimal digits are incremented without wrapping. Namespace exhaustion
ends compilation with the capacity diagnostic. Success returns an open
`OUTFCB` with `OWNED=1` and `OUTOPEN=1`. BDOS calls may change all registers.

`PUBLISH` requires the final scan and source close to have succeeded. It
flushes any partial output record then checks the output close. It clears
`OUTOPEN` before further cleanup to prevent a second close. `NOFINAL` checks
that the COM name is still absent. A successful rename clears `OWNED` and
prints the success message. `FINISH` restores DMA and exits to Tecos with
status0. `PUBLISH` always ends compilation.

I/O failures enter `ERROR`. The primary diagnostic is printed before any
secondary close warnings. An owned temporary is retained and its name is
printed for recovery. Pre-existing temporary and final files are never deleted
to reuse their names. These rules apply to the files in `src/compiler/files.asm` and
its cleanup paths in `src/compiler/errors.asm`.
