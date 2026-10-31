; TAS: a one-pass Z80 assembler for CP/M, for the language of Atom. The image
; is assembled into memory above the code, and goes to a work file through a
; sliding window if the arena fills; symbols and pending references come down
; from the top of the TPA; the output is written once, at the end, and renamed.
;
;	TAS NAME		NAME.ASM to NAME.COM and NAME.DBG
;	TAS NAME OUT.TYP	NAME.ASM to OUT.TYP and NAME.DBG
;
; A type of DRV makes a driver. Any type but COM and DRV is a flat image.

%INCLUDE "EQUS.ASM"
%INCLUDE "MAIN.ASM"
%INCLUDE "STMT.ASM"
%INCLUDE "DIRS.ASM"
%INCLUDE "ENCODE.ASM"
%INCLUDE "FITS.ASM"
%INCLUDE "OPERAND.ASM"
%INCLUDE "EXPR.ASM"
%INCLUDE "ARITH.ASM"
%INCLUDE "LEX.ASM"
%INCLUDE "SYM.ASM"
%INCLUDE "SRC.ASM"
%INCLUDE "OUT.ASM"
%INCLUDE "ERR.ASM"
%INCLUDE "STUBS.ASM"
%INCLUDE "COND.ASM"
%INCLUDE "MSG.ASM"
%INCLUDE "WIN.ASM"
%INCLUDE "TABLE.ASM"
%INCLUDE "DATA.ASM"
