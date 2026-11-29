; The selection and the clipboard. Shift
; with a move key holds the cursor's
; place as the anchor and moves; the
; selection is the text between them.
; Selected cells render reversed (bit 7)
; and a selected line end as a reversed
; space. A move without Shift, ESC, Find
; or Replace drops it; typing, Enter and
; the deletions replace it. ^C copies it
; to TED.CLP on TED's load drive, ^X
; cuts it, ^V pastes the file at the
; cursor. TED.CLP is plain text with a
; ^Z after the last byte.

; Before a move: hold the anchor when
; Shift starts a selection, or drop the
; selection on a plain move. E is kept.
;@ROUTINE clobbers A,carry,zero,sign,parity,halfCarry,HL

selBef:

  ld hl,(Cursor)
  ld (SelOld),hl
  ld a,(SelShf)
  or a
  jr z,selClr
  ld a,(SelOn)
  or a
  ret nz
  ld (SelAnc),hl
  inc a
  ld (SelOn),a
  ret

; Drop the selection; its rows are drawn
; again. DE is kept.
;@ROUTINE clobbers A,carry,zero,sign,parity,halfCarry,HL

selClr:

  ld a,(SelOn)
  or a
  ret z
  xor a
  ld (SelOn),a
  push de
  ld hl,(SelLo)
  ld de,(SelHi)
  call selDmg
  pop de
  ret

; After a move: the selection's ends,
; and the rows between the old and the
; new cursor drawn again.
;@ROUTINE clobbers A,carry,zero,sign,parity,halfCarry,DE,HL

selAft:

  xor a
  ld (SelShf),a
  ld a,(SelOn)
  or a
  ret z
  ld hl,(SelAnc)
  ld de,(Cursor)
  call selOrd
  ld (SelLo),hl
  ld (SelHi),de
  ld hl,(SelOld)
  ld de,(Cursor)

; Offsets HL to DE, either order, join
; the range whose rows are drawn again.
;@ROUTINE in DE,HL clobbers A,carry,zero,sign,parity,halfCarry,DE,HL

selDmg:

  call selOrd
  ld a,(SelDp)
  or a
  jr z,.dm1
  push de
  ld de,(SelDlo)
  call selOrd    ; HL the lower
  pop de
  push hl
  ld hl,(SelDhi)
  call selOrd    ; DE the higher
  pop hl

; EditorSelectionDamageSet

.dm1:

  ld (SelDlo),hl
  ld (SelDhi),de
  ld a,1
  ld (SelDp),a
  ret

; HL the lower and DE the higher of the
; two.
;@ROUTINE in DE,HL out DE,HL clobbers A,carry,zero,sign,parity,halfCarry

selOrd:

  push hl
  or a
  sbc hl,de
  pop hl
  ret c
  ex de,hl
  ret

; Delete the selection, the cursor at
; its start. NZ when it did. DE is kept.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,HL,IX

selDel:

  ld a,(SelOn)
  or a
  ret z
  push de
  ld hl,(SelLo)
  ld (DocSta),hl
  ex de,hl
  ld hl,(SelHi)
  or a
  sbc hl,de
  ld (DocRem),hl
  ld hl,0
  ld (DocIns),hl
  ld (DocInp),hl
  call docSpl
  pop de
  ret c          ; kept: Z and carry
  xor a
  ld (SelOn),a
  ld hl,(SelLo)
  ld (Cursor),hl
  call bufCha
  or 1           ; NZ, no carry
  ret

; ESC alone drops a selection, and with
; none rings as before.

selEsc:

  ld a,(SelOn)
  or a
  jp z,comUns
  call selClr
  or a
  jp comCom

; ^C: the selection to TED.CLP, then
; dropped. ^X: to TED.CLP, then deleted.
; With none, or failing, the bell.

selCpy:

  call selWri
  jp c,comUns
  call selClr
  or a
  jp comCom

; EditorSelectionCut

selCut:

  call selWri
  jp c,comUns
  call selDel
  or a
  jp comCom

; ^V: a selection is replaced by
; TED.CLP's text. No file, or no room,
; rings.

selPst:

  call selRea
  jp comCom

; The clipboard's Fcb: TED.CLP on the
; load drive.
;@ROUTINE clobbers A,carry,zero,sign,parity,halfCarry,BC,DE,HL

selFcb:

  ld hl,SelTyp
  call thoFcb
  ld a,(LdrVl)
  ld (TraFcb),a
  ret

; Write the selection to TED.CLP, ending
; it with ^Z. Carry with no selection or
; when the card refuses.
;@ROUTINE out carry clobbers A,zero,sign,parity,halfCarry,BC,DE,HL

selWri:

  ld a,(SelOn)
  or a
  scf
  ret z
  call selFcb
  ld c,19        ; the old one goes
  rst $18
  call selFcb
  ld c,22
  rst $18
  inc a
  scf
  ret z          ; the directory full
  ld de,Dma
  call setDma
  ld hl,(SelLo)
  ld (SelP),hl

; Fill a record from the selection.

.wr1:

  ld de,Dma
  ld b,128

; EditorSelectionWriteByte

.wr2:

  ld hl,(SelP)
  push de
  ld de,(SelHi)
  or a
  sbc hl,de
  pop de
  jr nc,.wr4     ; the end: ^Z fills
  push bc
  push de
  ld hl,(SelP)
  rst $20
  pop de
  pop bc
  jr c,.abort    ; no byte to copy
  ld (de),a
  inc de
  ld hl,(SelP)
  inc hl
  ld (SelP),hl
  djnz .wr2
  call savWriRe
  jr c,.abort
  jr .wr1

; EditorSelectionWriteEnd

.wr4:

  ld a,26

; EditorSelectionWritePad

.wr5:

  ld (de),a
  inc de
  djnz .wr5
  call savWriRe
  jr c,.abort
  ld c,16
  rst $18
  inc a
  jr z,.drop
  or a
  ret

; Discard a partial clipboard. Cut
; keeps the selection on this return.

.abort:

  ld c,16
  rst $18

.drop:

  call selFcb
  ld c,19
  rst $18
  scf
  ret

; Insert TED.CLP at the cursor, up to
; its ^Z or its last record. A CR at a
; record's end waits for the LF that
; starts the next. Carry with no file or
; no room.
;@ROUTINE out carry clobbers A,zero,sign,parity,halfCarry,BC,DE,HL,IX

selRea:

  call selFcb
  ld c,15
  rst $18
  inc a
  scf
  ret z          ; keep the selection
  ld de,Dma
  call setDma
  xor a
  ld (SelCr),a

; EditorSelectionReadRecord

.re1:

  ld c,20
  rst $18
  or a
  jr z,.read
  dec a
  ret z          ; no record to paste
  scf            ; returning disk error
  ret

.read:

  call selDel    ; first readable record
  ret c
  ld hl,Dma
  ld b,128
  ld c,0

; EditorSelectionReadCount

.re2:

  ld a,(hl)
  cp 26
  jr z,.re3
  inc hl
  inc c
  djnz .re2

; C bytes before any ^Z; B 0 when the
; record has none.

.re3:

  push bc
  ld hl,Dma
  ld a,(SelCr)
  or a
  jr z,.re4
  xor a
  ld (SelCr),a
  ld a,c
  or a
  jr z,.re4
  ld a,(hl)
  cp 10
  jr nz,.re4     ; a CR alone is lost
  push bc
  call bufInsNe  ; the CR and this LF
  pop bc
  jr c,.reF
  ld hl,Dma+1
  dec c

; EditorSelectionReadInsert

.re4:

  ld a,c
  or a
  jr z,.re6
  push hl
  ld e,c
  ld d,0
  add hl,de
  dec hl
  ld a,(hl)
  pop hl
  cp 13
  jr nz,.re5
  pop af         ; B: 0 when no ^Z
  push af
  or a
  jr nz,.re5     ; the end: kept
  ld a,1
  ld (SelCr),a
  dec c
  jr z,.re6

; EditorSelectionReadSplice

.re5:

  ld (DocInp),hl
  ld l,c
  ld h,0
  ld (DocIns),hl
  ld hl,0
  ld (DocRem),hl
  ld hl,(Cursor)
  ld (DocSta),hl
  call docSpl
  jr c,.reF
  ld hl,(Cursor)
  ld de,(DocIns)
  add hl,de
  ld (Cursor),hl
  call bufCha

; EditorSelectionReadNext

.re6:

  pop bc
  ld a,b
  or a
  jp z,.re1      ; no ^Z yet
  or a
  ret

; EditorSelectionReadFull

.reF:

  pop bc
  scf
  ret

; The selection in A's cell: bit 7 set
; when RenPoi is in it. C is used.
;@ROUTINE in A out A clobbers carry,zero,sign,parity,halfCarry,C,DE,HL

selAtt:

  ld c,a
  ld a,(SelOn)
  or a
  jr z,.at1
  ld hl,(RenPoi)
  call selIn
  jr nc,.at1
  ld a,c
  or $80
  ret

; EditorSelectionAttributeNone

.at1:

  ld a,c
  ret

; Carry when offset HL is selected.
;@ROUTINE in HL out carry clobbers A,zero,sign,parity,halfCarry,DE,HL

selIn:

  push hl
  ld de,(SelLo)
  or a
  sbc hl,de
  pop hl
  ccf
  ret nc         ; before it
  ld de,(SelHi)
  or a
  sbc hl,de
  ret

; A selected line end: a reversed space
; after the row's text.
;@ROUTINE clobbers A,carry,zero,sign,parity,halfCarry,BC,DE,HL

selEol:

  ld a,(SelOn)
  or a
  ret z
  ld hl,(LayRowEn)
  ld de,(Length)
  or a
  sbc hl,de
  ret nc         ; the last line's end
  ld hl,(LayRowEn)
  call selIn
  ret nc
  ld a,$A0
  jp renCel

; After Prepare: the rows of the range
; to draw again. With no damage they are
; the damage, one row and the rest after
; it; otherwise they follow it. A and B
; are Prepare's, or the new ones.
;@ROUTINE in A,B out A,B clobbers carry,zero,sign,parity,halfCarry,C,DE,HL

selMrg:

  ld c,a
  ld a,(SelDp)
  or a
  ld a,c
  ret z
  xor a
  ld (SelDp),a
  ld a,c
  cp 3
  ret z          ; all rows anyway
  push bc
  ld hl,(SelDlo)
  call selRow
  ld (SelX1),a
  ld hl,(SelDhi)
  call selRow
  ld (SelX2),a
  pop bc
  ld a,1
  ld (SelXp),a
  ld a,c
  or a
  ret nz
  ld a,(SelX1)   ; no damage: its first
  ld b,a         ; row now, the rest
  inc a          ; after
  ld (SelX1),a
  ld a,1
  ret

; The row of offset HL, clamped to the
; rows shown.
;@ROUTINE in HL out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL

selRow:

  ex de,hl
  ld c,0
  ld a,(LayRowCo)
  ld b,a

; EditorSelectionRowLoop

.rw1:

  ld a,c
  inc a
  cp b
  jr nc,.rw2
  push de
  push bc
  rst $28
  pop bc
  pop de
  or a
  sbc hl,de
  jr z,.rw3
  jr nc,.rw2

; EditorSelectionRowNext

.rw3:

  inc c
  jr .rw1

; EditorSelectionRowDone

.rw2:

  ld a,c
  ret

; After the damage's rows, the range's:
; DisRow and DisEndRo set, NC. Carry
; when none is waiting.
;@ROUTINE out A,carry clobbers zero,sign,parity,halfCarry,B

selXtr:

  ld a,(SelXp)
  or a
  scf
  ret z
  xor a
  ld (SelXp),a
  ld a,(SelX2)
  ld b,a
  ld a,(SelX1)
  cp b
  jr z,.xt1
  ccf
  ret c          ; nothing after the
                 ; first

; EditorSelectionExtraSet

.xt1:

  ld (DisRow),a
  ld a,b
  inc a
  ld (DisEndRo),a
  or a
  ret

; The clipboard's type, and the state.

SelTyp:   DB    "CLP"
SelOn:    DB    0
SelShf:   DB    0
SelCr:    DB    0
SelDp:    DB    0
SelXp:    DB    0
SelX1:    DB    0
SelX2:    DB    0
SelAnc:   DW    0
SelOld:   DW    0
SelLo:    DW    0
SelHi:    DW    0
SelDlo:   DW    0
SelDhi:   DW    0
SelP:     DW    0
