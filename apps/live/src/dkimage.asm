; Offset, field, 1 if fixed, then a name
; or the fixed address.

REFSZ     EQU   11
REFMAX    EQU   15

; A value. 1 if negative, 1 if too big,
; the number, the name.

VALSZ     EQU   13

nmHex:
  ld hl,AsDefN

hexNm:           ; Or the name at HL.
  ld b,8

.char:
  ld a,(hl)
  cp ' '
  ret z
  call hexVal
  jr c,.no
  inc hl
  djnz .char
  xor a
  ret

.no:
  or 1
  ret

asErr:
  ld sp,(AsSp)
  scf
  ret

hexVal:
  sub '0'
  ret c
  cp 10
  ccf
  ret nc
  sub 'A'-'0'
  ret c
  cp 6
  ccf
  ret c
  add a,10
  ret

nmChar:
  cp '0'
  ret c
  cp '9'+1
  ccf
  ret nc

nmStart:
  cp '_'
  ret z
  cp 'A'
  ret c
  cp 'Z'+1
  ccf
  ret
