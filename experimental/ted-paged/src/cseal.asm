; Persist catalog CRC in a typed seal.
; No source publication authority.
; Cold check ignores unrelated changes,
; but audits current target ownership.

SCOWNER   EQU   DPOUT+256

SCSEAL:
  ld a,1
  jr SCSTART

SCCHECK:
  xor a

SCSTART:
  ld b,a
  xor a
  ld (SCOK),a
  ld (DSREADY),a
  ld (DSGOOD),a
  ld (DGOK),a
  ld a,(SCACT)
  or a
  jp nz,DPLOCK
  ld a,(DPBUSY)
  or a
  jp nz,DPLOCK
  ld a,b
  ld (SCOP),a
  xor a
  ld (SCSTATE),a
  ld (DPERR),a
  ld a,1
  ld (SCACT),a
  ld (DPBUSY),a
  call DPREST
  ld a,(DPPEND)
  or a
  jr nz,SCFIN
  call SCINPUT
  ld a,(DPERR)
  or a
  jr nz,SCFIN
  ld a,(SCOP)
  or a
  jr z,.check
  xor a
  ld (DPBUSY),a
  call SCPUT
  ld a,(DPERR)
  or a
  jr nz,SCFIN

.check:
  ld a,1
  ld (DPBUSY),a
  call SCRUN

SCFIN:
  call DPREST
  ld a,(DPERR)
  or a
  jr nz,.bad
  ld a,1
  ld (SCOK),a
  ld a,(SCOP)
  or a
  jr z,.done
  ld a,2
  ld (SCSTATE),a
  jr .done

.bad:
  xor a
  ld (DGOK),a

.done:
  xor a
  ld (DSREADY),a
  ld (DSGOOD),a
  ld (DPBUSY),a
  ld (SCACT),a
  ret

SCINPUT:
  ld hl,DSNONCE
  ld b,4
  xor a

.nonce:
  or (hl)
  inc hl
  djnz .nonce
  jp z,DSRANGE
  ld b,4
  xor a

.seq:
  or (hl)
  inc hl
  djnz .seq
  jp z,DSRANGE
  ret

; Frozen check proves body equals the
; current catalog before conversion.

SCPUT:
  call DGCHECK
  ld a,(DPERR)
  or a
  ret nz
  ld a,1
  ld (DPBUSY),a
  ld c,29
  ld de,0
  call BDOS
  ld a,(DPDRIVE)
  and l
  jp nz,DSFOREIG
  ld hl,SCMAGIC
  ld de,DSHEAD
  ld bc,5
  ldir
  ld a,1
  ld (DSHEAD+7),a
  ld hl,DSBODY
  ld de,DSHEAD+22
  ld bc,4
  ldir
  ld hl,DSNAME
  ld de,DSHEAD+26
  ld bc,11
  ldir
  call DSINIT
  ld ix,DSHEAD
  ld c,124
  call DSUPDATE
  call DSFINAL
  ld hl,DSCRC
  ld de,DSHEAD+124
  ld bc,4
  ldir
  call DSOPEN
  ld a,(DPERR)
  or a
  ret nz
  ld hl,(DSNREC)
  ld (DSFCB+33),hl
  xor a
  ld (DSFCB+35),a
  ld de,DSHEAD
  ld c,26
  call BDOS
  or a
  jp nz,DSIO
  ld a,1
  ld (SCSTATE),a
  ld c,34
  call DSFILEIO
  or a
  jp nz,DSIO
  jp DSCLOSE

SCRUN:
  call SCGEOM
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
  ld de,DSHEAD
  ld c,26
  call BDOS
  or a
  jp nz,DSIO
  ld c,33
  call DSFILEIO
  or a
  jp nz,DSIO
  call SCHEAD
  ld a,(DPERR)
  or a
  ret nz
  ld a,1
  ld (DSREADY),a
  call DGAUDIT
  ld a,(DPERR)
  or a
  ret nz
  ld a,1
  ld (DPBUSY),a
  call SCOWN
  call DSOPEN
  ld a,(DPERR)
  or a
  ret nz
  jp SCREAD

; Query geometry without a DCB1 header.
; Caller owns cleanup and the lock.

SCGEOM:
  ld a,(DPDRIVE)
  dec a
  cp 2
  jp nc,DSRANGE
  ld c,25
  ld de,0
  call BDOS
  cp 16
  jp nc,DSIO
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
  jp nz,DSIO
  ld c,31
  call BDOS
  ld a,h
  and $80
  jp z,DSIO
  ld (DSDPB),hl
  inc hl
  inc hl
  ld a,(DPDRIVE)
  add a,3
  cp (hl)
  jp nz,DSRANGE
  ld a,(hl)
  ld (DSBSH),a
  inc hl
  inc hl
  ld a,(DPDRIVE)
  dec a
  cp (hl)
  jp nz,DSRANGE
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld a,d
  or a
  jp z,DSRANGE
  ld (DSDSM),de
  ld hl,(DSDPB)
  ld de,7
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  inc hl
  ld (DPTOTAL),hl
  ld a,(DPDRIVE)
  cp h
  jp nz,DSRANGE
  ld a,l
  or a
  jp nz,DSRANGE
  srl h
  rr l
  srl h
  rr l
  ld (DSNREC),hl
  inc hl
  ld (DSFILE),hl
  ret

SCHEAD:
  call DSINIT
  ld ix,DSHEAD
  ld c,124
  call DSUPDATE
  call DSFINAL
  ld hl,DSCRC
  ld de,DSHEAD+124
  ld b,4
  call DSCMP
  jp nz,DSFOREIG
  ld hl,DSHEAD
  ld de,SCMAGIC
  ld b,5
  call DSCMP
  jp nz,DSFOREIG
  ld a,(DPDRIVE)
  ld hl,DSHEAD+5
  cp (hl)
  jp nz,DSFOREIG
  ld de,$FF
  ld c,32
  call BDOS
  ld hl,DSHEAD+6
  cp (hl)
  jp nz,DSFOREIG
  ld a,(DSHEAD+7)
  cp 1
  jp nz,DSFOREIG
  ld hl,DSHEAD+8
  ld de,DSNONCE
  ld b,8
  call DSCMP
  jp nz,DSFOREIG
  ld hl,DSHEAD+16
  ld de,DPTOTAL
  ld b,2
  call DSCMP
  jp nz,DSFOREIG
  ld hl,DSHEAD+18
  ld de,DSNREC
  ld b,4
  call DSCMP
  jp nz,DSFOREIG
  ld hl,DSHEAD+26
  ld de,DSNAME
  ld b,11
  call DSCMP
  jp nz,DSFOREIG
  ld hl,DSHEAD+37
  ld b,87

.zero:
  ld a,(hl)
  or a
  jp nz,DSFOREIG
  inc hl
  djnz .zero
  ret

; Reconstruct the audited current owner
; entry. Bind its exact bytes in body.

SCOWN:
  ld hl,SCOWNER
  ld de,SCOWNER+1
  ld bc,31
  ld (hl),0
  ldir
  ld a,(DSHEAD+6)
  ld (SCOWNER),a
  ld hl,DSNAME
  ld de,SCOWNER+1
  ld bc,11
  ldir
  ld a,(DGEX)
  ld (SCOWNER+12),a
  ld a,(DGRC)
  ld (SCOWNER+15),a
  ld hl,DGMAP
  ld de,SCOWNER+16
  ld bc,16
  ldir
  ret

SCREAD:
  call DSINIT
  xor a
  ld (SCSEEN),a
  ld hl,0
  ld (DSREC),hl

.record:
  ld hl,(DSREC)
  ld (DSFCB+33),hl
  xor a
  ld (DSFCB+35),a
  ld de,DSBUF
  ld c,26
  call BDOS
  or a
  jp nz,DSIO
  ld c,33
  call DSFILEIO
  or a
  jp nz,DSIO
  ld ix,DSBUF
  ld c,128
  call DSUPDATE
  ld hl,DSBUF
  ld (SCROWPTR),hl
  ld a,4
  ld (SCROWS),a

.row:
  call SCROW
  ld a,(DPERR)
  or a
  ret nz
  ld hl,(SCROWPTR)
  ld de,32
  add hl,de
  ld (SCROWPTR),hl
  ld hl,SCROWS
  dec (hl)
  jr nz,.row
  ld hl,(DSREC)
  inc hl
  ld (DSREC),hl
  ld de,(DSNREC)
  or a
  sbc hl,de
  jr nz,.record
  ld a,(SCSEEN)
  cp 1
  jp nz,DSFOREIG
  call DSFINAL
  ld hl,DSCRC
  ld de,DSHEAD+22
  ld b,4
  call DSCMP
  jp nz,DSFOREIG
  ret

SCROW:
  ld hl,(SCROWPTR)
  ld a,(DSHEAD+6)
  cp (hl)
  ret nz
  inc hl
  ld de,DSNAME
  ld b,11

.name:
  ld a,(hl)
  and $7F
  ld c,a
  ld a,(de)
  cp c
  ret nz
  inc hl
  inc de
  djnz .name
  ld hl,SCSEEN
  inc (hl)
  ld a,(hl)
  cp 1
  jp nz,DSFOREIG
  ld hl,(SCROWPTR)
  ld de,SCOWNER
  ld b,32
  call DSCMP
  jp nz,DSFOREIG
  ret

SCMAGIC:  DB    "DCS1",1
SCOP:     DB    0
SCACT:    DB    0
SCOK:     DB    0
SCSTATE:  DB    0
SCSEEN:   DB    0
SCROWS:   DB    0
SCROWPTR: DW    0
