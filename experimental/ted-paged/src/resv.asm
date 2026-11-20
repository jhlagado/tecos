; W05 allocation/reservation probe.
; Not a Save or a recovery journal.
; Check close/flush/readback; fixed DMA.
; All names preflighted before creates.
; On failure retain owned partial files;
; never delete or alter source data.

%INCLUDE "bdprobe.asm"

RINFO:
  xor a
  ld (RERR),a
  ld (RKNOWN),a
  ld a,(RWDRV)
  dec a
  cp 16
  jp nc,RRANGE
  ld a,(RSRC)
  dec a
  cp 16
  jp nc,RRANGE
  ld e,$FF
  ld c,45
  call BDOS
  ld e,$FF
  ld c,32
  call BDOS
  ld (RUSER),a
  ld hl,RSCFCB+12
  call RCLEAR24
  ld a,(RSRC)
  ld (RSCFCB),a
  ld de,RSCFCB
  ld c,15
  call BDOS
  inc a
  jp z,RIO
  ld de,RSCFCB
  ld c,35
  call BDOS
  ld a,h
  or a
  jp nz,RIO
  ld hl,(RSCFCB+33)
  ld (RPHYS),hl
  ld a,(RSCFCB+35)
  ld (RPHYS+2),a
  xor a
  ld (RPHYS+3),a
  ld de,RSCFCB
  ld c,16
  call BDOS
  inc a
  jp z,RIO
  ld c,25
  call BDOS
  ld (RDEFAULT),a
  ld a,(RWDRV)
  dec a
  ld e,a
  ld c,14
  call BDOS
  or a
  jr nz,.bad
  ld c,31
  call BDOS
  ld de,2
  add hl,de
  ld a,(hl)
  ld (RBSH),a
  inc hl
  inc hl
  ld a,(hl)
  ld (REXM),a
  inc hl
  ld de,RDSM
  ld bc,4
  ldir
  ld de,RDFREE
  ld c,26
  call BDOS
  xor a
  ld (RDFREE+3),a
  ld a,(RWDRV)
  dec a
  ld e,a
  ld c,46
  call BDOS
  or a
  jr z,.restore

.bad:
  ld a,2
  ld (RERR),a

.restore:
  ld a,(RDEFAULT)
  ld e,a
  ld c,14
  call BDOS
  or a
  jp nz,RIO
  ld a,(RERR)
  or a
  ret nz
  ld a,(RWDRV)
  ld (RINFDRV),a
  ld a,1
  ld (RKNOWN),a
  ret

RRESERVE:
  xor a
  ld (RERR),a
  ld (RVALID),a
  ld (RINDEX),a
  ld a,(RKNOWN)
  or a
  jp z,RRANGE
  ld a,(RFILES)
  dec a
  cp 8
  jp nc,RRANGE
  ld a,(RINFDRV)
  ld hl,RWDRV
  cp (hl)
  jp nz,RRANGE
  ld e,$FF
  ld c,32
  call BDOS
  ld hl,RUSER
  cp (hl)
  jp nz,RRANGE

.precheck:
  call RNAME
  call RLENGTH
  ld a,(RLEFT+3)
  or a
  jp nz,RRANGE
  ld a,(RLEFT+2)
  cp 2
  jp c,.open
  jp nz,RRANGE
  ld hl,(RLEFT)
  ld a,h
  or l
  jp nz,RRANGE

.open:
  ld de,RFCB
  ld c,15
  call BDOS
  inc a
  jp nz,RBUSY
  ld a,h
  or a
  jp nz,RIO
  call RNEXT
  jr nz,.precheck
  xor a
  ld (RINDEX),a
  ld hl,RBUF
  ld de,RBUF+1
  ld bc,127
  ld (hl),a
  ldir
  ld de,RBUF
  ld c,26
  call BDOS

.file:
  call RNAME
  ld de,RFCB
  ld c,22
  call BDOS
  inc a
  jp z,RIO
  call RLENGTH

.write:
  call RTEST
  jr z,.written
  ld de,RFCB
  ld c,34
  call BDOS
  or a
  jp nz,RIO
  call RSTEP
  jr .write

.written:
  call RCLOSE
  ld a,(RERR)
  or a
  ret nz
  xor a
  ld (RFCB+33),a
  ld (RFCB+34),a
  ld (RFCB+35),a
  call RLENGTH

.read:
  call RTEST
  jr z,.verified
  ld de,RFCB
  ld c,33
  call BDOS
  or a
  jp nz,RIO
  ld hl,RBUF
  ld b,128
  xor a

.byte:
  or (hl)
  inc hl
  djnz .byte
  jp nz,RIO
  call RSTEP
  jr .read

.verified:
  call RCLOSE
  ld a,(RERR)
  or a
  ret nz
  call RNEXT
  jr nz,.file
  ld a,1
  ld (RVALID),a
  ret

RCLOSE:
  ld de,RFCB
  ld c,16
  call BDOS
  inc a
  jp z,RIO
  ld e,0
  ld c,48
  call BDOS
  or a
  jp nz,RIO
  ret

RNAME:
  ld hl,RFCB
  ld (hl),0
  ld de,RFCB+1
  ld bc,35
  ldir
  ld a,(RWDRV)
  ld (RFCB),a
  ld hl,RTEXT
  ld de,RFCB+1
  ld bc,11
  ldir
  ld a,(RINDEX)
  add a,'0'
  ld (RFCB+4),a
  ret

RLENGTH:
  ld a,(RINDEX)
  add a,a
  add a,a
  ld e,a
  ld d,0
  ld hl,RLENS
  add hl,de
  ld de,RLEFT
  ld bc,4
  ldir
  ret

RTEST:
  ld hl,RLEFT
  ld b,4
  xor a

.byte:
  or (hl)
  inc hl
  djnz .byte
  ret

RSTEP:
  ld hl,RFCB+33
  inc (hl)
  jr nz,.count
  inc hl
  inc (hl)
  jr nz,.count
  inc hl
  inc (hl)

.count:
  ld hl,RLEFT
  ld b,4

.byte:
  ld a,(hl)
  dec (hl)
  or a
  ret nz
  inc hl
  djnz .byte
  ret

RNEXT:
  ld hl,RINDEX
  inc (hl)
  ld a,(RFILES)
  cp (hl)
  ret

RCLEAR24:
  ld (hl),0
  ld d,h
  ld e,l
  inc de
  ld bc,23
  ldir
  ret

RRANGE:
  ld a,1
  jr RFAIL

RIO:
  ld a,2
  jr RFAIL

RBUSY:
  ld a,4

RFAIL:
  ld (RERR),a
  ret

RERR:     DB    0
RVALID:   DB    0
RKNOWN:   DB    0
RWDRV:    DB    1
RSRC:     DB    1
RINFDRV:  DB    0
RDEFAULT: DB    0
RUSER:    DB    0
RFILES:   DB    8
RINDEX:   DB    0
RBSH:     DB    0
REXM:     DB    0
RDSM:     DS    2
RDRM:     DS    2
RPHYS:    DS    4
RDFREE:   DS    4
RLEFT:    DS    4
RLENS:    DS    32
RBUF:     DS    128
RTEXT:    DB    "RSV0    $$$"
RFCB:     DS    36
RSCFCB:   DB    1,"SOURCE  TXT"
  DS 24
