; Bind existing original record view.
; No source writer or Save interface.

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
  ld hl,OVREADY
  or (hl)
  jp nz,VBUSY
  ld a,(VFMODE)
  cp 2
  jp nc,VRANGE
  ld (VFCAP),a
  call IDCAP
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

VFFINAL:
  ld a,(VAWORK)
  ld (OVWORK),a
  call OVINIT
  ld a,(OVERR)
  or a
  jp nz,VOERROR
  ld a,1
  ld (VOARM),a
  ret

VOCHK:
  ld a,(VOARM)
  or a
  ret z
  ld a,(OVREADY)
  cp 1
  jp nz,VCONFL
  ld a,(OVUSER)
  ld hl,VUSER
  cp (hl)
  jp nz,VCONFL
  ld a,(OVWORK)
  ld hl,VAWORK
  cp (hl)
  jp nz,VCONFL
  ld hl,OVDFCB
  cp (hl)
  jp nz,VCONFL
  ld hl,VTFCA
  ld de,OVSFCB
  ld b,12
  call IDCMP
  jp nz,VCONFL
  ret

; Source provider before record cache
; publication. Private log unchanged.

VOLLOAD:
  ld a,(OVREADY)
  or a
  jp z,VHLOAD
  ld hl,(VTFPTR)
  ld de,VTFCA
  or a
  sbc hl,de
  jp nz,VHLOAD
  ld hl,VOREC
  ld de,VTOFF
  call COPY32
  ld b,7

.shift:
  ld hl,VOREC+3
  srl (hl)
  dec hl
  rr (hl)
  dec hl
  rr (hl)
  dec hl
  rr (hl)
  djnz .shift
  ld hl,VTFCA
  ld de,VOREC
  call IXNUMBER
  ld hl,VTBUF
  ld (DEST),hl
  call OVREAD
  ld a,(OVERR)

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

; Fixture-only competing writer entry.
; Source mutation is not a Save API.

VOCTRL:
  jp INVOKE

VOWBUF    EQU   $4A00
VOWFCB:   DB    1,"SOURCE  TXT"
  DS 24

VOARM:    DB    0

; Single-use identity length reuse.
; Only VOOPEN arms after fresh IDCAP.
; Final OVINIT still re-verifies all.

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
