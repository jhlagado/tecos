ioReset:
  ld a,(Route)
  or a
  ret z
  ld a,(OldCol)
  ld (RT_COL),a
  xor a
  ld (Route),a
  ret

ioByte:
  ld a,(Route)
  cp 2
  jp nz,ioGet
  ld c,3
  jp ioCall
