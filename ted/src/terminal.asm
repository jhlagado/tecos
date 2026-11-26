; Shadow screen. While it is on,
; presentation output is not sent:
; outByt feeds this interpreter of the
; editor's own terminal subset, which
; draws into the wanted screen and marks
; the rows it writes. Before the editor
; waits for a key, trmFlu compares each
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
; found through a row map (TrmWmap,
; TrmSmap), so moving rows rotates the
; maps. The bell is sent at once.

; EditorTerminalCodeStart

trmCodst:

; Clear the terminal directly, then
; route output through the shadow screen
; with both screens blank. Used for
; every full repaint.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorTerminalOn

trmOn:

  call trmOff
  ld de,CleHom
  call outTex

; TEC-OS: the text rows are the scroll
; region, so moving them never disturbs
; the status row

  ld a,(TrmIch)
  or a
  call nz,trmReg
  ld hl,ScrWan
  ld de,ScrWan+1
  ld bc,2*MAXCOL*MAXROW-1
  ld (hl),' '
  ldir

; rows in order: want
; slots, then shown slots

  ld hl,TrmWmap
  xor a

; EditorTerminalOnMap

trmOnmp:

  ld (hl),a
  inc hl
  inc a
  cp 2*MAXROW
  jr nz,trmOnmp
  ld hl,ScrDir
  ld b,MAXROW
  call trmZero
  ld (TrmPv),a
  ld hl,TrmRow
  ld b,TRMSTAN
  call trmZero
  ld (TrmHint),a
  inc a
  ld (TrmSha),a
  ret

; Send ESC [ 1 ; T r: the text rows are
; the scroll region. The terminal homes
; its cursor, where the clear left it.
;@ROUTINE out A clobbers carry,zero,sign,parity,halfCarry,BC
; EditorTerminalRegion

trmReg:

  ld a,27
  rst $08
  ld a,'['
  rst $08
  ld a,'1'
  rst $08
  ld a,';'
  rst $08
  ld a,(TexRows)
  call trmDec
  ld a,'r'
  rst $08
  ret

; Zero B bytes from HL. Returns A = 0.
;@ROUTINE in B,HL out A,B,HL clobbers carry,zero,sign,parity,halfCarry
; EditorTerminalZero

trmZero:

  xor a

; EditorTerminalZeroLoop

trmZerlo:

  ld (hl),a
  inc hl
  djnz trmZerlo
  ret

;@ROUTINE out A clobbers carry,zero,sign,parity,halfCarry
; EditorTerminalOff

trmOff:

  xor a
  ld (TrmSha),a
  ret

; Interpret one presentation byte in E.
;@ROUTINE in E out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorTerminalPut

trmPut:

  ld a,(TrmEsc)
  or a
  jr nz,trmSeq
  ld a,e
  cp ' '
  jr nc,trmChr
  cp 27
  jr z,trmEscst
  cp 13
  jr z,trmCr
  cp 10
  jr z,trmLf
  cp 7
  ret nz
  ld c,6
  jp callBdos

; EditorTerminalEscapeStart

trmEscst:

  ld a,1
  ld (TrmEsc),a
  ret

; EditorTerminalCarriageReturn

trmCr:

  xor a
  ld (TrmCol),a
  ld (TrmPv),a
  ret

; EditorTerminalLineFeed

trmLf:

  ld hl,TrmRow
  inc (hl)
  xor a
  ld (TrmPv),a
  ret

; Characters follow each other along a
; row, so the cell address is worked out
; once after each cursor move
; and then advanced.
; EditorTerminalCharacter

trmChr:

  ld a,(TrmCol)
  ld hl,Columns
  cp (hl)
  ret nc
  ld c,a
  inc a
  ld (TrmCol),a
  ld a,(TrmAtt)
  or e
  ld e,a
  ld hl,(TrmPtr)
  ld a,(TrmPv)
  or a
  jr nz,trmChrp
  ld a,(TrmRow)
  call trmWad
  ld a,1
  ld (TrmPv),a

; EditorTerminalCharacterPointer

trmChrp:

  ld a,(hl)
  inc hl
  ld (TrmPtr),hl
  cp e
  ret z
  dec hl
  ld (hl),e
  ld a,(TrmRow)

; Mark row A as written
; since the last flush.
; EditorTerminalMark

trmMark:

  ld e,a
  ld d,0
  ld hl,ScrDir
  add hl,de
  ld (hl),1
  ret

; Escape sequences. TrmEsc is 1 after
; ESC, 2 in the first parameter
; and 3 in the second.
; EditorTerminalSequence

trmSeq:

  cp 1
  jr nz,trmParb
  ld a,e
  cp '['
  ld a,0
  jr nz,trmSetst
  ld (TrmPar),a
  ld (TrmPa2),a
  ld a,2

; EditorTerminalSetState

trmSetst:

  ld (TrmEsc),a
  ret

; EditorTerminalParameterByte

trmParb:

  ld a,e
  sub '0'
  cp 10
  jr nc,trmNodig
  ld d,a
  ld hl,TrmPar
  ld a,(TrmEsc)
  cp 2
  jr z,trmPard
  inc hl

; EditorTerminalParameterDigit

trmPard:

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

trmNodig:

  ld a,e
  cp ';'
  ld a,3
  jr z,trmSetst
  xor a
  ld (TrmEsc),a
  ld a,e
  cp 'H'
  jr z,trmPos
  cp 'J'
  jr z,trmCls
  cp 'K'
  jr z,trmEl
  cp 'm'
  ret nz
  ld a,(TrmPar)
  cp 7
  ld a,$80
  jr z,trmSatt
  xor a

; EditorTerminalSetAttribute

trmSatt:

  ld (TrmAtt),a
  ret

; EditorTerminalPosition

trmPos:

  ld a,(TrmPar)
  or a
  jr z,trmPosr
  dec a

; EditorTerminalPositionRow

trmPosr:

  ld (TrmRow),a
  ld a,(TrmPa2)
  or a
  jr z,trmPosc
  dec a

; EditorTerminalPositionColumn

trmPosc:

  ld (TrmCol),a
  xor a
  ld (TrmPv),a
  ret

; EditorTerminalClearScreen

trmCls:

  ld hl,ScrWan
  ld de,ScrWan+1
  ld bc,MAXCOL*MAXROW-1
  ld (hl),' '
  ldir
  ld hl,ScrDir
  ld b,MAXROW

; EditorTerminalClearMark

trmClsma:

  ld (hl),1
  inc hl
  djnz trmClsma
  ret

; EditorTerminalEraseLine

trmEl:

  ld a,(TrmCol)
  ld c,a
  ld a,(Columns)
  sub c
  ret z
  ret c
  ld b,a
  ld a,(TrmRow)
  call trmWad

; EditorTerminalEraseLoop

trmEllo:

  ld (hl),' '
  inc hl
  djnz trmEllo
  ld a,(TrmRow)
  jp trmMark

; HL = wanted cell and DE = shown cell
; at row A, column C. Preserves BC.
;@ROUTINE in A,C out HL,DE clobbers A,carry,zero,sign,parity,halfCarry
; EditorTerminalBothAddresses

trmRws:

  push af
  ld hl,TrmSmap
  call trmMapa
  ex de,hl
  pop af

; HL = wanted cell at row A, column C.
; Preserves BC, DE.
;@ROUTINE in A,C out HL clobbers A,carry,zero,sign,parity,halfCarry
; EditorTerminalWantAddress

trmWad:

  push de
  ld hl,TrmWmap
  call trmMapa
  pop de
  ret

; HL = ScrWan + slot * MAXCOL + C, the
; slot read from the row map at HL for
; row A. Preserves BC.
;@ROUTINE in A,C,HL out HL clobbers A,carry,zero,sign,parity,halfCarry,DE
; EditorTerminalMapAddress

trmMapa:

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
  ld de,ScrWan
  add hl,de
  ret

; Rotate the first T entries of the row
; map at HL (T text rows): A = 4 moves
; the rows up, so row 0's slot becomes
; the last text row's; otherwise down.
;@ROUTINE in A,HL clobbers A,carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorTerminalRotate

trmRot:

  ld d,a
  ld a,(TexRows)
  dec a
  ld c,a
  ld b,0
  ld a,d
  cp 4
  jr nz,trmRodn
  ld a,(hl)
  ld d,h
  ld e,l
  inc hl
  ldir
  ld (de),a
  ret

; EditorTerminalRotateDown

trmRodn:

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
; next. On the TEC-OS console, TrmHint
; records the same move for the terminal
; flush and only the new row is marked.
; Elsewhere every text row is marked
; and redrawn.
;@ROUTINE in A clobbers A,carry,zero,sign,parity,halfCarry,C,DE,HL
; EditorTerminalMove

trmMove:

  push bc
  ld hl,TrmWmap
  call trmRot
  xor a
  ld (TrmPv),a
  pop bc         ; B = the new row
  ld a,(TrmIch)
  or a
  jr z,trmMvall
  ld a,b
  or a
  ld a,5         ; new row 0: the text
                 ; moved down
  jr z,trmMvhi
  ld a,4

; EditorTerminalMoveHintSet

trmMvhi:

  ld (TrmHint),a
  ld a,b
  jp trmMark

; EditorTerminalMoveAll

trmMvall:

  ld hl,ScrDir
  ld a,(TexRows)
  ld c,a

; EditorTerminalMoveMarkLoop

trmMvml:

  ld (hl),1
  inc hl
  dec c
  jr nz,trmMvml
  ret

; Send the differences of every marked
; row, then place the cursor where the
; presentation left it.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorTerminalFlush

trmFlu:

  ld a,(TrmSha)
  or a
  ret z
  call trmScrl
  call trmLmv
  xor a
  ld (TrmFr),a

; EditorTerminalFlushRow

trmFlro:

  ld a,(TrmFr)
  ld e,a
  ld d,0
  ld hl,ScrDir
  add hl,de
  ld a,(hl)
  or a
  jr z,trmFlnx
  ld (hl),0
  call trmRowf

; EditorTerminalFlushNext

trmFlnx:

  ld hl,TrmFr
  inc (hl)
  ld a,(TexRows)
  cp (hl)
  jr nc,trmFlro
  ld a,(TrmRow)
  ld b,a
  ld a,(TrmCol)
  ld c,a
  jp trmGo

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

trmScrl:

  ld a,(TrmIch)
  or a
  ret z
  ld a,(TexRows)
  dec a
  ret z
  ld e,a
  ld d,0
  ld hl,ScrDir
  ld b,(hl)
  add hl,de
  ld a,(hl)
  or b
  ret z          ; neither end written
  ld a,(TrmHint)
  or a
  jr nz,trmSchi
  ld a,(hl)
  and b
  ret z          ; a moved picture
                 ; writes both ends

; EditorTerminalScrollHinted

trmSchi:

  ld hl,TrmHint
  ld a,(hl)
  ld (hl),0
  or a
  jr nz,trmScgo  ; the presenter moved
                 ; the text itself
  ld de,$0001    ; want rows 0.. against
                 ; shown rows 1..
  call trmRcmp
  ld a,4
  jr z,trmScgo
  ld de,$0100    ; want rows 1.. against
                 ; shown rows 0..
  call trmRcmp
  ret nz
  ld a,5

; EditorTerminalScrollGo

trmScgo:

  ld (TrmKb),a   ; 4: text moved up, 5:
                 ; down
  cp 4
  ld a,'M'
  jr z,trmScg1
  ld a,'L'

; EditorTerminalScrollGoLine

trmScg1:

; one line delete or insert at the top
; of the scroll region, which ends above
; the status row

  ld b,0
  call trmLine
  ld a,(TrmKb)
  ld hl,TrmSmap
  call trmRot
  ld a,(TrmKb)   ; the shown row that
                 ; came free is blank
  cp 4
  ld a,0
  jr nz,trmScbr
  ld a,(TexRows)
  dec a

; EditorTerminalScrollBlankRow

trmScbr:

  ld c,0
  call trmRws
  ld b,MAXCOL
  ld a,' '

; EditorTerminalScrollBlankLoop

trmScblo:

  ld (de),a
  inc de
  djnz trmScblo
  ret

; Z when the T-1 wanted rows from row D
; equal the shown rows from row E.
;@ROUTINE in DE out A,zero clobbers carry,sign,parity,halfCarry,BC,DE,HL
; EditorTerminalRowsCompare

trmRcmp:

  ld a,(TexRows)
  dec a
  ld b,a

; EditorTerminalRowsCompareLoop

trmRclo:

  push bc
  push de
  ld a,e
  ld c,0
  call trmRws    ; DE = shown row E
  pop hl
  push hl
  ld a,h
  call trmWad    ; HL = wanted row D
  ld a,(Columns)
  ld b,a
  call trmSamb
  pop de
  pop bc
  ret nz
  inc d
  inc e
  djnz trmRclo
  xor a          ; every row the same
  ret

; On TEC-OS's console, when a line came
; or went inside the text rows, as Enter
; or joining two lines does, move the
; terminal's rows below it with one
; line insert or delete, as trmScrl does
; for the whole screen. The first marked
; row F and the one after are tried as
; the row K where it happened; the last
; text row must be marked, as a moved
; picture marks it.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorTerminalLineMove

trmLmv:

  ld a,(TrmIch)
  or a
  ret z
  ld a,(TexRows)
  cp 3
  ret c
  ld b,a
  ld c,0
  ld hl,ScrDir

; EditorTerminalLineMoveFirst

trmLmf1:

  ld a,(hl)
  or a
  jr nz,trmLmf2
  inc hl
  inc c
  djnz trmLmf1
  ret            ; no row marked

; EditorTerminalLineMoveFound

trmLmf2:

  ld a,(TexRows)
  dec a
  ld e,a
  ld d,0
  ld hl,ScrDir
  add hl,de
  ld a,(hl)
  or a
  ret z          ; last row not written
  push bc
  ld a,c
  call trmLmk
  pop bc
  ret c
  ld a,c
  inc a

; Try row A as K: carry when the rows
; from K were moved.
;@ROUTINE in A out A,carry clobbers zero,sign,parity,halfCarry,BC,DE,HL
; EditorTerminalLineMoveAt

trmLmk:

  ld (TrmFr),a
  ld b,a
  ld a,(TexRows)
  dec a
  sub b
  jr z,trmLmno
  jr c,trmLmno
  ld b,a         ; rows below K
  push bc
  ld a,(TrmFr)
  ld c,0
  call trmRws
  ld a,(Columns)
  ld b,a
  call trmSamb
  pop bc
  jr z,trmLmno   ; row K is shown as
                 ; wanted: no move
  push bc
  ld a,(TrmFr)
  ld e,a
  ld d,a
  inc d          ; wanted K+1.. against
  call trmRclo   ; shown K..: inserted
  pop bc
  ld a,'L'
  jr z,trmLmgo
  ld a,(TrmFr)
  ld d,a
  ld e,a
  inc e          ; wanted K.. against
  call trmRclo   ; shown K+1..: deleted
  jr nz,trmLmno
  ld a,'M'

; EditorTerminalLineMoveGo

trmLmgo:

  ld (TrmKb),a
  ld a,(TrmFr)
  ld b,a
  ld a,(TrmKb)
  call trmLine
  ld a,(TrmFr)
  ld e,a
  ld d,0
  ld hl,TrmSmap
  add hl,de      ; the shown map at K
  ld a,(TexRows)
  dec a
  sub e
  ld c,a
  ld b,0
  ld a,(TrmKb)
  cp 'M'
  jr z,trmLmup
  add hl,bc      ; inserted: the last
  ld a,(hl)      ; row's slot comes to
  ld d,h         ; K, blank
  ld e,l
  dec hl
  lddr
  ld (de),a
  ld a,(TrmFr)
  jr trmLmbl

; EditorTerminalLineMoveUp

trmLmup:

  ld a,(hl)      ; deleted: K's slot
  ld d,h         ; goes last, blank
  ld e,l
  inc hl
  ldir
  ld (de),a
  ld a,(TexRows)
  dec a

; EditorTerminalLineMoveBlank

trmLmbl:

  call trmScbr
  scf
  ret

; EditorTerminalLineMoveNo

trmLmno:

  or a
  ret

; Send ESC [ A at row B, column 1:
; insert (L) or delete (M) a line there.
; TEC-OS leaves the cursor in column 1.
;@ROUTINE in A,B out A clobbers carry,zero,sign,parity,halfCarry,BC
; EditorTerminalLine

trmLine:

  ld (TrmKk),a
  ld c,0
  call trmGo
  ld a,27
  rst $08
  ld a,'['
  rst $08
  ld a,(TrmKk)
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

trmRowf:

  ld a,(TrmFr)
  ld c,0
  call trmRws
  ld (TrmWp),hl
  ld (TrmSp),de
  ld a,(Columns)
  ld b,a
  ld c,0

; EditorTerminalFirstLoop

trmFirlo:

  ld a,(de)
  cp (hl)
  jr nz,trmFirst
  inc hl
  inc de
  inc c
  djnz trmFirlo
  ret

; EditorTerminalFirst

trmFirst:

  ld a,c
  ld (TrmFc),a
  ld a,(Columns)
  ld b,a
  ld e,a
  ld d,0
  ld hl,(TrmSp)
  add hl,de
  push hl
  ld hl,(TrmWp)
  add hl,de
  pop de

; EditorTerminalLastLoop

trmLaslo:

  dec hl
  dec de
  ld a,(de)
  cp (hl)
  jr nz,trmLast
  djnz trmLaslo

; EditorTerminalLast

trmLast:

  ld a,b
  ld (TrmLl),a
  call trmShift
  jp z,trmRowf
  ld a,(Columns)
  ld b,a
  ld e,a
  ld d,0
  ld hl,(TrmWp)
  add hl,de

; EditorTerminalKeepLoop

trmKeelo:

  dec hl
  ld a,(hl)
  cp ' '
  jr nz,trmKeep
  djnz trmKeelo

; EditorTerminalKeep

trmKeep:

  ld a,(TrmLl)
  cp b
  jr c,trmSpan
  ld a,b

; EditorTerminalSpan

trmSpan:

  ld (TrmKk),a
  ld a,b
  ld (TrmKb),a
  ld a,(TrmKk)
  ld hl,TrmFc
  sub (hl)
  jr z,trmTail
  jr c,trmTail
  ld a,(TrmFr)
  ld b,a
  ld c,(hl)
  call trmGo
  ld a,(TrmFr)
  ld hl,TrmFc
  ld c,(hl)
  call trmRws
  ld a,(TrmFc)
  ld b,a
  ld a,(TrmKk)
  ld (PhyCol),a
  sub b
  ld b,a

; EditorTerminalWriteLoop

trmWrlo:

  ld a,(hl)
  push af
  and $80
  call trmAtr
  pop af
  ld (de),a
  and $7F
  rst $08
  inc hl
  inc de
  djnz trmWrlo

; Differences past the last kept cell
; are blank in the wanted row and are
; cleared with ESC [ K.
; EditorTerminalTail

trmTail:

  ld a,(TrmKb)
  ld hl,TrmLl
  cp (hl)
  ret nc
  ld hl,TrmFc
  cp (hl)
  jr nc,trmTailp
  ld a,(hl)

; EditorTerminalTailPosition

trmTailp:

  ld c,a
  ld a,(TrmFr)
  ld b,a
  call trmGo
  xor a
  call trmAtr
  ld a,27
  rst $08
  ld a,'['
  rst $08
  ld a,'K'
  rst $08
  ld a,(PhyCol)
  ld c,a
  ld a,(Columns)
  sub c
  ld b,a
  ld a,(TrmFr)
  call trmRws

; EditorTerminalTailLoop

trmTalo:

  ld a,' '
  ld (de),a
  inc de
  djnz trmTalo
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

trmShift:

  ld a,(TrmIch)
  or a
  jr z,trmShno
  ld a,(TrmLl)
  ld hl,TrmFc
  sub (hl)
  cp 5
  jr c,trmShno
  dec a
  ld (TrmKk),a
  ld a,(TrmFr)
  ld c,(hl)
  call trmRws
  push hl
  push de
  inc hl
  call trmSame
  pop de
  pop hl
  ld a,'@'
  jr z,trmShgo
  inc de
  call trmSame
  ld a,'P'
  jr z,trmShgo

; EditorTerminalShiftNo

trmShno:

  or 1
  ret

; EditorTerminalShiftGo

trmShgo:

; the final byte, until the row is
; compared again

  ld (TrmKb),a
  ld a,(TrmFr)
  ld b,a
  ld a,(TrmFc)
  ld c,a
  call trmGo
  ld a,27
  rst $08
  ld a,'['
  rst $08
  ld a,(TrmKb)
  rst $08
  ld a,(TrmFc)
  ld c,a
  ld a,(Columns)
  dec a
  sub c
  ld b,0
  ld c,a         ; cells that move: F+1
                 ; to the last column
  push bc
  ld a,(Columns)
  dec a
  ld c,a
  ld a,(TrmFr)
  call trmRws    ; DE = last shown cell
                 ; of the row
  pop bc
  ld a,(TrmKb)
  cp '@'
  jr nz,trmShdel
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

trmShdel:

  push de
  ld a,(TrmFr)
  ld hl,TrmFc
  ld c,(hl)
  call trmRws
  pop hl         ; HL = last shown cell
  push hl
  ld a,(TrmFc)
  ld c,a
  ld a,(Columns)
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

; Z when the TrmKk cells at HL equal
; those at DE; trmSamb compares B cells.
;@ROUTINE in DE,HL out A,zero clobbers carry,sign,parity,halfCarry,B,DE,HL
; EditorTerminalSame

trmSame:

  ld a,(TrmKk)
  ld b,a

; EditorTerminalSameCount

trmSamb:

; EditorTerminalSameLoop

trmSamlo:

  ld a,(de)
  cp (hl)
  ret nz
  inc hl
  inc de
  djnz trmSamlo
  ret

; Move the terminal cursor to row B,
; column C unless it is already there.
; The position is kept in PhyRow and
; PhyCol before it is sent, so nothing
; here needs the stack
; beyond the output call.
;@ROUTINE in B,C out A clobbers carry,zero,sign,parity,halfCarry,BC
; EditorTerminalGo

trmGo:

  ld a,(PhyRow)
  cp b
  jr nz,trmGose
  ld a,(PhyCol)
  cp c
  ret z

; EditorTerminalGoSend

trmGose:

  ld a,b
  ld (PhyRow),a
  ld a,c
  ld (PhyCol),a
  ld a,27
  rst $08
  ld a,'['
  rst $08
  ld a,(PhyRow)
  inc a
  call trmDec
  ld a,';'
  rst $08
  ld a,(PhyCol)
  inc a
  call trmDec
  ld a,'H'
  rst $08
  ret

; Select reverse video when A is 80h,
; normal when 0,
; unless already selected.
;@ROUTINE in A out A clobbers carry,zero,sign,parity,halfCarry
; EditorTerminalAttribute

trmAtr:

  push hl
  ld hl,PhyAtt
  cp (hl)
  pop hl
  ret z
  ld (PhyAtt),a
  or a
  ld a,'0'
  jr z,trmAtrs
  ld a,'7'

; EditorTerminalAttributeSend

trmAtrs:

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

trmDec:

  ld b,'0'-1

; EditorTerminalDecimalTens

trmDecte:

  inc b
  sub 10
  jr nc,trmDecte
  add a,10+'0'
  ld c,a
  ld a,b
  cp '0'
  jr z,trmDeclo  ; A leading zero is
                 ; left out.
  rst $08

trmDeclo:
  ld a,c
  rst $08        ; Then the last digit.
  ret

; Send A to the console now. Preserves
; BC, DE, HL in TrmSav.
;@ROUTINE in A out A clobbers carry,zero,sign,parity,halfCarry
; EditorTerminalRaw

; RST 1's slot holds its first
; instruction, LD (TrmSav),HL, then
; jumps here.

trmRaw:
  ld (TrmSav+2),de
  ld (TrmSav+4),bc
  ld e,a
  ld c,6
  call callBdos
  ld hl,(TrmSav)
  ld de,(TrmSav+2)
  ld bc,(TrmSav+4)
  ret

; EditorTerminalCodeEnd

trmCoden:
