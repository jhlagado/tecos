; Select the channel variants before
; linking. The directory rows are six
; bytes, with bit 15 on an in-memory
; template and absolute fixup pointers.

fcUse:
  call setGo
  push hl
  ld hl,FiCON
  ld de,RL_CON
  ld bc,12
  ldir
  ld hl,FiIN
  ld de,RL_IN
  ld c,12
  ldir
  pop hl
  jp outArg      ; channel in A

; HL at fixup pointer, DE = tagged
; data address. Same result as libGet.

fcImage:
  res 7,d
  ld c,(hl)
  inc hl
  ld b,(hl)
  push bc
  pop ix
  inc hl
  ld c,(hl)
  inc hl
  ld b,(hl)
  ex de,hl
  ld a,(PASS)
  cp 2
  ret z          ; pass two, NC
  ld hl,(POS)
  add hl,bc
  jp c,capacity
  ld (POS),hl
  scf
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
FcActive: DB    0
