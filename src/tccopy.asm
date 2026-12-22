; TC's verified copy of one file,
; included by tc.asm after its notes,
; whose table these continue. C and
; M copy each file of a batch here,
; to the other panel's volume under
; the same name. A name typed for it
; is used instead, for one file.
; Nothing is overwritten and the
; source is only read.
;
; TC checks both volumes, the user,
; the listed size, a name without ?,
; a writable destination and that
; neither NAME.EXT nor NAME.$$$ is
; there, hidden or not. A move also
; needs a writable source volume and
; file. TC writes NAME.$$$, closes and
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
  DB "Saved     Moved     "
  DB "Deleted   Renamed   "
  DB "Bad name  Too big   "
  DB "Panel full"

NMANY     EQU   11
NSAMEF    EQU   12
NRO       EQU   13
NEXIST    EQU   14
NSKIP     EQU   $7F        ; never shown
NDIRF     EQU   15
NFULL     EQU   16
NWRIT     EQU   17
NBAD      EQU   18
NSPLIT    EQU   19
NCOPY     EQU   20
NMOVED    EQU   22
NDELD     EQU   23
NRENAM    EQU   24
NBADN     EQU   25
NBIG      EQU   26

; Records the buffer at WsEnd must
; hold: the copy's chunks and later
; the other panel's marked names.

NEED      EQU   (CAP+1)*11/128+1

; Show the operation, its file or
; count and its volumes. NC: Enter,
; CY: Escape. Delete asks for Y, and
; takes N or Escape as no.

ask:
  call verb
  call what
  ld hl,CpMsg
  ld a,(Op)
  cp 2
  jr c,.from
  ld hl,CpMsg+8  ; on

.from:
  ld de,Scr+20
  call volTag    ; from, or on
  ld a,(Op)
  cp 2
  jr c,.dest

; Delete has a free row. Show both
; the count and the first target.

  ld hl,(Total)
  dec hl
  ld a,h
  or l
  ld hl,DelOneTx
  ld de,Scr+40
  ld bc,6
  jr nz,.first
  ldir           ; one file
  jr .yes

.first:
  ld hl,FirstTx
  ldir
  push de
  ld hl,(Src)
  call entAddr
  pop de
  call nameAt
  jr .yes

.dest:
  push hl
  call other
  pop hl
  ld de,Scr+40
  call volTag    ; to
  call act
  call lcdOut    ; shown while it runs
  or a
  ret

.yes:
  call ynRow

; Y is yes. N and Escape are no: CY
; with the key in A.

yesNo:
  call getKey
  call upper
  cp 'Y'
  ret z          ; NC
  cp ESC
  jr z,.no
  cp 'N'
  jr nz,yesNo

.no:
  scf
  ret

; Clear Scr but for the operation's
; verb. DE: the cell for its file.

verb:
  call clrScr
  ld a,(Op)
  ld l,a
  add a,a
  add a,l
  add a,a        ; six bytes each
  ld l,a
  ld h,0
  ld bc,Verbs
  add hl,bc
  ld de,Scr
  ld b,6
  call copyNs
  inc de
  ret

; Y yes  N no on the bottom row, shown.

ynRow:
  ld hl,DelAsk
  ld de,Scr+60
  ld bc,17
  ldir
  jp lcdOut

; DNm is on the other panel's volume:
; ask before replacing it. NC for Y.
; CY: A is NSKIP for N, which keeps the
; file and goes on, NCANC for Escape.

askRep:
  call clrScr
  ld hl,AskMsg
  ld de,Scr
  ld bc,8
  ldir           ; Replace
  ld hl,DNm
  call nameAt
  call other
  ld hl,CpMsg+8  ; on
  ld de,Scr+20
  call volTag
  call act
  call ynRow
  call yesNo
  ret nc
  cp ESC
  ld a,NCANC
  jr z,.stop
  ld a,NSKIP

.stop:
  scf
  ret

; Four bytes from HL to DE, then IX's
; drive and label. HL moves on four.

volTag:
  ld bc,4
  ldir
  push hl
  ld a,SPACE
  push ix
  pop hl
  call volName
  pop hl
  ret

; At DE the name of (Src) or, for more
; than one, the count and files.

what:
  ld hl,(Total)
  dec hl
  ld a,h
  or l
  jr nz,.many
  push de
  ld hl,(Src)
  call entAddr
  pop de
  jp nameAt

.many:
  ex de,hl       ; HL: the first cell
  ld de,(Total)
  ld (NumV),de
  xor a
  ld (NumV+2),a
  inc hl         ; one digit
  ld a,d
  or a
  jr nz,.three   ; 256 or more
  ld a,e
  cp 10
  jr c,.put
  inc hl
  cp 100
  jr c,.put
  dec hl

.three:
  inc hl
  inc hl

.put:
  push hl
  call putNum
  pop de
  ld hl,Files
  ld bc,6
  ldir
  ret

; Copy (Src) of the active panel to
; the other one. A: the note. From
; the make on, a failure closes what
; it can, names what is left and
; reads the other panel again.

copy:
  call user      ; and the DMA
  call roomy
  ret c          ; too little
  call other
  ld a,(ix+PDRV)
  ld (Dd),a
  call ident
  jp nz,.gone
  call wrOK
  ret c          ; read-only
  call act
  ld a,(ix+PDRV)
  ld (Sd),a
  call ident
  jp nz,.gone
  ld a,(Op)
  or a
  jr z,.vol      ; a copy only reads
  call wrOK
  ret c          ; the source's too

.vol:
  call oneVol
  jr nz,.src     ; two volumes
  ld a,(Op)
  or a
  ld a,NSAMEF
  ret nz         ; a move: F2 renames

; The file as listed: its name, then
; its size from the BDOS. On one
; volume, or for a chord, DNm is set.

.src:
  push af        ; Z: one volume
  call srcNm     ; HL: its end record
  pop af
  push hl
  jr z,.alt
  ld a,(Keys)
  and 3
  jr nz,.alt     ; a name typed
  ld hl,Nm
  ld de,DNm
  ld c,11
  ldir           ; the same name

.alt:
  ld hl,Tmp
  ld de,Dollar
  ld bc,DNm
  call altOf     ; NAME.$$$ or $$0
  call wild
  call nc,srcOpen
  pop hl
  ret c          ; A: its note
  ld a,(Op)
  or a
  jr z,.size
  call roFile
  ret c

.size:
  call sizeAt
  ret c          ; A: its note

; Neither name on the destination, in
; any extent, SYS or not.

  xor a
  ld (Repl),a
  ld hl,DNm
  call absent
  jr nc,.tmp
  cp NEXIST
  scf
  ret nz         ; a failed search
  call oneVol
  ld a,NEXIST
  ret z          ; no Replace on one
  ld a,b
  dec a
  rrca
  rrca
  rrca           ; 32 bytes an entry
  add a,LOW(DEFDMA+9)
  ld l,a
  ld h,0
  ld a,(hl)
  rla            ; T1: a read-only file
  ld a,NRO
  ret c
  call askRep
  ret c          ; N or Escape
  ld a,1
  ld (Repl),a    ; Y: after the copy
  call ask       ; the operation again

; Both volumes may have changed while
; the question waited.

  call other
  call ident
  push af
  call act
  pop af
  jr nz,.gone
  call ident
  jr nz,.gone

.tmp:
  ld hl,Tmp
  call absent
  ret c
  jr tryMk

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

; Make the copy. From here the other
; panel is read again.

tryMk:
  ld a,1
  ld (Touch),a
  call make
  jr nc,keep

; Name what is left: NAME.$$$ on row
; 2, Split name for any NAME.EXT. A
; failed search shows Check. On one
; volume NAME.$$$ goes first unless
; the rename began.

cpFail:
  push af
  call oneVol
  call z,drop
  xor a          ; Left, Tmp
  ld de,Left
  call leftOf
  ld a,(Repl)
  dec a
  jr z,kept1     ; its old file whole
  ld hl,DNm
  call seek
  jr c,kept1
  jr z,kept1
  pop af
  ld a,NSPLIT

; Note A, the DMA at 0080h again.

keep:
  push af

kept1:
  call dmaDef
  pop af
  ret

; NAME.$$$ made, then written in
; chunks read from the source. A: the
; copy's note. CY: it failed.

make:
  call mkTmp
  ret c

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
  call wrNote
  jr .shut

.rd:
  call rdNote

.shut:
  push af
  call seal      ; what it can
  pop af         ; CY
  ret

.seal:
  call seal
  ld a,NWRIT
  ret c

; Both files from the start: each
; record of NAME.$$$ against the
; source, then both at their ends.

  call srcOpen
  ret c
  call tmpOpn
  ret c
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
  ret c
  ld hl,WsEnd

.cmp:
  push bc
  push hl
  call next      ; NAME.$$$'s record
  pop hl
  or a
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
  ld a,NBAD      ; A: a byte or result
  scf
  ret

.ends:
  ld de,Fcb
  ld c,20
  call dosCall   ; DMA still 0080h
  dec a
  ld a,NGONE
  scf
  ret nz         ; the source grew
  call next
  dec a
  ld a,NBAD
  scf
  ret nz         ; no end of file

; A replaced file goes now that its
; copy is whole.

  ld a,(Repl)
  or a
  jr z,.name
  inc a
  ld (Repl),a    ; 2: its delete began
  ld hl,DNm
  call noFile
  jr nc,.name    ; or gone already
  cp 3
  ld a,NWRIT
  scf
  ret nz

; Read-only after all: the old file
; stays and the copy goes.

  ld a,1
  ld (Repl),a
  ld hl,Tmp
  call dstDel
  ld a,NWRIT
  ret c
  call flush
  ld a,NRO
  or a           ; NC: nothing left
  ret

; NAME.$$$ becomes NAME.EXT, then
; neither may be left as it was.

.name:
  ld hl,Tmp
  ld de,DNm
  call swap
  ld a,NWRIT
  ret c
  ld a,NCOPY
  ret            ; NC

; Read IX's panel again, its marks and
; cursor found by name through WsEnd.
; A cursor whose name went goes to the
; first file, or with (Place) set keeps
; its place or the last file. Unread or
; failed, a panel reads when shown.

renew:
  ld a,(ix+PSCN)
  dec a
  ret nz         ; not read
  call panLd
  ld (OldC),hl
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
  jr nc,.at      ; found by name
  ld a,(Place)
  or a
  ret z          ; the first
  ld e,(ix+PCNT)
  ld d,(ix+PCNT+1)
  ld a,d
  or e
  ret z          ; no files
  ld hl,(OldC)
  or a
  sbc hl,de
  add hl,de
  jr c,.at       ; its place
  ex de,hl
  dec hl         ; the last

.at:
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
  call dmaSet    ; DMA at the record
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
  call dmaDef
  ld c,20

; Function C on Dst.

dstDo:
  ld de,Dst
  jp dosCall

; Delete the file named at HL on Dd.

dstDel:
  call dstFcb
  ld c,19
  jr dirDo

; Rename the name in Dst to HL's.

renTo:
  ld de,Dst+17
  ld bc,11
  ldir
  ld c,23

; Function C on Dst, a delete or a
; rename. CY: A the BDOS's error, 0
; for no such file and 3 a read-only
; file. Either of those, or any other,
; after flushing what was written.
; Any other may have stopped a login
; part way, so the drive is reset to
; log in again.

dirDo:
  call dstDo
  add a,1        ; CY: FFh
  ret nc         ; done
  ld a,h         ; H: the error
  or a
  scf
  ret z          ; no such file
  push af
  call flush     ; entries changed
  pop af
  cp 3
  scf
  ret z          ; a read-only file
  push af
  call dstErr
  pop af         ; CY kept
  ret

; Open the source again, not a file
; marked read-only. CY: A a note.

srcRW:
  call srcOpen
  ret c

; CY and A NRO: the open file is
; read-only.

roFile:
  ld a,(Fcb+9)
  rla            ; its T1
  ld a,NRO
  ret

; (Src)'s name to Nm. HL: its entry's
; end record.

srcNm:
  ld hl,(Src)
  call entAddr
  ld de,Nm
  ld bc,11
  ldir
  ret

; Delete the file named at HL on Dd if
; it is there. CY: A dirDo's error.

noFile:
  call dstDel
  ret nc
  or a
  ret z          ; NC: no such file
  scf
  ret

; Function C on Dd for name HL alone:
; open, make. CY: FFh.

nameDo:
  push bc
  call dstFcb
  pop bc
  call dstDo
  add a,1
  ret

; Open NAME.$$$. CY: A NBAD.

tmpOpn:
  ld hl,Tmp
  ld c,15
  call nameDo
  ld a,NBAD
  ret

; The note for write result A: 1 or 2
; full, 3 and up a disk error. CY.

wrNote:
  cp 3
  jr c,.full
  ld a,3

.full:
  add a,NDIRF-1  ; NDIRF NFULL NWRIT
  scf
  ret

; The open source's records to (Recs).
; CY: A a note when they cannot be
; read, differ from the listed end at
; HL or pass a 16-bit count.

sizeAt:
  push hl
  call count
  ld (Recs),hl
  pop hl
  jp c,srcErr
  ld de,Fcb+33
  ld b,3
  call same
  ld a,NGONE
  scf
  ret nz         ; another size

; CY and A NBIG when the open file has
; 65,536 records or more, past the
; 16-bit counts kept here.

big:
  ld a,(Fcb+35)
  add a,$FF      ; CY: not zero
  ld a,NBIG
  ret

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

; Search drive Dd for name HL, any
; extent, with the DMA at 0080h. CY: a
; disk error, A NREAD and the drive
; reset. NC and Z: none, NZ: found,
; B its entry at 0080h, 1 to 4.

seek:
  push hl
  call dmaDef    ; entries at 0080h
  pop hl
  call dstFcb
  ld a,'?'
  ld (Dst+12),a
  ld c,17
  call dstDo
  inc a
  jr z,.ff
  ld b,a
  or 1           ; NZ, NC
  ret

.ff:
  or h           ; H: a disk error
  ret z
  call dstErr    ; log in again next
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
  ld a,(ix+PDRV)

; The same for drive A.

softA:
  push af
  ld c,29
  call dosCall
  ld hl,InitRO
  or (hl)
  pop bc         ; B: the drive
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

; Rows 2 and 1 name what Left and
; Left1 say is left, and a batch's
; count ends row 3. Each holds the
; drive + 1 in bits 0 to 4 and its
; label in bits 5 and 6: Left and New
; name Tmp, Kept and Old Nm. Bit 7:
; Check, its search failed.

remains:
  ld a,(Bat)
  or a
  call nz,tally1
  ld a,(Left1)
  ld de,Scr+20
  call .slot
  ld a,(Left)
  ld de,Scr+40

.slot:
  or a
  ret z          ; nothing
  ld c,a
  ld h,d
  ld l,e
  ld b,20
  push de
  call fill
  pop de
  ld hl,LeftMsg+20
  ld a,c
  rla
  jr c,.msg      ; Check
  ld a,c
  and $60
  rrca
  rrca
  rrca
  ld l,a
  rrca
  rrca
  add a,l        ; five bytes each
  ld l,a
  ld h,0
  push bc
  ld bc,LeftMsg
  add hl,bc
  pop bc

.msg:
  push bc
  ld bc,5
  ldir
  pop bc
  inc de
  ld a,c
  and $1F
  add a,'A'-1
  ld (de),a
  inc de
  ld a,':'
  ld (de),a
  inc de
  ld hl,Tmp
  bit 5,c
  jr z,.nm
  ld hl,Nm

.nm:
  jp nameAt

; (Did)/(Total) at row 3's end.

tally1:
  ld hl,(Total)
  ld (NumV),hl
  xor a
  ld (NumV+2),a
  ld hl,Scr+80
  call putNum
  dec hl
  ld (hl),'/'
  push hl
  ld hl,(Did)
  ld (NumV),hl
  pop hl
  jp putNum

; Slot DE names what a search on Dd
; finds for label A: Tmp for Left and
; New, Nm for Kept and Old. NZ: found,
; or Check when the search failed.

leftOf:
  push de
  push af
  ld hl,Tmp
  bit 5,a
  jr z,.seek
  ld hl,Nm

.seek:
  call seek      ; CY failed, NZ found
  pop bc         ; B: the label
  pop de
  jr c,.chk
  ld a,0
  jr z,.put      ; not there
  jr .drv

.chk:
  set 7,b

.drv:
  ld a,(Dd)
  inc a
  or b

.put:
  ld (de),a
  or a
  ret

CpMsg:    DB    "fromto  on  "
DelAsk:   DB    "Y yes  N no      "
DelOneTx: DB    "1 file"
FirstTx:  DB    "First "
LeftMsg:  DB    "Left Kept New  Old  "
  DB "Check"
Verbs:    DB    "Copy  Move  Delete"
Files:    DB    " files"

