; Completion-only cold fallback. Called
; only when both journals are absent.
; No source repair from a witness: exact
; fresh physical identity is required.

JWCOLD:
  xor a
  ld (JWCOPY),a
  ld (JWGOOD),a
  ld a,(JWORK)
  ld (JWFCB0),a
  ld (JWFCB1),a

.copy:
  call JWOPEN
  ld a,(JERR)
  or a
  ret nz
  ld a,(JWEXIST)
  or a
  jr z,.next
  call JWVALID
  ld a,(JERR)
  cp 7
  jr z,.badcopy
  or a
  ret nz
  call JWHEAD
  call RCPIN
  ld a,(JERR)
  or a
  ret nz
  ld a,(JWGOOD)
  or a
  jr z,.first
  ld a,(JWOUT)
  ld hl,JWTERM
  cp (hl)
  jp nz,JCONFL
  ld hl,JHEAD
  ld de,RCHEAD
  ld bc,512

.same:
  ld a,(de)
  cp (hl)
  jp nz,JCONFL
  inc hl
  inc de
  dec bc
  ld a,b
  or c
  jr nz,.same
  jr .next

.first:
  ld a,(JWOUT)
  ld (JWTERM),a
  ld hl,JHEAD
  ld de,RCHEAD
  ld bc,512
  ldir
  ld a,1
  ld (JWGOOD),a
  jr .next

.badcopy:
  xor a
  ld (JERR),a

.next:
  ld hl,JWCOPY
  inc (hl)
  ld a,(hl)
  cp 2
  jp nz,.copy
  ld a,(JWGOOD)
  or a
  jp z,JBAD
  ld hl,RCHEAD
  ld de,JHEAD
  ld bc,512
  ldir
  call RCLOAD
  ld a,(JERR)
  or a
  ret nz
  call IDSCAN
  ld a,(IDERR)
  or a
  jp nz,JIOERR
  ld hl,IDREC
  ld de,JHEAD+28
  call CMP32
  jp nz,JCONFL
  ld hl,IDLEN
  ld de,JHEAD+32
  call CMP32
  jp nz,JCONFL
  ld a,(JWTERM)
  cp 1
  ld de,JHEAD+40
  jr nz,.target
  ld de,JHEAD+44

.target:
  ld hl,IDCRC
  call CMP32
  jp nz,JCONFL
  ld a,(JWTERM)
  inc a
  ld (RCACTION),a
  ld a,1
  ld (RCWIT),a
  ret

JWHEAD:
  ld hl,JWOLD
  ld de,JHEAD
  ld bc,512
  ldir
  ld hl,JHMAGIC
  ld de,JHEAD
  ld bc,4
  ldir
  ld a,1
  ld (JHEAD+5),a
  ld hl,JHCRC
  ld de,JWCRC
  call COPY32
  ld hl,JHEAD+124
  call ZERO32
  ld hl,JHEAD+72
  jp ZERO32

JWGOOD:   DB    0
JWTERM:   DB    0
