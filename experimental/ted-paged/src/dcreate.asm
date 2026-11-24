; Create only after checked absence.
; Retain every uncertain partial file.
; DCMODE 0 full fill, 1 block starts.
; DCB1 certifies reservation, not Save.

DCCREATE:
  xor a
  ld (DCOK),a
  ld (DSGOOD),a
  ld (DSREADY),a
  ld (DGOK),a
  ld a,(DCACT)
  or a
  jp nz,DPLOCK
  ld a,(DPBUSY)
  or a
  jp nz,DPLOCK
  xor a
  ld (DCSTATE),a
  ld (DPERR),a
  ld a,1
  ld (DCACT),a
  call DCINPUT
  ld a,(DPERR)
  or a
  jr nz,DCFIN
  call DACHECK
  ld a,(DPERR)
  or a
  jr nz,DCFIN
  ld a,1
  ld (DPBUSY),a
  xor a
  ld (DAOK),a
  call DCRUN

DCFIN:
  call DPREST
  ld a,(DPERR)
  or a
  jr nz,.bad
  ld a,1
  ld (DCOK),a
  ld a,4
  ld (DCSTATE),a
  jr .done

.bad:
  xor a
  ld (DCOK),a
  ld (DSREADY),a
  ld (DSGOOD),a
  ld (DGOK),a

.done:
  xor a
  ld (DPBUSY),a
  ld (DCACT),a
  ret

DCINPUT:
  ld a,(DCMODE)
  cp 2
  jp nc,DSRANGE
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

DCRUN:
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
  ld de,$FF
  ld c,32
  call BDOS
  ld hl,DAUSER
  cp (hl)
  jp nz,DSFOREIG
  ld hl,DSFCB
  ld de,DSFCB+1
  ld bc,35
  ld (hl),0
  ldir
  ld a,(DPDRIVE)
  ld (DSFCB),a
  ld hl,DSNAME
  ld de,DSFCB+1
  ld bc,11
  ldir
  ld a,1
  ld (DCSTATE),a
  ld c,22
  call DSFILEIO
  cp 4
  jp nc,DSIO
  ld hl,1
  ld (DCSTEP),hl
  ld a,(DCMODE)
  or a
  jr z,.step
  ld a,(DSBSH)
  ld b,a

.shift:
  add hl,hl
  djnz .shift
  ld (DCSTEP),hl

.step:
  ld hl,DSBUF
  ld de,DSBUF+1
  ld bc,127
  ld (hl),0
  ldir
  ld hl,0
  ld (DCCELL),hl

.allocate:
  ld hl,(DCCELL)
  ld (DSFCB+33),hl
  xor a
  ld (DSFCB+35),a
  ld de,DSBUF
  ld c,26
  call BDOS
  or a
  jp nz,DSIO
  ld c,34
  call DSFILEIO
  or a
  jp nz,DSIO
  call DCNEXT
  jr c,.allocate
  call DSCLOSE
  ld a,(DPERR)
  or a
  ret nz
  call DSOPEN
  ld a,(DPERR)
  or a
  ret nz
  ld hl,0
  ld (DCCELL),hl

.readback:
  ld hl,(DCCELL)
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
  ld hl,DSBUF
  ld b,128

.zero:
  ld a,(hl)
  or a
  jp nz,DSIO
  inc hl
  djnz .zero
  call DCNEXT
  jr c,.readback
  call DSCLOSE
  ld a,(DPERR)
  or a
  ret nz
  call DSOPEN
  ld a,(DPERR)
  or a
  ret nz
  call DCHDR
  ld a,1
  ld (DSREADY),a
  call DGAUDIT
  ld a,(DPERR)
  or a
  ret nz
  ld a,1
  ld (DPBUSY),a
  ld a,2
  ld (DCSTATE),a
  ld hl,(DSNREC)
  ld (DSFCB+33),hl
  xor a
  ld (DSFCB+35),a
  ld de,DSHEAD
  ld c,26
  call BDOS
  or a
  jp nz,DSIO
  ld a,3
  ld (DCSTATE),a
  ld c,34
  call DSFILEIO
  or a
  jp nz,DSIO
  call DSCLOSE
  ld a,(DPERR)
  or a
  ret nz
  xor a
  ld (DPBUSY),a
  call DGPREP
  ret

DCNEXT:
  ld hl,(DCCELL)
  ld de,(DCSTEP)
  add hl,de
  ld (DCCELL),hl
  ld de,(DSFILE)
  or a
  sbc hl,de
  ret

DCHDR:
  ld hl,DSHEAD
  ld de,DSHEAD+1
  ld bc,127
  ld (hl),0
  ldir
  ld hl,DSMAGIC
  ld de,DSHEAD
  ld bc,5
  ldir
  ld a,(DPDRIVE)
  ld (DSHEAD+5),a
  ld a,(DAUSER)
  ld (DSHEAD+6),a
  ld hl,DSNONCE
  ld de,DSHEAD+8
  ld bc,8
  ldir
  ld hl,DPTOTAL
  ld de,DSHEAD+16
  ld bc,2
  ldir
  ld hl,DSNREC
  ld de,DSHEAD+18
  ld bc,4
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
  ret

DCMODE:   DB    1
DCACT:    DB    0
DCOK:     DB    0
DCSTATE:  DB    0
DCSTEP:   DW    0
DCCELL:   DW    0
