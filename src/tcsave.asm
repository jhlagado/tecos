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

NSAVED    EQU   21

; Save the editor's text over IX's
; current file. NC: saved, A NSAVED.
; CY: failed and shown.

store:
  ld a,$80
  ld (Stage),a   ; the volume unknown
  call user
  ld hl,NewRec
  ld a,(NewOn)
  or a
  jr nz,.name    ; a new file's
  call panLd
  call entAddr   ; HL: the listing

.name:
  ld de,Nm
  ld bc,11
  ldir
  ld (Ent),hl    ; its end record
  ld hl,Tmp
  ld de,Dollar
  call alt       ; NAME.$$$
  ld hl,Bak
  ld de,BakTyp
  call alt       ; NAME.BAK
  ld a,(ix+PDRV)
  ld (Sd),a
  ld (Dd),a
  call ident
  ld a,NGONE
  jp nz,svFail
  xor a
  ld (Stage),a   ; checking
  call roomy     ; for the names later
  jp c,svFail
  ld a,(Desc+13)
  rra            ; bit 0: read-only
  ld a,NRO
  jp c,svFail
  call softRO
  ld a,NRO
  jp c,svFail

; An unchecked NAME.$$$ this edit made
; and failed to delete goes first.

  ld a,(Own)
  or a
  jr z,.old
  ld (Wrote),a
  ld hl,Tmp
  call del
  ld a,NWRIT
  jp c,svFail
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
  jp c,svFail
  jr .tmp

.was:
  call srcOpen   ; CY: A its note
  jp c,svFail
  ld a,(Fcb+9)
  rla            ; T1: a read-only file
  ld a,NRO
  jp c,svFail
  call count
  call c,srcErr
  jp c,svFail
  ld hl,(Ent)
  ld de,Fcb+33
  ld b,3
  call same
  ld a,NGONE
  jp nz,svFail   ; another size

.tmp:
  ld hl,Tmp
  call absent
  jp c,svFail
  ld a,(NewOn)
  and 2
  jr nz,.make    ; no NAME.BAK made
  ld hl,Bak
  call absent
  jp c,svFail

.make:

; NAME.$$$ made, then its records: the
; text's whole ones, then any part one
; with its 1Ah and padding, at Links.

  ld a,1
  ld (Stage),a   ; making
  ld (Wrote),a
  ld (Own),a     ; this edit's
  call mkTmp
  jp c,svFail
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
  ld a,2
  ld (Stage),a   ; writing
  ld bc,0

.wr:
  call last
  jr z,.seal     ; all written
  push bc
  call recAt
  ex de,hl
  ld c,26
  call dosCall   ; DMA at record BC
  ld c,21
  call dstDo
  pop bc
  inc bc
  or a
  jr z,.wr
  cp 3
  jr nc,.wf      ; FFh: a disk error
  add a,NDIRF-1  ; 1 or 2: full
  jp svFail

.wf:
  ld a,NWRIT
  jp svFail

.seal:
  ld a,3
  ld (Stage),a   ; closing
  call seal
  ld a,NWRIT
  jp c,svFail

; Each record of NAME.$$$ against the
; text, then its end of file.

  ld a,4
  ld (Stage),a   ; verifying
  ld hl,Tmp
  call dstFcb
  ld c,15
  call dstDo
  inc a
  jr z,.bad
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
  jp svFail

; The checked copy holds the text. The
; old file becomes NAME.BAK, the copy
; NAME.EXT with every record, and the
; NAME.BAK made here goes. A new file
; has no old file and no NAME.BAK.

.ren:
  xor a
  ld (Own),a     ; never deleted now
  ld hl,NewOn
  res 2,(hl)     ; a backup by default
  bit 1,(hl)
  jr nz,.new
  ld a,5
  ld (Stage),a   ; backing up
  ld hl,Nm
  ld de,Bak
  call swap
  ld a,NWRIT
  jp c,svFail

.new:
  ld a,6
  ld (Stage),a   ; renaming
  ld hl,Tmp
  ld de,Nm
  call swap
  ld a,NWRIT
  jp c,svFail

; A new file is NAME.EXT from here, so
; a retry replaces it as any file.

  ld hl,NewOn
  bit 1,(hl)
  jr z,.check
  ld (hl),5      ; made, no NAME.BAK
  call .put      ; its records

.check:
  call srcOpen
  jp c,svFail
  call count
  call c,srcErr
  jp c,svFail
  ld de,(Recs)
  sbc hl,de      ; NC from count
  ld a,NWRIT
  jp nz,svFail   ; not every record
  ld a,(NewOn)
  and 4
  jr nz,.size    ; no NAME.BAK
  ld a,7
  ld (Stage),a   ; deleting
  ld hl,Bak
  call del
  ld a,NWRIT
  jp c,svFail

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
  and 2
  jr z,.bak

; A new file has no NAME.BAK. It counts
; as found, so NAME.EXT and NAME.$$$
; both found make Split name.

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
  ld c,a
  add a,a
  add a,c
  add a,a        ; six bytes each
  ld e,a
  ld d,0
  ld hl,Stages
  add hl,de
  ld de,Scr+11
  ld bc,6
  ldir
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
  ld a,4         ; Check
  jr c,.row
  ret z          ; not there
  ld a,(Hits)
  inc a
  ld (Hits),a
  ld a,b
  and 3

.row:
  push hl
  ld c,a
  add a,a
  add a,c
  add a,a        ; six bytes each
  ld e,a
  ld d,0
  ld hl,RoleTx
  add hl,de
  ld de,(RowPtr)
  ld bc,6
  ldir
  ld a,(Dd)
  add a,'A'
  ld (de),a
  inc de
  ld a,':'
  ld (de),a
  inc de
  pop hl
  call nameAt
  ld hl,(RowPtr)
  ld de,20
  add hl,de
  ld (RowPtr),hl
  ret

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
  ld de,Dst+17
  ld bc,11
  ldir           ; DE's after it
  ld c,23
  call dirDo     ; CY: not renamed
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
  call dstFcb
  ld c,19
  call dirDo     ; CY: A 0 for none
  jr nc,.flush
  or a
  jr z,.flush    ; the search decides
  pop hl
  scf            ; failed and flushed
  ret

.flush:
  call flush
  pop hl
  ret c
  call seek
  ret c
  ret z          ; NC: gone
  scf
  ret

; NC when name HL is not on Dd. CY: A
; NEXIST, or NREAD for a failed search.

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
  ld hl,(BDOS+1)
  ld de,WsEnd
  or a
  sbc hl,de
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
  call dstFcb
  ld c,22
  call dstDo
  add a,1        ; CY: FFh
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
  ld a,(Pan0+PIDX)
  ld hl,Pan1+PIDX
  cp (hl)
  call z,renew   ; the same volume
  jp act

Dollar:   DB    "$$$"
BakTyp:   DB    "BAK"

; Each stage's roles for NAME.EXT,
; NAME.BAK and NAME.$$$, two bits each:
; 0 Old, 1 New, 2 Left and 3 File. The
; check stage lists names only on the
; volume the panel listed.

Roles:    DB    $3C,$2C,$2C,$2C,$2C
  DB $10,$11,$19
RoleTx:   DB    "Old   New   Left  "
  DB "File  Check "
Stages:   DB    "check make  write "
  DB "close verify"
  DB "backuprenamedelete"
