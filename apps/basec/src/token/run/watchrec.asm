; The records of ON CHANGE.
; Compiled programs use this file too,
; in WATCHRT.ASM.

; HL at a link: go to the link of the
; record that it names, or stay there
; with Z if there is none. DE changes.

wNext:
  ld e,(hl)
  inc hl
  ld d,(hl)
  dec hl
  ld a,d
  or e
  ret z
  ld hl,4
  add hl,de      ; past the header
  ret

; Compare B bytes at DE and HL. Z if
; they are the same.

wSame:
  ld a,(de)
  cp (hl)
  ret nz
  inc hl
  inc de
  djnz wSame
  ret

