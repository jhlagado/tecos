# BASEC tests

`npm test` from apps/basec runs the programs in [programs.mjs](programs.mjs)
on Tecos with the files in [dist](../dist/), as a user would. Each program
runs in the BASE editor and again as a COM file that BASEC compiled. Both
must print the same thing. Build the Tecos media first.

To add a case, name the fault that no program here would catch. The whole
list has two minutes to run, so a slow case replaces another.

The JSON files and [baseline](baseline/) are inputs of the build.
