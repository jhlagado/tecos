ioAbortE:
  call ioAbort
  jp ioError

; Only delete the temporary file after
; this session successfully created it.
ioAbort:
  ld a,(Writing)
  or a
  ret z
  ld hl,0
  ld (Writing),hl ; and DiskChan
  ld hl,Temp

; Delete the file with the extension at
; HL.
ioErase:
  call ioTemp
  ld c,19
  jp ioFile
