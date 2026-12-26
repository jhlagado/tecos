; The fourth bank changes rows. The rows
; EdFirst on, EdRemove of them, give way
; to the line parsed, and every row
; after them moves. One pass copies the
; packed rows and their directory, so an
; edit, a new line, a deletion and a
; paste are the same change. Rows keep
; their link to the source: a fresh row
; holds slot FFFFh, a fresh definition
; tag C0h, and the row after a deletion
; the count of the original rows dropped
; before it.

; Delete the span, EdFirst and EdRemove,
; without the clipboard: the selection
; on the line after it, at or below the
; top, and none selected.

spDel:
  xor a
  ld (VwMkOn),a
  ld (VwHoff),a
  ld hl,(EdFirst)
  ld (VwSel),hl
  ld de,(VwTop)
  or a
  sbc hl,de
  jr nc,.top
  add hl,de
  ld (VwTop),hl

.top:
  ld hl,(EdRemove)
  ld a,h
  or l
  ret z
  ld hl,(EdFirst)
  call locate
  ld hl,AsLen    ; no line instead
  ld b,3         ; and AsKind, AsDefK
  call zeroB
  xor a
  ld (AsRefN),a
  ld (nmNewN),a
  call apAdd
  ret nc
  or a
  jp nz,edErr
  scf            ; the run goes on
  ret

; Replace the rows. LcOff and LcRef are
; where they start. Bank 1 jumps here
; for good. Carry and A an error, the
; project as it was.

apAdd:
  call geOrg
  jr c,.patch
  ld hl,(EdFirst)
  call geSplit
  jr c,.patch
  ld hl,(EdFirst)
  ld de,(EdRemove)
  add hl,de
  call geSplit
  jr nc,.whole

.patch:
  ld a,E_PATCH
  jp geUndo

.whole:
  xor a
  ld (rowCount),a   ; its buffer is mine
  call geFlush
  ld hl,1        ; the directory
  ld bc,CBuf
  call geDirRd
  ld hl,2
  ld bc,CBuf2
  call geDirRd
  ld hl,CBuf
  ld de,insNew   ; code that has run
  ld bc,216
  ldir

; Count what goes, then every total.

  xor a
  call geScan
  ld hl,(WkOff)
  ld de,(LcOff)
  or a
  sbc hl,de
  ld (geOld),hl
  ex de,hl
  ld hl,(PjLen)
  or a
  sbc hl,de
  ld a,(AsLen)
  call plusA
  ld (geLen),hl
  ld de,EDITEND-TARGET+1
  call cpHD
  jp nc,geFull
  ld hl,(WkRef)
  ld de,(LcRef)
  or a
  sbc hl,de
  ex de,hl
  ld hl,(PjRefs)
  or a
  sbc hl,de
  ld a,(AsRefN)
  call plusA
  ld (geRefs),hl
  ld a,h
  cp 32
  jp nc,geFull
  ld a,(AsDefK)
  add a,255
  sbc a,a
  neg            ; 1 for a definition
  ld b,a
  ld a,(AsLen)
  add a,255
  ld a,b
  adc a,0        ; and 1 for its bytes
  ld (geNew),a
  ld hl,(PjLines)
  ld de,(EdRemove)
  or a
  sbc hl,de
  call plusA
  ld (geRows),hl
  ld de,LINEMAXN+1
  call cpHD
  jr nc,geFull
  ld hl,(hotEnd)
  ld de,256      ; the most one adds
  add hl,de
  jr c,geFull
  call gePlain
  jr c,geFull
  ld a,(AsDefK)
  or a
  jr z,.once
  ld hl,(EdDefId)
  call geKd
  ld a,(hl)
  or a
  jr z,.once
  ld a,(geDup)   ; its own old row?
  or a
  jr nz,.once
  ld a,E_DUP
  jr geUndo

.once:
  call endAsk
  jr c,geUndo

; Nothing may trust the tables, the
; index or the bound fields from here
; until the last write has passed.

  xor a
  ld (IxCount),a
  ld (rowCount),a
  ld a,(RcOk)
  ld hl,insN     ; Labels stay bound, so
  or (hl)        ; Esc can walk once.
  jr z,.free
  ld (hl),1

.free:
  xor a
  ld (RcOk),a
  inc a
  ld (SESSION+131),a
  call geScan    ; and undefine
  ld hl,(geX)
  push hl
  call geKey
  pop bc
  ld a,b
  or c
  call nz,geExpr
  call geDefine
  call geFlush   ; ends with the cache
  jp geCopy      ; free for the copy

geFull:
  ld a,E_ROOM

; Undo symbol slots made for a refused
; line, in reverse order, and flush X04
; if any were written back.

geUndo:
  push af
  ld hl,nmNewN
  ld a,(hl)
  or a
  jr z,.done
  ld b,a
  ld (hl),0

.slot:
  push bc
  ld a,b
  add a,a
  ld hl,nmNew-2
  call plusA
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  call symAt
  ld b,8
  call zeroB
  call cDirty
  ld hl,(PjSyms)
  dec hl
  ld (PjSyms),hl
  pop bc
  djnz .slot
  call geFlush

.done:
  pop af
  scf
  ret

geOld:    DW    0   ; bytes dropped old
                    ; row flags the new
                    ; totals
geOldF:   DB    0
geLen:    DW    0
geRefs:   DW    0
geRows:   DW    0
geNew:    DB    0   ; rows added

; Keep a plain pair eligible on reopen,
; by the exporter's own bounds. Carry if
; it would not be.

gePlain:
  ld a,(SESSION+134)
  cp 3
  jr nz,.fits
  ld hl,(geLen)
  ld a,h
  cp 65
  jr nc,.full
  cp 32
  jr c,.stream
  ld a,(PjSyms+1)
  or a
  jr nz,.full

.stream:
  ld hl,(PjSyms)
  add hl,hl
  add hl,hl
  add hl,hl
  ld de,(geRows)
  add hl,de
  add hl,hl
  ld de,(geLen)
  add hl,de
  srl d
  rr e
  srl d
  rr e
  add hl,de
  ret c
  ld de,EDITEND-TARGET-3072-32
  call cpHD
  jr nc,.full

.fits:
  or a
  ret

.full:
  scf
  ret

; Bytes go after an ORG, so a new line
; of them above one moves below it.
; Carry if they were to replace a row
; above one.

geOrg:
  ld a,(AsLen)
  or a
  ret z
  ld hl,(LcOff)
  ld a,h
  or l
  ret nz         ; one is only here
  ld hl,(EdFirst)
  ld de,(EdRemove)
  add hl,de

.row:
  call cpLines
  ret nc
  add hl,de
  push hl
  call lnGet
  pop hl
  inc hl
  ld a,(LnLen)
  or a
  ret nz
  push hl
  call symOf
  pop hl
  jr nz,.row     ; a label or equate
  ld de,(EdRemove)
  ld a,d
  or e
  scf
  ret nz
  ld (EdFirst),hl
  push hl
  call locate
  pop hl
  jr .row

; Carry if row HL goes on with the bytes
; of the row before it: a long DS is
; rows of 255, one statement.

geSplit:
  ld a,h
  or l
  ret z
  ld de,(PjLines)
  call cpHD
  ret nc
  push hl
  dec hl
  call lnGet
  pop hl
  ld a,(LnLen)
  inc a
  ret nz
  ld a,(LnFlags)
  cp $90
  jr nz,.no
  call lnGet
  call symOf
  jr nz,.no
  ld a,(LnFlags)
  and $7F        ; short rows lose bit 7
  cp $10
  scf
  ret z

.no:
  or a
  ret

; Rows from EdFirst, EdRemove of them.
; A 0 counts, A 1 also takes away what
; they define. geX counts expressions,
; gePend the original rows dropped, with
; those dropped before them.

geScan:
  ld (geDo),a
  call geSeek
  ld hl,0
  ld (geX),hl
  ld (gePend),hl
  ld (geOrig),hl
  xor a
  ld (geDup),a
  ld hl,(EdRemove)

.row:
  ld a,h
  or l
  ret z
  push hl
  call geHead
  ld a,(LnFlags)
  ld (geOldF),a
  call geDrop
  call geBody
  call geStep
  pop hl
  dec hl
  jr .row

geDrop:
  call geKind
  jr c,.def
  ld hl,(geOrig)
  inc hl
  ld (geOrig),hl
  ld hl,(LnSym)
  ld a,h
  cp $DB
  jr nc,.row
  call geSpare   ; a label's count
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  jr .add

.row:
  ld de,$DB00
  sbc hl,de

.add:
  inc hl         ; and this row
  ld de,(gePend)
  add hl,de
  ld (gePend),hl

.def:
  ld hl,(LnSym)
  ld a,h
  cp $DB
  ret nc
  ld de,(EdDefId)
  call cpHD
  jr nz,.other
  ld a,1
  ld (geDup),a

.other:
  ld a,(geDo)
  or a
  ret z
  xor a
  call apPut
  push hl
  call geKd
  ld (hl),0
  pop hl
  call geSpare
  ld (hl),0
  inc hl
  ld (hl),0
  jp cDirty

; HL to the word of slot HL that counts
; the originals dropped before its row.

geSpare:
  call geKd
  ld e,6
  add hl,de
  ret

; HL to the kind of slot HL. DE 8.

geKd:
  call symAt
  ld de,8
  add hl,de
  ret

; Carry if the row read is fresh.

geKind:
  ld a,(LnSym+1)
  inc a
  scf
  ret z
  ld a,(geTag)
  cp $C0
  scf
  ret z
  or a
  ret

geDo:     DB    0
geDup:    DB    0
geTag:    DB    0
geX:      DW    0
gePend:   DW    0
geOrig:   DW    0

; Give the count to the next original
; row. A label keeps it in its slot; any
; other row takes it during the copy.

geKey:
  ld hl,(gePend)
  ld a,h
  or l
  ret z
  ld hl,(WkLine)
  ld de,(PjLines)
  call cpHD
  jr nc,.none
  call geSkip
  call geKind
  jr c,geKey
  ld hl,(LnSym)
  ld a,h
  cp $DB
  ret nc
  call geSpare
  ld de,(gePend)
  ld a,(hl)
  add a,e
  ld (hl),a
  inc hl
  ld a,(hl)
  adc a,d
  ld (hl),a
  call cDirty

.none:
  ld hl,0
  ld (gePend),hl
  ret

; Take BC expressions, the ones of the
; rows dropped, out of the stream that
; follows the symbols.

geExpr:
  push bc
  ld hl,0
  call geSeek0   ; geX before EdFirst
  call .limit
  ld c,(hl)
  inc hl
  ld b,(hl)
  ld (geEnd),bc
  ld a,(PjCap+1)
  rlca
  rlca
  rlca
  rlca
  add a,$0E
  ld h,a
  ld l,0
  ld bc,(geX)
  call .over
  pop bc
  push hl
  call .over
  ld b,h
  ld c,l
  pop de

.move:           ; from BC to DE
  ld hl,(geEnd)
  or a
  sbc hl,bc
  jr z,.moved
  ld h,b
  ld l,c
  call fsymAt
  ld a,(hl)
  push af
  ld h,d
  ld l,e
  call fsymAt
  pop af
  ld (hl),a
  call cDirty
  inc bc
  inc de
  jr .move

.moved:
  push de
  call .limit
  pop de
  ld (hl),e
  inc hl
  ld (hl),d
  jp cDirty

.limit:
  ld a,(PjCap+1)
  rlca
  rlca
  rlca
  rlca
  add a,$0B
  ld h,a
  ld l,4
  jp fsymAt

.over:           ; BC entries from HL
  ld a,b
  or c
  ret z
  push hl
  call fsymAt
  ld a,(hl)
  pop hl
  inc hl
  call plusA
  dec bc
  jr .over

geEnd:    DW    0

; The slot of the new definition.

geDefine:
  ld a,(AsDefK)
  or a
  ret z
  dec a
  ld a,(AsDefS)
  jr nz,.equate
  ld hl,(LcOff)
  inc h          ; COM at 0100h
  ld (AsDefV),hl
  xor a
  ld (AsDefS),a
  ld a,ST_DEF+ST_LABEL
  jr .state

.equate:
  add a,a
  add a,a
  or ST_DEF

.state:
  ld hl,(EdDefId)
  push hl
  ld de,(AsDefV)
  call apValue
  pop hl
  call geKd
  ex de,hl
  ld a,(AsDefK)
  ld (de),a
  inc de
  ld hl,AsDefS
  ld bc,3
  ldir
  jp cDirty

; The copy. The cache is empty, so its
; four buffers take the records written:
; what is added can put them two ahead
; of the reader, and a record goes to
; the file only once it has been read.

geCopy:
  call geSeek
  ld hl,(geIn)
  ld (geOut),hl
  ld a,l
  and $80
  ld l,a
  ld (geDone),hl
  ld a,(geOut)
  and 127
  jr z,.clean
  ld a,F_RREAD   ; what comes before
  call geRec

.clean:
  ld hl,(EdFirst)
  ld de,127
  add hl,de
  add hl,hl
  ld a,h         ; the blocks kept
  ld (CkN),a
  ld bc,(EdRemove)

.drop:
  ld a,b
  or c
  jr z,.dropped
  push bc
  call geHead
  call geBody
  pop bc
  dec bc
  jr .drop

.dropped:
  ld a,1
  ld (geMode),a
  ld a,(AsDefK)
  or a
  jr z,.bytes
  ld hl,0
  ld (LnLen),hl  ; and LnFlags
  ld hl,(EdDefId)
  ld a,$C0
  call geFresh
  call geStep

.bytes:
  ld a,(AsLen)
  or a
  jr z,.rest
  ld (LnLen),a
  ld b,a
  ld a,(AsKind)
  rlca
  rlca
  rlca
  rlca
  ld hl,AsRefN
  or (hl)
  ld (LnFlags),a
  ld c,a
  and $CE        ; short for up to six
  jr nz,.long    ; bytes and one field
  ld a,b
  cp 7
  jr nc,.long
  bit 0,c
  ld a,c
  jr z,.tag
  add a,7        ; bit 0 to bit 3

.tag:
  or b
  jr .head

.long:
  ld a,255

.head:
  ld hl,NONE
  call geFresh
  call geFields
  call geStep

.rest:
  ld hl,(WkLine)
  ld de,(geRows)
  call cpHD
  jr nc,.done
  call geHead
  ld hl,(gePend)
  ld a,h
  or l
  jr z,.keep
  call geKind
  jr c,.keep
  ld hl,(LnSym)
  ld de,(gePend)
  add hl,de
  ld (LnSym),hl
  ld hl,0
  ld (gePend),hl

.keep:
  call gePutH
  call geBody
  call geStep
  jr .rest

.done:
  ld hl,(geOut)
  ld (hotEnd),hl
  ld hl,$FFFF    ; nothing to wait for
  ld (geIn),hl

.pad:
  ld a,(geOut)
  and 127
  jr z,.padded
  xor a
  call gePut
  jr .pad

.padded:
  call geWrite

; The header and the directory.

  ld hl,(geRows)
  ld (PjLines),hl
  ld (rowHead),hl
  ld hl,(geRefs)
  ld (PjRefs),hl
  ld (rowHead+2),hl
  ld hl,(rowHead+7)
  ld de,(geOrig)
  or a
  sbc hl,de
  ld (rowHead+7),hl
  ld hl,CBuf
  ld b,128
  call zeroB
  ld hl,rowHead
  ld de,CBuf
  ld bc,10
  ldir
  ld hl,insNew
  ld de,CBuf2
  ld bc,216
  ldir
  ld hl,0
  ld bc,CBuf

.head3:
  ld de,Fcbs+72
  ld a,F_RWRITE
  call apIo
  push hl
  ld hl,128
  add hl,bc
  ld b,h
  ld c,l
  pop hl
  inc hl
  ld a,l
  cp 3
  jr nz,.head3

; Then memory: the bytes after the edit,
; the labels above it and the new bytes.

  ld hl,(LcOff)
  inc h
  ld a,(AsLen)
  push hl
  call plusA
  ex (sp),hl     ; where they go
  ld de,(geOld)
  add hl,de
  push hl        ; where they are
  ld hl,(PjLen)
  ld bc,(LcOff)
  or a
  sbc hl,bc
  sbc hl,de
  ld b,h
  ld c,l
  pop hl
  pop de
  call cpHD
  jr z,.moved
  push hl
  push de
  jr nc,.down
  ld a,b
  or c
  jr z,.gone
  add hl,bc
  dec hl
  ex de,hl
  add hl,bc
  dec hl
  ex de,hl
  lddr
  jr .gone

.down:
  ld a,b
  or c
  jr z,.gone
  ldir

.gone:
  pop hl
  pop de
  call geShift

.moved:
  ld hl,(geLen)
  ld de,(PjLen)
  ld (PjLen),hl
  call cpHD
  jr nz,.pts
  ld hl,(EdRemove)
  dec hl
  ld a,h
  or l
  jr nz,.pts
  ld a,(AsKind)
  rlca
  rlca
  rlca
  rlca
  ld hl,geOldF
  xor (hl)
  and $70
  jr z,.nopts

.pts:
  call clearPts

.nopts:
  ld a,(AsLen)
  or a
  jr z,.set
  ld c,a
  ld b,0
  ld de,(LcOff)
  inc d
  ld hl,AsBytes
  ldir

.set:
  ld a,(geNew)   ; Select the bytes, not
  cp 2           ; their label.
  jr nz,.line
  ld hl,(EdFirst)
  inc hl
  ld (EdFirst),hl

.line:
  or a
  ret

; Labels at DE or above move by HL less
; DE. With nothing dropped, one at DE
; itself may be before the edit; Esc
; walks twice when a label was not.

geShift:
  or a
  sbc hl,de
  ld (geBy),hl
  ld hl,(geOld)
  ld a,h
  or l
  jr z,.from
  dec de

.from:
  ld (geAt),de
  ld hl,0

.slot:
  push hl
  call stGet
  cp ST_DEF+ST_LABEL
  jr nz,.next
  call vtGet     ; HL at the high byte
  push hl
  ld hl,(geAt)
  or a
  sbc hl,de
  ld hl,(geBy)
  jr c,.move
  ld hl,0

.move:
  add hl,de
  ex de,hl
  pop hl
  ld (hl),d
  dec hl
  ld (hl),e

.next:
  pop hl
  inc hl
  ld a,(PjCap+1)
  cp h
  jr nz,.slot
  ret

geBy:     DW    0
geAt:     DW    0
geMode:   DB    0   ; 1 copies next to
                    ; read next to write
                    ; not in the file
geIn:     DW    0
geOut:    DW    0
geDone:   DW    0

; The reader at row EdFirst, by its
; block's start, or (geSeek0) from the
; block of row HL. The cursor WkLine
; steps with it.

geSeek:
  ld hl,(EdFirst)

geSeek0:
  xor a
  ld (geMode),a
  ld de,0
  ld (geX),de
  ld a,l
  and 127
  jr nz,.block
  ld de,(PjLines)
  call cpHD
  jr nz,.block
  ld (WkLine),hl    ; a block to come
  ld hl,(PjLen)
  ld (WkOff),hl
  ld hl,(PjRefs)
  ld (WkRef),hl
  ld hl,(hotEnd)
  jr .at

.block:
  add hl,hl
  ld a,h
  push af
  call ckByte
  ld de,WkLine
  ld bc,CKSZ
  ldir
  pop af
  call geDir
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a

.at:
  ld (geIn),hl
  ld a,l
  and 127
  call nz,geLoad

.skip:
  ld hl,(WkLine)
  ld de,(EdFirst)
  call cpHD
  ret nc
  call geSkip
  jr .skip

; Read one row, and step the cursor.

geSkip:
  call geHead
  call geBody

geStep:
  ld hl,WkLine
  jp lnStep

; HL to the directory's entry A.

geDir:
  ld l,a
  add a,a
  add a,l
  ld hl,insNew
  jp plusA

; A row's length, flags and slot, DB00h
; for none.

geHead:
  call geGet
  ld (geTag),a
  ld c,a
  inc a
  jr z,.long
  ld a,c
  and 7
  ld (LnLen),a
  ld a,c
  and $B0
  bit 3,c
  jr z,.flags
  inc a

.flags:
  ld (LnFlags),a
  bit 6,c
  jr .slot

.long:
  call geGet
  ld (LnLen),a
  call geGet
  ld (LnFlags),a
  call geGet
  or a

.slot:
  ld de,$DB00
  jr z,.none
  call geGet
  ld e,a
  call geGet
  ld d,a

.none:
  ld (LnSym),de
  ret

; A fresh row: its tag A and slot HL.

geFresh:
  ld (geTag),a
  ld (LnSym),hl

; Write the row's head, after noting it
; in the directory and the checkpoints
; if it starts a block.

gePutH:
  ld hl,(WkLine)
  ld a,l
  and 127
  jr nz,.head
  add hl,hl
  ld a,h
  push af
  call geDir
  ld de,(geOut)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld (hl),0
  pop af
  call ckByte
  ex de,hl
  ld hl,WkLine
  ld bc,CKSZ
  ldir
  ld hl,CkN
  inc (hl)

.head:
  ld hl,(LnSym)
  ld de,$DB00
  or a
  sbc hl,de
  ld b,0
  jr z,.none
  ld b,$40

.none:
  ld a,(geTag)
  inc a
  jr z,.long
  dec a
  and $BF
  or b
  call gePut
  jr .slot

.long:
  dec a
  call gePut
  ld a,(LnLen)
  call gePut
  ld a,(LnFlags)
  call gePut
  ld a,b
  rlca
  rlca
  call gePut

.slot:
  ld a,b
  or a
  ret z
  ld hl,LnSym
  ld b,2

geBytes:
  ld a,(hl)
  call gePut
  inc hl
  djnz geBytes
  ret

; The row's fields: read, and copied in
; copy mode.

geBody:
  ld a,(LnFlags)
  and 15
  ret z
  ld b,a

.field:
  push bc
  call geMove
  ld b,2         ; tag and slot
  inc a
  jr nz,.bytes
  ld b,8

.bytes:
  call geMove
  ld c,a
  ld a,b
  cp 5           ; the form
  jr nz,.next
  ld a,c
  cp 6
  jr nz,.next
  ld hl,(geX)
  inc hl
  ld (geX),hl

.next:
  djnz .bytes
  pop bc
  djnz .field
  ret

; The new line's fields from AsRefs.

geFields:
  ld a,(AsRefN)
  or a
  ret z
  ld b,a
  ld hl,AsRefs

.field:
  push bc
  push hl
  ld a,(hl)
  cp 16
  jr nc,.full
  ld c,a
  inc hl
  ld a,(hl)
  rlca
  rlca
  rlca
  rlca
  or c
  ld c,a
  inc hl
  inc hl
  ld a,(hl)
  dec a
  jr nz,.full
  ld a,c
  inc hl
  ld b,2
  jr .put

.full:
  pop hl
  push hl
  ld a,255
  ld b,8

.put:
  call gePut
  call geBytes
  pop hl
  ld bc,REFSZ
  add hl,bc
  pop bc
  djnz .field
  ret

; A, the next byte of the rows, written
; again in copy mode. Keeps B and DE.

geMove:
  call geGet
  ld c,a
  ld a,(geMode)
  or a
  ld a,c
  jr nz,gePut
  ret

; A, the next byte. Keeps the rest.

geGet:
  push hl
  ld hl,(geIn)
  ld a,l
  and 127
  call z,geLoad
  inc hl
  ld (geIn),hl
  ld hl,rowBuf
  add a,l
  ld l,a
  jr nc,.byte
  inc h

.byte:
  ld a,(hl)
  pop hl
  ret

; The record of byte HL to rowBuf. Keeps
; all but flags.

geLoad:
  push hl
  push de
  push bc
  push af
  call geNum
  ld de,Fcbs+36
  ld bc,rowBuf
  ld a,F_RREAD
  call apIo
  pop af
  pop bc
  pop de
  pop hl
  ret

; HL divided by 128.

geNum:
  add hl,hl
  ld l,h
  ld h,0
  rl h
  ret

; Append A. Keeps all but flags.

gePut:
  push hl
  push de
  push af
  ld hl,(geOut)
  push hl
  ld a,h
  and 1
  ld h,a
  ld de,CBuf
  add hl,de
  pop de
  inc de
  ld (geOut),de
  pop af
  ld (hl),a
  push af
  ld a,e
  and 127
  call z,geWrite
  pop af
  pop de
  pop hl
  ret

; Write each full record the reader has
; left behind.

geWrite:
  ld hl,(geDone)
  ld de,(geIn)
  call cpHD
  ret nc         ; not read yet
  ld de,128
  add hl,de
  ex de,hl
  ld hl,(geOut)
  call cpHD
  ret c          ; not full yet
  push de
  ld hl,(geDone)
  ld a,F_RWRITE
  call geRec
  pop hl
  ld (geDone),hl
  jr geWrite

; Transfer the record of byte HL between
; the rows and its buffer. A the call.

geRec:
  push bc
  push af
  ld a,h
  and 1
  ld d,a
  ld e,l
  push hl
  ld hl,CBuf
  add hl,de
  ld b,h
  ld c,l
  pop hl
  call geNum
  pop af
  ld de,Fcbs+36
  call apIo
  pop bc
  ret

geDirRd:
  ld de,Fcbs+72
  ld a,F_RREAD

; Transfer A on record HL of the file at
; DE by BC, until it succeeds. Keeps
; BC, DE and HL.

apIo:
  push hl
  push de
  push bc
  push af
  call recIo
  jr nc,.ok
  call ioAsk
  pop af
  pop bc
  pop de
  pop hl
  jr apIo

.ok:
  pop af
  pop bc
  pop de
  pop hl
  ret

; Write every changed slot back, and
; leave the cache empty.

geFlush:
  ld b,0

.slot:
  push bc
  call cBack
  pop bc
  inc b
  ld a,b
  cp CACHEN
  jr nz,.slot
  jp cClear

apValue:
  call apPut
  call vtAt
  ld (hl),e
  inc hl
  ld (hl),d
  ret

; Store A. Preserve ordinary registers.

apPut:
  push hl
  push bc
  push af
  bit 2,a        ; negative equate
  jr z,.bank
  ld a,2

.bank:
  call stAt
  ld c,$FC
  jr .test

.shift:
  rlca
  rlca
  rlc c
  rlc c

.test:
  djnz .shift
  ld b,a
  ld a,(hl)
  and c
  or b
  ld (hl),a
  pop af
  pop bc
  pop hl
  ret
