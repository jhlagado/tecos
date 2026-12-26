; The span and the clipboard. The span
; is the lines from the mark to the
; selected line, or that line alone with
; no mark; the end is never in it. The
; clipboard is LIVE.CLP on the current
; drive: the span's lines as the Editor
; shows them, in hex, each ending CR LF,
; and ^Z after the last. A paste types
; them again.

ClName    EQU   EditPair
ClpType:  DB    "CLP"

; The span: EdFirst its first line and
; EdRemove its lines, perhaps none.

mkSpan:
  ld hl,(VwSel)
  ld d,h
  ld e,l
  ld a,(VwMkOn)
  or a
  jr z,.order
  ld de,(VwMark)

.order:          ; HL the lower of the
  or a           ; two, DE the higher.
  sbc hl,de
  add hl,de
  jr c,.lo
  ex de,hl

.lo:
  ld (EdFirst),hl
  push hl
  ld hl,(PjLines)   ; Both ends clamped
  or a           ; to the EOF row.
  sbc hl,de
  jr z,.in
  inc de

.in:
  pop hl
  ex de,hl
  or a
  sbc hl,de
  ld (EdRemove),hl
  ret

; Start a copy or a paste: the mark
; cleared, decimal kept in ClDec and
; cleared, so the lines are in hex, and
; use ClName instead of TgtName so
; the file calls name LIVE.CLP.

clBeg:
  xor a
  ld (VwMkOn),a
  ld hl,VwSource
  ld a,(hl)
  ld (ClDec),a
  res 1,(hl)
  xor a          ; A 0 after.

  ld hl,ClName
  ld (TgtName),hl
  ret

; HL at the clipboard's next byte in its
; record, at OutBuf; E its place, which
; moves on.

clAt:
  ld hl,ClOff
  ld e,(hl)
  inc (hl)
  ld d,0
  ld hl,OutBuf
  add hl,de
  ret

; End a copy or a paste: TgtName and
; decimal again. Keeps the carry.

clDone:
  ld hl,SESSION+92
  ld (TgtName),hl
  ld a,(ClDec)
  bit 1,a
  ret z
  ld hl,VwSource
  set 1,(hl)
  ret

; HL at EdBuf+A.

edAt:
  ld hl,EdBuf

plusA:
  add a,l
  ld l,a
  ret nc
  inc h
  ret

; NC if A, in either case, may be in a
; name: a letter, a digit or _.

wdChar:
  call upper
  jp nmChar

; The B characters at HL to eight bytes
; at DE, in upper case, padded with
; spaces.

cpPad:
  ld c,8

.char:
  ld a,' '
  inc b
  dec b
  jr z,.put
  ld a,(hl)
  and $7F        ; A text's last.
  call upper
  inc hl
  dec b

.put:
  ld (de),a
  inc de
  dec c
  jr nz,.char
  ret

; Compare the eight bytes at HL with
; those at DE: carry if HL's come after,
; Z if the same. Keeps HL.

cmp8:
  push hl

cmpLoop:
  ld b,8

; Find also saves the slot on the
; stack, comparing only the prefix.

cmpBoth:
  call cmpBytes
  pop hl
  ret

; Compare B bytes at DE and HL.
; On a match both pointers advance
; past the field. Z and NC if equal.

cmpBytes:
  ld a,(de)
  cp (hl)
  ret nz
  inc hl
  inc de
  djnz cmpBytes
  ret

ovEnd:

; Ctrl+F accepts a name or a bare hex
; address in the program. Use the first
; label at a boundary, the containing
; line for an interior byte or the
; insertion point at EOF. An invalid
; query stays in Find. Ctrl+Down and
; Ctrl+Up visit uses and definitions of
; the last name.

; B and HL describe the typed prefix.

fdText:
  ld a,(EdLen)
  ld b,a
  ld hl,EdBuf
  ret

; Z if the name at HL has the query's
; letters. HL is then after them.

ftComp:
  ex de,hl
  call fdText
  call cmpBytes
  ex de,hl
  ret

; Read on from FtPos. NC when all the
; names are read, or carry as ftFill.

ftRead:
  ld hl,(FtPos)

.slot:
  ld de,(PjCap)
  or a
  sbc hl,de
  add hl,de
  ret z          ; all read, NC
  ld a,l
  and 7
  jr nz,.one
  push hl
  call keyPoll
  pop hl
  jr z,.one
  ld de,FdKey    ; one key is held
  cp K_ENTER
  jr z,.hold
  cp K_BS        ; An edit or Esc drops
  jr nc,.put     ; it and ends the read.

.hold:
  ld b,a
  ld a,(de)      ; Enter or an arrow
  or a           ; waits, the first one.
  jr nz,.one
  ld a,b
  scf

.put:
  ld (de),a
  inc de
  ld a,c
  ld (de),a
  ccf
  ret c

.one:
  push hl
  call symAt
  push hl
  call ftComp
  pop de
  jr nz,.next
  push hl        ; its next letters
  ld hl,12
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld hl,(FtLow)
  or a
  sbc hl,de
  pop hl
  call c,ftAdd   ; defined, not passed

.next:
  pop hl
  inc hl
  ld (FtPos),hl
  jr .slot

; Insert row DE and the letters at HL.

ftAdd:
  push hl
  ld hl,FtTab

.look:
  ld bc,(FtEnd)
  or a
  sbc hl,bc
  add hl,bc
  jr z,.place
  ld a,e
  sub (hl)
  inc hl
  ld a,d
  sbc a,(hl)
  dec hl
  jr c,.place
  ld bc,8
  add hl,bc
  jr .look

.place:
  push de        ; row
  push hl        ; place
  ex de,hl
  ld h,b
  ld l,c         ; the end
  push hl
  or a
  sbc hl,de
  ld b,h
  ld c,l
  inc bc         ; never none
  pop hl
  push hl
  ld de,8
  add hl,de
  ld (FtEnd),hl
  ex de,hl
  pop hl
  lddr
  pop hl
  pop de
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld de,(FtPos)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ex de,hl
  pop hl
  call ftCopy
  ld hl,(FtEnd)
  ld de,FtLim+1
  or a
  sbc hl,de
  ret c
  dec de         ; the last left out
  ld (FtEnd),de
  ld a,$FF
  ld (FtKeep),a
  ret

; Z if the entry at HL still matches.

ftTest:
  inc hl
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld a,(FtKeep)
  cp 4
  jr z,.read
  ld d,h
  ld e,l
  push hl
  call fdText
  ld a,b
  dec a
  call plusA
  ld a,(hl)
  pop hl
  cp (hl)
  ret nz
  inc hl         ; LDI keeps Z
  ldi
  ldi
  ldi
  ret

.read:
  push hl
  ex de,hl
  call symAt
  call ftComp
  pop de
  ret nz

; The letters after the query's.

ftCopy:
  ld bc,4
  ldir
  ret
WrapMsg:  DB    "Wrapped",0

fdBad:
  ld a,E_LINE
  scf
  ret

pcFind:

; BC counts bytes from 0100h.
; Read only lengths, leaving the
; listing position alone on failure.

  ld a,h
  or a
  jr z,fdBad
  dec a
  ld b,a
  ld c,l
  ld a,(CkN)

; Start strictly before the byte so
; zero-length labels at the boundary
; remain visible in source order.

.back:
  dec a
  call ckByte
  ld e,(hl)
  inc hl
  ld d,(hl)
  push de        ; checkpoint line
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld h,b
  ld l,c
  or a
  sbc hl,de
  pop de
  jr c,.back
  jr nz,.start
  or a
  jr nz,.back

.start:
  ld b,h
  ld c,l
  ex de,hl

.line:
  ld a,b
  or c
  jr z,fdGo      ; exact start or EOF
  call cpLines
  jr nc,fdBad
  add hl,de
  push hl
  call lnAt      ; preserves BC
  ld a,c
  sub (hl)
  ld c,a
  ld a,b
  sbc a,0
  ld b,a
  pop hl
  jr c,fdGo      ; inside this line
  inc hl
  jr .line

fdRunNam:
  call fdText

; A forward use with no definition.

  ld de,NmBuf
  push de
  call cpPad
  pop hl
  jr fdRunRes

fdRunPic:
  ld hl,LcdMem+6

fdRunRes:
  ex de,hl       ; A name, if one in the
  call intern    ; table.
  jr c,fdBad
  ld (FdId),hl

; Find prefers a definition, then
; the first use if still unresolved.
; A definition is at its stored row, or
; below it after an insertion.

  call symAt
  ld de,12
  add hl,de
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  or h
  jr z,.top
  dec hl

.top:
  scf
  call toFdTail
  jp z,fdBad

fdGo:
  ld (VwSel),hl
  jp edOff
