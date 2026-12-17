; TC's single copy, included by tc.asm
; after its notes, whose table these
; continue. F5 copies the active
; panel's one marked file, or its
; current file, to the other panel's
; volume under the same name. More
; than one mark is declined. Nothing
; is overwritten and the source is
; only read.
;
; After Enter on the confirmation TC
; checks both volumes, the user, the
; listed size, a writable destination
; and that neither NAME.EXT nor
; NAME.$$$ is there, hidden or not.
; It writes NAME.$$$, closes and
; flushes it, compares every record
; and both ends with the source, then
; renames it and flushes again. A
; failure leaves any NAME.$$$ named
; on row 2, and Split name says the
; rename stopped part way.

  DB "Many marksSame file "
  DB "Read-only Exists    "
  DB "Dir full  Disk full "
  DB "Write failBad copy  "
  DB "Split nameCopied    "

NMANY     EQU   14
NSAMEF    EQU   15
NRO       EQU   16
NEXIST    EQU   17
NDIRF     EQU   18
NFULL     EQU   19
NWRIT     EQU   20
NBAD      EQU   21
NSPLIT    EQU   22
NCOPY     EQU   23

; Records the buffer at WsEnd must
; hold: the copy's chunks and later
; the other panel's marked names.

NEED      EQU   (CAP+1)*11/128+1

; F5: ask, copy, then DMA 0080h, IX
; the active panel and the note.

copyKey:
  call panLd
  ld a,d
  or e
  ret z          ; no current file
  call one       ; (Src): the file
  ld a,NMANY
  jr nc,.note    ; batches: later
  call ask
  ld a,NCANC
  call nc,copy   ; A: its note
  push af
  ld de,DEFDMA
  ld c,26
  call dosCall
  call act
  pop af

.note:
  ld (Shown),a
  ret

; (Src): the only marked file or, with
; none marked, the cursor's. NC: more
; than one.

one:
  call panLd
  ld (Src),hl    ; the cursor's
  ld l,(ix+PMRK)
  ld h,(ix+PMRK+1)
  ld de,0        ; file number
  ld c,e         ; marks found

.byte:
  ld a,(hl)
  ld b,8

.bit:
  rra
  jr nc,.next
  inc c
  bit 1,c
  jr nz,.many    ; stop at two
  ld (Src),de    ; a marked file

.next:
  inc de
  djnz .bit
  inc hl
  ld a,d
  cp CAP/256
  jr nz,.byte    ; all 64 bytes
  scf            ; none or one
  ret

.many:
  or a           ; NC
  ret

; Show the file, both volumes and the
; choice. NC: Enter, CY: Escape.

ask:
  call clrScr
  ld hl,CpMsg
  ld de,Scr
  ld bc,4
  ldir           ; Copy
  inc de
  push de
  ld hl,(Src)
  call entAddr
  pop de
  call nameAt
  ld hl,CpMsg+4
  ld de,Scr+20
  call .vol      ; from
  push hl
  call other
  pop hl
  ld de,Scr+40
  call .vol      ; to
  call act
  ld hl,AskMsg+15
  ld de,Scr+60
  ld bc,17
  ldir           ; Enter yes  Esc no
  call lcdOut

.key:
  call getKey
  cp CR
  ret z          ; NC
  cp ESC
  jr nz,.key
  scf
  ret

; Four bytes from HL to DE, then IX's
; drive and label. HL moves on four.

.vol:
  ld bc,4
  ldir
  push hl
  ld a,SPACE
  push ix
  pop hl
  call volName
  pop hl
  ret

; Copy (Src) of the active panel to
; the other one. A: the note. From
; the make on, a failure closes what
; it can, names what is left and
; reads the other panel again.

copy:
  call user
  ld de,DEFDMA
  ld c,26
  call dosCall
  ld hl,(BDOS+1)
  ld de,WsEnd
  or a
  sbc hl,de      ; the room
  add hl,hl
  ld l,h
  ld h,0
  rl h           ; in records
  ld (Room),hl
  ld de,-NEED
  add hl,de
  ld a,NROOM
  ret nc         ; too little
  call other
  ld a,(ix+PDRV)
  ld (Dd),a
  call ident
  jp nz,.gone
  ld a,(Desc+13)
  rra            ; bit 0: read-only
  ld a,NRO
  ret c
  call softRO
  ld a,NRO
  ret c
  call act
  ld a,(ix+PDRV)
  ld (Sd),a
  call ident
  jr nz,.gone
  ld a,(Pan0+PIDX)
  ld hl,Pan1+PIDX
  cp (hl)
  ld a,NSAMEF
  ret z          ; one volume

; The file as listed: its name, then
; its size from the BDOS.

  ld hl,(Src)
  call entAddr
  push hl
  ld de,Nm
  ld bc,11
  ldir
  ld hl,Nm
  ld de,Tmp
  ld c,8
  ldir
  ex de,hl
  ld b,3
  ld a,'$'

.tmp:
  ld (hl),a      ; NAME.$$$
  inc hl
  djnz .tmp

; A file already named NAME.$$$
; needs a different scratch name.

  ld hl,Nm+8
  ld de,Tmp+8
  ld b,3
  call same
  jr nz,.open
  ld a,'0'
  ld (Tmp+10),a  ; NAME.$$0

.open:
  call srcOpen
  pop hl
  ret c          ; A: its note
  ld bc,11
  add hl,bc      ; the listed end
  push hl
  call count
  pop hl
  jr c,srcErr
  ld de,Fcb+33
  ld b,3
  call same
  jr nz,.gone    ; another size
  ld hl,(Fcb+33)
  ld (Recs),hl

; Neither name on the destination, in
; any extent, SYS or not.

  ld hl,Nm
  call seek
  jr c,dstErr
  ld a,NEXIST
  ret nz
  ld hl,Tmp
  call seek
  jr c,dstErr
  ld a,NEXIST
  ret nz
  jr make

.gone:
  ld a,NGONE
  ret

; Open the source again. CY: A a note.

srcOpen:
  ld a,(Sd)
  ld hl,Nm
  call open
  ret nc
  ld a,NGONE
  ret z          ; no such file

srcErr:
  ld a,(Sd)
  call reset     ; log in again next
  ld a,NREAD
  scf
  ret

dstErr:
  ld a,(Dd)
  call reset
  ld a,NREAD
  ret

; NAME.$$$ made, then written in
; chunks read from the source.

make:
  ld hl,Tmp
  call dstFcb
  ld c,22
  call dstDo
  inc a
  jr nz,.made
  or h           ; H: a disk error
  ld a,NDIRF
  jp z,cpFail    ; no free entry
  ld a,NWRIT
  jp cpFail

.made:
  ld hl,(Recs)
  ld (Todo),hl

.chunk:
  call take
  jr z,.seal     ; all written
  push bc
  ld e,20
  call io        ; from the source
  pop bc
  jr c,.rd
  ld e,21
  call io        ; to NAME.$$$
  jr nc,.chunk
  cp 3
  jr nc,.wr      ; FFh: a disk error
  add a,NDIRF-1  ; 1 or 2: full
  jr .shut

.rd:
  call rdNote

.shut:
  push af
  call seal      ; what it can
  pop af
  jp cpFail

.wr:
  ld a,NWRIT
  jr .shut

.seal:
  call seal
  ld a,NWRIT
  jp c,cpFail

; Both files from the start: each
; record of NAME.$$$ against the
; source, then both at their ends.

  call srcOpen
  jp c,cpFail
  ld hl,Tmp
  call dstFcb
  ld c,15
  call dstDo
  inc a
  ld a,NBAD
  jp z,cpFail
  ld hl,(Recs)
  ld (Todo),hl

.part:
  call take
  jr z,.ends
  push bc
  ld e,20
  call io        ; source records
  pop bc
  call c,rdNote
  jr c,cpFail
  ld hl,WsEnd

.cmp:
  push bc
  push hl
  call next      ; NAME.$$$'s record
  pop hl
  or a
  ld a,NBAD
  jr nz,.bad
  ld de,DEFDMA
  ld b,128
  call same      ; HL moves on 128
  jr nz,.bad
  pop bc
  dec bc
  ld a,b
  or c
  jr nz,.cmp
  jr .part

.bad:
  pop bc
  jr cpFail

.ends:
  ld de,Fcb
  ld c,20
  call dosCall   ; DMA still 0080h
  dec a
  ld a,NGONE
  jr nz,cpFail   ; the source grew
  call next
  dec a
  ld a,NBAD
  jr nz,cpFail   ; no end of file

; NAME.$$$ becomes NAME.EXT, then
; neither may be left as it was.

  ld hl,Tmp
  call dstFcb
  ld hl,Nm
  ld de,Dst+17
  ld bc,11
  ldir
  ld c,23
  call dstDo
  inc a
  ld a,NWRIT
  jr z,cpFail
  call flush
  ld a,NWRIT
  jr c,cpFail
  ld hl,Tmp
  call seek
  ld a,NWRIT
  jr c,cpFail
  jr nz,cpFail   ; NAME.$$$ is left
  ld hl,Nm
  call seek
  ld a,NWRIT
  jr c,cpFail
  jr z,cpFail
  ld hl,(Src)
  call markAt
  cpl
  and (hl)
  ld (hl),a      ; done: unmarked
  ld a,NCOPY
  jr keep

; Name what is left: NAME.$$$ on row
; 2, Split name for any NAME.EXT. A
; failed search shows Check.

cpFail:
  push af
  ld hl,Tmp
  call seek      ; CY failed, NZ found
  ld a,(Dd)
  jr c,.unk
  jr nz,.found
  ld a,$FF       ; nothing left
  jr .found

.unk:
  or $80         ; Check, not Left

.found:
  inc a          ; the drive + 1
  ld (Left),a
  ld hl,Nm
  call seek
  pop bc
  ld a,b
  jr c,keep
  jr z,keep
  ld a,NSPLIT

; Note A, after the other panel is
; read again with its marks and
; cursor found by name. Unread or
; failed, it reads when shown.

keep:
  push af
  ld de,DEFDMA
  ld c,26
  call dosCall
  call other
  call .names
  pop af
  ret

.names:
  ld a,(ix+PSCN)
  dec a
  ret nz         ; not read
  call panLd
  or a
  sbc hl,bc
  ld (Off),hl    ; the cursor's row
  add hl,bc
  call entAddr
  ld de,WsEnd
  ld bc,11
  ldir           ; the cursor's name
  ld (NmEnd),de
  ld hl,0

.save:
  ld e,(ix+PCNT)
  ld d,(ix+PCNT+1)
  or a
  sbc hl,de
  add hl,de
  jr nc,.scan    ; every file seen
  push hl
  call markAt
  and (hl)
  pop hl
  push hl
  call nz,.put   ; a marked name
  pop hl
  inc hl
  jr .save

.put:
  call entAddr
  ld de,(NmEnd)
  ld bc,11
  ldir
  ld (NmEnd),de
  ret

.scan:
  call scan
  ld a,(ix+PSCN)
  dec a
  ret nz         ; failed: no files
  ld hl,WsEnd+11

.mark:
  ld de,(NmEnd)
  or a
  sbc hl,de
  add hl,de
  jr nc,.cur     ; every name
  push hl
  ex de,hl
  call look
  jr c,.gone
  call markAt
  or (hl)
  ld (hl),a      ; marked again

.gone:
  pop hl
  ld de,11
  add hl,de
  jr .mark

.cur:
  ld de,WsEnd
  call look
  ret c          ; gone: the first
  push hl
  ld de,(Off)
  or a
  sbc hl,de
  jr nc,.top
  ld hl,0

.top:
  ld b,h
  ld c,l         ; the same row
  pop hl
  jp panFix

; HL: the file IX lists named by the
; 11 bytes at DE, through the chains
; scan left. CY: none.

look:
  push de
  ld b,11
  xor a

.hash:
  ld c,a
  add a,a
  add a,a
  add a,c        ; times 5, as addEnt
  ld c,a
  ld a,(de)
  add a,c
  inc de
  djnz .hash
  and $7F
  ld l,a
  ld h,0
  add hl,hl
  ld de,Heads
  add hl,de

.walk:
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; file number + 1
  or h
  scf
  jr z,.none
  dec hl
  push hl
  call entAddr
  pop bc         ; BC: the file
  pop de
  push de
  push bc
  ld b,11

.cmp:
  ld a,(de)
  cp (hl)
  jr nz,.diff
  inc hl
  inc de
  djnz .cmp
  pop hl         ; NC, the file
  pop de
  ret

.diff:
  pop hl
  add hl,hl
  ld de,Links
  add hl,de      ; its next link
  jr .walk

.none:
  pop de
  ret

; BC: up to (Room) of (Todo) records,
; taken from it. Z: none.

take:
  ld hl,(Todo)
  ld bc,(Room)
  or a
  sbc hl,bc
  jr nc,.part
  add hl,bc      ; the rest
  ld b,h
  ld c,l
  ld hl,0

.part:
  ld (Todo),hl
  ld a,b
  or c
  ret

; Function E, 20 reading the source or
; 21 writing NAME.$$$, for BC records
; from WsEnd. CY: A its result.

io:
  ld hl,WsEnd

.rec:
  push bc
  push de
  push hl
  ex de,hl
  ld c,26
  call dosCall   ; DMA at the record
  pop hl
  pop de
  push de
  push hl
  ld c,e
  ld a,e
  ld de,Fcb
  cp 20
  jr z,.do
  ld de,Dst

.do:
  call dosCall
  pop hl
  pop de
  pop bc
  or a
  jr nz,.err
  push de
  ld de,128
  add hl,de
  pop de
  dec bc
  ld a,b
  or c
  jr nz,.rec
  ret            ; NC from or

.err:
  scf
  ret

; Source read result A: 1 the end
; early, else a disk error. Keeps CY.

rdNote:
  dec a
  ld a,NGONE
  scf
  ret z
  jp srcErr

; NAME.$$$'s next record to 0080h. A:
; its result.

next:
  ld de,DEFDMA
  ld c,26
  call dosCall
  ld c,20

; Function C on Dst.

dstDo:
  ld de,Dst
  jp dosCall

; Close NAME.$$$, then flush. CY: one
; failed.

seal:
  ld c,16
  call dstDo
  inc a
  scf
  ret z          ; FFh

flush:
  ld e,0
  ld c,48
  call dosCall
  add a,1        ; CY: FFh
  ret

; Search the other drive for name HL,
; any extent. CY: a disk error, NC
; and Z: none, NZ: found.

seek:
  call dstFcb
  ld a,'?'
  ld (Dst+12),a
  ld c,17
  call dstDo
  inc a
  jr z,.ff
  or 1           ; NZ, NC
  ret

.ff:
  or h           ; H: a disk error
  ret z
  scf
  ret

; Dst on the other drive with name HL
; and the rest zero.

dstFcb:
  ld de,Dst
  ld a,(Dd)
  inc a
  ld (de),a
  inc de
  ld bc,11
  ldir
  ex de,hl
  ld b,24
  jp zero

; CY for software write protection.
; Keep the entry mask too. BDOS 37
; clears a bit on a failed scan.

softRO:
  ld c,29
  call dosCall
  ld hl,InitRO
  or (hl)
  ld b,(ix+PDRV)
  inc b

.bit:
  rrca
  djnz .bit
  ret

; Z when IX's volume is still there.

ident:
  ld e,(ix+PIDX)
  push ix
  pop hl
  ld bc,PID
  add hl,bc
  ld a,(ix+PDRV)
  jp known

; IX: the inactive panel's record.

other:
  ld ix,Pan1
  ld a,(Active)
  or a
  ret z
  ld ix,Pan0
  ret

; Row 2 names a copy's leftover: Left
; when the search found NAME.$$$,
; Check when it failed.

remains:
  ld a,(Left)
  or a
  ret z
  ld hl,Scr+40
  ld b,20
  call fill
  ld hl,LeftMsg
  rla
  jr nc,.msg
  ld hl,LeftMsg+5

.msg:
  ld de,Scr+40
  ld bc,5
  ldir
  inc de
  ld a,(Left)
  and $7F
  add a,'A'-1
  ld (de),a
  inc de
  ld a,':'
  ld (de),a
  inc de
  ld hl,Tmp
  jp nameAt

CpMsg:    DB    "Copyfromto  "
LeftMsg:  DB    "Left Check"

