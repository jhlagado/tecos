; Integer statements run as 16-bit
; words, the forms BAZA compiles as
; 16-bit code (INTCOMP.ASM), so the two
; agree. An assignment to an integer
; scalar or to an element of an integer
; array with one subscript, of one of
; the forms
;
;   V% = A%        V% = A% op B%
;
; with op one of + - * / \ MOD AND OR
; and XOR, and an IF whose condition is
; one relation between two operands
; with THEN or GOTO after it. A%, B% and
; a subscript are whole numbers, 0 to
; 32767, or integer scalars, and A% and
; B% may also be elements as V% may.
; The runtime's I16 routines do * and
; the divisions, as BAZA's code calls
; them, and a result past -32768 or
; 32767 is ILLEGAL QUANTITY, as storing
; the f32 result is. A statement is
; checked to be one of the forms before
; any of it runs: anything else goes the
; f32 way, unchanged.

; LET V% = value, entered from XLETV
; with HL at the integer scalar's token.
; The value is read and worked out in
; one pass: its operands have no effect
; but an array made on first use, which
; the f32 way would make too, and any
; error they raise is the one the f32
; way raises first. Runs it and goes
; on, or jumps to XLKIND with A the
; kind when it is not one of the forms.

XLINTF:
  push hl        ; the statement
  inc hl         ; past the token
  inc hl         ; and the slot
  ld a,(hl)
  cp $B2         ; =
  jr nz,XLINO
  inc hl
  call IVALC     ; DE = the value
  jr c,XLINO
  ex (sp),hl     ; HL = the statement
  inc hl
  ld a,(hl)      ; the slot
  rst $18        ; HL = the cell
  ld (hl),e      ; stored
  inc hl
  ld (hl),d
  pop hl         ; the source
  rst $28        ; and on

XLINO:
  pop hl         ; the statement
  ld a,BZVAR+1   ; an integer scalar
  jp XLKIND

; LET V%(s) = value, entered from XLETV
; with HL at the integer array's token.
; The element's address comes first, as
; in BAZA's code. Jumps to XLARRF with A
; the kind when it is not one of the
; forms.

XLAINTF:
  push hl        ; the statement
  call IESHAPE   ; one subscript?
  jr c,XLAINO
  ld a,(hl)
  cp $B2         ; =
  jr nz,XLAINO
  inc hl
  call IVSHAPE   ; one of the forms?
  jr c,XLAINO
  pop hl
  call IELEM     ; DE = the element
  inc hl         ; past =
  push de
  call IVALUE    ; DE = the value
  ex (sp),hl     ; HL = the element
  ld (hl),e      ; stored
  inc hl
  ld (hl),d
  pop hl         ; the source
  rst $28        ; and on

XLAINO:
  pop hl         ; the statement
  ld a,BZVAR+4   ; an integer array
  jp XLARRF

; IF with an integer condition, entered
; from RUNSTMT with HL after IF, read in
; one pass as XLINTF reads. The
; operands are compared as signed words.
; Goes to XIFDEC with A zero when the
; relation is false and HL at THEN or
; GOTO, or to XIFF32 with HL unchanged
; when the condition is not one of the
; forms.

XIFINT:
  push hl        ; the condition
  call IGETC     ; DE = the left
  jr c,XIFINO
  push de
  call IREL      ; C = the relation
  jr c,XIFINP
  push bc
  call IGETC     ; DE = the right
  jr c,XIFINQ
  ld a,(hl)
  cp $A7         ; THEN next?
  jr z,XIFIGO
  cp $89         ; or GOTO?
  jr nz,XIFINQ

XIFIGO:
  pop bc         ; the relation
  ex (sp),hl     ; HL = the left

; With the sign bits turned over, an
; unsigned SBC orders signed words:
; carry when left < right, zero when
; they are equal.

  ld a,h
  xor $80        ; the left's turned
  ld h,a
  ld a,d
  xor $80        ; the right's
  ld d,a
  or a
  sbc hl,de      ; compared
  ld b,2         ; = holds
  jr z,XIFIHAVE
  ld b,4         ; < holds
  jr c,XIFIHAVE
  ld b,1         ; > holds

XIFIHAVE:
  ld a,c         ; the relation
  and b          ; zero: false
  pop hl         ; at THEN or GOTO
  pop de         ; the start dropped
  jp XIFDEC

XIFINQ:
  pop bc

XIFINP:
  pop de

XIFINO:
  pop hl         ; the condition
  jp XIFF32

; Check the value at HL is one of the
; forms: an operand, or two with an
; operator between them, then the
; statement's end. Carry when it is
; not. Returns HL after it. AF and HL
; change.

IVSHAPE:
  call ISHAPE    ; the first operand
  ret c
  call IOPER     ; an operator?
  jr nz,IVSEND
  inc hl         ; past it
  call ISHAPE    ; the second
  ret c

IVSEND:
  call ATEND     ; nothing else?
  ret z          ; carry clear
  scf
  ret

; Z when the byte at HL is one of the
; operators, A then the operator: \
; 5Ch, + to OR AAh to B0h but ^ AEh,
; XOR DCh and MOD DDh. Only AF changes.

IOPER:
  ld a,(hl)
  cp $AA         ; below + ?
  jr c,IOLOW
  cp $B1         ; past OR?
  jr nc,IOHIGH
  cp $AE         ; ^ is not one
  jr z,IONOT
  cp a           ; Z: it is one
  ret

IOLOW:
  cp $5C         ; \ ?
  ret

IOHIGH:
  cp $DC         ; XOR?
  ret z
  cp $DD         ; MOD?
  ret

IONOT:
  or a           ; NZ
  ret

; Check the operand at HL is a whole
; number, an integer scalar, or an
; element of an integer array with one
; subscript, itself a number or a
; scalar. Carry when it is not. Returns
; HL after it. AF and HL change.

ISHAPE:
  ld a,(hl)
  cp BZVAR+4     ; an element?
  jr nz,ISIMPLE

; IESHAPE checks an element alone.

IESHAPE:
  ld a,(hl)
  cp BZVAR+4     ; an integer array?
  scf
  ret nz
  inc hl         ; past the token
  inc hl         ; and the slot
  ld a,(hl)
  cp '('         ; a bracket next
  scf
  ret nz
  inc hl
  call ISIMPLE   ; the subscript
  ret c
  ld a,(hl)
  cp ')'         ; one only
  scf
  ret nz
  inc hl
  or a           ; carry clear
  ret

; A whole number or an integer scalar.

ISIMPLE:
  ld a,(hl)
  inc hl
  cp BZVAR+1     ; a scalar: two bytes
  jr z,ISIONE
  cp BZINT       ; a number: three
  scf
  ret nz
  inc hl

ISIONE:
  inc hl
  or a           ; carry clear
  ret

; The relation at HL into C: 1 for >, 2
; for = and 4 for <, joined. Carry when
; there is none, a sign comes twice or
; all three come. Returns HL after it.
; AF, B, C and HL change.

IREL:
  ld c,0         ; none yet

IRLOOP:
  ld a,(hl)
  sub $B1        ; from the > token
  cp 3           ; one of the three?
  jr nc,IRDONE
  inc a          ; 1, 2 or 3
  cp 3
  jr nz,IRBIT
  inc a          ; < is 4

IRBIT:
  ld b,a
  and c          ; seen already?
  scf
  ret nz
  ld a,b
  or c
  ld c,a         ; added
  inc hl
  jr IRLOOP

IRDONE:
  ld a,c
  or a           ; none?
  scf
  ret z
  cp 7           ; all three?
  scf
  ret z
  or a           ; carry clear
  ret

; The value at HL, already checked by
; IVSHAPE, into DE. Returns HL after
; it. Main registers change.

IVALUE:
  call IGET      ; DE = the first
  call IOPER     ; an operator?
  ret nz         ; no: DE it is
  inc hl         ; past it
  push de        ; the first
  push af        ; the operator
  call IGET      ; DE = the second
  pop af
  ex (sp),hl     ; HL = the first
  call IAPPLY    ; HL = HL op DE
  ex de,hl       ; DE = the value
  pop hl         ; the source
  ret

; As IVALUE, checking as it reads: the
; value at HL into DE when it is one of
; the forms, carry when it is not.
; Nothing is worked out before the
; statement's end is found. Main
; registers change.

IVALC:
  call IGETC     ; DE = the first
  ret c
  call IOPER     ; an operator?
  jr z,IVCOP
  call ATEND     ; the end?
  scf
  ret nz
  or a           ; carry clear
  ret

IVCOP:
  inc hl         ; past it
  push de        ; the first
  push af        ; the operator
  push hl
  call ISHAPE    ; a second operand
  jr c,IVCNOT
  call ATEND     ; and the end?
  jr nz,IVCNOT
  pop hl
  call IGET      ; DE = the second
  pop af
  ex (sp),hl     ; HL = the first
  call IAPPLY    ; HL = HL op DE
  ex de,hl       ; DE = the value
  pop hl         ; the source
  or a           ; carry clear
  ret

IVCNOT:
  pop hl

IVCBAD:
  pop af
  pop de
  scf            ; not one of them
  ret

; HL = HL op DE, op in A. + and - set
; the overflow flag with ADC and SBC,
; which ADD does not. AF, BC and DE
; change.

IAPPLY:
  cp $AA         ; +
  jr z,IAADD
  cp $AB         ; -
  jr z,IASUB
  cp $AC         ; *
  jp z,I16MUL
  cp 175         ; AND
  jr z,IABITS
  cp $B0         ; OR
  jr z,IAOR
  cp $DC         ; XOR
  jr z,IAXOR

; / \ and MOD: dividing by zero is
; DIVISION BY ZERO.

  ld c,a
  ld a,d
  or e           ; by zero?
  jp z,DHOOK
  ld a,c
  cp $AD         ; /
  jp z,I16DIV
  cp $5C         ; \
  jp z,I16IDV
  jp I16MOD      ; MOD

IAADD:
  or a
  adc hl,de
  jp pe,QHOOK    ; past a word
  ret

IASUB:
  or a
  sbc hl,de
  jp pe,QHOOK    ; past a word
  ret

; AND, OR and XOR, byte by byte.

IAOR:
  ld a,h
  or d           ; the high bytes
  ld h,a
  ld a,l
  or e           ; the low
  ld l,a
  ret

IAXOR:
  ld a,h
  xor d          ; the high bytes
  ld h,a
  ld a,l
  xor e          ; the low
  ld l,a
  ret

IABITS:
  ld a,h
  and d          ; the high bytes
  ld h,a
  ld a,l
  and e          ; the low
  ld l,a
  ret

; As IGET, checking the operand: carry
; when it is not one. Main registers
; change.

IGETC:
  ld a,(hl)
  cp BZVAR+4     ; an element?
  jr z,IGCEL
  cp BZVAR+1     ; a scalar?
  jr z,IGET
  cp BZINT       ; or a number
  scf
  ret nz
  jr IGET

IGCEL:
  push hl
  call IESHAPE   ; one subscript?
  pop hl
  ret c
  call IELEM     ; DE = the element
  ex de,hl
  ld a,(hl)      ; its word
  inc hl
  ld h,(hl)
  ld l,a
  ex de,hl       ; into DE
  or a           ; carry clear
  ret

; The operand at HL, already checked by
; ISHAPE, into DE, carry clear. Returns
; HL after it. Main registers change.

IGET:
  ld a,(hl)
  cp BZVAR+4     ; an element?
  jr z,IGELEM
  inc hl
  cp BZINT       ; a number?
  jr nz,IGVAR
  ld e,(hl)      ; its word
  inc hl
  ld d,(hl)
  inc hl
  or a           ; carry clear
  ret

IGVAR:
  ld a,(hl)      ; the slot
  inc hl
  push hl
  rst $18        ; HL = the cell
  ld e,(hl)      ; its word
  inc hl
  ld d,(hl)
  pop hl
  or a           ; carry clear
  ret

IGELEM:
  call IELEM     ; DE = the element
  ex de,hl
  ld a,(hl)      ; its word
  inc hl
  ld h,(hl)
  ld l,a
  ex de,hl       ; into DE
  ret

; The element at HL, already checked
; by IESHAPE: DE its address, from the
; array module's AR_ONE, as BAZA's code
; finds it. Returns HL after it. Main
; registers change.

IELEM:
  inc hl         ; past the token
  ld a,(hl)      ; the array's slot
  inc hl
  inc hl         ; past (
  push af
  call IGET      ; DE = the subscript
  pop af
  inc hl         ; past )
  push hl        ; the source
  rst $18        ; HL = the array's cell
  call AR_ONE    ; HL = the element
  ex de,hl
  pop hl
  ret


; Two words in an expression, entered
; from APPLY with HL at the left's
; payload, DE the right's and B the
; operation, the source on the stack.
; + - * and the relations, AND, OR,
; XOR, \ and MOD give a word, the
; value the f32 operation gives. When
; that would pass a word, as 32767 + 1
; does, and for / and ^, both are made
; f32 and APPLY's f32 way goes on, so
; the result is always the f32 one.

APINT:
  ld a,b
  cp $AD         ; /
  jp z,APTOF
  cp $AE         ; ^
  jp z,APTOF
  push bc        ; the operation
  push hl        ; the left's payload
  push de        ; the right's
  ld a,(de)      ; its low byte
  ld c,a
  inc de
  ld a,(de)
  ld d,a
  ld e,c         ; DE = the right
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; HL = the left
  ld a,b
  cp $E0         ; a relation?
  jr nc,APIREL
  cp $AA         ; +
  jr z,APIADD
  cp $AB         ; -
  jr z,APISUB
  cp $AC         ; *
  jr z,APIMUL
  cp 175         ; AND
  jr z,APIAND
  cp $B0         ; OR
  jr z,APIOR
  cp $DC         ; XOR
  jr z,APIXOR

; \ and MOD. Dividing by zero is
; DIVISION BY ZERO. -32768 \ -1 is
; 32768, past a word, so it goes the
; f32 way.

  ld a,d
  or e           ; by zero?
  jp z,DHOOK
  ld a,d
  and e
  inc a          ; by -1?
  jr nz,APIDIV
  ld a,h
  xor $80
  or l           ; -32768?
  jr z,APIOVF

APIDIV:
  ld a,b
  cp $5C         ; \
  jr z,APIIDV
  call I16MOD    ; MOD
  jr APIPUT

APIIDV:
  call I16IDV
  jr APIPUT

APIAND:
  call IABITS    ; bit by bit
  jr APIPUT

APIOR:
  call IAOR      ; OR
  jr APIPUT

APIXOR:
  call IAXOR     ; XOR
  jr APIPUT

APIADD:
  or a
  adc hl,de      ; sets overflow
  jp pe,APIOVF
  jr APIPUT

APISUB:
  or a
  sbc hl,de      ; sets overflow
  jp pe,APIOVF
  jr APIPUT

APIMUL:
  call IMUL      ; carry: too big
  jr c,APIOVF
  jr APIPUT

; A relation: -1 when it holds, else 0,
; compared as XIFINT compares.

APIREL:
  and 7          ; the relation
  ld c,a
  ld a,h
  xor $80        ; the left's turned
  ld h,a
  ld a,d
  xor $80        ; the right's
  ld d,a
  or a
  sbc hl,de      ; compared
  ld b,2         ; = holds
  jr z,APIRHAVE
  ld b,4         ; < holds
  jr c,APIRHAVE
  ld b,1         ; > holds

APIRHAVE:
  ld a,c
  and b          ; zero: false
  ld hl,0
  jr z,APIPUT
  dec hl         ; -1: true

; The word in HL replaces the left.

APIPUT:
  ld a,2         ; a word comes out
  ld (LASTTAG),a
  pop de         ; the right's payload
  pop de         ; the left's
  pop bc
  ex de,hl
  ld (hl),e      ; the result
  inc hl
  ld (hl),d
  pop hl         ; the source
  ret

; Past a word: the f32 way.

APIOVF:
  pop de         ; the right's payload
  pop hl         ; the left's
  pop bc         ; the operation
  jp APTOF

; HL = HL * DE, signed words, with
; carry when the product passes -32768
; or 32767. The sizes are multiplied, a
; multiplier that fits a byte taking
; eight steps. AF, BC and DE change.

IMUL:
  ld a,h
  xor d          ; the product's sign
  push af
  call IABSHL    ; HL = |HL|
  ex de,hl
  call IABSHL    ; DE = |DE|
  ld a,h
  or a           ; a byte multiplier?
  jr z,IMSWAP
  ex de,hl       ; try it the other way

IMSWAP:
  ld b,d
  ld c,e         ; BC = the multiplicand
  ex de,hl       ; DE = the multiplier
  ld hl,0
  ld a,16        ; sixteen steps
  inc d
  dec d          ; or eight?
  jr nz,IMLOOP
  ld d,e         ; its byte on top
  ld a,8

IMLOOP:
  add hl,hl      ; the product doubled
  jr c,IMOVER
  ex de,hl
  add hl,hl      ; the next bit out
  ex de,hl
  jr nc,IMSKIP
  add hl,bc      ; the multiplicand in
  jr c,IMOVER

IMSKIP:
  dec a
  jr nz,IMLOOP

; HL is the product's size, below
; 65536. Positive, it must be below
; 32768. Negative, 32768 will do.

  pop af         ; the sign
  jp m,IMNEG
  bit 7,h        ; 32768 or more?
  scf
  ret nz
  or a           ; carry clear
  ret

IMNEG:
  bit 7,h        ; below 32768?
  jr z,IMNEGIT
  ld a,h
  xor $80
  or l           ; exactly 32768?
  scf
  ret nz

IMNEGIT:
  call INEGHL    ; negative
  or a           ; carry clear
  ret

IMOVER:
  pop af         ; the sign dropped
  scf
  ret

; HL = |HL|, -32768 giving 8000h. Only
; AF and HL change.

IABSHL:
  bit 7,h        ; negative?
  ret z

; HL = -HL. Only AF and HL change.

INEGHL:
  xor a
  sub l
  ld l,a
  sbc a,a
  sub h          ; the high byte
  ld h,a
  ret

; Negate the top slot's word, DE at its
; payload, in place, with carry when it
; is -32768, whose negation is not a
; word. Only AF changes.

INEG:
  push de
  push hl
  ex de,hl       ; HL = the payload
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the word
  ld a,d
  xor $80
  or e           ; -32768?
  scf
  jr z,INEGOUT
  ex de,hl
  call INEGHL    ; HL = -word
  ex de,hl
  ld (hl),d      ; stored back
  dec hl
  ld (hl),e
  or a           ; carry clear

INEGOUT:
  pop hl
  pop de
  ret

; NOT of the top slot's word, DE at its
; payload: its bits turned. Only AF and
; DE change.

INOT:
  ld a,(de)
  cpl            ; the low byte
  ld (de),a
  inc de
  ld a,(de)
  cpl            ; the high
  ld (de),a
  ret

; NEXT for the cell HL, or the newest
; loop when HL is zero, as the
; runtime's FORNEXT does it. When the
; newest frame is an integer loop's,
; for this cell or any, the step is
; added and the limit compared here, as
; FORNEXT adds and compares a word.
; Anything else, and a sum past a
; word, goes to FORNEXT, the variable
; unchanged. A loop still going jumps
; to its body. Main registers change.

XNFAST:
  push hl        ; the cell or zero
  ex de,hl       ; DE = it
  ld hl,(RT_CTX+6)
  ld a,h
  or l           ; no frames?
  jp z,XNSLOW
  ld a,(hl)
  cp 3           ; an integer loop?
  jp nz,XNSLOW
  push hl        ; the frame
  inc hl
  inc hl
  inc hl         ; its variable
  ld c,(hl)
  inc hl
  ld b,(hl)      ; BC = its cell
  ld a,d
  or e           ; any loop will do?
  jr z,XNTHIS
  ld a,c
  cp e           ; this variable's?
  jr nz,XNSLOWF
  ld a,b
  cp d
  jr nz,XNSLOWF

; The limit at +9 and the step at +13,
; both words.

XNTHIS:
  ld de,5
  add hl,de      ; +9
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the limit
  inc hl
  inc hl
  inc hl         ; +13
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; HL = the step
  push de        ; the limit
  push hl        ; the step
  ld a,(bc)      ; the variable
  ld e,a
  inc bc
  ld a,(bc)
  ld d,a         ; DE = its word
  dec bc
  ex de,hl       ; HL = it, DE = step
  or a
  adc hl,de      ; the sum
  jp pe,XNOVF    ; past a word
  ld a,l
  ld (bc),a      ; stored
  inc bc
  ld a,h
  ld (bc),a
  pop de         ; the step
  pop bc         ; the limit

; C = the sum against the limit, 0, 1
; or FFh, and B the step's sign: the
; loop is done when they agree.

  or a
  sbc hl,bc      ; sum - limit
  ld c,0         ; equal
  jr z,XNSIGN
  ld c,1         ; greater
  jp pe,XNFLIP
  jp p,XNSIGN
  ld c,$FF       ; less
  jr XNSIGN

XNFLIP:
  jp m,XNSIGN    ; greater after all
  ld c,$FF       ; less

XNSIGN:
  ld a,d
  or e           ; a zero step?
  ld b,0
  jr z,XNTEST
  ld b,1         ; positive
  bit 7,d
  jr z,XNTEST
  ld b,$FF       ; negative

XNTEST:
  ld a,c
  cp b           ; done?
  pop hl         ; the frame
  pop de         ; the cell dropped
  jr z,XNDONE

; Again: the arena ends after this
; frame, the FOR's line is current, and
; the body runs, the return dropped.

  push hl
  ld de,28       ; one FOR frame
  add hl,de
  ld (CT_NEXT),hl
  pop hl
  ld de,5
  add hl,de      ; the body at +5
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the body
  inc hl
  ld a,(hl)      ; the FOR's line
  ld (RT_CTX),a
  inc hl
  ld a,(hl)
  ld (RT_CTX+1),a
  pop hl         ; the return dropped
  ex de,hl
  jp (hl)        ; the next pass

; Done: the frame is freed.

XNDONE:
  ld (CT_NEXT),hl
  inc hl         ; the link at +1
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the frame below
  ld (RT_CTX+6),de
  ret            ; on after the NEXT

XNOVF:
  pop hl         ; the step
  pop hl         ; the limit

XNSLOWF:
  pop hl         ; the frame

XNSLOW:
  pop hl         ; the cell or zero
  jp FORNEXT
