; One synchronous layout of up to 23
; text rows. Flags bit0=boundaries
; valid, bit1=cursor column valid.
; Tagged anchors store near-left offsets
; or exact short-line end columns. No
; terminal or BDOS calls occur here.
; The presenter writes screen output
; and tracks the shown state.
; EditorLayoutCodeStart

layCodSt:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry
; EditorLayoutReset

layRes:

  ld a,(LayFla)
  and 4
  ld (LayFla),a
  xor a
  ld (LayRowCo),a
  ret

; Invalidate the cached absolute
; top-line number when an accepted edit
; at or before Top can shift the byte
; offset of the viewport. This includes
; ordinary character edits: even without
; a newline, changing the document
; length moves every later newline
; relative to the unchanged Top offset.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorLayoutCheckTopLine

layTopch:

  ld a,(DocPenCh)
  or a
  ret z
  cp 2
  jr nc,layTopIn
  ld hl,(DocChaSt)
  ld de,(Top)
  or a
  sbc hl,de
  jr c,layTopIn
  jr z,layTopIn
  ret

; EditorLayoutTopLineInvalidate

layTopIn:

  ld a,(LayFla)
  and $FB
  ld (LayFla),a
  ret

; Count LF bytes in the half-open
; logical range HL..DE. The caller
; supplies line-aligned endpoints; the
; returned BC is the number of line
; transitions. The document byte reader
; preserves BC, so this remains a
; read-only cache operation even while
; the gap is elsewhere in the arena.
;@ROUTINE in DE,HL out BC clobbers A,DE,HL
; EditorLayoutCountLines

layCount:

  ld (ScratchA),hl
  ld (ScratchB),de
  ld bc,0

; EditorLayoutCountLinesLoop

layCtlo:

  ld hl,(ScratchA)
  ld de,(ScratchB)
  or a
  sbc hl,de
  ret z
  ld hl,(ScratchA)
  rst $20
  jr c,layCten
  cp 10
  jr nz,layCtnx
  inc bc

; EditorLayoutCountLinesNext

layCtnx:

  ld hl,(ScratchA)
  inc hl
  ld (ScratchA),hl
  jr layCtlo

; EditorLayoutCountLinesEnd

layCten:

  ret

; Refresh the cached zero-based line
; number for Top. A valid cache permits
; counting only the crossed range. A
; cold or invalid cache requires a count
; from the document's start once.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorLayoutUpdateTopLine

layTopup:

  ld a,(LayFla)
  and 4
  jr nz,layTopVa
  ld hl,0
  ld de,(Top)
  call layCount
  ld (LayTopLi),bc
  jr layTopSe

; EditorLayoutTopLineValid

layTopVa:

  ld hl,(Top)
  ld de,(LayOriTo)
  or a
  sbc hl,de
  jr z,layTopSe
  jr c,layTopBa
  ld hl,(LayOriTo)
  ld de,(Top)
  call layCount
  ld hl,(LayTopLi)
  add hl,bc
  ld (LayTopLi),hl
  jr layTopSe

; EditorLayoutTopLineBackward

layTopBa:

  ld hl,(Top)
  ld de,(LayOriTo)
  call layCount
  ld hl,(LayTopLi)
  or a
  sbc hl,bc
  ld (LayTopLi),hl

; EditorLayoutTopLineSet

layTopSe:

  ld a,(LayFla)
  or 4
  ld (LayFla),a
  ret

; Read boundary[A],
; A=0..23. BC survives.
;@ROUTINE in A out A,HL clobbers carry,zero,sign,parity,halfCarry,DE
; EditorLayoutBoundary

; RST 5's slot holds ADD A,A, LD E,A
; and LD D,0, then jumps here.

layBou1:
  ld hl,LayBou
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  ret

; Address of the three-byte anchor for
; row A=0..22. BC survives.
;@ROUTINE in A out A,HL clobbers carry,zero,sign,parity,halfCarry,DE
; EditorLayoutAnchorAddress

layAncAd:

  ld e,a
  add a,a
  add a,e
  ld e,a
  ld d,0
  ld hl,LayAnc
  add hl,de
  ret

; Cache lookup: HL logical offset -> HL
; line start, A row, carry clear on hit.
; Miss preserves input HL with carry
; set. BC survives every path.
;@ROUTINE in HL out A,HL,carry,zero clobbers sign,parity,halfCarry,DE
; EditorLayoutFindLine

layFinLi:

  ld a,(DocPenCh)
  or a
  jr nz,layFinIm

; EditorLayoutFindOldLine

layFinOl:

  push bc
  ld (LayScaPo),hl
  ld a,(LayFla)
  and 1
  jr z,layFinMi
  xor a
  ld (LayInd),a

; EditorLayoutFindLoop

layFinLo:

  ld a,(LayInd)
  rst $28
  ld de,(LayScaPo)
  or a
  sbc hl,de
  jr c,layFinNe
  jr nz,layFinMi

; EditorLayoutFindNextBound

layFinNe:

  ld a,(LayInd)
  inc a
  rst $28
  ld de,(LayScaPo)
  or a
  sbc hl,de
  jr c,layFinAd
  jr nz,layFinHi

; Equal next-boundary belongs to the
; following logical line.

  ld a,(LayInd)
  inc a
  ld b,a
  ld a,(LayRowCo)
  cp b
  jr nz,layFinAd
  ld a,(LayInd)
  rst $28
  ld de,(LayScaPo)
  or a
  sbc hl,de
  jr z,layFinHi
  ld hl,(LayScaPo)
  dec hl
  rst $20
  cp 10
  jr z,layFinMi
  jr layFinHi

; EditorLayoutFindAdvance

layFinAd:

  ld a,(LayInd)
  inc a
  ld (LayInd),a
  ld b,a
  ld a,(LayRowCo)
  cp b
  jr nz,layFinLo

; EditorLayoutFindMiss

layFinMi:

  ld hl,(LayScaPo)
  pop bc

; EditorLayoutFindImmediateMiss

layFinIm:

  scf
  ret

; EditorLayoutFindHit

layFinHi:

  ld a,(LayInd)
  rst $28
  ld a,(LayInd)
  pop bc
  or a
  ret

; Cached next-line lookup. Z means cache
; hit, carry then indicates logical EOF.
; NZ means miss and the caller must use
; its raw scan; BC survives.
;@ROUTINE in HL out A,HL,carry,zero clobbers sign,parity,halfCarry,DE
; EditorLayoutNextLine

layNexLi:

; EOF is already the final empty line
; when the document ends in LF. Its
; preceding LF does not create another
; line beyond this offset.

  ld de,(Length)
  push hl
  or a
  sbc hl,de
  pop hl
  jr c,layNexLo
  jr nz,layNexMi
  jr layNexEn

; EditorLayoutNextLookup

layNexLo:

  call layFinLi
  jr c,layNexMi
  inc a
  rst $28
  push hl
  ld de,(Length)
  or a
  sbc hl,de
  pop hl
  jr nz,layNexHi
  ld a,h
  or l
  jr z,layNexEn
  push hl
  dec hl
  rst $20
  cp 10
  pop hl
  jr nz,layNexEn

; EditorLayoutNextHit

layNexHi:

  xor a
  ret

; EditorLayoutNextEnd

layNexEn:

  xor a
  scf
  ret

; EditorLayoutNextMiss

layNexMi:

  ld a,1
  or a
  ret

; Set scan column to scan column+one
; character's visual width, A=byte.
;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,HL
; EditorLayoutAdvanceColumn

layAdvCo:

  cp 9
  ld hl,(LayScaCo)
  jr z,layAdvTa
  inc hl
  ld (LayScaCo),hl
  ld a,h
  or l
  ret nz
  jr layAdvCa

; EditorLayoutAdvanceTab

layAdvTa:

  call navNexTa
  ld (LayScaCo),hl
  ret nc

; EditorLayoutAdvanceCarry

layAdvCa:

  ld a,(LayScaCo+2)
  inc a
  ld (LayScaCo+2),a
  ret

; Compare full scan column against
; current horizontal origin.
; Carry=column<H.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorLayoutCompareHorizontal

layComHo:

  ld a,(HorHig)
  ld d,a
  ld a,(LayScaCo+2)
  cp d
  ret nz
  ld hl,(LayScaCo)
  ld de,(Hor)
  or a
  sbc hl,de
  ret

; Return row A's anchor in HL and its
; 24-bit column in A:DE. Carry means
; blank. RowEnd is the logical content
; end excluding LF/CRLF. The anchor is
; normalised to current Horizontal;
; Prepare updates every row before
; publishing OriginH.
;@ROUTINE in A out A,HL,DE,carry,zero clobbers sign,parity,halfCarry,BC
; EditorLayoutGetRow

layGetRo:

  ld (LayInd),a
  ld b,a
  ld a,(LayRowCo)
  cp b
  jp z,layBlaAb
  jp c,layBlaAb
  ld a,b
  rst $28
  ld (ScratchA),hl
  ld a,(LayInd)
  inc a
  rst $28
  ld (LayRowEn),hl
  ld de,(ScratchA)
  or a
  sbc hl,de
  jr z,layEndRe
  ld hl,(LayRowEn)
  dec hl
  push hl
  rst $20
  pop hl
  cp 10
  jr nz,layEndRe
  ld (LayRowEn),hl
  ld de,(ScratchA)
  or a
  sbc hl,de
  jr z,layEndRe
  ld hl,(LayRowEn)
  dec hl
  push hl
  rst $20
  pop hl
  cp 13
  jr nz,layEndRe
  ld (LayRowEn),hl

; EditorLayoutEndReady

layEndRe:

  ld a,(LayInd)
  call layAncAd
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld a,(hl)
  cp $FF
  jr z,layAncCo
  bit 7,a
  jr nz,layAncEn
  ld (LayScaPo),de
  ld e,a
  ld d,0
  ld hl,(LayOriHo)
  or a
  sbc hl,de
  ld (LayScaCo),hl
  ld a,(LayOriHo+2)
  sbc a,0
  ld (LayScaCo+2),a
  jr laySeeDi

; EditorLayoutAnchorEnd

layAncEn:

  and 7
  ld (LayScaCo+2),a
  ld (LayScaCo),de
  ld hl,(LayRowEn)
  ld (LayScaPo),hl
  jr laySeeDi

; EditorLayoutAnchorCold

layAncCo:

  ld hl,(ScratchA)
  ld (LayScaPo),hl
  ld hl,0
  ld (LayScaCo),hl
  xor a
  ld (LayScaCo+2),a

; EditorLayoutSeekDirection

laySeeDi:

  call layComHo
  jr c,laySeeFo
  jr z,laySeeFo

; EditorLayoutSeekBackward

laySeeBa:

  ld hl,(LayScaPo)
  dec hl
  ld (LayScaPo),hl
  rst $20
  cp 9
  jr z,layBacTa
  ld hl,(LayScaCo)
  ld de,1
  or a
  sbc hl,de
  ld (LayScaCo),hl
  ld a,(LayScaCo+2)
  sbc a,0
  ld (LayScaCo+2),a
  jr layBacCo

; EditorLayoutBackTab

layBacTa:

; Recover the tab's start from the
; preceding printable run modulo8. This
; occurs during a cold backward-tab
; lookup rather than every keypress.

  ld hl,(LayScaPo)
  ld b,0

; EditorLayoutBackTabLoop

layBact2:

  ld de,(ScratchA)
  push hl
  or a
  sbc hl,de
  pop hl
  jr z,layBact1
  dec hl
  push hl
  rst $20
  pop hl
  cp 9
  jr z,layBact1
  inc b
  jr layBact2

; EditorLayoutBackTabColumn

layBact1:

  ld a,b
  and 7
  ld b,a
  ld a,8
  sub b
  ld e,a
  ld d,0
  ld hl,(LayScaCo)
  or a
  sbc hl,de
  ld (LayScaCo),hl
  ld a,(LayScaCo+2)
  sbc a,0
  ld (LayScaCo+2),a

; EditorLayoutBackCompare

layBacCo:

  call layComHo
  jr c,laySeeFo
  jr nz,laySeeBa

; EditorLayoutSeekForward

laySeeFo:

  ld hl,(LayScaPo)
  ld de,(LayRowEn)
  or a
  sbc hl,de
  jp z,layStoEn

; Save the start column; the next
; boundary must exceed H to cover it.

  ld hl,(LayScaCo)
  push hl
  ld a,(LayScaCo+2)
  push af
  ld hl,(LayScaPo)
  rst $20
  call layAdvCo
  call layComHo
  jr c,laySeeTa
  jr z,laySeeTa
  pop af
  ld (LayScaCo+2),a
  pop hl
  ld (LayScaCo),hl
  jr layStoNo

; EditorLayoutSeekTake

laySeeTa:

  pop af
  pop hl
  ld hl,(LayScaPo)
  inc hl
  ld (LayScaPo),hl
  jr laySeeFo

; EditorLayoutStoreNormal

layStoNo:

  ld hl,(Hor)
  ld de,(LayScaCo)
  or a
  sbc hl,de
  ld b,l
  ld a,(LayInd)
  call layAncAd
  ld de,(LayScaPo)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld (hl),b
  or a
  jr layRowRe

; EditorLayoutStoreEnd

layStoEn:

  ld a,(LayInd)
  call layAncAd
  ld de,(LayScaCo)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld a,(LayScaCo+2)
  or $80
  ld (hl),a
  scf

; EditorLayoutRowReturn

layRowRe:

  ld hl,(LayScaPo)
  ld de,(LayScaCo)
  ld a,(LayScaCo+2)
  ret

; EditorLayoutBlankAbsent

layBlaAb:

  ld hl,(Length)
  ld (LayRowEn),hl
  ld de,0
  xor a
  scf
  ret

; 24-bit cursor column. Warm local
; operations scan from a near-left row
; anchor; distant jumps/cache misses use
; the original, explicit
; cold navigation scan.
;@ROUTINE out A,HL,carry,zero clobbers sign,parity,halfCarry,BC,DE
; EditorLayoutCursorColumn

layCurc1:

  ld a,(DocPenCh)
  or a
  jr nz,layCurCo
  ld a,(LayFla)
  and 2
  jr z,layCurLo
  ld hl,(LayCur)
  ld de,(Cursor)
  or a
  sbc hl,de
  jr z,layCurCa

; EditorLayoutCursorLocate

layCurLo:

  ld hl,(Cursor)
  call layFinLi
  jr c,layCurCo
  ld (LayCurRo),a
  call layGetRo

; GetRow has already loaded
; ScanPointer/ScanColumn.

  ld hl,(Cursor)
  ld de,(LayScaPo)
  or a
  sbc hl,de
  jr c,layCurCo

; EditorLayoutCursorScan

layCurSc:

  ld hl,(LayScaPo)
  ld de,(Cursor)
  or a
  sbc hl,de
  jr z,layCurs1
  ld hl,(LayScaPo)
  rst $20
  call layAdvCo
  ld hl,(LayScaPo)
  inc hl
  ld (LayScaPo),hl
  jr layCurSc

; EditorLayoutCursorScanDone

layCurs1:

  ld hl,(LayScaCo)
  ld a,(LayScaCo+2)
  jr layCurSt

; EditorLayoutCursorCold

layCurCo:

  call navCurc1
  push af
  ld a,$FF
  ld (LayCurRo),a
  pop af

; EditorLayoutCursorStore

layCurSt:

  ld (LayCol),hl
  ld (LayCol+2),a
  ld hl,(Cursor)
  ld (LayCur),hl
  ld hl,LayFla
  set 1,(hl)

; EditorLayoutCursorCached

layCurCa:

  ld hl,(LayCol)
  ld a,(LayCol+2)
  or a
  ret

; Write boundary A from DE; public
; consumers only read boundary storage.
;@ROUTINE in A,DE out A,HL clobbers carry,zero,sign,parity,halfCarry
; EditorLayoutWriteBoundary

layWriBo:

  add a,a
  ld l,a
  ld h,0
  push de
  ld de,LayBou
  add hl,de
  pop de
  ld (hl),e
  inc hl
  ld (hl),d
  ret

; Cold boundary discovery uses raw line
; scans exactly once per visible line.
; RowCount distinguishes a valid
; trailing empty line from
; absent screen rows.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorLayoutBuild

layBui:

  ld a,(LayFla)
  and 4
  ld (LayFla),a
  xor a
  ld (LayInd),a
  ld de,(Top)
  call layWriBo

; EditorLayoutBuildRow

layBuiRo:

  ld a,(LayInd)
  rst $28
  call navNexLi
  push af
  ex de,hl
  ld a,(LayInd)
  inc a
  call layWriBo
  pop af
  jr c,layBuiDo
  ld a,(LayInd)
  inc a
  ld hl,TexRows
  cp (hl)
  jr z,layBuiFu
  ld (LayInd),a
  jr layBuiRo

; EditorLayoutBuildDone

layBuiDo:

  ld a,(LayInd)
  inc a

; EditorLayoutBuildFull

layBuiFu:

  ld (LayRowCo),a
  ld hl,LayAnc
  ld de,LayAnc+1
  ld bc,68
  ld (hl),$FF
  ldir
  ld hl,(Top)
  ld (LayOriTo),hl
  ld a,(LayFla)
  and 4
  or 1
  ld (LayFla),a
  ret

; Apply one no-newline change to old
; byte anchors. The active line start
; has left affinity; later boundaries
; move by byte delta. END words are
; columns, never offsets. An active
; anchor after an arbitrary edit is
; rediscovered.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorLayoutAdjustSingle

layAdjSi:

  ld hl,(DocChaIn)
  ld de,(DocChaRe)
  or a
  sbc hl,de
  ld (LayDel),hl
  ld a,(LayFir)
  inc a
  ld (LayInd),a

; EditorLayoutAdjustBoundary

layAdjBo:

  ld a,(LayInd)
  rst $28
  ld de,(LayDel)
  add hl,de
  ex de,hl
  ld a,(LayInd)
  call layWriBo
  ld a,(LayInd)
  ld b,a
  ld a,(LayRowCo)
  cp b
  jr z,layAdja1
  ld a,b
  inc a
  ld (LayInd),a
  jr layAdjBo

; EditorLayoutAdjustAnchors

layAdja1:

  ld a,(LayFir)
  ld (LayInd),a

; EditorLayoutAdjustAnchor

layAdjAn:

  ld a,(LayInd)
  call layAncAd
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld a,(LayInd)
  ld b,a
  ld a,(LayFir)
  cp b
  jr nz,layAdjLa
  bit 7,(hl)
  jr nz,layInvAn
  push hl
  ex de,hl
  ld de,(DocChaSt)
  or a
  sbc hl,de
  pop hl
  jr c,layAdjNe
  jr z,layAdjNe

; EditorLayoutInvalidateAnchor

layInvAn:

  ld (hl),$FF
  jr layAdjNe

; EditorLayoutAdjustLater

layAdjLa:

  bit 7,(hl)
  jr nz,layAdjNe
  push hl
  ex de,hl
  ld de,(LayDel)
  add hl,de
  ex de,hl
  pop hl
  dec hl
  ld (hl),d
  dec hl
  ld (hl),e

; EditorLayoutAdjustNext

layAdjNe:

  ld a,(LayInd)
  inc a
  ld (LayInd),a
  ld b,a
  ld a,(LayRowCo)
  cp b
  jr nz,layAdjAn
  ld hl,LayFla
  res 1,(hl)
  ret

; One-line scroll. With valid
; boundaries, no pending document change
; and no damage yet, a cursor whose line
; is the one just below the cached rows
; (the last row full) or just above them
; moves the view by one line: the cached
; boundaries and anchors shift a row,
; one new line is scanned, Top moves,
; and LayScrmv records the move for
; Prepare (4 text up, 5 down) with
; LayFir the row to draw. NC then, with
; B the cursor's row; carry with nothing
; changed otherwise. OriginTop stays
; until Prepare, so the top-line count
; crosses just the one line.
;@ROUTINE out A,B,carry,zero clobbers sign,parity,halfCarry,C,DE,HL
; EditorLayoutScroll

layScrl:

  ld a,(LayFla)
  and 1
  jp z,layScNo
  ld a,(LayDam)
  ld hl,DocPenCh
  or (hl)
  jp nz,layScNo
  ld hl,(Top)
  ld de,(LayOriTo)
  or a
  sbc hl,de
  jp nz,layScNo
  ld hl,(Cursor)
  call navLinSt
  ld (ScratchA),hl
  ld a,(LayRowCo)
  ld hl,TexRows
  cp (hl)
  jr nz,layScUp
  rst $28
  ld de,(ScratchA)
  or a
  sbc hl,de
  jr nz,layScUp

; Down: rows 1..T become 0..T-1 and the
; line after the last is scanned.

  ld a,(TexRows)
  add a,a
  ld c,a
  ld b,0
  ld hl,LayBou+2
  ld de,LayBou
  ldir
  call layScAn
  ld hl,LayAnc+3
  ld de,LayAnc
  ldir
  ex de,hl
  call layScInv
  ld a,(TexRows)
  dec a
  push af
  rst $28
  ld de,LayFla   ; the half-shifted
                 ; cache must not
                 ; supply lookups
  ex de,hl
  res 0,(hl)
  ex de,hl
  call navNexLi
  ld de,LayFla
  ex de,hl
  set 0,(hl)
  ex de,hl
  ex de,hl
  ld a,(TexRows)
  call layWriBo
  ld hl,(LayBou)
  pop bc         ; B = T-1, the new row
                 ; containing the cursor
  ld a,4
  jr layScDo

; EditorLayoutScrollUp

layScUp:

  ld hl,(ScratchA)
  call navNexLi
  jr c,layScNo
  ld de,(Top)
  or a
  sbc hl,de
  jr nz,layScNo

; Up: rows 0..n-1 become 1..n, n =
; min(RowCount + 1, T).

  ld a,(LayRowCo)
  inc a
  ld hl,TexRows
  cp (hl)
  jr c,layScun
  ld a,(hl)

; EditorLayoutScrollUpCount

layScun:

  ld (LayRowCo),a
  add a,a
  ld c,a
  ld b,0
  ld hl,LayBou-1
  add hl,bc
  ld d,h
  ld e,l
  inc de
  inc de
  lddr
  call layScAn
  ld hl,LayAnc-1
  add hl,bc
  ld d,h
  ld e,l
  inc de
  inc de
  inc de
  lddr
  ld hl,LayAnc
  call layScInv
  ld hl,(ScratchA)
  ld (LayBou),hl
  ld b,0
  ld a,5

; EditorLayoutScrollDone

layScDo:

  ld (Top),hl
  ld (LayScrmv),a
  ld a,b
  ld (LayFir),a
  or a           ; carry clear
  ret

; EditorLayoutScrollNo

layScNo:

  scf
  ret

; BC = bytes in the
; anchors of rows 0..T-2.
;@ROUTINE out BC clobbers A,carry,zero,sign,parity,halfCarry
; EditorLayoutScrollAnchors

layScAn:

  ld a,(TexRows)
  dec a
  ld c,a
  add a,a
  add a,c
  ld c,a
  ld b,0
  ret

; Mark the anchor at HL unknown, as a
; cold build does.
;@ROUTINE in HL clobbers HL
; EditorLayoutScrollInvalidate

layScInv:

  ld (hl),$FF
  inc hl
  ld (hl),$FF
  inc hl
  ld (hl),$FF
  ret

; Prepare layout and return A damage:0
; cursor/status only,1 one row,2 suffix,
; 3 full text rectangle, 4 or 5 view
; moved up or down a line with only row
; B new (reported only while the shadow
; screen is on); B first affected row.
; No screen output occurs here.
;@ROUTINE out A,B,carry,zero clobbers sign,parity,halfCarry,C,DE,HL
; EditorLayoutPrepare

layPre:

  call layTopch
  xor a
  ld (LayDam),a
  ld (LayFir),a
  ld a,(LayFla)
  and 1
  jp z,layPreFu
  ld a,(DocPenCh)
  cp 2
  jp nc,layPreFu
  or a
  jr z,layPreVi
  ld a,(DocChaFl)
  and 1
  jp z,layPreFu
  ld hl,(DocChaSt)
  call layFinOl
  jp c,layPreFu
  ld (LayFir),a
  ld a,(DocChaFl)
  and 2
  jr nz,layPreSu
  ld a,1
  ld (LayDam),a
  call layAdjSi
  call docAckCh

; EditorLayoutPrepareViewport

layPreVi:

  call ensVie
  ld a,(LayScrmv)
  or a
  jr z,layPrev1
  ld (LayDam),a
  xor a
  ld (LayScrmv),a
  ld hl,(Top)
  ld (LayOriTo),hl
  jr layCheHo

; EditorLayoutPrepareViewportMoved

layPrev1:

  ld hl,(Top)
  ld de,(LayOriTo)
  or a
  sbc hl,de
  jr z,layCheHo
  ld a,3
  ld (LayDam),a
  call layBui
  jr layNor

; EditorLayoutPrepareSuffix

layPreSu:

  ld a,2
  ld (LayDam),a
  call laySav    ; the old rows, for
                 ; rows that only move
  jr layPreCo

; EditorLayoutPrepareFull

layPreFu:

  ld a,3
  ld (LayDam),a

; EditorLayoutPrepareCold

layPreCo:

  ld a,(LayFla)
  and 4
  ld (LayFla),a
  call ensVie
  ld hl,(Top)
  ld de,(LayOriTo)
  or a
  sbc hl,de
  jr z,layColBu
  call rmScrl    ; one line, as Enter on
                 ; the bottom row moves
                 ; it
  jr nc,layColBu
  ld a,3
  ld (LayDam),a

; EditorLayoutColdBuild

layColBu:

  call layBui
  call docAckCh
  jr layNorCh

; EditorLayoutCheckHorizontal

layCheHo:

  ld a,(HorHig)
  ld b,a
  ld a,(LayOriHo+2)
  cp b
  jr nz,layHorCh
  ld hl,(Hor)
  ld de,(LayOriHo)
  or a
  sbc hl,de
  jr z,layPre1

; EditorLayoutHorizontalChanged

layHorCh:

  ld a,3
  ld (LayDam),a
  jr layNor

; EditorLayoutNormalizeCheck

layNorCh:

  ld a,(HorHig)
  ld b,a
  ld a,(LayOriHo+2)
  cp b
  jr nz,layHorCh
  ld hl,(Hor)
  ld de,(LayOriHo)
  or a
  sbc hl,de
  jr nz,layHorCh

; EditorLayoutNormalize

layNor:

  xor a
  ld (LayInd),a

; EditorLayoutNormalizeRow

layNorRo:

  ld a,(LayInd)
  call layGetRo
  ld a,(LayInd)
  inc a
  ld (LayInd),a
  ld b,a
  ld a,(LayRowCo)
  cp b
  jr nz,layNorRo
  ld hl,(Hor)
  ld (LayOriHo),hl
  ld a,(HorHig)
  ld (LayOriHo+2),a

; EditorLayoutPrepared

layPre1:

  call docAckCh
  ld a,(LayFir)
  ld b,a
  ld a,(LayDam)
  cp 3
  jr nz,layPreRe
  ld b,0

; EditorLayoutPreparedReturn

layPreRe:

  or a
  ret

; EditorLayoutCodeEnd

layCodEn:
