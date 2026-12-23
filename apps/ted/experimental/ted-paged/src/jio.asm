; Native transaction primitives.
; Buffers are private diagnostic RAM.
; All file I/O goes through real BDOS.

JBEFORE   EQU   $6000
JAFTER    EQU   $6200
JPACK     EQU   $6400
JHEAD     EQU   $6600
JMARK     EQU   $6800
JHCRC     EQU   JHEAD+508
JPCRC     EQU   JPACK+508
JMCRC     EQU   JMARK+508

; Update memory CRC state HL from C
; bytes at IX. No final complement.

JUPDATE:
  push hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ex de,hl
  call CRCRUN
  pop iy
  ld (iy+0),l
  ld (iy+1),h
  ld (iy+2),e
  ld (iy+3),d
  ret

JINITCRC:
  ld b,4

.byte:
  ld (hl),$FF
  inc hl
  djnz .byte
  ret

JINVERT:
  ld b,4

.byte:
  ld a,(hl)
  cpl
  ld (hl),a
  inc hl
  djnz .byte
  ret

; CRC of 512 bytes at IX -> JTEMP.

JCRC512:
  ld a,4
  ld (JCLEFT),a
  ld hl,JTEMP
  call JINITCRC

.block:
  ld hl,JTEMP
  ld c,128
  call JUPDATE
  ld hl,JCLEFT
  dec (hl)
  jr nz,.block
  ld hl,JTEMP
  jp JINVERT

; CRC of 508-byte header at IX.

JCRC508:
  ld a,3
  ld (JCLEFT),a
  ld hl,JTEMP
  call JINITCRC

.block:
  ld hl,JTEMP
  ld c,128
  call JUPDATE
  ld hl,JCLEFT
  dec (hl)
  jr nz,.block
  ld hl,JTEMP
  ld c,124
  call JUPDATE
  ld hl,JTEMP
  jp JINVERT

JZERO512:
  ld (hl),0
  ld d,h
  ld e,l
  inc de
  ld bc,511
  ldir
  ret

; JFILE FCB pointer, JRNUM u32, JBUF
; address, JRECS count. JRNUM/JBUF
; advance only after successful calls.

JREAD:
  ld a,33
  jr JXFER

JWRITE:
  ld a,34

JXFER:
  ld (JFN),a

.record:
  ld hl,(JFILE)
  ld de,JRNUM
  call IXNUMBER
  ld de,(JBUF)
  ld c,26
  call BDOS
  ld de,(JFILE)
  ld a,(JFN)
  ld c,a
  call BDOS
  or a
  jp nz,JIOERR
  ld hl,JRNUM
  call INC32
  ld hl,(JBUF)
  ld de,128
  add hl,de
  ld (JBUF),hl
  ld hl,JRECS
  dec (hl)
  jr nz,.record
  ret

JREAD512:
  ld a,4
  ld (JRECS),a
  jp JREAD

JPUT512:
  ld a,4
  ld (JRECS),a
  jp JWRITE

JDRAIN:
  ld de,(JFILE)
  ld c,16
  call BDOS
  inc a
  jp z,JIOERR
  ld e,0
  ld c,48
  call BDOS
  or a
  jp nz,JIOERR
  ret

; Probe absence without conflating a
; 00FFh miss with xxFFh disk errors.

JABSENT:
  push hl
  call JCLEAR
  pop de
  ld c,15
  call BDOS
  inc a
  jp nz,JBUSY
  ld a,h
  or a
  jp nz,JIOERR
  ret

JCLEAR:
  ld de,12
  add hl,de
  ld (hl),0
  ld d,h
  ld e,l
  inc de
  ld bc,23
  ldir
  ret

JCREATE:
  ld de,(JFILE)
  ld c,22
  call BDOS
  inc a
  jp z,JIOERR
  jp JDRAIN

; Generic u32 left shift. B bits.

JSHIFT:
  ld (JSHIFTAT),hl

.bit:
  push bc
  ld hl,(JSHIFTAT)
  ld b,4
  or a

.byte:
  rl (hl)
  inc hl
  djnz .byte
  pop bc
  djnz .bit
  ret

JRANGE:
  ld a,1
  jr JFAIL

JIOERR:
  ld a,2
  jr JFAIL

JCONFL:
  ld a,3
  jr JFAIL

JBUSY:
  ld a,4
  jr JFAIL

JCLOSED:
  ld a,5
  jr JFAIL

JUNSURE:
  ld a,4
  ld (JRESULT),a
  ld (JPHASE),a
  ld a,6
  jr JFAIL

JBAD:
  ld a,7
  jr JFAIL

JRO:
  ld a,8

JFAIL:
  ld (JERR),a
  or a
  ret

JERR:     DB    0
JWORK:    DB    1
JCREATED: DB    0
JREADY:   DB    0
JNOOP:    DB    0
JCHANGED: DB    0
JDIRTY:   DB    0
JCLEFT:   DB    0
JRECS:    DB    0
JNVALID:  DB    0
JNLEFT:   DB    0
JFN:      DB    0
JCOPY:    DB    0
JPHASE:   DB    0
JRESULT:  DB    0
JNONCE:   DW    $9BDF,$1357
JSEQ:     DW    1,0
JRNUM:    DS    4
JSRCPOS:  DS    4
JSRCNEXT: DS    4
JPHYS:    DS    4
JLEN:     DS    4
JCOUNT:   DS    4
JINDEX:   DS    4
JAPOS:    DS    4
JRECI:    DS    4
JBYTE:    DS    4
JNEWCRC:  DS    4
JBODYCRC: DS    4
JTEMP:    DS    4
JEXPECT:  DS    4
JLASTCRC: DS    4
JLASTREC: DS    4
JFILE:    DW    0
JBUF:     DW    0
JFROM:    DW    0
JTO:      DW    0
JSHIFTAT: DW    0
JFCB0:    DB    1,"EDIT    JA0"
  DS 24
JFCB1:    DB    1,"EDIT    JA1"
  DS 24
JSRCFCB:  DS    36
