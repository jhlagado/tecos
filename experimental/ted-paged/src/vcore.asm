; Immutable 128-byte node store.
; One checked node per record. IDs are
; u16, 1-based; 0 is the empty root.
; Document positions/lengths are u32.
; Reserved IDs are never reused after
; failure. Write uncertainty freezes
; mutation, not accepted root reads.

VBUF      EQU   $4000
VCHECK    EQU   $4080
VPATH     EQU   $4100

VINIT:
  xor a
  ld (VERR),a
  ld a,(VREADY)
  or a
  jp nz,VBUSY
  ld a,(VDISK)
  dec a
  cp 16
  jp nc,VRANGE
  inc a
  ld (VWORK),a
  ld (VFCB),a
  ld e,$FF
  ld c,32
  call BDOS
  ld (VUSER),a
  call VCLEARF
  ld de,VFCB
  ld c,15
  call BDOS
  inc a
  jp nz,VBUSY
  ld a,h
  or a
  jp nz,VIO
  ld de,VFCB
  ld c,22
  call BDOS
  inc a
  jp z,VIO
  call VDRAIN
  ld a,(VERR)
  or a
  ret nz
  ld hl,1
  ld (VNEXT),hl
  ld hl,0
  ld (VROOT),hl
  ld (VRESULT),hl
  ld hl,VDOC
  call ZERO32
  ld a,1
  ld (VREADY),a
  ret

; A=0 read, 1 mutation. VREADY=2 keeps
; reads but freezes unknown mutation.

VGUARD:
  ld (VWANT),a
  xor a
  ld (VERR),a
  ld a,(VQOWNER)
  or a
  jp nz,VBUSY
  ld a,(VBPHASE)
  or a
  jp nz,VBUSY
  ld a,(VREADY)
  or a
  jp z,VCLOSED
  ld a,(VDISK)
  ld hl,VFCB
  cp (hl)
  jp nz,VCONFL
  ld hl,VWORK
  cp (hl)
  jp nz,VCONFL
  ld e,$FF
  ld c,32
  call BDOS
  ld hl,VUSER
  cp (hl)
  jp nz,VCONFL
  ld a,(VWANT)
  or a
  ret z
  ld a,(VREADY)
  cp 1
  ret z
  jp VFROZEN

VCLEARF:
  ld hl,VFCB+12
  ld de,VFCB+13
  ld bc,23
  ld (hl),0
  ldir
  ret

VOPENF:
  call VCLEARF
  ld de,VFCB
  ld c,15
  call BDOS
  inc a
  jp z,VIO
  ret

VPOSFCB:
  ld hl,(VNODE)
  dec hl
  ld (VFCB+33),hl
  xor a
  ld (VFCB+35),a
  ld de,VBUF
  ld c,26
  call BDOS
  ret

; Read VNODE into VBUF. Only existing
; reserved IDs are admissible; holes
; from failed writes never validate.

VGET:
  ld hl,(VNODE)
  ld a,h
  or l
  jp z,VBAD
  ld de,(VNEXT)
  or a
  sbc hl,de
  jp nc,VBAD
  ld a,(VQOWNER)
  or a
  jr z,.normal
  call VQCTX
  ld a,(VERR)
  or a
  ret nz
  ld a,(VBACT)
  or a
  jr z,.normal
  ld hl,(VNODE)
  ld de,(VBFIRST)
  or a
  sbc hl,de
  jr c,.normal
  call VQREAD
  ld a,(VERR)
  or a
  ret nz
  jp VGCHECK

.normal:
  call VOPENF
  ld a,(VERR)
  or a
  ret nz
  call VPOSFCB
  ld de,VFCB
  ld c,33
  call BDOS
  ld (VIORES),a
  ld de,VFCB
  ld c,16
  call BDOS
  inc a
  jp z,VIO
  ld a,(VIORES)
  or a
  jp nz,VIO

VGCHECK:
  call VCRC
  ld hl,VCALC
  ld de,VBUF+124
  call CMP32
  jp nz,VBAD
  ld hl,(VBUF+2)
  ld de,(VNODE)
  or a
  sbc hl,de
  jp nz,VBAD
  ld hl,VBUF+4
  call NONZERO
  jp z,VBAD
  ld a,(VBUF+7)
  or a
  jp nz,VBAD
  ld a,(VBUF)
  cp 2
  jp z,VPVALID
  or a
  jr nz,.branch
  ld a,(VBUF+1)
  cp 1
  jp nz,VBAD
  ld a,(VBUF+8)
  cp 2
  jp nc,VBAD
  ld a,(VBUF+15)
  or a
  jp nz,VBAD
  ld hl,VVALID
  ld de,VBUF+12
  call COPY32
  ld hl,VVALID
  ld de,VBUF+4
  call ADD32
  ld a,(VVALID+3)
  or a
  jp nz,VBAD
  ret

.branch:
  cp 1
  jp nz,VBAD
  ld a,(VBUF+1)
  cp 2
  jp c,VBAD
  cp 33
  jp nc,VBAD
  ld hl,(VBUF+8)
  call VCHILD
  ret nz
  ld hl,(VBUF+10)
  call VCHILD
  ret nz
  ld hl,VBUF+12
  call NONZERO
  jp z,VBAD
  ld hl,VBUF+12
  ld de,VBUF+4
  call CMP32
  jp c,VBAD
  jp z,VBAD
  ret

VCHILD:
  ld a,h
  or l
  jp z,VBAD
  ld de,(VNODE)
  or a
  sbc hl,de
  jp nc,VBAD
  xor a
  ret

; Reserve before the first write.
; Batch results are provisional until
; the public operation verifies them.
; VROOT is never published here.

VPUT:
  ld hl,0
  ld (VRESULT),hl
  ld hl,(VNEXT)
  ld a,h
  and l
  cp $FF
  jp z,VRANGE
  call VQROOM
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VNEXT)
  ld (VNODE),hl
  ld (VRESERV),hl
  inc hl
  ld (VNEXT),hl
  ld hl,(VNODE)
  ld (VBUF+2),hl
  call VCRC
  ld hl,VCALC
  ld de,VBUF+124
  ld bc,4
  ldir
  ld a,(VBACT)
  or a
  jp nz,VBWRITE
  ld hl,VBUF
  ld de,VCHECK
  ld bc,128
  ldir
  call VOPENF
  ld a,(VERR)
  or a
  jp nz,VUNCERT
  call VPOSFCB
  ld de,VFCB
  ld c,34
  call BDOS
  or a
  jr z,.drain
  call VIO

.drain:
  call VDRAIN
  ld a,(VERR)
  or a
  jp nz,VUNCERT
  ld hl,(VRESERV)
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  jp nz,VUNCERT
  ld hl,VBUF
  ld de,VCHECK
  ld b,128

.compare:
  ld a,(de)
  cp (hl)
  jp nz,VUNCERT
  inc hl
  inc de
  djnz .compare
  ld hl,(VRESERV)
  ld (VRESULT),hl
  xor a
  ret

VDRAIN:
  ld de,VFCB
  ld c,16
  call BDOS
  inc a
  call z,VIO
  ld e,0
  ld c,48
  call BDOS
  or a
  call nz,VIO
  ret

VCRC:
  ld hl,$FFFF
  ld de,$FFFF
  ld ix,VBUF
  ld c,124
  call CRCRUN
  ld a,l
  cpl
  ld (VCALC),a
  ld a,h
  cpl
  ld (VCALC+1),a
  ld a,e
  cpl
  ld (VCALC+2),a
  ld a,d
  cpl
  ld (VCALC+3),a
  ret

VZERO:
  ld hl,VBUF
  ld de,VBUF+1
  ld bc,127
  ld (hl),0
  ldir
  ret

VRANGE:
  ld a,1
  jr VFAIL

VIO:
  ld a,2
  jr VFAIL

VBAD:
  ld a,3
  jr VFAIL

VBUSY:
  ld a,4
  jr VFAIL

VCLOSED:
  ld a,5
  jr VFAIL

VCONFL:
  ld a,6
  jr VFAIL

VFROZEN:
  ld a,7
  jr VFAIL

VUNCERT:
  ld a,2
  ld (VREADY),a
  jp VIO

VFAIL:
  ld (VERR),a
  or a
  ret

VERR:     DB    0
VREADY:   DB    0
VDISK:    DB    2
VWORK:    DB    0
VUSER:    DB    0
VWANT:    DB    0
VIORES:   DB    0
VNEXT:    DW    1
VROOT:    DW    0
VRESULT:  DW    0
VNODE:    DW    0
VRESERV:  DW    0
VDOC:     DS    4
VCALC:    DS    4
VVALID:   DS    4
VFCB:     DB    2,"VINDEX  VXP"
  DS 24
