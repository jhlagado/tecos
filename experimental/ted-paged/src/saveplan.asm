; Dry-run planner. Never writes a file.
; Compare ordinary text in record units.
; Public stream: SVRESET then SVNEXT.
; SVNEW/SVOLD expose compared records.
; Counts exclude bytes past text EOF.
; Call after private window spill.
; No source-identity/recovery claim.

SVNEW     EQU   $5D00
SVOLD     EQU   $5D80
SVSIZE    EQU   39

SVPLAN:
  call SVRESET
  ld a,(SVERR)
  or a
  ret nz

.next:
  call SVNEXT
  ld a,(SVERR)
  or a
  ret nz
  ld a,(SVDONE)
  or a
  jr z,.next
  ret

SVRESET:
  xor a
  ld (SVERR),a
  ld (SVDONE),a
  ld (SVREADY),a
  ld (FINGER),a
  ld a,(EDOPEN)
  or a
  jr nz,.open
  ld a,5
  ld (SVERR),a
  ret

.open:
  ld hl,SVSTATS
  ld de,SVSTATS+1
  ld bc,SVSIZE-1
  ld (hl),0
  ldir
  ld hl,SVFIRST
  ld de,SVFIRST+1
  ld bc,7
  ld (hl),$FF
  ldir
  ld hl,SVMAX
  ld de,DOCLEN
  call COPY32
  ld hl,DOCLEN
  ld de,LENGTH
  call CMP32
  jr c,.map
  ld hl,SVMAX
  ld de,LENGTH
  call COPY32

.map:
  xor a
  ld (EDERR),a
  ld hl,CURPOS
  call ZERO32
  call IXSCAN

.span:
  ld hl,SCANLEFT
  call NONZERO
  jr z,.ready
  call IXNEXT
  ld a,(EDERR)
  or a
  jp nz,SVFAIL
  ld a,(NODE)
  or a
  jr nz,.advance
  ld hl,CURPOS
  ld de,NODE+1
  call CMP32
  jr z,.advance
  ld a,1
  ld (SVSHIFT),a

.advance:
  ld hl,CURPOS
  ld de,NODE+5
  call ADD32
  jr .span

.ready:
  ld a,1
  ld (SVREADY),a
  ret

SVNEXT:
  xor a
  ld (SVERR),a
  ld (SVCHANGE),a
  ld a,(SVREADY)
  or a
  jr nz,.open
  ld a,5
  ld (SVERR),a
  ret

.open:
  ld hl,SVCUR
  ld de,SVMAX
  call CMP32
  jp c,SVFINISH
  jp z,SVFINISH
  ld hl,SVNEW
  ld de,SVNEW+1
  ld bc,255
  ld (hl),$1A
  ldir
  ld hl,0
  ld (SVNC),hl
  ld (SVOC),hl
  ld hl,SVCUR
  ld de,DOCLEN
  call CMP32
  jr c,.old
  jr z,.old
  ld hl,EDITPOS
  ld de,SVCUR
  call COPY32
  ld hl,128
  ld (READLEN),hl
  call EDREAD
  ld a,(EDERR)
  or a
  jp nz,SVFAIL
  ld bc,(RCOUNT)
  ld (SVNC),bc
  ld hl,READBUF
  ld de,SVNEW
  ldir

.old:
  ld hl,SVCUR
  ld de,LENGTH
  call CMP32
  jr c,.compare
  jr z,.compare
  ld hl,SVREMAIN
  ld de,LENGTH
  call COPY32
  ld hl,SVREMAIN
  ld de,SVCUR
  call SUB32
  ld bc,128
  ld hl,(SVREMAIN+2)
  ld a,h
  or l
  jr nz,.count
  ld hl,(SVREMAIN)
  ld de,128
  or a
  sbc hl,de
  jr nc,.count
  add hl,de
  ld b,h
  ld c,l

.count:
  ld (SVOC),bc
  ld hl,OFFSET
  ld de,SVCUR
  call COPY32
  call PGGET
  ld a,(ERROR)
  or a
  jp nz,SVIO
  ld de,SVOLD
  ld bc,(SVOC)
  ldir

.compare:
  ld hl,SVBYTE
  ld de,SVCUR
  call COPY32
  ld hl,(SVNC)
  ld de,(SVOC)
  or a
  sbc hl,de
  jr nc,.newcount
  ex de,hl
  jr .bytes

.newcount:
  ld hl,(SVNC)

.bytes:
  ld b,l
  ld hl,SVNEW
  ld de,SVOLD

.byte:
  ld a,(de)
  cp (hl)
  jr z,.same
  ld a,1
  ld (SVCHANGE),a
  ld a,(SVFIRST+3)
  cp $FF
  jr nz,.same
  push hl
  push de
  push bc
  ld hl,SVFIRST
  ld de,SVBYTE
  call COPY32
  pop bc
  pop de
  pop hl

.same:
  inc hl
  inc de
  push hl
  push bc
  ld hl,SVBYTE
  call INC32
  pop bc
  pop hl
  djnz .byte
  ld hl,SVRECS
  call INC32
  ld a,(SVCHANGE)
  or a
  jr z,.advance
  ld hl,SVDIRTY
  call INC32
  ld hl,(SVNC)
  ld a,h
  or l
  jr z,.removed
  ld hl,SVWRITES
  call INC32
  ld hl,SVSECTAG
  ld de,SVCUR
  call COPY32
  xor a
  ld (SVSECTAG),a
  ld a,(SVSECTAG+1)
  and $FE
  ld (SVSECTAG+1),a
  ld hl,SVSECTAG
  ld de,SVLSECT
  call CMP32
  jr z,.advance
  ld hl,SVLSECT
  ld de,SVSECTAG
  call COPY32
  ld hl,SVSECTS
  call INC32
  jr .advance

.removed:
  ld hl,SVREMOVE
  call INC32

.advance:
  ld hl,SVSTEP
  call ZERO32
  ld hl,128
  ld (SVSTEP),hl
  ld hl,SVCUR
  ld de,SVSTEP
  call ADD32
  ret

; Classes: 0 unchanged, 1 stable,
; 2 append, 3 growing shifted suffix,
; 4 shrink, 5 balanced shifted suffix.
; Equal length alone is not stable.

SVFINISH:
  ld a,1
  ld (SVDONE),a
  ld hl,SVDIRTY
  call NONZERO
  ret z
  ld hl,DOCLEN
  ld de,LENGTH
  call CMP32
  jr c,.grow
  ld a,4
  jr nz,.class
  ld a,(SVSHIFT)
  or a
  ld a,1
  jr z,.class
  ld a,5
  jr .class

.grow:
  ld hl,SVFIRST
  ld de,LENGTH
  call CMP32
  ld a,2
  jr c,.class
  jr z,.class
  ld a,3

.class:
  ld (SVCLASS),a
  ret

SVIO:
  ld a,2
  jr SVFAIL

SVFAIL:
  ld (SVERR),a
  xor a
  ld (SVREADY),a
  ret

SVERR:    DB    0
SVREADY:  DB    0
SVDONE:   DB    0

SVSTATS:
SVSHIFT:  DB    0
SVCLASS:  DB    0
SVCHANGE: DB    0
SVCUR:    DS    4
SVRECS:   DS    4
SVDIRTY:  DS    4
SVWRITES: DS    4
SVREMOVE: DS    4
SVSECTS:  DS    4
SVMAX:    DS    4
SVFIRST:  DS    4
SVLSECT:  DS    4

SVEND:
SVSECTAG: DS    4
SVREMAIN: DS    4
SVSTEP:   DS    4
SVBYTE:   DS    4
SVNC:     DW    0
SVOC:     DW    0

SVCODE:
  DS (STACK-256-$)>>15
