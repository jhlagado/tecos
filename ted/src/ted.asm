; The include order preserves
; the standalone COM layout. The loader
; runs only at the start, so it sits in
; the start-up overlay, before
; startplc.asm's end of the overlay.

PAGED     EQU   0

%INCLUDE "abi.inc"
%INCLUDE "memory.asm"
%INCLUDE "prologue.asm"
%INCLUDE "bdos.asm"
%INCLUDE "command.asm"
%INCLUDE "document.asm"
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
