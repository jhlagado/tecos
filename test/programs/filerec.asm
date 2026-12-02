; FILEREC.INC's modes and failures, in order; prints FILEREC OK, or
; FILEREC FAIL n at the first step that went wrong.

BDOS EQU 5

  ld e,'1'       ; another mode: A=1 with carry
  ld b,4
  call rec
  jr nc,fail
  cp 1
  jr nz,fail
  ld e,'2'       ; no file to read: A=2 with carry
  ld b,0
  call rec
  jr nc,fail
  cp 2
  jr nz,fail
  ld hl,Buf      ; Buf = i XOR A5h
  ld b,128
  xor a
fill:
  ld c,a
  xor $A5
  ld (hl),a
  ld a,c
  inc a
  inc hl
  djnz fill
  ld e,'3'       ; a checked write makes the file
  ld b,3
  call rec
  jr c,fail
  ld e,'4'       ; a checked read gives it back
  ld b,2
  ld hl,Buf2
  call recHL
  jr c,fail
  ld hl,Buf
  ld de,Buf2
  ld b,128
same:
  ld a,(de)
  cp (hl)
  jr nz,differ
  inc hl
  inc de
  djnz same
  ld hl,Buf2     ; spoil a byte, write it unchecked
  inc (hl)
  ld e,'6'
  ld b,1
  call recHL
  jr c,fail
  ld e,'7'       ; a checked read refuses it
  ld b,2
  ld hl,Buf2
  call recHL
  jr nc,fail
  cp 2
  jr nz,fail
  ld e,'8'       ; an unchecked read takes it
  ld b,0
  ld hl,Buf2
  call recHL
  jr c,fail
  ld de,Ok
  ld c,9
  jp BDOS

differ:
  ld e,'5'       ; the record read back differs
fail:
  ld a,e
  ld (Step),a
  ld de,Bad
  ld c,9
  jp BDOS

rec:
  ld hl,Buf
recHL:
  push de
  ld de,Name
  call FileRec
  pop de
  ret

Ok:   DB "FILEREC OK$"
Bad:  DB "FILEREC FAIL "
Step: DB "?$"
Name: DB 0,"FRTEST  REC"

%INCLUDE "../../programs/FILEREC.INC"

Buf:  DS 128
Buf2: DS 128
