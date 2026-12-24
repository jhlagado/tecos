; Parse [drive:]name[.ext] at HL, B
; bytes. Reject patterns and the two
; reserved transaction extensions.

ioName:
  push hl
  push bc
  ld hl,(FcbAt)
  ld (hl),0
  ld b,11
ioPad:
  inc hl
  ld (hl),32
  djnz ioPad
  pop bc
  pop hl
  ld de,(FcbAt)
  ld a,b
  or a
  jr z,ioBadNm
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
  jr nc,ioBadNm
  inc a
  ld (de),a
  inc hl
  inc hl
  dec b
  dec b
  jr z,ioBadNm
ioBase:
  inc de
  ld c,8
  call ioPart
  ret z
  inc hl
  dec b
  jr z,ioBadNm
  ld de,(ExtAt)
  ld c,3
  call ioPart
  jr nz,ioBadNm
  ld hl,(ExtAt)
  ld a,(hl)
  cp '~'
  ret nz
ioBadNm:
  jp ioError

; Copy a name of up to C characters from
; HL to DE. Z at the end of the B bytes,
; NZ at a full stop.
ioPart:
  ld a,(hl)
  cp '.'
  jr z,ioBadNm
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
  jr c,ioBadNm
  cp '9'+1
  jr c,ioValid
  cp 'A'
  jr c,ioBadNm
  cp 'Z'+1
  jr nc,ioBadNm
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
