; Restarted raw-directory page reader.
; DPDRIVE 1..2, DPFIRST slot index,
; DPCOUNT 1..16. DPN publishes only
; a completely checked page. No writes.
; DMA clobbered; default drive restored.

DPDMA     EQU   $4500
DPOUT     EQU   $4600

DPREAD:
  ld a,(DPBUSY)
  or a
  jp nz,DPLOCK
  xor a
  ld (DPERR),a
  ld (DPN),a
  ld a,1
  ld (DPBUSY),a
  call DPREST
  ld a,(DPPEND)
  or a
  jp nz,DPREL
  ld a,(DPDRIVE)
  dec a
  cp 2
  jp nc,DPRANGE
  ld hl,(DPCOUNT)
  dec hl
  ld a,h
  or a
  jp nz,DPRANGE
  ld a,l
  cp 16
  jp nc,DPRANGE
  ld c,25
  ld de,0
  call BDOS
  cp 16
  jp nc,DPIO
  ld (DPDEF),a
  ld a,1
  ld (DPPEND),a
  ld a,(DPDRIVE)
  dec a
  ld e,a
  ld d,0
  ld c,14
  call BDOS
  or a
  jp nz,DPIO
  ld c,31
  ld de,0
  call BDOS
  ld a,h
  and $80
  jp z,DPIO
  ld de,7
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  inc hl
  ld (DPTOTAL),hl
  ld de,4097
  or a
  sbc hl,de
  jp nc,DPRANGE
  ld hl,(DPTOTAL)
  ld a,h
  or l
  jp z,DPRANGE
  ld hl,(DPFIRST)
  ld de,(DPCOUNT)
  add hl,de
  jp c,DPRANGE
  ld (DPEND),hl
  ld de,(DPTOTAL)
  or a
  sbc hl,de
  jr c,.rangeok
  jp nz,DPRANGE

.rangeok:
  ld hl,0
  ld (DPSLOT),hl
  ld a,0
  ld (DPCOP),a
  ld hl,DPOUT
  ld (DPPTR),hl
  ld hl,DPFCB
  ld de,DPFCB+1
  ld bc,35
  ld (hl),'?'
  ldir
  ld de,DPDMA
  ld c,26
  call BDOS
  or a
  jp nz,DPIO
  ld de,DPFCB
  ld c,17
  call BDOS

.entry:
  ld b,a
  ld a,h
  or a
  jp nz,DPIO
  ld a,b
  cp 4
  jp nc,DPIO
  ld a,(DPSLOT)
  and 3
  cp b
  jp nz,DPIO
  ld hl,(DPSLOT)
  ld de,(DPFIRST)
  or a
  sbc hl,de
  jr c,.skip
  ld a,b
  add a,a
  add a,a
  add a,a
  add a,a
  add a,a
  ld l,a
  ld h,0
  ld de,DPDMA
  add hl,de
  ld de,(DPPTR)
  ld bc,32
  ldir
  ld (DPPTR),de
  ld hl,DPCOP
  inc (hl)

.skip:
  ld hl,(DPSLOT)
  inc hl
  ld (DPSLOT),hl
  ld de,(DPEND)
  or a
  sbc hl,de
  jr z,.endpage
  ld de,DPFCB
  ld c,18
  call BDOS
  jp .entry

.endpage:
  ld hl,(DPEND)
  ld de,(DPTOTAL)
  or a
  sbc hl,de
  jr nz,.done
  ld de,DPFCB
  ld c,18
  call BDOS
  ld b,a
  ld a,h
  or a
  jp nz,DPIO
  ld a,b
  inc a
  jp nz,DPIO

.done:
  call DPREST
  ld a,(DPERR)
  or a
  jp nz,DPREL
  ld a,(DPCOP)
  ld (DPN),a
  jp DPREL

DPRANGE:
  ld a,1
  jr DPFAIL

DPIO:
  ld a,2

DPFAIL:
  ld (DPERR),a
  call DPREST

DPREL:
  xor a
  ld (DPBUSY),a
  ret

DPLOCK:
  ld a,4
  ld (DPERR),a
  xor a
  ld (DPN),a
  ret

; Pending drive restoration is retried
; before new parameters are examined.

DPREST:
  ld a,(DPPEND)
  or a
  ret z
  ld a,(DPDEF)
  ld e,a
  ld d,0
  ld c,14
  call BDOS
  or a
  jr nz,.bad
  xor a
  ld (DPPEND),a
  ret

.bad:
  ld a,2
  ld (DPERR),a
  ret

DPDRIVE:  DB    1
DPFIRST:  DW    0
DPCOUNT:  DW    16
DPN:      DB    0
DPERR:    DB    0
DPBUSY:   DB    0
DPPEND:   DB    0
DPDEF:    DB    0
DPTOTAL:  DW    0
DPEND:    DW    0
DPSLOT:   DW    0
DPCOP:    DB    0
DPPTR:    DW    0
DPFCB:    DS    36
