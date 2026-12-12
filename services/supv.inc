; SUPV version 1 prefix. Three callable
; words: begin, load, pop. HL points at
; caller-owned writable SUP_SIZE bytes.
; Initialise SUP_LIM to the protected
; exclusive end, including this context.
; LOAD also takes DE -> a 36-byte FCB.

SUP_INIT  EQU   0
SUP_LOAD  EQU   2
SUP_POP   EQU   4
SUP_LIM   EQU   0
SUP_ROOT  EQU   2
SUP_TOP   EQU   4
SUP_GEN   EQU   6
SUP_VEC   EQU   7
SUP_SIZE  EQU   55

; Optional version 2 demo session.
; Two complete caller-owned FCBs follow
; the shared visit counter.

SUP_RUN   EQU   6
VISITS    EQU   SUP_SIZE
FIRST     EQU   VISITS+1
SECOND    EQU   FIRST+36
RUNSIZE   EQU   SECOND+36
