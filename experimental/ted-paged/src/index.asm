; W04 streaming paged index reference.
; Two owned files alternate generations.
; Only the inactive file is rewritten.
; RAM: one read + one write record.
; Old inactive records are reusable;
; trailing high-water bytes are ignored.
; No persistent undo roots or restart
; recovery yet. O(n) generation rebuild.

IXINIT:
  ld hl,WORKFCB
  call IXABSENT
  ret nz
  ld hl,IXFCB1
  call IXABSENT
  ret nz
  ld hl,IXFCB2
  call IXABSENT
  ret nz
  ld de,WORKFCB
  call IXCREATE
  ret nz
  ld de,IXFCB1
  call IXCREATE
  ret nz
  ld de,IXFCB2
  call IXCREATE
  ret nz
  ld hl,IXFCB1
  ld (IXACTIVE),hl
  ld hl,IXFCB2
  ld (IXSPARE),hl
  xor a
  ld (IXVALID),a
  ld hl,NODES
  call ZERO32
  ld hl,LENGTH
  call NONZERO
  jr z,.empty
  ld a,1
  ld (NODES),a

.empty:
  ld a,1
  ld (IXFIRST),a
  xor a
  ret

; Clear transient FCB state before
; probing. Never erase a foreign name.

IXABSENT:
  push hl
  ld de,12
  add hl,de
  ld (hl),0
  ld d,h
  ld e,l
  inc de
  ld bc,23
  ldir
  pop de
  ld c,15
  call BDOS
  inc a
  jp nz,EDBUSY
  ld a,h
  or a
  jp nz,EDIO
  xor a
  ret

IXCREATE:
  push de
  ld c,22
  call BDOS
  pop de
  inc a
  jp z,EDIO
  ld c,16
  call BDOS
  inc a
  jp z,EDIO
  ld e,0
  ld c,48
  call BDOS
  or a
  jp nz,EDIO
  ret

IXSCAN:
  ld hl,SCANLEFT
  ld de,NODES
  call COPY32
  ld hl,IXRNUM
  call ZERO32
  xor a
  ld (IXOFF),a
  ret

IXNEXT:
  ld a,(IXFIRST)
  or a
  jr z,.paged
  ld hl,NODE
  ld de,NODE+1
  ld bc,4
  ld (hl),0
  ldir
  ld hl,NODE+5
  ld de,LENGTH
  call COPY32
  jr .count

.paged:
  call IXREAD
  ld a,(EDERR)
  or a
  ret nz
  ld a,(IXOFF)
  ld e,a
  ld d,0
  ld hl,LIVE
  add hl,de
  ld de,NODE
  ld bc,SPANLEN
  ldir
  ld a,(IXOFF)
  add a,SPANLEN
  cp 126
  jr nz,.offset
  ld hl,IXRNUM
  call INC32
  xor a

.offset:
  ld (IXOFF),a

.count:
  ld hl,SCANLEFT
  jp DEC32

IXREAD:
  ld a,(IXVALID)
  or a
  jr z,.miss
  ld hl,IXRNUM
  ld de,IXTAG
  call CMP32
  ret z

.miss:
  xor a
  ld (IXVALID),a
  ld hl,(IXACTIVE)
  ld de,IXRNUM
  call IXNUMBER
  ld de,LIVE
  ld c,26
  call BDOS
  ld de,(IXACTIVE)
  ld c,33
  call BDOS
  or a
  jp nz,EDIO
  ld hl,IXTAG
  ld de,IXRNUM
  call COPY32
  ld a,1
  ld (IXVALID),a
  ret

IXBUILD:
  ld hl,NEWCOUNT
  call ZERO32
  ld hl,IXWNUM
  call ZERO32
  jp IXCLEAR

IXCLEAR:
  xor a
  ld (IXSLOTS),a
  ld hl,STAGE
  ld (STAGEAT),hl
  ld (hl),0
  ld de,STAGE+1
  ld bc,127
  ldir
  ret

IXFLUSH:
  ld a,(IXWNUM+3)
  or a
  jp nz,EDRANGE
  ld a,(IXWNUM+2)
  cp 2
  jp nc,EDRANGE
  ld hl,(IXSPARE)
  ld de,IXWNUM
  call IXNUMBER
  ld de,STAGE
  ld c,26
  call BDOS
  ld de,(IXSPARE)
  ld c,34
  call BDOS
  or a
  jp nz,EDIO
  ld hl,IXWNUM
  call INC32
  jp IXCLEAR

IXFINISH:
  ld a,(IXSLOTS)
  or a
  call nz,IXFLUSH
  ld a,(EDERR)
  or a
  ret nz
  ld de,(IXSPARE)
  ld c,16
  call BDOS
  inc a
  jp z,EDIO
  ld e,0
  ld c,48
  call BDOS
  or a
  jp nz,EDIO
  ret

IXSWAP:
  ld hl,(IXACTIVE)
  ld de,(IXSPARE)
  ld (IXACTIVE),de
  ld (IXSPARE),hl
  xor a
  ld (IXFIRST),a
  ld (IXVALID),a
  ld (FINGER),a
  ret

; HL FCB, DE u32 record, already bound.

IXNUMBER:
  ld bc,33
  add hl,bc
  ld bc,3
  ex de,hl
  ldir
  ret

INC32:
  ld b,4

.byte:
  inc (hl)
  ret nz
  inc hl
  djnz .byte
  ret

DEC32:
  ld b,4

.byte:
  ld a,(hl)
  dec (hl)
  or a
  ret nz
  inc hl
  djnz .byte
  ret

IXACTIVE: DW    0
IXSPARE:  DW    0
IXVALID:  DB    0
IXFIRST:  DB    0
IXOFF:    DB    0
IXSLOTS:  DB    0
IXRNUM:   DS    4
IXWNUM:   DS    4
IXTAG:    DS    4
IXFCB1:   DB    0,"EDIT    IXA"
  DS 24
IXFCB2:   DB    0,"EDIT    IXB"
  DS 24
