; Poll once per 16 line entries or
; frame returns. Use the same check
; in WAIT every 256 unsuccessful reads.
; The two matrix rows are active low.
; Looking directly leaves GET and
; INKEY$ in charge of the keyboard.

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

; Break bypasses ON ERROR.

brStop:
  ld hl,(RT_CTX)
  ld (FaultNo),hl
  ld a,Broken
  jr runLeave

; Start the linked program. The editor has
; set the variables, so only what cannot
; be done before the load is left: the
; screen, the restart vectors, as a
; compiled program's START claims them,
; and the cells, which are zeroed.

runStart:
  ld sp,BzStkTop
  call clrScr
  call RT_RSW
runProg:
  ld hl,(VarBase)
  ld bc,(CellLen)
  ld d,h
  ld e,l
  inc de
  ld (hl),0
  ldir
  call dtReset   ; READ from the start
  ld hl,(Win)    ; the first line
  jp runLine

; Leave the program with the code of its
; end in A. Give back a claimed display.
; Drop a file being written, or keep it
; if the program ran off its end or met
; END. An error from its close takes the
; place of the code.

RT_EXIT:
  ld a,RanOff
runLeave:
  ld sp,BzStkTop
  push af
  ld a,(RT_COL+1)
  or a
  jr z,runKept
  ld c,0         ; INFO
  call $BF40
  bit 4,b        ; the display claimed?
  jr z,runKept
  ld b,0         ; give it back
  ld c,3         ; VIDEO
  call $BF40
  xor a          ; the screen is clear
  ld (RT_COL),a
runKept:
  ld hl,Running
  inc (hl)       ; see ioError
  pop af
  push af
  cp RanOff
  call nz,ioAbort
  ld a,BadClose
  ld (errCode),a
  call ioFinish
  pop af
  ld (errCode),a
runGone:
  call RT_RSW
  xor a
  ld (Running),a
  jp goEdit
