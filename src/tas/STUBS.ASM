; What later parts of the assembler will replace. Each name here is a place the
; statement loop, the symbols or the output hand work to one of those parts.

FULLNL	EQU	ERFULL		; An arena full at a line's start.
FULLAL	EQU	ERFULL		; A heap that reaches the image.
FULLFIL	EQU	ERFULL		; A DS or gap past the room left.
PENDH	EQU	PENDV		; A field's place stays as memory.
PATCHH	EQU	PATCH		; So it is patched there.
OUTHOOK	EQU	OUTPUT		; All the image is written at the end.
ERREXIT	EQU	0		; There is no work file to remove.
PCTOTH	EQU	ERDIR		; No %DEFINE or %IF yet.
EOFHOOK	EQU	FILEEND		; Nothing to check at a file's end.
GETLONG	EQU	ERLONG		; No name passes eight characters.
DRVFIN	EQU	ERDIR		; No driver output yet.

; MARKF has nothing to do outside a driver build.
MARKF:	RET
