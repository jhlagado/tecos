; LIVEX reads comments alongside the
; imported rows. No extra project file.

HasNotes: DB    0
Pending:  DB    0   ; CR LF owed.
InNote:   DB    0   ; Accept kind 18.

; Keep the character in A across the
; delayed line break. Bypass putc here.

flushEol:
  push af
  ld a,(Pending)
  or a
  jr z,.done
  xor a
  ld (Pending),a
  ld a,13
  call exOut
  ld a,10
  call exOut

.done:
  pop af
  ret

; Leading comments precede ORG.

notesTop:
  ld a,(HasNotes)
  or a
  ret z
  call sBegin
  ld (ImCnt),hl

; imStmt splits long data at 255 bytes.
; Wait for the final row before reading
; its trailing comment.

noteNext:
  ld a,(HasNotes)
  or a
  ret z
  ld hl,(ImCnt)
  ld a,h
  or a
  jr z,noteRead
  ld de,255
  or a
  sbc hl,de
  ld (ImCnt),hl
  ret

noteRead:
  call sLimit
  ret z
  jp nc,noteBad
  call sHeader
  cp 18
  jr z,.more
  ld hl,InNote
  ld (hl),0
  cp 12
  jp c,sSkip     ; One imported row.
  cp 14
  jr z,.full
  cp 15
  jr z,.tail
  cp 16
  jr z,.blank

.skip:
  call sSkip     ; Includes, inactive
  jr noteRead    ; source and controls.

.blank:
  call flushEol
  call crlf
  jr .check

.full:
  call flushEol
  call sByte     ; Indent continuation.
  or a
  jr z,.mark
  ld b,17
  ld a,' '

.indent:
  call putc
  djnz .indent
  jr .mark

.tail:
  xor a          ; Join the last part
  ld (Pending),a    ; of the statement.
  ld a,' '
  call putc

.mark:
  ld a,';'
  call putc
  ld (InNote),a
  jr .text

.more:
  ld a,(InNote)  ; Never emit raw text
  or a           ; as instructions.
  jr z,.skip
  xor a
  ld (Pending),a

.text:
  call sCount

.loop:
  ld a,h
  or l
  jr z,.end
  call sByte
  cp 9
  jr z,.write
  cp 32          ; No embedded newline
  jr c,noteBad   ; or CP/M end marker.

.write:
  call putc
  dec hl
  jr .loop

.end:
  call crlf

.check:
  ld hl,(SPos)
  ld de,(SEnd)
  or a
  sbc hl,de
  jp z,noteRead

noteBad:
  ld a,7
  jp exFail
