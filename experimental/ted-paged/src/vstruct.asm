; Structural descriptor operations.
; Old bounded APIs remain references.
; Full leaves split 6/7. Empty nonroot
; leaves lose their parent. Rejoin AVL
; paths with per-node verified writes.

VXSAVE    EQU   $4200

VXINSERT:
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
  jp z,VINSERT
  ld a,1
  ld (VALLOWE),a
  call VSRUN
  ld a,(VERR)
  or a
  ret nz
  ld hl,VSPAN+5
  call NONZERO
  jr z,.append
  ld hl,VREM
  call NONZERO
  jp nz,VRANGE
  jr .found

.append:
  ld a,(VBUF+8)
  call VZEND
  ld (VPITEM),hl

.found:
  ld a,(VBUF)
  cp 2
  jp nz,VINSERT
  ld a,(VBUF+8)
  cp 12
  jp nz,VINSERT
  call VZSIZES
  ld hl,VNEWLEN
  ld de,VSPEC+5
  call ADD32
  call VXSTART
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VPITEM)
  ld de,VBUF+12
  or a
  sbc hl,de
  ld (VXOFFSET),hl
  ld hl,VBUF+12
  ld de,VXSAVE
  ld bc,108
  ldir
  ld hl,108
  ld de,(VXOFFSET)
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ld a,b
  or c
  jr z,.copy
  ld hl,VXSAVE+107
  ld de,VXSAVE+116
  lddr

.copy:
  ld hl,VXSAVE
  ld de,(VXOFFSET)
  add hl,de
  ex de,hl
  ld hl,VSPEC
  ld bc,9
  ldir
  ld hl,VXSAVE
  ld de,VCHECK
  ld bc,54
  ldir
  ld a,6
  ld (VPCOUNT),a
  call VPLEAF
  ld a,(VERR)
  or a
  jp nz,VXABORT
  ld hl,(VRESULT)
  ld (VXLEFT),hl
  ld hl,VXSAVE+54
  ld de,VCHECK
  ld bc,63
  ldir
  ld a,7
  ld (VPCOUNT),a
  call VPLEAF
  ld a,(VERR)
  or a
  jp nz,VXABORT
  ld hl,(VXLEFT)
  ld (VLEFT),hl
  ld hl,(VRESULT)
  ld (VRIGHT),hl
  call VJOIN
  ld a,(VERR)
  or a
  jp nz,VXABORT
  jp VXASCEND

VXDELETE:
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
  jp nz,VDELETE
  ld a,(VDEPTH)
  or a
  jp z,VDELETE
  call VZSIZES
  ld hl,VNEWLEN
  call ZERO32
  call VXSTART
  ld a,(VERR)
  or a
  ret nz
  call VXFRAME
  ld a,(VERR)
  or a
  jp nz,VXABORT
  ld a,(VSIDE)
  or a
  ld hl,(VBUF+8)
  jr nz,.sibling
  ld hl,(VBUF+10)

.sibling:
  ld (VNODE),hl
  ld (VRESULT),hl
  call VGET
  ld a,(VERR)
  or a
  jp nz,VXABORT
  jp VXASCEND

; Conservative full operation bounds.
; A join checks its own local reserve.
; No operation-wide batching yet.

VXSTART:
  ld hl,VPUBLISH
  ld de,VTOTAL
  call COPY32
  ld hl,VPUBLISH
  ld de,VOLDLEN
  call SUB32
  ld hl,VPUBLISH
  ld de,VNEWLEN
  call ADD32
  ld a,(VPUBLISH+3)
  or a
  jp nz,VRANGE
  ld a,(VDEPTH)
  add a,a
  add a,a
  add a,10
  ld e,a
  ld d,0
  ld hl,(VNEXT)
  add hl,de
  jp c,VRANGE
  ret

VXFRAME:
  ld hl,VDEPTH
  dec (hl)
  call VPATHAT
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld a,(hl)
  ld (VSIDE),a
  ld (VNODE),de
  jp VGET

VXASCEND:
  ld a,(VDEPTH)
  or a
  jr z,.publish
  ld hl,(VRESULT)
  ld (VXLEFT),hl
  call VXFRAME
  ld a,(VERR)
  or a
  jp nz,VXABORT
  ld a,(VSIDE)
  or a
  jr nz,.right
  ld hl,(VXLEFT)
  ld (VLEFT),hl
  ld hl,(VBUF+10)
  ld (VRIGHT),hl
  jr .join

.right:
  ld hl,(VBUF+8)
  ld (VLEFT),hl
  ld hl,(VXLEFT)
  ld (VRIGHT),hl

.join:
  call VJOIN
  ld a,(VERR)
  or a
  jp nz,VXABORT
  jp VXASCEND

.publish:
  ld hl,(VRESULT)
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  jp nz,VXABORT
  ld hl,VBUF+4
  ld de,VPUBLISH
  call CMP32
  jp nz,VXABORT
  ld hl,(VRESULT)
  ld (VROOT),hl
  ld hl,VDOC
  ld de,VPUBLISH
  jp COPY32

VXABORT:
  ld hl,0
  ld (VRESULT),hl
  jp VUNCERT

VXOFFSET: DW    0
VXLEFT:   DW    0
