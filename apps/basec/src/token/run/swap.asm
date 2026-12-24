; SWAP a,b, HL after its token. Each is
; a variable or an element, and the two
; must be of one kind.

xSwap:
  call target
  ld de,(Rdadr)
  push de
  ld a,(RdKind)
  push af
  ld a,(hl)
  cp ','
  jp nz,synErr
  inc hl
  call target
  pop bc         ; B = the first's kind
  ld a,(RdKind)
  cp b
  jp nz,typeErr
  call elSize    ; C = the size
  ld b,c
  pop de         ; the first
  push hl
  ld hl,(Rdadr)  ; the second
swNext:
  ld a,(de)
  ld c,(hl)
  ld (hl),a
  ld a,c
  ld (de),a
  inc hl
  inc de
  djnz swNext
  pop hl
  rst $28
