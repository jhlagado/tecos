; TC's file operations, included by
; tc.asm. C copies, M moves and
; Backspace deletes the active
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
; R renames one file in place to a
; typed NAME.EXT. A name already on
; the volume, hidden or not, is
; refused. A rename that stops part
; way leaves Old and New on rows 2
; and 1 and Split name. R on the old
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

; C, M and Backspace: the operation,
; then each file, then the panels.

copyKey:
  xor a
  jr opKey

moveKey:
  ld a,1
  jr opKey

delKey:
  ld a,2

opKey:
  ld (Op),a
  call panLd
  ld a,d
  or e
  ret z          ; no current file
  xor a
  ld (Pend),a    ; no rename to finish
  ld (Touch),a
  call tally
  call ask
  ld a,NCANC
  jr c,opEnd
  ld hl,(Total)
  dec hl
  ld a,h
  or l
  ld (Bat),a     ; NZ: the count shown
  ld hl,0
  ld (Did),hl
  call prep
  jr c,opEnd

.file:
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
  ld hl,(Src)
  call markAt
  cpl
  and (hl)
  ld (hl),a      ; done: unmarked
  ld hl,(Did)
  inc hl
  ld (Did),hl
  ld a,(Mkd)
  or a
  jr z,.ok       ; the one file

.more:
  call nextMk
  jr c,.ok       ; every marked file
  ld e,$FF
  ld c,6
  call dosCall   ; a key waiting?
  or a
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
  or a
  ld a,NCOPY
  jr z,opEnd
  ld a,(Op)
  add a,NMOVED-1

; Note A, after the panels written to
; are read again.

opEnd:
  push af
  ld de,DEFDMA
  ld c,26
  call dosCall
  ld a,(Touch)
  ld (Place),a   ; cursors keep places
  or a
  call nz,after
  xor a
  ld (Place),a   ; saves go to the first
  call act
  pop af
  ld (Shown),a
  ret

; Copy reads the other panel again,
; move both, delete and rename the
; active one and the other when it
; shows the same volume.

after:
  call act
  ld a,(Op)
  cp 2
  jp nc,fresh    ; delete or rename
  or a
  call nz,renew  ; the moved sources
  call other
  jp renew

; (Total): the marked files of IX's
; panel, (Src) the first and (Mkd)
; nonzero. None: (Src) the cursor's,
; (Total) one and (Mkd) zero.

tally:
  call panLd     ; HL cursor, DE count
  ld (Src),hl
  ld hl,0
  ld (Total),hl

.file:
  ld a,d
  or e
  jr z,.one
  dec de         ; the last first
  push de
  ex de,hl
  push hl
  call markAt
  and (hl)
  pop hl         ; HL: the file
  pop de
  jr z,.file
  ld (Src),hl    ; the lowest so far
  ld hl,(Total)
  inc hl
  ld (Total),hl
  jr .file

.one:
  ld hl,(Total)
  ld a,h
  or l
  ld (Mkd),a
  ret nz         ; marked files
  inc hl
  ld (Total),hl  ; the cursor's
  ret

; (Src): the next marked file after
; it. CY: none.

nextMk:
  ld hl,(Src)

.f:
  inc hl
  ld e,(ix+PCNT)
  ld d,(ix+PCNT+1)
  or a
  sbc hl,de
  add hl,de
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
  call roomy     ; save names at WsEnd
  ret c
  call user
  ld de,DEFDMA
  ld c,26
  call dosCall
  ld a,(ix+PDRV)
  ld (Sd),a
  ld (Dd),a
  call ident
  ld a,NGONE
  scf
  ret nz
  ld a,(Desc+13)
  rra            ; bit 0: read-only
  ld a,NRO
  ret c
  call softRO
  ld a,NRO
  ret

; Copy, move or delete (Src). CY: A
; the note.

opOne:
  ld a,(Op)
  cp 1
  jr z,.move
  jr nc,delOne
  call copy
  cp NCOPY
  ret z          ; NC: copied
  scf
  ret

.move:
  call copy
  cp NCOPY
  scf
  ret nz         ; the source kept
  ld a,(Sd)
  ld (Dd),a
  ld hl,Nm
  call del       ; the verified source
  ret nc         ; moved

; Not deleted: the copy stays and the
; source is named Kept.

  ld a,NWRIT

kept:
  push af
  ld a,$20       ; Kept, Nm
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
  ld hl,(Src)
  call entAddr
  ld de,Nm
  ld bc,11
  ldir
  call wild
  ret c          ; A: its note
  ld a,1
  ld (Touch),a
  ld hl,Nm
  call dstFcb    ; on Dd, the same drive
  ld c,19
  call dirDo     ; CY: A the error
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
  ld a,NWRIT
  jr kept

.flush:
  call flush
  ld a,NWRIT
  jr c,kept
  ret            ; NC: deleted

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

; R: rename the one marked file, or
; the current one, to a typed name.

renKey:
  call panLd
  ld a,d
  or e
  ret z          ; no current file
  ld a,3
  ld (Op),a
  xor a
  ld (Touch),a
  ld (Bat),a
  call tally
  ld hl,(Total)
  dec hl
  ld a,h
  or l
  ld a,NMANY
  jp nz,opEnd    ; one file only
  ld hl,(Src)
  call entAddr
  push hl
  ld de,Nm
  ld bc,11
  ldir
  pop hl
  ld de,Inp
  call nameAt    ; the old name first
  ld a,e
  sub LOW(Inp)   ; its length
  ld (InpLen),a

.key:
  call renScr
  call getKey
  ld b,a
  cp CR
  jr z,.go
  cp ESC
  ld a,NCANC
  jp z,opEnd
  ld a,b
  ld hl,InpLen
  cp 8
  jr z,.rub
  cp $7F
  jr z,.rub
  jr nc,.key     ; not a character
  cp SPACE+1
  jr c,.key
  cp 'a'
  jr c,.put
  cp 'z'+1
  jr nc,.put
  sub $20        ; upper case

.put:
  ld c,a
  ld a,(hl)
  cp 12
  jr nc,.key     ; full
  inc (hl)
  ld e,a
  ld d,0
  ld hl,Inp
  add hl,de
  ld (hl),c
  jr .key

.rub:
  ld a,(hl)
  or a
  jr z,.key
  dec (hl)
  jr .key

.go:
  call parse
  ld a,NBADN
  call nc,rename
  jp opEnd

; Rename's screen: the file, the name
; typed so far with a _ after it and
; the volume.

renScr:
  call clrScr
  ld hl,RenMsg
  ld de,Scr
  ld bc,7
  ldir           ; Rename
  ld hl,Nm
  call nameAt
  ld hl,RenMsg+7
  ld de,Scr+20
  ld bc,5
  ldir           ; to
  ld hl,Inp
  ld a,(InpLen)
  ld c,a
  or a
  jr z,.cur
  ldir

.cur:
  ld a,'_'
  ld (de),a
  ld hl,CpMsg+8
  ld de,Scr+40
  call volTag    ; on
  ld hl,AskMsg+15
  ld de,Scr+60
  ld bc,17
  ldir           ; Enter yes  Esc no
  jp lcdOut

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
  ld a,e
  cp LOW(Tmp)
  scf
  ret z          ; no name
  ld de,Tmp+8
  ld b,3

.type:
  call .char
  ret c
  jr z,.end
  cp '.'
  scf
  ret z          ; a second dot
  call .add
  ret c
  jr .type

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
  or a
  ret z
  dec c
  ld a,(hl)
  inc hl
  push hl
  push bc
  ld hl,Delims
  ld b,12

.cmp:
  cp (hl)
  scf
  jr z,.out      ; refused
  inc hl
  djnz .cmp
  or a           ; NZ, NC

.out:
  pop bc
  pop hl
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

; Rename Nm to Tmp on IX's volume. CY:
; A the note, NC: A NRENAM.

rename:
  call roomy     ; save names at WsEnd
  ret c
  call user
  ld de,DEFDMA
  ld c,26
  call dosCall   ; entries at 0080h
  ld a,(ix+PDRV)
  ld (Sd),a
  ld (Dd),a
  call ident
  ld a,NGONE
  scf
  ret nz         ; not the listed volume
  ld a,(Desc+13)
  rra            ; bit 0: read-only
  ld a,NRO
  ret c
  call softRO
  ld a,NRO
  ret c
  call wild
  ret c          ; a ? in the old name
  ld hl,Nm
  ld de,Tmp
  ld b,11
  call same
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
  call srcOpen
  ret c
  ld a,(Fcb+9)
  rla            ; T1: a read-only file
  ld a,NRO
  ret c
  call count
  jp c,srcErr
  ld (Recs),hl
  ld hl,(Src)
  call entAddr
  ld bc,11
  add hl,bc      ; the listed end
  ld de,Fcb+33
  ld b,3
  call same
  ld a,NGONE
  scf
  ret nz         ; another size
  call big
  ret c          ; past 16-bit counts
  ld hl,Tmp
  call absent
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
  ld hl,(Src)
  call entAddr
  ex de,hl
  ld hl,Tmp
  ld bc,11
  ldir           ; the cursor follows
  ld a,NRENAM
  ret            ; NC

; A disk error resets the drive. Old
; and New name what is left. Both
; found is Split name, which the same
; R can finish.

.rd:
  call nz,srcErr

.fail:
  ld a,$60       ; Old, Nm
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

RenMsg:   DB    "Rename to   "
Delims:   DB    "=:;,<>[]|!?*"
