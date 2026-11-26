; Rows that only moved. An edit that
; adds or takes away a line, as Enter or
; joining two lines does, leaves every
; row below it the same text one row
; down or up. Layout saves the old row
; starts before it rebuilds them; the
; presenter then moves the wanted rows
; below the edit and renders only the
; rows that changed, and trmLmv moves
; the terminal's rows to match.

; Save the old row starts, the end of
; the removed bytes and the length
; change, before layBui. Layout's
; suffix damage calls it.
;@ROUTINE clobbers A,carry,zero,sign,parity,halfCarry,BC,DE,HL

laySav:

  ld hl,LayBou
  ld de,RmOld
  ld bc,2*MAXROW
  ldir
  ld a,(LayRowCo)
  ld (RmOcnt),a
  ld hl,(DocChaSt)
  ld de,(DocChaRe)
  add hl,de
  ld (RmEnd),hl
  ld hl,(DocChaIn)
  or a
  sbc hl,de
  ld (RmDel),hl
  ld a,1
  ld (RmOk),a
  xor a
  ld (RmScr),a
  ret

; After ensVie moved Top with suffix
; damage: when Top is now the old row
; 1's start and the edit is below it,
; the view scrolled one line, as Enter
; on the bottom row does. The old rows
; then move up one, LayFir with them,
; and RmScr has the presenter move the
; picture first. NC then; carry leaves
; it full damage.
;@ROUTINE out A,carry clobbers zero,sign,parity,halfCarry,BC,DE,HL

rmScrl:

  ld a,(LayDam)
  cp 2
  jr nz,rMScNo
  ld a,(RmOk)
  or a
  jr z,rMScNo
  ld a,(TrmSha)
  or a
  jr z,rMScNo
  ld a,(RmOcnt)
  cp 2
  jr c,rMScNo
  ld a,(LayFir)
  or a
  jr z,rMScNo    ; the edit on row 0
  ld hl,(RmOld+2)
  ld de,(Top)
  or a
  sbc hl,de
  jr nz,rMScNo
  ld hl,(DocChaSt)
  ld de,(RmOld+2)
  or a
  sbc hl,de
  jr c,rMScNo    ; the edit above it
  ld hl,RmOld+2
  ld de,RmOld
  ld bc,2*MAXROW-2
  ldir
  ld hl,RmOcnt
  dec (hl)
  ld hl,LayFir
  dec (hl)
  ld a,1
  ld (RmScr),a
  or a
  ret

; EditorRowMoveScrollNo

rMScNo:

  scf
  ret

; Suffix damage from row DisRow to the
; end: when the rows from some row I on
; are the old rows from J = I-1, I or
; I+1, move the wanted rows to match,
; mark them for the flush and lower
; DisEndRo to I. A deleted line leaves
; the bottom row new: RmBot is set for
; rmBotr. With no shadow screen, or no
; match, nothing changes.
;@ROUTINE clobbers A,carry,zero,sign,parity,halfCarry,BC,DE,HL

rmPres:

  ld hl,RmOk
  ld a,(hl)
  ld (hl),0
  or a
  ret z
  ld a,(TrmSha)
  or a
  ret z
  ld hl,RmScr
  ld a,(hl)
  ld (hl),0
  or a
  jr z,rmPrj
  ld a,(TexRows)
  dec a          ; the view moved a
  ld b,a         ; line first
  ld a,4
  call trmMove

; J: the first old row from DisRow that
; starts at or past the removed bytes.

rmPrj:

  ld a,(DisRow)
  ld (RmJ),a

; EditorRowMoveFindOld

rmFj:

  ld a,(RmJ)
  ld hl,RmOcnt
  cp (hl)
  ret nc         ; no old row there
  call rmOlda
  ld de,(RmEnd)
  or a
  sbc hl,de
  jr nc,rmFj1
  ld hl,RmJ
  inc (hl)
  jr rmFj

; Where it starts now, and the new row
; that starts there: J+1, J or J-1.

rmFj1:

  ld a,(RmJ)
  call rmOlda
  ld de,(RmDel)
  add hl,de
  ld (RmAt),hl
  ld a,(RmJ)
  inc a
  call rmNewt
  ld c,5         ; a line came: rows
  jr z,rmHit     ; move down
  ld a,(RmJ)
  call rmNewt
  ld c,0
  jr z,rmHit
  ld a,(RmJ)
  or a
  ret z
  dec a
  call rmNewt
  ld c,4         ; a line went: rows
  ret nz         ; move up

; Row I = A matches: C 5 down, 4 up, 0
; in place.

rmHit:

  ld (RmI),a
  ld b,a
  ld a,(DisRow)
  cp b
  jr z,rmHit1    ; I = DisRow: that row
                 ; is still rendered
  jr nc,rMNone   ; above the damage
  ld a,b
  dec a

rmHit1:

  inc a
  ld (DisEndRo),a
  ld a,c
  or a
  ret z          ; rows from I as they
                 ; were
  cp 4
  jr nz,rmDown
  ld a,1
  ld (RmBot),a
  ld a,(RmI)
  jr rmRot

; A line came: the rows from J = I-1
; move down.

rmDown:

  ld a,(RmI)
  dec a

; Rotate the wanted map's entries from
; row A to the last text row: C = 4 up,
; 5 down. Mark the rows for the flush.

rmRot:

  ld (RmJ),a
  ld e,a
  ld d,0
  ld hl,TrmWmap
  add hl,de
  ld a,(TexRows)
  dec a
  sub e
  jr z,rmMark
  ld b,0
  push bc
  ld b,c
  ld c,a
  ld a,b
  ld b,0
  cp 4
  jr z,rMRUp
  add hl,bc      ; down: the last slot
  ld a,(hl)      ; comes to row J
  ld d,h
  ld e,l
  dec hl
  lddr
  ld (de),a
  pop bc
  jr rmMark

; EditorRowMoveRotateUp

rMRUp:

  ld a,(hl)      ; up: row J's slot
  ld d,h         ; goes last
  ld e,l
  inc hl
  ldir
  ld (de),a
  pop bc

; Mark rows J to the last text row.

rmMark:

  ld a,(RmJ)
  ld e,a
  ld d,0
  ld hl,ScrDir
  add hl,de
  ld a,(TexRows)
  sub e

; EditorRowMoveMarkLoop

rmMklo:

  ld (hl),1
  inc hl
  dec a
  jr nz,rmMklo
  ret

; EditorRowMoveNone

rMNone:

  ld a,(TexRows)
  ld (DisEndRo),a
  ret

; Old row A's start in HL.
;@ROUTINE in A out HL clobbers A,carry,zero,sign,parity,halfCarry,DE

rmOlda:

  add a,a
  ld e,a
  ld d,0
  ld hl,RmOld
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  ret

; Z when new row A exists and starts at
; RmAt. A is kept.
;@ROUTINE in A out A,zero clobbers carry,sign,parity,halfCarry,BC,DE,HL

rmNewt:

  ld b,a
  ld hl,LayRowCo
  cp (hl)
  jr nc,rmNew1
  push bc
  rst $28
  pop bc
  ld de,(RmAt)
  or a
  sbc hl,de
  ld a,b
  ret

; EditorRowMoveNewAbsent

rmNew1:

  ld a,b
  or a           ; A < TexRows: NZ
  ret nz
  inc a
  ld a,b
  ret

; After the rows to DisEndRo: when a
; line went, the bottom row is new, so
; it is rendered next. Carry when there
; is none.
;@ROUTINE out A,carry clobbers zero,sign,parity,halfCarry

rmBotr:

  ld a,(RmBot)
  or a
  jp z,selXtr    ; then the selection's
  xor a
  ld (RmBot),a
  ld a,(TexRows)
  ld (DisEndRo),a
  dec a
  ld (DisRow),a
  or a
  ret

; The old row starts, the old row count,
; the end of the removed bytes, the
; length change, and the rows found.

RmOld:    DS    2*MAXROW
RmOcnt:   DB    0
RmOk:     DB    0
RmScr:    DB    0
RmBot:    DB    0
RmEnd:    DW    0
RmDel:    DW    0
RmAt:     DW    0
RmI:      DB    0
RmJ:      DB    0
