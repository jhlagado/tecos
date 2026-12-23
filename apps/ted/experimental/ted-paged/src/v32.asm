; Isolated candidate arithmetic.
; Exact primitive body from PG2 spans.
; No change to the reference engine.

; u32 primitives. CMP32 compares rhs
; against lhs: C means lhs > rhs.
; COPY32: destination HL, source DE.

COPY32:
  ld b,4

.byte:
  ld a,(de)
  ld (hl),a
  inc hl
  inc de
  djnz .byte
  ret

ZERO32:
  ld b,4
  xor a

.byte:
  ld (hl),a
  inc hl
  djnz .byte
  ret

NONZERO:
  ld b,4
  xor a

.byte:
  or (hl)
  inc hl
  djnz .byte
  ret

ADD32:
  ld b,4
  or a

.byte:
  ld a,(de)
  adc a,(hl)
  ld (hl),a
  inc hl
  inc de
  djnz .byte
  ret

SUB32:
  ld b,4
  or a

.byte:
  ld a,(de)
  ld c,a
  ld a,(hl)
  sbc a,c
  ld (hl),a
  inc hl
  inc de
  djnz .byte
  ret

CMP32:
  push hl
  push de
  ld bc,3
  add hl,bc
  ex de,hl
  add hl,bc
  ex de,hl
  ld b,4

.byte:
  ld a,(de)
  cp (hl)
  jr nz,.done
  dec hl
  dec de
  djnz .byte

.done:
  pop de
  pop hl
  ret

