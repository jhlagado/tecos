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
  jp PRTEXT

; Messages follow the error numbers in
; err.asm. Bit 7 marks the last byte of
; each message.

Msgs:

; 1: ERUSE

  DB "usage: TAS INPUT.ASM [OUTPUT.TYP"
  DB ']'+$80

; 2: ERBEG

  DB "expected a label, instruction or directiv",'e'+$80

; 3: ERUNK

  DB "unknown instruction or directiv",'e'+$80

; 4: ERLONG

  DB "name too lon",'g'+$80

; 5: ERNUM

  DB "invalid numbe",'r'+$80

; 6: ERSTR

  DB "invalid string or characte",'r'+$80

; 7: EREXPR

  DB "expected an expressio",'n'+$80

; 8: ERRNG

  DB "value out of rang",'e'+$80

; 9: ERFWD

  DB "forward reference too comple",'x'+$80

; 10: ERKNOW

  DB "must be known her",'e'+$80

; 11: ERDUP

  DB "symbol already define",'d'+$80

; 12: ERUND

  DB "undefined symbo",'l'+$80

; 13: ERPRIV

  DB "private label not defined before this global labe",'l'+$80

; 14: ERSCOP

  DB "private label before any global labe",'l'+$80

; 15: ERFAR

  DB "relative jump out of rang",'e'+$80

; 16: ERTEXT

  DB "unexpected tex",'t'+$80

; 17: ERFULL

  DB "out of memor",'y'+$80

; 18: ERLINE

  DB "line too lon",'g'+$80

; 19: ERFILE

  DB "cannot read fil",'e'+$80

; 20: ERINCL

  DB "invalid %INCLUD",'E'+$80

; 21: ERCYC

  DB "include cycl",'e'+$80

; 22: ERINC2

  DB "includes too dee",'p'+$80

; 23: ERDIR

  DB "directive not supporte",'d'+$80

; 24: ERDIV0

  DB "division by zer",'o'+$80

; 25: ERDEEP

  DB "expression too dee",'p'+$80

; 26: ERDISK

  DB "disk write faile",'d'+$80

; 27: ERREL

  DB "not relocatabl",'e'+$80

; 28: ERBASE

  DB "COM output selected. "
  DB "COM must start at 0100H",'.'+$80

; 29: ERBACK

  DB "ORG goes backwar",'d'+$80

; 30: ERNEED

  DB "INIT and REMOVE require",'d'+$80

; 31: ERFORM

  DB "operands are not vali",'d'+$80

; 32: ERCOND

  DB "unbalanced %I",'F'+$80

; 33: an output or debug file
; marked read-only

  DB "read-onl",'y'+$80

; 34: a source read failed

  DB "source read faile",'d'+$80

; 35: a rename failed

  DB "rename faile",'d'+$80
