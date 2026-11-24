; Compact completion copies: 128 bytes.
; Scratch aliases only after all journal
; bodies are checked; no editor buffers.
; WIT1 keeps TJH1 fields 0..123. Outcome
; is in 5, header CRC 72, record CRC124.

JWBUF     EQU   JPACK
JWOLD     EQU   JBEFORE

JWPUB:
  call JWBUILD
  ld a,(JERR)
  or a
  ret nz
  xor a
  ld (JWCOPY),a
  ld (JWST0),a
  ld (JWST1),a
  ld a,(JHEAD+68)
  ld (JWFCB0),a
  ld (JWFCB1),a

.probe:
  call JWOPEN
  ld a,(JERR)
  or a
  ret nz
  ld a,(JWEXIST)
  or a
  jr z,.next
  call JWVALID
  ld a,(JERR)
  or a
  ret nz
  call JWCLASS
  ld a,(JERR)
  or a
  ret nz

.next:
  ld hl,JWCOPY
  inc (hl)
  ld a,(hl)
  cp 2
  jr nz,.probe
  xor a
  ld (JWCOPY),a

.publish:
  call JWSTATE
  ld a,(hl)
  cp 1
  jr z,.again
  push af
  call JWSELECT
  pop af
  or a
  call z,JCREATE
  ld a,(JERR)
  or a
  ret nz
  ld hl,JRNUM
  call ZERO32
  ld hl,JWBUF
  ld (JBUF),hl
  ld a,1
  ld (JRECS),a
  call JWRITE
  ld a,(JERR)
  or a
  ret nz
  call JDRAIN
  ld a,(JERR)
  or a
  ret nz
  call JWOPEN
  ld a,(JERR)
  or a
  ret nz
  ld a,(JWEXIST)
  or a
  jp z,JBAD
  call JWMATCH
  ld a,(JERR)
  or a
  ret nz

.again:
  ld hl,JWCOPY
  inc (hl)
  ld a,(hl)
  cp 2
  jr nz,.publish
  xor a
  ld (JWCOPY),a

.check:
  call JWOPEN
  ld a,(JERR)
  or a
  ret nz
  ld a,(JWEXIST)
  or a
  jp z,JBAD
  call JWMATCH
  ld a,(JERR)
  or a
  ret nz
  ld hl,JWCOPY
  inc (hl)
  ld a,(hl)
  cp 2
  jr nz,.check
  ret

JWBUILD:
  ld hl,JHEAD
  ld de,JWBUF
  ld bc,512
  ldir
  ld hl,JWMAGIC
  ld de,JWBUF
  ld bc,4
  ldir
  ld a,(JTERM)
  ld (JWBUF+5),a
  ld hl,JWBUF+72
  ld de,JHCRC
  call COPY32
  ld ix,JWBUF
  call JWCRC124
  ld hl,JWBUF+124
  ld de,JTEMP
  call COPY32
  ld hl,JWOLD
  call JZERO512
  ld hl,JWBUF
  ld de,JWOLD
  ld bc,128
  ldir
  jp JWVALID

JWCRC124:
  ld hl,JTEMP
  call JINITCRC
  ld hl,JTEMP
  ld c,124
  call JUPDATE
  ld hl,JTEMP
  jp JINVERT

JWSELECT:
  ld a,(JWCOPY)
  or a
  ld hl,JWFCB0
  jr z,.selected
  ld hl,JWFCB1

.selected:
  ld (JFILE),hl
  ret

JWSTATE:
  ld a,(JWCOPY)
  ld e,a
  ld d,0
  ld hl,JWST0
  add hl,de
  ret

; Exact 128-byte file; full-word miss.
; Do not overwrite an unknown file
; merely for a familiar suffix.

JWOPEN:
  xor a
  ld (JWEXIST),a
  call JWSELECT
  ld hl,(JFILE)
  call JCLEAR
  ld de,(JFILE)
  ld c,15
  call BDOS
  inc a
  jr nz,.opened
  ld a,h
  or a
  jp nz,JIOERR
  ret

.opened:
  ld a,1
  ld (JWEXIST),a
  ld hl,JWOLD
  call JZERO512
  ld hl,JRNUM
  call ZERO32
  ld hl,JWOLD
  ld (JBUF),hl
  ld a,1
  ld (JRECS),a
  call JREAD
  ld a,(JERR)
  or a
  ret nz
  ld de,(JFILE)
  ld c,35
  call BDOS
  ld a,h
  or a
  jp nz,JIOERR
  ld hl,(JFILE)
  ld de,33
  add hl,de
  ld a,(hl)
  cp 1
  jp nz,JBAD
  inc hl
  ld a,(hl)
  inc hl
  or (hl)
  jp nz,JBAD
  ret

; Validate witness and original journal
; header binding without touching JHEAD.

JWVALID:
  ld ix,JWOLD
  call JWCRC124
  ld hl,JWOLD+124
  ld de,JTEMP
  call CMP32
  jp nz,JBAD
  ld hl,JWOLD
  ld de,JWMAGIC
  ld b,4
  call IDCMP
  jp nz,JBAD
  ld a,(JWOLD+4)
  cp 1
  jp nz,JBAD
  ld a,(JWOLD+5)
  ld (JWOUT),a
  dec a
  cp 2
  jp nc,JBAD
  ld hl,JWOLD+20
  call NONZERO
  jp z,JBAD
  ld hl,JWCRC
  ld de,JWOLD+72
  call COPY32
  ld hl,JWRCRC
  ld de,JWOLD+124
  call COPY32
  ld hl,JHMAGIC
  ld de,JWOLD
  ld bc,4
  ldir
  ld a,1
  ld (JWOLD+5),a
  ld hl,JWOLD+72
  call ZERO32
  ld hl,JWOLD+124
  call ZERO32
  ld ix,JWOLD
  call JCRC508
  ld hl,JWCRC
  ld de,JTEMP
  call CMP32
  push af
  ld hl,JWMAGIC
  ld de,JWOLD
  ld bc,4
  ldir
  ld a,(JWOUT)
  ld (JWOLD+5),a
  ld hl,JWOLD+72
  ld de,JWCRC
  call COPY32
  ld hl,JWOLD+124
  ld de,JWRCRC
  call COPY32
  pop af
  jp nz,JBAD
  ret

JWMATCH:
  ld hl,JWOLD
  ld de,JWBUF
  ld bc,128

.byte:
  ld a,(de)
  cp (hl)
  jp nz,JBAD
  inc hl
  inc de
  dec bc
  ld a,b
  or c
  jr nz,.byte
  ret

; A preexisting root is either exactly
; current or this session's immediate
; predecessor with target == new before.

JWCLASS:
  ld hl,JWOLD+6
  ld de,JHEAD+6
  ld b,13
  call IDCMP
  jp nz,JCONFL
  ld hl,JWOLD+24
  ld de,JHEAD+24
  call CMP32
  jp nz,JCONFL
  ld a,(JWOLD+68)
  ld hl,JHEAD+68
  cp (hl)
  jp nz,JCONFL
  ld hl,JWOLD+28
  ld de,JHEAD+28
  call CMP32
  jp nz,JCONFL
  ld hl,JWOLD+32
  ld de,JHEAD+32
  call CMP32
  jp nz,JCONFL
  ld hl,JWOLD+56
  ld de,JHEAD+56
  call CMP32
  jp nz,JCONFL
  ld hl,JWOLD+20
  ld de,JHEAD+20
  call CMP32
  jr nz,.previous
  call JWMATCH
  ld a,(JERR)
  or a
  ret nz
  call JWSTATE
  ld (hl),1
  ret

.previous:
  ld hl,JTEMP
  ld de,JWOLD+20
  call COPY32
  ld hl,JTEMP
  call INC32
  ld hl,JTEMP
  ld de,JHEAD+20
  call CMP32
  jp nz,JCONFL
  ld a,(JWOUT)
  cp 1
  ld hl,JWOLD+40
  jr nz,.target
  ld hl,JWOLD+44

.target:
  ld de,JHEAD+40
  call CMP32
  jp nz,JCONFL
  call JWSTATE
  ld (hl),2
  ret

JWMAGIC:  DB    "WIT1"
JWCOPY:   DB    0
JWEXIST:  DB    0
JWOUT:    DB    0
JWST0:    DB    0
JWST1:    DB    0
JWCRC:    DS    4
JWRCRC:   DS    4
JWFCB0:   DB    1,"EDIT    WT0"
  DS 24
JWFCB1:   DB    1,"EDIT    WT1"
  DS 24
