; Formatter128-byte private workspace.
; Caller binds FWORK within the shared
; numeric workspace, excluding input,
; executable code and live CPU stack.
; Three32-byte exact integer buffers;
; state16 and text14 fit128 bytes.

FNUM      EQU   FWORK
FDEN      EQU   FWORK+32
FTMP      EQU   FWORK+64
FQUOT     EQU   FWORK+96
FDEC      EQU   FWORK+100
FSIGN     EQU   FWORK+101
FPTR      EQU   FWORK+102
FCOUNT    EQU   FWORK+104
FLEN      EQU   FWORK+105
FDIGLEN   EQU   FWORK+106
FTEMP     EQU   FWORK+107
FINPUT    EQU   FWORK+108
FTEXT     EQU   FWORK+112
