; Type LIVE.CLP's lines above the
; selected line, each committed as
; typed; the selection stays on its
; line. Carry if there is no clipboard.
; A line that fails is left in an edit
; as a new line, with its message, carry
; set, and the lines after it dropped.

clPaste:
  call clBeg
  ld h,a         ; A 0.
  ld l,a
  ld (ClRec),hl
  ld a,128       ; No record yet.
  ld (ClOff),a
  ld de,TmpFcb
  ld hl,ClpType
  call mkFcb
  call fOpen
  scf
  jp z,clDone
  jr clLine

; The next line, B the lines to follow.
; The commit can load the fourth bank,
; so it runs from common, with nothing
; here to return to, and clOne brings
; this bank back at clNext.

clFail:          ; The line, to edit.
  call edScr0
  scf
  jp clDone

clNext:
  pop bc
  jr c,clFail
  xor a
  ld (VwEd),a

; A non-empty paste returns the
; accepted line in HL.

  inc hl
  ld (VwSel),hl

clMore:          ; carry is clear
  dec b
  jp nz,clDone

clLine:
  ld hl,0
  ld (EdLen),hl  ; and EdCur

.char:
  call clGet
  jr c,.last
  cp $1A
  jr z,.last
  cp 13
  jr z,.char
  cp 10
  ld b,1         ; lines remain
  jr z,.put
  call edChar
  jr nc,.char
  call clDone    ; Never commit a prefix
  jp tooLong

.last:
  ld b,0

; Commit the line in EdBuf, if any, as a
; new line. On failure the paste ends
; and the diagnostic can use OutBuf.

.put:
  ld a,(EdLen)
  or a
  jr z,clMore
  push bc
  ld a,ED_NEW
  ld (VwEd),a
  jp clOne

; A, the clipboard's next character;
; carry at its end.

clGet:
  ld a,(ClOff)
  rla
  jr nc,.have
  ld hl,(ClRec)
  ld de,TmpFcb
  ld bc,OutBuf
  call recRead
  ret c
  ld hl,(ClRec)
  inc hl
  ld (ClRec),hl
  xor a
  ld (ClOff),a

.have:
  call clAt
  ld a,(hl)
  or a
  ret
