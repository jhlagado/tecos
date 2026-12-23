; Join known ordered roots, packing
; small leaves and merging compatible
; boundary references. No publication.
; Per-node barriers, not batching.

VCJOIN:
  ld a,1
  call VGUARD
  ld a,(VERR)
  or a
  jr z,VICJOIN
  cp 4
  ret z
  jp VEZERO

VICJOIN:
  call VEZERO
  ld hl,(VNEXT)
  ld (VCFIRST),hl
  ld hl,(VLEFT)
  ld (VCLEFT),hl
  ld hl,(VRIGHT)
  ld (VCRIGHT),hl
  call VJINFO
  ld a,(VERR)
  or a
  jp nz,VCFAIL
  ld hl,VCLLEN
  ld de,VJLEN
  call COPY32
  ld hl,VCRLEN
  ld de,VJLEN+4
  call COPY32
  ld hl,VCFULL
  ld de,VCLLEN
  call COPY32
  ld hl,VCFULL
  ld de,VCRLEN
  call ADD32
  ld a,(VCFULL+3)
  or a
  jp nz,VCRANGE
  ld hl,(VCLEFT)
  ld a,h
  or l
  jr nz,.nonzero
  ld hl,(VCRIGHT)
  ld (VRESULT),hl
  ret

.nonzero:
  ld hl,(VCRIGHT)
  ld a,h
  or l
  jr nz,.both
  ld hl,(VCLEFT)
  ld (VRESULT),hl
  ret

.both:
  ld a,(VJH0)
  ld b,a
  ld a,(VJH1)
  cp b
  jr nc,.height
  ld a,b

.height:
  ld (VCHGT),a
  cp 1
  jp nz,VCEDGE
  call VCNUM
  ld (VCNR),a
  ld de,VXSAVE
  call VCCOPY
  ld (VCREND),de
  ld hl,(VCLEFT)
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  jp nz,VCFAIL
  call VCNUM
  ld (VCNL),a
  ld b,a
  ld a,(VCNR)
  add a,b
  cp 14
  jp nc,VCEDGE
  ld (VCNCNT),a
  ld a,(VCNL)
  call VSMUL
  ld hl,(VCREND)
  dec hl
  ld d,h
  ld e,l
  ex de,hl
  add hl,bc
  ex de,hl
  ld a,(VCNR)
  call VSMUL
  lddr
  ld de,VXSAVE
  call VCCOPY
  call VCNORM
  ld a,(VCCOUNT)
  cp 13
  jp nc,VCFALL
  ld (VPCOUNT),a
  call VIPLEAF
  ld a,(VERR)
  or a
  jp nz,VCFAIL
  jp VCCERT

; Count/copy the verified leaf in VBUF.
; DE destination, advanced by copy.

VCNUM:
  ld a,(VBUF)
  or a
  ld a,1
  ret z
  ld a,(VBUF+8)
  ret

VCCOPY:
  ld a,(VBUF)
  or a
  jr nz,.packed
  ld a,(VBUF+8)
  ld (de),a
  inc de
  ld hl,VBUF+12
  ld bc,4
  ldir
  ld hl,VBUF+4
  ld bc,4
  ldir
  ret

.packed:
  ld a,(VBUF+8)
  call VSMUL
  ld hl,VBUF+12
  ldir
  ret

; At most 13 staged spans -> VCHECK.
; Coalesce all compatible neighbors.

VCNORM:
  xor a
  ld (VCCOUNT),a
  ld a,(VCNCNT)
  ld (VCLOOP),a
  ld hl,VXSAVE
  ld (VCPTR),hl

.record:
  ld hl,(VCPTR)
  ld de,VCREF
  ld bc,9
  ldir
  ld (VCPTR),hl
  ld a,(VCCOUNT)
  or a
  jr z,.append
  call VCMATCH
  jr nz,.append
  ld hl,(VCITEM)
  ld de,5
  add hl,de
  ld de,VCREF+5
  call ADD32
  jr .next

.append:
  ld a,(VCCOUNT)
  call VSMUL
  ld hl,VCHECK
  add hl,bc
  ld (VCITEM),hl
  ex de,hl
  ld hl,VCREF
  ld bc,9
  ldir
  ld hl,VCCOUNT
  inc (hl)

.next:
  ld hl,VCLOOP
  dec (hl)
  jr nz,.record
  ret

; Compare end of VCITEM with VCREF.

VCMATCH:
  ld hl,(VCITEM)
  ld a,(VCREF)
  cp (hl)
  ret nz
  inc hl
  ex de,hl
  ld hl,VCTEMP
  call COPY32
  ld hl,(VCITEM)
  ld de,5
  add hl,de
  ex de,hl
  ld hl,VCTEMP
  call ADD32
  ld hl,VCTEMP
  ld de,VCREF+1
  jp CMP32

; Non-small-leaf boundary handling.

VCEDGE:
  xor a
  ld (VALLOWE),a
  ld hl,VPOS
  call ZERO32
  ld hl,(VCRIGHT)
  call VSROOT
  ld a,(VERR)
  or a
  jp nz,VCFAIL
  ld hl,VSPAN
  ld de,VCRREF
  ld bc,9
  ldir
  ld hl,VPOS
  ld de,VCLLEN
  call COPY32
  ld hl,VPOS
  ld de,VCONE
  call SUB32
  ld hl,(VCLEFT)
  call VSROOT
  ld a,(VERR)
  or a
  jp nz,VCFAIL
  ld a,(VBUF)
  cp 2
  jr z,.packed
  ld de,VCLREF
  call VCCOPY
  jr .match

.packed:
  ld hl,(VPITEM)
  ld de,VCLREF
  ld bc,9
  ldir

.match:
  ld hl,VCRREF
  ld de,VCREF
  ld bc,9
  ldir
  ld hl,VCLREF
  ld (VCITEM),hl
  call VCMATCH
  jp nz,VCFALL
  call VCBUDGET
  ld a,(VERR)
  or a
  jp nz,VCFAIL
  ld hl,VCCUT
  ld de,VCLLEN
  call COPY32
  ld hl,VCCUT
  ld de,VCLREF+5
  call SUB32
  ld hl,VCLREF+5
  ld de,VCRREF+5
  call ADD32
  ld hl,VPOS
  ld de,VCCUT
  call COPY32
  ld hl,(VCLEFT)
  ld (VTARGET),hl
  call VISPLIT
  ld a,(VERR)
  or a
  jp nz,VCFAIL
  ld hl,(VSLEFT)
  ld (VCPRE),hl
  ld hl,VPOS
  ld de,VCRREF+5
  call COPY32
  ld hl,(VCRIGHT)
  ld (VTARGET),hl
  call VISPLIT
  ld a,(VERR)
  or a
  jp nz,VCFAIL
  ld hl,(VSRIGHT)
  ld (VCSUF),hl
  ld hl,VCLREF
  ld de,VCHECK
  ld bc,9
  ldir
  ld a,1
  ld (VPCOUNT),a
  call VIPLEAF
  ld a,(VERR)
  or a
  jp nz,VCFAIL
  ld hl,(VCPRE)
  ld (VLEFT),hl
  ld hl,(VRESULT)
  ld (VRIGHT),hl
  call VIJOIN
  ld a,(VERR)
  or a
  jp nz,VCFAIL
  ld hl,(VRESULT)
  ld (VLEFT),hl
  ld hl,(VCSUF)
  ld (VRIGHT),hl
  call VIJOIN
  ld a,(VERR)
  or a
  jp nz,VCFAIL
  jp VCCERT

VCFALL:
  ld hl,(VCLEFT)
  ld (VLEFT),hl
  ld hl,(VCRIGHT)
  ld (VRIGHT),hl
  call VIJOIN
  ld a,(VERR)
  or a
  jp nz,VCFAIL

VCCERT:
  ld hl,VSNEED
  ld de,VCFULL
  call COPY32
  ld hl,(VRESULT)
  call VSVERIFY
  ld a,(VERR)
  or a
  jp nz,VCFAIL
  ret

; (6H+8)H+64 IDs for two splits,
; a merged leaf and two joins.

VCBUDGET:
  ld a,(VCHGT)
  ld b,a
  add a,a
  ld e,a
  add a,a
  add a,e
  add a,8
  ld e,a
  ld d,0
  ld hl,64

.loop:
  add hl,de
  djnz .loop
  ld de,(VNEXT)
  add hl,de
  jp c,VRANGE
  ret

VCRANGE:
  call VRANGE

VCFAIL:
  call VEZERO
  ld hl,(VNEXT)
  ld de,(VCFIRST)
  or a
  sbc hl,de
  ret z
  jp VUNCERT

VCONE:    DB    1,0,0,0
VCFIRST:  DW    0
VCLEFT:   DW    0
VCRIGHT:  DW    0
VCPRE:    DW    0
VCSUF:    DW    0
VCREND:   DW    0
VCPTR:    DW    0
VCITEM:   DW    0
VCHGT:    DB    0
VCNL:     DB    0
VCNR:     DB    0
VCNCNT:   DB    0
VCCOUNT:  DB    0
VCLOOP:   DB    0
VCLLEN:   DS    4
VCRLEN:   DS    4
VCFULL:   DS    4
VCCUT:    DS    4
VCTEMP:   DS    4
VCREF:    DS    9
VCLREF:   DS    9
VCRREF:   DS    9
