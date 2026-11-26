; More editing keys: Enter keeps the
; line's indent, Tab inserts two spaces,
; ^Y deletes the line and ^L goes to a
; line by its number.

; Enter: CR LF and the leading blanks of
; the line before the cursor, in one
; splice, so the new line starts where
; the old one did. The session's OPNEW.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL

edEnter:

  ld hl,(Cursor)
  call navLinSt
  ld de,Dma
  ld a,13
  ld (de),a
  inc de
  ld a,10
  ld (de),a
  inc de
  ld b,2

; EditorEnterIndent

edEnt1:

  push hl
  push de
  ld de,(Cursor)
  or a
  sbc hl,de
  pop de
  pop hl
  jr nc,edEnt2   ; at the cursor
  push hl
  push de
  push bc
  rst $20
  pop bc
  pop de
  pop hl
  cp ' '
  jr z,edEnt3
  cp 9
  jr nz,edEnt2

; EditorEnterBlank

edEnt3:

  ld (de),a
  inc de
  inc hl
  inc b
  ld a,b
  cp 82          ; at most 80 blanks
  jr c,edEnt1

; EditorEnterSplice

edEnt2:

  ld l,b
  ld h,0
  ld de,Dma

; Insert the HL bytes at DE at the
; cursor, which moves past them.
;@ROUTINE in DE,HL out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL

edIns:

  ld (DocIns),hl
  ld (DocInp),de
  ld hl,0
  ld (DocRem),hl
  ld hl,(Cursor)
  ld (DocSta),hl
  call docSpl
  jp c,bufDocFa
  ld hl,(Cursor)
  ld de,(DocIns)
  add hl,de
  ld (Cursor),hl
  jp bufCha

; Tab: two spaces, or with a selection
; its lines indented.

edTab:

  ld a,(SelOn)
  or a
  jp nz,edInd
  ld hl,2
  ld de,EdTwo
  call edIns
  jp comCom

; ^Y: the cursor's line goes, its line
; end with it; the cursor stays at the
; start of the line that follows.

edDln:

  call selClr
  ld hl,(Cursor)
  call navLinSt
  push hl
  call navNexLi
  jr nc,edDln1

; On the last line, to the end.

  ld hl,(Length)

; EditorDeleteLineRange

edDln1:

  pop de
  or a
  sbc hl,de
  jp z,comUns    ; nothing to delete
  ld (DocRem),hl
  ld (DocSta),de
  push de
  ld hl,0
  ld (DocIns),hl
  ld (DocInp),hl
  call docSpl
  pop hl
  jr c,edFail
  ld (Cursor),hl
  call navHorDo
  call bufCha
  jp comCom

; EditorEditFailed

edFail:

  call bufDocFa
  jp comCom

; ^L: the line number asked on the
; status row; Enter goes there, its line
; in the middle of the screen, past the
; end to the last. A count starts from
; whichever is nearer, Top or the start.

edGoto:

  call selClr
  xor a
  ld (Dma),a
  ld hl,Dma
  ld de,EdLpro
  call litInp
  jr c,edGoNo    ; ESC
  ld hl,Dma
  ld b,(hl)
  inc hl
  ld de,0
  ld a,b
  or a
  jr z,edGoNo

; EditorGotoDigit

edGo1:

  ld a,(hl)
  sub '0'
  jr c,edGoBad
  cp 10
  jr nc,edGoBad
  push hl
  ld h,d
  ld l,e
  add hl,hl
  add hl,hl
  add hl,de
  add hl,hl      ; ten times
  ld e,a
  ld d,0
  add hl,de
  ex de,hl
  pop hl
  inc hl
  djnz edGo1
  ld a,d
  or e
  jr z,edGo2
  dec de         ; lines count from 0

; DE the line wanted, against Top's.

edGo2:

  push de
  call layTopup
  pop de
  ld hl,(LayTopLi)
  or a
  sbc hl,de
  jr c,edGofw    ; below Top
  push hl
  or a
  sbc hl,de
  pop hl
  jr nc,edGo0    ; nearer the start
  ld b,h
  ld c,l
  ld hl,(Top)
  call edBack
  jr edGoat

; EditorGotoFromStart

edGo0:

  ld b,d
  ld c,e
  ld hl,0
  call edFwd
  jr edGoat

; EditorGotoForward

edGofw:

  ld hl,(LayTopLi)
  ex de,hl
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ld hl,(Top)
  call edFwd

; The cursor at the line, Top half a
; screen above it.

edGoat:

  ld (Cursor),hl
  ld a,(TexRows)
  srl a
  ld c,a
  ld b,0
  call edBack
  ld (Top),hl
  call navHorDo
  or a
  jp comCom

; EditorGotoBad

edGoBad:

  scf
  jp comCom

; EditorGotoNone

edGoNo:

  xor a
  ld (Status),a
  jp comCom

; HL, a line start, BC lines on, or the
; last line.
;@ROUTINE in BC,HL out HL clobbers A,carry,zero,sign,parity,halfCarry,BC,DE

edFwd:

  ld a,b
  or c
  ret z
  push hl
  push bc
  call navNexLi
  pop bc
  jr c,edFwd1
  pop de
  dec bc
  jr edFwd

; EditorForwardLast

edFwd1:

  pop hl
  ret

; HL, a line start, BC lines back, or
; the first line.
;@ROUTINE in BC,HL out HL clobbers A,carry,zero,sign,parity,halfCarry,BC,DE

edBack:

  ld a,b
  or c
  ret z
  ld a,h
  or l
  ret z
  dec hl
  push bc
  call navLinSt
  pop bc
  dec bc
  jr edBack

; Tab with a selection, and Shift-Tab:
; each line from the selection's first
; to its last gains two spaces, or loses
; up to two leading ones. A selection
; ending in column 1 leaves that line
; out. Shift-Tab with no selection takes
; the cursor's line. The lines go from
; the last up, so the earlier offsets
; stay; the selection then covers them.

edInd:

  xor a
  jr edBlk

; EditorOutdent

edOutd:

  ld a,1

; EditorBlock

edBlk:

  ld (EdOut),a
  ld hl,(Cursor)
  ld (EdLo),hl
  ld (EdHi),hl
  ld a,(SelOn)
  or a
  jr z,edBlk1
  ld hl,(SelLo)
  ld (EdLo),hl
  ld hl,(SelHi)
  ld (EdHi),hl

; EditorBlockRange

edBlk1:

  ld hl,0
  ld (EdN),hl
  ld hl,(EdLo)
  call navLinSt
  ld (EdL1),hl
  ld hl,(EdHi)
  ld de,(EdLo)
  or a
  sbc hl,de
  ld hl,(EdHi)
  jr z,edBlk2    ; one place
  push hl
  call navLinSt
  pop de
  or a
  sbc hl,de
  ex de,hl
  jr nz,edBlk2
  dec hl         ; column 1: the line
                 ; before

; EditorBlockLast

edBlk2:

  call navLinSt

; HL: the line to change.

edBlklo:

  ld (EdP),hl
  ld a,(EdOut)
  or a
  jr nz,edBlkou
  ld (DocSta),hl
  ld hl,0
  ld (DocRem),hl
  ld hl,2
  ld (DocIns),hl
  ld hl,EdTwo
  ld (DocInp),hl
  call docSpl
  jr c,edBlkf
  ld hl,(EdN)
  inc hl
  inc hl
  ld (EdN),hl
  jr edBlknx

; Up to two leading spaces go.

edBlkou:

  ld b,0
  push hl
  rst $20
  pop hl
  cp ' '
  jr nz,edBlko1
  inc b
  inc hl
  rst $20
  cp ' '
  jr nz,edBlko1
  inc b

; EditorBlockOutdentCount

edBlko1:

  ld a,b
  or a
  jr z,edBlknx
  ld hl,(EdP)
  ld (DocSta),hl
  ld l,b
  ld h,0
  ld (DocRem),hl
  ld de,(EdN)
  add hl,de
  ld (EdN),hl
  ld hl,0
  ld (DocIns),hl
  ld (DocInp),hl
  call docSpl
  jr c,edBlkf

; The line before, until the first.

edBlknx:

  ld hl,(EdP)
  ld de,(EdL1)
  or a
  sbc hl,de
  jr z,edBlkdo
  ld hl,(EdP)
  dec hl
  call navLinSt
  jr edBlklo

; EditorBlockFailed

edBlkf:

  call bufDocFa
  jr edBlkd1

; EditorBlockDone

edBlkdo:

  call bufCha

; The selection over the lines, or the
; cursor back by what its line lost.

edBlkd1:

  push af
  ld hl,(EdHi)
  ld de,(EdN)
  ld a,(EdOut)
  or a
  jr nz,edBlkd2
  add hl,de
  jr edBlkd3

; EditorBlockLess

edBlkd2:

  or a
  sbc hl,de
  ld de,(EdL1)
  push hl
  or a
  sbc hl,de
  pop hl
  jr nc,edBlkd3
  ex de,hl       ; not before the line

; EditorBlockCursor

edBlkd3:

  ld (Cursor),hl
  ld a,(SelOn)
  or a
  jr z,edBlkd4
  ld hl,(EdL1)
  ld (SelAnc),hl
  ld de,(Cursor)
  ld (SelLo),hl
  ld (SelHi),de
  call selDmg

; EditorBlockEnd

edBlkd4:

  pop af
  jp comCom

; The prompt, Tab's two spaces, and the
; block's state.

EdLpro:   DB    "Line: ",0
EdTwo:    DB    "  "
EdOut:    DB    0
EdLo:     DW    0
EdHi:     DW    0
EdL1:     DW    0
EdP:      DW    0
EdN:      DW    0
