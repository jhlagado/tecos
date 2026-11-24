; Optional small packed-leaf budget.
; Mode 0 reference, 1 check (optional).
; Code 9 insufficient space/entries.
; Dense append-only current files.
; Pinned wide-map BSH4/5, EXM0/1.
; Not a physical allocation lock.

VSDBUF    EQU   $6480

VSPREF:
  ld a,(VSPEND)
  or a
  jr z,.enter
  call VSREST
  or a
  jp nz,VIO

.enter:
  xor a
  ld (VSPASS),a
  ld (VERR),a
  ld a,(VSMODE)
  or a
  ret z
  cp 1
  jp nz,VRANGE
  ld a,(VLPLAN)
  cp 2
  jp nc,VRANGE
  ld a,(VBPLAN)
  cp 2
  jp nc,VRANGE
  ld a,(VBDIR)
  cp 2
  jp nc,VRANGE
  xor a
  ld (VBTIGHT),a
  ld (VLPACK),a
  ld (VBSCAN),a
  ld hl,VSDFREE
  call ZERO32
  ld hl,VSBNEED
  ld de,VSBNEED+1
  ld bc,7
  ld (hl),0
  ldir
  ld hl,(VACOUNT)
  ld a,h
  or l
  jr nz,.plan
  ld hl,VECUT
  call NONZERO
  jp z,VSPASSOK
  ld hl,VECUT
  ld de,VDOC
  call CMP32
  jp z,VSPASSOK

.plan:
  ld hl,VSLOG
  ld de,VATAIL
  call COPY32
  ld hl,VSLOG
  ld a,7
  call VSSHIFT
  ld hl,VSLOG
  ld de,VSTEMP
  call COPY32
  ld hl,VSENDLOG
  ld de,VSLOG
  call COPY32
  ld hl,VSADD
  call ZERO32
  ld hl,(VACOUNT)
  ld de,127
  add hl,de
  ld b,7

.records:
  srl h
  rr l
  djnz .records
  ld (VSADD),hl
  ld hl,VSENDLOG
  ld de,VSADD
  call ADD32
  ld hl,VSENDLOG
  ld de,VSLIMIT
  call CMP32
  jp c,VRANGE
  ld hl,VSINDEX
  call ZERO32
  ld hl,(VNEXT)
  dec hl
  ld (VSINDEX),hl
  ld hl,VSENDIDX
  ld de,VSINDEX
  call COPY32
  ld hl,VECUT
  ld de,VDOC
  call CMP32
  jr nz,.budget
  ld hl,VSENDIDX
  ld de,VSONE
  call ADD32
  jr .query

.budget:
  call VEBUDGET
  ld a,(VERR)
  or a
  ret nz
  ld a,(VBPLAN)
  or a
  jr z,.bounded
  ld a,(VEHEIGHT)
  cp 1
  jr nz,.bounded
  ld a,(VBUF)
  or a
  jr z,.rootok
  cp 2
  jr nz,.bounded
  ld a,(VLPLAN)
  or a
  jr z,.bounded
  ld a,(VBUF+8)
  cp 10
  jr nc,.bounded
  ld a,1
  ld (VLPACK),a

.rootok:
  ld a,(VROOT)
  ld b,a
  ld a,(VROOT+1)
  or b
  jr z,.bounded
  ld hl,(VNEXT)
  ld de,7
  add hl,de
  jp c,VRANGE
  ld a,1
  ld (VBTIGHT),a

.bounded:
  dec hl
  ld (VSENDIDX),hl

.query:
  ld c,25
  call BDOS
  cp 16
  jp nc,VIO
  ld (VSDEF),a
  ld a,(VAWORK)
  dec a
  ld e,a
  ld c,14
  call BDOS
  or a
  jp nz,.bad
  ld c,31
  call BDOS
  ld (VSDPB),hl
  ld de,2
  add hl,de
  ld a,(hl)
  cp 4
  jr z,.bsh
  cp 5
  jp nz,.bad

.bsh:
  ld (VSBSH),a
  sub 4
  ld b,a
  inc hl
  inc hl
  ld a,(hl)
  cp b
  jp nz,.bad
  inc hl
  ld de,VSDSM
  ld bc,4
  ldir
  ld a,(VSDSM+1)
  or a
  jr z,.bad
  ld hl,(VSDRM)
  ld de,4096
  or a
  sbc hl,de
  jr nc,.bad
  ld hl,(VSDRM)
  inc hl
  ld (VSDIRTOT),hl
  call VBGROWS
  ld hl,VSFREE
  call ZERO32
  ld de,VSFREE
  ld c,26
  call BDOS
  ld a,(VAWORK)
  dec a
  ld e,a
  ld c,46
  call BDOS
  or a
  jp nz,.bad
  ld a,(VBDIR)
  or a
  jr z,.scan
  ld hl,VSNEDIR
  call NONZERO
  jr z,.restore

.scan:
  ld a,1
  ld (VBSCAN),a
  call VSDIRECT
  jr .restore

.bad:
  call VIO

.restore:
  call VSREST
  or a
  jr z,.restok
  call VIO
  call VSREST

.restok:
  ld a,(VERR)
  or a
  ret nz
  call VAGUARD
  ld a,(VERR)
  or a
  ret nz
  ld hl,VSOLD
  ld de,VSINDEX
  call COPY32
  ld hl,VFCB
  ld (VTFPTR),hl
  call VSPHYS
  ld a,(VERR)
  or a
  ret nz
  ld hl,VSOLD
  ld de,VSLOG
  call COPY32
  ld hl,VAFCB
  ld (VTFPTR),hl
  call VSPHYS
  ld a,(VERR)
  or a
  ret nz
  ld a,(VSFREE)
  ld b,a
  ld a,(VSBSH)
  cp 4
  ld a,b
  jr nz,.mask5
  and 15
  jr .masked

.mask5:
  and 31

.masked:
  jp nz,VBAD
  ld hl,VSFREE
  ld a,(VSBSH)
  call VSSHIFT
  ld hl,VSBNEED
  ld de,VSTEMP
  call CMP32
  jr c,VSSPACE
  ld hl,VSNEDIR
  ld de,VSDFREE
  call CMP32
  jr c,VSSPACE

VSPASSOK:
  call VAGUARD
  ld a,(VERR)
  or a
  ret nz
  ld a,1
  ld (VSPASS),a
  ret

VSSPACE:
  ld a,9
  jp VFAIL

VSREST:
  ld a,(VSDEF)
  ld e,a
  ld c,14
  call BDOS
  or a
  jr nz,.failed
  xor a
  ld (VSPEND),a
  ret

.failed:
  ld a,1
  ld (VSPEND),a
  or a
  ret

; Raw default-drive directory search.
; Count only E5h allocatable slots,
; including foreign users' entries.
; Require every slot plus ordinary end.

VSDIRECT:
  ld hl,VSDFREE
  call ZERO32
  ld hl,0
  ld (VSDIRAT),hl
  ld de,VSDBUF
  ld c,26
  call BDOS
  ld de,VSSFCB
  ld c,17
  call BDOS

.slot:
  ld b,a
  ld a,(VSDIRAT)
  and 3
  cp b
  jp nz,VIO
  ld a,b
  rlca
  rlca
  rlca
  rlca
  rlca
  ld e,a
  ld d,0
  ld hl,VSDBUF
  add hl,de
  ld a,(hl)
  cp $E5
  jr nz,.next
  ld hl,VSDFREE
  ld de,VSONE
  call ADD32

.next:
  ld hl,(VSDIRAT)
  inc hl
  ld (VSDIRAT),hl
  ld de,(VSDIRTOT)
  or a
  sbc hl,de
  jr z,.end
  ld c,18
  call BDOS
  jr .slot

.end:
  ld c,18
  call BDOS
  inc a
  jp nz,VIO
  ld a,h
  or a
  jp nz,VIO
  ret

; Check file record count against the
; dense monotonic cursor before credit.

VSPHYS:
  call VTFOPEN
  ld a,(VERR)
  or a
  ret nz
  ld de,(VTFPTR)
  ld c,35
  call BDOS
  ld a,h
  or a
  jp nz,.bad
  ld hl,(VTFPTR)
  ld de,33
  add hl,de
  ld de,VSTEMP
  ld bc,3
  ldir
  xor a
  ld (VSTEMP+3),a
  ld hl,VSTEMP
  ld de,VSOLD
  call CMP32
  jr z,.close
  call VCONFL
  jr .close

.bad:
  call VIO

.close:
  jp VTFCLOSE

; Additional block and extent groups
; from ceil(end)-ceil(current).

VBGROWS:
  ld hl,VSOLD
  ld de,VSINDEX
  call COPY32
  ld hl,VSEND
  ld de,VSENDIDX
  call COPY32
  call VSGROW
  ld hl,VSOLD
  ld de,VSLOG
  call COPY32
  ld hl,VSEND
  ld de,VSENDLOG
  call COPY32
  jp VSGROW

VSGROW:
  ld hl,VSOLD
  ld a,(VSBSH)
  call VSCEIL
  ld hl,VSACUR
  ld de,VSTEMP
  call COPY32
  ld hl,VSEND
  ld a,(VSBSH)
  call VSCEIL
  ld hl,VSTEMP
  ld de,VSACUR
  call SUB32
  ld hl,VSBNEED
  ld de,VSTEMP
  call ADD32
  ld hl,VSOLD
  call VSDCEIL
  ld hl,VSACUR
  ld de,VSTEMP
  call COPY32
  ld hl,VSEND
  call VSDCEIL
  ld hl,VSTEMP
  ld de,VSACUR
  call SUB32
  ld hl,VSNEDIR
  ld de,VSTEMP
  call ADD32
  ret

VSDCEIL:
  ld a,(VSBSH)
  add a,3
  call VSCEIL
  ld hl,VSTEMP
  call NONZERO
  ret nz
  ld a,1
  ld (VSTEMP),a
  ret

VSCEIL:
  ld (VSSH),a
  push hl
  ld hl,VSBIAS
  call ZERO32
  ld hl,1
  ld a,(VSSH)
  ld b,a

.bias:
  add hl,hl
  djnz .bias
  dec hl
  ld (VSBIAS),hl
  pop de
  ld hl,VSTEMP
  call COPY32
  ld hl,VSTEMP
  ld de,VSBIAS
  call ADD32
  ld hl,VSTEMP
  ld a,(VSSH)

VSSHIFT:
  ld (VSSH),a
  ld de,VSTEMP
  ld bc,4
  ldir
  ld a,(VSSH)
  ld b,a

.shift:
  ld hl,VSTEMP+3
  srl (hl)
  dec hl
  rr (hl)
  dec hl
  rr (hl)
  dec hl
  rr (hl)
  djnz .shift
  ret

VSPEND:   DB    0
VSMODE:   DB    0
VSPASS:   DB    0
VSDEF:    DB    0
VSBSH:    DB    0
VSSH:     DB    0
VSDPB:    DW    0
VSDSM:    DW    0
VSDRM:    DW    0
VSDIRTOT: DW    0
VSDIRAT:  DW    0
VSFREE:   DS    4
VSDFREE:  DS    4
VSLOG:    DS    4
VSENDLOG: DS    4
VSINDEX:  DS    4
VSENDIDX: DS    4
VSOLD:    DS    4
VSEND:    DS    4
VSACUR:   DS    4
VSTEMP:   DS    4
VSBIAS:   DS    4
VSADD:    DS    4
VSONE:    DB    1,0,0,0
VSLIMIT:  DB    0,0,1,0

VSBNEED:  DS    4
VSNEDIR:  DS    4
VSSFCB:   DB    '?'
  DS 35

VBPLAN:   DB    0
VBDIR:    DB    0
VBTIGHT:  DB    0
VBSCAN:   DB    0

VLPLAN:   DB    0
VLPACK:   DB    0
