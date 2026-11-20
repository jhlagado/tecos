; Localized immutable binary chunk tree.
; Native leaf/branch construction, seek
; and exact-leaf replacement. General
; splicing/rebalancing is not
; implemented.
; VROOT publishes only after all writes
; drain and read back. Older roots stay.

; VSPEC is kind u8, offset/length u32.

VLEAF:
  ld a,1
  call VGUARD
  ld a,(VERR)
  or a
  ret nz

VILEAF:
  call VSPECOK
  ld a,(VERR)
  or a
  ret nz
  jp VMAKEL

VSPECOK:
  ld a,(VSPEC)
  cp 2
  jp nc,VRANGE
  ld a,(VSPEC+4)
  or a
  jp nz,VRANGE
  ld a,(VSPEC+8)
  or a
  jp nz,VRANGE
  ld hl,VSPEC+5
  call NONZERO
  jp z,VRANGE
  ld hl,VTEMP
  ld de,VSPEC+1
  call COPY32
  ld hl,VTEMP
  ld de,VSPEC+5
  call ADD32
  ld a,(VTEMP+3)
  or a
  jp nz,VRANGE
  ret

VMAKEL:
  call VZERO
  ld a,1
  ld (VBUF+1),a
  ld a,(VSPEC)
  ld (VBUF+8),a
  ld hl,VBUF+4
  ld de,VSPEC+5
  call COPY32
  ld hl,VBUF+12
  ld de,VSPEC+1
  call COPY32
  jp VPUT

; VLEFT/VRIGHT valid handles, heights
; differ by <=1. No automatic balance.

VBRANCH:
  ld a,1
  call VGUARD
  ld a,(VERR)
  or a
  ret nz

VIBRANCH:
  ld hl,(VLEFT)
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  ret nz
  ld a,(VBUF+1)
  ld (VHL),a
  ld hl,VLLEN
  ld de,VBUF+4
  call COPY32
  ld hl,(VRIGHT)
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  ret nz
  ld a,(VBUF+1)
  ld b,a
  ld a,(VHL)
  cp b
  jr nc,.left
  ld a,b
  ld hl,VHL
  sub (hl)
  cp 2
  jp nc,VRANGE
  ld a,b
  jr .height

.left:
  sub b
  cp 2
  jp nc,VRANGE
  ld a,(VHL)

.height:
  inc a
  cp 33
  jp nc,VRANGE
  ld (VHEIGHT),a
  ld hl,VTEMP
  ld de,VLLEN
  call COPY32
  ld hl,VTEMP
  ld de,VBUF+4
  call ADD32
  ld a,(VTEMP+3)
  or a
  jp nz,VRANGE
  call VZERO
  ld a,1
  ld (VBUF),a
  ld a,(VHEIGHT)
  ld (VBUF+1),a
  ld hl,(VLEFT)
  ld (VBUF+8),hl
  ld hl,(VRIGHT)
  ld (VBUF+10),hl
  ld hl,VBUF+4
  ld de,VTEMP
  call COPY32
  ld hl,VBUF+12
  ld de,VLLEN
  call COPY32
  jp VPUT

; VSELECT validates a known handle in
; VTARGET. Empty root is handle zero.

VSELECT:
  xor a
  call VGUARD
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VTARGET)
  ld a,h
  or l
  jr z,.empty
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  ret nz
  ld hl,VDOC
  ld de,VBUF+4
  call COPY32
  ld hl,(VTARGET)
  ld (VROOT),hl
  ret

.empty:
  ld (VROOT),hl
  ld hl,VDOC
  jp ZERO32

; Seek VPOS in VROOT, returning VSPAN:
; kind, adjusted offset, available len.
; VPATH contains only the chosen path.

VSEEK:
  xor a
  call VGUARD
  ld a,(VERR)
  or a
  ret nz
  jp VSEARCH

VSEARCH:
  xor a
  ld (VALLOWE),a

VSRUN:
  ld hl,(VROOT)

; Private-root search, HL input.

VSROOT:
  ld (VNODE),hl
  xor a
  ld (VDEPTH),a
  ld (VEXPECT),a
  ld (VPFMT),a
  ld hl,VREM
  ld de,VPOS
  call COPY32
  ld hl,(VNODE)
  ld a,h
  or l
  jp z,VRANGE

.node:
  call VGET
  ld a,(VERR)
  or a
  ret nz
  ld a,(VEXPECT)
  or a
  jr z,.root
  ld hl,VEXLEN
  ld de,VBUF+4
  call CMP32
  jp nz,VBAD
  ld a,(VBUF+1)
  ld hl,VPHEIGHT
  cp (hl)
  jp nc,VBAD
  jr .bound

.root:
  ld hl,VTOTAL
  ld de,VBUF+4
  call COPY32

.bound:
  ld hl,VREM
  ld de,VBUF+4
  call CMP32
  jp c,VRANGE
  jr nz,.inside
  ld a,(VALLOWE)
  or a
  jp z,VRANGE

.inside:
  ld a,(VBUF)
  or a
  jp z,.leaf
  cp 2
  jp z,VPFIND
  ld a,(VDEPTH)
  cp 32
  jp nc,VBAD
  call VPATHAT
  ld de,(VNODE)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld (VPTR),hl
  ld a,(VBUF+1)
  ld (VPHEIGHT),a
  ld hl,VREM
  ld de,VBUF+12
  call CMP32
  jr c,.right
  jr z,.right
  ld hl,(VPTR)
  ld (hl),0
  ld hl,VEXLEN
  ld de,VBUF+12
  call COPY32
  ld hl,(VBUF+8)
  jr .child

.right:
  ld hl,(VPTR)
  ld (hl),1
  ld hl,VREM
  ld de,VBUF+12
  call SUB32
  ld hl,VEXLEN
  ld de,VBUF+4
  call COPY32
  ld hl,VEXLEN
  ld de,VBUF+12
  call SUB32
  ld hl,(VBUF+10)

.child:
  ld (VNODE),hl
  ld hl,VDEPTH
  inc (hl)
  ld a,1
  ld (VEXPECT),a
  jp .node

.leaf:
  ld a,(VBUF+8)
  ld (VSPAN),a
  ld hl,VSPAN+1
  ld de,VBUF+12
  call COPY32
  ld hl,VSPAN+1
  ld de,VREM
  call ADD32
  ld hl,VSPAN+5
  ld de,VBUF+4
  call COPY32
  ld hl,VSPAN+5
  ld de,VREM
  jp SUB32

; Compute frame start: 3 * depth.

VPATHAT:
  ld a,(VDEPTH)
  ld l,a
  ld h,0
  ld d,h
  ld e,l
  add hl,hl
  add hl,de
  ld de,VPATH
  add hl,de
  ret

; Replace one span at its logical
; start. Leaf count/topology stay.
; General split/delete/join is later.

VREPL:
  ld a,1
  call VGUARD
  ld a,(VERR)
  or a
  ret nz
  call VSPECOK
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
  ld hl,VOLDLEN
  ld de,VBUF+4
  call COPY32
  ld hl,VNEWLEN
  ld de,VBUF+4
  call COPY32
  ld hl,VNEWLEN
  ld de,VSPAN+5
  call SUB32
  ld hl,VNEWLEN
  ld de,VSPEC+5
  call ADD32
  call VBEGIN
  ld a,(VERR)
  or a
  ret nz
  ld a,(VPFMT)
  or a
  jr z,.single
  call VPCOPY
  jr .made

.single:
  call VMAKEL

.made:
  ld a,(VERR)
  or a
  jp nz,VBABORT

VASCEND:

.parent:
  ld a,(VDEPTH)
  or a
  jp z,.publish
  dec a
  ld (VDEPTH),a
  call VPATHAT
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld a,(hl)
  ld (VSIDE),a
  ld (VNODE),de
  call VGET
  ld a,(VERR)
  or a
  jp nz,VBABORT
  ld hl,VPARLEN
  ld de,VBUF+4
  call COPY32
  ld hl,VTEMP
  ld de,VPARLEN
  call COPY32
  ld hl,VTEMP
  ld de,VOLDLEN
  call SUB32
  ld hl,VTEMP
  ld de,VNEWLEN
  call ADD32
  ld a,(VTEMP+3)
  or a
  jp nz,.bad
  ld a,(VSIDE)
  or a
  jr nz,.right
  ld hl,(VRESULT)
  ld (VBUF+8),hl
  ld hl,VBUF+12
  ld de,VNEWLEN
  call COPY32
  jr .length

.right:
  ld hl,(VRESULT)
  ld (VBUF+10),hl

.length:
  ld hl,VBUF+4
  ld de,VTEMP
  call COPY32
  call VPUT
  ld a,(VERR)
  or a
  jp nz,VBABORT
  ld hl,VOLDLEN
  ld de,VPARLEN
  call COPY32
  ld hl,VNEWLEN
  ld de,VTEMP
  call COPY32
  jp .parent

.publish:
  ld hl,VNEWLEN
  ld de,VPUBLISH
  call CMP32
  jp nz,.bad
  call VBFIN
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VRESULT)
  ld (VROOT),hl
  ld hl,VDOC
  ld de,VNEWLEN
  jp COPY32

.bad:
  call VBAD
  jp VBABORT

; Check full operation before writes.

VBEGIN:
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
  inc a
  ld e,a
  ld d,0
  ld hl,(VNEXT)
  add hl,de
  jp c,VRANGE
  call VBSTART
  ld a,(VERR)
  or a
  ret nz
  ret

VALLOWE:  DB    0
VSPEC:    DS    9
VPOS:     DS    4
VSPAN:    DS    9
VLEFT:    DW    0
VRIGHT:   DW    0
VTARGET:  DW    0
VHL:      DB    0
VHEIGHT:  DB    0
VDEPTH:   DB    0
VEXPECT:  DB    0
VPHEIGHT: DB    0
VSIDE:    DB    0
VPTR:     DW    0
VLLEN:    DS    4
VTEMP:    DS    4
VREM:     DS    4
VEXLEN:   DS    4
VTOTAL:   DS    4
VOLDLEN:  DS    4
VNEWLEN:  DS    4
VPARLEN:  DS    4
VPUBLISH: DS    4
