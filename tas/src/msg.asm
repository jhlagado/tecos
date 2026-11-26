; The messages. msgOut prints number A,
; counting along the list.

; msgOut prints message A, from 1.

msgOut:
  ld b,a
  ld hl,Msgs

; msgFind passes B-1 messages at HL,
; then prints the next.

msgFind:
  dec b
  jr z,.show

.skip:
  bit 7,(hl)     ; Bit 7 marks each
                 ; message's last byte.
  inc hl
  jr z,.skip
  jr msgFind

.show:
  jp prText

; Messages follow the error numbers in
; err.asm. Bit 7 marks the last byte of
; each message.

Msgs:

; 1: erUse

  DB "usage: TAS INPUT.ASM [OUTPUT.TYP"
  DB ']'+$80

; 2: erBeg

  DB "expected a label, instruction or directiv",'e'+$80

; 3: erUnk

  DB "unknown instruction or directiv",'e'+$80

; 4: erLong

  DB "name too lon",'g'+$80

; 5: erNum

  DB "invalid numbe",'r'+$80

; 6: erStr

  DB "invalid string or characte",'r'+$80

; 7: erExpr

  DB "expected an expressio",'n'+$80

; 8: erRng

  DB "value out of rang",'e'+$80

; 9: erFwd

  DB "forward reference too comple",'x'+$80

; 10: erKnow

  DB "must be known her",'e'+$80

; 11: erDup

  DB "symbol already define",'d'+$80

; 12: erUnd

  DB "undefined symbo",'l'+$80

; 13: erPriv

  DB "private label not defined before this global labe",'l'+$80

; 14: erScop

  DB "private label before any global labe",'l'+$80

; 15: erFar

  DB "relative jump out of rang",'e'+$80

; 16: erText

  DB "unexpected tex",'t'+$80

; 17: erFull

  DB "out of memor",'y'+$80

; 18: erLine

  DB "line too lon",'g'+$80

; 19: erFile

  DB "cannot read fil",'e'+$80

; 20: erIncl

  DB "invalid %INCLUD",'E'+$80

; 21: erCyc

  DB "include cycl",'e'+$80

; 22: erInc2

  DB "includes too dee",'p'+$80

; 23: erDir

  DB "directive not supporte",'d'+$80

; 24: erDiv0

  DB "division by zer",'o'+$80

; 25: erDeep

  DB "expression too dee",'p'+$80

; 26: erDisk

  DB "disk write faile",'d'+$80

; 27: erRel

  DB "not relocatabl",'e'+$80

; 28: erBase

  DB "COM output selected. "
  DB "COM must start at 0100H",'.'+$80

; 29: erBack

  DB "ORG goes backwar",'d'+$80

; 30: erNeed

  DB "INIT and REMOVE require",'d'+$80

; 31: erForm

  DB "operands are not vali",'d'+$80

; 32: erCond

  DB "unbalanced %I",'F'+$80

; 33: an output or debug file
; marked read-only

  DB "read-onl",'y'+$80

; 34: a source read failed

  DB "source read faile",'d'+$80

; 35: a rename failed

  DB "rename faile",'d'+$80
