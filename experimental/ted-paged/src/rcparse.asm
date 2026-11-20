; Read-only cold journal inspection.
; Explicit caller pins transaction and
; source. Filenames confer no ownership.
; RCSEQ/RCNONCE plus source/work pins.
; RCACTION: 1 undo, 2 commit, 3 abort.
; Inspection never writes files.

RCHEAD    EQU   $6A00
RCCUR     EQU   $6C00

RCINSPEC:
  xor a
  ld (JERR),a
  ld (RCROOT),a
  ld (RCHAD),a
  ld (RCWIT),a
  ld (RCCERT),a
  ld (RCGOOD),a
  ld (RCBODIES),a
  ld (RCBADMRK),a
  ld (RCFLAGS),a
  ld (RCACTION),a
  ld (JCOPY),a
  ld hl,RCNONCE
  call NONZERO
  jp z,JCONFL
  ld a,(JWORK)
  dec a
  cp 16
  jp nc,JRANGE
  ld a,(JWORK)
  ld (JFCB0),a
  ld (JFCB1),a

.copy:
  call RCPARSE
  ld a,(JERR)
  or a
  ret nz
  ld hl,JCOPY
  inc (hl)
  ld a,(hl)
  cp 2
  jr nz,.copy
  ld a,(RCGOOD)
  or a
  jr nz,.journals
  ld a,(RCHAD)
  or a
  jp nz,JBAD
  jp JWCOLD

.journals:
  ld a,(RCFLAGS)
  cp 3
  jp z,JCONFL
  or a
  jr nz,.terminal
  ld a,(RCBODIES)
  cp 2
  jp nz,JUNSURE

.terminal:
  ld hl,RCHEAD
  ld de,JHEAD
  ld bc,512
  ldir
  call RCLOAD
  call RCSOURCE
  ld a,(JERR)
  or a
  ret nz
  ld a,(RCFLAGS)
  inc a
  ld (RCACTION),a
  ld a,(RCFLAGS)
  or a
  ret nz
  ld a,(RCBADMRK)
  or a
  ret z
  ld a,(RCMATCH)
  and 1
  ret nz
  ld a,(RCMATCH)
  and 2
  jp z,JUNSURE
  ld a,1
  ld (RCCERT),a
  ld a,2
  ld (RCACTION),a
  ret

; Missing/bad-checksum copy can be
; unavailable. Any real I/O error stops.
; Valid conflicting headers stop even
; if one body later proves damaged.

RCPARSE:
  call JSELECT
  ld hl,(JFILE)
  call JCLEAR
  ld de,(JFILE)
  ld c,15
  call BDOS
  inc a
  jr nz,.open
  ld a,h
  or a
  jp nz,JIOERR
  ret

.open:
  ld hl,RCHAD
  inc (hl)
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
  ret nz
  ld hl,JHEAD
  ld de,JHMAGIC
  ld b,4
  call IDCMP
  ret nz
  ld a,(JHEAD+4)
  cp 1
  jp nz,JBAD
  ld a,(JHEAD+5)
  cp 1
  jp nz,JBAD
  call RCPIN
  ld a,(JERR)
  or a
  ret nz
  ld a,(RCROOT)
  or a
  jr z,.root
  ld hl,JHEAD
  ld de,RCHEAD
  ld bc,512

.match:
  ld a,(de)
  cp (hl)
  jp nz,JCONFL
  inc hl
  inc de
  dec bc
  ld a,b
  or c
  jr nz,.match
  jr .body

.root:
  ld hl,JHEAD
  ld de,RCHEAD
  ld bc,512
  ldir
  ld a,1
  ld (RCROOT),a

.body:
  call RCLOAD
  ld a,(JERR)
  or a
  ret nz
  call RCTERMIN
  ld a,(JERR)
  or a
  ret nz
  ld hl,JRNUM
  call ZERO32
  ld a,4
  ld (JRNUM),a
  ld hl,JBODYCRC
  call JINITCRC
  ld hl,JINDEX
  call ZERO32
  xor a
  ld (JPREVOK),a

.packet:
  ld hl,JINDEX
  ld de,JCOUNT
  call CMP32
  jr z,.checksum
  call JREADP
  ld a,(JERR)
  cp 7
  jp z,RCBAD
  or a
  ret nz
  ld ix,JPACK
  call JACCBODY
  ld ix,JBEFORE
  call JACCBODY
  ld ix,JAFTER
  call JACCBODY
  ld hl,JINDEX
  call INC32
  jr .packet

.checksum:
  ld hl,JBODYCRC
  call JINVERT
  ld hl,JBODYCRC
  ld de,JHEAD+52
  call CMP32
  jp nz,RCBAD
  ld a,(JCOPY)
  ld (RCPICK),a
  ld a,1
  ld (RCGOOD),a
  ld hl,RCBODIES
  inc (hl)
  ret

; A receipt binds the header/body CRC,
; independent of that copy's payload.
; Another matching valid body may serve
; repair. Observe both receipts first.

RCTERMIN:
  ld hl,JRNUM
  ld de,JCOUNT
  call COPY32
  ld hl,JRNUM
  ld b,1
  call JSHIFT
  ld hl,JRNUM
  ld de,JCOUNT
  call ADD32
  ld hl,JRNUM
  ld b,2
  call JSHIFT
  ld hl,JRNUM
  ld de,RCOFFSET
  call ADD32
  ld hl,JLASTREC
  ld de,JRNUM
  call COPY32
  ld hl,JMARK
  ld (JBUF),hl
  call JREAD512
  ld a,(JERR)
  or a
  ret nz
  call RCSIZE
  ld a,(JERR)
  or a
  ret nz
  ld a,1
  ld (JMKIND),a
  call JMARKOK
  ld a,(JERR)
  or a
  jr z,.commit
  xor a
  ld (JERR),a
  ld a,2
  ld (JMKIND),a
  call JMARKOK
  ld a,(JERR)
  or a
  jr z,.abort
  xor a
  ld (JERR),a
  ld ix,JMARK
  call JCRC508
  ld hl,JMCRC
  ld de,JTEMP
  call CMP32
  jp z,JCONFL
  ld hl,JMARK
  ld bc,512
  ld d,0

.blank:
  ld a,(hl)
  or d
  ld d,a
  inc hl
  dec bc
  ld a,b
  or c
  jr nz,.blank
  ld a,d
  or a
  ret z
  ld a,1
  ld (RCBADMRK),a
  ret

.commit:
  ld a,(RCFLAGS)
  or 1
  ld (RCFLAGS),a
  ret

.abort:
  ld a,(RCFLAGS)
  or 2
  ld (RCFLAGS),a
  ret

RCBAD:
  xor a
  ld (JERR),a
  ret

; Verify expected source/context/token.

RCPIN:
  ld a,(JHEAD+6)
  ld hl,IDDRIVE
  cp (hl)
  jp nz,JCONFL
  ld hl,JHEAD+8
  ld de,IDNAME
  ld b,11
  call IDCMP
  jp nz,JCONFL
  ld e,$FF
  ld c,32
  call BDOS
  ld hl,JHEAD+7
  cp (hl)
  jp nz,JCONFL
  ld hl,JHEAD+20
  ld de,RCSEQ
  call CMP32
  jp nz,JCONFL
  ld hl,JHEAD+24
  ld de,RCNONCE
  call CMP32
  jp nz,JCONFL
  ld a,(JHEAD+68)
  ld hl,JWORK
  cp (hl)
  jp nz,JCONFL
  ret

RCLOAD:
  ld hl,JPHYS
  ld de,JHEAD+28
  call COPY32
  ld hl,JPHYS
  call NONZERO
  jp z,JBAD
  ld a,(JPHYS+3)
  or a
  jp nz,JBAD
  ld a,(JPHYS+2)
  cp 2
  jp nc,JBAD
  ld hl,JHEAD+32
  ld de,JHEAD+36
  call CMP32
  jp nz,JBAD
  ld hl,JTEMP
  ld de,JPHYS
  call COPY32
  ld hl,JTEMP
  ld b,7
  call JSHIFT
  ld hl,JHEAD+32
  ld de,JTEMP
  call CMP32
  jp c,JBAD
  ld hl,JCOUNT
  ld de,JHEAD+48
  call COPY32
  ld hl,JCOUNT
  call NONZERO
  jp z,JBAD
  ld hl,(JCOUNT+2)
  ld a,h
  or l
  jp nz,JBAD
  ld hl,(JCOUNT)
  ld de,32769
  or a
  sbc hl,de
  jp nc,JBAD
  ld hl,JHCRC
  ld de,JLASTCRC
  ex de,hl
  call COPY32
  ret

RCSIZE:
  ld hl,JENDREC
  ld de,JRNUM
  call COPY32
  ld de,(JFILE)
  ld c,35
  call BDOS
  ld a,h
  or a
  jp nz,JIOERR
  ld hl,JTEMP
  call ZERO32
  ld hl,(JFILE)
  ld de,33
  add hl,de
  ld de,JTEMP
  ld bc,3
  ldir
  ld hl,JENDREC
  ld de,JTEMP
  call CMP32
  jp nz,JBAD
  ret

RCSEQ:    DW    1,0
RCNONCE:  DW    $9BDF,$1357
RCROOT:   DB    0
RCGOOD:   DB    0
RCFLAGS:  DB    0
RCPICK:   DB    0
RCACTION: DB    0

RCBODIES: DB    0
RCBADMRK: DB    0

RCOFFSET: DW    4,0

RCHAD:    DB    0
RCWIT:    DB    0

RCCERT:   DB    0
