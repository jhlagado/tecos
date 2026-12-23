; The classic Save's binding: the
; source is never written while it is
; open, so there is no original-record
; backup. Unchanged spans read straight
; from the source.

CACHE1    EQU   $6400
PAGESIZE  EQU   $0400
PUTBUF    EQU   $7400
EDOPEN    EQU   VTREADY
LENGTH    EQU   VTLENA
FCB       EQU   VTFCA

VOOPEN:
  xor a
  ld (VFARM),a
  ld (VFUSED),a
  ld a,1
  call VGUARD
  ld a,(VERR)
  or a
  ret nz
  ld a,(VTREADY)
  ld hl,VAREADY
  or (hl)
  jp nz,VBUSY
  ld a,(VFMODE)
  cp 2
  jp nc,VRANGE
  ld (VFCAP),a
  call CLIDCAP
  ld a,(IDERR)
  or a
  jp nz,VOERROR
  ld a,(VFCAP)
  ld (VFARM),a
  call VAOPEN
  xor a
  ld (VFARM),a
  ld a,(VERR)
  or a
  ret nz
  ld a,1
  ld (VOARM),a
  ret

VOCHK:
  ret

; IDCAP, unless a Save just read this
; source back: its identity stands in
; for the full read, once.

CLIDCAP:
  ld a,(CLIDOK)
  or a
  jp z,IDCAP
  xor a
  ld (CLIDOK),a
  ld hl,CLNAME
  ld de,IDDRIVE
  ld b,9
  call IDCMP
  jp nz,IDCAP
  ld hl,CLTYPES
  ld de,IDNAME+8
  ld b,3
  call IDCMP
  jp nz,IDCAP
  xor a
  ld (IDERR),a
  ld a,(CLIDF)
  ld (IDFOUND),a
  ld e,$FF
  ld c,32
  call BDOS
  ld (IDUSER),a
  ld hl,CLID
  ld de,IDDATA
  ld bc,12
  ldir
  ld hl,IDDATA
  ld de,IDBASE
  ld bc,25
  ldir
  ld a,1
  ld (IDREADY),a
  ld (IDOK),a
  ret

; Source records come from the source.

VOLLOAD:
  jp VHLOAD

VOERROR:
  or a
  ret z
  cp 3
  jr nz,.fail
  ld a,6

.fail:
  jp VFAIL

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

PGHOOK:   DW    0
DEST:     DW    VTBUF
VOREC:    DS    4
VOARM:    DB    0

; Single-use identity length reuse.
; Only VOOPEN arms after fresh IDCAP.

VFSCAN:
  xor a
  ld (VFUSED),a
  ld a,(VFARM)
  or a
  jp z,VTSCAN
  xor a
  ld (VFARM),a
  ld hl,(VTFPTR)
  ld de,VTFCA
  or a
  sbc hl,de
  jp nz,VCONFL
  ld a,(IDREADY)
  cp 1
  jp nz,VCONFL
  ld a,(IDOK)
  cp 1
  jp nz,VCONFL
  ld a,(IDBASE+12)
  ld hl,VUSER
  cp (hl)
  jp nz,VCONFL
  ld hl,IDBASE+13
  ld de,VTFCA
  ld b,12
  call IDCMP
  jp nz,VCONFL
  ld a,(IDBASE+11)
  or a
  jp nz,VRANGE
  ld hl,VTLEN
  ld de,IDBASE+8
  call COPY32
  ld a,1
  ld (VFUSED),a
  ret

VFMODE:   DB    0
VFCAP:    DB    0
VFARM:    DB    0
VFUSED:   DB    0

; The document reader the export uses:
; READLEN bytes at VPOS into READBUF.

READBUF   EQU   $4B00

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
