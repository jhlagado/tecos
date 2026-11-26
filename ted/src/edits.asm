; More editing keys: Enter keeps the
; line's indent, Tab inserts two spaces,
; ^Y deletes the line and ^L goes to a
; line by its number.

; Enter: CR LF and the leading blanks of
; the line before the cursor, in one
; splice, so the new line starts where
; the old one did. The session's OPNEW.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL

EDENTER:

  ld hl,(CURSOR)
  call NAVLINST
  ld de,DMA
  ld a,13
  ld (de),a
  inc de
  ld a,10
  ld (de),a
  inc de
  ld b,2

; EditorEnterIndent

EDENT1:

  push hl
  push de
  ld de,(CURSOR)
  or a
  sbc hl,de
  pop de
  pop hl
  jr nc,EDENT2   ; at the cursor
  push hl
  push de
  push bc
  rst $20
  pop bc
  pop de
  pop hl
  cp ' '
  jr z,EDENT3
  cp 9
  jr nz,EDENT2

; EditorEnterBlank

EDENT3:

  ld (de),a
  inc de
  inc hl
  inc b
  ld a,b
  cp 82          ; at most 80 blanks
  jr c,EDENT1

; EditorEnterSplice

EDENT2:

  ld l,b
  ld h,0
  ld de,DMA

; Insert the HL bytes at DE at the
; cursor, which moves past them.
;@ROUTINE in DE,HL out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL

EDINS:

  ld (DOCINS),hl
  ld (DOCINP),de
  ld hl,0
  ld (DOCREM),hl
  ld hl,(CURSOR)
  ld (DOCSTA),hl
  call DOCSPL
  jp c,BUFDOCFA
  ld hl,(CURSOR)
  ld de,(DOCINS)
  add hl,de
  ld (CURSOR),hl
  jp BUFCHA

; Tab: two spaces, or with a selection
; its lines indented.

EDTAB:

  ld a,(SELON)
  or a
  jp nz,EDIND
  ld hl,2
  ld de,EDTWO
  call EDINS
  jp COMCOM

; ^Y: the cursor's line goes, its line
; end with it; the cursor stays at the
; start of the line that follows.

EDDLN:

  call SELCLR
  ld hl,(CURSOR)
  call NAVLINST
  push hl
  call NAVNEXLI
  jr nc,EDDLN1

; On the last line, to the end.

  ld hl,(LENGTH)

; EditorDeleteLineRange

EDDLN1:

  pop de
  or a
  sbc hl,de
  jp z,COMUNS    ; nothing to delete
  ld (DOCREM),hl
  ld (DOCSTA),de
  push de
  ld hl,0
  ld (DOCINS),hl
  ld (DOCINP),hl
  call DOCSPL
  pop hl
  jr c,EDFAIL
  ld (CURSOR),hl
  call NAVHORDO
  call BUFCHA
  jp COMCOM

; EditorEditFailed

EDFAIL:

  call BUFDOCFA
  jp COMCOM

; ^L: the line number asked on the
; status row; Enter goes there, its line
; in the middle of the screen, past the
; end to the last. A count starts from
; whichever is nearer, TOP or the start.

EDGOTO:

  call SELCLR
  xor a
  ld (DMA),a
  ld hl,DMA
  ld de,EDLPRO
  call LITINP
  jr c,EDGONO    ; ESC
  ld hl,DMA
  ld b,(hl)
  inc hl
  ld de,0
  ld a,b
  or a
  jr z,EDGONO

; EditorGotoDigit

EDGO1:

  ld a,(hl)
  sub '0'
  jr c,EDGOBAD
  cp 10
  jr nc,EDGOBAD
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
  djnz EDGO1
  ld a,d
  or e
  jr z,EDGO2
  dec de         ; lines count from 0

; DE the line wanted, against TOP's.

EDGO2:

  push de
  call LAYTOPUP
  pop de
  ld hl,(LAYTOPLI)
  or a
  sbc hl,de
  jr c,EDGOFW    ; below TOP
  push hl
  or a
  sbc hl,de
  pop hl
  jr nc,EDGO0    ; nearer the start
  ld b,h
  ld c,l
  ld hl,(TOP)
  call EDBACK
  jr EDGOAT

; EditorGotoFromStart

EDGO0:

  ld b,d
  ld c,e
  ld hl,0
  call EDFWD
  jr EDGOAT

; EditorGotoForward

EDGOFW:

  ld hl,(LAYTOPLI)
  ex de,hl
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ld hl,(TOP)
  call EDFWD

; The cursor at the line, TOP half a
; screen above it.

EDGOAT:

  ld (CURSOR),hl
  ld a,(TEXROWS)
  srl a
  ld c,a
  ld b,0
  call EDBACK
  ld (TOP),hl
  call NAVHORDO
  or a
  jp COMCOM

; EditorGotoBad

EDGOBAD:

  scf
  jp COMCOM

; EditorGotoNone

EDGONO:

  xor a
  ld (STATUS),a
  jp COMCOM

; HL, a line start, BC lines on, or the
; last line.
;@ROUTINE in BC,HL out HL clobbers A,carry,zero,sign,parity,halfCarry,BC,DE

EDFWD:

  ld a,b
  or c
  ret z
  push hl
  push bc
  call NAVNEXLI
  pop bc
  jr c,EDFWD1
  pop de
  dec bc
  jr EDFWD

; EditorForwardLast

EDFWD1:

  pop hl
  ret

; HL, a line start, BC lines back, or
; the first line.
;@ROUTINE in BC,HL out HL clobbers A,carry,zero,sign,parity,halfCarry,BC,DE

EDBACK:

  ld a,b
  or c
  ret z
  ld a,h
  or l
  ret z
  dec hl
  push bc
  call NAVLINST
  pop bc
  dec bc
  jr EDBACK

; Tab with a selection, and Shift-Tab:
; each line from the selection's first
; to its last gains two spaces, or loses
; up to two leading ones. A selection
; ending in column 1 leaves that line
; out. Shift-Tab with no selection takes
; the cursor's line. The lines go from
; the last up, so the earlier offsets
; stay; the selection then covers them.

EDIND:

  xor a
  jr EDBLK

; EditorOutdent

EDOUTD:

  ld a,1

; EditorBlock

EDBLK:

  ld (EDOUT),a
  ld hl,(CURSOR)
  ld (EDLO),hl
  ld (EDHI),hl
  ld a,(SELON)
  or a
  jr z,EDBLK1
  ld hl,(SELLO)
  ld (EDLO),hl
  ld hl,(SELHI)
  ld (EDHI),hl

; EditorBlockRange

EDBLK1:

  ld hl,0
  ld (EDN),hl
  ld hl,(EDLO)
  call NAVLINST
  ld (EDL1),hl
  ld hl,(EDHI)
  ld de,(EDLO)
  or a
  sbc hl,de
  ld hl,(EDHI)
  jr z,EDBLK2    ; one place
  push hl
  call NAVLINST
  pop de
  or a
  sbc hl,de
  ex de,hl
  jr nz,EDBLK2
  dec hl         ; column 1: the line
                 ; before

; EditorBlockLast

EDBLK2:

  call NAVLINST

; HL: the line to change.

EDBLKLO:

  ld (EDP),hl
  ld a,(EDOUT)
  or a
  jr nz,EDBLKOU
  ld (DOCSTA),hl
  ld hl,0
  ld (DOCREM),hl
  ld hl,2
  ld (DOCINS),hl
  ld hl,EDTWO
  ld (DOCINP),hl
  call DOCSPL
  jr c,EDBLKF
  ld hl,(EDN)
  inc hl
  inc hl
  ld (EDN),hl
  jr EDBLKNX

; Up to two leading spaces go.

EDBLKOU:

  ld b,0
  push hl
  rst $20
  pop hl
  cp ' '
  jr nz,EDBLKO1
  inc b
  inc hl
  rst $20
  cp ' '
  jr nz,EDBLKO1
  inc b

; EditorBlockOutdentCount

EDBLKO1:

  ld a,b
  or a
  jr z,EDBLKNX
  ld hl,(EDP)
  ld (DOCSTA),hl
  ld l,b
  ld h,0
  ld (DOCREM),hl
  ld de,(EDN)
  add hl,de
  ld (EDN),hl
  ld hl,0
  ld (DOCINS),hl
  ld (DOCINP),hl
  call DOCSPL
  jr c,EDBLKF

; The line before, until the first.

EDBLKNX:

  ld hl,(EDP)
  ld de,(EDL1)
  or a
  sbc hl,de
  jr z,EDBLKDO
  ld hl,(EDP)
  dec hl
  call NAVLINST
  jr EDBLKLO

; EditorBlockFailed

EDBLKF:

  call BUFDOCFA
  jr EDBLKD1

; EditorBlockDone

EDBLKDO:

  call BUFCHA

; The selection over the lines, or the
; cursor back by what its line lost.

EDBLKD1:

  push af
  ld hl,(EDHI)
  ld de,(EDN)
  ld a,(EDOUT)
  or a
  jr nz,EDBLKD2
  add hl,de
  jr EDBLKD3

; EditorBlockLess

EDBLKD2:

  or a
  sbc hl,de
  ld de,(EDL1)
  push hl
  or a
  sbc hl,de
  pop hl
  jr nc,EDBLKD3
  ex de,hl       ; not before the line

; EditorBlockCursor

EDBLKD3:

  ld (CURSOR),hl
  ld a,(SELON)
  or a
  jr z,EDBLKD4
  ld hl,(EDL1)
  ld (SELANC),hl
  ld de,(CURSOR)
  ld (SELLO),hl
  ld (SELHI),de
  call SELDMG

; EditorBlockEnd

EDBLKD4:

  pop af
  jp COMCOM

; The prompt, Tab's two spaces, and the
; block's state.

EDLPRO:   DB    "Line: ",0
EDTWO:    DB    "  "
EDOUT:    DB    0
EDLO:     DW    0
EDHI:     DW    0
EDL1:     DW    0
EDP:      DW    0
EDN:      DW    0
