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
  call shwKey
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
  ex de,hl
  ld hl,Hits
  inc (hl)
  ex de,hl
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

; HL: record BC of the new file, the
; text's own bytes or the part record
; at Links.

recAt:
  ld a,(Full)
  cp c           ; text uses <256 records
  ld hl,Links
  ret z          ; the part record
  ld h,c         ; text uses <256 records
  ld l,0
  srl h
  rr l           ; BC times 128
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
  call absent
  pop hl
  ret c          ; still there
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
  jr absent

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
  push de        ; the temporary type
  ex de,hl
  ld h,b
  ld l,c
  ld bc,8
  ldir           ; HL: original type
  ex (sp),hl
  push de        ; destination type
  ld c,3
  ldir
  pop de
  pop hl
  ld b,3
  call same
  ret nz
  dec de
  ld a,'0'
  ld (de),a
  ret

; (Room): the records from WsEnd to
; (0006h). CY and A NROOM: too few for
; a panel's names.

roomy:
  call wsRoom
  call textRecs
  ld (Room),hl
  ld de,-NEED
  add hl,de
  ccf
  ld a,NROOM
  ret

; Divide text capacity by 128. The
; TPA above WsEnd is below 32 KiB.

textRecs:
  add hl,hl
  ld l,h
  ld h,0
  ret

; Make NAME.$$$ on Dd. CY: A its note.

mkTmp:
  ld hl,Tmp
  ld c,22
  call nameDo
  ret nc         ; made
  ld a,NDIRF     ; NZ: a disk error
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
