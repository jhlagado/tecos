; Integer statements compiled as 16-bit
; code. An assignment of one of the
; forms
;
;   V% = A%        V% = A% + B%
;   V% = n         V% = A% - B%
;
; and an IF whose condition is one
; relation between two operands, as in
; IF A% < B% THEN, need no f32
; arithmetic when V%, A% and B% are
; integer scalars, either operand a
; whole number, 0 to 32767. A sum or
; difference past -32768 or 32767 is
; ILLEGAL QUANTITY, as it is when the
; f32 result is stored. Anything else
; goes to the expression compiler
; unchanged.

; An operand is described by a kind
; byte, 0 for a number and 1 for a
; variable, and a word, the number or
; the variable's cell. The two operands
; and the operator are kept in the CALL
; argument table, which is free outside
; a CALL statement: INTA and INTB the
; operands and INTOP the operator's
; token, or zero.

; Compile an assignment to an integer
; scalar, entered by JP from TRYLET
; with HL at the value, its start in
; XPSOURCE and the target's cell in
; TARGCELL. Jumps on to the next
; statement, or to EXPRLET when the
; value is not one of the forms. Main
; registers change.

INTLET:
  call INTOPER   ; the first operand
  jr c,INTNOT
  ld (INTA),a    ; its kind
  ld (INTA+1),de
  rst $20
  ld b,0         ; no operator
  cp $AA         ; the + token?
  jr z,INTSEC
  cp $AB         ; the - token?
  jr nz,INTEND

INTSEC:
  ld b,a         ; the operator
  inc hl         ; past it
  push bc
  call INTOPER   ; the second operand
  pop bc
  jr c,INTNOT
  ld (INTB),a    ; its kind
  ld (INTB+1),de

INTEND:
  ld a,b
  ld (INTOP),a   ; zero for none
  call SPENDST   ; nothing else follows?
  jr nz,INTNOT
  push hl        ; the source cursor
  ld hl,INTA
  ld bc,0        ; into HL, as it is
  call INTLOAD
  ld a,(INTOP)
  or a           ; no operator?
  jr z,INTSTORE
  ld hl,INTB
  ld bc,1        ; into DE, as it is
  call INTLOAD

; OR A, then ADC HL,DE or SBC HL,DE,
; which set the overflow flag as ADD
; does not, and JP PE to the ILLEGAL
; QUANTITY hook.

  rst $18
  DB 2,$B7,$ED   ; OR A, the ED prefix
  ld a,(INTOP)
  cp $AA         ; adding?
  ld a,$5A       ; ADC HL,DE
  jr z,INTSUM
  ld a,$52       ; SBC HL,DE

INTSUM:
  rst $08

; The hook comes with the conversions,
; which are selected with the floor and
; the slots as every program has them.

  ld a,64+8+4
  call XPSELECT  ; brings the hook
  ld a,$EA       ; JP PE,hook
  ld de,(NOUTERR)
  rst $30        ; the jump

INTSTORE:
  ld a,$22       ; LD (target),HL
  ld de,(TARGCELL)
  rst $30        ; the store
  pop hl
  jp NEXTSTMT

INTNOT:
  jp EXPRLET     ; parses it again

; Compile an IF's condition at HL when
; it is one relation between two
; integer operands with THEN or GOTO
; after it. The code compares them as
; unsigned words with their sign bits
; turned over, which orders signed
; values, and leaves the flags. Returns
; carry clear, HL after the condition
; and A the opcode of the jump taken
; when it is false. Otherwise returns
; carry set, HL unchanged and nothing
; emitted. Main registers change.

INTCOND:
  push hl        ; the condition's start
  call INTOPER   ; the left operand
  jr c,INTCNOT
  ld (INTA),a    ; its kind
  ld (INTA+1),de
  rst $20
  ld c,0         ; the relation so far

; The relation's tokens, > = and <,
; give mask bits 1, 2 and 4.

INTCREL:
  ld a,(hl)
  sub $B1        ; from the > token
  cp 3           ; one of the three?
  jr nc,INTCMASK
  inc a          ; 1, 2 or 3
  cp 3
  jr nz,INTCBIT
  inc a          ; < is bit 4

INTCBIT:
  ld b,a
  and c          ; a token twice?
  jr nz,INTCNOT
  ld a,b
  or c
  ld c,a         ; one more token
  inc hl
  jr INTCREL

INTCMASK:
  ld a,c
  or a           ; no relation?
  jr z,INTCNOT
  cp 7           ; all three?
  jr z,INTCNOT
  push bc        ; the mask
  call INTOPER   ; the right operand
  pop bc
  jr c,INTCNOT
  ld (INTB),a    ; its kind
  ld (INTB+1),de
  rst $20
  cp $A7         ; THEN next?
  jr z,INTCGO
  cp $89         ; or GOTO?
  jr nz,INTCNOT

; With X and Y the operands, X - Y
; leaves carry when X < Y and zero when
; they are equal. > and <= take the
; operands the other way round. The
; table gives the false jump's opcode.

INTCGO:
  pop af         ; drop the start
  push hl        ; the source cursor
  ld a,c         ; the mask, 1 to 6
  ld hl,INTCTAB-1
  ld e,a
  ld d,0         ; DE = the mask
  add hl,de
  ld a,(hl)      ; the jump's opcode
  push af
  ld hl,INTA     ; X
  ld de,INTB     ; Y
  ld a,c
  cp 1           ; >?
  jr z,INTCSWAP
  cp 6           ; <=?
  jr nz,INTCEMIT

INTCSWAP:
  ex de,hl       ; the other way round

INTCEMIT:
  push de        ; Y
  ld bc,$8000    ; X into HL, turned
  call INTLOAD
  pop hl
  ld bc,$8001    ; Y into DE, turned
  call INTLOAD
  rst $18        ; OR A: SBC HL,DE
  DB 3,$B7,$ED,$52
  pop af         ; the opcode
  pop hl         ; the source cursor
  or a           ; carry clear
  ret

INTCNOT:
  pop hl         ; back to the start
  scf
  ret

; The jump taken when the relation is
; false, by mask: >, =, >=, <, <> and
; <=. They are JP NC, JP NZ, JP C, JP
; NC, JP Z and JP C.

INTCTAB:
  DB $D2,$C2,$DA,$D2,$CA,$DA

; Emit the load of the operand at HL, a
; kind byte and a word, into HL when C
; is 0 or DE when C is 1. B is 80h to
; turn its sign bit over, for a
; comparison, or 0. A number is turned
; here. A variable is turned by code:
; LD A,H, XOR 80h, LD H,A, or the same
; with D. Main registers change.

INTLOAD:
  ld a,(hl)      ; the kind
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = its word
  or a           ; a variable?
  jr nz,INTLVAR
  ld a,d
  xor b          ; turned if wanted
  ld d,a
  ld a,c
  or a           ; into HL?
  ld a,$21       ; LD HL,n
  jr z,INTLNUM
  ld a,$11       ; LD DE,n

INTLNUM:
  rst $30        ; opcode and word
  ret

INTLVAR:
  ld a,c
  or a           ; into HL?
  ld a,$2A       ; LD HL,(cell)
  jr z,INTLCELL
  ld a,$ED       ; LD DE,(cell) is
  rst $08        ; ED 5B
  ld a,$5B

INTLCELL:
  rst $30        ; opcode and word
  ld a,b
  or a           ; as it is?
  ret z
  ld a,c
  add a,a        ; 0 or 2
  neg
  add a,$7C      ; LD A,H or LD A,D
  rst $08
  rst $18
  DB 2,$EE,$80   ; XOR 80h
  ld a,c
  rrca           ; C times 16
  rrca
  rrca
  rrca           ; 0 or 10h
  neg
  add a,$67      ; LD H,A or LD D,A
  rst $08
  ret

; Read an integer operand at HL, after
; spaces: an integer scalar's name or a
; whole number up to 32767. Returns
; carry clear, A its kind, DE its word
; and HL after it, or carry set when it
; is anything else. AF, BC, DE and HL
; change.

INTOPER:
  rst $20
  push hl        ; the operand's start
  call NAMEKEY   ; a name?
  jr c,INTLIT
  cp 1           ; an integer?
  jr nz,INTBAD
  ld a,(hl)
  cp '('         ; an array element?
  jr z,INTBAD
  pop af         ; drop the start
  ld a,1         ; an integer scalar
  call VCELL     ; DE = its cell
  ld a,1         ; kind: a variable
  or a           ; carry clear
  ret

INTLIT:
  pop hl         ; back to the start
  call INTNUM    ; DE = the number
  ret c
  ld a,d
  add a,a        ; past 32767?
  ld a,0         ; kind: a number
  ret

INTBAD:
  pop hl         ; not an operand
  scf
  ret

; Read the digits at HL as a number.
; Returns carry clear, DE the number
; and HL after the digits, or carry set
; when there is no digit or the number
; passes 65535, with HL undefined. AF,
; BC, DE and HL change.

INTNUM:
  ld a,(hl)      ; the first byte
  sub '0'
  cp 10          ; a digit first?
  ccf
  ret c          ; no: carry set
  ld b,h
  ld c,l         ; BC reads the digits
  ld hl,0        ; the number so far

INTDIG:
  ld a,(bc)
  sub '0'
  cp 10          ; a digit?
  jr nc,INTDONE
  ld d,h
  ld e,l
  add hl,hl      ; times 2
  ret c          ; past 65535
  add hl,hl      ; times 4
  ret c
  add hl,de      ; times 5
  ret c
  add hl,hl      ; times 10
  ret c
  ld e,a
  ld d,0
  add hl,de      ; plus the digit
  ret c
  inc bc         ; past the digit
  jr INTDIG

INTDONE:
  ex de,hl       ; DE = the number
  ld h,b
  ld l,c         ; HL = after them
  or a           ; carry clear
  ret
