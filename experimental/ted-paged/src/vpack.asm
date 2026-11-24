; Type 2: 1..12 nine-byte spans per
; immutable leaf. Type 0 stays readable.
; Uses existing input/check buffer;
; no extra external arena is needed.

; VPCOUNT + VCHECK span array input.

VPLEAF:
  ld a,1
  call VGUARD
  ld a,(VERR)
  or a
  ret nz

VIPLEAF:
  ld a,(VPCOUNT)
  cp 1
  jp c,VRANGE
  cp 13
  jp nc,VRANGE
  call VZERO
  ld a,2
  ld (VBUF),a
  ld a,1
  ld (VBUF+1),a
  ld a,(VPCOUNT)
  ld (VBUF+8),a
  ld c,a
  add a,a
  add a,a
  add a,a
  add a,c
  ld c,a
  ld b,0
  ld hl,VCHECK
  ld de,VBUF+12
  ldir
  call VPSCAN
  ld a,(VERR)
  or a
  jp nz,VRANGE
  ld hl,VBUF+4
  ld de,VPSUM
  call COPY32
  jp VPUT

; Scan/count/domain checks do not use
; public VSPEC or parent-copy scratch.

VPVALID:
  ld a,(VBUF+1)
  cp 1
  jp nz,VBAD
  call VPSCAN
  ld a,(VERR)
  or a
  ret nz
  ld hl,VPSUM
  ld de,VBUF+4
  call CMP32
  jp nz,VBAD
  ret

VPSCAN:
  ld a,(VBUF+8)
  cp 1
  jp c,VBAD
  cp 13
  jp nc,VBAD
  ld (VPLOOP),a
  ld hl,VPSUM
  call ZERO32
  ld hl,VBUF+12
  ld (VPPTR),hl

.record:
  call VPGRAB
  ld a,(VPREF)
  cp 2
  jp nc,VBAD
  ld a,(VPREF+4)
  or a
  jp nz,VBAD
  ld a,(VPREF+8)
  or a
  jp nz,VBAD
  ld hl,VPREF+5
  call NONZERO
  jp z,VBAD
  ld hl,VPTEMP
  ld de,VPREF+1
  call COPY32
  ld hl,VPTEMP
  ld de,VPREF+5
  call ADD32
  ld a,(VPTEMP+3)
  or a
  jp nz,VBAD
  ld hl,VPSUM
  ld de,VPREF+5
  call ADD32
  ld a,(VPSUM+3)
  or a
  jp nz,VBAD
  call VPNEXT
  ld hl,VPLOOP
  dec (hl)
  jp nz,.record
  ret

VPGRAB:
  ld hl,(VPPTR)
  ld de,VPREF
  ld bc,9
  ldir
  ret

VPNEXT:
  ld hl,(VPPTR)
  ld de,9
  add hl,de
  ld (VPPTR),hl
  ret

; VREM enters relative to packed leaf,
; leaves relative to selected span.

VPFIND:
  ld a,1
  ld (VPFMT),a
  ld a,(VBUF+8)
  ld (VPLOOP),a
  ld hl,VBUF+12
  ld (VPPTR),hl

.record:
  call VPGRAB
  ld hl,VREM
  ld de,VPREF+5
  call CMP32
  jr c,.next
  jr z,.next
  ld hl,(VPPTR)
  ld (VPITEM),hl
  ld hl,VPREF
  ld de,VSPAN
  ld bc,9
  ldir
  ld hl,VSPAN+1
  ld de,VREM
  call ADD32
  ld hl,VSPAN+5
  ld de,VREM
  jp SUB32

.next:
  ld hl,VREM
  ld de,VPREF+5
  call SUB32
  call VPNEXT
  ld hl,VPLOOP
  dec (hl)
  jr nz,.record
  ld a,(VALLOWE)
  or a
  jp z,VBAD
  ld hl,VREM
  call NONZERO
  jp nz,VBAD
  ld hl,(VPPTR)
  ld (VPITEM),hl
  ld hl,VSPAN+5
  jp ZERO32

; VBUF still holds verified old leaf.
; Other descriptors remain identical.

VPCOPY:
  ld hl,VSPEC
  ld de,(VPITEM)
  ld bc,9
  ldir
  ld hl,VBUF+4
  ld de,VNEWLEN
  call COPY32
  jp VPUT

VPCOUNT:  DB    0
VPFMT:    DB    0
VPLOOP:   DB    0
VPPTR:    DW    0
VPITEM:   DW    0
VPSUM:    DS    4
VPTEMP:   DS    4
VPREF:    DS    9
