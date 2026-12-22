errTrap:  DW    0
DecBuf    EQU   FWORK
errLine   EQU   FaultNo

; Raise the error whose length, code and
; text follow the call.
rtMsg:
  call ioReset
  ld hl,(RT_CTX)
  ld (FaultNo),hl
  pop hl
  ld b,(hl)
  inc hl
  ld a,(hl)
  ld (errCode),a
  inc hl
  ex de,hl       ; DE = the text
  ld hl,(errTrap)
  ld a,h
  or l
  jr nz,trapped
  ld a,(RT_COL+1)
  or a
  call nz,RGFREE
  ld a,(RT_COL)
  or a
  jr z,erMsg
  push bc
  push de
  call RT_EOL
  pop de
  pop bc
erMsg:
  ex de,hl
  call RT_PRINT
  ld hl,ErrIn
  ld b,10
erFull:
  call RT_PRINT
  ld hl,(FaultNo)
  ld de,DecBuf
  call wDec
  ld b,c
  ld hl,DecBuf
  call RT_PRINT
  call RT_EOL
  jp RT_FAIL

RGFREE:
  push bc        ; the message length
  push de        ; and its address
  ld c,0         ; INFO
  call $BF40
  bit 4,b        ; the display claimed?
  jr z,RGFDONE
  ld b,0         ; give it back
  ld c,3         ; VIDEO
  call $BF40
  xor a          ; the screen is clear
  ld (RT_COL),a

RGFDONE:
  pop de
  pop bc
  ret

; Restore any active function arguments
; before resetting SP. FOR and GOSUB
; frames live in their own arena.

; Free every value.
noVals:
  ld hl,VStk
  ld (RT_CTX+8),hl
  ret

trapped:
  push hl
  call RGFNUN
  ld (errTrap),hl
  call noVals
  pop hl
  ld sp,BzStkTop
  jp runLine

; Undo each DEF FN call in progress,
; innermost first, along the chain of
; frames from context word 22. A frame
; holds the caller's frame, then the
; address of the function's running
; flag, which comes after its body's
; address. Clear the flag, and put back
; the parameter's value, which the body
; saved six and eight bytes below the
; frame. The body starts PUSH DE, LD
; HL,(param), so the parameter's
; address is its third and fourth
; bytes. Main registers change.

RGFNUN:
  ld hl,(RT_CTX+22)

RGFNLP:
  ld a,h
  or l           ; no more calls?
  jr z,RGFNEND
  push hl        ; the frame
  ld e,(hl)
  inc hl
  ld d,(hl)      ; the caller's frame
  inc hl
  push de
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = running flag
  xor a
  ld (de),a      ; not running
  ex de,hl
  dec hl
  ld d,(hl)
  dec hl
  ld e,(hl)      ; DE = the body
  ex de,hl
  inc hl
  inc hl         ; the parameter word
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the parameter
  pop bc         ; the caller's frame
  pop hl         ; the frame
  push bc
  ld bc,-6
  add hl,bc      ; the low word
  ldi
  ldi
  ld bc,-4
  add hl,bc      ; the high word
  ldi
  ldi
  pop hl         ; the caller's frame
  jr RGFNLP

; Every call is undone: the chain is
; empty.

RGFNEND:
  ld (RT_CTX+22),hl
  ret
