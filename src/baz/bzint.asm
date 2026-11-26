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
; Runs it and goes on, or jumps to
; XLKIND with A the kind when it is not
; one of the forms.

XLINTF:
  push hl        ; the statement
  inc hl         ; past the token
  inc hl         ; and the slot
  ld a,(hl)
  cp $B2         ; =
  jr nz,XLINO
  inc hl
  call IVSHAPE   ; one of the forms?
  jr c,XLINO
  pop hl
  inc hl
  ld a,(hl)      ; the slot
  inc hl
  inc hl         ; past =
  push af
  call IVALUE    ; DE = the value
  pop af
  push hl        ; the source
  rst $18        ; HL = the cell
  ld (hl),e      ; stored
  inc hl
  ld (hl),d
  pop hl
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
; from RUNSTMT with HL after IF. The
; operands are compared as signed words.
; Goes to XIFDEC with A zero when the
; relation is false and HL at THEN or
; GOTO, or to XIFF32 with HL unchanged
; when the condition is not one of the
; forms.

XIFINT:
  push hl        ; the condition
  call ISHAPE    ; the left operand
  jr c,XIFINO
  call IREL      ; C = the relation
  jr c,XIFINO
  call ISHAPE    ; the right operand
  jr c,XIFINO
  ld a,(hl)
  cp $A7         ; THEN next?
  jr z,XIFIGO
  cp $89         ; or GOTO?
  jr nz,XIFINO

XIFIGO:
  pop hl         ; the condition
  call IGET      ; DE = the left
  push de
  call IREL      ; C = the relation
  push bc
  call IGET      ; DE = the right
  pop bc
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
  jp XIFDEC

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
; operators, A then the operator. Only
; AF changes.

IOPER:
  ld a,(hl)
  push hl
  push bc
  ld hl,IOPS
  ld bc,9        ; nine operators
  cpir           ; Z: it is one
  pop bc
  pop hl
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

; The operand at HL, already checked by
; ISHAPE, into DE. Returns HL after it.
; Main registers change.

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

; The operators a 16-bit value may
; have, as BAZA's INTOPS.

IOPS:     DB    $AA,$AB,$AC,$AD,175
          DB    $B0,$DC,$DD,$5C
