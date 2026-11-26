; Logical-character movement and
; visual-column mapping.

; EditorNavigationCodeStart

navCodSt:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorMoveLeft

moveLeft:

  ld hl,(Cursor)
  ld a,h
  or l
  jr z,bufBou
  dec hl
  push hl
  call bufBytAt
  pop hl
  cp 10
  jr nz,movLefSt
  ld a,h
  or l
  jr z,movLefSt
  dec hl
  push hl
  call bufBytAt
  pop hl
  cp 13
  jr z,movLefSt
  inc hl

; EditorMoveLeftStore

movLefSt:

  ld (Cursor),hl
  jr navHorDo

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorMoveRight

movRig:

  ld hl,(Cursor)
  push hl
  call bufBytAt
  pop hl
  jr c,bufBou
  inc hl
  cp 13
  jr nz,movRigSt
  inc hl

; EditorMoveRightStore

movRigSt:

  ld (Cursor),hl

; EditorNavigationHorizontalDone

navHorDo:

  ld a,(Flags)
  and $F9
  ld (Flags),a
  xor a
  ld (Status),a
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorMoveUp

moveUp:

  call navPreVe
  ld hl,(Cursor)
  call navLinSt
  ld a,h
  or l
  jr z,bufBou
  dec hl
  call navLinSt
  ld de,(DesCol)
  ld a,(DesColHi)
  call navOffFo
  ld (Cursor),hl
  xor a
  ld (Status),a
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorMoveDown

moveDown:

  call navPreVe
  ld hl,(Cursor)
  call navLinSt
  call navNexLi
  jp c,bufBou
  ld de,(DesCol)
  ld a,(DesColHi)
  call navOffFo
  ld (Cursor),hl
  xor a
  ld (Status),a
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorMoveHome: the start of the line.

movHome:

  ld hl,(Cursor)
  call navLinSt
  ld (Cursor),hl
  jp navHorDo

; End: before the line's LF, or its CR
; LF; on the last line, the end.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorMoveEnd

movEnd:

  ld hl,(Cursor)
  call navLinSt
  push hl        ; the line's start
  call navNexLi
  pop de
  jr c,movEnd2
  dec hl         ; the LF
  push hl
  or a
  sbc hl,de
  pop hl
  jr z,movEnd1   ; an empty line
  dec hl
  push hl
  call bufBytAt
  pop hl
  cp 13
  jr z,movEnd1
  inc hl

; EditorMoveEndAt

movEnd1:

  ld (Cursor),hl
  jp navHorDo

; EditorMoveEndLast

movEnd2:

  ld hl,(Length)
  jr movEnd1

; Page Down and Page Up: Top and the
; cursor move a screen less one row, the
; cursor keeping its column, as far as
; the document goes. Top stops where the
; last line is on the last row, and
; never moves back.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorMovePageDown

movPgdn:

  call navPreVe
  ld hl,(Top)
  call navPgfw
  push hl
  ld hl,(Length)
  call navLinSt
  call navPgbk   ; the last page's top
  pop de
  or a
  sbc hl,de
  add hl,de
  jr nc,movPgd2  ; before it: a page
  ld de,(Top)
  push hl
  or a
  sbc hl,de
  pop hl
  jr nc,movPgd1
  ex de,hl       ; Top was past it

; EditorMovePageDownTop

movPgd1:

  ld (Top),hl
  jr movPgd3

; EditorMovePageDownPage

movPgd2:

  ld (Top),de

; EditorMovePageDownCursor

movPgd3:

  ld hl,(Cursor)
  call navLinSt
  call navPgfw
  jr navPgcol

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorMovePageUp

movPgup:

  call navPreVe
  ld hl,(Top)
  call navPgbk
  ld (Top),hl
  ld hl,(Cursor)
  call navLinSt
  call navPgbk

; The cursor on line HL, at the wanted
; column.

navPgcol:

  ld de,(DesCol)
  ld a,(DesColHi)
  call navOffFo
  ld (Cursor),hl
  xor a
  ld (Status),a
  ret

; HL, a line start, a page of lines on,
; or the last line.
;@ROUTINE in HL out HL clobbers A,carry,zero,sign,parity,halfCarry,BC,DE

navPgfw:

  ld a,(TexRows)
  dec a
  ret z
  ld b,a

; EditorNavigationPageForward

navPgf1:

  push hl
  push bc
  call navNexLi
  pop bc
  jr c,navPgf2
  pop de
  djnz navPgf1
  ret

; EditorNavigationPageForwardLast

navPgf2:

  pop hl
  ret

; HL, a line start, a page of lines
; back, or the first line.
;@ROUTINE in HL out HL clobbers A,carry,zero,sign,parity,halfCarry,BC,DE

navPgbk:

  ld a,(TexRows)
  dec a
  ret z
  ld b,a

; EditorNavigationPageBack

navPgb1:

  ld a,h
  or l
  ret z
  dec hl
  push bc
  call navLinSt
  pop bc
  djnz navPgb1
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorNavigationPrepareVertical

navPreVe:

  ld a,(Flags)
  and FLADESVA
  jr nz,navVerRe
  call navCurCo
  ld (DesCol),hl
  ld (DesColHi),a
  ld a,(Flags)
  or FLADESVA
  ld (Flags),a

; EditorNavigationVerticalReady

navVerRe:

  ld a,(Flags)
  and $FD
  ld (Flags),a
  ret

;@ROUTINE in HL out HL,carry,zero clobbers sign,parity,halfCarry,A,DE
; EditorNavigationLineStart

navLinSt:

  call layFinLi
  ret nc
  ld a,h
  or l
  ret z

; EditorNavigationLineStartLoop

navLins2:

  dec hl
  push hl
  call bufBytAt
  pop hl
  cp 10
  jr nz,navLins1
  inc hl
  ret

; EditorNavigationLineStartContinue

navLins1:

  ld a,h
  or l
  jr nz,navLins2
  ret

;@ROUTINE in HL out HL,carry,zero clobbers sign,parity,halfCarry,A,DE
; EditorNavigationNextLine

navNexLi:

  call layNexLi
  ret z

; EditorNavigationNextLineScan

navNexl1:

; Each span is searched for the LF with
; CPIR. BC survives.

  push bc
  call navNexl3
  pop bc
  ret

navNexl3:
  push hl
  call docReaSp
  pop de
  ex de,hl
  ret c          ; EOF: HL there, carry.
  push hl
  push bc
  ex de,hl
  ld a,10
  cpir
  pop hl         ; The span's count.
  jr z,navNexl2
  pop de
  add hl,de      ; Past the whole span.
  jr navNexl3

; Found: HL after the LF.

navNexl2:
  or a
  sbc hl,bc      ; Bytes taken.
  pop de
  add hl,de
  or a
  ret

; Return the visual column
; in A:HL (24 bits).
;@ROUTINE out A,HL,carry,zero clobbers sign,parity,halfCarry,BC,DE
; EditorNavigationCursorColumn

navCurCo:

  jp layCurc1

;@ROUTINE out A,HL,carry,zero clobbers sign,parity,halfCarry,BC,DE
; EditorNavigationCursorColumnScan

navCurc1:

  xor a
  ld (ColHig),a
  ld hl,(Cursor)
  ld (ScratchA),hl
  call navLinSt
  ld de,0

; EditorNavigationColumnLoop

navColLo:

  push hl
  ld bc,(ScratchA)
  or a
  sbc hl,bc
  pop hl
  jr z,navColDo
  push hl
  push de
  call bufBytAt
  pop de
  pop hl
  jr c,navColDo
  cp 9
  jr z,navColTa
  inc de
  ld a,d
  or e
  jr nz,navColNe
  jr navColCa

; EditorNavigationColumnTab

navColTa:

  ex de,hl
  call navNexTa
  ex de,hl
  jr nc,navColNe

; EditorNavigationColumnCarry

navColCa:

  ld a,(ColHig)
  inc a
  ld (ColHig),a

; EditorNavigationColumnNext

navColNe:

  inc hl
  jr navColLo

; EditorNavigationColumnDone

navColDo:

  ex de,hl
  ld a,(ColHig)
  or a
  ret

; Advance the low word to the next tab
; stop. Carry reports a 16-bit wrap.
;@ROUTINE in HL out HL,carry,zero clobbers sign,parity,halfCarry,A
; EditorNavigationNextTab

navNexTa:

  ld a,l
  or 7
  inc a
  ld l,a
  ret nz
  inc h
  ret nz
  scf
  ret

; Return the insertion offset on the
; line beginning at HL whose visual
; column is nearest to, but does not
; exceed, A:DE.
;@ROUTINE in A,DE,HL out HL,carry,zero clobbers sign,parity,halfCarry,A,BC,DE
; EditorNavigationOffsetForColumn

navOffFo:

  ld (TarColHi),a
  xor a
  ld (ColHig),a
  ld (ScratchA),de
  ld bc,0

; EditorNavigationOffsetLoop

navOffLo:

  ld (ScratchC),hl
  push hl
  call bufBytAt
  pop hl
  ret c
  cp 10
  ret z
  cp 13
  ret z
  cp 9
  jr z,navOffTa
  inc bc
  ld a,b
  or c
  jr nz,navOffCo
  jr navOffCa

; EditorNavigationOffsetTab

navOffTa:

  ld h,b
  ld l,c
  call navNexTa
  ld b,h
  ld c,l
  jr nc,navOffCo

; EditorNavigationOffsetCarry

navOffCa:

  ld a,(ColHig)
  inc a
  ld (ColHig),a

; EditorNavigationOffsetCompare

navOffCo:

  ld a,(TarColHi)
  ld d,a
  ld a,(ColHig)
  cp d
  jr c,navOfft1
  jr nz,navOffRe
  ld h,b
  ld l,c
  ld de,(ScratchA)
  or a
  sbc hl,de
  jr c,navOfft1
  jr z,navOfft1

; EditorNavigationOffsetReject

navOffRe:

  ld hl,(ScratchC)
  ret

; EditorNavigationOffsetTake

navOfft1:

  ld hl,(ScratchC)
  inc hl
  jr navOffLo

; EditorNavigationCodeEnd

navCodEn:
