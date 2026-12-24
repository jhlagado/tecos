; OPEN, CLOSE and the statements with a
; channel. Their runtime is two modules
; of BASEC.RTL: RL_CH, and RL_CI for a
; program that has INPUT or GET too.

; Select the file module, with channel A
; compiled. Main registers change.

fcUse:
  call setGo
  ld (MODCH),a
  jp outArg      ; channel in A

; Copy the file modules a program needs.
; They follow the transfer module, so
; RTDELTA is the delta of them all. Main
; and index registers change.

fcMods:
  ld a,(MODCH)
  or a
  ret z
  ld hl,RL_CH
  call fcMod
  ld a,(MODIN)
  or a           ; INPUT or GET?
  ret z
  ld hl,RL_CI
fcMod:
  call libGet
  ret c          ; pass 1 has counted
  jp rtCopy

; Change the module that libLoad has at
; Send to call the file modules, before
; it is relocated. DE is past its last
; byte, which is the count of changes. A
; change is a value and then an offset,
; both words, and the first is the last
; in memory. Bit 15 of an offset adds
; RTDELTA to the value. Main registers
; change.

fcPatch:
  ex de,hl
  dec hl
  ld a,(hl)
  or a           ; nothing to change?
  ret z
  ld b,a
fcNext:
  push bc
  dec hl
  ld d,(hl)
  dec hl
  ld e,(hl)      ; DE = the offset
  dec hl
  ld b,(hl)
  dec hl
  ld c,(hl)      ; BC = the value
  push hl
  bit 7,d
  jr z,fcPut
  res 7,d
  ld hl,(RTDELTA)
  add hl,bc
  ld b,h
  ld c,l
fcPut:
  ld hl,(Send)
  add hl,de
  ld (hl),c
  inc hl
  ld (hl),b
  pop hl
  pop bc
  djnz fcNext
  ret

fcCall:
  ld a,$CD
  jp emitRt
fcClose:
  call fcUse
  ld de,FchClose
  call fcCall
  jp nextStmt
fcOpen:
  call fcUse
  ld de,FchOpen
  call fcCall
  call expect
  DB ','
  call fcString
  rst $20
  cp ','
  jr z,fcDisk
  ld de,FchTty
  jr fcLast
fcDisk:
  ld de,FchFile
  call fcCall
  call xpEmpty
  inc hl
  call fcString
  ld de,FchMode
fcLast:
  call fcCall
  call xpEmpty
  jp nextStmt

; Compile a general string expression
; to slot zero and pass its payload.

fcString:
  rst $20
  ld (XPSOURCE),hl
  ld a,7
  ld (PCTX),a
  call pRec
  call pTyOk
  jp nz,typErr
  push hl
  call f32Emit
  xor a
  call fTAddr
  call ldHlw
  pop hl
  ret

fcGet:
  rst $20
  cp '#'
  jp nz,tryGet
  inc hl
  call fcRead
  jp tryGet
fcInput:
  call fcRead
  rst $20
  cp 34          ; no file prompt
  jp z,synErr
  jp tryInput
fcRead:
  call fcUse
  ld de,FchInput
  jr fcRoute
fcPrint:
  call fcUse
  ld de,FchWrite
  call fcRoute
  jp print
fcRoute:
  call fcCall
  ld a,1
  ld (FcActive),a
  call expect
  DB ','
  ret
fcEnd:
  ld a,(FcActive)
  or a
  ret z
  xor a
  ld (FcActive),a
  ld de,FioReset
  jp fcCall
