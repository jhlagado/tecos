; Same-volume preallocated body only.
; DCB1 reserved header is not intent.
; Source namespace never changed.

DSBUF     EQU   DPOUT
DSHEAD    EQU   DPOUT+128

DSCAP:
  ld a,1
  jr DSSTART

DSCHECK:
  xor a
  jr DSSTART

DSPREP:
  ld a,2

DSSTART:
  ld b,a
  xor a
  ld (DSGOOD),a
  ld (DSREADY),a
  ld (DSSTATE),a
  ld a,(DPBUSY)
  or a
  jp nz,DPLOCK
  ld a,b
  ld (DSOP),a
  xor a
  ld (DPERR),a
  ld (DSGOOD),a
  ld (DSREADY),a
  ld (DSSTATE),a
  ld a,1
  ld (DPBUSY),a
  call DPREST
  ld a,(DPPEND)
  or a
  jp nz,DSREL
  call DSRUN
  jp DSFIN

DSRUN:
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
  ld a,l
  and 3
  jp nz,DSRANGE
  ld a,h
  or l
  jp z,DSRANGE
  ld de,513
  or a
  sbc hl,de
  jp nc,DSRANGE
  ld hl,(DPTOTAL)
  srl h
  rr l
  srl h
  rr l
  ld (DSNREC),hl
  inc hl
  ld (DSFILE),hl
  call DSOPEN
  ld a,(DPERR)
  or a
  ret nz
  ld hl,(DSNREC)
  ld (DSFCB+33),hl
  ld a,0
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
  call DSHCHECK
  ld a,(DPERR)
  or a
  ret nz
  call DSCLOSE
  ld a,(DPERR)
  or a
  ret nz
  call DSOPEN
  ld a,(DPERR)
  or a
  ret nz
  ld a,(DSOP)
  cp 2
  ret z
  or a
  jr z,.check
  ld a,1
  ld (DSWRITE),a
  call DSSCAN
  ld a,(DPERR)
  or a
  ret nz
  call DSSAVCRC
  call DSCLOSE
  ld a,(DPERR)
  or a
  ret nz
  call DSOPEN
  ld a,(DPERR)
  or a
  ret nz

.check:
  call DSREAD
  ld a,(DPERR)
  or a
  ret nz
  ld a,(DSOP)
  or a
  jr z,.remember
  call DSMATCH
  jp nz,DSIO

.remember:
  call DSSAVCRC
  call DSCLOSE
  ld a,(DPERR)
  or a
  ret nz
  xor a
  ld (DSWRITE),a
  call DSSCAN
  ld a,(DPERR)
  or a
  ret nz
  call DSMATCH
  jp nz,DSFOREIG
  ret

DSOPEN:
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
  ld c,15
  call DSFILEIO
  cp 4
  jp nc,DSFOREIG
  ld a,(DSFCB+9)
  and $80
  jp nz,DSFOREIG
  ld c,35
  call DSFILEIO
  ld a,h
  or a
  jp nz,DSIO
  ld hl,(DSFCB+33)
  ld de,(DSFILE)
  or a
  sbc hl,de
  jp nz,DSFOREIG
  ld a,(DSFCB+35)
  or a
  jp nz,DSFOREIG
  ld hl,(DSNREC)
  dec hl
  ld a,(DSBSH)
  ld b,a

.shift:
  srl h
  rr l
  djnz .shift
  inc l
  ld b,l
  ld hl,DSFCB+16

.map:
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld a,d
  or e
  jp z,DSFOREIG
  push hl
  ld hl,(DSDSM)
  or a
  sbc hl,de
  pop hl
  jp c,DSFOREIG
  djnz .map
  ret

DSHCHECK:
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
  ld de,DSMAGIC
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
  or a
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
  ld hl,DSHEAD+22
  ld b,102

.zero:
  ld a,(hl)
  or a
  jp nz,DSFOREIG
  inc hl
  djnz .zero
  ret

; One raw entry at a time. Four fill
; one output record. EOF is consumed
; before the last body record write.

DSSCAN:
  call DSINIT
  ld hl,0
  ld (DSSLOT),hl
  ld (DSREC),hl
  ld hl,DSBUF
  ld (DSPTR),hl
  ld hl,DPFCB
  ld de,DPFCB+1
  ld bc,35
  ld (hl),'?'
  ldir
  ld de,DPDMA
  ld c,26
  call BDOS
  or a
  jp nz,DSIO
  ld de,DPFCB
  ld c,17
  call BDOS

.entry:
  ld b,a
  ld a,h
  or a
  jp nz,DSIO
  ld a,b
  cp 4
  jp nc,DSIO
  ld a,(DSSLOT)
  and 3
  cp b
  jp nz,DSIO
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
  ld de,(DSPTR)
  ld bc,32
  ldir
  ld (DSPTR),de
  ld hl,(DSSLOT)
  inc hl
  ld (DSSLOT),hl
  ld de,(DPTOTAL)
  or a
  sbc hl,de
  jr z,.last
  ld a,(DSSLOT)
  and 3
  jr nz,.next
  call DSRECORD
  ld a,(DPERR)
  or a
  ret nz

.next:
  ld de,DPDMA
  ld c,26
  call BDOS
  or a
  jp nz,DSIO
  ld de,DPFCB
  ld c,18
  call BDOS
  jp .entry

.last:
  ld de,DPFCB
  ld c,18
  call BDOS
  ld b,a
  ld a,h
  or a
  jp nz,DSIO
  ld a,b
  inc a
  jp nz,DSIO
  call DSRECORD
  ld a,(DPERR)
  or a
  ret nz
  jp DSFINAL

DSRECORD:
  ld ix,DSBUF
  ld c,128
  call DSUPDATE
  ld a,(DSWRITE)
  or a
  jr z,.count
  ld a,1
  ld (DSSTATE),a
  ld hl,(DSREC)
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

.count:
  ld hl,(DSREC)
  inc hl
  ld (DSREC),hl
  ld hl,DSBUF
  ld (DSPTR),hl
  ret

DSREAD:
  call DSINIT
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
  ld hl,(DSREC)
  inc hl
  ld (DSREC),hl
  ld de,(DSNREC)
  or a
  sbc hl,de
  jr nz,.record
  jp DSFINAL

DSINIT:
  ld hl,$FFFF
  ld (DSCRC),hl
  ld (DSCRC+2),hl
  ret

DSUPDATE:
  ld hl,(DSCRC)
  ld de,(DSCRC+2)
  call CRCRUN
  ld (DSCRC),hl
  ld (DSCRC+2),de
  ret

DSFINAL:
  ld hl,DSCRC
  ld b,4

.byte:
  ld a,(hl)
  cpl
  ld (hl),a
  inc hl
  djnz .byte
  ret

DSSAVCRC:
  ld hl,DSCRC
  ld de,DSBODY
  ld bc,4
  ldir
  ret

DSMATCH:
  ld hl,DSCRC
  ld de,DSBODY
  ld b,4

DSCMP:
  ld a,(de)
  cp (hl)
  ret nz
  inc hl
  inc de
  djnz DSCMP
  ret

DSCLOSE:
  ld c,16
  call DSFILEIO
  cp 4
  jp nc,DSIO
  ld de,0
  ld c,48
  call BDOS
  or a
  jp nz,DSIO
  ret

DSFILEIO:
  ld de,DSFCB
  jp BDOS

DSRANGE:
  ld a,1
  jr DSFAIL

DSIO:
  ld a,2
  jr DSFAIL

DSFOREIG:
  ld a,3

DSFAIL:
  ld (DPERR),a
  ret

DSFIN:
  call DPREST
  ld a,(DPERR)
  or a
  jr nz,DSREL
  ld a,1
  ld (DSREADY),a
  ld a,(DSOP)
  cp 2
  jr z,DSREL
  ld a,1
  ld (DSGOOD),a
  ld a,(DSOP)
  or a
  jr z,DSREL
  ld a,2
  ld (DSSTATE),a

DSREL:
  xor a
  ld (DPBUSY),a
  ret

DSOP:     DB    0
DSWRITE:  DB    0
DSGOOD:   DB    0
DSREADY:  DB    0
DSSTATE:  DB    0
DSDPB:    DW    0
DSDSM:    DW    0
DSBSH:    DB    0
DSNREC:   DW    0
DSFILE:   DW    0
DSSLOT:   DW    0
DSREC:    DW    0
DSPTR:    DW    0
DSCRC:    DS    4
DSBODY:   DS    4
DSNONCE:  DS    4
DSSEQ:    DS    4
DSMAGIC:  DB    "DCB1",1
DSNAME:   DB    "CATALOG DAT"
DSFCB:    DS    36
