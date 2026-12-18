; More editing keys: Enter keeps the
; line's indent, Tab inserts two spaces,
; ^Y deletes the line and ^L goes to a
; line by its number.

; Enter: CR LF and the leading blanks of
; the line before the cursor, in one
; splice, so the new line starts where
; the old one did. The session's OPNEW.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX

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

.ent1:

  push hl
  push de
  ld de,(Cursor)
  or a
  sbc hl,de
  pop de
  pop hl
  jr nc,.ent2    ; at the cursor
  push hl
  push de
  push bc
  rst $20
  pop bc
  pop de
  pop hl
  cp ' '
  jr z,.ent3
  cp 9
  jr nz,.ent2

; EditorEnterBlank

.ent3:

  ld (de),a
  inc de
  inc hl
  inc b
  ld a,b
  cp 82          ; at most 80 blanks
  jr c,.ent1

; EditorEnterSplice

.ent2:

  ld l,b
  ld h,0
  ld de,Dma

; Insert the HL bytes at DE at the
; cursor, which moves past them.
;@ROUTINE in DE,HL out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX

edIns:

  ld (DocIns),hl
  ex de,hl
  jp bufInsAt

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
  jr nc,.dln1

; On the last line, to the end.

  ld hl,(Length)

; EditorDeleteLineRange

.dln1:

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
  jr c,.fail
  ld (Cursor),hl
  call navHorDo
  call bufCha
  jp comCom

; EditorEditFailed

.fail:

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
  jr c,.goNo     ; ESC
  ld hl,Dma
  ld b,(hl)
  inc hl
  ld de,0
  ld a,b
  or a
  jr z,.goNo

; EditorGotoDigit

.go1:

  ld a,(hl)
  sub '0'
  jr c,.goBad
  cp 10
  jr nc,.goBad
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
  djnz .go1
  ld a,d
  or e
  jr z,.go2
  dec de         ; lines count from 0

; DE the line wanted, against Top's. It
; stays on the stack for .goat.

.go2:

  push de
  push de
  call layTopup
  pop de
  ld hl,(LayTopLi)
  or a
  sbc hl,de
  jr c,.gofw     ; below Top
  push hl
  or a
  sbc hl,de
  pop hl
  jr nc,.go0     ; nearer the start
  ld b,h
  ld c,l
  ld hl,(Top)
  call edBack
  jr .goat

; EditorGotoFromStart

.go0:

  ld b,d
  ld c,e
  ld hl,0
  call edFwd
  jr .goat

; EditorGotoForward

.gofw:

  ld hl,(LayTopLi)
  ex de,hl
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ld hl,(Top)
  call edFwd

; The cursor at the line, Top half a
; screen above it. HL is the line's
; start and BC the lines short of the
; one wanted, past the end.

.goat:

  pop de
  ex de,hl
  or a
  sbc hl,bc
  ex de,hl       ; DE the line reached.
  ld (Cursor),hl
  ld a,(TexRows)
  srl a
  ld c,a
  call edTop
  call navHorDo
  or a
  jp comCom

; EditorGotoBad

.goBad:

  scf
  jp comCom

; EditorGotoNone

.goNo:

  xor a
  ld (Status),a
  jp comCom

; Top C lines above the line at HL,
; whose number is DE, or at the first
; line. ^L and the start know the line
; they reach, so a Top that moves takes
; the top-line cache with it: LayTopLi
; from Top's line, LayOriTo at Top, bit
; 2 of LayFla set, and the rows cleared
; so that layPre rebuilds them, with no
; lines to count. The document's change
; count is acknowledged, since the start
; leaves it pending and layTopch would
; drop the cache for it; ^L has none. A
; Top already at LayOriTo keeps the
; cache as it is.

edTop:
  ld b,0
  push de        ; The line.
  push bc        ; The lines back.
  call edBack
  ld (Top),hl
  pop de
  ex (sp),hl     ; Top kept, the line.
  add hl,bc      ; Less the lines gone
  or a           ; back, those short at
  sbc hl,de      ; the start excepted.
  ex de,hl
  pop hl
  ld bc,(LayOriTo)
  or a
  sbc hl,bc
  ret z          ; Top stands.
  add hl,bc
  ld (LayOriTo),hl
  ld (LayTopLi),de
  ld hl,LayFla
  set 2,(hl)
  call docAckCh
  jp layRes

; The start's walk to the line asked for
; ends at the line at HL, BC lines short
; of StLine past the end: Top with it on
; the bottom row, where the first draw
; would put it. HL survives.

edTopSt:
  push hl
  ld de,(StLine)
  ex de,hl
  dec hl         ; StLine counts from 1.
  or a
  sbc hl,bc
  ex de,hl
  ld a,(TexRows)
  dec a
  ld c,a
  call edTop
  pop hl
  ret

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
  jr c,.fwd1
  pop de
  dec bc
  jr edFwd

; EditorForwardLast

.fwd1:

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
  jr z,.blk1
  ld hl,(SelLo)
  ld (EdLo),hl
  ld hl,(SelHi)
  ld (EdHi),hl

; EditorBlockRange

.blk1:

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
  jr z,.blk2     ; one place
  push hl
  call navLinSt
  pop de
  or a
  sbc hl,de
  ex de,hl
  jr nz,.blk2
  dec hl         ; column 1: the line
                 ; before

; EditorBlockLast

.blk2:

  call navLinSt

; HL: the line to change.

.blklo:

  ld (EdP),hl
  ld a,(EdOut)
  or a
  jr nz,.blkou
  ld (DocSta),hl
  ld hl,0
  ld (DocRem),hl
  ld hl,2
  ld (DocIns),hl
  ld hl,EdTwo
  ld (DocInp),hl
  call docSpl
  jr c,.blkf
  ld hl,(EdN)
  inc hl
  inc hl
  ld (EdN),hl
  jr .blknx

; Up to two leading spaces go.

.blkou:

  ld b,0
  push hl
  rst $20
  pop hl
  cp ' '
  jr nz,.blko1
  inc b
  inc hl
  rst $20
  cp ' '
  jr nz,.blko1
  inc b

; EditorBlockOutdentCount

.blko1:

  ld a,b
  or a
  jr z,.blknx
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
  jr c,.blkf

; The line before, until the first.

.blknx:

  ld hl,(EdP)
  ld de,(EdL1)
  or a
  sbc hl,de
  jr z,.blkdo
  ld hl,(EdP)
  dec hl
  call navLinSt
  jr .blklo

; EditorBlockFailed

.blkf:

  call bufDocFa
  jr .blkd1

; EditorBlockDone

.blkdo:

  call bufCha

; The selection over the lines, or the
; cursor back by what its line lost.

.blkd1:

  push af
  ld hl,(EdHi)
  ld de,(EdN)
  ld a,(EdOut)
  or a
  jr nz,.blkd2
  add hl,de
  jr .blkd3

; EditorBlockLess

.blkd2:

  or a
  sbc hl,de
  ld de,(EdL1)
  push hl
  or a
  sbc hl,de
  pop hl
  jr nc,.blkd3
  ex de,hl       ; not before the line

; EditorBlockCursor

.blkd3:

  ld (Cursor),hl
  ld a,(SelOn)
  or a
  jr z,.blkd4
  ld hl,(EdL1)
  ld (SelAnc),hl
  ld de,(Cursor)
  ld (SelLo),hl
  ld (SelHi),de
  call selDmg

; EditorBlockEnd

.blkd4:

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
