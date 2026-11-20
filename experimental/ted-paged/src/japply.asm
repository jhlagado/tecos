; Live fixed-size source transaction.
; Cold restart arbitration is separate.

JSAVE:
  xor a
  ld (JERR),a
  ld (JRESULT),a
  ld (JNOOP),a
  ld a,(EDOPEN)
  or a
  jp z,JCLOSED
  ld a,(OVREADY)
  or a
  jp z,JCLOSED
  ld a,(OVWORK)
  ld hl,OVDFCB
  cp (hl)
  jp nz,JCONFL
  ld e,$FF
  ld c,32
  call BDOS
  ld hl,OVUSER
  cp (hl)
  jp nz,JCONFL
  ld a,(JPHASE)
  cp 2
  jp z,JUNSURE
  cp 3
  jp z,JUNSURE
  cp 4
  jp z,JUNSURE
  cp 6
  jp z,JUNSURE
  ld a,(JPOPT)
  or a
  jr z,.prepare
  ld a,(EDDIRTY)
  or a
  jr nz,.prepare
  ld a,(JSYNC)
  or a
  jr z,.prepare
  ld hl,IDBASE
  ld de,JSBASE
  ld b,25
  call IDCMP
  jr nz,.prepare
  ld hl,DOCLEN
  ld de,JSBASE+8
  call CMP32
  jr nz,.prepare
  call IDVERIFY
  ld a,(IDERR)
  or a
  jr z,.noop
  cp 3
  jp z,JCONFL
  jp JIOERR

.noop:
  ld a,1
  ld (JNOOP),a
  ld (JRESULT),a
  ret

.prepare:
  xor a
  ld (JDEGRADE),a
  ld a,(JOWN)
  or a
  call nz,JRETIRE
  ld a,(JERR)
  or a
  jp nz,JUNSURE
  call JPREP
  ld a,(JERR)
  or a
  ret nz
  ld a,(JNOOP)
  or a
  jp nz,JSSYNC
  ld a,(JREADY)
  or a
  jp z,JBAD
  ld a,2
  ld (JPHASE),a
  ld a,1
  ld (JAFMODE),a
  call JREPLAY
  ld a,(JERR)
  or a
  jr nz,.rollback
  call IDSCAN
  ld a,(IDERR)
  or a
  jr nz,.rollback
  ld hl,IDCRC
  ld de,JHEAD+44
  call CMP32
  jr nz,.rollback
  ld hl,IDREC
  ld de,JHEAD+28
  call CMP32
  jr nz,.rollback
  ld hl,IDLEN
  ld de,JHEAD+36
  call CMP32
  jr nz,.rollback
  ld a,3
  ld (JPHASE),a
  ld a,1
  ld (JMKIND),a
  call JTERMIN
  ld a,(JPOINT)
  or a
  jp z,JUNSURE
  ld a,(JERR)
  or a
  jr z,.complete
  ld a,1
  ld (JDEGRADE),a

.complete:
  ld hl,IDDATA
  ld de,IDBASE
  ld bc,25
  ldir
  ld a,1
  ld (JOWN),a
  ld (JTERM),a
  ld a,5
  ld (JPHASE),a
  ld a,2
  ld (JRESULT),a
  xor a
  ld (JERR),a
  call JSSYNC
  ret

.rollback:
  call JROLL
  ld a,(JERR)
  or a
  jp nz,JUNSURE
  ld a,3
  ld (JRESULT),a
  jp JIOERR

; Called only after verified commitment
; or complete logical no-op comparison.
; A later accepted edit invalidates it.

JSSYNC:
  ld hl,IDBASE
  ld de,JSBASE
  ld bc,25
  ldir
  ld a,1
  ld (JSYNC),a
  xor a
  ld (EDDIRTY),a
  ret

; Replay all already verified packets.
; JAFMODE 0 before, 1 after. No growth.

JREPLAY:
  ld a,(JREADY)
  or a
  jp z,JBAD
  xor a
  ld (JPREVOK),a
  ld hl,JINDEX
  call ZERO32
  ld hl,JREADPOS
  call ZERO32
  ld a,4
  ld (JREADPOS),a

.group:
  ld hl,JINDEX
  ld de,JCOUNT
  call CMP32
  jr z,.drain
  ld hl,JFCB0
  ld (JFILE),hl
  ld hl,JRNUM
  ld de,JREADPOS
  call COPY32
  call JREADP
  ld a,(JERR)
  or a
  ret nz
  ld hl,JREADPOS
  ld de,JRNUM
  call COPY32
  ld hl,JSRCFCB
  ld (JFILE),hl
  ld hl,JRNUM
  ld de,JPACK+4
  call COPY32
  ld a,(JNVALID)
  ld (JRECS),a
  ld a,(JAFMODE)
  or a
  ld hl,JBEFORE
  jr z,.buffer
  ld hl,JAFTER

.buffer:
  ld (JBUF),hl
  ld a,(JAFMODE)
  or a
  jr z,.whole
  ld a,(JSKIP)
  or a
  jr z,.whole
  call JSPARSE
  jr .written

.whole:
  call JWRITE

.written:
  ld a,(JERR)
  or a
  ret nz
  ld hl,JINDEX
  call INC32
  jp .group

.drain:
  ld hl,JSRCFCB
  ld (JFILE),hl
  jp JDRAIN

; Only forward live replay can omit
; identical before/after records.
; Rollback and cold repair keep all
; valid records in each checked group.

JSPARSE:
  ld a,(JRECS)
  ld (JLEFT),a
  ld hl,JBEFORE
  ld (JOLDPTR),hl

.record:
  ld hl,(JOLDPTR)
  ld de,(JBUF)
  ld b,128
  call IDCMP
  jr z,.skip
  ld a,1
  ld (JRECS),a
  call JWRITE
  ld a,(JERR)
  or a
  ret nz
  jr .next

.skip:
  ld hl,JRNUM
  call INC32
  ld hl,(JBUF)
  ld de,128
  add hl,de
  ld (JBUF),hl

.next:
  ld hl,(JOLDPTR)
  ld de,128
  add hl,de
  ld (JOLDPTR),hl
  ld hl,JLEFT
  dec (hl)
  jr nz,.record
  ret

JROLL:
  ld a,(JPOINT)
  or a
  jp nz,JUNSURE
  ld a,(JPHASE)
  cp 2
  jp nz,JUNSURE
  xor a
  ld (JERR),a
  ld (JPOINT),a
  ld a,6
  ld (JPHASE),a
  call IDSCAN
  ld a,(IDERR)
  or a
  jp nz,JUNSURE
  ld hl,IDCRC
  ld de,JHEAD+40
  call CMP32
  jr z,.restored
  xor a
  ld (JAFMODE),a
  call JREPLAY
  ld a,(JERR)
  or a
  jp nz,JUNSURE
  call IDSCAN
  ld a,(IDERR)
  or a
  jp nz,JUNSURE
  ld hl,IDCRC
  ld de,JHEAD+40
  call CMP32
  jp nz,JUNSURE

.restored:
  ld hl,IDREC
  ld de,JHEAD+28
  call CMP32
  jp nz,JUNSURE
  ld hl,IDLEN
  ld de,JHEAD+32
  call CMP32
  jp nz,JUNSURE
  ld a,2
  ld (JMKIND),a
  call JTERMIN
  ld a,(JPOINT)
  or a
  jp z,JUNSURE
  ld a,1
  ld (JOWN),a
  ld a,2
  ld (JTERM),a
  ld a,7
  ld (JPHASE),a
  xor a
  ld (JERR),a
  ret

; Terminal point requires a successful
; close/flush and checked readback. If
; first copy may have persisted but no
; barrier succeeds, never blindly undo.

JTERMIN:
  xor a
  ld (JPOINT),a
  call JBUILDM
  xor a
  ld (JCOPY),a

.copy:
  call JTERMONE
  ld a,(JERR)
  or a
  ret nz
  ld hl,JCOPY
  inc (hl)
  ld a,(hl)
  cp 2
  jr nz,.copy
  ret

; Write one selected receipt. Retirement
; Keep receipt 0 while repairing mate 1.

JTERMONE:
  call JSELECT
  ld hl,JRNUM
  ld de,JLASTREC
  call COPY32
  ld hl,JMARK
  ld (JBUF),hl
  call JPUT512
  ld a,(JERR)
  or a
  ret nz
  call JDRAIN
  ld a,(JERR)
  or a
  ret nz
  ld hl,JRNUM
  ld de,JLASTREC
  call COPY32
  ld hl,JMARK
  ld (JBUF),hl
  call JREAD512
  ld a,(JERR)
  or a
  ret nz
  call JMARKOK
  ld a,(JERR)
  or a
  ret nz
  ld a,1
  ld (JPOINT),a
  ret

JBUILDM:
  ld hl,JMARK
  call JZERO512
  ld a,(JMKIND)
  cp 1
  ld hl,JCMAGIC
  jr z,.magic
  ld hl,JAMAGIC

.magic:
  ld de,JMARK
  ld bc,4
  ldir
  ld hl,JMARK+4
  ld de,JHEAD+20
  call COPY32
  ld hl,JMARK+8
  ld de,JHEAD+24
  call COPY32
  ld hl,JMARK+12
  ld de,JHCRC
  call COPY32
  ld hl,JMARK+16
  ld de,JHEAD+52
  call COPY32
  ld a,(JMKIND)
  cp 1
  ld de,JHEAD+44
  jr z,.target
  ld de,JHEAD+40

.target:
  ld hl,JMARK+20
  call COPY32
  ld hl,JMARK+24
  ld de,JHEAD+28
  call COPY32
  ld ix,JMARK
  call JCRC508
  ld hl,JMCRC
  ld de,JTEMP
  call COPY32
  ret

JMARKOK:
  ld a,(JMKIND)
  cp 1
  ld de,JCMAGIC
  jr z,.magic
  ld de,JAMAGIC

.magic:
  ld hl,JMARK
  ld b,4
  call IDCMP
  jp nz,JBAD
  ld ix,JMARK
  call JCRC508
  ld hl,JMCRC
  ld de,JTEMP
  call CMP32
  jp nz,JBAD
  ld hl,JMARK+4
  ld de,JHEAD+20
  call CMP32
  jp nz,JBAD
  ld hl,JMARK+8
  ld de,JHEAD+24
  call CMP32
  jp nz,JBAD
  ld hl,JMARK+12
  ld de,JHCRC
  call CMP32
  jp nz,JBAD
  ld hl,JMARK+16
  ld de,JHEAD+52
  call CMP32
  jp nz,JBAD
  ld a,(JMKIND)
  cp 1
  ld de,JHEAD+44
  jr z,.target
  ld de,JHEAD+40

.target:
  ld hl,JMARK+20
  call CMP32
  jp nz,JBAD
  ld hl,JMARK+24
  ld de,JHEAD+28
  call CMP32
  jp nz,JBAD
  ret

; Retire only this live session's known
; completed/aborted journal pair. Full
; disk verification precedes deletion.

JRETIRE:
  xor a
  ld (JERR),a
  ld a,(JOWN)
  or a
  jp z,JBUSY
  ld a,(JPHASE)
  cp 4
  jp z,JUNSURE
  ld e,$FF
  ld c,32
  call BDOS
  ld hl,OVUSER
  cp (hl)
  jp nz,JCONFL
  ld a,(OVDFCB)
  ld hl,JFCB0
  cp (hl)
  jp nz,JCONFL
  ld hl,JFCB1
  cp (hl)
  jp nz,JCONFL
  ld hl,JFCB0
  call JCLEAR
  ld de,JFCB0
  ld c,15
  call BDOS
  inc a
  jp z,JUNSURE
  ld hl,JFCB1
  call JCLEAR
  ld de,JFCB1
  ld c,15
  call BDOS
  inc a
  jp z,JUNSURE
  ld hl,JFCB0
  ld (JFILE),hl
  ld hl,JRNUM
  call ZERO32
  ld hl,JHEAD
  ld (JBUF),hl
  call JREAD512
  ld a,(JERR)
  or a
  ret nz
  ld ix,JHEAD
  call JCRC508
  ld hl,JHCRC
  ld de,JTEMP
  call CMP32
  jp nz,JBAD
  ld hl,JTEMP
  ld de,JLASTCRC
  call CMP32
  jp nz,JBAD
  ld hl,JCOUNT
  ld de,JHEAD+48
  call COPY32
  ld hl,JPHYS
  ld de,JHEAD+28
  call COPY32
  ld a,(JTERM)
  ld (JMKIND),a
  xor a
  ld (JNEED),a
  ld a,2
  ld (JALLOW),a
  call JCHKPAIR
  xor a
  ld (JALLOW),a
  ld a,(JERR)
  or a
  ret nz
  ld a,(JNEED)
  or a
  jr z,.delete
  call JBUILDM
  ld a,1
  ld (JCOPY),a
  call JTERMONE
  ld a,(JERR)
  or a
  ret nz
  ld a,1
  ld (JALLOW),a
  call JCHKPAIR
  xor a
  ld (JALLOW),a
  ld a,(JERR)
  or a
  ret nz

.delete:
  call JWPUB
  ld a,(JERR)
  or a
  ret nz
  ld de,JFCB0
  ld c,19
  call BDOS
  inc a
  jp z,JIOERR
  ld de,JFCB1
  ld c,19
  call BDOS
  inc a
  jp z,JIOERR
  ld e,0
  ld c,48
  call BDOS
  or a
  jp nz,JIOERR
  xor a
  ld (JOWN),a
  ld (JPHASE),a
  ld (JPOINT),a
  ld (JDEGRADE),a
  ld hl,JSEQ
  call INC32
  ret

JCMAGIC:  DB    "TJC1"
JAMAGIC:  DB    "TJA1"
JOWN:     DB    0
JTERM:    DB    0
JPOINT:   DB    0
JMKIND:   DB    0
JDEGRADE: DB    0
JAFMODE:  DB    0
JREADPOS: DS    4
JPOPT:    DB    1
JSYNC:    DB    0
JSBASE:   DS    25
JSKIP:    DB    1
JLEFT:    DB    0
JOLDPTR:  DW    0
