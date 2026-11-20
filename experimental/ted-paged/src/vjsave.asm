; Read adapter for frozen journal.
; Save owns append busy flag; internal
; VTREAD is read-only, not VAREAD.

DOCLEN    EQU   VDOC
EDITPOS   EQU   VPOS
READBUF   EQU   $4B00

VJSAVE:
  xor a
  ld (JERR),a
  call VAGUARD
  ld a,(VERR)
  or a
  jp nz,VJSERR
  call VOCHK
  ld a,(VERR)
  or a
  jp nz,VJSERR
  ld a,(VOARM)
  cp 1
  jp nz,JCLOSED
  ld hl,VJSPOS
  ld de,VPOS
  call COPY32
  xor a
  ld (JPOPT),a
  ld a,1
  ld (EDDIRTY),a
  ld (VAACT),a
  call JSAVE
  ld hl,VPOS
  ld de,VJSPOS
  call COPY32
  xor a
  ld (VAACT),a
  ret

VJSERR:
  ld a,3
  jp JFAIL

EDREAD:
  xor a
  ld (EDERR),a
  ld hl,0
  ld (RCOUNT),hl
  ld hl,(READLEN)
  dec hl
  ld a,h
  or a
  jp nz,VJRRANGE
  ld a,l
  cp 128
  jp nc,VJRRANGE
  ld hl,(READLEN)
  ld (VJRLEFT),hl
  ld hl,VJRP
  ld de,VPOS
  call COPY32
  ld hl,READBUF
  ld (VJROUT),hl

.loop:
  ld hl,(VJRLEFT)
  ld (VTREQ),hl
  call VTREAD
  ld a,(VERR)
  or a
  jr nz,.error
  ld a,(VTN)
  or a
  jr z,.restore
  ld c,a
  ld b,0
  ld hl,VTOUT
  ld de,(VJROUT)
  ldir
  ld (VJROUT),de
  ld a,(VTN)
  ld e,a
  ld d,0
  ld hl,(RCOUNT)
  add hl,de
  ld (RCOUNT),hl
  ld hl,(VJRLEFT)
  or a
  sbc hl,de
  ld (VJRLEFT),hl
  ld a,h
  or l
  jr z,.restore
  ld hl,VJRADD
  call ZERO32
  ld a,(VTN)
  ld (VJRADD),a
  ld hl,VPOS
  ld de,VJRADD
  call ADD32
  jr .loop

.error:
  ld (EDERR),a
  ld hl,0
  ld (RCOUNT),hl

.restore:
  ld hl,VPOS
  ld de,VJRP
  jp COPY32

VJRRANGE:
  ld a,1
  ld (EDERR),a
  ret

EDERR:    DB    0
EDDIRTY:  DB    1
READLEN:  DW    128
RCOUNT:   DW    0
VJRLEFT:  DW    0
VJROUT:   DW    0
VJRP:     DS    4
VJRADD:   DS    4

VJSPOS:   DS    4
