; Live checked journal readback.
; Expected CRC/count are from prep.
; Cold-restart parsing is separate work.

JCHKPAIR:
  xor a
  ld (JCOPY),a

.copy:
  call JSELECT
  ld hl,JRNUM
  call ZERO32
  ld hl,JHEAD
  ld (JBUF),hl
  call JREAD512
  ld a,(JERR)
  or a
  ret nz
  ld ix,JHEAD
  call JCRC508
  ld hl,JHCRC
  ld de,JTEMP
  call CMP32
  jp nz,JBAD
  ld hl,JHCRC
  ld de,JLASTCRC
  call CMP32
  jp nz,JBAD
  ld hl,JBODYCRC
  call JINITCRC
  ld hl,JINDEX
  call ZERO32
  xor a
  ld (JPREVOK),a

.packet:
  ld hl,JINDEX
  ld de,JCOUNT
  call CMP32
  jr z,.body
  call JREADP
  ld a,(JERR)
  or a
  ret nz
  ld ix,JPACK
  call JACCBODY
  ld ix,JBEFORE
  call JACCBODY
  ld ix,JAFTER
  call JACCBODY
  ld hl,JINDEX
  call INC32
  jr .packet

.body:
  ld hl,JBODYCRC
  call JINVERT
  ld hl,JBODYCRC
  ld de,JHEAD+52
  call CMP32
  jp nz,JBAD
  ld hl,JRNUM
  ld de,JLASTREC
  call CMP32
  jp nz,JBAD
  ld hl,JMARK
  ld (JBUF),hl
  call JREAD512
  ld a,(JERR)
  or a
  ret nz
  ld a,(JALLOW)
  or a
  jr z,.blank
  cp 2
  jr z,.retire
  cp 1
  jp nz,JBAD
  call JMARKOK
  ld a,(JERR)
  or a
  ret nz
  jr .size

.retire:
  ld a,(JCOPY)
  or a
  jr nz,.mate
  call JMARKOK
  ld a,(JERR)
  or a
  ret nz
  jr .size

.mate:
  call JMARKOK
  ld a,(JERR)
  or a
  jr z,.size
  xor a
  ld (JERR),a
  ld a,(JMKIND)
  xor 3
  ld (JMKIND),a
  call JMARKOK
  ld a,(JTERM)
  ld (JMKIND),a
  ld a,(JERR)
  or a
  jp z,JCONFL
  xor a
  ld (JERR),a
  ld a,1
  ld (JNEED),a
  jr .size

.blank:
  ld hl,JMARK
  ld bc,512
  ld d,0

.zero:
  ld a,(hl)
  or d
  ld d,a
  inc hl
  dec bc
  ld a,b
  or c
  jr nz,.zero
  ld a,d
  or a
  jp nz,JBAD

.size:
  ld hl,JENDREC
  ld de,JRNUM
  call COPY32
  ld de,(JFILE)
  ld c,35
  call BDOS
  ld a,h
  or a
  jp nz,JIOERR
  ld hl,JTEMP
  call ZERO32
  ld hl,(JFILE)
  ld de,33
  add hl,de
  ld de,JTEMP
  ld bc,3
  ldir
  ld hl,JENDREC
  ld de,JTEMP
  call CMP32
  jp nz,JBAD
  ld hl,JCOPY
  inc (hl)
  ld a,(hl)
  cp 2
  jp nz,.copy
  ret

JREADP:
  ld hl,JPACK
  ld (JBUF),hl
  call JREAD512
  ld a,(JERR)
  or a
  ret nz
  ld hl,JBEFORE
  ld (JBUF),hl
  call JREAD512
  ld a,(JERR)
  or a
  ret nz
  ld hl,JAFTER
  ld (JBUF),hl
  call JREAD512
  ld a,(JERR)
  or a
  ret nz
  ld hl,JPACK
  ld de,JPMAGIC
  ld b,4
  call IDCMP
  jp nz,JBAD
  ld ix,JPACK
  call JCRC508
  ld hl,JPCRC
  ld de,JTEMP
  call CMP32
  jp nz,JBAD
  ld hl,JPACK+12
  ld de,JINDEX
  call CMP32
  jp nz,JBAD
  ld hl,JPACK+24
  ld de,JHEAD+40
  call CMP32
  jp nz,JBAD
  ld hl,JPACK+28
  ld de,JHEAD+20
  call CMP32
  jp nz,JBAD
  ld hl,JPACK+32
  ld de,JHEAD+24
  call CMP32
  jp nz,JBAD
  ld a,(JPACK+4)
  and 3
  jp nz,JBAD
  ld hl,JPACK+4
  ld de,JPHYS
  call CMP32
  jp c,JBAD
  jp z,JBAD
  ld a,(JPREVOK)
  or a
  jr z,.first
  ld hl,JPACK+4
  ld de,JPREV
  call CMP32
  jp nc,JBAD

.first:
  ld hl,JPREV
  ld de,JPACK+4
  call COPY32
  ld a,1
  ld (JPREVOK),a
  ld hl,JTEMP
  ld de,JPHYS
  call COPY32
  ld hl,JTEMP
  ld de,JPACK+4
  call SUB32
  ld hl,(JTEMP+2)
  ld a,h
  or l
  jr nz,.full
  ld hl,(JTEMP)
  ld de,4
  or a
  sbc hl,de
  ld a,4
  jr nc,.four
  add hl,de
  ld a,l
  jr .four

.full:
  ld a,4

.four:
  ld hl,JPACK+8
  cp (hl)
  jp nz,JBAD
  ld (JNVALID),a
  ld ix,JBEFORE
  call JCRC512
  ld hl,JPACK+16
  ld de,JTEMP
  call CMP32
  jp nz,JBAD
  ld ix,JAFTER
  call JCRC512
  ld hl,JPACK+20
  ld de,JTEMP
  call CMP32
  jp nz,JBAD
  ret

JPREVOK:  DB    0
JPREV:    DS    4
JENDREC:  DS    4
JALLOW:   DB    0

JNEED:    DB    0
