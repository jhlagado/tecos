; TC's quick save, included by tc.asm.
; The editor returns the edited text
; and TC replaces the current file of
; the active panel without writing over
; it. TC writes NAME.$$$, closes and
; flushes it, then reads it back and
; compares every record and the end of
; file with the text. Only then does it
; rename NAME.EXT to NAME.BAK, NAME.$$$
; to NAME.EXT, and delete the NAME.BAK
; it made. It flushes and checks each
; step. A $$$ or BAK type takes $$0 or
; BA0 for that name instead. The text
; keeps its own line ends. A 1Ah ends
; it and pads its last record, unless
; the old file had none and the text
; fills whole records. The attribute
; bits are not kept.
;
; No step replaces the file at once. A
; failure shows its note and stage on
; row 0, then each of the three names
; on the card by role: Old holds the
; file as it was, New the edited text,
; compared in full, Left a copy to
; delete, File a name that was there
; first and blocks the save, and Check
; a name the search could not read. A
; key returns to the editor, the text
; kept. TC deletes only a NAME.$$$
; this edit made and has not checked.

NSAVED    EQU   20

; The save's steps, for store. NC:
; saved, A NSAVED. CY: stopped at
; (Stage), A the note.

svDo:
  ld a,$80
  ld (Stage),a   ; the volume unknown

; A new file its last save renamed is
; from here a file as any other, its
; names those on the card.

  ld hl,NewOn
  bit 2,(hl)
  jr z,.on
  ld (hl),1      ; saved before
  xor a
  ld (Wrote),a

.on:
  call user
  ld hl,NewRec
  ld a,(NewOn)
  or a
  jr nz,.name    ; a new file's
  call curEnt    ; HL: the listing

.name:
  ld de,Nm
  call name11
  ld (Ent),hl    ; its end record
  ld hl,Tmp
  ld de,Dollar
  call alt       ; NAME.$$$
  ld hl,Bak
  ld de,BakTyp
  call alt       ; NAME.BAK
  call here
  ret c
  xor a
  ld (Stage),a   ; checking
  call roomy     ; for the names later
  ret c
  call wrOK
  ret c

; An unchecked NAME.$$$ this edit made
; and failed to delete goes first.

  ld a,(Own)
  or a
  jr z,.old
  ld (Wrote),a
  ld hl,Tmp
  call del
  ld a,NWRIT
  ret c
  xor a
  ld (Own),a

; The file as listed and writable, and
; neither other name there. A file not
; yet saved must not be there either.

.old:
  ld a,(NewOn)
  and 2
  jr z,.was      ; saved before
  ld hl,Nm
  call absent
  ret c
  jr .tmp

.was:
  call srcRW     ; CY: A its note
  ret c
  ld hl,(Ent)
  call sizeAt
  ret c

.tmp:
  call absTmp
  ret c
  ld a,(NewOn)
  and 2
  jr nz,.make    ; no NAME.BAK made
  ld hl,Bak
  call absent
  ret c

.make:

; NAME.$$$ made, then its records: the
; text's whole ones, then any part one
; with its 1Ah and padding, at Links.

  ld a,1
  ld (Stage),a   ; making
  ld (Wrote),a
  ld (Own),a     ; this edit's
  call mkTmp
  ret c
  ld hl,(Len)
  ld a,l
  and $7F
  ld c,a         ; C: the part's bytes
  add hl,hl
  ld l,h
  ld a,0
  rla
  ld h,a         ; the whole records
  ld (Full),hl
  ld (Recs),hl
  ld a,(Mode)
  and $80        ; the old file's 1Ah
  or c
  jr z,.write    ; no part record
  inc hl
  ld (Recs),hl
  ld hl,WsEnd
  ld de,(Len)
  add hl,de      ; the text's end
  ld b,0
  sbc hl,bc      ; NC from add
  ld de,Links
  ld a,c
  or a
  jr z,.pad
  ldir           ; the text's part

.pad:
  ld b,a
  ld a,128
  sub b
  ld b,a         ; B: the rest
  ld a,EOF

.fill:
  ld (de),a
  inc de
  djnz .fill

.write:
  ld hl,Stage
  inc (hl)       ; 2: writing
  ld bc,0

.wr:
  call last
  jr z,.seal     ; all written
  push bc
  call recAt
  ex de,hl
  call dmaSet    ; DMA at record BC
  call march
  ld c,21
  call dstDo
  pop bc
  inc bc
  or a
  jr z,.wr
  jp wrNote      ; CY: A its note

.seal:
  ld hl,Stage
  inc (hl)       ; 3: closing
  call seal
  ld a,NWRIT
  ret c

; Each record of NAME.$$$ against the
; text, then its end of file.

  ld hl,Stage
  inc (hl)       ; 4: verifying
  call tmpOpn
  ret c
  ld bc,0

.cmp:
  push bc
  call next      ; A: its result
  pop bc
  call last      ; keeps A
  jr z,.end
  or a
  jr nz,.bad
  push bc
  call recAt
  ld de,DEFDMA
  ld b,128
  call same
  pop bc
  jr nz,.bad
  inc bc
  jr .cmp

.end:
  dec a          ; 1: the end
  jr z,.ren

.bad:
  ld a,NBAD
  scf
  ret

; The checked copy holds the text. The
; old file becomes NAME.BAK, the copy
; NAME.EXT with every record, and the
; NAME.BAK made here goes. A new file
; has no old file and no NAME.BAK.

.ren:
  xor a
  ld (Own),a     ; never deleted now
  ld hl,NewOn
  bit 1,(hl)
  jr nz,.new
  ld hl,Stage
  inc (hl)       ; 5: backing up
  ld hl,Nm
  ld de,Bak
  call swap
  ld a,NWRIT
  ret c

.new:
  ld a,6
  ld (Stage),a   ; renaming
  ld hl,Tmp
  ld de,Nm
  call swap
  ld a,NWRIT
  ret c

; A new file is NAME.EXT from here, so
; a retry replaces it as any file.

  ld hl,NewOn
  bit 1,(hl)
  jr z,.check
  ld (hl),5      ; made, no NAME.BAK
  call .put      ; its records

.check:
  call srcOpen
  ret c
  call count
  call c,srcErr
  ret c
  ld de,(Recs)
  sbc hl,de      ; NC from count
  ld a,NWRIT
  scf
  ret nz         ; not every record
  ld a,(NewOn)
  and 4
  jr nz,.size    ; no NAME.BAK
  ld hl,Stage
  inc (hl)       ; 7: deleting
  ld hl,Bak
  call del
  ld a,NWRIT
  ret c

.size:
  call .put
  ld a,NSAVED    ; NC
  ret

; The records into the entry at (Ent)
; for the next save. Keeps flags.

.put:
  ld hl,(Ent)
  ld de,(Recs)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld (hl),0
  ret

; Save the editor's text over IX's
; current file. NC: saved, A NSAVED.
; CY: failed and shown.

store:
  call svDo
  ret nc

; The save failed at (Stage) with note
; A. Close and delete NAME.$$$ if this
; edit made it and has not checked it.
; Then show the note, the stage and,
; unless the volume was not the one
; listed, the names left. A key ends
; it. CY.

svFail:
  push af
  ld a,(Stage)
  and $7F
  jr z,.show     ; no cleanup on refusal
  cp 2
  call z,seal    ; part written
  ld a,(Own)
  or a
  jr z,.show
  ld hl,Tmp
  call del
  jr c,.show     ; still there
  xor a
  ld (Own),a

.show:
  call clear     ; and the dots
  call clrScr
  pop bc         ; B: the note
  ld hl,Stage
  bit 7,(hl)
  res 7,(hl)     ; checking
  jr nz,.top     ; another volume
  ld a,(hl)
  cp 5
  jr c,.prior
  ld (Wrote),a   ; keep rename stage
  jr .roles

.prior:
  ld a,(Wrote)   ; retry after rename?
  cp 5
  jr nc,.roles   ; same files remain
  ld a,(hl)

.roles:
  ld e,a
  ld d,0
  ld hl,Roles
  add hl,de
  ld a,(hl)
  ld (Role),a    ; each name's role
  xor a
  ld (Hits),a
  ld hl,Scr+20
  ld (RowPtr),hl
  push bc
  ld hl,Nm
  call named
  ld a,(NewOn)
  and 6          ; to be made, or made
  jr z,.bak

; This save made no NAME.BAK for a new
; file. It counts as found, so NAME.EXT
; and NAME.$$$ both found make Split
; name.

  ld hl,Role
  rrc (hl)
  rrc (hl)       ; NAME.$$$'s role next
  ld hl,Hits
  inc (hl)
  jr .tmp

.bak:
  ld hl,Bak
  call named

.tmp:
  ld hl,Tmp
  call named
  pop bc
  ld a,(Stage)
  sub 5
  cp 2
  jr nc,.top     ; not a rename
  ld a,(Hits)
  cp 3
  jr nz,.top
  ld b,NSPLIT    ; one file, two names

.top:
  ld a,b
  ld de,Scr
  call note
  ld a,(Stage)
  ld hl,Stages
  ld de,Scr+11
  call textA
  call lcdOut
  call getKey
  scf
  ret

; Row (RowPtr) names HL on Dd with the
; role in Role's low two bits when
; a search finds it, Check when the
; search fails. Role moves on two.

named:
  push hl
  call seek      ; CY failed, NZ found
  pop hl
  push af
  ld a,(Role)
  ld b,a
  rrca
  rrca
  ld (Role),a
  pop af
  ld a,5         ; Check
  jr c,.row
  ret z          ; not there
  ld a,(Hits)
  inc a
  ld (Hits),a
  ld a,b
  and 3

.row:
  ld bc,(Dd-1)   ; B: the drive
  ld de,(RowPtr)
  call roleAt
  ld hl,(RowPtr)
  ld de,20
  add hl,de
  ld (RowPtr),hl
  ret

; At row DE text A of RoleTx, then in
; column 6 drive B and the name at HL.

roleAt:
  push hl
  push bc
  push de
  ld hl,RoleTx
  call textA
  pop hl
  ld de,6
  add hl,de
  ex de,hl
  pop af         ; A: the drive
  call drvAt
  pop hl
  jp nameAt

; Z when record BC is the last, (Recs).
; Keeps A.

last:
  ld hl,(Recs)
  or a
  sbc hl,bc
  ret

; HL: record BC of the new file, the
; text's own bytes or the part record
; at Links.

recAt:
  ld hl,(Full)
  or a
  sbc hl,bc
  ld hl,Links
  ret z          ; the part record
  ld h,b
  ld l,c
  xor a
  srl h
  rr l
  rra
  ld h,l
  ld l,a         ; BC times 128
  ld de,WsEnd
  add hl,de
  ret

; Rename name HL to DE on Dd, flush,
; then NC when HL is gone and DE is
; there.

swap:
  push hl
  push de
  call dstFcb    ; HL's
  pop hl
  push hl
  call renTo     ; CY: not renamed
  call nc,flush
  pop de
  pop hl
  ret c
  push de
  call seek
  pop hl
  ret c
  scf
  ret nz         ; still there
  call seek
  ret c
  ret nz         ; NC: there
  scf
  ret

; Delete name HL on Dd and flush. NC
; when the BDOS reports no error and
; a search finds it gone.

del:
  push hl
  call noFile    ; CY: failed, flushed
  call nc,flush
  pop hl
  ret c
  call seek
  ret c
  ret z          ; NC: gone
  scf
  ret

; NC when Tmp, or name HL, is not on Dd.
; CY: A NEXIST, or NREAD for a failed
; search.

absTmp:
  ld hl,Tmp

absent:
  call seek
  ret c          ; A: NREAD
  ret z          ; NC: none
  ld a,NEXIST
  scf
  ret

; Name HL: Nm's name with the type at
; DE, its last byte 0 when that would
; be Nm itself.

alt:
  ld bc,Nm

; The same for name BC.

altOf:
  push hl
  ex de,hl
  push hl
  ld h,b
  ld l,c
  ld bc,8
  ldir           ; HL: BC's type
  ex (sp),hl
  ld c,3
  ldir
  pop de
  pop hl
  ld bc,8
  add hl,bc      ; its type
  push hl
  ld b,3
  call same
  pop hl
  ret nz
  inc hl
  inc hl
  ld (hl),'0'
  ret

; (Room): the records from WsEnd to
; (0006h). CY and A NROOM: too few for
; a panel's names.

roomy:
  call wsRoom
  add hl,hl
  ld l,h
  ld h,0
  rl h           ; in records
  ld (Room),hl
  ld de,-NEED
  add hl,de
  ccf
  ld a,NROOM
  ret

; Make NAME.$$$ on Dd. CY: A its note.

mkTmp:
  ld hl,Tmp
  ld c,22
  call nameDo
  ret nc         ; made
  or h           ; H: a disk error
  ld a,NDIRF
  scf
  ret z          ; no free entry
  ld a,NWRIT
  ret

; Read the saved volume's panels again,
; their marks and cursors by name.

fresh:
  call renew     ; IX: the file's panel
  call other
  call oneVol
  call z,renew   ; the same volume
  jp act

Dollar    EQU   OwnTy
BakTyp    EQU   OwnTy+6

; Each stage's roles for NAME.EXT,
; NAME.BAK and NAME.$$$, two bits each:
; 0 File, 1 Left, 2 Old and 3 New. The
; check stage lists names only on the
; volume the panel listed. remains
; uses the texts from Left.

Roles:    DB    $02,$12,$12,$12,$12
  DB $3A,$3B,$37
RoleTx:   DB    "Fil",'e'+80h
  DB "Lef",'t'+80h
  DB "Ol",'d'+80h
  DB "Ne",'w'+80h
  DB "Kep",'t'+80h
  DB "Chec",'k'+80h
Stages:   DB    "chec",'k'+80h
  DB "mak",'e'+80h
  DB "writ",'e'+80h
  DB "clos",'e'+80h
  DB "verif",'y'+80h
  DB "backu",'p'+80h
  DB "renam",'e'+80h
  DB "delet",'e'+80h
