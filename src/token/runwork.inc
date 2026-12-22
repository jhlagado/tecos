; The work areas of a running program, from
; the end of the interpreter part. They
; start with the record of its file and
; the variables of RUNVARS.ASM. What is
; written before use follows, and then the
; stack.

StkSize   EQU   768
StkRoom   EQU   192
Record    EQU   RunWork
FileFCB   EQU   RunIdle+233
Work      EQU   FileFCB+36
BzStack   EQU   Work+52
BzStkTop  EQU   BzStack+StkSize
; A bracket or a sign is taken only above
; this, with StkRoom bytes left below it.
ExFloor   EQU   BzStack+StkRoom

; Scratch is written before use. INPUT
; targets may evaluate maths functions,
; so their storage stays separate.

InPrm     EQU   Work+0
InList    EQU   Work+2
Incur     EQU   Work+4
INPROMP   EQU   Work+6
INRET     EQU   Work+8
INEXIT    EQU   Work+10
INSP      EQU   Work+12
INPTR     EQU   Work+14
INTEXT    EQU   Work+16
INDEST    EQU   Work+18
INPLEN    EQU   Work+20
INLEFT    EQU   Work+21
INLEN     EQU   Work+22
INKIND    EQU   Work+23
INTAKEN   EQU   Work+24
INKEY     EQU   Work+25
INRPEND   EQU   Work+26
MQ        EQU   Work+27
MREM      EQU   Work+33
MROOT     EQU   Work+37
MT        EQU   Work+40
MSQEX     EQU   Work+44
MN        EQU   Work+45
MFDST     EQU   Work+47
MSIGN     EQU   Work+49
MQSUM     EQU   Work+50
MPASS     EQU   Work+51
