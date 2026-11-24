; Prove name absence and allocation
; consistency before native creation.
; No file writes or bitmap repairs.

DABITS    EQU   DPOUT

DACHECK:
  xor a
  ld (DAOK),a
  ld (DAWHY),a
  ld (DGOK),a
  ld (DSREADY),a
  ld (DSGOOD),a
  ld a,(DPBUSY)
  or a
  jp nz,DPLOCK
  xor a
  ld (DPERR),a
  ld a,1
  ld (DPBUSY),a
  call DPREST
  ld a,(DPPEND)
  or a
  jp nz,DSREL
  call DARUN
  call DPREST
  ld a,(DPERR)
  or a
  jr nz,.done
  ld a,1
  ld (DAOK),a

.done:
  jp DSREL

DARUN:
  ld a,(DPDRIVE)
  dec a
  cp 2
  jp nc,DSRANGE
  ld c,25
  ld de,0
  call BDOS
  cp 16
  jp nc,DSIO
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
  jp nz,DSIO
  ld c,31
  call BDOS
  ld a,h
  and $80
  jp z,DSIO
  ld (DSDPB),hl
  inc hl
  inc hl
  ld a,(DPDRIVE)
  add a,3
  cp (hl)
  jp nz,DSRANGE
  ld a,(hl)
  ld (DSBSH),a
  inc hl
  inc hl
  ld a,(DPDRIVE)
  dec a
  cp (hl)
  jp nz,DSRANGE
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld a,d
  or a
  jp z,DSRANGE
  ld (DSDSM),de
  ld hl,(DSDPB)
  ld de,7
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  inc hl
  ld (DPTOTAL),hl
  ld a,l
  and 3
  jp nz,DSRANGE
  ld a,h
  or l
  jp z,DSRANGE
  ld de,513
  or a
  sbc hl,de
  jp nc,DSRANGE
  ld hl,(DPTOTAL)
  srl h
  rr l
  srl h
  rr l
  ld (DSNREC),hl
  inc hl
  ld (DSFILE),hl
  ld a,(DPDRIVE)
  ld h,a
  ld l,0
  ld de,(DPTOTAL)
  or a
  sbc hl,de
  jp nz,DSRANGE
  ld hl,(DSDPB)
  ld de,9
  add hl,de
  ld a,(hl)
  cp $F0
  jp nz,DSRANGE
  inc hl
  ld a,(hl)
  or a
  jp nz,DSRANGE
  ld hl,(DSDSM)
  ld de,4096
  or a
  sbc hl,de
  jp nc,DSRANGE
  ld c,29
  ld de,0
  call BDOS
  ld a,(DPDRIVE)
  and l
  jp nz,DARONLY
  ld de,$FF
  ld c,32
  call BDOS
  cp 32
  jp nc,DSIO
  ld (DAUSER),a
  ld hl,(DSDSM)
  ld b,3

.bytes:
  srl h
  rr l
  djnz .bytes
  inc hl
  ld (DABYTES),hl
  ld c,27
  ld de,0
  call BDOS
  ld a,h
  and $80
  jp z,DSIO
  ld (DAALV),hl
  ld de,(DABYTES)
  dec de
  add hl,de
  jp c,DSIO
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
  ld (DASLOT),hl
  ld (DADFREE),hl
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
  ld a,(DASLOT)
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
  call DAENTRY
  ld a,(DPERR)
  or a
  ret nz
  ld hl,(DASLOT)
  inc hl
  ld (DASLOT),hl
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
  ld hl,DABITS
  ld de,(DAALV)
  ld bc,(DABYTES)

.compare:
  ld a,(de)
  cp (hl)
  jp nz,DAVECBAD
  inc hl
  inc de
  dec bc
  ld a,b
  or c
  jr nz,.compare
  ld hl,(DSDSM)
  inc hl
  ld de,(DAUSED)
  or a
  sbc hl,de
  ld (DAFREE),hl
  ld hl,(DADFREE)
  ld a,h
  or l
  jp z,DASPACE
  ld hl,(DSFILE)
  dec hl
  ld a,(DSBSH)
  ld b,a

.need:
  srl h
  rr l
  djnz .need
  inc hl
  ld (DANEED),hl
  ld de,(DAFREE)
  or a
  sbc hl,de
  jp c,DAFREECK
  jp z,DAFREECK
  jp DASPACE

DAFREECK:
  ld hl,(DAFREE)
  ld a,(DSBSH)
  ld b,a
  xor a

.shift:
  add hl,hl
  rla
  djnz .shift
  ld (DARECS),hl
  ld (DARECS+2),a
  ld de,DPDMA
  ld c,26
  call BDOS
  or a
  jp nz,DSIO
  ld a,(DPDRIVE)
  dec a
  ld e,a
  ld d,0
  ld c,46
  call BDOS
  or a
  jp nz,DSIO
  ld hl,DPDMA
  ld de,DARECS
  ld b,3
  call DSCMP
  jp nz,DAVECBAD
  ret

DAENTRY:
  ld hl,(DAROW)
  ld a,(hl)
  cp $E5
  jr nz,.live
  ld hl,(DADFREE)
  inc hl
  ld (DADFREE),hl
  ret

.live:
  cp 32
  jp nc,DAMAPBAD
  ld de,DAUSER
  ld a,(de)
  cp (hl)
  jr nz,.shape
  inc hl
  ld de,DSNAME
  ld b,11

.name:
  ld a,(hl)
  and $7F
  ld c,a
  ld a,(de)
  cp c
  jr nz,.shape
  inc hl
  inc de
  djnz .name
  jp DAEXISTS

.shape:
  ld hl,(DAROW)
  ld de,15
  add hl,de
  ld a,(hl)
  cp 129
  jp nc,DAMAPBAD
  ld e,a
  ld d,0
  ld hl,(DAROW)
  ld bc,12
  add hl,bc
  ld a,(DPDRIVE)
  dec a
  and (hl)
  jr z,.count
  ld hl,128
  add hl,de
  ex de,hl

.count:
  ld a,d
  or e
  jr z,.zero
  ex de,hl
  dec hl
  ld a,(DSBSH)
  ld b,a

.cells:
  srl h
  rr l
  djnz .cells
  inc l
  ld a,l
  jr .ready

.zero:
  xor a

.ready:
  ld (DACELLS),a
  xor a
  ld (DAIDX),a
  ld hl,(DAROW)
  ld de,16
  add hl,de

.pointer:
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld (DARPTR),hl
  ld a,d
  or e
  jr z,.next
  ld a,(DAIDX)
  ld hl,DACELLS
  cp (hl)
  jp nc,DAMAPBAD
  call DAMARK
  ld a,(DPERR)
  or a
  ret nz

.next:
  ld hl,DAIDX
  inc (hl)
  ld a,(hl)
  cp 8
  ret z
  ld hl,(DARPTR)
  jr .pointer

DAMARK:
  ld hl,(DSDSM)
  or a
  sbc hl,de
  jp c,DAMAPBAD
  ld a,e
  and 7
  ld b,a
  ld a,$80
  jr z,.mask

.bit:
  rrca
  djnz .bit

.mask:
  ld c,a
  ld h,d
  ld l,e
  ld b,3

.index:
  srl h
  rr l
  djnz .index
  ld de,DABITS
  add hl,de
  ld a,(hl)
  and c
  jp nz,DAMAPBAD
  ld a,(hl)
  or c
  ld (hl),a
  ld hl,(DAUSED)
  inc hl
  ld (DAUSED),hl
  ret

DAEXISTS:
  ld a,1
  jr DABAD

DAMAPBAD:
  ld a,2
  jr DABAD

DAVECBAD:
  ld a,3
  jr DABAD

DARONLY:
  ld a,4
  jr DABAD

DASPACE:
  ld a,5
  ld (DAWHY),a
  ld a,9
  jp DSFAIL

DABAD:
  ld (DAWHY),a
  ld a,3
  jp DSFAIL

DAOK:     DB    0
DAWHY:    DB    0
DAUSER:   DB    0
DACELLS:  DB    0
DAIDX:    DB    0
DABYTES:  DW    0
DAALV:    DW    0
DAUSED:   DW    0
DAFREE:   DW    0
DADFREE:  DW    0
DANEED:   DW    0
DASLOT:   DW    0
DAROW:    DW    0
DARPTR:   DW    0
DARECS:   DS    3
