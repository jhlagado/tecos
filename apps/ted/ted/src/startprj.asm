; Start-up, the session's files and the
; names TED.ERR gives: TED.xxx opened
; and deleted, and a name read and
; checked by Edit's rules.

; Tells whether TED.xxx is there,
; leaving it open in the transaction Fcb
; with its attributes. Takes HL at the
; type. Returns zero when it isn't.
; Changes A, BC, DE, HL.

stHas:
  call thoFcb
  ld c,15        ; Open. Nothing is
                 ; written, so no close
                 ; is due.
  rst $18
  inc a          ; 255, not found, goes
                 ; to zero.
  ret

; Deletes TED.xxx, unless it's
; read-only, where the BDOS would end
; the program. Takes HL at the type.
; Changes A, BC, DE, HL.

stDel:
  call stHas     ; Open, for its
                 ; attributes and its
                 ; presence.
  ret z          ; Nothing to delete.

; The type's first byte.

  ld a,(TraFcb+9)
  rlca           ; Its top bit marks a
                 ; read-only file.
  ret c          ; Read-only: left where
                 ; it is.
  ld c,19        ; Delete.
  rst $18        ; A is the delete's
                 ; result.
  ret

; Applies Edit's name rule to the 11
; bytes at HL. Takes HL. Returns carry
; if they are invalid: no name, a bad
; character, or the type BAK or $$$.
; Changes A, B, DE, HL.

stNchk:
  ld a,(hl)
  cp ' '         ; The first byte blank
                 ; means no name.
  scf            ; An empty name is
                 ; refused.
  ret z
  ld b,11        ; All 11 bytes of the
                 ; Fcb form. Each byte
                 ; that isn't a blank
                 ; must pass.

.nch1:
  ld a,(hl)
  cp ' '         ; Blanks are padding,
                 ; not characters.
  call nz,comNchr
  ret c          ; A character Edit
                 ; refuses.
  inc hl
  djnz .nch1
  dec hl         ; Back to the type's
                 ; three bytes.
  dec hl
  dec hl
  push hl        ; comExtEq moves it.
  ld de,BacExt
  call comExtEq  ; Zero if the type is
                 ; BAK.
  pop hl
  scf
  ret z          ; A save would make and
                 ; delete such a file.
  ld de,TemExt
  call comExtEq
  scf
  ret z          ; Refused: the type is
                 ; save's own.
  or a           ; Clears carry: the
                 ; name stands.
  ret

; Parses NAME.EXT at HL, folded, into
; the 11 bytes at DE, spaces first.
; Takes HL and DE. Returns HL after the
; name and A the byte that ended it,
; with any dot lacking a type marked so
; that stNchk refuses it. Changes A, B,
; DE, HL.

stName:
  push de        ; Blanks first: an
                 ; absent part stays
                 ; absent.
  ld b,11
  ld a,' '

; One blank for each of the 11.

.nam0:
  ld (de),a      ; The field starts all
                 ; blank.
  inc de
  djnz .nam0
  pop de         ; DE back at the start
                 ; of the field.
  ld b,8         ; The name part holds
                 ; eight. One character
                 ; of the name part.

.nam1:
  call stNamc
  jr z,.nam3     ; The end, with no
                 ; type.
  cp '.'         ; A dot ends the name
                 ; part early.
  jr z,.nam2
  ld (de),a      ; Part of the name.
  inc de
  inc hl
  djnz .nam1
  ld a,(hl)      ; Eight taken: only a
                 ; dot may follow.
  cp '.'         ; A dot must follow all
                 ; eight.
  jr nz,.nam8    ; Not a dot: the name
                 ; ends, or is too long.
                 ; The type: B name
                 ; bytes are left to
                 ; skip.

.nam2:
  inc hl         ; Over the dot.
  ld a,e         ; DE plus the B bytes
                 ; left reaches the
                 ; type.
  add a,b        ; B more bytes along.
  ld e,a
  ld a,d
  adc a,0        ; The carry into the
                 ; high byte.
  ld d,a
  ld b,3         ; The type holds three.
  call stNamc
  jr nz,.nam5    ; A letter of the type:
                 ; stored at stNam5.

; A dot with no type: a character the
; name rule refuses, for stNchk.

  push af        ; A is the byte that
                 ; ended the name.
  ld a,'*'       ; Bad in any name, so
                 ; stNchk refuses it.
  ld (de),a
  pop af
  jr .nam3       ; HL stays on the byte
                 ; that ended the name.
                 ; The type's next
                 ; character.

.nam4:
  call stNamc    ; The type's next byte,
                 ; or its end.
  jr z,.nam3

; The first of the type joins here.

.nam5:
  ld (de),a      ; Stored in the type
                 ; field.
  inc de
  inc hl
  djnz .nam4

; Full, or a name too long: A is the
; next byte.

.nam8:
  ld a,(hl)      ; The byte that ended
                 ; it, for the caller.
                 ; Clears carry for
                 ; every way out.

.nam3:
  or a
  ret

; stNamc reads the next name character
; and folds it to upper case. Takes HL.
; Returns A the byte, zero set at the
; name's end. Changes A.

stNamc:
  ld a,(hl)
  call comFold   ; Name characters are
                 ; folded to upper case.
  cp ':'         ; Ends a name in
                 ; TED.ERR's
                 ; NAME.EXT:line.
  ret z          ; Zero: stName's caller
                 ; sees the colon.
  cp ' '         ; A blank ends it,
  ret nc         ; with zero set, and
                 ; any byte above is
                 ; part of the name.
  cp a           ; A control ends it
                 ; too: zero set, A
                 ; unchanged.
  ret
