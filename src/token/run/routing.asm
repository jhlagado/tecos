  ld a,(Serial)
  cp b
  jr z,ioSer
  ld a,(DiskChan)
  cp b
  jp nz,ioError
  ld a,(Writing)
  cp c
  jp nz,ioError
  ld a,1
  jr ioRoute
ioSer:
  ld a,2
ioRoute:
  ld (Route),a
  ld a,(RT_COL)
  ld (OldCol),a
  ret
