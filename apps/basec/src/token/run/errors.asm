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
fileErr:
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
; innermost first. HL is 0 on return.
; Main registers change.

RGFNUN:
  ld hl,(RT_CTX+22)
  ld a,h
  or l           ; no more calls?
  ret z
  call fnUndo
  jr RGFNUN
