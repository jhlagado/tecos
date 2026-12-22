ioLine:
  ld hl,INBUF+2
  ld b,0
ioGather:
  push hl
  push bc
  call ioByte
  pop bc
  pop hl
  cp 26
  jr nz,ioCheck
  inc b
  dec b
  jr z,ioError
  jr ioGotLn
ioCheck:
  cp 10
  jr nz,ioCR
  ld a,b
  or a
  jr z,ioGather
  jr ioGotLn
ioCR:
  cp 13
  jr z,ioGotLn
  ld c,a
  ld a,b
  cp 80
  jr nc,ioError
  ld (hl),c
  inc hl
  inc b
  jr ioGather
ioGotLn:
  ld a,b
  ld (INBUF+1),a
  jp inBuffer
