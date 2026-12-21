; The display, included by tc.asm.
; Rows of 20 cells go to the LCD
; through TN_LCD and the cursor
; through the controller's ports.

; C rows of 20 bytes from HL to the
; display from row B. HL ends past
; them.

rowsOut:
  push bc
  ld c,TN_LCD
  call TEC_SVC   ; HL advances 20
  pop bc
  inc b
  dec c
  jr nz,rowsOut
  ret

; The cursor to row A, column E.

curAt:
  ld hl,RowAt
  add a,l
  ld l,a
  jr nc,.h
  inc h          ; HL: the row's

.h:
  ld a,(hl)
  add a,e
  jr lcdOp

; The cursor shown or hidden. Keep BC.

curShow:
  ld a,$0E       ; underline cursor
  jr lcdOp

curHide:
  ld a,$0C

; LCD command A, sent directly so the
; ROM's record of the modes stays.
; Keeps BC.

lcdOp:
  push bc
  ld b,a
  ld c,0         ; 256 polls at most

.wait:
  in a,(LCDCMD)
  rlca
  jr nc,.go      ; not busy
  dec c
  jr nz,.wait

.go:
  ld a,b
  out (LCDCMD),a
  pop bc
  ret

RowAt:    DB    $80,$C0,$94,$D4
