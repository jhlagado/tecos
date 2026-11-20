; Read-only proposed intent binding.
; Complete sealed/current catalog match,
; global allocation audit, dense files,
; fresh old/new physical identities.
; RAM result only. No rename authority.
; Physical files limited to one MiB.

RIBIND:
  xor a
  ld (RIBOK),a
  ld a,(RIACT)
  or a
  jp nz,DPLOCK
  ld a,(DPBUSY)
  or a
  jp nz,DPLOCK
  ld a,(SCACT)
  or a
  jp nz,DPLOCK
  ld a,(DCACT)
  or a
  jp nz,DPLOCK
  ld a,(DGACT)
  or a
  jp nz,DPLOCK
  ld a,1
  ld (RIACT),a
  call SCCHECK
  ld a,(DPERR)
  or a
  jr nz,RIFIN
  ld hl,DSHEAD+22
  ld de,RIBCRC
  ld bc,4
  ldir
  ld a,(DSHEAD+6)
  ld (RIUSER),a
  ld a,1
  ld (DPBUSY),a
  call RIRUN

RIFIN:
  call DPREST
  ld a,(DPERR)
  or a
  jr nz,.done
  ld a,1
  ld (RIBOK),a

.done:
  xor a
  ld (RIACT),a
  ld (DPBUSY),a
  ld (SCOK),a
  ld (DSREADY),a
  ld (DSGOOD),a
  ld (IDREADY),a
  ld (IDOK),a
  ret

RIRUN:
  call SCGEOM
  ld a,(DPERR)
  or a
  ret nz
  xor a
  ld (RIFAM),a
  call RICAP
  ld a,(DPERR)
  or a
  ret nz
  ld a,1
  ld (RIFAM),a
  call RICAP
  ld a,(DPERR)
  or a
  ret nz
  call RIRAW
  ld a,(DPERR)
  or a
  ret nz
  xor a
  ld (RIFAM),a
  call RIVER
  ld a,(DPERR)
  or a
  ret nz
  ld a,1
  ld (RIFAM),a
  jp RIVER

RISELECT:
  ld a,(RIFAM)
  or a
  ld hl,RIOLD
  ld de,RINAMES
  jr z,.chosen
  ld hl,RINEW
  ld de,RINAMES+11

.chosen:
  ld (RICUR),hl
  ex de,hl
  ld de,IDNAME
  ld bc,11
  ldir
  ld a,(DPDRIVE)
  ld (IDDRIVE),a
  ret

RICAP:
  call RISELECT
  ld a,(RIFAST)
  or a
  call nz,RISIZE
  ld a,(DPERR)
  or a
  ret nz
  call IDCAP
  ld a,(IDERR)
  or a
  jp nz,DSFAIL
  ld hl,IDBASE
  ld de,(RICUR)
  ld bc,25
  ldir
  ld hl,(RICUR)
  ld de,6
  add hl,de
  ld a,(hl)
  inc hl
  or (hl)
  jp nz,DSRANGE
  ld hl,(RICUR)
  ld de,4
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld hl,8193
  or a
  sbc hl,de
  jp c,DSRANGE
  jp z,DSRANGE
  ret

; One-way size hint: only early refusal.
; Actual scan retains its own bound.

RISIZE:
  ld hl,IDFCB
  ld de,IDFCB+1
  ld bc,35
  ld (hl),0
  ldir
  ld a,(DPDRIVE)
  ld (IDFCB),a
  ld hl,IDNAME
  ld de,IDFCB+1
  ld bc,11
  ldir
  ld de,IDFCB
  ld c,35
  call BDOS
  ld a,h
  or a
  jp nz,DSIO
  ld a,(IDFCB+35)
  or a
  jp nz,DSRANGE
  ld de,(IDFCB+33)
  ld hl,8193
  or a
  sbc hl,de
  jp c,DSRANGE
  jp z,DSRANGE
  ret

RIVER:
  call RISELECT
  ld hl,(RICUR)
  ld de,IDBASE
  ld bc,25
  ldir
  ld a,1
  ld (IDREADY),a
  call IDVERIFY
  ld a,(IDERR)
  or a
  jp nz,DSFAIL
  ret

; All raw slots contribute to CRC and
; allocation proof, including strangers.

RIRAW:
  ld hl,(DSDSM)
  ld de,4096
  or a
  sbc hl,de
  jp nc,DSRANGE
  ld hl,DABITS
  ld de,DABITS+1
  ld bc,511
  ld (hl),0
  ldir
  ld a,$F0
  ld (DABITS),a
  ld hl,4
  ld (DAUSED),hl
  ld hl,0
  ld (DADFREE),hl
  ld (RISLOT),hl
  ld (RICOUNT),hl
  ld (RICOUNT+2),hl
  ld a,255
  ld (DAUSER),a
  ld hl,RIBITS
  ld de,RIBITS+1
  ld bc,15
  ld (hl),0
  ldir
  ld hl,(DSDSM)
  ld b,3

.bytes:
  srl h
  rr l
  djnz .bytes
  inc hl
  ld (DABYTES),hl
  ld c,27
  call BDOS
  ld a,h
  and $80
  jp z,DSIO
  ld (DAALV),hl
  ld de,(DABYTES)
  dec de
  add hl,de
  jp c,DSIO
  call DSINIT
  ld hl,DPFCB
  ld de,DPFCB+1
  ld bc,35
  ld (hl),'?'
  ldir
  ld de,DPDMA
  ld c,26
  call BDOS
  or a
  jp nz,DSIO
  ld de,DPFCB
  ld c,17
  call BDOS

.entry:
  ld b,a
  ld a,h
  or a
  jp nz,DSIO
  ld a,b
  cp 4
  jp nc,DSIO
  ld a,(RISLOT)
  and 3
  cp b
  jp nz,DSIO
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
  ld (DAROW),hl
  ld (RIROWPTR),hl
  call DAENTRY
  ld a,(DPERR)
  or a
  ret nz
  call RIROW
  ld a,(DPERR)
  or a
  ret nz
  ld ix,(RIROWPTR)
  ld c,32
  call DSUPDATE
  ld hl,(RISLOT)
  inc hl
  ld (RISLOT),hl
  ld de,(DPTOTAL)
  or a
  sbc hl,de
  jr z,.end
  ld de,DPFCB
  ld c,18
  call BDOS
  jp .entry

.end:
  ld de,DPFCB
  ld c,18
  call BDOS
  ld b,a
  ld a,h
  or a
  jp nz,DSIO
  ld a,b
  inc a
  jp nz,DSIO
  call DSFINAL
  ld hl,DSCRC
  ld de,RIBCRC
  ld b,4
  call DSCMP
  jp nz,DSFOREIG
  ld hl,DABITS
  ld de,(DAALV)
  ld bc,(DABYTES)

.vector:
  ld a,(de)
  cp (hl)
  jp nz,DSFOREIG
  inc hl
  inc de
  dec bc
  ld a,b
  or c
  jr nz,.vector
  xor a
  ld (RIFAM),a
  call RICOVER
  ld a,(DPERR)
  or a
  ret nz
  ld a,1
  ld (RIFAM),a
  jp RICOVER

RIROW:
  ld hl,(RIROWPTR)
  ld a,(RIUSER)
  cp (hl)
  ret nz
  ld de,RINAMES+22
  call RINAME
  jp z,DSFOREIG
  ld de,RINAMES
  call RINAME
  ld a,0
  jr z,.family
  ld de,RINAMES+11
  call RINAME
  ret nz
  ld a,1

.family:
  ld (RIFAM),a
  call RISELECT
  ld hl,(RIROWPTR)
  inc hl
  ld b,11

.attrs:
  bit 7,(hl)
  jp nz,DSFOREIG
  inc hl
  djnz .attrs
  ld a,(hl)
  and $E0
  jp nz,DSFOREIG
  ld c,(hl)
  inc hl
  ld a,(hl)
  or a
  jp nz,DSFOREIG
  inc hl
  ld a,(hl)
  and $C0
  jp nz,DSFOREIG
  ld l,(hl)
  ld h,0
  ld b,5

.exshift:
  add hl,hl
  djnz .exshift
  ld a,l
  or c
  ld l,a
  ld (RIVIRT),hl
  ld a,(DPDRIVE)
  cp 2
  jr nz,.index
  srl h
  rr l

.index:
  ld a,h
  or a
  jp nz,DSFOREIG
  ld a,l
  cp 64
  jp nc,DSFOREIG
  ld (RIINDEX),a
  ld b,7
  ld a,(DPDRIVE)
  dec a
  add a,b
  ld b,a

.first:
  add hl,hl
  djnz .first
  ld (RIFIRST),hl
  ex de,hl
  ld hl,(RICUR)
  inc hl
  inc hl
  inc hl
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ld a,h
  or l
  jr nz,.nonempty
  ld a,(RIINDEX)
  or a
  jp nz,DSFOREIG
  jr .length

.nonempty:
  or a
  sbc hl,de
  jp c,DSFOREIG
  ld a,h
  or l
  jp z,DSFOREIG
  ld a,(DPDRIVE)
  ld d,a
  ld e,0
  srl d
  rr e
  push hl
  or a
  sbc hl,de
  pop hl
  jr c,.length
  ex de,hl

.length:
  ld (RIENTRY),hl
  ld a,h
  or l
  jr z,.empty
  dec hl
  ld a,l
  and 127
  inc a
  ld c,a
  ld de,(RIFIRST)
  add hl,de
  ld b,7

.last:
  srl h
  rr l
  djnz .last
  jr .canon

.empty:
  ld c,0

.canon:
  ld de,(RIVIRT)
  or a
  sbc hl,de
  jp nz,DSFOREIG
  ld hl,(RIROWPTR)
  ld de,15
  add hl,de
  ld a,c
  cp (hl)
  jp nz,DSFOREIG
  ld hl,(RIENTRY)
  ld a,h
  or l
  jr z,.needed
  dec hl
  ld a,(DSBSH)
  ld b,a

.cells:
  srl h
  rr l
  djnz .cells
  inc hl

.needed:
  ld c,l
  ld hl,(RIROWPTR)
  ld de,16
  add hl,de
  ld b,8

.map:
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld a,c
  or a
  jr z,.unused
  ld a,d
  or e
  jp z,DSFOREIG
  dec c
  jr .next

.unused:
  ld a,d
  or e
  jp nz,DSFOREIG

.next:
  djnz .map
  jp RIMARK

RINAME:
  ld hl,(RIROWPTR)
  inc hl
  ld b,11

.byte:
  ld a,(hl)
  and $7F
  ld c,a
  ld a,(de)
  cp c
  ret nz
  inc hl
  inc de
  djnz .byte
  ret

RIMARK:
  ld a,(RIINDEX)
  and 7
  ld b,a
  ld a,$80
  jr z,.mask

.bit:
  rrca
  djnz .bit

.mask:
  ld c,a
  ld a,(RIINDEX)
  rrca
  rrca
  rrca
  and 7
  ld e,a
  ld a,(RIFAM)
  add a,a
  add a,a
  add a,a
  add a,e
  ld e,a
  ld d,0
  ld hl,RIBITS
  add hl,de
  ld a,(hl)
  and c
  jp nz,DSFOREIG
  ld a,(hl)
  or c
  ld (hl),a
  ld a,(RIFAM)
  add a,a
  ld e,a
  ld hl,RICOUNT
  add hl,de
  inc (hl)
  ret nz
  inc hl
  inc (hl)
  ret

RICOVER:
  call RISELECT
  ld hl,(RICUR)
  ld de,4
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  ld a,h
  or l
  jr z,.one
  dec hl
  ld b,7
  ld a,(DPDRIVE)
  dec a
  add a,b
  ld b,a

.shift:
  srl h
  rr l
  djnz .shift

.one:
  inc hl
  push hl
  ld a,(RIFAM)
  add a,a
  ld e,a
  ld d,0
  ld hl,RICOUNT
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  pop hl
  or a
  sbc hl,de
  jp nz,DSFOREIG
  ret

RIFAST:   DB    1
RIBOK:    DB    0
RIACT:    DB    0
RIUSER:   DB    0
RIFAM:    DB    0
RIINDEX:  DB    0
RICUR:    DW    0
RIROWPTR: DW    0
RISLOT:   DW    0
RIVIRT:   DW    0
RIFIRST:  DW    0
RIENTRY:  DW    0
RICOUNT:  DS    4
RIBITS:   DS    16
RIBCRC:   DS    4
RIOLD:    DS    25
RINEW:    DS    25
RINAMES:  DB    "SOURCE  TXT"
          DB    "EXPORT  TXT"
          DB    "PRIOR   TXT"
