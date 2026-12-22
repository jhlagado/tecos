; TC's file operations, included by
; tc.asm. F5 copies, F6 moves and
; F8 deletes the active
; panel's marked files in order, or
; its current file with none marked.
; Enter on the question starts, or Y
; for a delete, and Escape writes
; nothing. A batch stops at its first
; failure, or after the file in hand
; when a key is pressed. Done files
; lose their marks, the rest keep
; them, and row 3 ends with the files
; done and asked for. TC reads the
; panels it wrote again, once, with
; their marks and cursors by name.
;
; A move deletes a source only after
; its copy has been verified, closed
; and flushed. A failed delete leaves
; the copy, reports Write fail and
; names the source Kept.
; Backspace checks the volume once, then
; deletes each file by its listed name.
; A delete that fails part way can
; leave some extents: Kept names them.
;
; A move cut short by a reset can
; leave a name on both volumes. A
; partial rename leaves scratch data
; in NAME.$$$ (NAME.$$0 for a $$$
; file). Only the source is known
; whole then. Check both volumes and
; reopen a full copy before removing
; any leftover. A name alone cannot
; distinguish an earlier collision.
;
; F2 renames one file in place to a
; typed NAME.EXT. A name already on
; the volume, hidden or not, is
; refused. A rename that stops part
; way leaves Old and New on rows 2
; and 1 and Split name. F2 on the old
; name with the same new name then
; finishes it, if the volume is the
; same and no other operation came
; between. Attribute bits are lost.
;
; A file of 65,536 records or more is
; Too big to copy, move or rename. A
; delete or rename the BDOS fails with
; a disk error resets the drive, so
; its next use reads the directory
; whole.

; F5, F6 and F8: the operation,
; then each file, then the panels.

copyKey:
  call modOn
  ld a,(Mode)    ; F5: 0, F6: 1
  jr opKey

delKey:
  ld a,2

opKey:
  ld (Op),a
  call panLd
  ret z          ; no current file
  xor a
  ld (Touch),a
  ld (Calls),a   ; march steps at once
  ld (All),a     ; ask at each clash
  call mods
  jr nz,.one
  ld (Pend),a    ; no rename to finish
  jr .all

; A chord takes no marks. Its prompt
; keeps a split rename to finish, and
; twin ends that when it goes on.

.one:
  ld de,0

.all:
  call tally
  call twin      ; CY: A its note
  jr c,opEnd
  call ask       ; delete's question
  ld a,NCANC
  jr c,opEnd
  call one
  ld (Bat),a     ; NZ: the count shown
  ld hl,0
  ld (Did),hl
  call prep
  jr c,opEnd

; The cursor walks the files. Each one
; done loses its mark here.

.file:
  ld hl,(Src)
  call panTo
  call draw
  call isTerm
  call z,step    ; the LCD's is quick
  call opOne     ; CY: A its note
  push af
  call act
  pop af
  jr nc,.did
  cp NSKIP
  jr nz,opEnd
  ld a,(Bat)     ; kept by N: go on
  or a
  ld a,NCANC
  jr z,opEnd     ; the one file
  jr .more

.did:
  ld hl,(Did)
  inc hl
  ld (Did),hl
  ld a,(Mkd)
  or a
  jr z,.ok       ; the one file
  ld hl,(Src)
  call markAt
  cpl
  and (hl)
  ld (hl),a      ; done: unmarked

.more:
  call nextMk
  jr c,.ok       ; every marked file
  call poll      ; a key waiting?
  ld a,NCANC
  jr nz,opEnd    ; taken: stop
  jr .file

.ok:
  ld hl,(Did)
  ld a,h
  or l
  ld a,NCANC
  jr z,opEnd     ; every file kept
  ld a,(Op)
  add a,NCOPY    ; Moved, Deleted

; Note A, after the panels written to
; are read again, with the cursor as it
; was.

opEnd:
  push af
  ld hl,(CurWas)
  ld bc,(TopWas)
  call panFix
  call dmaDef
  ld a,(Touch)
  ld (Place),a   ; cursors keep places
  or a
  call nz,after
  xor a
  ld (Place),a   ; saves go to the first
  call act
  call idle      ; beside one panel too
  pop af
  ld (Shown),a
  ret

; Copy reads the other panel again,
; move both, delete and rename the
; active one and the other when it
; shows the same volume. F5 on one
; volume reads both and puts the
; cursor on the copy.

after:
  call act
  ld a,(Op)
  cp 2
  jp nc,fresh    ; delete or rename
  or a
  call z,oneVol
  jp z,dupEnd    ; F5 on one volume
  ld a,(Op)
  or a
  call nz,renew  ; the moved sources
  call other
  jp renew

; (Total): the marked files of the
; first DE on IX's panel, (Src) the
; first and (Mkd) nonzero. None: (Src)
; the cursor HL, (Total) one and (Mkd)
; zero.

tally:
  ld (CurWas),hl
  ld (TopWas),bc
  ld a,d
  or e
  ld hl,0
  call nz,ixMks  ; not a chord
  ld (Total),hl
  ld a,h
  or l
  ld (Mkd),a
  ld hl,-1
  jr nz,nextHL   ; the first
  ld hl,1
  ld (Total),hl
  ld hl,(CurWas)
  ld (Src),hl    ; the cursor's
  ret

; HL: the files marked in IX's panel or
; panel HL. Z: none. Changes all.

ixMks:
  push ix
  pop hl

marked:
  ld de,PMRK
  add hl,de
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ld b,64
  ld de,0

.byte:
  ld a,(hl)
  inc hl

.bit:
  add a,a
  jr nc,.zero
  inc de         ; the flags kept

.zero:
  jr nz,.bit     ; bits left
  djnz .byte
  ex de,hl
  ld a,h
  or l
  ret

; (Src): the next marked file after
; it. CY: none.

nextMk:
  ld hl,(Src)

nextHL:

.f:
  inc hl
  call inCnt
  ccf
  ret c          ; past the last
  push hl
  call markAt
  and (hl)       ; NC
  pop hl
  jr z,.f
  ld (Src),hl
  ret

; The checks a batch needs once: for
; Backspace the volume as listed and
; writable. CY: A the note.

prep:
  ld a,(Op)
  cp 2
  ccf
  ret nc         ; copies check each

; The same for a rename or a new file.

volOK:
  call roomy     ; save names at WsEnd
  ret c
  call user      ; and the DMA
  call here
  ret c

; CY and A NRO: IX's volume, described
; in Desc, is read-only.

wrOK:
  ld a,(Desc+13)
  rra            ; bit 0: read-only
  ld a,NRO
  ret c
  call softRO
  ld a,NRO
  ret

; Source and destination on IX's drive.
; CY: A NGONE, its volume not there.

here:
  ld a,(ix+PDRV)
  ld (Sd),a
  ld (Dd),a
  call ident
  ld a,NGONE
  ret z          ; NC from its cp
  scf
  ret

; Copy, move or delete (Src). CY: A
; the note.

opOne:
  ld a,(Op)
  cp 2
  jr z,delOne
  call copy
  cp NCOPY
  scf
  ret nz         ; the source kept
  ld a,(Op)
  or a
  ret z          ; NC: copied
  ld a,(Sd)
  ld (Dd),a
  ld hl,Nm
  call del       ; the verified source
  ret nc         ; moved

; Not deleted: the copy stays and the
; source is named Kept.

unwrit:
  ld a,NWRIT

kept:
  push af
  ld a,$60       ; Kept, Nm
  ld de,Left
  call leftOf
  pop af
  scf
  ret

; Delete (Src) by its listed name in
; one directory pass. The BDOS refuses
; a read-only entry before writing it
; and writes each entry as it goes, so
; a failure part way leaves the rest.

delOne:
  call step
  call srcNm
  call wild
  ret c          ; A: its note
  ld a,1
  ld (Touch),a
  ld hl,Nm       ; on Dd, the same drive
  call dstDel    ; CY: A the error
  jr nc,.flush   ; deleted
  ld b,a
  or a
  ld a,NGONE
  scf
  ret z          ; no such file
  ld a,b
  cp 3           ; a read-only file
  ld a,NRO
  jr z,kept
  jr unwrit

.flush:
  call flush
  ret nc         ; deleted
  jr unwrit

; CY and A NBADN when Nm holds a ?,
; which the BDOS takes as any byte.

wild:
  ld hl,Nm

; Check a listed name at HL too.

wildAt:
  ld b,11
  ld a,'?'

.byte:
  cp (hl)
  jr z,.bad
  inc hl
  djnz .byte
  or a
  ret

.bad:
  ld a,NBADN
  scf
  ret

; F2: rename the one marked file, or
; the current one, to a typed name.

renKey:
  call panLd
  ret z          ; no current file
  ld a,3
  ld (Op),a
  xor a
  ld (Touch),a
  ld (Bat),a
  call tally
  call one
  ld a,NMANY
  jp nz,opEnd    ; one file only
  ld hl,renScr
  call srcFld    ; Z: Enter
  ld a,NCANC
  jp nz,opEnd
  call parse
  ld a,NBADN
  call nc,rename
  jp opEnd

; Rename's screen: the file, the name
; typed so far with a _ after it and
; the volume.

renScr:
  call verb      ; the operation
  ld hl,Nm
  call nameAt
  ld hl,ToTx

; Row 1's label at HL, five bytes, the
; field and a _, the volume and the
; keys.

fldScr:
  ld de,Scr+20
  call text
  ld hl,Inp
  ld a,(InpLen)
  call fldTx
  ld de,Scr+40
  call volTag    ; on

; The keys on row 3, then the screen.

entRow:
  ld hl,EntTx
  ld de,Scr+60
  call text      ; Enter yes  Esc no
  jp fldOut

; A bytes from HL to DE, then a _ over
; the byte after them.

fldTx:
  ld c,a
  ld b,0
  inc c
  ldir
  dec de
  ld a,'_'
  ld (de),a
  ret

; The typed name into Tmp as eleven
; bytes: a name of one to eight and
; an optional type of up to three,
; none of them a delimiter, ? or *.
; CY: not a name.

parse:
  ld hl,Tmp
  call spaces
  ld hl,Inp
  ld a,(InpLen)
  ld c,a
  ld de,Tmp
  ld b,8

.name:
  call .char
  ret c          ; not a name
  jr z,.end
  cp '.'
  jr z,.dot
  call .add
  ret c
  jr .name

.dot:
  bit 7,c
  scf
  ret nz         ; a second dot
  ld a,e
  cp LOW(Tmp)
  scf
  ret z          ; no name
  ld de,Tmp+8
  ld b,3
  set 7,c        ; the type now
  jr .name

.end:
  ld a,(Tmp)
  cp SPACE
  scf
  ret z          ; no name
  or a
  ret

; A: the next byte. Z: none left. CY:
; a delimiter, ? or *.

.char:
  ld a,c
  and $7F
  ret z
  dec c
  ld a,(hl)
  inc hl
  push hl
  push bc
  ld hl,Delims
  ld bc,12
  cpir
  pop bc
  pop hl
  scf
  ret z          ; refused
  or a           ; NZ, NC
  ret

; A to DE when B has room. CY: full.

.add:
  inc b
  dec b
  scf
  ret z
  ld (de),a
  inc de
  dec b
  or a
  ret

; Z when the names Nm and Tmp are one.

sameNm:
  ld hl,Nm
  ld de,Tmp
  ld b,11
  jp same

; Rename Nm to Tmp on IX's volume. CY:
; A the note, NC: A NRENAM.

rename:
  call volOK     ; entries at 0080h
  ret c
  call wild
  ret c          ; a ? in the old name
  call sameNm
  ld a,NSAME
  scf
  ret z          ; the same name

; R again after Split name: the same
; volume, old and new name finish it.

  ld hl,Pend
  ld a,(ix+PIDX)
  inc a
  cp (hl)
  jr nz,.check
  ld hl,PNm
  ld de,Nm
  ld b,22
  call same      ; both names
  jr nz,.check
  ld hl,(PRecs)
  ld (Recs),hl
  jr .go

.check:
  xor a
  ld (Pend),a    ; another rename
  call srcRW
  ret c
  call srcNm     ; HL: its end record
  call sizeAt
  ret c          ; A: its note
  call absTmp
  ret c          ; A: its note

.go:
  ld a,1
  ld (Touch),a
  ld hl,Nm
  ld de,Tmp
  call swap      ; renamed and flushed
  jr c,.fail
  ld a,(Sd)
  ld hl,Tmp
  call open
  jr c,.rd
  call count
  jr c,.rd
  ld de,(Recs)
  sbc hl,de      ; NC from count
  jr nz,.fail    ; not every record
  call big
  jr c,.fail     ; and no more
  xor a
  ld (Pend),a
  call srcEnt
  ex de,hl
  ld hl,Tmp
  call name11    ; the cursor follows
  ld a,NRENAM
  ret            ; NC

; A disk error resets the drive. Old
; and New name what is left. Both
; found is Split name, which the same
; R can finish.

.rd:
  call nz,srcErr

.fail:
  ld a,$20       ; Old, Nm
  ld de,Left
  call leftOf
  ld a,$40       ; New, Tmp
  ld de,Left1
  call leftOf
  ld hl,(Left)   ; and Left1
  ld a,l
  or h
  rla
  jr c,.wf       ; a failed search
  ld a,l
  or a
  jr z,.wf
  ld a,h
  or a
  jr z,.wf
  ld a,(ix+PIDX)
  inc a
  ld (Pend),a
  ld hl,Nm
  ld de,PNm
  ld bc,22
  ldir           ; both names
  ld hl,(Recs)
  ld (PRecs),hl
  ld a,NSPLIT
  scf
  ret

.wf:
  ld a,NWRIT
  scf
  ret

ToTx:     DB    "to  ",SPACE+80h
Delims:   DB    "=:;,<>[]|!?*"
