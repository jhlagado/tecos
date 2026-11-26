; The include order preserves
; the standalone COM layout. The loader
; runs only at the start, so it sits in
; the start-up overlay, before
; startplc.asm's end of the overlay.

; The document is kept on the card:
; pdoc.asm, after the workspace. The
; room it takes there.

PDSIZE    EQU   $0F00

; At most 400 pieces, and four 512-byte
; slots of the file.

PDMAX     EQU   400
PDPAGE    EQU   512
PDSLOTS   EQU   4

; The arena's fixed part: the pieces and
; the slots.

PDFIX     EQU   PDMAX*5+PDSLOTS*PDPAGE

%INCLUDE "abi.inc"
%INCLUDE "memory.asm"
%INCLUDE "prologue.asm"
%INCLUDE "bdos.asm"
%INCLUDE "command.asm"
%INCLUDE "buffer.asm"
%INCLUDE "navigate.asm"
%INCLUDE "layout.asm"
%INCLUDE "screen.asm"
%INCLUDE "terminal.asm"
%INCLUDE "save.asm"
%INCLUDE "search.asm"
%INCLUDE "replace.asm"
%INCLUDE "session.asm"
%INCLUDE "project.asm"
%INCLUDE "main.asm"
%INCLUDE "data.asm"
%INCLUDE "start.asm"
%INCLUDE "startprj.asm"
%INCLUDE "startses.asm"
%INCLUDE "startpro.asm"
%INCLUDE "load.asm"
%INCLUDE "startplc.asm"
