errTrap:  DW    0
errLine   EQU   FaultNo

; Raise the error whose code follows the
; call. Without a trap it ends the run and
; the editor prints its text.
rtMsg:
  call ioReset
  ld hl,(RT_CTX)
  ld (FaultNo),hl
  pop hl
  ld a,(hl)
  ld (errCode),a
  ld hl,(errTrap)
  ld a,h
  or l
  jr nz,trapped
  ld a,(errCode)
  jp runLeave

; A file error, unless it came from the
; close at the end of the run.
runFile:
  ld a,(Running)
  dec a
  jp nz,runGone
  call rtMsg
          DB    52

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
