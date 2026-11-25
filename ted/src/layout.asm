; One synchronous layout of up to 23
; text rows. Flags bit0=boundaries
; valid, bit1=cursor column valid.
; Tagged anchors store near-left offsets
; or exact short-line end columns. No
; terminal or BDOS calls occur here.
; The presenter writes screen output
; and tracks the shown state.
; EditorLayoutCodeStart

LAYCODST:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry
; EditorLayoutReset

LAYRES:

  ld a,(LAYFLA)
  and 4
  ld (LAYFLA),a
  xor a
  ld (LAYROWCO),a
  ret

; Invalidate the cached absolute
; top-line number when an accepted edit
; at or before TOP can shift the byte
; offset of the viewport. This includes
; ordinary character edits: even without
; a newline, changing the document
; length moves every later newline
; relative to the unchanged TOP offset.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorLayoutCheckTopLine

LAYTOPCH:

  ld a,(DOCPENCH)
  or a
  ret z
  cp 2
  jr nc,LAYTOPIN
  ld hl,(DOCCHAST)
  ld de,(TOP)
  or a
  sbc hl,de
  jr c,LAYTOPIN
  jr z,LAYTOPIN
  ret

; EditorLayoutTopLineInvalidate

LAYTOPIN:

  ld a,(LAYFLA)
  and $FB
  ld (LAYFLA),a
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

LAYCOUNT:

  ld (SCRATCHA),hl
  ld (SCRATCHB),de
  ld bc,0

; EditorLayoutCountLinesLoop

LAYCTLO:

  ld hl,(SCRATCHA)
  ld de,(SCRATCHB)
  or a
  sbc hl,de
  ret z
  ld hl,(SCRATCHA)
  rst $20
  jr c,LAYCTEN
  cp 10
  jr nz,LAYCTNX
  inc bc

; EditorLayoutCountLinesNext

LAYCTNX:

  ld hl,(SCRATCHA)
  inc hl
  ld (SCRATCHA),hl
  jr LAYCTLO

; EditorLayoutCountLinesEnd

LAYCTEN:

  ret

; Refresh the cached zero-based line
; number for TOP. A valid cache permits
; counting only the crossed range. A
; cold or invalid cache requires a count
; from the document's start once.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorLayoutUpdateTopLine

LAYTOPUP:

  ld a,(LAYFLA)
  and 4
  jr nz,LAYTOPVA
  ld hl,0
  ld de,(TOP)
  call LAYCOUNT
  ld (LAYTOPLI),bc
  jr LAYTOPSE

; EditorLayoutTopLineValid

LAYTOPVA:

  ld hl,(TOP)
  ld de,(LAYORITO)
  or a
  sbc hl,de
  jr z,LAYTOPSE
  jr c,LAYTOPBA
  ld hl,(LAYORITO)
  ld de,(TOP)
  call LAYCOUNT
  ld hl,(LAYTOPLI)
  add hl,bc
  ld (LAYTOPLI),hl
  jr LAYTOPSE

; EditorLayoutTopLineBackward

LAYTOPBA:

  ld hl,(TOP)
  ld de,(LAYORITO)
  call LAYCOUNT
  ld hl,(LAYTOPLI)
  or a
  sbc hl,bc
  ld (LAYTOPLI),hl

; EditorLayoutTopLineSet

LAYTOPSE:

  ld a,(LAYFLA)
  or 4
  ld (LAYFLA),a
  ret

; Read boundary[A],
; A=0..23. BC survives.
;@ROUTINE in A out A,HL clobbers carry,zero,sign,parity,halfCarry,DE
; EditorLayoutBoundary

; RST 5's slot holds ADD A,A, LD E,A
; and LD D,0, then jumps here.

LAYBOU1:
  ld hl,LAYBOU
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

LAYANCAD:

  ld e,a
  add a,a
  add a,e
  ld e,a
  ld d,0
  ld hl,LAYANC
  add hl,de
  ret

; Cache lookup: HL logical offset -> HL
; line start, A row, carry clear on hit.
; Miss preserves input HL with carry
; set. BC survives every path.
;@ROUTINE in HL out A,HL,carry,zero clobbers sign,parity,halfCarry,DE
; EditorLayoutFindLine

LAYFINLI:

  ld a,(DOCPENCH)
  or a
  jr nz,LAYFINIM

; EditorLayoutFindOldLine

LAYFINOL:

  push bc
  ld (LAYSCAPO),hl
  ld a,(LAYFLA)
  and 1
  jr z,LAYFINMI
  xor a
  ld (LAYIND),a

; EditorLayoutFindLoop

LAYFINLO:

  ld a,(LAYIND)
  rst $28
  ld de,(LAYSCAPO)
  or a
  sbc hl,de
  jr c,LAYFINNE
  jr nz,LAYFINMI

; EditorLayoutFindNextBound

LAYFINNE:

  ld a,(LAYIND)
  inc a
  rst $28
  ld de,(LAYSCAPO)
  or a
  sbc hl,de
  jr c,LAYFINAD
  jr nz,LAYFINHI

; Equal next-boundary belongs to the
; following logical line.

  ld a,(LAYIND)
  inc a
  ld b,a
  ld a,(LAYROWCO)
  cp b
  jr nz,LAYFINAD
  ld a,(LAYIND)
  rst $28
  ld de,(LAYSCAPO)
  or a
  sbc hl,de
  jr z,LAYFINHI
  ld hl,(LAYSCAPO)
  dec hl
  rst $20
  cp 10
  jr z,LAYFINMI
  jr LAYFINHI

; EditorLayoutFindAdvance

LAYFINAD:

  ld a,(LAYIND)
  inc a
  ld (LAYIND),a
  ld b,a
  ld a,(LAYROWCO)
  cp b
  jr nz,LAYFINLO

; EditorLayoutFindMiss

LAYFINMI:

  ld hl,(LAYSCAPO)
  pop bc

; EditorLayoutFindImmediateMiss

LAYFINIM:

  scf
  ret

; EditorLayoutFindHit

LAYFINHI:

  ld a,(LAYIND)
  rst $28
  ld a,(LAYIND)
  pop bc
  or a
  ret

; Cached next-line lookup. Z means cache
; hit, carry then indicates logical EOF.
; NZ means miss and the caller must use
; its raw scan; BC survives.
;@ROUTINE in HL out A,HL,carry,zero clobbers sign,parity,halfCarry,DE
; EditorLayoutNextLine

LAYNEXLI:

; EOF is already the final empty line
; when the document ends in LF. Its
; preceding LF does not create another
; line beyond this offset.

  ld de,(LENGTH)
  push hl
  or a
  sbc hl,de
  pop hl
  jr c,LAYNEXLO
  jr nz,LAYNEXMI
  jr LAYNEXEN

; EditorLayoutNextLookup

LAYNEXLO:

  call LAYFINLI
  jr c,LAYNEXMI
  inc a
  rst $28
  push hl
  ld de,(LENGTH)
  or a
  sbc hl,de
  pop hl
  jr nz,LAYNEXHI
  ld a,h
  or l
  jr z,LAYNEXEN
  push hl
  dec hl
  rst $20
  cp 10
  pop hl
  jr nz,LAYNEXEN

; EditorLayoutNextHit

LAYNEXHI:

  xor a
  ret

; EditorLayoutNextEnd

LAYNEXEN:

  xor a
  scf
  ret

; EditorLayoutNextMiss

LAYNEXMI:

  ld a,1
  or a
  ret

; Set scan column to scan column+one
; character's visual width, A=byte.
;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,HL
; EditorLayoutAdvanceColumn

LAYADVCO:

  cp 9
  ld hl,(LAYSCACO)
  jr z,LAYADVTA
  inc hl
  ld (LAYSCACO),hl
  ld a,h
  or l
  ret nz
  jr LAYADVCA

; EditorLayoutAdvanceTab

LAYADVTA:

  call NAVNEXTA
  ld (LAYSCACO),hl
  ret nc

; EditorLayoutAdvanceCarry

LAYADVCA:

  ld a,(LAYSCACO+2)
  inc a
  ld (LAYSCACO+2),a
  ret

; Compare full scan column against
; current horizontal origin.
; Carry=column<H.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorLayoutCompareHorizontal

LAYCOMHO:

  ld a,(HORHIG)
  ld d,a
  ld a,(LAYSCACO+2)
  cp d
  ret nz
  ld hl,(LAYSCACO)
  ld de,(HOR)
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

LAYGETRO:

  ld (LAYIND),a
  ld b,a
  ld a,(LAYROWCO)
  cp b
  jp z,LAYBLAAB
  jp c,LAYBLAAB
  ld a,b
  rst $28
  ld (SCRATCHA),hl
  ld a,(LAYIND)
  inc a
  rst $28
  ld (LAYROWEN),hl
  ld de,(SCRATCHA)
  or a
  sbc hl,de
  jr z,LAYENDRE
  ld hl,(LAYROWEN)
  dec hl
  push hl
  rst $20
  pop hl
  cp 10
  jr nz,LAYENDRE
  ld (LAYROWEN),hl
  ld de,(SCRATCHA)
  or a
  sbc hl,de
  jr z,LAYENDRE
  ld hl,(LAYROWEN)
  dec hl
  push hl
  rst $20
  pop hl
  cp 13
  jr nz,LAYENDRE
  ld (LAYROWEN),hl

; EditorLayoutEndReady

LAYENDRE:

  ld a,(LAYIND)
  call LAYANCAD
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld a,(hl)
  cp $FF
  jr z,LAYANCCO
  bit 7,a
  jr nz,LAYANCEN
  ld (LAYSCAPO),de
  ld e,a
  ld d,0
  ld hl,(LAYORIHO)
  or a
  sbc hl,de
  ld (LAYSCACO),hl
  ld a,(LAYORIHO+2)
  sbc a,0
  ld (LAYSCACO+2),a
  jr LAYSEEDI

; EditorLayoutAnchorEnd

LAYANCEN:

  and 7
  ld (LAYSCACO+2),a
  ld (LAYSCACO),de
  ld hl,(LAYROWEN)
  ld (LAYSCAPO),hl
  jr LAYSEEDI

; EditorLayoutAnchorCold

LAYANCCO:

  ld hl,(SCRATCHA)
  ld (LAYSCAPO),hl
  ld hl,0
  ld (LAYSCACO),hl
  xor a
  ld (LAYSCACO+2),a

; EditorLayoutSeekDirection

LAYSEEDI:

  call LAYCOMHO
  jr c,LAYSEEFO
  jr z,LAYSEEFO

; EditorLayoutSeekBackward

LAYSEEBA:

  ld hl,(LAYSCAPO)
  dec hl
  ld (LAYSCAPO),hl
  rst $20
  cp 9
  jr z,LAYBACTA
  ld hl,(LAYSCACO)
  ld de,1
  or a
  sbc hl,de
  ld (LAYSCACO),hl
  ld a,(LAYSCACO+2)
  sbc a,0
  ld (LAYSCACO+2),a
  jr LAYBACCO

; EditorLayoutBackTab

LAYBACTA:

; Recover the tab's start from the
; preceding printable run modulo8. This
; occurs during a cold backward-tab
; lookup rather than every keypress.

  ld hl,(LAYSCAPO)
  ld b,0

; EditorLayoutBackTabLoop

LAYBACT2:

  ld de,(SCRATCHA)
  push hl
  or a
  sbc hl,de
  pop hl
  jr z,LAYBACT1
  dec hl
  push hl
  rst $20
  pop hl
  cp 9
  jr z,LAYBACT1
  inc b
  jr LAYBACT2

; EditorLayoutBackTabColumn

LAYBACT1:

  ld a,b
  and 7
  ld b,a
  ld a,8
  sub b
  ld e,a
  ld d,0
  ld hl,(LAYSCACO)
  or a
  sbc hl,de
  ld (LAYSCACO),hl
  ld a,(LAYSCACO+2)
  sbc a,0
  ld (LAYSCACO+2),a

; EditorLayoutBackCompare

LAYBACCO:

  call LAYCOMHO
  jr c,LAYSEEFO
  jr nz,LAYSEEBA

; EditorLayoutSeekForward

LAYSEEFO:

  ld hl,(LAYSCAPO)
  ld de,(LAYROWEN)
  or a
  sbc hl,de
  jp z,LAYSTOEN

; Save the start column; the next
; boundary must exceed H to cover it.

  ld hl,(LAYSCACO)
  push hl
  ld a,(LAYSCACO+2)
  push af
  ld hl,(LAYSCAPO)
  rst $20
  call LAYADVCO
  call LAYCOMHO
  jr c,LAYSEETA
  jr z,LAYSEETA
  pop af
  ld (LAYSCACO+2),a
  pop hl
  ld (LAYSCACO),hl
  jr LAYSTONO

; EditorLayoutSeekTake

LAYSEETA:

  pop af
  pop hl
  ld hl,(LAYSCAPO)
  inc hl
  ld (LAYSCAPO),hl
  jr LAYSEEFO

; EditorLayoutStoreNormal

LAYSTONO:

  ld hl,(HOR)
  ld de,(LAYSCACO)
  or a
  sbc hl,de
  ld b,l
  ld a,(LAYIND)
  call LAYANCAD
  ld de,(LAYSCAPO)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld (hl),b
  or a
  jr LAYROWRE

; EditorLayoutStoreEnd

LAYSTOEN:

  ld a,(LAYIND)
  call LAYANCAD
  ld de,(LAYSCACO)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld a,(LAYSCACO+2)
  or $80
  ld (hl),a
  scf

; EditorLayoutRowReturn

LAYROWRE:

  ld hl,(LAYSCAPO)
  ld de,(LAYSCACO)
  ld a,(LAYSCACO+2)
  ret

; EditorLayoutBlankAbsent

LAYBLAAB:

  ld hl,(LENGTH)
  ld (LAYROWEN),hl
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

LAYCURC1:

  ld a,(DOCPENCH)
  or a
  jr nz,LAYCURCO
  ld a,(LAYFLA)
  and 2
  jr z,LAYCURLO
  ld hl,(LAYCUR)
  ld de,(CURSOR)
  or a
  sbc hl,de
  jr z,LAYCURCA

; EditorLayoutCursorLocate

LAYCURLO:

  ld hl,(CURSOR)
  call LAYFINLI
  jr c,LAYCURCO
  ld (LAYCURRO),a
  call LAYGETRO

; GetRow has already loaded
; ScanPointer/ScanColumn.

  ld hl,(CURSOR)
  ld de,(LAYSCAPO)
  or a
  sbc hl,de
  jr c,LAYCURCO

; EditorLayoutCursorScan

LAYCURSC:

  ld hl,(LAYSCAPO)
  ld de,(CURSOR)
  or a
  sbc hl,de
  jr z,LAYCURS1
  ld hl,(LAYSCAPO)
  rst $20
  call LAYADVCO
  ld hl,(LAYSCAPO)
  inc hl
  ld (LAYSCAPO),hl
  jr LAYCURSC

; EditorLayoutCursorScanDone

LAYCURS1:

  ld hl,(LAYSCACO)
  ld a,(LAYSCACO+2)
  jr LAYCURST

; EditorLayoutCursorCold

LAYCURCO:

  call NAVCURC1
  push af
  ld a,$FF
  ld (LAYCURRO),a
  pop af

; EditorLayoutCursorStore

LAYCURST:

  ld (LAYCOL),hl
  ld (LAYCOL+2),a
  ld hl,(CURSOR)
  ld (LAYCUR),hl
  ld hl,LAYFLA
  set 1,(hl)

; EditorLayoutCursorCached

LAYCURCA:

  ld hl,(LAYCOL)
  ld a,(LAYCOL+2)
  or a
  ret

; Write boundary A from DE; public
; consumers only read boundary storage.
;@ROUTINE in A,DE out A,HL clobbers carry,zero,sign,parity,halfCarry
; EditorLayoutWriteBoundary

LAYWRIBO:

  add a,a
  ld l,a
  ld h,0
  push de
  ld de,LAYBOU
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

LAYBUI:

  ld a,(LAYFLA)
  and 4
  ld (LAYFLA),a
  xor a
  ld (LAYIND),a
  ld de,(TOP)
  call LAYWRIBO

; EditorLayoutBuildRow

LAYBUIRO:

  ld a,(LAYIND)
  rst $28
  call NAVNEXLI
  push af
  ex de,hl
  ld a,(LAYIND)
  inc a
  call LAYWRIBO
  pop af
  jr c,LAYBUIDO
  ld a,(LAYIND)
  inc a
  ld hl,TEXROWS
  cp (hl)
  jr z,LAYBUIFU
  ld (LAYIND),a
  jr LAYBUIRO

; EditorLayoutBuildDone

LAYBUIDO:

  ld a,(LAYIND)
  inc a

; EditorLayoutBuildFull

LAYBUIFU:

  ld (LAYROWCO),a
  ld hl,LAYANC
  ld de,LAYANC+1
  ld bc,68
  ld (hl),$FF
  ldir
  ld hl,(TOP)
  ld (LAYORITO),hl
  ld a,(LAYFLA)
  and 4
  or 1
  ld (LAYFLA),a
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

LAYADJSI:

  ld hl,(DOCCHAIN)
  ld de,(DOCCHARE)
  or a
  sbc hl,de
  ld (LAYDEL),hl
  ld a,(LAYFIR)
  inc a
  ld (LAYIND),a

; EditorLayoutAdjustBoundary

LAYADJBO:

  ld a,(LAYIND)
  rst $28
  ld de,(LAYDEL)
  add hl,de
  ex de,hl
  ld a,(LAYIND)
  call LAYWRIBO
  ld a,(LAYIND)
  ld b,a
  ld a,(LAYROWCO)
  cp b
  jr z,LAYADJA1
  ld a,b
  inc a
  ld (LAYIND),a
  jr LAYADJBO

; EditorLayoutAdjustAnchors

LAYADJA1:

  ld a,(LAYFIR)
  ld (LAYIND),a

; EditorLayoutAdjustAnchor

LAYADJAN:

  ld a,(LAYIND)
  call LAYANCAD
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld a,(LAYIND)
  ld b,a
  ld a,(LAYFIR)
  cp b
  jr nz,LAYADJLA
  bit 7,(hl)
  jr nz,LAYINVAN
  push hl
  ex de,hl
  ld de,(DOCCHAST)
  or a
  sbc hl,de
  pop hl
  jr c,LAYADJNE
  jr z,LAYADJNE

; EditorLayoutInvalidateAnchor

LAYINVAN:

  ld (hl),$FF
  jr LAYADJNE

; EditorLayoutAdjustLater

LAYADJLA:

  bit 7,(hl)
  jr nz,LAYADJNE
  push hl
  ex de,hl
  ld de,(LAYDEL)
  add hl,de
  ex de,hl
  pop hl
  dec hl
  ld (hl),d
  dec hl
  ld (hl),e

; EditorLayoutAdjustNext

LAYADJNE:

  ld a,(LAYIND)
  inc a
  ld (LAYIND),a
  ld b,a
  ld a,(LAYROWCO)
  cp b
  jr nz,LAYADJAN
  ld hl,LAYFLA
  res 1,(hl)
  ret

; One-line scroll. With valid
; boundaries, no pending document change
; and no damage yet, a cursor whose line
; is the one just below the cached rows
; (the last row full) or just above them
; moves the view by one line: the cached
; boundaries and anchors shift a row,
; one new line is scanned, TOP moves,
; and LAYSCRMV records the move for
; Prepare (4 text up, 5 down) with
; LAYFIR the row to draw. NC then, with
; B the cursor's row; carry with nothing
; changed otherwise. OriginTop stays
; until Prepare, so the top-line count
; crosses just the one line.
;@ROUTINE out A,B,carry,zero clobbers sign,parity,halfCarry,C,DE,HL
; EditorLayoutScroll

LAYSCRL:

  ld a,(LAYFLA)
  and 1
  jp z,LAYSCNO
  ld a,(LAYDAM)
  ld hl,DOCPENCH
  or (hl)
  jp nz,LAYSCNO
  ld hl,(TOP)
  ld de,(LAYORITO)
  or a
  sbc hl,de
  jp nz,LAYSCNO
  ld hl,(CURSOR)
  call NAVLINST
  ld (SCRATCHA),hl
  ld a,(LAYROWCO)
  ld hl,TEXROWS
  cp (hl)
  jr nz,LAYSCUP
  rst $28
  ld de,(SCRATCHA)
  or a
  sbc hl,de
  jr nz,LAYSCUP

; Down: rows 1..T become 0..T-1 and the
; line after the last is scanned.

  ld a,(TEXROWS)
  add a,a
  ld c,a
  ld b,0
  ld hl,LAYBOU+2
  ld de,LAYBOU
  ldir
  call LAYSCAN
  ld hl,LAYANC+3
  ld de,LAYANC
  ldir
  ex de,hl
  call LAYSCINV
  ld a,(TEXROWS)
  dec a
  push af
  rst $28
  ld de,LAYFLA   ; the half-shifted
                 ; cache must not
                 ; supply lookups
  ex de,hl
  res 0,(hl)
  ex de,hl
  call NAVNEXLI
  ld de,LAYFLA
  ex de,hl
  set 0,(hl)
  ex de,hl
  ex de,hl
  ld a,(TEXROWS)
  call LAYWRIBO
  ld hl,(LAYBOU)
  pop bc         ; B = T-1, the new row
                 ; containing the cursor
  ld a,4
  jr LAYSCDO

; EditorLayoutScrollUp

LAYSCUP:

  ld hl,(SCRATCHA)
  call NAVNEXLI
  jr c,LAYSCNO
  ld de,(TOP)
  or a
  sbc hl,de
  jr nz,LAYSCNO

; Up: rows 0..n-1 become 1..n, n =
; min(RowCount + 1, T).

  ld a,(LAYROWCO)
  inc a
  ld hl,TEXROWS
  cp (hl)
  jr c,LAYSCUN
  ld a,(hl)

; EditorLayoutScrollUpCount

LAYSCUN:

  ld (LAYROWCO),a
  add a,a
  ld c,a
  ld b,0
  ld hl,LAYBOU-1
  add hl,bc
  ld d,h
  ld e,l
  inc de
  inc de
  lddr
  call LAYSCAN
  ld hl,LAYANC-1
  add hl,bc
  ld d,h
  ld e,l
  inc de
  inc de
  inc de
  lddr
  ld hl,LAYANC
  call LAYSCINV
  ld hl,(SCRATCHA)
  ld (LAYBOU),hl
  ld b,0
  ld a,5

; EditorLayoutScrollDone

LAYSCDO:

  ld (TOP),hl
  ld (LAYSCRMV),a
  ld a,b
  ld (LAYFIR),a
  or a           ; carry clear
  ret

; EditorLayoutScrollNo

LAYSCNO:

  scf
  ret

; BC = bytes in the
; anchors of rows 0..T-2.
;@ROUTINE out BC clobbers A,carry,zero,sign,parity,halfCarry
; EditorLayoutScrollAnchors

LAYSCAN:

  ld a,(TEXROWS)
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

LAYSCINV:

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

LAYPRE:

  call LAYTOPCH
  xor a
  ld (LAYDAM),a
  ld (LAYFIR),a
  ld a,(LAYFLA)
  and 1
  jp z,LAYPREFU
  ld a,(DOCPENCH)
  cp 2
  jp nc,LAYPREFU
  or a
  jr z,LAYPREVI
  ld a,(DOCCHAFL)
  and 1
  jp z,LAYPREFU
  ld hl,(DOCCHAST)
  call LAYFINOL
  jp c,LAYPREFU
  ld (LAYFIR),a
  ld a,(DOCCHAFL)
  and 2
  jr nz,LAYPRESU
  ld a,1
  ld (LAYDAM),a
  call LAYADJSI
  call DOCACKCH

; EditorLayoutPrepareViewport

LAYPREVI:

  call ENSVIE
  ld a,(LAYSCRMV)
  or a
  jr z,LAYPREV1
  ld (LAYDAM),a
  xor a
  ld (LAYSCRMV),a
  ld hl,(TOP)
  ld (LAYORITO),hl
  jr LAYCHEHO

; EditorLayoutPrepareViewportMoved

LAYPREV1:

  ld hl,(TOP)
  ld de,(LAYORITO)
  or a
  sbc hl,de
  jr z,LAYCHEHO
  ld a,3
  ld (LAYDAM),a
  call LAYBUI
  jr LAYNOR

; EditorLayoutPrepareSuffix

LAYPRESU:

  ld a,2
  ld (LAYDAM),a
  call LAYSAV    ; the old rows, for
                 ; rows that only move
  jr LAYPRECO

; EditorLayoutPrepareFull

LAYPREFU:

  ld a,3
  ld (LAYDAM),a

; EditorLayoutPrepareCold

LAYPRECO:

  ld a,(LAYFLA)
  and 4
  ld (LAYFLA),a
  call ENSVIE
  ld hl,(TOP)
  ld de,(LAYORITO)
  or a
  sbc hl,de
  jr z,LAYCOLBU
  call RMSCRL    ; one line, as Enter on
                 ; the bottom row moves
                 ; it
  jr nc,LAYCOLBU
  ld a,3
  ld (LAYDAM),a

; EditorLayoutColdBuild

LAYCOLBU:

  call LAYBUI
  call DOCACKCH
  jr LAYNORCH

; EditorLayoutCheckHorizontal

LAYCHEHO:

  ld a,(HORHIG)
  ld b,a
  ld a,(LAYORIHO+2)
  cp b
  jr nz,LAYHORCH
  ld hl,(HOR)
  ld de,(LAYORIHO)
  or a
  sbc hl,de
  jr z,LAYPRE1

; EditorLayoutHorizontalChanged

LAYHORCH:

  ld a,3
  ld (LAYDAM),a
  jr LAYNOR

; EditorLayoutNormalizeCheck

LAYNORCH:

  ld a,(HORHIG)
  ld b,a
  ld a,(LAYORIHO+2)
  cp b
  jr nz,LAYHORCH
  ld hl,(HOR)
  ld de,(LAYORIHO)
  or a
  sbc hl,de
  jr nz,LAYHORCH

; EditorLayoutNormalize

LAYNOR:

  xor a
  ld (LAYIND),a

; EditorLayoutNormalizeRow

LAYNORRO:

  ld a,(LAYIND)
  call LAYGETRO
  ld a,(LAYIND)
  inc a
  ld (LAYIND),a
  ld b,a
  ld a,(LAYROWCO)
  cp b
  jr nz,LAYNORRO
  ld hl,(HOR)
  ld (LAYORIHO),hl
  ld a,(HORHIG)
  ld (LAYORIHO+2),a

; EditorLayoutPrepared

LAYPRE1:

  call DOCACKCH
  ld a,(LAYFIR)
  ld b,a
  ld a,(LAYDAM)
  cp 3
  jr nz,LAYPRERE
  ld b,0

; EditorLayoutPreparedReturn

LAYPRERE:

  or a
  ret

; EditorLayoutCodeEnd

LAYCODEN:
