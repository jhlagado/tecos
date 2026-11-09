; IF...THEN...ELSE. A false condition
; skips to the statements after the
; IF's ELSE, or to the next line when it
; has none, as Level II BASIC does. An
; ELSE pairs with the nearest IF before
; it that has no ELSE yet, and reaching
; one ends the line.

; Lower IF with HL after its token.
; Compile the condition, test its f32
; value and jump to its ELSE's code, or
; the next line's, when it is zero.
; THEN followed by
; digits, or GOTO, is a transfer; THEN
; followed by statements continues the
; line. Main registers change.

TRYIF:
  call FXPR      ; condition to slot 0
  push hl        ; tail after condition

; Zero has exponent bits zero: bits 6-0
; of byte 3 and bit 7 of byte 2.

  ld a,$3A       ; LD A,(slot+3)
  call EMIT
  push de        ; slot payload
  inc de
  inc de
  inc de         ; sign and exponent
  call WORDOUT
  pop de
  ld a,$E6       ; AND 7Fh
  call EMIT
  ld a,$7F       ; exponent high bits
  call EMIT
  ld a,$47       ; LD B,A
  call EMIT
  ld a,$3A       ; LD A,(slot+2)
  call EMIT
  inc de
  inc de         ; exponent low bit
  call WORDOUT
  ld a,$E6       ; AND 80h
  call EMIT
  ld a,$80       ; exponent low bit
  call EMIT
  ld a,$B0       ; OR B
  call EMIT

; Releasing the frontier leaves the
; flags alone, so it precedes the jump.

  call XPEMPTY   ; release the slot
  pop hl         ; condition tail
  push hl
  call ELMATCH   ; an ELSE of its own?
  call z,ELPUSH  ; DE = its code
  call nz,NEXTLINE
  ld a,$CA       ; JP Z,false target
  call EMIT
  call WORDOUT
  pop hl         ; condition tail
  call SPACES
  cp $A7         ; THEN
  jr z,IFTHEN
  cp $89         ; IF ... GOTO line
  jp nz,SYNERR
  inc hl         ; consume GOTO
  jp TRYGOTO

IFTHEN:
  inc hl         ; consume THEN

IFTAIL:
  call SPACES
  cp '0'         ; THEN line number?
  jp c,STATEMEN
  cp '9'+1
  jp c,TRYGOTO   ; same as GOTO line
  jp STATEMEN    ; statements follow

; ELSE with HL after its token. The
; branch before it ends by jumping to
; the next line; the matching IF's false
; jump lands here. A line number after
; ELSE is a GOTO. Main registers change.

TRYELSE:
  push hl
  call NEXTLINE  ; DE = next line
  ld a,$C3       ; JP: the branch ends
  call EMIT
  call WORDOUT
  ld a,(ELSDEP)
  or a           ; an IF to pair with?
  jr z,ELSKIP
  dec a          ; the nearest one
  ld (ELSDEP),a
  call ELENTRY   ; HL = its key's entry
  ld e,(hl)
  inc hl
  ld d,(hl)      ; its key
  call SKEY
  call FNSETEND  ; its code starts here

ELSKIP:
  pop hl
  jr IFTAIL

; Find the ELSE that pairs with an IF,
; from HL after its condition. Each IF
; met on the way takes the next ELSE
; first. Return Z with HL at the ELSE,
; or NZ when the line or a REM ends
; first. A and B change.

ELMATCH:
  ld b,0         ; IFs met since

ELMLOOP:
  ld a,(hl)
  or a           ; the line's end
  jr z,ELMNONE
  inc hl
  cp $8F         ; REM: text to the end
  jr z,ELMNONE
  cp $8B         ; a nested IF
  jr nz,ELMELSE
  inc b

ELMELSE:
  cp $CC         ; an ELSE
  jr nz,ELMLOOP
  dec b          ; a nested IF's?
  jp p,ELMLOOP
  dec hl         ; at the ELSE
  xor a          ; Z: found
  ret

ELMNONE:
  or 1           ; NZ: none
  ret

; Give the IF a new statement key, push
; it for its ELSE and return DE, the
; ELSE code address pass1 recorded, with
; Z set. HL survives.

ELPUSH:
  push hl
  ld a,(ELSDEP)
  cp 8           ; nesting bound
  jp nc,CAPACITY
  inc a
  ld (ELSDEP),a
  dec a
  call ELENTRY   ; HL = its entry
  ld de,(INSTMT)
  inc de         ; a new key
  ld (INSTMT),de
  ld (hl),e
  inc hl
  ld (hl),d
  call SKEY      ; FNEND finds it
  call FNEND     ; DE = recorded code
  pop hl
  xor a          ; Z for the caller
  ret

; HL at ELSE stack entry A. DE changes.

ELENTRY:
  add a,a        ; two bytes each
  ld l,a
  ld h,0
  ld de,ELSTK
  add hl,de      ; its entry
  ret

; Return DE, the address of the code for
; the line after the current one, or of
; the application's exit when it is the
; last line. Pass1 does not yet know
; later lines; its value is unused.
; Main registers change.

NEXTLINE:
  ld hl,(LCURSOR)
  ld de,(NEND)   ; table low end
  or a
  sbc hl,de      ; any entry below?
  jr z,NEXTLAST
  ld hl,(LCURSOR)
  dec hl
  dec hl         ; next entry's address
  ld e,(hl)      ; its code address
  inc hl
  ld d,(hl)
  ret            ; next line found

NEXTLAST:
  ld de,(APPXIT)
  ret

; ON expr GOTO|GOSUB line[,line...] with
; HL after ON. The value is floored to a
; signed 16-bit integer; 1..n selects a
; line, and 0 or more than n falls
; through to the next statement. A
; value outside 0..255 is ILLEGAL
; QUANTITY. Targets are checked at
; compile time, so entries jump straight
; to their lines. Main registers change.

TRYON:
  call SPACES
  cp $D3         ; ON ERROR?
  jp z,TRYONERR
  call FXPR      ; selector to slot 0
  push hl        ; tail after selector
  push de        ; slot payload
  ld a,64+8      ; conversions and floor
  call XPSELECT
  pop de
  ld a,$21       ; LD HL,slot
  call EMIT
  call WORDOUT
  ld a,$54       ; LD D,H
  call EMIT
  ld a,$5D       ; LD E,L: result there
  call EMIT
  ld a,$CD       ; CALL F32I16
  call EMIT
  push de        ; slot payload
  ld hl,(NOUTI16)
  ld de,I6_TOI
  add hl,de      ; conversion entry
  ex de,hl
  call WORDOUT
  pop de
  ld a,$2A       ; LD HL,(slot)
  call EMIT
  call WORDOUT
  ld a,$7C       ; LD A,H
  call EMIT
  ld a,$B7       ; OR A
  call EMIT
  ld a,$C2       ; JP NZ,quantity error
  call EMIT
  ld de,(NOUTERR)
  call WORDOUT
  ld a,$7D       ; LD A,L: the selector
  call EMIT
  call XPEMPTY   ; release the slot
  pop hl         ; selector tail
  call SPACES
  inc hl         ; consume GOTO/GOSUB
  cp $89         ; GOTO
  jr z,ONGOTO
  cp $8D         ; GOSUB
  jp nz,SYNERR
  ld a,1         ; frames need control
  ld (MODCTRL),a
  ld (MODGO),a

; Each GOSUB entry is 15 bytes, so the
; return point after the table follows
; from the number of lines listed.

  call ONCOUNT   ; B = lines listed
  ld hl,(POS)
  ld de,15

ONSIZE:
  add hl,de      ; one entry
  djnz ONSIZE
  ld (ONCONT),hl
  pop hl         ; first line number

ONGSUB:
  call ONDEST    ; DE = line's code
  push hl        ; list cursor
  ld a,$3D       ; DEC A
  call EMIT
  ld a,$20       ; JR NZ,next entry
  call EMIT
  ld a,12
  call EMIT
  push de        ; target
  ld a,$21       ; LD HL,return point
  call EMIT
  ld de,(ONCONT)
  call WORDOUT
  ld a,$11       ; LD DE,BASIC line
  call EMIT
  ld de,(NUMBER)
  call WORDOUT
  ld a,$CD       ; CALL frame push
  call EMIT
  ld de,CT_PUSH
  call CTWORD
  pop de         ; target
  ld a,$C3       ; JP line
  call EMIT
  call WORDOUT
  pop hl
  call ONNEXT    ; more lines listed?
  jr z,ONGSUB
  jp NEXTSTMT

ONGOTO:
  call ONCOUNT   ; validates the list
  pop hl         ; first line number

ONGLOOP:
  call ONDEST    ; DE = line's code
  ld a,$3D       ; DEC A
  call EMIT
  ld a,$CA       ; JP Z,line
  call EMIT
  call WORDOUT
  call ONNEXT    ; more lines listed?
  jr z,ONGLOOP
  jp NEXTSTMT

; Count the comma-separated line list at
; HL into B, leaving HL on the stack
; below the return address for the
; caller to pop. Main registers change.

ONCOUNT:
  pop de         ; return address
  push hl        ; list start
  push de
  ld b,1         ; at least one line

ONCLOOP:
  ld a,(hl)
  call ENDST     ; statement end?
  ret z
  cp ','         ; another line follows
  jr nz,ONCSKIP
  inc b

ONCSKIP:
  inc hl
  jr ONCLOOP

; Read the line number at HL and return
; DE, the address of its code, with HL
; after the digits. Missing digits mean
; line 0, as for GOTO. A malformed
; number is SYNTAX and, in pass2, a
; missing line UNDEF'D STATEMENT. Main
; registers change.

ONDEST:
  call SPACES
  ld de,0        ; no digits: line 0
  cp '0'
  jr c,ONDLOOK
  cp '9'+1
  jr nc,ONDLOOK
  call EDLINE    ; DE = line number
  jp c,SYNERR    ; 64000 or more

; Entered with DE a line number.

ONDLOOK:
  push hl        ; after the digits
  call LLOOKUP   ; HL = its code
  jr nc,ONDFOUND
  ld a,(PASS)
  cp 2           ; pass2 sees every line
  jp z,UNDERR

ONDFOUND:
  ex de,hl       ; DE = code address
  pop hl
  ret

; After a line number, skip spaces;
; return Z with HL past a comma when
; another follows, NZ at the end of the
; statement. Anything else is SYNTAX.

ONNEXT:
  call SPACES
  cp ','
  jr nz,ONEND
  inc hl         ; past the comma
  ret            ; Z: another line

ONEND:
  call ENDST     ; statement end?
  jp nz,SYNERR

ONDONE:
  or $FF         ; NZ: list complete
  ret
