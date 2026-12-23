; Owned range-operation chunks.
; Up to 32 expected node CRCs in RAM.
; Provisional reads use writer FCB and
; match expected CRC before metadata.
; Each chunk drains/verifies in full.
; Public guards remain busy throughout.

VQSTART:
  ld a,(VQMODE)
  or a
  ret z
  cp 1
  jp nz,VRANGE
  ld a,(VQSIZE)
  dec a
  cp 32
  jp nc,VRANGE
  inc a
  ld (VQCAP),a
  ld hl,(VNEXT)
  ld (VQFIRST),hl
  ld a,1
  ld (VQOWNER),a
  xor a
  ld (VQCOUNT),a
  ret

; Called before reserving a new ID.
; Open lazily; preserve caller payload.

VQROOM:
  ld a,(VQOWNER)
  or a
  ret z
  call VQCTX
  ld a,(VERR)
  or a
  ret nz
  ld a,(VBACT)
  or a
  ret nz
  ld hl,VBUF
  ld de,VCHECK
  ld bc,128
  ldir
  call VBOPEN
  ld hl,VCHECK
  ld de,VBUF
  ld bc,128
  ldir
  ret

; Record checksum before the write.
; Count advances only after success.

VQNOTE:
  ld a,(VQOWNER)
  or a
  ret z
  ld hl,(VNODE)
  ld de,(VBFIRST)
  or a
  sbc hl,de
  jp c,VBAD
  ld a,h
  or a
  jp nz,VBAD
  ld a,(VQCOUNT)
  cp 32
  jp nc,VBAD
  cp l
  jp nz,VBAD
  ld hl,VQCAP
  cp (hl)
  jp nc,VBAD
  ld l,a
  ld h,0
  add hl,hl
  add hl,hl
  ld de,VQCRC
  add hl,de
  ex de,hl
  ld hl,VBUF+124
  ld bc,4
  ldir
  ret

VQSEAL:
  ld a,(VQOWNER)
  or a
  ret z
  ld hl,VQCOUNT
  inc (hl)
  ld a,(hl)
  ld hl,VQCAP
  cp (hl)
  ret c
  jp nz,VBAD
  jp VQCHECK

; Checkpoint after writing the last
; node: VBFIN leaves that same payload
; in VBUF and preserves VRESULT.

VQCHECK:
  call VQCTX
  ld a,(VERR)
  or a
  ret nz
  call VBFIN
  ld a,(VERR)
  or a
  ret nz
  xor a
  ld (VQCOUNT),a
  ret

VQFIN:
  ld a,(VQOWNER)
  or a
  ret z
  ld a,(VBACT)
  or a
  ret z
  jp VQCHECK

; Only after final cert/publication.

VQDONE:
  xor a
  ld (VQOWNER),a
  ld (VQCOUNT),a
  ret

; Internal read of current pending ID.
; VGET has checked context/ID range.

VQREAD:
  ld hl,(VNODE)
  ld de,(VBFIRST)
  or a
  sbc hl,de
  jp c,VBAD
  ld a,h
  or a
  jp nz,VBAD
  ld a,l
  cp 32
  jp nc,VBAD
  ld a,(VQCOUNT)
  cp 33
  jp nc,VBAD
  cp l
  jp c,VBAD
  jp z,VBAD
  ld (VQINDEX),hl
  ld hl,(VNODE)
  dec hl
  ld (VWFCB+33),hl
  xor a
  ld (VWFCB+35),a
  ld de,VBUF
  ld c,26
  call BDOS
  ld de,VWFCB
  ld c,33
  call BDOS
  or a
  jp nz,VIO
  ld hl,(VQINDEX)
  add hl,hl
  add hl,hl
  ld de,VQCRC
  add hl,de
  ld de,VBUF+124
  call CMP32
  jp nz,VBAD
  ret

; Recheck captured drive/user before
; owned file operations. No busy test.

VQCTX:
  ld a,(VREADY)
  cp 1
  jp nz,VFROZEN
  ld a,(VWORK)
  ld hl,VDISK
  cp (hl)
  jp nz,VCONFL
  ld hl,VFCB
  cp (hl)
  jp nz,VCONFL
  ld a,(VBACT)
  or a
  jr z,.user
  ld a,(VWORK)
  ld hl,VWFCB
  cp (hl)
  jp nz,VCONFL

.user:
  ld e,$FF
  ld c,32
  call BDOS
  ld hl,VUSER
  cp (hl)
  jp nz,VCONFL
  ret

; Drain owned writer in captured user
; context, then restore caller's user.
; Never close a foreign user's file.

VQABORT:
  ld a,(VQOWNER)
  or a
  ret z
  call VEZERO
  ld a,(VBACT)
  or a
  jr nz,.drain
  ld a,(VBPHASE)
  or a
  jr nz,.drain
  ld a,(VERR)
  or a
  call z,VIO
  ld hl,(VNEXT)
  ld de,(VQFIRST)
  or a
  sbc hl,de
  call nz,VUNCERT
  jp VQDONE

.drain:
  ld e,$FF
  ld c,32
  call BDOS
  ld (VQCURUSR),a
  ld a,(VUSER)
  ld e,a
  ld c,32
  call BDOS
  ld a,(VWORK)
  ld (VWFCB),a
  call VBSTOP
  ld a,(VQCURUSR)
  ld e,a
  ld c,32
  call BDOS
  jp VQDONE

VQMODE:   DB    0
VQSIZE:   DB    8
VQCAP:    DB    8
VQFIRST:  DW    0
VQOWNER:  DB    0
VQCOUNT:  DB    0
VQINDEX:  DW    0
VQCURUSR: DB    0
VQLO:     DB    $A5
VQCRC:    DS    128
VQHI:     DB    $5A
