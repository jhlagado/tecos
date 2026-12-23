; An integer variable read as a value,
; appended to the conversion module: it
; converts with I16F32 and publishes
; the f32 in its slot. RT_CTX, the
; console's context, is imported.

; The CALL is followed by the cell and
; the slot's value address. Convert the
; cell's word to the slot's f32, tag it
; a number and set evalTop past it, as
; I16F32 and PUBNUM did, leaving A zero
; and Z. Returns past the words. IX, IY
; and the alternates are kept. Other
; registers change.

I16PUB:
  pop hl         ; the inline words
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the cell
  inc hl
  ld c,(hl)
  inc hl
  ld b,(hl)      ; BC = the slot
  inc hl
  push hl        ; the return
  push bc        ; the slot
  ex de,hl       ; HL = the cell
  ld d,b
  ld e,c         ; DE = the slot
  call I16F32
  pop hl         ; the slot
  dec hl         ; its tag
  xor a
  ld (hl),a      ; a number
  ld de,5        ; tag and payload
  add hl,de      ; past the slot
  ld (RT_CTX+8),hl
  ret
