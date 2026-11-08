; Text: blanks, names, numbers,
; characters and strings. HL is the
; source, and is left after what
; was read.

; SKIPB passes spaces and tabs. Returns
; A the first other byte.

SKIPB:
  ld a,(hl)
  cp ' '
  jr z,.on
  cp 9           ; A tab counts as a
                 ; blank too.
  ret nz

.on:
  inc hl
  jr SKIPB

; GETNAME reads a name at HL into
; NAMBUF, folded to upper case, setting
; NAMLEN and HASHV. NAMBUF ends a page,
; so the ninth character shows as C
; wrapping to zero and needs no counter.
; Changes A, BC and DE.

GETNAME:
  ld bc,NAMBUF

; D stays on the class table's page.

  ld d,HIGH(CLS)
  xor a          ; The hash starts at 0
                 ; and lives in A'.
  ex af,af'

.loop:
  ld e,(hl)      ; A class of 0 ends the
                 ; name.
  ld a,(de)
  or a
  jr z,.end      ; Stop at the first
                 ; byte that is not a
                 ; name's.
  ld (bc),a      ; Stored folded, in
                 ; BC's place.
  ld e,a         ; Hash: rotate, then
                 ; mix in the character.
  ex af,af'      ; The hash waits in A'
                 ; between characters.
  rlca
  xor e
  ex af,af'
  inc hl         ; Past the character.
  inc c          ; C wraps to zero after
                 ; the eighth.
  jr nz,.loop
  ld e,(hl)      ; The ninth byte's
                 ; class comes next.
  ld a,(de)      ; A class of zero ends
                 ; the name exactly
                 ; here.
  or a
  jp nz,ERLONG   ; A ninth character is
                 ; too long.

.end:
  ex af,af'      ; The hash comes back
                 ; from A'.
  ld (HASHV),a
  ld a,c         ; The length comes from
                 ; how far C moved.

; C started at NAMBUF's low byte.

  sub LOW(NAMBUF)
  ld (NAMLEN),a
  ret

; NUMBER reads a literal starting with a
; digit. As in Atom the whole run of
; name characters is one token, and its
; last character picks the base: H, B or
; none. Returns DE, with BC 0 for an
; absolute value that fits 16 bits.

NUMBER:
  push hl

; D keeps the class table's page.

  ld d,HIGH(CLS)

.run:
  ld e,(hl)      ; Find the end of the
                 ; run.
  ld a,(de)
  or a
  jr z,.end      ; The run ends at the
                 ; first non-name byte.
  ld c,a         ; C ends up holding its
                 ; last character.
  inc hl
  jr .run

.end:

; Save the token end before converting
; its digits from the start.

  ld (NUMEND),hl
  pop hl         ; HL back at the run's
                 ; start.
  ld a,c         ; The suffix selects
                 ; the radix in C.
  ld c,16
  cp 'H'         ; A last byte of H
                 ; means hexadecimal.
  jr z,.suffix
  ld c,2
  cp 'B'         ; B means binary.
  jr z,.suffix
  ld c,10
  call DIGITS    ; Decimal has no
                 ; suffix.
  jr .check      ; Digits must reach the
                 ; end of the run.

.suffix:
  call DIGITS
  inc hl         ; Step over the H or B.

.check:
  push de

; Compare HL with the run's end.

  ld de,(NUMEND)
  or a
  sbc hl,de      ; The digits must have
                 ; stopped at the end.
  ex de,hl       ; DE back to the value,
                 ; HL at the run's end.
  pop de
  jp nz,ERNUM
  ld bc,0        ; Absolute, top byte
                 ; zero.
  ret

; DIGITS reads digits at HL in radix C,
; stopping at the first that is not one.
; Returns DE the value, refusing more
; than 16 bits. Changes A and B.

DIGITS:
  ld de,0

.loop:
  ld a,(hl)
  cp ' '         ; A control byte would
                 ; fold onto a digit.
  ret c          ; Below space: stop, no
                 ; digit.
  or $20         ; Bit 5 folds a letter
                 ; to lower case.
  sub '0'        ; Digits have it set
                 ; already.
  cp 10
  jr c,.digit    ; Decimal digits are
                 ; done.
  sub 'a'-'0'    ; Letters a to f follow
                 ; digits.
  cp 6           ; Six letters are valid
                 ; hexadecimal digits.
  ret nc
  add a,10       ; A through F are 10
                 ; through 15.

.digit:
  cp c           ; A digit of a larger
                 ; radix ends the
                 ; number.
  ret nc         ; Stops before a digit
                 ; too large for C.
  push hl
  ld b,c         ; B counts radix
                 ; additions: a short
                 ; multiply.
  ld hl,0        ; HL will be value
                 ; times radix.

.mul:
  add hl,de      ; Value times radix
                 ; goes up in HL.
  jp c,ERNUM     ; Carry: past 16 bits.
  djnz .mul
  add a,l        ; Then add in the
                 ; digit.
  ld l,a
  jr nc,.nc      ; The digit's carry
                 ; goes to H.
  inc h
  jp z,ERNUM     ; H wrapping past FFh:
                 ; past 16 bits.

.nc:
  ex de,hl       ; The value goes back
                 ; into DE.
  pop hl
  inc hl         ; Past the digit.
  jr .loop

; CHARLIT reads a character literal, HL
; at its apostrophe. Straight after a
; name character Atom takes the
; apostrophe as punctuation, so it is an
; error there. Returns DE the byte and
; BC 0.

CHARLIT:
  dec hl         ; Look at the byte
                 ; before the
                 ; apostrophe.
  ld d,HIGH(CLS)
  ld e,(hl)      ; Class of the previous
                 ; byte.
  ld a,(de)
  or a
  jp nz,EREXPR   ; Not zero: it follows
                 ; a name.
  inc hl
  inc hl         ; The apostrophe, then
                 ; its payload.
  ld a,(hl)
  inc hl
  cp $27         ; An empty literal is
                 ; refused.
  jp z,ERSTR
  cp '\\'        ; A backslash starts an
                 ; escape.
  jr nz,.plain
  call ESCAPE
  jr .close

.plain:
  cp ' '         ; A plain character
                 ; must be printable.
  jp c,ERSTR
  cp $7F         ; DEL and above are
                 ; refused.
  jp nc,ERSTR

.close:
  ld e,a         ; The value is one
                 ; byte.
  ld d,0
  ld a,(hl)
  inc hl         ; Exactly one
                 ; character, then the
                 ; apostrophe.
  cp $27
  jp nz,ERSTR
  ld bc,0        ; Absolute, top byte
                 ; zero.
  ret

; ESCAPE decodes the selector at HL,
; just after a backslash, into A,
; passing it. \xHH takes two hex digits.
; An unknown selector is an error. Keeps
; B, DE.

ESCAPE:
  ld a,(hl)
  inc hl
  cp 'x'         ; \xHH is the two-digit
                 ; form.
  jr z,.hex
  push hl        ; Search the table with
                 ; A kept.
  ld c,7         ; ESCTAB has seven
                 ; selector and byte
                 ; pairs.
  ld hl,ESCTAB

.next:
  cp (hl)        ; A selector match
                 ; gives Z, tested after
                 ; INC.
  inc hl
  jr z,.hit
  inc hl
  dec c          ; Count down the pairs.
  jr nz,.next
  jp ERSTR

.hit:
  ld a,(hl)      ; The byte the selector
                 ; stands for.
  pop hl
  ret

.hex:
  call HEX1
  add a,a        ; High digit up to the
                 ; high nibble.
  add a,a
  add a,a
  add a,a
  ld c,a
  call HEX1      ; Low digit next.
  or c           ; C is the high nibble.
  ret

; HEX1 reads one hexadecimal digit at HL
; into A, or refuses the string.

HEX1:
  ld a,(hl)
  inc hl
  cp ' '         ; Below space is no
                 ; digit.
  jp c,ERSTR
  or $20         ; Bit 5 folds letters
                 ; to lower case.
  sub '0'
  cp 10
  ret c          ; Decimal digits are
                 ; done.
  sub 'a'-'0'
  cp 6           ; Six letters are
                 ; valid.
  jp nc,ERSTR
  add a,10
  ret

; Each escape's selector, then the byte
; it stands for.

ESCTAB:   DB    '0',0,'n',LF
  DB 'r',CR,'t',9
  DB $27,$27,'"','"'
  DB '\\','\\'

; STRING emits a quoted string at the
; cursor, HL at the quote, A its mode: 0
; plain, 1 ending in zero, 2 led by its
; count, 3 with bit 7 on its last byte.
; Stops with HL after the closing quote.

STRING:
  ld (SMODE),a
  ld (ERRP),hl   ; Errors in a string
                 ; point at its start.
  ld de,(PTR)
  cp 2           ; A counted string
                 ; leaves room for the
                 ; count.
  jr nz,.start
  inc de

.start:
  inc hl
  ld b,254       ; Atom's limit on a
                 ; string's raw length.

.loop:
  ld a,(hl)      ; Take the next raw
                 ; byte.
  inc hl
  cp '"'         ; A closing quote ends
                 ; the text.
  jr z,.end
  dec b          ; B has counted down to
                 ; the limit.
  jp z,ERSTR
  cp ' '         ; A control byte, or
                 ; the line's end.
  jp c,ERSTR     ; Either leaves the
                 ; string unterminated.
  cp $7F         ; DEL and above are
                 ; refused.
  jp nc,ERSTR
  cp '\\'        ; A backslash starts an
                 ; escape.
  jr nz,.put
  call ESCAPE

.put:
  ld (de),a      ; Bytes go straight
                 ; into the image.
  inc de
  jr .loop

.end:
  ld a,(SMODE)   ; SMODE selects the
                 ; string ending.
  or a
  jr z,.done     ; Plain strings need
                 ; nothing more.
  dec a          ; Mode 1: A is zero
                 ; here, the terminator.
  jr nz,.count
  ld (de),a      ; The zero after the
                 ; text.
  inc de
  jr .done

.count:
  dec a          ; Mode 2: fill in the
                 ; count.
  jr nz,.bit7    ; Mode 3 goes on below.
  push hl
  ld hl,(PTR)    ; The count's place,
                 ; then the span from
                 ; it.
  ex de,hl
  push hl        ; Hold the end while
                 ; the span is worked
                 ; out.
  or a
  sbc hl,de
  dec l          ; The span includes the
                 ; count byte itself.
  ex de,hl       ; The place in HL, the
                 ; count in E.
  ld (hl),e
  pop de         ; DE back at the end,
                 ; HL the source.
  pop hl
  jr .done

.bit7:
  push hl        ; Mode 3: an empty ISTR
                 ; has no last byte.
  ld hl,(PTR)
  or a           ; Empty if the end
                 ; equals the start.
  sbc hl,de
  pop hl
  jr z,.done
  dec de         ; Otherwise set bit 7
                 ; on the last byte.
  ld a,(de)
  or $80         ; ISTR's mark on its
                 ; last byte.
  ld (de),a
  inc de

.done:
  ld a,e         ; E is the string's
                 ; end, low byte.
  push hl        ; An empty string stays
                 ; out of the debug
                 ; file.
  ld hl,PTR      ; Against where the
                 ; string began.
  cp (hl)
  jr nz,.text    ; The low bytes alone
                 ; can tell them apart.
  ld a,d
  inc hl
  cp (hl)

.text:
  ld a,3         ; Kind 3 for the debug
                 ; file: text.
  call nz,DBGITEM
  pop hl
  ld (PTR),de    ; The cursor moves past
                 ; all of it.
  ret
