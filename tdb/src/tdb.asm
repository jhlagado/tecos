; TDB: a debugger for TEC-OS programs,
; from the CCP: TDB NAME [tail].
;
; This is the body, assembled at 0200h
; and moved by the loader to the top of
; the TPA below the BDOS, under its
; debug arena. docs/tdb.md describes it.

; The origin, which tools/build-tdb.mjs
; writes: 0200h; 0300h for the bitmap;
; the loader's base, to check
; the relocation.

%INCLUDE "bodyorg.asm"
%INCLUDE "main.asm"
%INCLUDE "con.asm"
%INCLUDE "expr.asm"
%INCLUDE "run.asm"
%INCLUDE "cmds.asm"
%INCLUDE "file.asm"
%INCLUDE "syms.asm"
%INCLUDE "list.asm"
%INCLUDE "oper.asm"
%INCLUDE "decode.asm"
%INCLUDE "succ.asm"
%INCLUDE "data.asm"
