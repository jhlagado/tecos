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

  DB "Many mark",'s'+80h
  DB "Same fil",'e'+80h
  DB "Read-onl",'y'+80h
  DB "Exist",'s'+80h
  DB "Dir ful",'l'+80h
  DB "Disk ful",'l'+80h
  DB "Write fai",'l'+80h
  DB "Bad cop",'y'+80h
  DB "Split nam",'e'+80h
  DB "Save",'d'+80h
  DB "Copie",'d'+80h
  DB "Move",'d'+80h
  DB "Delete",'d'+80h
  DB "Rename",'d'+80h
  DB "Bad nam",'e'+80h
  DB "Too bi",'g'+80h
  DB "Panel ful",'l'+80h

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
NCOPY     EQU   21         ; plus Op
NMOVED    EQU   22
NDELD     EQU   23
NRENAM    EQU   24
NBADN     EQU   25
NBIG      EQU   26

; Records the buffer at WsEnd must
; hold: the copy's chunks and later
; the other panel's marked names.

NEED      EQU   (CAP+1)*11/128+1

; A copy or a move starts at once, NC.
; Delete asks first: its file or count
; and the first one, and its volume.

ask:
  ld a,(Op)
  xor 2
  ret nz         ; not a delete
  call verb
  call what
  call one
  ld de,Scr+40
  ld hl,DelOneTx
  jr z,.count    ; one file
  ld hl,FirstTx

.count:
  push af
  call text
  pop af
  call nz,srcAt

; Row 1 names IX's volume and row 3 the
; keys. IX: the active panel after.
; Y is yes. N and Escape are no: CY
; with the key in A. A is Y but for a
; delete, and sets (All).

yesNo:
  ld de,Scr+20
  call volTag
  call act
  ld hl,DelAsk
  ld de,Scr+60
  call text

.key:
  call shwKey
  call upper
  cp 'Y'
  ret z          ; NC
  cp 'A'
  jr nz,.not
  ld a,(Op)
  sub 2
  jr z,.key      ; not for a delete
  ld (All),a
  or a           ; NC
  ret

.not:
  cp ESC
  jr z,.no
  cp 'N'
  jr nz,.key

.no:
  scf
  ret

; Clear Scr but for the operation's
; verb. DE: the cell for its file.

verb:
  call clrScr
  ld a,(Op)
  ld hl,Verbs
  call textA
  inc de
  ret

; DNm is on the other panel's volume:
; ask before replacing it, or not after
; an A. NC for Y or A. CY: A is NSKIP
; for N, which keeps the file and goes
; on, NCANC for Escape. Keys typed
; before the question are dropped.

askRep:
  ld a,(All)
  or a
  ret nz         ; NC
  ld hl,ReplTx
  call title     ; Replace
  ld hl,DNm
  call nameAt
  ld de,Scr+71   ; after N no
  ld hl,AllTx
  call text

.drop:
  call poll
  jr nz,.drop
  call other
  call yesNo     ; IX active again
  ret nc
  cp ESC
  ld a,NCANC
  jr z,.stop
  ld a,NSKIP

.stop:
  scf
  ret

; At DE "on", then IX's drive and
; label.

volTag:
  ld hl,OnTx
  call text
  ld a,SPACE
  push ix
  pop hl
  jp volName

; At DE the name of (Src) or, for more
; than one, the count and files.

what:
  call one
  jp z,srcAt
  ld hl,(Total)
  call numL
  ld hl,Files
  jp text

; HL in decimal at DE, left past it.

numL:
  push de
  ld de,NumTx+5
  ld c,0
  call putNum
  ld hl,NumTx+4
  set 7,(hl)     ; its last digit
  ex de,hl
  pop de
  jp text

; Z when (Total) is one file.

one:
  ld hl,(Total)
  dec hl
  ld a,h
  or l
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
  call mods
  jr nz,.alt     ; a name typed
  ld hl,Nm
  ld de,DNm
  rst name11    ; the same name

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
  call draw      ; the panels again
  call step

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
  call absTmp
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
  push af
  call seal      ; what it can
  pop af         ; CY
  ret

; The source may be on that drive too:
; its reset comes after the close.

.rd:
  push af
  call seal
  pop af
  jp rdNote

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
  call sameRec   ; HL moves on 128
  jr nz,.bad
  pop bc
  dec bc
  ld a,b
  or c
  jr nz,.cmp
  jr .part

.bad:
  pop bc         ; A: a byte or result
  jp badCpy

.ends:
  call fcbRd     ; DMA still 0080h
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
; copy is whole. Its first entry was
; writable when Replace was asked, so a
; refusal comes after an entry went.
; The copy then stays, as after any
; delete that stops part way.

  ld hl,Repl
  ld a,(hl)
  or a
  jr z,.name
  inc (hl)       ; 2: its delete began
  ld hl,DNm
  call noFile    ; NC: or gone already
  ld a,NWRIT
  ret c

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
; its place or the last file. A panel
; whose last read failed has no files
; to keep and tries again. An unread one
; reads when shown. With no files the
; name kept begins 0, which no name
; does.

renew:
  ld a,(ix+PSCN)
  or a
  ret z          ; unread
  rst panLd     ; A: 0 for no files
  ld (OldC),hl
  sbc hl,bc      ; CY is clear
  ld (Off),hl    ; the cursor's row
  add hl,bc
  ld de,WsEnd
  ld (NmEnd),de
  ld (de),a
  or a
  call nz,.put   ; the cursor's name
  ld hl,0

.save:
  call inCnt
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
  rst name11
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
  rst subDE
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
  rst panLd
  ret z          ; no files
  ld hl,(OldC)
  rst subDE
  add hl,de
  jr c,.at       ; its place
  ex de,hl
  dec hl         ; the last

.at:
  push hl
  ld de,(Off)
  rst subDE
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
  call findNm
  ld h,b
  ld l,c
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
; from WsEnd. CY: A its result, with no
; drive reset, for rdNote after a read.

io:
  ld hl,WsEnd

.rec:
  push bc
  push de
  push hl
  ex de,hl
  call dmaSet    ; DMA at the record
  call march
  pop hl
  pop de
  push de
  push hl
  ld c,e
  ld de,Fcb
  bit 0,c
  jr z,.do       ; 20
  ld de,Dst

.do:
  call dosCall
  pop hl
  ld bc,128
  add hl,bc
  pop de
  pop bc
  cp 1
  ccf
  ret c          ; not 0
  dec bc
  ld a,b
  or c
  jr nz,.rec
  ret            ; NC from or

; Source read result A: 1 the end
; early, else a disk error, its drive
; reset. Keeps CY.

rdNote:
  dec a
  ld a,NGONE
  scf
  ret z
  ld a,(Sd)
  call reset     ; log in again next
  ld a,NREAD
  scf
  ret

; NAME.$$$'s next record to 0080h. A:
; its result.

next:
  ld c,20

; Read NAME.$$$ to 0080h using C,
; sequentially or at its random record.

readTmp:
  push bc
  call dmaDef
  call march
  pop bc

; Function C on Dst.

dstDo:
  ld de,Dst

; Function C on FCB DE. CY: A is FFh.
; CY and NZ: a disk error, H, which may
; have stopped a login part way. The
; BDOS then keeps the drive logged in
; with used blocks free, so it is reset
; here to log in again. Every call that
; can log a drive in comes this way or
; resets the drive itself.

diskDo:
  push de
  call dosCall
  pop de
  ret nc
  inc h
  dec h          ; keeps CY
  ret z          ; none, or no error
  push hl
  push af
  ld a,(de)
  dec a          ; the FCB's drive
  call reset
  pop af
  pop hl
  ret

; Write the record at the DMA to Dst.
; Its make logged the drive in. A reset
; before the close would lose the
; blocks its entry does not name yet.

dstWr:
  ld c,21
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
  rst name11
  ld c,23

; Function C on Dst, a delete or a
; rename. CY: A the BDOS's error, 0
; for no such file and 3 a read-only
; file. Any but 0 comes with NZ, after
; flushing what was written.

dirDo:
  call dstDo
  ld a,h         ; H: the error
  ret nc         ; done
  ret z          ; no such file
  push af
  call flush     ; entries changed
  pop af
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
  call srcEnt
  ld de,Nm
  rst name11
  ret

; Delete the file named at HL on Dd if
; it is there. CY: A dirDo's error.

noFile:
  call dstDel
  ret nz         ; done, or an error
  or a           ; NC: no such file
  ret

; Function C on Dd for name HL alone:
; open, make. CY: FFh.

nameDo:
  push bc
  call dstFcb
  pop bc
  jr dstDo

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
  ld a,NREAD
  ret c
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
  ret c

flush:
  ld e,0
  ld c,48
  jp dosCall

; Search drive Dd for name HL, any
; extent, with the DMA at 0080h. CY: a
; disk error, A NREAD and the drive
; reset. NC and Z: none, NZ: found,
; B its entry at 0080h, 0 to 3.

seek:
  push hl
  call dmaDef    ; entries at 0080h
  pop hl
  call dstFcb
  ld a,'?'
  ld (Dst+12),a
  ld c,17
  call dstDo
  jr c,.ff
  ld b,a
  or 1           ; NZ, NC
  ret

.ff:
  ld a,NREAD
  ret nz         ; a disk error
  ccf            ; Z, NC: none
  ret

; Dst on the other drive with name HL
; and the rest zero.

dstFcb:
  ld de,Dst
  ld a,(Dd)

; FCB DE the same on drive A.

mkFcb:
  inc a
  ld (de),a
  inc de
  rst name11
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
  ld a,(Active)
  xor 1
  jp panA

; Rows 2 and 1 name what Left and
; Left1 say is left, and a batch's
; count ends row 3. Each holds the
; drive + 1 in bits 0 to 4 and its
; label in bits 5 and 6, in RoleTx's
; order from Left: Left and New name
; Tmp, Old and Kept Nm. Bit 7: Check,
; its search failed.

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
  call fill20
  ld hl,Tmp
  bit 5,c
  jr z,.nm
  ld hl,Nm

.nm:
  ld a,c
  and $1F
  dec a
  ld b,a         ; B: the drive
  ld a,c
  rlca
  rlca
  rlca
  and 7
  cp 4
  jr c,.role
  ld a,4         ; Check

.role:
  inc a          ; from Left
  jp roleAt

; (Did)/(Total) at row 3's end, or on a
; terminal before its last cell, which
; is noMark's.

tally1:
  ld hl,(Total)
  ld c,0
  ld de,Scr+80
  rst isTerm
  jr z,.put
  dec de

.put:
  call putNum
  dec de
  ld a,'/'
  ld (de),a
  ld hl,(Did)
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

; Each text ends at a byte with bit 7
; set, for text and textA.

OnTx:     DB    "on ",SPACE+80h
DelAsk:   DB    "Y yes  N n",'o'+80h
AllTx:    DB    "  A al",'l'+80h
DelOneTx: DB    "1 fil",'e'+80h
FirstTx:  DB    "First",SPACE+80h
Verbs:    DB    "Cop",'y'+80h
  DB "Mov",'e'+80h
  DB "Delet",'e'+80h
  DB "Renam",'e'+80h
Files:    DB    " file",'s'+80h

