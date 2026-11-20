; Immutable AVL join of known handles.
; VLEFT then VRIGHT; zero is empty.
; Result handle, no root publication.
; Per-node verified writes, not batch.
; Recursion only follows taller spine.

VJOIN:
  ld a,1
  call VGUARD
  ld a,(VERR)
  or a
  ret nz

VIJOIN:
  call VJINFO
  ld a,(VERR)
  or a
  ret nz
  xor a
  ld (VJDEP),a
  ld hl,(VLEFT)
  ld a,h
  or l
  jp z,VJREC
  ld hl,(VRIGHT)
  ld a,h
  or l
  jp z,VJREC
  ld hl,VTEMP
  ld de,VJLEN
  call COPY32
  ld hl,VTEMP
  ld de,VJLEN+4
  call ADD32
  ld a,(VTEMP+3)
  or a
  jp nz,VRANGE
  ld a,(VJH0)
  ld b,a
  ld a,(VJH1)
  sub b
  jr nc,.abs
  neg

.abs:
  ld e,a
  add a,a
  add a,e
  inc a
  ld e,a
  ld d,0
  ld hl,(VNEXT)
  add hl,de
  jp c,VRANGE
  ld hl,(VNEXT)
  ld (VJFIRST),hl
  call VJREC
  ld a,(VERR)
  or a
  ret z
  ld hl,0
  ld (VRESULT),hl
  ld hl,(VNEXT)
  ld de,(VJFIRST)
  or a
  sbc hl,de
  ret z
  jp VUNCERT

; Existing child handles may be empty.
; Read/validate roots and their lengths.

VJINFO:
  ld hl,VJLEN
  call ZERO32
  ld hl,VJLEN+4
  call ZERO32
  xor a
  ld (VJH0),a
  ld (VJH1),a
  ld hl,(VLEFT)
  ld a,h
  or l
  jr z,.right
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  ret nz
  ld a,(VBUF+1)
  ld (VJH0),a
  ld hl,VJLEN
  ld de,VBUF+4
  call COPY32

.right:
  ld hl,(VRIGHT)
  ld a,h
  or l
  ret z
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  ret nz
  ld a,(VBUF+1)
  ld (VJH1),a
  ld hl,VJLEN+4
  ld de,VBUF+4
  jp COPY32

VJREC:
  ld a,(VJDEP)
  cp 32
  jp nc,VBAD
  inc a
  ld (VJDEP),a
  call VJSTEP
  ld hl,VJDEP
  dec (hl)
  ret

VJSTEP:
  call VJINFO
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VLEFT)
  ld a,h
  or l
  jr nz,.nonzero
  ld hl,(VRIGHT)
  ld (VRESULT),hl
  ret

.nonzero:
  ld hl,(VRIGHT)
  ld a,h
  or l
  jr nz,.both
  ld hl,(VLEFT)
  ld (VRESULT),hl
  ret

.both:
  ld a,(VJH1)
  ld b,a
  ld a,(VJH0)
  sub b
  jr c,.right
  cp 2
  jp c,VIBRANCH
  ld hl,(VLEFT)
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VBUF+8)
  push hl
  ld hl,(VBUF+10)
  ld (VLEFT),hl
  call VJREC
  pop hl
  ld a,(VERR)
  or a
  ret nz
  ld (VLEFT),hl
  ld hl,(VRESULT)
  ld (VRIGHT),hl
  jp VJBAL

.right:
  neg
  cp 2
  jp c,VIBRANCH
  ld hl,(VRIGHT)
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VBUF+10)
  push hl
  ld hl,(VBUF+8)
  ld (VRIGHT),hl
  call VJREC
  pop hl
  ld a,(VERR)
  or a
  ret nz
  ld (VRIGHT),hl
  ld hl,(VRESULT)
  ld (VLEFT),hl
  jp VJBAL

; Joining spine can leave imbalance 2.
; Scratch is not live across recursion.

VJBAL:
  call VJINFO
  ld a,(VERR)
  or a
  ret nz
  ld a,(VJH1)
  ld b,a
  ld a,(VJH0)
  sub b
  jr c,.right
  cp 2
  jp c,VIBRANCH
  jp nz,VBAD
  ld hl,(VRIGHT)
  ld (VJD),hl
  ld hl,(VLEFT)
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VBUF+8)
  ld (VJA),hl
  ld (VLEFT),hl
  ld hl,(VBUF+10)
  ld (VJB),hl
  ld (VRIGHT),hl
  call VJINFO
  ld a,(VERR)
  or a
  ret nz
  ld a,(VJH1)
  ld b,a
  ld a,(VJH0)
  cp b
  jp c,VJDOUBLE
  ld hl,(VJB)
  ld (VLEFT),hl
  ld hl,(VJD)
  ld (VRIGHT),hl
  call VIBRANCH
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VJA)
  ld (VLEFT),hl
  ld hl,(VRESULT)
  ld (VRIGHT),hl
  jp VIBRANCH

.right:
  neg
  cp 2
  jp c,VIBRANCH
  jp nz,VBAD
  ld hl,(VLEFT)
  ld (VJA),hl
  ld hl,(VRIGHT)
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VBUF+8)
  ld (VJB),hl
  ld (VLEFT),hl
  ld hl,(VBUF+10)
  ld (VJD),hl
  ld (VRIGHT),hl
  call VJINFO
  ld a,(VERR)
  or a
  ret nz
  ld a,(VJH0)
  ld b,a
  ld a,(VJH1)
  cp b
  jp c,VJDOUBLE
  ld hl,(VJA)
  ld (VLEFT),hl
  ld hl,(VJB)
  ld (VRIGHT),hl
  call VIBRANCH
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VRESULT)
  ld (VLEFT),hl
  ld hl,(VJD)
  ld (VRIGHT),hl
  jp VIBRANCH

; Both double rotations have order:
; A, B.left, B.right, D.

VJDOUBLE:
  ld hl,(VJB)
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VBUF+8)
  ld (VJB),hl
  ld hl,(VBUF+10)
  ld (VJC),hl
  ld hl,(VJA)
  ld (VLEFT),hl
  ld hl,(VJB)
  ld (VRIGHT),hl
  call VIBRANCH
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VRESULT)
  ld (VJA),hl
  ld hl,(VJC)
  ld (VLEFT),hl
  ld hl,(VJD)
  ld (VRIGHT),hl
  call VIBRANCH
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VRESULT)
  ld (VRIGHT),hl
  ld hl,(VJA)
  ld (VLEFT),hl
  jp VIBRANCH

VJDEP:    DB    0
VJFIRST:  DW    0
VJH0:     DB    0
VJH1:     DB    0
VJLEN:    DS    8
VJA:      DW    0
VJB:      DW    0
VJC:      DW    0
VJD:      DW    0
