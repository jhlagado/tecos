; Descriptor-boundary insert/delete.
; No split or parent removal yet.
; All accepted roots stay immutable.

VINSERT:
  ld a,1
  call VGUARD
  ld a,(VERR)
  or a
  ret nz
  call VSPECOK
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VROOT)
  ld a,h
  or l
  jp z,.empty
  ld a,1
  ld (VALLOWE),a
  call VSRUN
  ld a,(VERR)
  or a
  ret nz
  ld hl,VSPAN+5
  call NONZERO
  ld a,0
  jr z,.end
  ld hl,VREM
  call NONZERO
  jp nz,VRANGE
  ld a,1

.end:
  ld (VZSTART),a
  call VZCANON
  ld a,(VBUF+8)
  cp 12
  jp nc,VRANGE
  call VZSIZES
  ld hl,VNEWLEN
  ld de,VSPEC+5
  call ADD32
  ld a,(VZSTART)
  or a
  jr nz,.ready
  ld a,(VBUF+8)
  call VZEND
  ld (VPITEM),hl

.ready:
  call VBEGIN
  ld a,(VERR)
  or a
  ret nz
  ld a,(VBUF+8)
  call VZEND
  ld de,(VPITEM)
  push hl
  or a
  sbc hl,de
  ld b,h
  ld c,l
  pop hl
  ld a,b
  or c
  jr z,.copy
  dec hl
  ld d,h
  ld e,l
  push bc
  ld bc,9
  ex de,hl
  add hl,bc
  ex de,hl
  pop bc
  lddr

.copy:
  ld hl,VSPEC
  ld de,(VPITEM)
  ld bc,9
  ldir
  ld hl,VBUF+8
  inc (hl)
  jp VZWRITE

.empty:
  ld hl,VPOS
  call NONZERO
  jp nz,VRANGE
  xor a
  ld (VDEPTH),a
  ld hl,VTOTAL
  call ZERO32
  ld hl,VOLDLEN
  call ZERO32
  ld hl,VNEWLEN
  ld de,VSPEC+5
  call COPY32
  call VBEGIN
  ld a,(VERR)
  or a
  ret nz
  call VZERO
  ld a,2
  ld (VBUF),a
  ld a,1
  ld (VBUF+1),a
  ld (VBUF+8),a
  ld hl,VSPEC
  ld de,VBUF+12
  ld bc,9
  ldir
  jp VZWRITE

VDELETE:
  ld a,1
  call VGUARD
  ld a,(VERR)
  or a
  ret nz
  call VSEARCH
  ld a,(VERR)
  or a
  ret nz
  ld hl,VREM
  call NONZERO
  jp nz,VRANGE
  call VZCANON
  ld a,(VBUF+8)
  cp 1
  jr nz,.many
  ld a,(VDEPTH)
  or a
  jp nz,VRANGE
  ld hl,0
  ld (VROOT),hl
  ld (VRESULT),hl
  ld hl,VDOC
  jp ZERO32

.many:
  call VZSIZES
  ld hl,VNEWLEN
  ld de,VSPAN+5
  call SUB32
  call VBEGIN
  ld a,(VERR)
  or a
  ret nz
  ld a,(VBUF+8)
  call VZEND
  ld de,(VPITEM)
  or a
  sbc hl,de
  ld bc,9
  or a
  sbc hl,bc
  ld b,h
  ld c,l
  ld hl,9
  add hl,de
  ld a,b
  or c
  jr z,.clear
  ldir

.clear:
  ex de,hl
  ld b,9
  xor a

.zero:
  ld (hl),a
  inc hl
  djnz .zero
  ld hl,VBUF+8
  dec (hl)
  jp VZWRITE

; Canonicalize legacy singleton in RAM.
; Preserve its selected descriptor.

VZCANON:
  ld a,(VBUF)
  cp 2
  ret z
  ld a,(VBUF+8)
  ld (VPREF),a
  ld hl,VPREF+1
  ld de,VBUF+12
  call COPY32
  ld hl,VPREF+5
  ld de,VBUF+4
  call COPY32
  call VZERO
  ld a,2
  ld (VBUF),a
  ld a,1
  ld (VBUF+1),a
  ld (VBUF+8),a
  ld hl,VPREF
  ld de,VBUF+12
  ld bc,9
  ldir
  ld hl,VBUF+4
  ld de,VPREF+5
  call COPY32
  ld hl,VBUF+12
  ld (VPITEM),hl
  ret

VZSIZES:
  ld hl,VOLDLEN
  ld de,VBUF+4
  call COPY32
  ld hl,VNEWLEN
  ld de,VBUF+4
  jp COPY32

; A descriptors -> one past their end.

VZEND:
  ld c,a
  add a,a
  add a,a
  add a,a
  add a,c
  ld l,a
  ld h,0
  ld de,VBUF+12
  add hl,de
  ret

VZWRITE:
  ld hl,VBUF+4
  ld de,VNEWLEN
  call COPY32
  call VPUT
  ld a,(VERR)
  or a
  jp nz,VBABORT
  jp VASCEND

VZSTART:  DB    0
