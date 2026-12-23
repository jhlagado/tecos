; New ordinary-text file reference.
; Explicit A:EXPORT.TXT diagnostic.
; Never replace/delete/rename a file.
; XSTATE 1: make may have effects.
; XSTATE 2: fully checked output.

XBUF      EQU   $6700

XPORT:
  xor a
  ld (XERR),a
  ld (XSTATE),a
  ld (XPHASE),a
  call VAGUARD
  ld a,(VERR)
  or a
  jp nz,XFAIL
  call VOCHK
  ld a,(VERR)
  or a
  jp nz,XFAIL
  ld a,(VOARM)
  cp 1
  jp nz,XCONFL
  call IDVERIFY
  ld a,(IDERR)
  or a
  jp nz,XFAIL
  call XRESET
  ld de,XBUF
  ld c,26
  call BDOS
  ld c,17
  call XFILE
  cp $FF
  jp nz,XCONFL
  call XRESET
  ld c,15
  call XFILE
  cp $FF
  jp nz,XEXISTS
  ld hl,XSPOS
  ld de,VPOS
  call COPY32
  ld a,1
  ld (VAACT),a
  ld (XSTATE),a
  ld (XPHASE),a
  ld c,22
  call XFILE
  inc a
  jp z,XIO
  ld hl,XPOS
  call ZERO32
  ld hl,XRECS
  call ZERO32
  ld a,2
  ld (XPHASE),a

.write:
  call XTAKE
  ld a,(XERR)
  or a
  jp nz,XEXIT
  ld hl,(XCOUNT)
  ld a,h
  or l
  jr z,.written
  ld de,READBUF
  ld c,26
  call BDOS
  ld c,21
  call XFILE
  or a
  jp nz,XIO
  ld hl,XRECS
  call INC32
  jr .write

.written:
  ld a,3
  ld (XPHASE),a
  call XCLOSE
  ld a,(XERR)
  or a
  jp nz,XEXIT
  call XRESET
  ld a,4
  ld (XPHASE),a
  ld c,15
  call XFILE
  inc a
  jp z,XIO
  ld c,35
  call XFILE
  ld a,h
  or a
  jp nz,XIO
  ld hl,XTEMP
  call ZERO32
  ld hl,XFCB+33
  ld de,XTEMP
  ld bc,3
  ldir
  ld hl,XTEMP
  ld de,XRECS
  call CMP32
  jp nz,XIO
  ld hl,XPOS
  call ZERO32

.verify:
  ld a,5
  ld (XPHASE),a
  call XTAKE
  ld a,(XERR)
  or a
  jp nz,XEXIT
  ld hl,(XCOUNT)
  ld a,h
  or l
  jr z,.eof
  ld de,XBUF
  ld c,26
  call BDOS
  ld c,20
  call XFILE
  or a
  jp nz,XIO
  ld hl,READBUF
  ld de,XBUF
  ld b,128
  call IDCMP
  jp nz,XIO
  jr .verify

.eof:
  ld de,XBUF
  ld c,26
  call BDOS
  ld c,20
  call XFILE
  cp 1
  jp nz,XIO
  ld a,6
  ld (XPHASE),a
  call XCLOSE
  ld a,(XERR)
  or a
  jp nz,XEXIT
  ld a,7
  ld (XPHASE),a
  call IDVERIFY
  ld a,(IDERR)
  or a
  jr nz,.idfail
  ld a,2
  ld (XSTATE),a
  jp XEXIT

.idfail:
  ld (XERR),a
  jp XEXIT

; Existing target is never modified.
; Close the preflight read handle only.

XEXISTS:
  ld c,16
  call XFILE
  cp 4
  jr nc,.io
  ld a,3
  jp XFAIL

.io:
  ld a,2
  jp XFAIL

XTAKE:
  ld hl,READBUF
  ld de,READBUF+1
  ld bc,127
  ld (hl),26
  ldir
  ld hl,VPOS
  ld de,XPOS
  call COPY32
  ld hl,128
  ld (READLEN),hl
  call EDREAD
  ld a,(EDERR)
  or a
  jr nz,.bad
  ld hl,(RCOUNT)
  ld (XCOUNT),hl
  ld hl,XADD
  call ZERO32
  ld hl,(RCOUNT)
  ld (XADD),hl
  ld hl,XPOS
  ld de,XADD
  jp ADD32

.bad:
  ld a,2
  ld (XERR),a
  ret

XCLOSE:
  ld c,16
  call XFILE
  cp 4
  jr nc,.bad
  ld de,0
  ld c,48
  call BDOS
  or a
  ret z

.bad:
  ld a,2
  ld (XERR),a
  ret

XRESET:
  ld hl,XFCB
  ld de,XFCB+1
  ld bc,35
  ld (hl),0
  ldir
  ld hl,XNAME
  ld de,XFCB
  ld bc,12
  ldir
  ret

XFILE:
  ld de,XFCB
  jp BDOS

XIO:
  ld a,2
  ld (XERR),a

XEXIT:
  ld hl,VPOS
  ld de,XSPOS
  call COPY32
  xor a
  ld (VAACT),a
  ret

XCONFL:
  ld a,3

XFAIL:
  ld (XERR),a
  ret

XPHASE:   DB    0
XERR:     DB    0
XSTATE:   DB    0
XCOUNT:   DW    0
XSPOS:    DS    4
XPOS:     DS    4
XADD:     DS    4
XRECS:    DS    4
XTEMP:    DS    4
XNAME:    DB    1,"EXPORT  TXT"
XFCB:     DS    36
