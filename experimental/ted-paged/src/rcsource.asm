; Reconstruct complete before/after CRC
; from checked journal plus unaffected
; current source. Mixed touched bytes
; must each equal their old/new value.
; No source writes; no cached baseline.

RCSOURCE:
  xor a
  ld (JPREVOK),a
  ld a,3
  ld (RCMATCH),a
  ld hl,JSRCFCB
  ld de,JSRCFCB+1
  ld bc,35
  ld (hl),0
  ldir
  ld a,(JHEAD+6)
  ld (JSRCFCB),a
  ld hl,JHEAD+8
  ld de,JSRCFCB+1
  ld bc,11
  ldir
  ld de,JSRCFCB
  ld c,15
  call BDOS
  inc a
  jp z,JIOERR
  ld de,JSRCFCB
  ld c,35
  call BDOS
  ld a,h
  or a
  jp nz,JIOERR
  ld hl,JTEMP
  call ZERO32
  ld hl,JSRCFCB+33
  ld de,JTEMP
  ld bc,3
  ldir
  ld hl,JTEMP
  ld de,JPHYS
  call CMP32
  jp nz,JCONFL
  ld hl,RCBECRC
  call JINITCRC
  ld hl,RCAFCRC
  call JINITCRC
  ld hl,RCREC
  call ZERO32
  ld hl,JINDEX
  call ZERO32
  ld hl,RCJPOS
  call ZERO32
  ld a,4
  ld (RCJPOS),a
  call RCNEXT

.group:
  ld a,(JERR)
  or a
  ret nz
  ld hl,RCREC
  ld de,JPHYS
  call CMP32
  jp z,.finish
  ld hl,RCCUR
  call JZERO512
  ld hl,JSRCFCB
  ld (JFILE),hl
  ld hl,JRNUM
  ld de,RCREC
  call COPY32
  ld hl,RCCUR
  ld (JBUF),hl
  xor a
  ld (RCLEFT),a

.read:
  ld a,1
  ld (JRECS),a
  call JREAD
  ld a,(JERR)
  or a
  ret nz
  ld hl,RCLEFT
  inc (hl)
  ld hl,JRNUM
  ld de,JPHYS
  call CMP32
  jr z,.loaded
  ld a,(RCLEFT)
  cp 4
  jr nz,.read

.loaded:
  ld hl,RCNEXTSR
  ld de,JRNUM
  call COPY32
  ld ix,RCCUR
  ld iy,RCCUR
  ld a,(RCHAVE)
  or a
  jr z,.hash
  ld hl,RCREC
  ld de,JPACK+4
  call CMP32
  jp c,JBAD
  jr nz,.hash
  ld a,(RCLEFT)
  ld b,a
  ld c,0
  srl b
  rr c
  ld hl,RCCUR
  ld de,JBEFORE
  ld ix,JAFTER

.compat:
  ld a,(de)
  cp (hl)
  jr z,.old
  ld a,(ix+0)
  cp (hl)
  jp nz,JCONFL
  ld a,(RCMATCH)
  and $FE
  ld (RCMATCH),a

.old:
  ld a,(ix+0)
  cp (hl)
  jr z,.equal
  ld a,(RCMATCH)
  and $FD
  ld (RCMATCH),a

.equal:
  inc hl
  inc de
  inc ix
  dec bc
  ld a,b
  or c
  jr nz,.compat
  ld ix,JBEFORE
  ld iy,JAFTER

.hash:
  ld (RCAFADDR),iy
  ld a,(RCLEFT)
  ld (RCBLOCKS),a

.before:
  ld hl,RCBECRC
  ld c,128
  call JUPDATE
  ld hl,RCBLOCKS
  dec (hl)
  jr nz,.before
  ld ix,(RCAFADDR)
  ld a,(RCLEFT)
  ld (RCBLOCKS),a

.after:
  ld hl,RCAFCRC
  ld c,128
  call JUPDATE
  ld hl,RCBLOCKS
  dec (hl)
  jr nz,.after
  ld a,(RCHAVE)
  or a
  jr z,.next
  ld hl,RCREC
  ld de,JPACK+4
  call CMP32
  jr nz,.next
  ld hl,JINDEX
  call INC32
  call RCNEXT

.next:
  ld hl,RCREC
  ld de,RCNEXTSR
  call COPY32
  jp .group

.finish:
  ld a,(RCHAVE)
  or a
  jp nz,JBAD
  ld hl,RCBECRC
  call JINVERT
  ld hl,RCAFCRC
  call JINVERT
  ld hl,RCBECRC
  ld de,JHEAD+40
  call CMP32
  jp nz,JCONFL
  ld hl,RCAFCRC
  ld de,JHEAD+44
  call CMP32
  jp nz,JCONFL
  ret

RCNEXT:
  xor a
  ld (RCHAVE),a
  ld hl,JINDEX
  ld de,JCOUNT
  call CMP32
  ret z
  ld a,(RCPICK)
  ld (JCOPY),a
  call JSELECT
  ld hl,JRNUM
  ld de,RCJPOS
  call COPY32
  call JREADP
  ld a,(JERR)
  or a
  ret nz
  ld hl,RCJPOS
  ld de,JRNUM
  call COPY32
  ld a,1
  ld (RCHAVE),a
  ret

RCREC:    DS    4
RCNEXTSR: DS    4
RCJPOS:   DS    4
RCBECRC:  DS    4
RCAFCRC:  DS    4
RCAFADDR: DW    0
RCHAVE:   DB    0
RCLEFT:   DB    0
RCBLOCKS: DB    0

RCMATCH:  DB    0
