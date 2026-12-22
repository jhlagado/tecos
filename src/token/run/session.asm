; Poll once per 16 line entries or
; frame returns. Use the same check
; in WAIT every 256 unsuccessful reads.
; The two matrix rows are active low.
; Looking directly leaves GET and
; INKEY$ in charge of the keyboard.

BrCount:  DB    16
KeyCount: DB    0
KeyBuf:   DS    8
BreakMsg: DB    13,10,"Break in "
BreakLen  EQU   $-BreakMsg

brCheck:
  ld a,16
  ld (BrCount),a
  ld a,(Console)
  or a
  jr z,brSerial
  ld a,$FE       ; row 0, Ctrl
  in a,($FE)
  bit 1,a
  ret nz
  ld a,$EF       ; row 4, C
  in a,($FE)
  bit 6,a
  ret nz
  jr brStop
brSerial:
  push hl
  push bc
  push de
  call rawPoll
  cp 3
  jr z,brStop
  or a
  jr z,brBack
  ld b,a
  ld a,(KeyCount)
  cp 8           ; keep oldest keys
  jr nc,brBack
  ld e,a
  ld d,0
  inc a
  ld (KeyCount),a
  ld hl,KeyBuf
  add hl,de
  ld (hl),b
brBack:
  pop de
  pop bc
  pop hl
  ret

; Break bypasses ON ERROR. Release
; the display before printing and
; use the fault exit to roll back I/O.

brStop:
  ld sp,BzStkTop
  ld a,(RT_COL+1)
  or a
  call nz,RGFREE
  ld hl,(RT_CTX)
  ld (FaultNo),hl
  ld hl,BreakMsg
  ld b,BreakLen
  jp erFull

; Start the linked program with a clear
; context and no error trap. The last
; four bytes of the context keep RND's
; state.

runStart:
  ld sp,BzStkTop
  ld hl,Clear    ; without its $
  ld b,7
  call RT_PRINT
  ld hl,RT_CTX
  ld b,24
  call edZero
  ld (RT_COL),a
  ld (RT_COL+1),a
  ld hl,errTrap
  ld (hl),a
  inc hl
  ld (hl),a
  ld hl,FaultNo
  ld b,3
  call edZero
  inc a
  ld (Running),a
  ld hl,16       ; and KeyCount
  ld (BrCount),hl
  jp runProg

; Leave the program. RT_FAIL has a fault
; to show and drops a file being
; written. RT_EXIT keeps it.

RT_FAIL:
  ld sp,BzStkTop
  call ioAbort
  ld hl,edFault
  jr runLeave
RT_EXIT:
  ld hl,edDone
runLeave:
  ld sp,BzStkTop
  push hl
  ld a,(RT_COL+1)
  or a
  call nz,RGFREE
  call RT_RSW
  xor a
  ld (Running),a
  ld (Serial),a
  ret
