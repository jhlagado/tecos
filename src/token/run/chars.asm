ioChars:
  push bc
  push hl
  ld a,(Route)
  cp 2
  ld a,(hl)
  jr z,ioPunch
  call ioPut
  jr ioNext
ioPunch:
  ld e,a
  ld c,4
  call ioCall
ioNext:
  ld hl,RT_COL
  inc (hl)
  pop hl
  pop bc
  inc hl
  djnz ioChars
  ret
