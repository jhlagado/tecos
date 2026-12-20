ioAbortE:
  call ioAbort
  jr ioError

; Only delete the temporary file after
; this session successfully created it.
ioAbort:
  ld a,(Writing)
  or a
  ret z
  xor a
  ld (Writing),a
  ld (DiskChan),a
  call ioTarget
  ld hl,Temp
  call ioTemp
  ld c,19
  jp ioFile
