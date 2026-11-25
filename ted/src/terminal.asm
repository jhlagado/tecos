; Shadow screen. While it is on,
; presentation output is not sent:
; OUTBYT feeds this interpreter of the
; editor's own terminal subset, which
; draws into the wanted screen and marks
; the rows it writes. Before the editor
; waits for a key, TRMFLU compares each
; marked row with the shown screen,
; sends only the span that differs, uses
; ESC [ K for a blank tail, and then
; places the cursor. A keystroke that
; changes one cell sends a few bytes
; instead of a repainted
; row and status row.
;
; Cells hold ASCII with bit 7 set for
; reverse video. Each screen row is
; found through a row map (TRMWMAP,
; TRMSMAP), so moving rows rotates the
; maps. The bell is sent at once.

; EditorTerminalCodeStart

TRMCODST:

; Clear the terminal directly, then
; route output through the shadow screen
; with both screens blank. Used for
; every full repaint.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorTerminalOn

TRMON:

  call TRMOFF
  ld de,CLEHOM
  call OUTTEX

; TEC-OS: the text rows are the scroll
; region, so moving them never disturbs
; the status row

  ld a,(TRMICH)
  or a
  call nz,TRMREG
  ld hl,SCRWAN
  ld de,SCRWAN+1
  ld bc,2*MAXCOL*MAXROW-1
  ld (hl),' '
  ldir

; rows in order: want
; slots, then shown slots

  ld hl,TRMWMAP
  xor a

; EditorTerminalOnMap

TRMONMP:

  ld (hl),a
  inc hl
  inc a
  cp 2*MAXROW
  jr nz,TRMONMP
  ld hl,SCRDIR
  ld b,MAXROW
  call TRMZERO
  ld (TRMPV),a
  ld hl,TRMROW
  ld b,TRMSTAN
  call TRMZERO
  ld (TRMHINT),a
  inc a
  ld (TRMSHA),a
  ret

; Send ESC [ 1 ; T r: the text rows are
; the scroll region. The terminal homes
; its cursor, where the clear left it.
;@ROUTINE out A clobbers carry,zero,sign,parity,halfCarry,BC
; EditorTerminalRegion

TRMREG:

  ld a,27
  rst $08
  ld a,'['
  rst $08
  ld a,'1'
  rst $08
  ld a,';'
  rst $08
  ld a,(TEXROWS)
  call TRMDEC
  ld a,'r'
  rst $08
  ret

; Zero B bytes from HL. Returns A = 0.
;@ROUTINE in B,HL out A,B,HL clobbers carry,zero,sign,parity,halfCarry
; EditorTerminalZero

TRMZERO:

  xor a

; EditorTerminalZeroLoop

TRMZERLO:

  ld (hl),a
  inc hl
  djnz TRMZERLO
  ret

;@ROUTINE out A clobbers carry,zero,sign,parity,halfCarry
; EditorTerminalOff

TRMOFF:

  xor a
  ld (TRMSHA),a
  ret

; Interpret one presentation byte in E.
;@ROUTINE in E out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorTerminalPut

TRMPUT:

  ld a,(TRMESC)
  or a
  jr nz,TRMSEQ
  ld a,e
  cp ' '
  jr nc,TRMCHR
  cp 27
  jr z,TRMESCST
  cp 13
  jr z,TRMCR
  cp 10
  jr z,TRMLF
  cp 7
  ret nz
  ld c,6
  jp CALLBDOS

; EditorTerminalEscapeStart

TRMESCST:

  ld a,1
  ld (TRMESC),a
  ret

; EditorTerminalCarriageReturn

TRMCR:

  xor a
  ld (TRMCOL),a
  ld (TRMPV),a
  ret

; EditorTerminalLineFeed

TRMLF:

  ld hl,TRMROW
  inc (hl)
  xor a
  ld (TRMPV),a
  ret

; Characters follow each other along a
; row, so the cell address is worked out
; once after each cursor move
; and then advanced.
; EditorTerminalCharacter

TRMCHR:

  ld a,(TRMCOL)
  ld hl,COLUMNS
  cp (hl)
  ret nc
  ld c,a
  inc a
  ld (TRMCOL),a
  ld a,(TRMATT)
  or e
  ld e,a
  ld hl,(TRMPTR)
  ld a,(TRMPV)
  or a
  jr nz,TRMCHRP
  ld a,(TRMROW)
  call TRMWAD
  ld a,1
  ld (TRMPV),a

; EditorTerminalCharacterPointer

TRMCHRP:

  ld a,(hl)
  inc hl
  ld (TRMPTR),hl
  cp e
  ret z
  dec hl
  ld (hl),e
  ld a,(TRMROW)

; Mark row A as written
; since the last flush.
; EditorTerminalMark

TRMMARK:

  ld e,a
  ld d,0
  ld hl,SCRDIR
  add hl,de
  ld (hl),1
  ret

; Escape sequences. TRMESC is 1 after
; ESC, 2 in the first parameter
; and 3 in the second.
; EditorTerminalSequence

TRMSEQ:

  cp 1
  jr nz,TRMPARB
  ld a,e
  cp '['
  ld a,0
  jr nz,TRMSETST
  ld (TRMPAR),a
  ld (TRMPA2),a
  ld a,2

; EditorTerminalSetState

TRMSETST:

  ld (TRMESC),a
  ret

; EditorTerminalParameterByte

TRMPARB:

  ld a,e
  sub '0'
  cp 10
  jr nc,TRMNODIG
  ld d,a
  ld hl,TRMPAR
  ld a,(TRMESC)
  cp 2
  jr z,TRMPARD
  inc hl

; EditorTerminalParameterDigit

TRMPARD:

  ld a,(hl)
  add a,a
  ld c,a
  add a,a
  add a,a
  add a,c
  add a,d
  ld (hl),a
  ret

; EditorTerminalNotDigit

TRMNODIG:

  ld a,e
  cp ';'
  ld a,3
  jr z,TRMSETST
  xor a
  ld (TRMESC),a
  ld a,e
  cp 'H'
  jr z,TRMPOS
  cp 'J'
  jr z,TRMCLS
  cp 'K'
  jr z,TRMEL
  cp 'm'
  ret nz
  ld a,(TRMPAR)
  cp 7
  ld a,$80
  jr z,TRMSATT
  xor a

; EditorTerminalSetAttribute

TRMSATT:

  ld (TRMATT),a
  ret

; EditorTerminalPosition

TRMPOS:

  ld a,(TRMPAR)
  or a
  jr z,TRMPOSR
  dec a

; EditorTerminalPositionRow

TRMPOSR:

  ld (TRMROW),a
  ld a,(TRMPA2)
  or a
  jr z,TRMPOSC
  dec a

; EditorTerminalPositionColumn

TRMPOSC:

  ld (TRMCOL),a
  xor a
  ld (TRMPV),a
  ret

; EditorTerminalClearScreen

TRMCLS:

  ld hl,SCRWAN
  ld de,SCRWAN+1
  ld bc,MAXCOL*MAXROW-1
  ld (hl),' '
  ldir
  ld hl,SCRDIR
  ld b,MAXROW

; EditorTerminalClearMark

TRMCLSMA:

  ld (hl),1
  inc hl
  djnz TRMCLSMA
  ret

; EditorTerminalEraseLine

TRMEL:

  ld a,(TRMCOL)
  ld c,a
  ld a,(COLUMNS)
  sub c
  ret z
  ret c
  ld b,a
  ld a,(TRMROW)
  call TRMWAD

; EditorTerminalEraseLoop

TRMELLO:

  ld (hl),' '
  inc hl
  djnz TRMELLO
  ld a,(TRMROW)
  jp TRMMARK

; HL = wanted cell and DE = shown cell
; at row A, column C. Preserves BC.
;@ROUTINE in A,C out HL,DE clobbers A,carry,zero,sign,parity,halfCarry
; EditorTerminalBothAddresses

TRMRWS:

  push af
  ld hl,TRMSMAP
  call TRMMAPA
  ex de,hl
  pop af

; HL = wanted cell at row A, column C.
; Preserves BC, DE.
;@ROUTINE in A,C out HL clobbers A,carry,zero,sign,parity,halfCarry
; EditorTerminalWantAddress

TRMWAD:

  push de
  ld hl,TRMWMAP
  call TRMMAPA
  pop de
  ret

; HL = SCRWAN + slot * MAXCOL + C, the
; slot read from the row map at HL for
; row A. Preserves BC.
;@ROUTINE in A,C,HL out HL clobbers A,carry,zero,sign,parity,halfCarry,DE
; EditorTerminalMapAddress

TRMMAPA:

  ld e,a
  ld d,0
  add hl,de
  ld l,(hl)
  ld h,d
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  ld d,h
  ld e,l
  add hl,hl
  add hl,hl
  add hl,de
  ld e,c
  ld d,0
  add hl,de
  ld de,SCRWAN
  add hl,de
  ret

; Rotate the first T entries of the row
; map at HL (T text rows): A = 4 moves
; the rows up, so row 0's slot becomes
; the last text row's; otherwise down.
;@ROUTINE in A,HL clobbers A,carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorTerminalRotate

TRMROT:

  ld d,a
  ld a,(TEXROWS)
  dec a
  ld c,a
  ld b,0
  ld a,d
  cp 4
  jr nz,TRMRODN
  ld a,(hl)
  ld d,h
  ld e,l
  inc hl
  ldir
  ld (de),a
  ret

; EditorTerminalRotateDown

TRMRODN:

  add hl,bc
  ld a,(hl)
  ld d,h
  ld e,l
  dec hl
  lddr
  ld (de),a
  ret

; Move the wanted text rows one row up
; (A = 4) or down (A = 5) after the view
; moved a line. The vacated row is drawn
; next. On the TEC-OS console, TRMHINT
; records the same move for the terminal
; flush and only the new row is marked.
; Elsewhere every text row is marked
; and redrawn.
;@ROUTINE in A clobbers A,carry,zero,sign,parity,halfCarry,C,DE,HL
; EditorTerminalMove

TRMMOVE:

  push bc
  ld hl,TRMWMAP
  call TRMROT
  xor a
  ld (TRMPV),a
  pop bc         ; B = the new row
  ld a,(TRMICH)
  or a
  jr z,TRMMVALL
  ld a,b
  or a
  ld a,5         ; new row 0: the text
                 ; moved down
  jr z,TRMMVHI
  ld a,4

; EditorTerminalMoveHintSet

TRMMVHI:

  ld (TRMHINT),a
  ld a,b
  jp TRMMARK

; EditorTerminalMoveAll

TRMMVALL:

  ld hl,SCRDIR
  ld a,(TEXROWS)
  ld c,a

; EditorTerminalMoveMarkLoop

TRMMVML:

  ld (hl),1
  inc hl
  dec c
  jr nz,TRMMVML
  ret

; Send the differences of every marked
; row, then place the cursor where the
; presentation left it.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorTerminalFlush

TRMFLU:

  ld a,(TRMSHA)
  or a
  ret z
  call TRMSCRL
  call TRMLMV
  xor a
  ld (TRMFR),a

; EditorTerminalFlushRow

TRMFLRO:

  ld a,(TRMFR)
  ld e,a
  ld d,0
  ld hl,SCRDIR
  add hl,de
  ld a,(hl)
  or a
  jr z,TRMFLNX
  ld (hl),0
  call TRMROWF

; EditorTerminalFlushNext

TRMFLNX:

  ld hl,TRMFR
  inc (hl)
  ld a,(TEXROWS)
  cp (hl)
  jr nc,TRMFLRO
  ld a,(TRMROW)
  ld b,a
  ld a,(TRMCOL)
  ld c,a
  jp TRMGO

; On TEC-OS's console, when the first
; and last text rows were both written
; and the wanted text rows are the shown
; ones moved up or down a line, move the
; terminal's rows instead of redrawing
; them: one line delete or insert at the
; top of the scroll region, which is the
; text rows, so the status row stays
; put. The shown screen moves the same
; way and the rows are then compared as
; usual, which leaves only
; the new line to draw.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorTerminalScroll

TRMSCRL:

  ld a,(TRMICH)
  or a
  ret z
  ld a,(TEXROWS)
  dec a
  ret z
  ld e,a
  ld d,0
  ld hl,SCRDIR
  ld b,(hl)
  add hl,de
  ld a,(hl)
  or b
  ret z          ; neither end written
  ld a,(TRMHINT)
  or a
  jr nz,TRMSCHI
  ld a,(hl)
  and b
  ret z          ; a moved picture
                 ; writes both ends

; EditorTerminalScrollHinted

TRMSCHI:

  ld hl,TRMHINT
  ld a,(hl)
  ld (hl),0
  or a
  jr nz,TRMSCGO  ; the presenter moved
                 ; the text itself
  ld de,$0001    ; want rows 0.. against
                 ; shown rows 1..
  call TRMRCMP
  ld a,4
  jr z,TRMSCGO
  ld de,$0100    ; want rows 1.. against
                 ; shown rows 0..
  call TRMRCMP
  ret nz
  ld a,5

; EditorTerminalScrollGo

TRMSCGO:

  ld (TRMKB),a   ; 4: text moved up, 5:
                 ; down
  cp 4
  ld a,'M'
  jr z,TRMSCG1
  ld a,'L'

; EditorTerminalScrollGoLine

TRMSCG1:

; one line delete or insert at the top
; of the scroll region, which ends above
; the status row

  ld b,0
  call TRMLINE
  ld a,(TRMKB)
  ld hl,TRMSMAP
  call TRMROT
  ld a,(TRMKB)   ; the shown row that
                 ; came free is blank
  cp 4
  ld a,0
  jr nz,TRMSCBR
  ld a,(TEXROWS)
  dec a

; EditorTerminalScrollBlankRow

TRMSCBR:

  ld c,0
  call TRMRWS
  ld b,MAXCOL
  ld a,' '

; EditorTerminalScrollBlankLoop

TRMSCBLO:

  ld (de),a
  inc de
  djnz TRMSCBLO
  ret

; Z when the T-1 wanted rows from row D
; equal the shown rows from row E.
;@ROUTINE in DE out A,zero clobbers carry,sign,parity,halfCarry,BC,DE,HL
; EditorTerminalRowsCompare

TRMRCMP:

  ld a,(TEXROWS)
  dec a
  ld b,a

; EditorTerminalRowsCompareLoop

TRMRCLO:

  push bc
  push de
  ld a,e
  ld c,0
  call TRMRWS    ; DE = shown row E
  pop hl
  push hl
  ld a,h
  call TRMWAD    ; HL = wanted row D
  ld a,(COLUMNS)
  ld b,a
  call TRMSAMB
  pop de
  pop bc
  ret nz
  inc d
  inc e
  djnz TRMRCLO
  xor a          ; every row the same
  ret

; On TEC-OS's console, when a line came
; or went inside the text rows, as Enter
; or joining two lines does, move the
; terminal's rows below it with one
; line insert or delete, as TRMSCRL does
; for the whole screen. The first marked
; row F and the one after are tried as
; the row K where it happened; the last
; text row must be marked, as a moved
; picture marks it.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorTerminalLineMove

TRMLMV:

  ld a,(TRMICH)
  or a
  ret z
  ld a,(TEXROWS)
  cp 3
  ret c
  ld b,a
  ld c,0
  ld hl,SCRDIR

; EditorTerminalLineMoveFirst

TRMLMF1:

  ld a,(hl)
  or a
  jr nz,TRMLMF2
  inc hl
  inc c
  djnz TRMLMF1
  ret            ; no row marked

; EditorTerminalLineMoveFound

TRMLMF2:

  ld a,(TEXROWS)
  dec a
  ld e,a
  ld d,0
  ld hl,SCRDIR
  add hl,de
  ld a,(hl)
  or a
  ret z          ; last row not written
  push bc
  ld a,c
  call TRMLMK
  pop bc
  ret c
  ld a,c
  inc a

; Try row A as K: carry when the rows
; from K were moved.
;@ROUTINE in A out A,carry clobbers zero,sign,parity,halfCarry,BC,DE,HL
; EditorTerminalLineMoveAt

TRMLMK:

  ld (TRMFR),a
  ld b,a
  ld a,(TEXROWS)
  dec a
  sub b
  jr z,TRMLMNO
  jr c,TRMLMNO
  ld b,a         ; rows below K
  push bc
  ld a,(TRMFR)
  ld c,0
  call TRMRWS
  ld a,(COLUMNS)
  ld b,a
  call TRMSAMB
  pop bc
  jr z,TRMLMNO   ; row K is shown as
                 ; wanted: no move
  push bc
  ld a,(TRMFR)
  ld e,a
  ld d,a
  inc d          ; wanted K+1.. against
  call TRMRCLO   ; shown K..: inserted
  pop bc
  ld a,'L'
  jr z,TRMLMGO
  ld a,(TRMFR)
  ld d,a
  ld e,a
  inc e          ; wanted K.. against
  call TRMRCLO   ; shown K+1..: deleted
  jr nz,TRMLMNO
  ld a,'M'

; EditorTerminalLineMoveGo

TRMLMGO:

  ld (TRMKB),a
  ld a,(TRMFR)
  ld b,a
  ld a,(TRMKB)
  call TRMLINE
  ld a,(TRMFR)
  ld e,a
  ld d,0
  ld hl,TRMSMAP
  add hl,de      ; the shown map at K
  ld a,(TEXROWS)
  dec a
  sub e
  ld c,a
  ld b,0
  ld a,(TRMKB)
  cp 'M'
  jr z,TRMLMUP
  add hl,bc      ; inserted: the last
  ld a,(hl)      ; row's slot comes to
  ld d,h         ; K, blank
  ld e,l
  dec hl
  lddr
  ld (de),a
  ld a,(TRMFR)
  jr TRMLMBL

; EditorTerminalLineMoveUp

TRMLMUP:

  ld a,(hl)      ; deleted: K's slot
  ld d,h         ; goes last, blank
  ld e,l
  inc hl
  ldir
  ld (de),a
  ld a,(TEXROWS)
  dec a

; EditorTerminalLineMoveBlank

TRMLMBL:

  call TRMSCBR
  scf
  ret

; EditorTerminalLineMoveNo

TRMLMNO:

  or a
  ret

; Send ESC [ A at row B, column 1:
; insert (L) or delete (M) a line there.
; TEC-OS leaves the cursor in column 1.
;@ROUTINE in A,B out A clobbers carry,zero,sign,parity,halfCarry,BC
; EditorTerminalLine

TRMLINE:

  ld (TRMKK),a
  ld c,0
  call TRMGO
  ld a,27
  rst $08
  ld a,'['
  rst $08
  ld a,(TRMKK)
  rst $08
  ret

; One marked row: F is the first
; differing cell, L1 one past the last,
; and K one past the last wanted cell
; that is not a plain space (20h).
; Reverse-video space (A0h) is kept.
; Cells F to min(L1, K) - 1 are sent.
; Differences from K on are
; cleared with ESC [ K.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorTerminalRowFlush

TRMROWF:

  ld a,(TRMFR)
  ld c,0
  call TRMRWS
  ld (TRMWP),hl
  ld (TRMSP),de
  ld a,(COLUMNS)
  ld b,a
  ld c,0

; EditorTerminalFirstLoop

TRMFIRLO:

  ld a,(de)
  cp (hl)
  jr nz,TRMFIRST
  inc hl
  inc de
  inc c
  djnz TRMFIRLO
  ret

; EditorTerminalFirst

TRMFIRST:

  ld a,c
  ld (TRMFC),a
  ld a,(COLUMNS)
  ld b,a
  ld e,a
  ld d,0
  ld hl,(TRMSP)
  add hl,de
  push hl
  ld hl,(TRMWP)
  add hl,de
  pop de

; EditorTerminalLastLoop

TRMLASLO:

  dec hl
  dec de
  ld a,(de)
  cp (hl)
  jr nz,TRMLAST
  djnz TRMLASLO

; EditorTerminalLast

TRMLAST:

  ld a,b
  ld (TRMLL),a
  call TRMSHIFT
  jp z,TRMROWF
  ld a,(COLUMNS)
  ld b,a
  ld e,a
  ld d,0
  ld hl,(TRMWP)
  add hl,de

; EditorTerminalKeepLoop

TRMKEELO:

  dec hl
  ld a,(hl)
  cp ' '
  jr nz,TRMKEEP
  djnz TRMKEELO

; EditorTerminalKeep

TRMKEEP:

  ld a,(TRMLL)
  cp b
  jr c,TRMSPAN
  ld a,b

; EditorTerminalSpan

TRMSPAN:

  ld (TRMKK),a
  ld a,b
  ld (TRMKB),a
  ld a,(TRMKK)
  ld hl,TRMFC
  sub (hl)
  jr z,TRMTAIL
  jr c,TRMTAIL
  ld a,(TRMFR)
  ld b,a
  ld c,(hl)
  call TRMGO
  ld a,(TRMFR)
  ld hl,TRMFC
  ld c,(hl)
  call TRMRWS
  ld a,(TRMFC)
  ld b,a
  ld a,(TRMKK)
  ld (PHYCOL),a
  sub b
  ld b,a

; EditorTerminalWriteLoop

TRMWRLO:

  ld a,(hl)
  push af
  and $80
  call TRMATR
  pop af
  ld (de),a
  and $7F
  rst $08
  inc hl
  inc de
  djnz TRMWRLO

; Differences past the last kept cell
; are blank in the wanted row and are
; cleared with ESC [ K.
; EditorTerminalTail

TRMTAIL:

  ld a,(TRMKB)
  ld hl,TRMLL
  cp (hl)
  ret nc
  ld hl,TRMFC
  cp (hl)
  jr nc,TRMTAILP
  ld a,(hl)

; EditorTerminalTailPosition

TRMTAILP:

  ld c,a
  ld a,(TRMFR)
  ld b,a
  call TRMGO
  xor a
  call TRMATR
  ld a,27
  rst $08
  ld a,'['
  rst $08
  ld a,'K'
  rst $08
  ld a,(PHYCOL)
  ld c,a
  ld a,(COLUMNS)
  sub c
  ld b,a
  ld a,(TRMFR)
  call TRMRWS

; EditorTerminalTailLoop

TRMTALO:

  ld a,' '
  ld (de),a
  inc de
  djnz TRMTALO
  ret

; On TEC-OS's console, a differing span
; of five or more cells that is the
; shown row moved one cell right or left
; from F is an inserted or deleted
; character: send ESC [ @ or ESC [ P at
; F, move the shown row the same way,
; and return Z so the row is compared
; again. NZ otherwise.
;@ROUTINE out A,zero clobbers carry,sign,parity,halfCarry,BC,DE,HL
; EditorTerminalShift

TRMSHIFT:

  ld a,(TRMICH)
  or a
  jr z,TRMSHNO
  ld a,(TRMLL)
  ld hl,TRMFC
  sub (hl)
  cp 5
  jr c,TRMSHNO
  dec a
  ld (TRMKK),a
  ld a,(TRMFR)
  ld c,(hl)
  call TRMRWS
  push hl
  push de
  inc hl
  call TRMSAME
  pop de
  pop hl
  ld a,'@'
  jr z,TRMSHGO
  inc de
  call TRMSAME
  ld a,'P'
  jr z,TRMSHGO

; EditorTerminalShiftNo

TRMSHNO:

  or 1
  ret

; EditorTerminalShiftGo

TRMSHGO:

; the final byte, until the row is
; compared again

  ld (TRMKB),a
  ld a,(TRMFR)
  ld b,a
  ld a,(TRMFC)
  ld c,a
  call TRMGO
  ld a,27
  rst $08
  ld a,'['
  rst $08
  ld a,(TRMKB)
  rst $08
  ld a,(TRMFC)
  ld c,a
  ld a,(COLUMNS)
  dec a
  sub c
  ld b,0
  ld c,a         ; cells that move: F+1
                 ; to the last column
  push bc
  ld a,(COLUMNS)
  dec a
  ld c,a
  ld a,(TRMFR)
  call TRMRWS    ; DE = last shown cell
                 ; of the row
  pop bc
  ld a,(TRMKB)
  cp '@'
  jr nz,TRMSHDEL
  ld h,d
  ld l,e
  dec hl
  lddr           ; a shift spans at
                 ; least five cells
  inc hl
  ld (hl),' '
  xor a
  ret

; EditorTerminalShiftDelete

TRMSHDEL:

  push de
  ld a,(TRMFR)
  ld hl,TRMFC
  ld c,(hl)
  call TRMRWS
  pop hl         ; HL = last shown cell
  push hl
  ld a,(TRMFC)
  ld c,a
  ld a,(COLUMNS)
  dec a
  sub c
  ld c,a
  ld b,0
  ld h,d
  ld l,e
  inc hl
  ldir
  pop hl
  ld (hl),' '
  xor a
  ret

; Z when the TRMKK cells at HL equal
; those at DE; TRMSAMB compares B cells.
;@ROUTINE in DE,HL out A,zero clobbers carry,sign,parity,halfCarry,B,DE,HL
; EditorTerminalSame

TRMSAME:

  ld a,(TRMKK)
  ld b,a

; EditorTerminalSameCount

TRMSAMB:

; EditorTerminalSameLoop

TRMSAMLO:

  ld a,(de)
  cp (hl)
  ret nz
  inc hl
  inc de
  djnz TRMSAMLO
  ret

; Move the terminal cursor to row B,
; column C unless it is already there.
; The position is kept in PHYROW and
; PHYCOL before it is sent, so nothing
; here needs the stack
; beyond the output call.
;@ROUTINE in B,C out A clobbers carry,zero,sign,parity,halfCarry,BC
; EditorTerminalGo

TRMGO:

  ld a,(PHYROW)
  cp b
  jr nz,TRMGOSE
  ld a,(PHYCOL)
  cp c
  ret z

; EditorTerminalGoSend

TRMGOSE:

  ld a,b
  ld (PHYROW),a
  ld a,c
  ld (PHYCOL),a
  ld a,27
  rst $08
  ld a,'['
  rst $08
  ld a,(PHYROW)
  inc a
  call TRMDEC
  ld a,';'
  rst $08
  ld a,(PHYCOL)
  inc a
  call TRMDEC
  ld a,'H'
  rst $08
  ret

; Select reverse video when A is 80h,
; normal when 0,
; unless already selected.
;@ROUTINE in A out A clobbers carry,zero,sign,parity,halfCarry
; EditorTerminalAttribute

TRMATR:

  push hl
  ld hl,PHYATT
  cp (hl)
  pop hl
  ret z
  ld (PHYATT),a
  or a
  ld a,'0'
  jr z,TRMATRS
  ld a,'7'

; EditorTerminalAttributeSend

TRMATRS:

  push af
  ld a,27
  rst $08
  ld a,'['
  rst $08
  pop af
  rst $08
  ld a,'m'
  rst $08
  ret

; Send A (1-99) in decimal.
;@ROUTINE in A out A clobbers carry,zero,sign,parity,halfCarry,BC
; EditorTerminalDecimal

TRMDEC:

  ld b,'0'-1

; EditorTerminalDecimalTens

TRMDECTE:

  inc b
  sub 10
  jr nc,TRMDECTE
  add a,10+'0'
  ld c,a
  ld a,b
  cp '0'
  jr z,TRMDECLO  ; A leading zero is
                 ; left out.
  rst $08

TRMDECLO:
  ld a,c
  rst $08        ; Then the last digit.
  ret

; Send A to the console now. Preserves
; BC, DE, HL in TRMSAV.
;@ROUTINE in A out A clobbers carry,zero,sign,parity,halfCarry
; EditorTerminalRaw

; RST 1's slot holds its first
; instruction, LD (TRMSAV),HL, then
; jumps here.

TRMRAW:
  ld (TRMSAV+2),de
  ld (TRMSAV+4),bc
  ld e,a
  ld c,6
  call CALLBDOS
  ld hl,(TRMSAV)
  ld de,(TRMSAV+2)
  ld bc,(TRMSAV+4)
  ret

; EditorTerminalCodeEnd

TRMCODEN:
