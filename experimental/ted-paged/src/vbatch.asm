; Optional operation-wide node barrier.
; Mutations enter a batch. Provisional
; IDs stay internal until full verified
; publication. Reference mode reserves
; the identical code and state budget.

VBSTART:
  ld a,(VBMODE)
  or a
  ret z

VBOPEN:
  ld hl,(VNEXT)
  ld (VBFIRST),hl
  ld hl,VBWCRC
  ld de,VBWCRC+1
  ld bc,3
  ld (hl),$FF
  ldir
  ld a,(VWORK)
  ld (VWFCB),a
  ld hl,VWFCB+12
  ld de,VWFCB+13
  ld bc,23
  ld (hl),0
  ldir
  ld de,VWFCB
  ld c,15
  call BDOS
  inc a
  jp z,VUNCERT
  ld a,1
  ld (VBACT),a
  ld (VBPHASE),a
  ret

; VBUF already holds self-ID and CRC.
; Aggregate first 124 bytes, not whole
; CRC codewords with fixed residue.

VBWRITE:
  call VQNOTE
  ld a,(VERR)
  or a
  jp nz,VBABORT
  ld hl,(VBWCRC)
  ld de,(VBWCRC+2)
  call VBUPDATE
  ld (VBWCRC),hl
  ld (VBWCRC+2),de
  ld hl,(VNODE)
  dec hl
  ld (VWFCB+33),hl
  xor a
  ld (VWFCB+35),a
  ld de,VBUF
  ld c,26
  call BDOS
  ld de,VWFCB
  ld c,34
  call BDOS
  or a
  jp nz,VBABORT
  ld hl,(VRESERV)
  ld (VRESULT),hl
  call VQSEAL
  ld a,(VERR)
  or a
  jp nz,VBABORT
  ret

VBUPDATE:
  ld ix,VBUF
  ld c,124
  jp CRCRUN

VBFIN:
  ld a,(VBACT)
  or a
  ret z
  call VBDRAIN
  ld a,(VERR)
  or a
  jp nz,VBABORT
  xor a
  ld (VBACT),a
  ld a,2
  ld (VBPHASE),a
  ld hl,VBRCRC
  ld de,VBRCRC+1
  ld bc,3
  ld (hl),$FF
  ldir
  ld hl,(VBFIRST)
  ld (VBVERIFY),hl

.record:
  ld hl,(VBVERIFY)
  ld de,(VNEXT)
  or a
  sbc hl,de
  jr z,.checked
  ld hl,(VBVERIFY)
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  jp nz,VBABORT
  ld hl,(VBRCRC)
  ld de,(VBRCRC+2)
  call VBUPDATE
  ld (VBRCRC),hl
  ld (VBRCRC+2),de
  ld hl,(VBVERIFY)
  inc hl
  ld (VBVERIFY),hl
  jr .record

.checked:
  ld hl,VBWCRC
  ld de,VBRCRC
  call CMP32
  jp nz,VBABORT
  xor a
  ld (VBPHASE),a
  ret

VBDRAIN:
  ld de,VWFCB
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

; Retain old root, consume attempted
; IDs, drain best effort, freeze writes.
; Never return a provisional result.

VBABORT:
  ld a,(VQOWNER)
  or a
  jp nz,VQABORT

VBSTOP:
  ld a,(VBACT)
  or a
  jr z,.closed
  call VBDRAIN

.closed:
  xor a
  ld (VBACT),a
  ld (VBPHASE),a
  ld hl,0
  ld (VRESULT),hl
  jp VUNCERT

VBMODE:   DB    0
VBACT:    DB    0
VBPHASE:  DB    0
VBFIRST:  DW    0
VBVERIFY: DW    0
VBWCRC:   DS    4
VBRCRC:   DS    4
VWFCB:    DB    2,"VINDEX  VXP"
  DS 24
