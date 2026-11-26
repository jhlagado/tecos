; Rows that only moved. An edit that
; adds or takes away a line, as Enter or
; joining two lines does, leaves every
; row below it the same text one row
; down or up. Layout saves the old row
; starts before it rebuilds them; the
; presenter then moves the wanted rows
; below the edit and renders only the
; rows that changed, and TRMLMV moves
; the terminal's rows to match.

; Save the old row starts, the end of
; the removed bytes and the length
; change, before LAYBUI. Layout's
; suffix damage calls it.
;@ROUTINE clobbers A,carry,zero,sign,parity,halfCarry,BC,DE,HL

LAYSAV:

  ld hl,LAYBOU
  ld de,RMOLD
  ld bc,2*MAXROW
  ldir
  ld a,(LAYROWCO)
  ld (RMOCNT),a
  ld hl,(DOCCHAST)
  ld de,(DOCCHARE)
  add hl,de
  ld (RMEND),hl
  ld hl,(DOCCHAIN)
  or a
  sbc hl,de
  ld (RMDEL),hl
  ld a,1
  ld (RMOK),a
  xor a
  ld (RMSCR),a
  ret

; After ENSVIE moved TOP with suffix
; damage: when TOP is now the old row
; 1's start and the edit is below it,
; the view scrolled one line, as Enter
; on the bottom row does. The old rows
; then move up one, LAYFIR with them,
; and RMSCR has the presenter move the
; picture first. NC then; carry leaves
; it full damage.
;@ROUTINE out A,carry clobbers zero,sign,parity,halfCarry,BC,DE,HL

RMSCRL:

  ld a,(LAYDAM)
  cp 2
  jr nz,RMSCNO
  ld a,(RMOK)
  or a
  jr z,RMSCNO
  ld a,(TRMSHA)
  or a
  jr z,RMSCNO
  ld a,(RMOCNT)
  cp 2
  jr c,RMSCNO
  ld a,(LAYFIR)
  or a
  jr z,RMSCNO    ; the edit on row 0
  ld hl,(RMOLD+2)
  ld de,(TOP)
  or a
  sbc hl,de
  jr nz,RMSCNO
  ld hl,(DOCCHAST)
  ld de,(RMOLD+2)
  or a
  sbc hl,de
  jr c,RMSCNO    ; the edit above it
  ld hl,RMOLD+2
  ld de,RMOLD
  ld bc,2*MAXROW-2
  ldir
  ld hl,RMOCNT
  dec (hl)
  ld hl,LAYFIR
  dec (hl)
  ld a,1
  ld (RMSCR),a
  or a
  ret

; EditorRowMoveScrollNo

RMSCNO:

  scf
  ret

; Suffix damage from row DISROW to the
; end: when the rows from some row I on
; are the old rows from J = I-1, I or
; I+1, move the wanted rows to match,
; mark them for the flush and lower
; DISENDRO to I. A deleted line leaves
; the bottom row new: RMBOT is set for
; RMBOTR. With no shadow screen, or no
; match, nothing changes.
;@ROUTINE clobbers A,carry,zero,sign,parity,halfCarry,BC,DE,HL

RMPRES:

  ld hl,RMOK
  ld a,(hl)
  ld (hl),0
  or a
  ret z
  ld a,(TRMSHA)
  or a
  ret z
  ld hl,RMSCR
  ld a,(hl)
  ld (hl),0
  or a
  jr z,RMPRJ
  ld a,(TEXROWS)
  dec a          ; the view moved a
  ld b,a         ; line first
  ld a,4
  call TRMMOVE

; J: the first old row from DISROW that
; starts at or past the removed bytes.

RMPRJ:

  ld a,(DISROW)
  ld (RMJ),a

; EditorRowMoveFindOld

RMFJ:

  ld a,(RMJ)
  ld hl,RMOCNT
  cp (hl)
  ret nc         ; no old row there
  call RMOLDA
  ld de,(RMEND)
  or a
  sbc hl,de
  jr nc,RMFJ1
  ld hl,RMJ
  inc (hl)
  jr RMFJ

; Where it starts now, and the new row
; that starts there: J+1, J or J-1.

RMFJ1:

  ld a,(RMJ)
  call RMOLDA
  ld de,(RMDEL)
  add hl,de
  ld (RMAT),hl
  ld a,(RMJ)
  inc a
  call RMNEWT
  ld c,5         ; a line came: rows
  jr z,RMHIT     ; move down
  ld a,(RMJ)
  call RMNEWT
  ld c,0
  jr z,RMHIT
  ld a,(RMJ)
  or a
  ret z
  dec a
  call RMNEWT
  ld c,4         ; a line went: rows
  ret nz         ; move up

; Row I = A matches: C 5 down, 4 up, 0
; in place.

RMHIT:

  ld (RMI),a
  ld b,a
  ld a,(DISROW)
  cp b
  jr z,RMHIT1    ; I = DISROW: that row
                 ; is still rendered
  jr nc,RMNONE   ; above the damage
  ld a,b
  dec a

RMHIT1:

  inc a
  ld (DISENDRO),a
  ld a,c
  or a
  ret z          ; rows from I as they
                 ; were
  cp 4
  jr nz,RMDOWN
  ld a,1
  ld (RMBOT),a
  ld a,(RMI)
  jr RMROT

; A line came: the rows from J = I-1
; move down.

RMDOWN:

  ld a,(RMI)
  dec a

; Rotate the wanted map's entries from
; row A to the last text row: C = 4 up,
; 5 down. Mark the rows for the flush.

RMROT:

  ld (RMJ),a
  ld e,a
  ld d,0
  ld hl,TRMWMAP
  add hl,de
  ld a,(TEXROWS)
  dec a
  sub e
  jr z,RMMARK
  ld b,0
  push bc
  ld b,c
  ld c,a
  ld a,b
  ld b,0
  cp 4
  jr z,RMRUP
  add hl,bc      ; down: the last slot
  ld a,(hl)      ; comes to row J
  ld d,h
  ld e,l
  dec hl
  lddr
  ld (de),a
  pop bc
  jr RMMARK

; EditorRowMoveRotateUp

RMRUP:

  ld a,(hl)      ; up: row J's slot
  ld d,h         ; goes last
  ld e,l
  inc hl
  ldir
  ld (de),a
  pop bc

; Mark rows J to the last text row.

RMMARK:

  ld a,(RMJ)
  ld e,a
  ld d,0
  ld hl,SCRDIR
  add hl,de
  ld a,(TEXROWS)
  sub e

; EditorRowMoveMarkLoop

RMMKLO:

  ld (hl),1
  inc hl
  dec a
  jr nz,RMMKLO
  ret

; EditorRowMoveNone

RMNONE:

  ld a,(TEXROWS)
  ld (DISENDRO),a
  ret

; Old row A's start in HL.
;@ROUTINE in A out HL clobbers A,carry,zero,sign,parity,halfCarry,DE

RMOLDA:

  add a,a
  ld e,a
  ld d,0
  ld hl,RMOLD
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  ret

; Z when new row A exists and starts at
; RMAT. A is kept.
;@ROUTINE in A out A,zero clobbers carry,sign,parity,halfCarry,BC,DE,HL

RMNEWT:

  ld b,a
  ld hl,LAYROWCO
  cp (hl)
  jr nc,RMNEW1
  push bc
  rst $28
  pop bc
  ld de,(RMAT)
  or a
  sbc hl,de
  ld a,b
  ret

; EditorRowMoveNewAbsent

RMNEW1:

  ld a,b
  or a           ; A < TEXROWS: NZ
  ret nz
  inc a
  ld a,b
  ret

; After the rows to DISENDRO: when a
; line went, the bottom row is new, so
; it is rendered next. Carry when there
; is none.
;@ROUTINE out A,carry clobbers zero,sign,parity,halfCarry

RMBOTR:

  ld a,(RMBOT)
  or a
  jp z,SELXTR    ; then the selection's
  xor a
  ld (RMBOT),a
  ld a,(TEXROWS)
  ld (DISENDRO),a
  dec a
  ld (DISROW),a
  or a
  ret

; The old row starts, the old row count,
; the end of the removed bytes, the
; length change, and the rows found.

RMOLD:    DS    2*MAXROW
RMOCNT:   DB    0
RMOK:     DB    0
RMSCR:    DB    0
RMBOT:    DB    0
RMEND:    DW    0
RMDEL:    DW    0
RMAT:     DW    0
RMI:      DB    0
RMJ:      DB    0
