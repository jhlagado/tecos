%INCLUDE "session.inc"

; Optional version 2 demo session.
; Two complete caller-owned FCBs follow
; the shared visit counter.

SUP_RUN   EQU   6
FIRST     EQU   VISITS+1
SECOND    EQU   FIRST+36
RUNSIZE   EQU   SECOND+36
