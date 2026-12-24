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

; Copy the module for Ctrl-C and the
; file modules a program needs. They
; follow the transfer module, so RTDELTA
; is the delta of them all. Main and
; index registers change.

fcMods:
  ld hl,RL_BK
  call fcMod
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

; A program with the transfer module
; looks for Ctrl-C as each line starts:
; change the word of RST 1's JP in the
; console's bytes at HL. Main registers
; change.

bkHook:
  ld a,(MODGO)
  or a
  ret z
  ld de,RSTWORD
  add hl,de
  ld de,BkLine
  ld (hl),e
  inc hl
  ld (hl),d
  ret

; A line that is already compiled is the
; target of a jump, so this may be a
; loop, and Ctrl-C needs the transfer
; module. Pass 1 decides. A changes, and
; carry stays clear.

bkLoop:
  ld a,(PASS)
  dec a
  jp z,setGo
  ret

; The end of WAIT, with flip in A and
; the mask and port on the stack: LD
; D,A, POP AF, LD E,A and POP BC, then
; CALL bkWait.

bkWaits:
  rst $18
  DB 5,$57,$F1,$5F,$C1,$CD
  call setGo
  ld de,BkWait
  call rtWord
  jp nextStmt
