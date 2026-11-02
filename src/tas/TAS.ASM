; TAS: a one-pass Z80 assembler for CP/M, for the language of Atom. The image
; is assembled into memory above the code, and goes to a work file through a
; sliding window if the arena fills; symbols and pending references come down
; from the top of the TPA; the output is written once, at the end, and renamed.
;
;	TAS NAME		NAME.ASM to NAME.COM and NAME.DBG
;	TAS NAME OUT.TYP	NAME.ASM to OUT.TYP and NAME.DBG
;
; A type of SVC makes a driver. Any type but COM and SVC is a flat image.

%INCLUDE "EQUS.ASM"
%INCLUDE "DATA.ASM"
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
%INCLUDE "DRV.ASM"
%INCLUDE "DEBUG.ASM"
%INCLUDE "ERR.ASM"
%INCLUDE "COND.ASM"
%INCLUDE "MSG.ASM"
%INCLUDE "WIN.ASM"
%INCLUDE "TABLE.ASM"

; The workspace's addresses are known from the first line, so that this source
; costs no pending references for them. A negative size here is an error, which
; says the code has reached BSS0 and BSS0 must move up a page.
	DS	(BSS0-$)>>15
