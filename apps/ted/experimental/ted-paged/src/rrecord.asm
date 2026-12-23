; Single recorded request. Flag zero
; grants no replay authority. RPFMASK
; admits only flag zero unless the
; partition entries widen it.
; Expected old/new identities required
; before the sole private-header write.

RPWRITE:
  ld a,1
  jr RPSTART

RPFRESH:
  ld a,2
  jr RPSTART

RPLOAD:
  xor a

RPSTART:
  ld b,a
  xor a
  ld (RPOK),a
  ld (RPFOK),a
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
  ld (RPOP),a
  ld a,1         ; Flag zero alone.
  ld (RPFMASK),a
  xor a
  ld (RPSTATE),a
  ld (RPFIND),a
  ld (DPERR),a
  ld a,1
  ld (RPACT),a
  ld (DPBUSY),a
  call DPREST
  ld a,(DPPEND)
  or a
  jr nz,RPFIN
  call RPRUN

RPFIN:
  call DPREST
  ld a,(DPERR)
  or a
  jr nz,.done
  ld a,1
  ld (RPOK),a
  ld a,(RPOP)
  cp 1
  jr nz,.fresh
  ld a,2
  ld (RPSTATE),a
  jr .done

.fresh:
  cp 2
  jr nz,.done
  ld a,1
  ld (RPFOK),a

.done:
  xor a
  ld (RPACT),a
  ld (DPBUSY),a
  ld (RIBOK),a
  ld (SCOK),a
  ld (DSREADY),a
  ld (DSGOOD),a
  ld (IDREADY),a
  ld (IDOK),a
  ret

RPRUN:
  call SCINPUT
  ld a,(DPERR)
  or a
  ret nz
  ld hl,DSNAME
  ld de,RPCAT
  ld b,11
  call DSCMP
  jp nz,DSRANGE
  ld a,(RPOP)
  cp 1
  jr nz,.read
  xor a
  ld (DPBUSY),a
  call RPMAKE
  ld a,(DPERR)
  or a
  ret nz

.read:
  ld a,1
  ld (DPBUSY),a
  call RPREAD
  ld a,(DPERR)
  or a
  ret nz
  ld a,(RPOP)
  cp 2
  ret nz
  call RIRUN
  ld a,(DPERR)
  or a
  ret nz
  ld hl,RIOLD
  ld de,RPHOLD+37
  ld b,50
  call DSCMP
  jp nz,DSFOREIG
  ret

RPMAKE:
  call RIBIND
  ld a,(DPERR)
  or a
  ret nz
  ld hl,RIOLD
  ld de,RPINOLD
  ld b,50
  call DSCMP
  jp nz,DSFOREIG
  call RPBUILD
  ld a,1
  ld (DPBUSY),a
  ld (RPFIND),a
  call RPBODY
  ld a,(DPERR)
  or a
  ret nz
  call RPAT
  ld a,(DPERR)
  or a
  ret nz
  call RPHCRC
  ld c,29
  ld de,0
  call BDOS
  ld a,(DPDRIVE)
  and l
  jp nz,DSFOREIG
  call DSOPEN
  ld a,(DPERR)
  or a
  ret nz
  ld hl,(DSNREC)
  ld (DSFCB+33),hl
  xor a
  ld (DSFCB+35),a
  ld de,RPHOLD
  ld c,26
  call BDOS
  or a
  jp nz,DSIO
  ld a,1
  ld (RPSTATE),a
  ld c,34
  call DSFILEIO
  or a
  jp nz,DSIO
  jp DSCLOSE

RPBUILD:
  ld hl,RPHOLD
  ld de,RPHOLD+1
  ld bc,127
  ld (hl),0
  ldir
  ld hl,RPMAGIC
  ld de,RPHOLD
  ld bc,5
  ldir
  ld a,(DPDRIVE)
  ld (RPHOLD+5),a
  dec a
  ld (RPHOLD+99),a
  ld a,(RIUSER)
  ld (RPHOLD+6),a
  ld hl,DSNONCE
  ld de,RPHOLD+8
  ld bc,8
  ldir
  ld hl,DPTOTAL
  ld de,RPHOLD+16
  ld bc,2
  ldir
  ld hl,DSNREC
  ld de,RPHOLD+18
  ld bc,4
  ldir
  ld hl,RIBCRC
  ld de,RPHOLD+22
  ld bc,4
  ldir
  ld hl,DSNAME
  ld de,RPHOLD+26
  ld bc,11
  ldir
  ld hl,RIOLD
  ld de,RPHOLD+37
  ld bc,50
  ldir
  ld hl,RINAMES+22
  ld de,RPHOLD+87
  ld bc,11
  ldir
  ld a,(DSBSH)
  ld (RPHOLD+98),a
  ld hl,(DSDSM)
  ld (RPHOLD+100),hl
  ret

RPREAD:
  xor a
  ld (RPFIND),a
  call RPSETUP
  ld a,(DPERR)
  or a
  ret nz
  call DSOPEN
  ld a,(DPERR)
  or a
  ret nz
  ld hl,(DSNREC)
  ld (DSFCB+33),hl
  xor a
  ld (DSFCB+35),a
  ld de,RPHOLD
  ld c,26
  call BDOS
  or a
  jp nz,DSIO
  ld c,33
  call DSFILEIO
  or a
  jp nz,DSIO
  call RPHEAD
  ld a,(DPERR)
  or a
  ret nz
  call RPBODY
  ld a,(DPERR)
  or a
  ret nz
  jp RPAT

RPBODY:
  call RPSETUP
  ld a,(DPERR)
  or a
  ret nz
  call RPGEOM
  ld a,(DPERR)
  or a
  ret nz
  call DSOPEN
  ld a,(DPERR)
  or a
  ret nz
  ld a,(RPHOLD+6)
  ld (DSHEAD+6),a
  ld (RIUSER),a
  ld a,1
  ld (DSREADY),a
  call DGAUDIT
  ld a,(DPERR)
  or a
  ret nz
  ld a,1
  ld (DPBUSY),a
  call SCOWN
  ld hl,SCOWNER
  ld de,RPROW
  ld bc,32
  ldir
  call RPSETUP
  ld a,(DPERR)
  or a
  ret nz
  call DSOPEN
  ld a,(DPERR)
  or a
  ret nz
  ld hl,RPHOLD+37
  ld de,RIOLD
  ld bc,50
  ldir
  ld hl,RPHOLD+22
  ld de,RIBCRC
  ld bc,4
  ldir
  jp RPSCAN

RPSETUP:
  call DPREST
  ld a,(DPPEND)
  or a
  ret nz
  jp SCGEOM

RPAT:
  ld hl,(RPHOLD+102)
  ld (DPFIRST),hl
  ld hl,1
  ld (DPCOUNT),hl
  xor a
  ld (DPBUSY),a
  call DPREAD
  ld a,(DPERR)
  or a
  ret nz
  ld a,1
  ld (DPBUSY),a
  ld a,(DPN)
  cp 1
  jp nz,DSIO
  ld hl,DPOUT
  ld de,RPROW
  ld b,32
  call DSCMP
  jp nz,DSFOREIG
  ret

RPHEAD:
  call RPHCRC0
  ld hl,DSCRC
  ld de,RPHOLD+124
  ld b,4
  call DSCMP
  jp nz,DSFOREIG
  ld hl,RPHOLD
  ld de,RPMAGIC
  ld b,5
  call DSCMP
  jp nz,DSFOREIG
  ld a,(DPDRIVE)
  ld hl,RPHOLD+5
  cp (hl)
  jp nz,DSFOREIG
  ld de,$FF
  ld c,32
  call BDOS
  ld hl,RPHOLD+6
  cp (hl)
  jp nz,DSFOREIG

; Flag 0 recorded, 1 prepared, 2
; complete. Bit n of RPFMASK admits n.

  ld a,(RPHOLD+7)
  cp 3
  jp nc,DSFOREIG
  ld b,a
  inc b
  ld a,(RPFMASK)

.flag:
  rrca
  djnz .flag
  jp nc,DSFOREIG
  ld hl,RPHOLD+8
  ld de,DSNONCE
  ld b,8
  call DSCMP
  jp nz,DSFOREIG
  ld hl,RPHOLD+26
  ld de,RPCAT
  ld b,11
  call DSCMP
  jp nz,DSFOREIG
  ld hl,RPHOLD+87
  ld de,RINAMES+22
  ld b,11
  call DSCMP
  jp nz,DSFOREIG
  ld hl,RPHOLD+104
  ld b,20

.zero:
  ld a,(hl)
  or a
  jp nz,DSFOREIG
  inc hl
  djnz .zero
  ld hl,RPHOLD+37
  ld de,RINAMES
  call RPID
  ld a,(DPERR)
  or a
  ret nz
  ld hl,RPHOLD+62
  ld de,RINAMES+11
  call RPID
  ld a,(DPERR)
  or a
  ret nz
  ld hl,(RPHOLD+102)
  ld de,(DPTOTAL)
  or a
  sbc hl,de
  jp nc,DSFOREIG
  jp RPGEOM

RPGEOM:
  ld hl,RPHOLD+16
  ld de,DPTOTAL
  ld b,2
  call DSCMP
  jp nz,DSFOREIG
  ld hl,RPHOLD+18
  ld de,DSNREC
  ld b,4
  call DSCMP
  jp nz,DSFOREIG
  ld a,(DSBSH)
  ld hl,RPHOLD+98
  cp (hl)
  jp nz,DSFOREIG
  inc hl
  ld a,(DPDRIVE)
  dec a
  cp (hl)
  jp nz,DSFOREIG
  ld hl,RPHOLD+100
  ld de,DSDSM
  ld b,2
  call DSCMP
  jp nz,DSFOREIG
  ret

RPID:
  ld (RPIDPTR),hl
  ld bc,12
  add hl,bc
  ld a,(RPHOLD+6)
  cp (hl)
  jp nz,DSFOREIG
  inc hl
  ld a,(DPDRIVE)
  cp (hl)
  jp nz,DSFOREIG
  inc hl
  ld b,11
  call DSCMP
  jp nz,DSFOREIG
  ld hl,(RPIDPTR)
  ld de,6
  add hl,de
  ld a,(hl)
  inc hl
  or (hl)
  jp nz,DSFOREIG
  ld hl,(RPIDPTR)
  ld de,4
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld hl,8193
  or a
  sbc hl,de
  jp c,DSFOREIG
  jp z,DSFOREIG
  ex de,hl
  ld de,0
  ld b,7

.bytes:
  add hl,hl
  rl e
  rl d
  djnz .bytes
  ld (RPLIMIT),hl
  ld (RPLIMIT+2),de
  ld hl,(RPIDPTR)
  ld de,11
  add hl,de
  ld de,RPLIMIT+3
  ld b,4

.bound:
  ld a,(de)
  cp (hl)
  jp c,DSFOREIG
  ret nz
  dec hl
  dec de
  djnz .bound
  ret

RPHCRC:
  call RPHCRC0
  ld hl,DSCRC
  ld de,RPHOLD+124
  ld bc,4
  ldir
  ret

RPHCRC0:
  call DSINIT
  ld ix,RPHOLD
  ld c,124
  call DSUPDATE
  jp DSFINAL

; Snapshot parse reuses the complete
; allocation/family proof, not names
; inferred from a private suffix.

RPSCAN:
  ld hl,(DSDSM)
  ld de,4096
  or a
  sbc hl,de
  jp nc,DSRANGE
  ld hl,DABITS
  ld de,DABITS+1
  ld bc,511
  ld (hl),0
  ldir
  ld a,$F0
  ld (DABITS),a
  ld a,255
  ld (DAUSER),a
  xor a
  ld (RPSEEN),a
  ld hl,4
  ld (DAUSED),hl
  ld hl,0
  ld (DADFREE),hl
  ld (RPSLOT),hl
  ld (DSREC),hl
  ld (RICOUNT),hl
  ld (RICOUNT+2),hl
  ld hl,RIBITS
  ld de,RIBITS+1
  ld bc,15
  ld (hl),0
  ldir
  ld hl,(DSDSM)
  ld b,3

.bytes:
  srl h
  rr l
  djnz .bytes
  inc hl
  ld (DABYTES),hl
  ld c,27
  call BDOS
  ld a,h
  and $80
  jp z,DSIO
  ld (DAALV),hl
  ld de,(DABYTES)
  dec de
  add hl,de
  jp c,DSIO
  call DSINIT

.record:
  ld hl,(DSREC)
  ld (DSFCB+33),hl
  xor a
  ld (DSFCB+35),a
  ld de,IDBUF
  ld c,26
  call BDOS
  or a
  jp nz,DSIO
  ld c,33
  call DSFILEIO
  or a
  jp nz,DSIO
  ld hl,IDBUF
  ld (RIROWPTR),hl
  ld a,4
  ld (RPROWS),a

.row:
  ld hl,(RIROWPTR)
  ld (DAROW),hl
  call DAENTRY
  ld a,(DPERR)
  or a
  ret nz
  call RIROW
  ld a,(DPERR)
  or a
  ret nz
  call RPSTAMP
  ld a,(DPERR)
  or a
  ret nz
  ld ix,(RIROWPTR)
  ld c,32
  call DSUPDATE
  ld hl,(RPSLOT)
  inc hl
  ld (RPSLOT),hl
  ld hl,(RIROWPTR)
  ld de,32
  add hl,de
  ld (RIROWPTR),hl
  ld hl,RPROWS
  dec (hl)
  jr nz,.row
  ld hl,(DSREC)
  inc hl
  ld (DSREC),hl
  ld de,(DSNREC)
  or a
  sbc hl,de
  jp nz,.record
  ld a,(RPSEEN)
  cp 1
  jp nz,DSFOREIG
  call DSFINAL
  ld hl,DSCRC
  ld de,RPHOLD+22
  ld b,4
  call DSCMP
  jp nz,DSFOREIG
  ld hl,DABITS
  ld de,(DAALV)
  ld bc,(DABYTES)

.vector:
  ld a,(de)
  cp (hl)
  jp nz,DSFOREIG
  inc hl
  inc de
  dec bc
  ld a,b
  or c
  jr nz,.vector
  xor a
  ld (RIFAM),a
  call RICOVER
  ld a,(DPERR)
  or a
  ret nz
  ld a,1
  ld (RIFAM),a
  jp RICOVER

RPSTAMP:
  ld hl,(RIROWPTR)
  ld a,(RPHOLD+6)
  cp (hl)
  ret nz
  call RPNAME
  ret nz
  ld hl,RPSEEN
  inc (hl)
  ld a,(hl)
  cp 1
  jp nz,DSFOREIG
  ld hl,(RIROWPTR)
  ld de,RPROW
  ld b,32
  call DSCMP
  jp nz,DSFOREIG
  ld hl,(RPSLOT)
  ld a,(RPFIND)
  or a
  jr z,.check
  ld (RPHOLD+102),hl
  ret

.check:
  ld de,(RPHOLD+102)
  or a
  sbc hl,de
  jp nz,DSFOREIG
  ret

RPNAME:
  ld hl,(RIROWPTR)
  inc hl
  ld de,RPCAT
  ld b,11

.byte:
  ld a,(hl)
  and $7F
  ld c,a
  ld a,(de)
  cp c
  ret nz
  inc hl
  inc de
  djnz .byte
  ret

RPMAGIC:  DB    "RPI1",1
RPCAT:    DB    "CATALOG DAT"
RPOP:     DB    0
RPACT:    DB    0
RPOK:     DB    0
RPFOK:    DB    0
RPSTATE:  DB    0
RPFMASK:  DB    1
RPFIND:   DB    0
RPSEEN:   DB    0
RPROWS:   DB    0
RPSLOT:   DW    0
RPIDPTR:  DW    0
RPLIMIT:  DS    4
RPINOLD:  DS    25
RPINNEW:  DS    25
RPHOLD:   DS    128
RPROW:    DS    32
