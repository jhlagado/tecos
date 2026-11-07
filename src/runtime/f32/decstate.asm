; Exact decimal kernel workspace map.
; Caller supplies400 owned bytes at
; DWORK, disjoint from input/output,
; executable code and live CPU stack.
; Buffers are little-endian1024-bit.
; State fields change meaning by phase.

DNUM      EQU   DWORK
DDEN      EQU   DWORK+128
DTMP      EQU   DWORK+256
DQUOT     EQU   DWORK+384
DPOWER    EQU   DWORK+388
DSIGN     EQU   DWORK+390
DINPUT    EQU   DWORK+391
DRESULT   EQU   DWORK+393
DFRACT    EQU   DWORK+395
DSIGS     EQU   DWORK+396
DREM      EQU   DWORK+397
DOPT      EQU   DWORK+398
DSTEP     EQU   DWORK+399
