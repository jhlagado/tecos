; Split known VTARGET at byte VPOS.
; Returns verified VSLEFT, VSRIGHT.
; VROOT/VDOC never change. Empty/EOF
; endpoints reuse the known handle.
; Other results use per-node barriers.

VSPLIT:
  ld a,1
  call VGUARD
  ld a,(VERR)
  or a
  jr z,VISPLIT
  cp 4
  ret z
  jp VSCLEAR

VISPLIT:
  call VSCLEAR

VSBEGIN:
  ld hl,(VNEXT)
  ld (VSFIRST),hl
  ld hl,(VTARGET)
  ld (VSSRC),hl
  ld a,h
  or l
  jr nz,.source
  ld hl,VPOS
  call NONZERO
  jp nz,VRANGE
  jp VSDONE

.source:
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  jp nz,VSFAIL
  ld a,(VBUF+1)
  ld (VSHGT),a
  ld hl,VSLEN
  ld de,VBUF+4
  call COPY32
  ld hl,VPOS
  ld de,VSLEN
  call CMP32
  jp c,VRANGE
  jr nz,.start
  ld hl,(VSSRC)
  ld (VSLWORK),hl
  jp VSDONE

.start:
  ld hl,VPOS
  call NONZERO
  jr nz,.inside
  ld hl,(VSSRC)
  ld (VSRWORK),hl
  jp VSDONE

.inside:
  xor a
  ld (VALLOWE),a
  ld hl,(VSSRC)
  call VSROOT
  ld a,(VERR)
  or a
  jp nz,VSFAIL
  ld hl,(VNODE)
  ld (VSLEAF),hl
  call VZCANON
  call VSBUDGET
  ld a,(VERR)
  or a
  ret nz
  ld a,(VBUF+8)
  ld (VSCNT),a
  ld hl,(VPITEM)
  ld de,VBUF+12
  or a
  sbc hl,de
  ld (VSOFF),hl
  ld a,l
  ld b,0

.divide:
  cp 9
  jr c,.index
  sub 9
  inc b
  jr .divide

.index:
  ld a,b
  ld (VSLNUM),a
  ld a,(VSCNT)
  sub b
  ld (VSRNUM),a
  ld a,b
  or a
  jr nz,.copy
  ld hl,VREM
  call NONZERO
  jr nz,.copy
  ld hl,(VSLEAF)
  ld (VSRWORK),hl
  jp VSASCEND

.copy:
  ld a,(VSCNT)
  call VSMUL
  ld hl,VBUF+12
  ld de,VXSAVE
  ldir
  ld hl,VXSAVE
  ld de,(VSOFF)
  add hl,de
  ld (VSRPOS),hl
  ld hl,VREM
  call NONZERO
  jr z,.leaves
  ld a,(VSCNT)
  call VSMUL
  ld h,b
  ld l,c
  ld de,(VSOFF)
  or a
  sbc hl,de
  push hl
  ld hl,VXSAVE
  add hl,bc
  dec hl
  ld d,h
  ld e,l
  ld bc,9
  ex de,hl
  add hl,bc
  ex de,hl
  pop bc
  lddr
  ld hl,(VSRPOS)
  ld de,5
  add hl,de
  ld de,VREM
  call COPY32
  ld hl,(VSRPOS)
  ld de,9
  add hl,de
  ld (VSRPOS),hl
  ex de,hl
  ld hl,VSPAN
  ld bc,9
  ldir
  ld hl,VSLNUM
  inc (hl)

.leaves:
  ld a,(VSLNUM)
  or a
  jr z,.right
  ld (VPCOUNT),a
  call VSMUL
  ld hl,VXSAVE
  ld de,VCHECK
  ldir
  call VIPLEAF
  ld a,(VERR)
  or a
  jp nz,VSFAIL
  ld hl,(VRESULT)
  ld (VSLWORK),hl

.right:
  ld a,(VSRNUM)
  ld (VPCOUNT),a
  call VSMUL
  ld hl,(VSRPOS)
  ld de,VCHECK
  ldir
  call VIPLEAF
  ld a,(VERR)
  or a
  jp nz,VSFAIL
  ld hl,(VRESULT)
  ld (VSRWORK),hl
  jp VSASCEND

; Conservative, deliberately generous:
; (3*root height+1)*path depth+10 IDs.
; No filesystem-space reservation.

VSBUDGET:
  ld a,(VSHGT)
  ld e,a
  add a,a
  add a,e
  inc a
  ld e,a
  ld d,0
  ld hl,10
  ld a,(VDEPTH)
  or a
  jr z,.sum
  ld b,a

.level:
  add hl,de
  djnz .level

.sum:
  ld de,(VNEXT)
  add hl,de
  jp c,VRANGE
  ret

VSASCEND:
  ld a,(VDEPTH)
  or a
  jp z,VSCERT
  call VXFRAME
  ld a,(VERR)
  or a
  jp nz,VSFAIL
  ld a,(VSIDE)
  or a
  jr nz,.right
  ld hl,(VSRWORK)
  ld (VLEFT),hl
  ld hl,(VBUF+10)
  ld (VRIGHT),hl
  call VIJOIN
  ld a,(VERR)
  or a
  jp nz,VSFAIL
  ld hl,(VRESULT)
  ld (VSRWORK),hl
  jp VSASCEND

.right:
  ld hl,(VBUF+8)
  ld (VLEFT),hl
  ld hl,(VSLWORK)
  ld (VRIGHT),hl
  call VIJOIN
  ld a,(VERR)
  or a
  jp nz,VSFAIL
  ld hl,(VRESULT)
  ld (VSLWORK),hl
  jp VSASCEND

; Certify both resulting root lengths.

VSCERT:
  ld hl,VSNEED
  ld de,VPOS
  call COPY32
  ld hl,(VSLWORK)
  call VSVERIFY
  ld a,(VERR)
  or a
  jp nz,VSFAIL
  ld hl,VSNEED
  ld de,VSLEN
  call COPY32
  ld hl,VSNEED
  ld de,VPOS
  call SUB32
  ld hl,(VSRWORK)
  call VSVERIFY
  ld a,(VERR)
  or a
  jp nz,VSFAIL

VSDONE:
  ld hl,(VSLWORK)
  ld (VSLEFT),hl
  ld hl,(VSRWORK)
  ld (VSRIGHT),hl
  ld hl,0
  ld (VRESULT),hl
  ret

VSVERIFY:
  ld a,h
  or l
  jr nz,.node
  ld hl,VSNEED
  call NONZERO
  jp nz,VBAD
  ret

.node:
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  ret nz
  ld hl,VBUF+4
  ld de,VSNEED
  call CMP32
  jp nz,VBAD
  ret

VSCLEAR:
  ld hl,0
  ld (VSLEFT),hl
  ld (VSRIGHT),hl
  ld (VSLWORK),hl
  ld (VSRWORK),hl
  ld (VRESULT),hl
  ret

VSFAIL:
  call VSCLEAR
  ld hl,(VNEXT)
  ld de,(VSFIRST)
  or a
  sbc hl,de
  ret z
  jp VUNCERT

; A*9 -> BC; caller skips empty copies.

VSMUL:
  ld c,a
  add a,a
  add a,a
  add a,a
  add a,c
  ld c,a
  ld b,0
  ret

VSLEFT:   DW    0
VSRIGHT:  DW    0
VSLWORK:  DW    0
VSRWORK:  DW    0
VSSRC:    DW    0
VSFIRST:  DW    0
VSLEAF:   DW    0
VSOFF:    DW    0
VSRPOS:   DW    0
VSHGT:    DB    0
VSCNT:    DB    0
VSLNUM:   DB    0
VSRNUM:   DB    0
VSLEN:    DS    4
VSNEED:   DS    4
