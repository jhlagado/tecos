; KEY in a compiled program. The names
; and the reading of the matrix are the
; interpreter's own source.

; HL is a string's slot. The slot gets
; -1 or 0 as an f32.

kyText:
  push hl        ; the result's place
  ex de,hl
%include "KEYTEXT.ASM"

; HL is a slot with a byte in it.

kyNum:
  push hl        ; the result's place
  ld a,(hl)
%include "KEYBIT.ASM"

; The first KEY asks Tecos what the
; console is. Service 0 gives H = 0 on
; a serial console, which has no keys.

  ld a,(Console)
  inc a          ; FF: not asked yet
  jr nz,kyKnown
  push bc
  ld c,a
  call $BF40
  ld a,h
  ld (Console),a
  pop bc
kyKnown:
  ld a,(Console)
  or a
  jr z,kyPut     ; serial: none
  ld a,c
kyPut:
  pop hl
  ld c,a
  xor a
  ld (hl),a      ; -1 is 00 00 80 BF
  inc hl
  ld (hl),a
  inc hl
  ld a,c
  and $80
  ld (hl),a
  inc hl
  ld a,c
  and $BF
  ld (hl),a
  ret

ywText:
  ex de,hl
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ret

%include "UPPER.ASM"

Console:  DB    $FF
