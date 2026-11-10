; IF...THEN...ELSE and ON...GOTO or
; GOSUB. A false condition skips to the
; statements after the IF's ELSE, or to
; the next line when it has none, as
; Level II BASIC does. An ELSE pairs
; with the nearest IF before it that has
; no ELSE yet, and reaching one ends the
; line.

; An IF that has an ELSE takes a
; statement key, as INPUT does, and
; ELSE records its code's address in
; that key's symbol row in pass 1. Pass
; 2 reads it back for the IF's jump.
; ELSTK holds the keys of IFs waiting
; for their ELSE, at most eight, and
; ELSDEP how many. Each line starts
; with none.

; Compile IF with HL after its token.
; The code tests the condition's f32
; value and jumps to its ELSE's code,
; or the next line's, when it is zero.
; A relation between integers is
; compared by INTCOND's code instead.
; THEN followed by digits, or GOTO, is
; a GOTO. THEN followed by statements
; continues the line. Anything else is
; SYNTAX. Main registers change.

TRYIF:
  call INTCOND   ; an integer relation?
  jr nc,IFJUMP
  call FXPR      ; condition to slot 0
  push hl        ; after the condition

; An f32 value is zero when its exponent
; is: bits 6-0 of byte 3 and bit 7 of
; byte 2.

  ld a,$3A       ; LD A,(slot+3)
  rst $08
  push de        ; the slot's value
  inc de
  inc de
  inc de         ; sign and exponent
  rst $10        ; the address slot+3
  pop de

; AND 7Fh drops the sign, then LD B,A
; and LD A,(slot+2).

  rst $18
  DB 4,$E6,$7F,$47,$3A
  inc de
  inc de         ; exponent low bit
  rst $10

; AND 80h keeps that bit, then OR B,
; so Z means zero, a false condition.

  rst $18
  DB 3,$E6,$80,$B0

; The slot top's reset is two loads,
; which leave the flags for the jump.
; ELPUSH returns Z, so NEXTLINE runs
; only when there is no ELSE.

  call XPEMPTY   ; reset the slot top
  pop hl         ; after the condition
  ld a,$CA       ; JP Z,the false path

; A is the opcode of the jump taken
; when the condition is false.

IFJUMP:
  push af        ; the jump's opcode
  push hl
  call ELMATCH   ; an ELSE of its own?
  call z,ELPUSH  ; DE = its code
  call nz,NEXTLINE
  pop hl         ; after the condition
  pop af
  rst $30        ; the jump
  rst $20
  cp $A7         ; THEN
  jr z,IFTHEN
  cp $89         ; IF ... GOTO line
  jp nz,SYNERR
  inc hl         ; past GOTO
  jp TRYGOTO

IFTHEN:
  inc hl         ; past THEN

; After THEN or ELSE: a line number is
; a GOTO, and anything else is the
; statements of that branch.

IFTAIL:
  rst $20
  cp '0'         ; a line number?
  jp c,STATEMEN
  cp '9'+1
  jp c,TRYGOTO   ; THEN 100 is GOTO 100
  jp STATEMEN    ; statements follow

; Compile ELSE with HL after its token.
; The true branch before it ends with a
; jump to the next line. The nearest
; waiting IF's false jump lands after
; that jump, and the address is recorded
; under its key. An ELSE with no IF
; waiting records nothing. A line number
; after ELSE is a GOTO. Main registers
; change.

TRYELSE:
  push hl
  call NEXTLINE  ; DE = next line
  ld a,$C3       ; JP: the branch ends
  rst $30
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

; Pass 1 records POS for the IF's jump.
; Pass 2 checks it, or it is CHANGED.

  call FNSETEND

ELSKIP:
  pop hl
  jr IFTAIL

; Find the ELSE that pairs with an IF,
; from HL after its condition. Each IF
; met on the way takes the next ELSE
; first. Return Z with HL at the ELSE,
; or NZ when the line or a REM ends
; first. A, B and HL change.

ELMATCH:
  ld b,0         ; no nested IFs yet

ELMLOOP:
  ld a,(hl)
  or a           ; the line's end?
  jr z,ELMNONE
  inc hl
  cp $8F         ; REM: text to the end
  jr z,ELMNONE
  cp $8B         ; a nested IF
  jr nz,ELMELSE
  inc b

ELMELSE:
  cp $CC         ; an ELSE?
  jr nz,ELMLOOP
  dec b          ; a nested IF's, while
  jp p,ELMLOOP   ; B stays 0 or more
  dec hl         ; back to the ELSE
  xor a          ; Z: found
  ret

ELMNONE:
  or 1           ; NZ: none
  ret

; Give the IF a new statement key, push
; it for its ELSE and return DE, the
; address of the ELSE's code that pass 1
; recorded, which is zero in pass 1.
; Return Z. A ninth waiting IF is
; CAPACITY. HL survives, BC and A
; change.

ELPUSH:
  push hl
  ld a,(ELSDEP)
  cp 8           ; ELSTK's eight keys
  jp nc,CAPACITY
  inc a
  ld (ELSDEP),a
  dec a          ; the new entry
  call ELENTRY   ; HL = its entry
  ld de,(INSTMT)
  inc de         ; a new key
  ld (INSTMT),de
  ld (hl),e
  inc hl
  ld (hl),d
  call SKEY      ; FNEND finds it
  call FNEND     ; DE = its ELSE's code
  pop hl
  xor a          ; Z for the caller
  ret

; Return HL at ELSTK entry A. DE
; changes.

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
; last line. Pass 1 has no entry for
; later lines yet, so it always gives
; the exit, which only fills space. HL
; and the flags change.

NEXTLINE:
  ld hl,(LCURSOR)
  ld de,(NEND)   ; the table's low end
  or a
  sbc hl,de      ; any entry below?
  jr z,NEXTLAST

; Entries are four bytes, the line
; number then its code's address, and
; the next line's entry is below.

  ld hl,(LCURSOR)
  dec hl
  dec hl         ; its address word
  ld e,(hl)
  inc hl
  ld d,(hl)      ; the next line's code
  ret

NEXTLAST:
  ld de,(APPXIT)
  ret            ; the program's exit

; Compile ON expr GOTO or GOSUB and its
; line list, with HL after ON, or pass
; ON ERROR to TRYONERR. The code floors
; the value to an integer. 1 to n
; selects a line, and 0 or more than n
; goes on to the next statement. A
; value outside 0 to 255 is ILLEGAL
; QUANTITY. Each line is looked up at
; compile time, so each entry jumps
; straight to its code. Main registers
; change.

TRYON:
  rst $20
  cp $D3         ; ON ERROR?
  jp z,TRYONERR
  call FXPR      ; selector to slot 0
  push hl        ; after the selector
  push de        ; the slot's value
  call SELCV     ; the conversions
  pop de
  rst $28        ; LD HL,slot

; LD D,H and LD E,L, so F32I16 writes
; the integer over the f32 value, then
; CALL F32I16.

  rst $18
  DB 3,$54,$5D,$CD
  push de        ; the slot's value
  ld hl,(NOUTI16)
  ld de,I6_TOI
  add hl,de      ; F32I16, relocated
  ex de,hl
  rst $10        ; its address
  pop de
  ld a,$2A       ; LD HL,(slot)
  rst $30

; LD A,H, OR A and JP NZ to ILLEGAL
; QUANTITY refuse a high byte, so a
; negative value too.

  rst $18
  DB 3,$7C,$B7,$C2
  ld de,(NOUTERR)
  rst $10
  ld a,$7D       ; LD A,L: the selector
  rst $08
  call XPEMPTY   ; reset the slot top
  pop hl         ; after the selector
  rst $20
  inc hl         ; past GOTO or GOSUB
  cp $89         ; GOTO
  jr z,ONGOTO
  cp $8D         ; GOSUB
  jp nz,SYNERR
  ld a,1         ; frames need control
  ld (MODCTRL),a
  ld (MODGO),a   ; errors use transfer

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
  pop hl         ; the list's start

ONGSUB:
  call ONDEST    ; DE = line's code
  push hl        ; the list cursor

; DEC A, then JR NZ over the 12 bytes
; to the next entry.

  rst $18
  DB 3,$3D,$20,12
  push de        ; the line's code
  ld de,(ONCONT)
  rst $28        ; LD HL,return point
  ld de,(NUMBER)
  call LDDEW     ; LD DE,this line

; CALL CT_PUSH pushes the GOSUB frame,
; then JP to the line's code.

  ld a,$CD       ; CALL
  ld de,CT_PUSH
  call EMITCT
  pop de         ; the line's code
  ld a,$C3       ; JP line
  rst $30
  pop hl
  call ONNEXT    ; another line?
  jr z,ONGSUB
  jp NEXTSTMT

ONGOTO:
  call ONCOUNT   ; the count is unused
  pop hl         ; the list's start

ONGLOOP:
  call ONDEST    ; DE = line's code

; DEC A, then JP Z to the line's code.

  rst $18
  DB 2,$3D,$CA
  rst $10        ; the line's code
  call ONNEXT    ; another line?
  jr z,ONGLOOP
  jp NEXTSTMT

; Count the lines listed at HL into B,
; one more than the commas before the
; statement's end. The list's start is
; left on the stack, under the return
; address, for the caller to pop. Its
; form is checked as it is compiled. A,
; B, DE and HL change.

ONCOUNT:
  pop de         ; the return address
  push hl        ; the list's start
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

; Read the line number at HL, after
; spaces, and return DE, the address of
; its code, with HL after the digits.
; Missing digits mean line 0, as for
; GOTO. A number of 64000 or more is
; SYNTAX, and in pass 2 a line that is
; not there is UNDEF'D STATEMENT. In
; pass 1 a later line gives zero. Main
; registers change.

ONDEST:
  rst $20
  ld de,0        ; no digits: line 0
  cp '0'         ; a digit?
  jr c,ONDLOOK
  cp '9'+1
  jr nc,ONDLOOK
  call EDLINE    ; DE = line number
  jp c,SYNERR    ; 64000 or more

ONDLOOK:
  push hl        ; after the digits
  call LLOOKUP   ; HL = its code
  jr nc,ONDFOUND
  ld a,(PASS)
  cp 2           ; pass 2 has every line
  jp z,UNDERR

ONDFOUND:
  ex de,hl       ; DE = code address
  pop hl
  ret

; After a line number, skip spaces and
; return Z with HL past a comma when
; another line follows, or NZ at the
; statement's end. Anything else is
; SYNTAX. A changes.

ONNEXT:
  rst $20
  cp ','         ; another line?
  jr nz,ONEND
  inc hl         ; past the comma
  ret            ; Z: another line

ONEND:
  call ENDST     ; statement end?
  jp nz,SYNERR

ONDONE:
  or $FF         ; NZ: list complete
  ret
