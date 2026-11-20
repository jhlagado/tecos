; Audit the complete reserved file map
; before invoking the frozen producer.
; Exclusive caller, fixed A/B layouts.
; Lower DS entries remain internal.

DGCAP:
  ld a,1
  jr DGSTART

DGCHECK:
  xor a
  jr DGSTART

DGPREP:
  ld a,2

DGSTART:
  ld b,a
  xor a
  ld (DGOK),a
  ld (DSGOOD),a
  ld (DSREADY),a
  ld (DSSTATE),a
  ld a,(DGACT)
  or a
  jp nz,DPLOCK
  ld a,(DPBUSY)
  or a
  jp nz,DPLOCK
  ld a,b
  ld (DGOP),a
  ld a,1
  ld (DGACT),a
  call DSPREP
  ld a,(DPERR)
  or a
  jr nz,.done
  call DGAUDIT
  ld a,(DPERR)
  or a
  jr nz,.done
  ld a,(DGOP)
  cp 2
  jr z,.prepared
  or a
  jr z,.check
  call DSCAP
  jr .done

.check:
  call DSCHECK
  jr .done

.prepared:
  ld a,1
  ld (DSREADY),a

.done:
  ld a,(DPERR)
  or a
  jr z,.unlock
  xor a
  ld (DGOK),a
  ld (DSGOOD),a
  ld (DSREADY),a

.unlock:
  xor a
  ld (DGACT),a
  ret

DGAUDIT:
  xor a
  ld (DGOK),a
  ld a,(DSREADY)
  cp 1
  jp nz,DGFOREIG
  xor a
  ld (DSREADY),a
  ld a,1
  ld (DPBUSY),a
  call DPREST
  ld a,(DPPEND)
  or a
  jp nz,DSREL
  call DGRUN
  call DPREST
  ld a,(DPERR)
  or a
  jr nz,.release
  ld a,1
  ld (DGOK),a

.release:
  jp DSREL

DGRUN:
  ld a,(DPDRIVE)
  ld h,a
  ld l,0
  ld de,(DPTOTAL)
  or a
  sbc hl,de
  jp nz,DGRANGE
  ld hl,(DSDPB)
  ld de,9
  add hl,de
  ld a,(hl)
  cp $F0
  jp nz,DGRANGE
  inc hl
  ld a,(hl)
  or a
  jp nz,DGRANGE
  ld a,(DSHEAD+6)
  ld (DGUSER),a
  ld hl,DSFCB+16
  ld de,DGMAP
  ld bc,16
  ldir
  ld hl,(DSFILE)
  dec hl
  ld a,l
  and 127
  inc a
  ld (DGRC),a
  ld b,7

.exshift:
  srl h
  rr l
  djnz .exshift
  ld a,h
  or a
  jp nz,DGRANGE
  ld a,l
  ld (DGEX),a
  ld a,(DPDRIVE)
  dec a
  cp l
  jp c,DGRANGE
  ld hl,(DSFILE)
  dec hl
  ld a,(DSBSH)
  ld b,a

.blshift:
  srl h
  rr l
  djnz .blshift
  inc l
  ld a,l
  cp 9
  jp nc,DGRANGE
  ld (DGNEED),a
  call DGMAPCHK
  ld a,(DPERR)
  or a
  ret nz
  ld c,25
  ld de,0
  call BDOS
  ld (DPDEF),a
  ld a,1
  ld (DPPEND),a
  ld a,(DPDRIVE)
  dec a
  ld e,a
  ld d,0
  ld c,14
  call BDOS
  or a
  jp nz,DGIO
  ld hl,0
  ld (DGSLOT),hl
  xor a
  ld (DGSEEN),a
  ld hl,DPFCB
  ld de,DPFCB+1
  ld bc,35
  ld (hl),'?'
  ldir
  ld de,DPDMA
  ld c,26
  call BDOS
  or a
  jp nz,DGIO
  ld de,DPFCB
  ld c,17
  call BDOS

.entry:
  ld b,a
  ld a,h
  or a
  jp nz,DGIO
  ld a,b
  cp 4
  jp nc,DGIO
  ld a,(DGSLOT)
  and 3
  cp b
  jp nz,DGIO
  ld a,b
  add a,a
  add a,a
  add a,a
  add a,a
  add a,a
  ld l,a
  ld h,0
  ld de,DPDMA
  add hl,de
  ld (DGROW),hl
  call DGENTRY
  ld a,(DPERR)
  or a
  ret nz
  ld hl,(DGSLOT)
  inc hl
  ld (DGSLOT),hl
  ld de,(DPTOTAL)
  or a
  sbc hl,de
  jr z,.end
  ld de,DPFCB
  ld c,18
  call BDOS
  jp .entry

.end:
  ld de,DPFCB
  ld c,18
  call BDOS
  ld b,a
  ld a,h
  or a
  jp nz,DGIO
  ld a,b
  inc a
  jp nz,DGIO
  ld a,(DGSEEN)
  cp 1
  jp nz,DGFOREIG
  ret

; Validate needed and unused pointers,
; directory blocks, range/uniqueness.

DGMAPCHK:
  xor a
  ld (DGIDX),a
  ld hl,DGMAP

.pointer:
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld (DGMPTR),hl
  ld a,(DGIDX)
  ld hl,DGNEED
  cp (hl)
  jr c,.needed
  ld a,d
  or e
  jp nz,DGFOREIG
  jr .next

.needed:
  ld hl,4
  or a
  sbc hl,de
  jr c,.range
  jr z,.range
  jp DGFOREIG

.range:
  ld hl,(DSDSM)
  or a
  sbc hl,de
  jp c,DGFOREIG
  ld a,(DGIDX)
  or a
  jr z,.next
  ld b,a
  ld hl,DGMAP

.prior:
  ld a,(hl)
  inc hl
  cp e
  jr nz,.differ
  ld a,(hl)
  cp d
  jp z,DGFOREIG

.differ:
  inc hl
  djnz .prior

.next:
  ld hl,DGIDX
  inc (hl)
  ld a,(hl)
  cp 8
  ret z
  ld hl,(DGMPTR)
  jp .pointer

DGENTRY:
  ld hl,(DGROW)
  ld a,(hl)
  cp $E5
  ret z
  cp 32
  jp nc,DGFOREIG
  ld de,DGUSER
  ld a,(de)
  cp (hl)
  jr nz,.foreign
  inc hl
  ld de,DSNAME
  ld b,11

.name:
  ld a,(hl)
  and $7F
  ld c,a
  ld a,(de)
  cp c
  jr nz,.foreign
  inc hl
  inc de
  djnz .name
  ld hl,DGSEEN
  inc (hl)
  ld a,(hl)
  cp 1
  jp nz,DGFOREIG
  ld hl,(DGROW)
  inc hl
  ld b,11

.attrs:
  bit 7,(hl)
  jp nz,DGFOREIG
  inc hl
  djnz .attrs
  ld a,(DGEX)
  cp (hl)
  jp nz,DGFOREIG
  inc hl
  ld a,(hl)
  or a
  jp nz,DGFOREIG
  inc hl
  ld a,(hl)
  or a
  jp nz,DGFOREIG
  inc hl
  ld a,(DGRC)
  cp (hl)
  jp nz,DGFOREIG
  inc hl
  ld de,DGMAP
  ld b,16
  call DSCMP
  jp nz,DGFOREIG
  ret

.foreign:
  ld hl,(DGROW)
  ld de,16
  add hl,de
  ld a,8
  ld (DGLEFT),a

.pointer:
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld (DGMPTR),hl
  ld a,d
  or e
  jr z,.next
  ld hl,DGMAP
  ld a,(DGNEED)
  ld b,a

.target:
  ld a,(hl)
  inc hl
  cp e
  jr nz,.differ
  ld a,(hl)
  cp d
  jp z,DGFOREIG

.differ:
  inc hl
  djnz .target

.next:
  ld hl,DGLEFT
  dec (hl)
  ret z
  ld hl,(DGMPTR)
  jr .pointer

DGRANGE:
  ld a,1
  jr DGFAIL

DGIO:
  ld a,2
  jr DGFAIL

DGFOREIG:
  ld a,3

DGFAIL:
  ld (DPERR),a
  ret

DGACT:    DB    0
DGOP:     DB    0
DGOK:     DB    0
DGUSER:   DB    0
DGEX:     DB    0
DGRC:     DB    0
DGNEED:   DB    0
DGSEEN:   DB    0
DGIDX:    DB    0
DGLEFT:   DB    0
DGSLOT:   DW    0
DGROW:    DW    0
DGMPTR:   DW    0
DGMAP:    DS    16
