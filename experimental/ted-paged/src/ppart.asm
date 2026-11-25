; Partial-partition inspector. One RPI1
; record supplies captured slots, maps
; and both identities. Versions are
; rebuilt from captured block maps by
; BIOS record reads, never by name
; lookup or directory search. PPCHECK
; only reads; PPPREP and PPMOVE are in
; ppmove.asm.

PPCHECK:
  xor a
  jr PPSTART

PPPREP:
  ld a,1
  jr PPSTART

PPMOVE:
  ld a,2
  jr PPSTART

PPRETIRE:
  ld a,3

PPSTART:
  ld b,a
  xor a
  ld (PPOK),a
  ld (PPSTATE),a
  ld (PPFLAG),a
  ld (RPOK),a
  ld (RPFOK),a
  ld a,(PPACT)
  or a
  jp nz,DPLOCK
  ld a,(RPACT)
  or a
  jp nz,DPLOCK
  ld a,(RIACT)
  or a
  jp nz,DPLOCK
  ld a,(DPBUSY)
  or a
  jp nz,DPLOCK
  ld a,(SCACT)
  or a
  jp nz,DPLOCK
  ld a,(DCACT)
  or a
  jp nz,DPLOCK
  ld a,(DGACT)
  or a
  jp nz,DPLOCK
  ld a,b
  ld (PPOPX),a
  xor a
  ld (RPOP),a
  ld (RPSTATE),a
  ld (RPFIND),a
  ld (DPERR),a
  ld (PPQUICK),a
  ld (PPWSTATE),a
  ld (PPRENS),a
  ld a,b         ; PPCHECK reads both
  or a           ; versions; the
  jr z,.full     ; writers read names.
  ld a,1
  ld (PPQUICK),a

.full:
  ld a,1
  ld (PPACT),a
  ld (RPACT),a
  ld (DPBUSY),a
  call DPREST
  ld a,(DPPEND)
  or a
  jr nz,PPFIN
  call PPMAIN

PPFIN:
  call DPREST
  ld a,(DPERR)
  or a
  jr nz,.bad
  ld a,1
  ld (PPOK),a
  jr .done

.bad:
  xor a
  ld (PPSTATE),a
  ld (PPFLAG),a

.done:

; RPI1's strict default again.

  ld a,1
  ld (RPFMASK),a
  xor a
  ld (PPACT),a
  ld (RPACT),a
  ld (DPBUSY),a
  ld (RIBOK),a
  ld (SCOK),a
  ld (DSREADY),a
  ld (DSGOOD),a
  ld (IDREADY),a
  ld (IDOK),a
  ret

; Load and validate the record first.
; Then rebind the target drive as the
; BDOS default before any BIOS read.

PPRUN:
  call SCINPUT
  ld a,(DPERR)
  or a
  ret nz
  ld hl,DSNAME
  ld de,RPCAT
  ld b,11
  call DSCMP
  jp nz,DSRANGE
  ld a,1
  ld (DPBUSY),a
  call RPREAD
  ld a,(DPERR)
  or a
  ret nz
  call RPSETUP
  ld a,(DPERR)
  or a
  ret nz
  call PPBIND
  ld a,(DPERR)
  or a
  ret nz
  call PPPASS
  ld a,(DPERR)
  or a
  ret nz
  call PPCLASS
  ld a,(DPERR)
  or a
  ret nz
  ld a,(RPHOLD+7)
  ld (PPFLAG),a

; A rename changes only names, which the
; pass has checked.

  ld a,(PPQUICK)
  or a
  ret nz
  xor a
  call PPVER
  ld a,(DPERR)
  or a
  ret nz
  ld a,1
  jp PPVER

; BDOS DMA and BIOS DMA both name PPBUF.
; BIOS SELDSK names the drive BDOS has
; already bound, so later BDOS calls
; keep a consistent BIOS selection.

PPBIND:
  ld de,PPBUF
  ld c,26
  call BDOS
  ld a,(DPDRIVE)
  dec a
  ld c,a
  ld e,1
  ld a,24
  call PPBIOS
  ld a,h
  or l
  jp z,DSIO
  ld de,10
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld hl,(DSDPB)
  or a
  sbc hl,de
  jp nz,DSIO
  ex de,hl
  ld a,(hl)
  cp 64
  jp nz,DSRANGE
  inc hl
  ld a,(hl)
  or a
  jp nz,DSRANGE
  inc hl
  inc hl
  ld a,(DSBSH)
  ld b,a
  xor a

.mask:
  scf
  rla
  djnz .mask
  cp (hl)
  jp nz,DSRANGE
  ld (PPBLM),a
  inc hl
  ld a,(hl)
  ld (PPEXM),a
  ld hl,RPHOLD+99
  cp (hl)
  jp nz,DSFOREIG
  ld hl,(DSDSM)
  ld de,(RPHOLD+100)
  or a
  sbc hl,de
  jp nz,DSFOREIG
  ld hl,(DSDPB)
  ld de,13
  add hl,de
  ld a,(hl)
  inc hl
  or (hl)
  jp nz,DSRANGE
  ret

; A = offset from the WBOOT entry:
; 24 SELDSK, 27 SETTRK, 30 SETSEC,
; 36 READ. BC/DE pass through.

PPBIOS:
  ld hl,(1)
  add a,l
  ld l,a
  jr nc,.go
  inc h

.go:
  jp (hl)

; Read volume record HL into PPBUF.
; Record = track*64+sector, OFF=0.

PPREAD:
  push hl
  ld a,l
  and 63
  ld c,a
  ld b,0
  ld a,30
  call PPBIOS
  pop hl
  ld b,6

.track:
  srl h
  rr l
  djnz .track
  ld b,h
  ld c,l
  ld a,27
  call PPBIOS
  ld a,36
  call PPBIOS
  or a
  jp nz,DSIO
  ret

; HL = 32-byte entry, E = record index
; within it. Return HL = volume record
; through a nonzero in-range map cell.

PPADDR:
  ld c,e
  ld a,(DSBSH)
  ld b,a
  ld a,e

.cell:
  srl a
  djnz .cell
  cp 8
  jp nc,DSFOREIG
  add a,a
  add a,16
  ld e,a
  ld d,0
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld a,d
  or e
  jp z,DSFOREIG
  ld hl,(DSDSM)
  or a
  sbc hl,de
  jp c,DSFOREIG
  ex de,hl
  ld a,(DSBSH)
  ld b,a

.shift:
  add hl,hl
  jp c,DSRANGE
  djnz .shift
  ld a,(PPBLM)
  and c
  or l
  ld l,a
  ret

; Compare every current raw slot with
; its captured slot. Family slots may
; differ only in an allowed name.

PPPASS:
  ld hl,PPOLDT
  ld de,PPOLDT+1
  ld bc,255
  ld (hl),$FF
  ldir
  ld hl,0
  ld (PPCNT),hl
  ld (PPCNT+2),hl
  ld (PPSLOT),hl
  ld (DSREC),hl
  call DSINIT

.record:
  ld a,(DSREC)
  ld e,a
  ld hl,RPROW
  call PPADDR
  ld a,(DPERR)
  or a
  ret nz
  call PPREAD
  ld a,(DPERR)
  or a
  ret nz
  ld hl,PPBUF
  ld de,PPCAP
  ld bc,128
  ldir
  ld ix,PPCAP
  ld c,128
  call DSUPDATE
  ld hl,(DSREC)
  call PPREAD
  ld a,(DPERR)
  or a
  ret nz
  ld hl,PPCAP
  ld (PPCPTR),hl
  ld hl,PPBUF
  ld (PPRPTR),hl
  ld a,4
  ld (PPROWS),a

.row:
  call PPSLOT1
  ld a,(DPERR)
  or a
  ret nz
  ld de,32
  ld hl,(PPCPTR)
  add hl,de
  ld (PPCPTR),hl
  ld hl,(PPRPTR)
  add hl,de
  ld (PPRPTR),hl
  ld hl,(PPSLOT)
  inc hl
  ld (PPSLOT),hl
  ld hl,PPROWS
  dec (hl)
  jr nz,.row
  ld hl,(DSREC)
  inc hl
  ld (DSREC),hl
  ld de,(DSNREC)
  or a
  sbc hl,de
  jp nz,.record
  call DSFINAL
  ld hl,DSCRC
  ld de,RPHOLD+22
  ld b,4
  call DSCMP
  jp nz,DSFOREIG
  ret

; Family membership comes from the
; captured row: recorded user and exact
; recorded SOURCE or EXPORT name.

PPSLOT1:
  ld hl,(PPCPTR)
  ld a,(RPHOLD+6)
  cp (hl)
  jr nz,PPSAME
  inc hl
  ld de,RPHOLD+51
  ld b,11
  call DSCMP
  ld a,0
  jr z,PPFAM
  ld hl,(PPCPTR)
  inc hl
  ld de,RPHOLD+76
  ld b,11
  call DSCMP
  ld a,1
  jr z,PPFAM

PPSAME:
  ld hl,(PPCPTR)
  ld de,(PPRPTR)
  ld b,32
  call DSCMP
  jp nz,DSFOREIG
  ret

; Old may be SOURCE or PRIOR; new may be
; EXPORT or SOURCE. User, extent, count
; and map bytes must stay exact.

PPFAM:
  ld (PPFAMI),a
  ld hl,(PPCPTR)
  ld de,(PPRPTR)
  ld a,(de)
  cp (hl)
  jp nz,DSFOREIG
  ld bc,12
  add hl,bc
  ex de,hl
  add hl,bc
  ex de,hl
  ld b,20
  call DSCMP
  jp nz,DSFOREIG
  ld a,(PPFAMI)
  or a
  ld hl,RPHOLD+51
  ld de,RPHOLD+87
  jr z,.names
  ld hl,RPHOLD+76
  ld de,RPHOLD+51

.names:
  ld (PPDEST),de
  ld de,(PPRPTR)
  inc de
  ld b,11
  call DSCMP
  ld c,0
  jr z,.count
  ld hl,(PPDEST)
  ld de,(PPRPTR)
  inc de
  ld b,11
  call DSCMP
  jp nz,DSFOREIG
  ld c,1

.count:
  ld a,(PPFAMI)
  add a,a
  add a,c
  ld e,a
  ld d,0
  ld hl,PPCNT
  add hl,de
  inc (hl)
  ld ix,(PPCPTR)
  ld a,(ix+14)
  cp 2
  jp nc,DSFOREIG
  add a,a
  add a,a
  add a,a
  add a,a
  add a,a
  ld c,a
  ld a,(ix+12)
  cp 32
  jp nc,DSFOREIG
  add a,c
  ld c,a
  ld a,(PPEXM)
  ld b,a
  ld a,c

.exm:
  srl b
  jr nc,.slot
  srl a
  jr .exm

.slot:
  cp 64
  jp nc,DSFOREIG
  ld l,a
  ld h,0
  add hl,hl
  ld de,PPOLDT
  ld a,(PPFAMI)
  or a
  jr z,.tab
  ld de,PPNEWT

.tab:
  add hl,de
  ld a,(hl)
  inc hl
  and (hl)
  inc a
  jp nz,DSFOREIG
  ld de,(PPSLOT)
  ld (hl),d
  dec hl
  ld (hl),e
  ret

; Ordered move policy: old to prior is
; finished before any new extent takes
; SOURCE. Two SOURCE families refuse.
; 1 pristine, 2 old moving, 3 old moved,
; 4 new moving, 5 both moved.

PPCLASS:
  ld a,(PPCNT+2)
  ld hl,PPCNT+3
  add a,(hl)
  jp z,DSFOREIG
  ld a,(PPCNT)
  or a
  jr z,.moved
  ld a,(PPCNT+3)
  or a
  jp nz,DSFOREIG
  ld a,(PPCNT+1)
  or a
  ld a,1
  jr z,.set
  ld a,2
  jr .set

.moved:
  ld a,(PPCNT+1)
  or a
  jp z,DSFOREIG
  ld a,(PPCNT+3)
  or a
  ld a,3
  jr z,.set
  ld a,(PPCNT+2)
  or a
  ld a,5
  jr z,.set
  ld a,4

.set:
  ld (PPSTATE),a
  ret

; Rebuild version A (0 old, 1 new) in
; extent order from captured rows and
; compare CRC, records and logical
; length with the recorded tuple.

PPVER:
  ld (PPFAMI),a
  add a,a
  ld e,a
  ld d,0
  ld hl,PPCNT
  add hl,de
  ld a,(hl)
  inc hl
  add a,(hl)
  jp z,DSFOREIG
  ld (PPN),a
  ld hl,PPOLDT
  ld a,(PPFAMI)
  or a
  jr z,.base
  ld hl,PPNEWT

.base:
  ld (PPTAB),hl
  call DSINIT
  ld hl,0
  ld (PPRECS),hl
  ld (PPRECS+2),hl
  ld (PPLOG),hl
  ld (PPLOG+2),hl
  xor a
  ld (PPSUB),a
  ld (PPP),a

.entry:
  ld a,(PPP)
  ld l,a
  ld h,0
  add hl,hl
  ld de,(PPTAB)
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld a,d
  and e
  inc a
  jp z,DSFOREIG
  ld a,e
  and 3
  ld (PPROWI),a
  srl d
  rr e
  srl d
  rr e
  ld hl,RPROW
  call PPADDR
  ld a,(DPERR)
  or a
  ret nz
  call PPREAD
  ld a,(DPERR)
  or a
  ret nz
  ld a,(PPROWI)
  rrca
  rrca
  rrca
  ld l,a
  ld h,0
  ld de,PPBUF
  add hl,de
  ld de,PPROW
  ld bc,32
  ldir
  ld a,(PPROW+15)
  cp 129
  jp nc,DSFOREIG
  ld l,a
  ld h,0
  ld a,(PPEXM)
  ld b,a
  ld a,(PPROW+12)
  and b
  ld d,a
  ld e,0
  srl d
  rr e
  add hl,de
  ld (PPER),hl
  ld a,(PPP)
  inc a
  ld hl,PPN
  cp (hl)
  jr z,.last
  ld a,(PPEXM)
  inc a
  ld d,a
  ld e,0
  srl d
  rr e
  ld hl,(PPER)
  or a
  sbc hl,de
  jp nz,DSFOREIG

.last:
  ld hl,0
  ld (PPQ),hl

.record:
  ld hl,(PPQ)
  ld de,(PPER)
  or a
  sbc hl,de
  jr z,.next
  ld a,(PPQ)
  ld e,a
  ld hl,PPROW
  call PPADDR
  ld a,(DPERR)
  or a
  ret nz
  call PPREAD
  ld a,(DPERR)
  or a
  ret nz
  ld ix,PPBUF
  ld c,128
  call DSUPDATE
  call PPTEXT
  ld hl,(PPRECS)
  inc hl
  ld (PPRECS),hl
  ld hl,(PPQ)
  inc hl
  ld (PPQ),hl
  jr .record

.next:
  ld hl,PPP
  inc (hl)
  ld a,(hl)
  ld hl,PPN
  cp (hl)
  jp nz,.entry
  call DSFINAL
  ld hl,RPHOLD+37
  ld a,(PPFAMI)
  or a
  jr z,.cmp
  ld hl,RPHOLD+62

.cmp:
  ld de,DSCRC
  ld b,4
  call DSCMP
  jp nz,DSFOREIG
  ld de,PPRECS
  ld b,8
  call DSCMP
  jp nz,DSFOREIG
  ret

; Logical length runs to the first SUB
; or physical end, as the identity
; reader defines it.

PPTEXT:
  ld a,(PPSUB)
  or a
  ret nz
  ld hl,PPBUF
  ld bc,128
  ld a,26
  cpir
  jr nz,.whole
  ld a,1
  ld (PPSUB),a
  ld a,127
  sub c
  jr .add

.whole:
  ld a,128

.add:
  ld e,a
  ld d,0
  ld hl,(PPLOG)
  add hl,de
  ld (PPLOG),hl
  ret nc
  ld hl,(PPLOG+2)
  inc hl
  ld (PPLOG+2),hl
  ret

PPACT:    DB    0
PPOPX:    DB    0
PPFLAG:   DB    0
PPQUICK:  DB    0
PPWSTATE: DB    0
PPRENS:   DB    0
PPLAST:   DB    0
PPRRES:   DB    0
PPOK:     DB    0
PPSTATE:  DB    0
PPFAMI:   DB    0
PPROWS:   DB    0
PPROWI:   DB    0
PPEXM:    DB    0
PPBLM:    DB    0
PPN:      DB    0
PPP:      DB    0
PPSUB:    DB    0
PPCNT:    DS    4
PPSLOT:   DW    0
PPCPTR:   DW    0
PPRPTR:   DW    0
PPDEST:   DW    0
PPTAB:    DW    0
PPER:     DW    0
PPQ:      DW    0
PPRECS:   DS    4
PPLOG:    DS    4
PPROW:    DS    32
PPOLDT:   DS    128
PPNEWT:   DS    128
PPCAP:    DS    128
PPBUF:    DS    128
