; Integer operands as 16-bit code: the
; integer, byte and address operands of
; CALL, POKE, OUT and WAIT, each an
; integer scalar, a whole number 0 to
; 32767, or an element of an integer
; array with one subscript, itself an
; integer scalar or a whole number, as
; in F%(I%). Anything else goes to the
; expression compiler unchanged.

; Each operand takes eight bytes:
; a kind, 0 for a number, 1 for a
; scalar and 2 for an element, a word,
; the number or the cell, and for an
; element its subscript's kind and
; word, then a signed index offset.
; intOper reads one into INTT.

; The ILLEGAL QUANTITY hook and the
; integer routines come with the
; conversions, which are selected with
; the floor and the slots as every
; program has them. A, B and C change.

intHooks:
  ld a,64+8+4
  jp xpSelect

; \ and MOD: LD HL,left, LD DE,right
; and LD A,n, n 0 for \ and 1 for MOD,
; then CALL F32IDM and JP C to the
; DIVISION BY ZERO hook, which an
; integer division brings in.

xpRidm:
  ld a,64+8+4    ; conversions, floor
  call xpSelect
  ld a,1         ; and the hooks
  ld (MODIDIV),a
  ld hl,(NOUTI16)
  ld de,I6_IDM
  add hl,de      ; F32IDM, relocated
  ld (XPHELP),hl
  ld a,(XPGOP)
  cp $DD         ; MOD?
  ld a,0         ; \ is 0
  jr nz,xpRidmOp
  inc a          ; MOD is 1

xpRidmOp:
  ld (XPHSEL),a  ; its selector
  call xpPair    ; left and right
  call xpRCall   ; LD A,n: CALL it
  ld a,$DA       ; JP C,hook
  ld de,(NOUTDIV)
  call emitW
  jp xpSetOk     ; free the right slot

; The operators a 16-bit value may
; have: + - * / AND OR XOR MOD and \.

intLoad:
  ld a,(hl)      ; the kind
  cp 2           ; an element?
  jr z,intLElem
  inc hl         ; its word
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = its word
  or a           ; a variable?
  jr nz,intLVar
  ld a,d
  xor b          ; turned if wanted
  ld d,a
  ld a,c
  or a           ; into HL?
  ld a,$21       ; LD HL,n
  jr z,intLNum
  ld a,$11       ; LD DE,n

intLNum:
  call emitW     ; opcode and word
  ret

intLVar:
  ld a,c
  or a           ; into HL?
  ld a,$2A       ; LD HL,(cell)
  jr z,intLCell
  ld a,$ED       ; LD DE,(cell) is
  rst $08        ; ED 5B
  ld a,$5B

intLCell:
  call emitW     ; opcode and word
  jr intLTurn

; An element: PUSH HL when DE is
; wanted, the address, then LD A,(HL),
; INC HL, LD H,(HL) and LD L,A for the
; value, and EX DE,HL and POP HL to put
; it in DE.

intLElem:
  ld a,c
  or a           ; into HL?
  jr z,intLadr
  ld a,$E5       ; PUSH HL
  rst $08

intLadr:
  push bc        ; the register, turn
  call intEadr   ; HL = the element
  rst $18
  DB 4,$7E,$23,$66,$6F
  pop bc         ; the register, turn
  ld a,c
  or a           ; into HL?
  jr z,intLTurn
  rst $18
  DB 2,$EB,$E1   ; EX DE,HL: POP HL

intLTurn:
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

; Emit the code that leaves in HL the
; address of the element described at
; HL: its subscript into DE, LD
; HL,cell and CALL AR_ONE. Main
; registers change.

intEadr:
  inc hl         ; past the kind
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the array's cell
  inc hl         ; the subscript
  push de        ; the array cell
  push hl        ; the index operand
  inc hl
  inc hl
  inc hl         ; signed offset
  ld e,(hl)
  inc hl
  ld d,(hl)
  pop hl         ; back to its kind
  push de
  ld bc,1        ; index into DE
  call intLoad
  pop de         ; offset to emit
  ld a,d
  or e
  call nz,intOff
  pop de         ; the array cell
  rst $28        ; LD HL,cell
  ld hl,(NOUTARR)
  ld de,AR_ONE
  jp callRel     ; CALL AR_ONE

; Add the offset to the emitted DE.
; Overflow cannot be a valid index.
; OR A, ADC HL,DE, JP PE, EX DE,HL.

intOff:
  rst $28        ; LD HL,offset
  rst $18
  DB 4,$B7,$ED,$5A,$EA
  ld de,(NOUTERR)
  rst $10        ; ILLEGAL QUANTITY
  ld a,$EB       ; index into DE
  rst $08
  ret

; Read an operand at HL, after spaces,
; into INTT: a whole number, an integer
; scalar or an element of an integer
; array with one subscript, itself a
; number or a scalar with an optional
; literal offset. An element
; selects the array module. Returns
; carry clear and HL after it and any
; spaces, or carry set when it is
; anything else. Main registers change.

intOper:
  rst $20
  push hl        ; the operand's start
  call nameKey   ; a name?
  jr c,intOsimp
  dec a          ; an integer?
  jr nz,intOsimp
  ld a,(hl)
  cp '('         ; an element?
  jr z,intOElem

intOsimp:
  pop hl         ; from the start
  call intSimp   ; a number or scalar
  ret c
  ld (INTT),a    ; its kind
  ld (INTT+1),de
  rst $20
  or a           ; carry clear
  ret

intOElem:
  pop af         ; drop the start
  inc hl         ; past the bracket
  push de        ; the array's name
  call intSimp   ; the subscript
  jr c,intONo
  ld (INTT+3),a  ; its kind
  ld (INTT+4),de
  ld de,0
  ld (INTT+6),de    ; the offset
  rst $20
  cp ')'
  jr z,intOEnd
  ld a,(INTT+3)  ; offset of a scalar?
  or a
  jr z,intONo
  call intOOff   ; read the offset
  jr c,intONo
  rst $20
  cp ')'
  jr nz,intONo

intOEnd:
  pop bc         ; the array's name
  inc hl         ; past the bracket
  ld d,b
  ld e,c         ; DE = the name
  ld a,1         ; an integer array
  call aCell     ; DE = its cell
  ld (INTT+1),de
  ld a,2         ; kind: an element
  ld (INTT),a

; Arrays use the control arena, the
; transfer module for errors and the
; conversions.

  call setArr    ; the array module
  ld a,64+8+4
  call xpSelect  ; and the conversions
  rst $20
  or a           ; carry clear
  ret

intONo:
  pop bc         ; discard the name
  scf
  ret

; Read + or - and an unsigned literal
; through 32767. Reject other forms.

intOOff:
  ld a,(hl)
  sub $AA        ; +, then -
  cp 2
  ccf
  ret c
  push af        ; the operator
  inc hl
  rst $20
  call intDigS   ; unsigned digits
  jr c,intOfNo
  call intFrac
  jr c,intOfNo   ; decimal or exponent
  bit 7,d
  jr nz,intOfNo
  pop af
  or a           ; addition?
  jr z,intOfSet
  xor a          ; negate the offset
  sub e
  ld e,a
  sbc a,a        ; high-byte borrow
  sub d
  ld d,a

intOfSet:
  ld (INTT+6),de    ; the offset
  or a
  ret

intOfNo:
  pop af         ; discard the operator
  scf
  ret

; Read a whole number up to 32767 or an
; integer scalar's name at HL, after
; spaces. Returns carry clear, A its
; kind, DE its word and HL after it, or
; carry set when it is anything else.
; AF, BC, DE and HL change.

intSimp:
  rst $20
  push hl        ; the operand's start
  call nameKey   ; a name?
  jr c,intLit
  cp 1           ; an integer?
  jr nz,intBad
  ld a,(hl)
  cp '('         ; an array element?
  jr z,intBad
  pop af         ; drop the start
  ld a,1         ; an integer scalar
  call vCell     ; DE = its cell
  jp retNz1      ; A 1, NZ, NC

intLit:
  pop hl         ; back to the start
  call intNum    ; DE = the number
  ret c
  call intFrac   ; a point or E next?
  ret c
  dec b          ; negative: any word
  jr z,intLitOk
  ld a,d
  add a,a        ; past 32767?
  ret c

intLitOk:
  xor a          ; kind: a number
  ret

; Return carry set when the byte at HL
; is a point or an E, so the digits
; before it are not a whole number.
; Only AF changes.

intFrac:
  ld a,(hl)
  cp '.'         ; a fraction follows?
  scf
  ret z
  cp 'E'         ; or an exponent?
  scf
  ret z
  or a           ; neither: carry clear
  ret

intBad:
  pop hl         ; not an operand
  scf
  ret

; Emit code that leaves the operand in
; INTT in A as a byte. A number up to
; 255 is LD A,n. Anything else is
; loaded into HL, then LD A,H, OR A and
; JP NZ to the ILLEGAL QUANTITY hook
; refuse a value outside 0 to 255, and
; LD A,L takes it. Main registers
; change.

intByte:
  ld a,(INTT)
  or a           ; a number?
  jr nz,intBVar
  ld a,(INTT+2)
  or a           ; past 255?
  jr nz,intBVar
  ld a,$3E       ; LD A,n
  rst $08
  ld a,(INTT+1)
  rst $08        ; the number
  ret

intBVar:
  ld hl,INTT
  ld bc,0        ; into HL, as it is
  call intLoad
  rst $18
  DB 3,$7C,$B7,$C2
  ld a,64+8+4
  call xpSelect  ; brings the hook
  ld de,(NOUTERR)
  rst $10        ; the hook's address
  ld a,$7D       ; LD A,L
  rst $08
  ret

; Compile an address at HL, after
; spaces, when it is a whole number up
; to 65535 or an integer operand, with
; no operator after it. The code leaves
; it in HL. Returns carry clear and HL
; after it, or carry set with HL
; unchanged and nothing emitted. Main
; registers change.

intAddr:
  rst $20
  push hl        ; the address's start
  call intNum    ; DE = a number?
  jr c,intAOper
  call intFrac   ; a point or E next?
  jr c,intANot
  call xpHasOp   ; with more to come?
  jr nz,intANot
  pop af         ; drop the start
  rst $28        ; LD HL,n
  or a           ; carry clear
  ret

intAOper:
  pop hl         ; from the start
  push hl
  call intOper   ; an integer operand?
  jr c,intANot
  call xpHasOp   ; with more to come?
  jr nz,intANot
  pop af         ; drop the start
  push hl        ; the source cursor
  ld hl,INTT
  ld bc,0        ; into HL, as it is
  call intLoad
  pop hl
  or a           ; carry clear
  ret

intANot:
  pop hl         ; back to the start
  scf
  ret

; Copy the operand in INTT to the eight
; bytes at DE. BC and HL survive. DE
; changes.

nlMark:
  ld c,0         ; no mark
  cp $D0         ; a negative constant?
  jr nz,nlMLit
  inc hl         ; past the mark
  dec b
  ld c,$80       ; the sign to flip

nlMLit:
  ld a,c
  push af        ; the sign
  call nlParse   ; a numeric literal?
  pop de         ; D = the sign
  push af        ; its status
  ld a,(NlValue+3)
  xor d          ; flipped if marked
  ld (NlValue+3),a
  pop af
  ret

; Read a whole number at HL, with a
; minus token before it or not.
; Returns carry clear, DE the number as
; a word, B 1 when it is negative and 0
; when not, and HL after it. Returns
; carry set when there is no digit,
; when a positive number passes 65535
; or a negative one -32768, with HL
; undefined. AF, BC, DE and HL change.

intNum:
  ld a,(hl)
  cp $AB         ; a minus token?
  jr z,intNeg
  cp $D0         ; or a negative &H?
  jr z,intNeg
  call intDigS   ; DE = the number
  ld b,0         ; not negative
  ret

intNeg:
  inc hl         ; past the minus
  call intDigS   ; DE = its size
  ret c
  ld a,d
  cp $80         ; up to 32768?
  jr c,intNegOk
  scf
  ret nz         ; 32769 or more
  ld a,e
  or a           ; exactly 32768?
  scf
  ret nz

intNegOk:
  xor a
  sub e          ; DE = the number
  ld e,a
  sbc a,a
  sub d
  ld d,a
  ld b,1         ; negative
  or a           ; carry clear
  ret

; Read the digits at HL as a number.
; Returns carry clear, DE the number
; and HL after the digits, or carry set
; when there is no digit or the number
; passes 65535, with HL undefined. AF,
; BC, DE and HL change.

intDigS:
  ld a,(hl)      ; the first byte
  sub '0'
  cp 10          ; a digit first?
  ccf
  ret c          ; no: carry set
  ld b,h
  ld c,l         ; BC reads the digits
  ld hl,0        ; the number so far

intDig:
  ld a,(bc)
  sub '0'
  cp 10          ; a digit?
  jr nc,intDone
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
  jr intDig

intDone:
  ex de,hl       ; DE = the number
  ld h,b
  ld l,c         ; HL = after them
  or a           ; carry clear
  ret
