; What later parts of the assembler will replace. Each name here is a place the
; statement loop, the symbols or the output hand work to one of those parts.

PCTOTH	EQU	ERDIR		; No %DEFINE or %IF yet.
EOFHOOK	EQU	FILEEND		; Nothing to check at a file's end.
GETLONG	EQU	ERLONG		; No name passes eight characters.
DRVFIN	EQU	ERDIR		; No driver output yet.

; MARKF has nothing to do outside a driver build.
MARKF:	RET
