; Integer statements compiled as 16-bit
; code. An assignment of one of the
; forms
;
;   V% = A%        V% = A% + B%
;   V% = n         V% = A% - B%
;   V% = A% * B%   V% = A% / B%
;   V% = A% \ B%   V% = A% MOD B%
;   V% = A% AND B%, OR and XOR too
;
; and an IF whose condition is one
; relation between two operands, as in
; IF A% < B% THEN, need no f32
; arithmetic. V%, A% and B% are integer
; scalars or elements of an integer
; array with one subscript, itself an
; integer scalar or a whole number, as
; in F%(I%). Either operand may be a
; whole number, 0 to 32767. A result
; past -32768 or 32767 is ILLEGAL
; QUANTITY, as it is when the f32
; result is stored. A quotient is
; rounded down, as that store rounds
; it, and dividing by zero is DIVISION
; BY ZERO. V% = (I% \ 4) + 1, I% a
; scalar, becomes shifts, through
; rngLet. Anything else goes to the
; expression compiler unchanged.

; Each operand takes eight bytes:
; a kind, 0 for a number, 1 for a
; scalar and 2 for an element, a word,
; the number or the cell, and for an
; element its subscript's kind and
; word, then a signed index offset.
; intOper reads one into INTT.
; INTA and INTB are a statement's two
; operands, INTV an element being
; assigned and INTOP the operator's
; token, or zero.

; Compile an assignment to an integer
; scalar, entered by JP from tryLet
; with HL at the value, its start in
; XPSOURCE and the target's cell in
; TARGCELL. Jumps on to the next
; statement, or to exprLet when the
; value is not one of the forms. Main
; registers change.

intLet:
  call intValue  ; one of the forms?
  jp c,rngLet    ; no: a range form?
  push hl        ; the source cursor
  call intEmitV  ; the value in HL

intStore:
  ld a,$22       ; LD (target),HL
  ld de,(TARGCELL)
  call emitW     ; the store
  pop hl
  jp nextStmt

; Compile V% = (I% \ 4) + 1, which
; intValue declines, I% an integer
; scalar. xpParse reads the value at
; XPSOURCE with recording on, so the
; callbacks only match each value and
; operation against RngShape, emitting
; and binding nothing. A whole match
; that ends the statement becomes
; shifts. Anything else goes to
; exprLet, which reads the source
; again and reports its errors. Main
; registers change.

; A word \ 4 needs 14 signed bits and
; adding 1 needs 15, so the sum fits a
; word: no ILLEGAL QUANTITY test.

rngLet:
  ld a,1         ; record from step 1
  ld (RNGSTEP),a
  call xpSpan    ; HL, B = the value
  call xpParse   ; A = its status
  or a           ; accepted?
  call z,rngNext    ; FFh after 5
  ld c,a
  xor a
  ld (RNGSTEP),a    ; recording off
  inc c          ; all five matched?
  call z,spendSt    ; nothing after?
  jp nz,exprLet
  push hl        ; the source cursor
  ld hl,(RNGNAME)
  call nameKey   ; DE = I%'s name
  call vCell     ; DE = its cell
  ld a,$2A       ; LD HL,(cell)
  call emitW

; BIT 7,H and JR Z skip the bias a
; negative value needs to round toward
; zero, INC HL three times. SRA H and
; RR L twice divide by 4, then INC HL.

  rst $18        ; emits 16 bytes
  DB 16,$CB,$7C,$28,3
  DB $23,$23,$23
  DB $CB,$2C,$CB,$1D
  DB $CB,$2C,$CB,$1D,$23
  jr intStore    ; LD (target),HL

; Recording's value callback, entered
; by JP from xpAtom with HL and B at
; the value. Where RngShape has 0 it
; must be an integer scalar, its name
; kept in RNGNAME, and where it has 1
; to 7Fh a literal of that value.
; Status 0 with HL and B after it, else
; 2, which stops the parse.

rngAtom:
  call rngNext   ; A = what is due
  or a           ; the scalar?
  jr z,rngVar
  cp $80         ; an operator is due
  jr nc,rngNo
  push af        ; the literal due
  ld a,(hl)
  call nlMark    ; 0: a literal
  or a
  jr nz,rngNoLit
  call xpATail   ; keep the tail
  call nlWord    ; DE = its word
  jr c,rngNoLit  ; not 0 to 32767
  pop af
  cp e           ; the literal due?
  jr nz,rngNo
  inc d
  dec d          ; and below 256?
  jp z,xpAtomOk  ; HL, B after it

rngNo:
  jp xpAunsUp    ; status 2

rngNoLit:
  pop af         ; drop the literal
  jr rngNo

rngVar:
  ld (RNGNAME),hl   ; for later
  call nameKey   ; A = its kind
  jr c,rngNo     ; not a name
  dec a          ; an integer?
  jr nz,rngNo
  ld a,(hl)
  cp '('         ; an element?
  jr z,rngNo
  call xpATail   ; the tail after it
  jp xpAtomOk    ; HL, B at it

; Recording's operation callback,
; entered by JP from xpReduce: the
; operator in XPGOP must be the one
; RngShape has for this step. Status 0,
; else 2, which stops the parse.

rngRed:
  call rngNext   ; A = what is due
  ld hl,XPGOP
  cp (hl)        ; this operator?
  jp z,xpCbOk
  jr rngNo

; Return A, RngShape's byte for the
; step in RNGSTEP, and move it to the
; next. HL and BC survive; DE changes.

rngNext:
  push hl
  ld hl,RNGSTEP
  ld e,(hl)      ; the step, from 1
  inc (hl)       ; then the next
  ld d,0
  ld hl,RngShape-1
  add hl,de      ; its byte
  ld a,(hl)
  pop hl
  ret

; The admitted form's steps, in the
; order the parser reports them: 0 an
; integer scalar, 1 to 7Fh a literal,
; or an operator. Nothing matches FFh,
; past the end. The values a parse can
; accept in five steps must be at 0, 1
; and 3, since no operator is 0, 4 or
; 1, so only this form matches.

RngShape: DB    0,4,$5C,1,$AA,$FF

; Compile an assignment to an element
; of an integer array, called from
; tryArLet with the name at ARSTART.
; When the statement is one of the
; forms, the code works out the
; element's address first and keeps it
; on the stack while the value is
; formed, and this jumps on to the next
; statement, dropping its return and
; the word tryArLet pushed. Otherwise it
; returns with nothing emitted. Main
; registers change.

intArLet:
  ld hl,(ARSTART)
  call intOper   ; the target
  ret c
  ld a,(INTT)
  cp 2           ; an element?
  ret nz
  ld de,INTV
  call intKeep   ; kept as the target
  ld a,(hl)
  cp $B2         ; the = token?
  ret nz
  inc hl         ; past it
  call intValue  ; one of the forms?
  ret c
  pop af         ; the return
  pop af         ; and the saved cursor
  push hl        ; the source cursor
  ld hl,INTV
  call intEadr   ; HL = the element
  ld a,$E5       ; PUSH HL
  rst $08
  call intEmitV  ; the value in HL

; POP DE, EX DE,HL, LD (HL),E, INC HL
; and LD (HL),D store it.

  rst $18
  DB 5,$D1,$EB,$73,$23,$72
  pop hl         ; the source cursor
  jp nextStmt

; Read a value at HL: one operand, or
; two with one of IntOps's operators
; between them, up to the statement's
; end. Returns carry
; clear with INTA, INTB and INTOP set
; and HL at the end, or carry set when
; it is anything else. Main registers
; change.

intValue:
  call intOper   ; the first operand
  ret c
  ld de,INTA
  call intKeep   ; kept as the first
  ld a,(hl)
  push hl
  ld hl,IntOps
  ld bc,9        ; nine operators
  cpir           ; Z: it is one
  pop hl
  ld b,0         ; no operator
  jr nz,intEnd
  ld b,a         ; the operator
  inc hl         ; past it
  push bc
  call intOper   ; the second operand
  pop bc
  ret c
  ld de,INTB
  call intKeep   ; kept as the second

intEnd:
  ld a,b
  ld (INTOP),a   ; zero for none
  call spendSt   ; nothing else follows?
  ret z          ; carry is clear
  scf
  ret

; Emit the code that leaves intValue's
; value in HL. Main registers change.

intEmitV:
  ld hl,INTA
  ld bc,0        ; into HL, as it is
  call intLoad
  ld a,(INTOP)
  or a           ; no operator?
  ret z
  ld hl,INTB
  ld bc,1        ; into DE, as it is
  call intLoad

; + and -: OR A, then ADC HL,DE or SBC
; HL,DE, which set the overflow flag as
; ADD does not, and JP PE to the
; ILLEGAL QUANTITY hook.

  ld a,(INTOP)
  cp $AC         ; + or -?
  jr nc,intOther
  cp $5C         ; and not \
  jr z,intOther
  call intHooks
  rst $18
  DB 2,$B7,$ED   ; OR A, the ED prefix
  ld a,(INTOP)
  cp $AA         ; adding?
  ld a,$5A       ; ADC HL,DE
  jr z,intSum
  ld a,$52       ; SBC HL,DE

intSum:
  rst $08
  ld a,$EA       ; JP PE,hook
  ld de,(NOUTERR)
  call emitW     ; the jump
  ret

; AND, OR and XOR work on each byte: LD
; A,H, the operation with D, LD H,A,
; then the same with L and E. C is the
; opcode for D, and the one for E
; follows it.

intOther:
  ld c,$A2       ; AND D
  cp 175         ; the AND token
  jr z,intBits
  ld c,$B2       ; OR D
  cp $B0
  jr z,intBits
  ld c,$AA       ; XOR D
  cp $DC
  jr nz,intMd

intBits:
  ld a,$7C       ; LD A,H
  rst $08
  ld a,c
  rst $08        ; with D
  ld a,$67       ; LD H,A
  rst $08
  ld a,$7D       ; LD A,L
  rst $08
  ld a,c
  inc a
  rst $08        ; with E
  ld a,$6F       ; LD L,A
  rst $08
  ret

; * is CALL I16MUL, which raises
; ILLEGAL QUANTITY itself. A division
; first has LD A,D, OR E and JP Z to
; the DIVISION BY ZERO hook, then CALL
; I16DIV, I16IDV for \ or I16MOD.

intMd:
  call intHooks
  ld a,(INTOP)
  ld de,I6_MUL
  cp $AC         ; multiplying?
  jr z,intMdGo
  ld a,1         ; brings the hook
  ld (MODIDIV),a
  rst $18
  DB 3,$7A,$B3,$CA
  ld de,(NOUTDIV)
  rst $10        ; the hook's address
  ld a,(INTOP)
  ld de,I6_DIV
  cp $AD         ; the / token?
  jr z,intMdGo
  ld de,I6_IDV
  cp $5C         ; the \ operator?
  jr z,intMdGo
  ld de,I6_MOD

intMdGo:
  jp i16Call     ; CALL a conversion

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

IntOps:
  DB $AA,$AB,$AC,$AD,175
  DB $B0,$DC,$DD,$5C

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

intCond:
  push hl        ; the condition's start
  call intOper   ; the left operand
  jr c,intCNot
  ld de,INTA
  call intKeep   ; kept as the left
  ld c,0         ; the relation so far

; The relation's tokens, > = and <,
; give mask bits 1, 2 and 4.

intCRel:
  ld a,(hl)
  sub $B1        ; from the > token
  cp 3           ; one of the three?
  jr nc,intCMask
  inc a          ; 1, 2 or 3
  cp 3
  jr nz,intCBit
  inc a          ; < is bit 4

intCBit:
  ld b,a
  and c          ; a token twice?
  jr nz,intCNot
  ld a,b
  or c
  ld c,a         ; one more token
  inc hl
  jr intCRel

intCMask:
  ld a,c
  or a           ; no relation?
  jr z,intCNot
  cp 7           ; all three?
  jr z,intCNot
  push bc        ; the mask
  call intOper   ; the right operand
  pop bc
  jr c,intCNot
  ld de,INTB
  call intKeep   ; kept as the right
  ld a,(hl)
  cp $A7         ; THEN next?
  jr z,intCGo
  cp $89         ; or GOTO?
  jr nz,intCNot

; With X and Y the operands, X - Y
; leaves carry when X < Y and zero when
; they are equal. > and <= take the
; operands the other way round. The
; table gives the false jump's opcode.

intCGo:
  pop af         ; drop the start
  push hl        ; the source cursor
  ld a,c         ; the mask, 1 to 6
  ld hl,IntCTab-1
  ld e,a
  ld d,0         ; DE = the mask
  add hl,de
  ld a,(hl)      ; the jump's opcode
  push af
  ld hl,INTA     ; X
  ld de,INTB     ; Y
  ld a,c
  cp 1           ; >?
  jr z,intCSwap
  cp 6           ; <=?
  jr nz,intCEmit

intCSwap:
  ex de,hl       ; the other way round

; An order needs the sign bits turned,
; so that the unsigned SBC orders signed
; values. = and <> compare the bits as
; they are, and need no turn.

intCEmit:
  ld b,$80       ; turned for an order
  ld a,c
  cp 2           ; =?
  jr z,intCeq
  cp 5           ; <>?
  jr nz,intCLoad

intCeq:
  ld b,0         ; as they are

intCLoad:
  push de        ; Y
  push bc        ; the turn
  ld c,0         ; X into HL
  call intLoad
  pop bc         ; the turn
  pop hl
  ld c,1         ; Y into DE
  call intLoad
  rst $18        ; OR A: SBC HL,DE
  DB 3,$B7,$ED,$52
  pop af         ; the opcode
  pop hl         ; the source cursor
  or a           ; carry clear
  ret

intCNot:
  pop hl         ; back to the start
  scf
  ret

; The jump taken when the relation is
; false, by mask: >, =, >=, <, <> and
; <=. They are JP NC, JP NZ, JP C, JP
; NC, JP Z and JP C.

IntCTab:
  DB $D2,$C2,$DA,$D2,$CA,$DA

; Emit the load of the operand at HL
; into HL when C is 0 or DE when C is
; 1. B is 80h to turn its sign bit
; over, for a comparison, or 0. A
; number is turned here. A variable is
; turned by code: LD A,H, XOR 80h, LD
; H,A, or the same with D. An element
; loaded into DE keeps HL on the stack
; meanwhile. Main registers change.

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

intKeep:
  push hl        ; the source cursor
  push bc
  ld hl,INTT
  ld bc,8        ; one operand
  ldir
  pop bc
  pop hl
  ret

; Read a numeric literal at HL as
; nlParse does, with B the bytes left,
; for the expression parser. D0h before
; it marks a negative &H constant: its
; sign belongs to the value, not to an
; operator, so it is flipped here and
; precedence cannot move it. A, HL, B
; and NlValue are nlParse's results.
; Main registers change.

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
