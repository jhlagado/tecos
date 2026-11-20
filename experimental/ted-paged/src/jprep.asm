; Prepare current-before/after groups.
; No source writes. First scope keeps
; logical/physical source size fixed.

JPREP:
  xor a
  ld (JERR),a
  ld (JREADY),a
  ld (JNOOP),a
  ld (JCREATED),a
  ld (JCHANGED),a
  ld (JRESULT),a
  ld a,(EDOPEN)
  or a
  jp z,JCLOSED
  ld a,(OVREADY)
  or a
  jp z,JCLOSED
  ld a,(OVWORK)
  ld (JWORK),a
  ld hl,OVDFCB
  cp (hl)
  jp nz,JCONFL
  call IDVERIFY
  ld a,(IDERR)
  or a
  jr z,.identity
  cp 3
  jp z,JCONFL
  jp JIOERR

.identity:
  ld hl,DOCLEN
  ld de,IDBASE+8
  call CMP32
  jp nz,JRANGE
  ld hl,LENGTH
  ld de,IDBASE+8
  call CMP32
  jp nz,JRANGE
  ld hl,OVSIZE
  ld de,IDBASE+4
  call CMP32
  jp nz,JRANGE
  ld a,(IDBASE+13)
  ld hl,OVSFCB
  cp (hl)
  jp nz,JCONFL
  ld hl,IDBASE+14
  ld de,OVSFCB+1
  ld b,11

.name:
  ld a,(de)
  and $7F
  cp (hl)
  jp nz,JCONFL
  inc hl
  inc de
  djnz .name
  ld hl,JSRCFCB
  ld de,JSRCFCB+1
  ld bc,35
  ld (hl),0
  ldir
  ld hl,IDBASE+13
  ld de,JSRCFCB
  ld bc,12
  ldir
  ld de,JSRCFCB
  ld c,15
  call BDOS
  inc a
  jp z,JIOERR
  ld a,(JSRCFCB+9)
  and $80
  jp nz,JRO
  ld hl,JPHYS
  ld de,IDBASE+4
  call COPY32
  ld hl,JLEN
  ld de,IDBASE+8
  call COPY32
  ld hl,JCOUNT
  call ZERO32
  ld hl,JSRCPOS
  call ZERO32
  ld hl,JAPOS
  call ZERO32
  ld a,4
  ld (JAPOS),a
  ld hl,JNEWCRC
  call JINITCRC
  ld hl,JBODYCRC
  call JINITCRC
  call JBASEHDR

.group:
  ld hl,JSRCPOS
  ld de,JPHYS
  call CMP32
  jp z,JFINPREP
  jp c,JBAD
  call JGETSRC
  ld a,(JERR)
  or a
  ret nz
  call JMAKENEW
  ld a,(JERR)
  or a
  ret nz
  call JNEWACC
  call JDIFF
  ld a,(JDIRTY)
  or a
  jr z,.next
  call JENSURE
  ld a,(JERR)
  or a
  ret nz
  call JBACKGRP
  ld a,(JERR)
  or a
  ret nz
  call JBUILDP
  call JPUTPACK
  ld a,(JERR)
  or a
  ret nz
  ld hl,JCOUNT
  call INC32

.next:
  ld hl,JSRCPOS
  ld de,JSRCNEXT
  call COPY32
  jp .group

JBASEHDR:
  ld hl,JHEAD
  call JZERO512
  ld hl,JHMAGIC
  ld de,JHEAD
  ld bc,4
  ldir
  ld a,1
  ld (JHEAD+4),a
  ld (JHEAD+5),a
  ld a,(IDBASE+13)
  ld (JHEAD+6),a
  ld a,(IDBASE+12)
  ld (JHEAD+7),a
  ld hl,IDBASE+14
  ld de,JHEAD+8
  ld bc,11
  ldir
  ld hl,JHEAD+20
  ld de,JSEQ
  call COPY32
  ld hl,JHEAD+24
  ld de,JNONCE
  call COPY32
  ld hl,JHEAD+28
  ld de,JPHYS
  call COPY32
  ld hl,JHEAD+32
  ld de,JLEN
  call COPY32
  ld hl,JHEAD+36
  ld de,DOCLEN
  call COPY32
  ld hl,JHEAD+40
  ld de,IDBASE
  call COPY32
  ld a,(JWORK)
  ld (JHEAD+68),a
  ret

JGETSRC:
  ld hl,JBEFORE
  call JZERO512
  ld hl,JRNUM
  ld de,JSRCPOS
  call COPY32
  ld hl,JSRCFCB
  ld (JFILE),hl
  ld hl,JBEFORE
  ld (JBUF),hl
  xor a
  ld (JNVALID),a

.record:
  ld hl,JRNUM
  ld de,JPHYS
  call CMP32
  jr z,.done
  ld a,1
  ld (JRECS),a
  call JREAD
  ld a,(JERR)
  or a
  ret nz
  ld hl,JNVALID
  inc (hl)
  ld a,(hl)
  cp 4
  jr nz,.record

.done:
  ld hl,JSRCNEXT
  ld de,JRNUM
  call COPY32
  ld hl,JBEFORE
  ld de,JAFTER
  ld bc,512
  ldir
  ret

JMAKENEW:
  ld hl,JRECI
  ld de,JSRCPOS
  call COPY32
  ld hl,JBEFORE
  ld (JFROM),hl
  ld hl,JAFTER
  ld (JTO),hl
  ld a,(JNVALID)
  ld (JNLEFT),a

.record:
  ld hl,JBYTE
  ld de,JRECI
  call COPY32
  ld hl,JBYTE
  ld b,7
  call JSHIFT
  ld hl,JBYTE
  ld de,DOCLEN
  call CMP32
  jp c,.next
  jp z,.next
  ld hl,EDITPOS
  ld de,JBYTE
  call COPY32
  ld hl,128
  ld (READLEN),hl
  call EDREAD
  ld a,(EDERR)
  or a
  jp nz,JIOERR
  ld hl,(JFROM)
  ld de,READBUF
  ld bc,(RCOUNT)

.compare:
  ld a,(de)
  cp (hl)
  jr z,.same
  ld a,1
  ld (JCHANGED),a

.same:
  inc hl
  inc de
  dec bc
  ld a,b
  or c
  jr nz,.compare
  ld hl,READBUF
  ld de,(JTO)
  ld bc,(RCOUNT)
  ldir
  ld a,(RCOUNT)
  cp 128
  jr z,.next
  ld a,(JCHANGED)
  or a
  jr z,.next
  ld a,(RCOUNT)
  ld c,a
  ld a,128
  sub c
  ld b,a
  ex de,hl
  ld a,$1A

.padding:
  ld (hl),a
  inc hl
  djnz .padding

.next:
  ld hl,JRECI
  call INC32
  ld hl,(JFROM)
  ld de,128
  add hl,de
  ld (JFROM),hl
  ld hl,(JTO)
  add hl,de
  ld (JTO),hl
  ld hl,JNLEFT
  dec (hl)
  jp nz,.record
  ret

JNEWACC:
  ld ix,JAFTER
  ld a,(JNVALID)
  ld (JNLEFT),a

.record:
  ld hl,JNEWCRC
  ld c,128
  call JUPDATE
  ld hl,JNLEFT
  dec (hl)
  jr nz,.record
  ret

JDIFF:
  xor a
  ld (JDIRTY),a
  ld hl,JBEFORE
  ld de,JAFTER
  ld bc,512

.byte:
  ld a,(de)
  cp (hl)
  jr z,.same
  ld a,1
  ld (JDIRTY),a
  ret

.same:
  inc hl
  inc de
  dec bc
  ld a,b
  or c
  jr nz,.byte
  ret

JENSURE:
  ld a,(JCREATED)
  or a
  ret nz
  ld a,(JWORK)
  ld (JFCB0),a
  ld (JFCB1),a
  ld hl,JFCB0
  call JABSENT
  ld a,(JERR)
  or a
  ret nz
  ld hl,JFCB1
  call JABSENT
  ld a,(JERR)
  or a
  ret nz
  xor a
  ld (JCOPY),a

.create:
  call JSELECT
  call JCREATE
  ld a,(JERR)
  or a
  ret nz
  ld hl,JRNUM
  call ZERO32
  ld hl,JMARK
  call JZERO512
  ld hl,JMARK
  ld (JBUF),hl
  call JPUT512
  ld a,(JERR)
  or a
  ret nz
  ld hl,JCOPY
  inc (hl)
  ld a,(hl)
  cp 2
  jr nz,.create
  ld a,1
  ld (JCREATED),a
  ret

JSELECT:
  ld a,(JCOPY)
  or a
  ld hl,JFCB0
  jr z,.chosen
  ld hl,JFCB1

.chosen:
  ld (JFILE),hl
  ret

JBACKGRP:
  ld hl,OVREC
  ld de,JSRCPOS
  call COPY32
  ld a,(JNVALID)
  ld (JNLEFT),a

.record:
  call OVBACK
  ld a,(OVERR)
  or a
  jp nz,JIOERR
  ld hl,OVREC
  call INC32
  ld hl,JNLEFT
  dec (hl)
  jr nz,.record
  ret

JBUILDP:
  ld hl,JPACK
  call JZERO512
  ld hl,JPMAGIC
  ld de,JPACK
  ld bc,4
  ldir
  ld hl,JPACK+4
  ld de,JSRCPOS
  call COPY32
  ld a,(JNVALID)
  ld (JPACK+8),a
  ld hl,JPACK+12
  ld de,JCOUNT
  call COPY32
  ld ix,JBEFORE
  call JCRC512
  ld hl,JPACK+16
  ld de,JTEMP
  call COPY32
  ld ix,JAFTER
  call JCRC512
  ld hl,JPACK+20
  ld de,JTEMP
  call COPY32
  ld hl,JPACK+24
  ld de,JHEAD+40
  call COPY32
  ld hl,JPACK+28
  ld de,JSEQ
  call COPY32
  ld hl,JPACK+32
  ld de,JNONCE
  call COPY32
  ld ix,JPACK
  call JCRC508
  ld hl,JPCRC
  ld de,JTEMP
  call COPY32
  ld ix,JPACK
  call JACCBODY
  ld ix,JBEFORE
  call JACCBODY
  ld ix,JAFTER
  jp JACCBODY

JACCBODY:
  ld a,4
  ld (JCLEFT),a

.block:
  ld hl,JBODYCRC
  ld c,128
  call JUPDATE
  ld hl,JCLEFT
  dec (hl)
  jr nz,.block
  ret

JPUTPACK:
  xor a
  ld (JCOPY),a

.copy:
  call JSELECT
  ld hl,JRNUM
  ld de,JAPOS
  call COPY32
  ld hl,JPACK
  ld (JBUF),hl
  call JPUT512
  ld a,(JERR)
  or a
  ret nz
  ld hl,JBEFORE
  ld (JBUF),hl
  call JPUT512
  ld a,(JERR)
  or a
  ret nz
  ld hl,JAFTER
  ld (JBUF),hl
  call JPUT512
  ld a,(JERR)
  or a
  ret nz
  ld hl,JCOPY
  inc (hl)
  ld a,(hl)
  cp 2
  jr nz,.copy
  ld hl,JAPOS
  ld de,JRNUM
  call COPY32
  ret

JFINPREP:
  ld hl,JNEWCRC
  call JINVERT
  ld hl,JBODYCRC
  call JINVERT
  ld a,(JCREATED)
  or a
  jr nz,.header
  ld a,1
  ld (JNOOP),a
  ld (JRESULT),a
  ret

.header:
  ld hl,JHEAD+44
  ld de,JNEWCRC
  call COPY32
  ld hl,JHEAD+48
  ld de,JCOUNT
  call COPY32
  ld hl,JHEAD+52
  ld de,JBODYCRC
  call COPY32
  ld hl,JHEAD+56
  ld de,OVOWNER
  call COPY32
  ld hl,JHEAD+60
  ld de,OVCNT
  call COPY32
  ld hl,JHEAD+64
  ld de,OVTAIL
  call COPY32
  ld ix,JHEAD
  call JCRC508
  ld hl,JHCRC
  ld de,JTEMP
  call COPY32
  ld hl,JLASTCRC
  ld de,JTEMP
  call COPY32
  ld hl,JLASTREC
  ld de,JAPOS
  call COPY32
  ld hl,JMARK
  call JZERO512
  xor a
  ld (JCOPY),a

.finish:
  call JSELECT
  ld hl,JRNUM
  ld de,JAPOS
  call COPY32
  ld hl,JMARK
  ld (JBUF),hl
  call JPUT512
  ld a,(JERR)
  or a
  ret nz
  ld hl,JRNUM
  call ZERO32
  ld hl,JHEAD
  ld (JBUF),hl
  call JPUT512
  ld a,(JERR)
  or a
  ret nz
  call JDRAIN
  ld a,(JERR)
  or a
  ret nz
  ld hl,JCOPY
  inc (hl)
  ld a,(hl)
  cp 2
  jr nz,.finish
  call JCHKPAIR
  ld a,(JERR)
  or a
  ret nz
  ld a,1
  ld (JREADY),a
  ld (JPHASE),a
  ret

JHMAGIC:  DB    "TJH1"
JPMAGIC:  DB    "TJG1"
