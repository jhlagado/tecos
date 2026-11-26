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

SELBEF:

  ld hl,(CURSOR)
  ld (SELOLD),hl
  ld a,(SELSHF)
  or a
  jr z,SELCLR
  ld a,(SELON)
  or a
  ret nz
  ld (SELANC),hl
  inc a
  ld (SELON),a
  ret

; Drop the selection; its rows are drawn
; again. DE is kept.
;@ROUTINE clobbers A,carry,zero,sign,parity,halfCarry,HL

SELCLR:

  ld a,(SELON)
  or a
  ret z
  xor a
  ld (SELON),a
  push de
  ld hl,(SELLO)
  ld de,(SELHI)
  call SELDMG
  pop de
  ret

; After a move: the selection's ends,
; and the rows between the old and the
; new cursor drawn again.
;@ROUTINE clobbers A,carry,zero,sign,parity,halfCarry,DE,HL

SELAFT:

  xor a
  ld (SELSHF),a
  ld a,(SELON)
  or a
  ret z
  ld hl,(SELANC)
  ld de,(CURSOR)
  call SELORD
  ld (SELLO),hl
  ld (SELHI),de
  ld hl,(SELOLD)
  ld de,(CURSOR)

; Offsets HL to DE, either order, join
; the range whose rows are drawn again.
;@ROUTINE in DE,HL clobbers A,carry,zero,sign,parity,halfCarry,DE,HL

SELDMG:

  call SELORD
  ld a,(SELDP)
  or a
  jr z,SELDM1
  push de
  ld de,(SELDLO)
  call SELORD    ; HL the lower
  pop de
  push hl
  ld hl,(SELDHI)
  call SELORD    ; DE the higher
  pop hl

; EditorSelectionDamageSet

SELDM1:

  ld (SELDLO),hl
  ld (SELDHI),de
  ld a,1
  ld (SELDP),a
  ret

; HL the lower and DE the higher of the
; two.
;@ROUTINE in DE,HL out DE,HL clobbers A,carry,zero,sign,parity,halfCarry

SELORD:

  push hl
  or a
  sbc hl,de
  pop hl
  ret c
  ex de,hl
  ret

; Delete the selection, the cursor at
; its start. NZ when it did. DE is kept.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,HL

SELDEL:

  ld a,(SELON)
  or a
  ret z
  push de
  ld hl,(SELLO)
  ld (DOCSTA),hl
  ex de,hl
  ld hl,(SELHI)
  or a
  sbc hl,de
  ld (DOCREM),hl
  ld hl,0
  ld (DOCINS),hl
  ld (DOCINP),hl
  call DOCSPL
  pop de
  ret c          ; kept: Z and carry
  xor a
  ld (SELON),a
  ld hl,(SELLO)
  ld (CURSOR),hl
  call BUFCHA
  or 1           ; NZ, no carry
  ret

; ESC alone drops a selection, and with
; none rings as before.

SELESC:

  ld a,(SELON)
  or a
  jp z,COMUNS
  call SELCLR
  or a
  jp COMCOM

; ^C: the selection to TED.CLP, then
; dropped. ^X: to TED.CLP, then deleted.
; With none, or failing, the bell.

SELCPY:

  call SELWRI
  jp c,COMUNS
  call SELCLR
  or a
  jp COMCOM

; EditorSelectionCut

SELCUT:

  call SELWRI
  jp c,COMUNS
  call SELDEL
  or a
  jp COMCOM

; ^V: a selection is replaced by
; TED.CLP's text. No file, or no room,
; rings.

SELPST:

  call SELDEL
  call SELREA
  jp COMCOM

; The clipboard's FCB: TED.CLP on the
; load drive.
;@ROUTINE clobbers A,carry,zero,sign,parity,halfCarry,BC,DE,HL

SELFCB:

  ld hl,SELTYP
  call THOFCB
  ld a,(LDRVL)
  ld (TRAFCB),a
  ret

; Write the selection to TED.CLP, ending
; it with ^Z. Carry with no selection or
; when the card refuses.
;@ROUTINE out carry clobbers A,zero,sign,parity,halfCarry,BC,DE,HL

SELWRI:

  ld a,(SELON)
  or a
  scf
  ret z
  call SELFCB
  ld c,19        ; the old one goes
  rst $18
  call SELFCB
  ld c,22
  rst $18
  inc a
  scf
  ret z          ; the directory full
  ld de,DMA
  call SETDMA
  ld hl,(SELLO)
  ld (SELP),hl

; Fill a record from the selection.

SELWR1:

  ld de,DMA
  ld b,128

; EditorSelectionWriteByte

SELWR2:

  ld hl,(SELP)
  push de
  ld de,(SELHI)
  or a
  sbc hl,de
  pop de
  jr nc,SELWR4   ; the end: ^Z fills
  push bc
  push de
  ld hl,(SELP)
  rst $20
  pop de
  pop bc
  ld (de),a
  inc de
  ld hl,(SELP)
  inc hl
  ld (SELP),hl
  djnz SELWR2
  call SELWRR
  ret c
  jr SELWR1

; EditorSelectionWriteEnd

SELWR4:

  ld a,26

; EditorSelectionWritePad

SELWR5:

  ld (de),a
  inc de
  djnz SELWR5
  call SELWRR
  ret c
  ld c,16
  rst $18
  inc a
  scf
  ret z
  or a
  ret

; One record written: carry when not.
;@ROUTINE out carry clobbers A,zero,sign,parity,halfCarry,BC,DE,HL

SELWRR:

  ld c,21
  rst $18
  or a
  ret z
  scf
  ret

; Insert TED.CLP at the cursor, up to
; its ^Z or its last record. A CR at a
; record's end waits for the LF that
; starts the next. Carry with no file or
; no room.
;@ROUTINE out carry clobbers A,zero,sign,parity,halfCarry,BC,DE,HL

SELREA:

  call SELFCB
  ld c,15
  rst $18
  inc a
  scf
  ret z          ; no clipboard
  ld de,DMA
  call SETDMA
  xor a
  ld (SELCR),a

; EditorSelectionReadRecord

SELRE1:

  ld c,20
  rst $18
  or a
  ret nz         ; its last record
  ld hl,DMA
  ld b,128
  ld c,0

; EditorSelectionReadCount

SELRE2:

  ld a,(hl)
  cp 26
  jr z,SELRE3
  inc hl
  inc c
  djnz SELRE2

; C bytes before any ^Z; B 0 when the
; record has none.

SELRE3:

  push bc
  ld hl,DMA
  ld a,(SELCR)
  or a
  jr z,SELRE4
  xor a
  ld (SELCR),a
  ld a,c
  or a
  jr z,SELRE4
  ld a,(hl)
  cp 10
  jr nz,SELRE4   ; a CR alone is lost
  push bc
  call BUFINSNE  ; the CR and this LF
  pop bc
  jr c,SELREF
  ld hl,DMA+1
  dec c

; EditorSelectionReadInsert

SELRE4:

  ld a,c
  or a
  jr z,SELRE6
  push hl
  ld e,c
  ld d,0
  add hl,de
  dec hl
  ld a,(hl)
  pop hl
  cp 13
  jr nz,SELRE5
  pop af         ; B: 0 when no ^Z
  push af
  or a
  jr nz,SELRE5   ; the end: kept
  ld a,1
  ld (SELCR),a
  dec c
  jr z,SELRE6

; EditorSelectionReadSplice

SELRE5:

  ld (DOCINP),hl
  ld l,c
  ld h,0
  ld (DOCINS),hl
  ld hl,0
  ld (DOCREM),hl
  ld hl,(CURSOR)
  ld (DOCSTA),hl
  call DOCSPL
  jr c,SELREF
  ld hl,(CURSOR)
  ld de,(DOCINS)
  add hl,de
  ld (CURSOR),hl
  call BUFCHA

; EditorSelectionReadNext

SELRE6:

  pop bc
  ld a,b
  or a
  jp z,SELRE1    ; no ^Z yet
  or a
  ret

; EditorSelectionReadFull

SELREF:

  pop bc
  scf
  ret

; The selection in A's cell: bit 7 set
; when RENPOI is in it. C is used.
;@ROUTINE in A out A clobbers carry,zero,sign,parity,halfCarry,C,DE,HL

SELATT:

  ld c,a
  ld a,(SELON)
  or a
  jr z,SELAT1
  ld hl,(RENPOI)
  call SELIN
  jr nc,SELAT1
  ld a,c
  or $80
  ret

; EditorSelectionAttributeNone

SELAT1:

  ld a,c
  ret

; Carry when offset HL is selected.
;@ROUTINE in HL out carry clobbers A,zero,sign,parity,halfCarry,DE,HL

SELIN:

  push hl
  ld de,(SELLO)
  or a
  sbc hl,de
  pop hl
  ccf
  ret nc         ; before it
  ld de,(SELHI)
  or a
  sbc hl,de
  ret

; A selected line end: a reversed space
; after the row's text.
;@ROUTINE clobbers A,carry,zero,sign,parity,halfCarry,BC,DE,HL

SELEOL:

  ld a,(SELON)
  or a
  ret z
  ld hl,(LAYROWEN)
  ld de,(LENGTH)
  or a
  sbc hl,de
  ret nc         ; the last line's end
  ld hl,(LAYROWEN)
  call SELIN
  ret nc
  ld a,$A0
  jp RENCEL

; After Prepare: the rows of the range
; to draw again. With no damage they are
; the damage, one row and the rest after
; it; otherwise they follow it. A and B
; are Prepare's, or the new ones.
;@ROUTINE in A,B out A,B clobbers carry,zero,sign,parity,halfCarry,C,DE,HL

SELMRG:

  ld c,a
  ld a,(SELDP)
  or a
  ld a,c
  ret z
  xor a
  ld (SELDP),a
  ld a,c
  cp 3
  ret z          ; all rows anyway
  push bc
  ld hl,(SELDLO)
  call SELROW
  ld (SELX1),a
  ld hl,(SELDHI)
  call SELROW
  ld (SELX2),a
  pop bc
  ld a,1
  ld (SELXP),a
  ld a,c
  or a
  ret nz
  ld a,(SELX1)   ; no damage: its first
  ld b,a         ; row now, the rest
  inc a          ; after
  ld (SELX1),a
  ld a,1
  ret

; The row of offset HL, clamped to the
; rows shown.
;@ROUTINE in HL out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL

SELROW:

  ex de,hl
  ld c,0
  ld a,(LAYROWCO)
  ld b,a

; EditorSelectionRowLoop

SELRW1:

  ld a,c
  inc a
  cp b
  jr nc,SELRW2
  push de
  push bc
  rst $28
  pop bc
  pop de
  or a
  sbc hl,de
  jr z,SELRW3
  jr nc,SELRW2

; EditorSelectionRowNext

SELRW3:

  inc c
  jr SELRW1

; EditorSelectionRowDone

SELRW2:

  ld a,c
  ret

; After the damage's rows, the range's:
; DISROW and DISENDRO set, NC. Carry
; when none is waiting.
;@ROUTINE out A,carry clobbers zero,sign,parity,halfCarry,B

SELXTR:

  ld a,(SELXP)
  or a
  scf
  ret z
  xor a
  ld (SELXP),a
  ld a,(SELX2)
  ld b,a
  ld a,(SELX1)
  cp b
  jr z,SELXT1
  ccf
  ret c          ; nothing after the
                 ; first

; EditorSelectionExtraSet

SELXT1:

  ld (DISROW),a
  ld a,b
  inc a
  ld (DISENDRO),a
  or a
  ret

; The clipboard's type, and the state.

SELTYP:   DB    "CLP"
SELON:    DB    0
SELSHF:   DB    0
SELCR:    DB    0
SELDP:    DB    0
SELXP:    DB    0
SELX1:    DB    0
SELX2:    DB    0
SELANC:   DW    0
SELOLD:   DW    0
SELLO:    DW    0
SELHI:    DW    0
SELDLO:   DW    0
SELDHI:   DW    0
SELP:     DW    0
