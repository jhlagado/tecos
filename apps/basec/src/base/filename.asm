; Parse [drive:]name[.ext] at HL, B
; bytes. Reject patterns and the two
; reserved transaction extensions.

ioName:
  push hl
  push bc
  ld hl,FileFCB
  ld (hl),0
  inc hl
  ld b,11
ioPad:
  ld (hl),32
  inc hl
  djnz ioPad
  pop bc
  pop hl
  ld a,b
  or a
  jp z,ioError
  cp 2
  jr c,ioBase
  inc hl
  ld a,(hl)
  dec hl
  cp ':'
  jr nz,ioBase
  ld a,(hl)
  call upper
  sub 'A'
  cp 16
  jp nc,ioError
  inc a
  ld (FileFCB),a
  inc hl
  inc hl
  dec b
  dec b
  jp z,ioError
ioBase:
  ld de,FileFCB+1
  ld c,8
  call ioPart
  ret z
  inc hl
  dec b
  jp z,ioError
  ld de,FileFCB+9
  ld c,3
  call ioPart
  jp nz,ioError
  ld a,(FileFCB+9)
  cp '~'
  jp z,ioError
  ret
ioPart:
  ld a,(hl)
  cp '.'
  jp z,ioError
ioLetter:
  ld a,(hl)
  cp '.'
  jr z,ioDot
  dec c
  jp m,ioError
  call upper
  cp '_'
  jr z,ioValid
  cp '-'
  jr z,ioValid
  cp '0'
  jp c,ioError
  cp '9'+1
  jr c,ioValid
  cp 'A'
  jp c,ioError
  cp 'Z'+1
  jp nc,ioError
ioValid:
  ld (de),a
  inc de
  inc hl
  djnz ioLetter
  xor a
  ret
ioDot:
  or a
  ret
