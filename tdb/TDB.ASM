; TDB: a debugger for TEC-OS programs,
; from the CCP: TDB NAME [tail].
;
; This is the body, assembled at 0200h
; and moved by the loader to the top of
; the TPA below the BDOS, under its
; debug arena. docs/tdb.md describes it.

; The origin, which tools/tdb-asm.sh
; writes: 0200h; 0300h for the bitmap;
; the loader's base, to check
; the relocation.

%INCLUDE "BODYORG.ASM"
%INCLUDE "MAIN.ASM"
%INCLUDE "CON.ASM"
%INCLUDE "EXPR.ASM"
%INCLUDE "RUN.ASM"
%INCLUDE "CMDS.ASM"
%INCLUDE "FILE.ASM"
%INCLUDE "SYMS.ASM"
%INCLUDE "LIST.ASM"
%INCLUDE "OPER.ASM"
%INCLUDE "DECODE.ASM"
%INCLUDE "SUCC.ASM"
%INCLUDE "DATA.ASM"
