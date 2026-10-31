; Binary operations, 24 bits and signed, on the left value VL and the right VR.
; The result replaces VR and its kind KR. A value out of range is refused where
; Atom refuses it, so the two agree on what fits.

; ARITH applies operator OPX. A forward value on either side goes to FWDOP;
; if either side has a kind, KINDOP sets the result's. Changes all registers.
ARITH:	LD	A,(KL)
	LD	C,A
	LD	A,(KR)
	OR	C		; The kinds' bit 7 shows a forward value,
	JP	M,FWDOP
	CALL	NZ,KINDOP	; and a nonzero OR any kind but absolute.
	LD	A,(OPX)

; ARITH2 runs the routine for operator number A from .tab.
ARITH2:	ADD	A,A
	LD	E,A		; The table holds words.
	LD	D,0
	LD	HL,.tab
	ADD	HL,DE
	LD	E,(HL)
	INC	HL		; Fetch the routine's address.
	LD	D,(HL)
	EX	DE,HL
	JP	(HL)		; The routine returns to ARITH's caller.
.tab:	DW	OPOR		; 0, or: numbered as OPTAB numbers them.
	DW	OPXOR		; 1, exclusive or.
	DW	OPAND		; 2, and.
	DW	OPSHL		; 3, left shift.
	DW	OPSHR		; 4, right shift.
	DW	OPADD		; 5, add.
	DW	OPSUB		; 6, subtract.
	DW	OPMUL		; 7, multiply.
	DW	OPDIV		; 8, divide.
	DW	OPREM		; 9, remainder.

; KINDOP sets KR by the relocation rules. Only a sum or a difference can keep a
; meaning a page offset corrects; everything else becomes VK_ERR.
KINDOP:	LD	A,(KL)
	ADD	A,A		; Index the pair of kinds as left*4+right.
	ADD	A,A
	LD	C,A
	LD	A,(KR)		; The right kind fills the low two bits.
	OR	C
	LD	C,A
	LD	A,(OPX)		; Which table depends on the operator.
	LD	HL,KTABP	; Each table lists the pairs allowed.
	CP	5
	JR	Z,.scan		; Add has its own list of pairs.
	LD	HL,KTABM
	CP	6
	JR	Z,.scan		; And so has subtract.
.bad:	LD	A,VK_ERR	; Not listed, or not + or -.
	JR	.set
.scan:	LD	A,(HL)		; Each entry: the pair, then the resulting kind.
	INC	HL
	INC	A		; FFh ends the list.
	JR	Z,.bad
	DEC	A
	CP	C
	LD	A,(HL)		; Keep the result ready; LD spares the flags.
	INC	HL
	JR	NZ,.scan
.set:	LD	(KR),A		; This is the kind of the whole operation.
	RET
KTABP:	DB	1,VK_REL	; A pair of kinds, then the kind of the sum.
	DB	4,VK_REL
	DB	2,VK_HIGH
	DB	8,VK_HIGH
	DB	$FF
KTABM:	DB	4,VK_REL	; The same, for a difference.
	DB	8,VK_HIGH
	DB	5,VK_ABS
	DB	10,VK_ABS
	DB	$FF

; FWDOP combines a forward value with a known one. Only symbol+constant,
; symbol-constant and constant+symbol can be held in a pending entry, and
; not once LOW or HIGH has been applied.
FWDOP:	LD	A,(OPX)		; B holds the operator for all three paths.
	LD	B,A
	LD	A,(KL)
	OR	A		; Bit 7 of the left kind: the symbol's there.
	JP	P,.right
	AND	VK_LOW+VK_HI	; LOW(F)+1 needs a tree.
	JP	NZ,ERFWD
	LD	A,B		; Left forward: + and - can keep one symbol.
	CP	5
	JR	Z,.left
	CP	6
	JP	NZ,ERFWD
.left:	LD	A,(KR)		; The constant's kind, to go in the low bits.
	JR	.do
.right:	LD	A,B		; Constant minus symbol needs a negative.
	CP	5		; Only plus has a symbol on the right.
	JP	NZ,ERFWD
	LD	A,(KR)		; Its transform would be lost in a sum.
	AND	VK_LOW+VK_HI
	JP	NZ,ERFWD
	LD	A,(KL)
.do:	AND	3		; Keep the constant's kind for a driver's check.
	OR	VK_FWD
	PUSH	AF		; ARITH2's routines change every register.
	LD	A,B
	CALL	ARITH2		; The addend is ordinary arithmetic.
	POP	AF
	LD	(KR),A		; The result stays forward, kind in low bits.
	RET

; OPOR, OPXOR and OPAND each pass BYTEOP their opcode.
OPOR:	LD	A,$B6		; OR A,(HL) over each byte.
	JR	BYTEOP

; OPXOR passes BYTEOP the opcode of XOR A,(HL).
OPXOR:	LD	A,$AE		; XOR A,(HL) over each byte.
	JR	BYTEOP

; OPAND passes BYTEOP the opcode of AND A,(HL).
OPAND:	LD	A,$A6		; AND A,(HL) over each byte.

; BYTEOP sets VR to VL op VR over all three bytes. A is the opcode of an
; instruction op A,(HL), written into the loop. Keeps C.
BYTEOP:	LD	(.op),A		; The one instruction that varies.
	LD	HL,VR		; HL walks the right value, the result too.
	LD	DE,VL
	LD	B,3
	OR	A		; ADC and SBC start with no carry.
.loop:	LD	A,(DE)		; Left byte first: subtraction needs that order.
.op:	ADC	A,(HL)
	LD	(HL),A
	INC	HL		; INC and DJNZ keep the carry for ADC and SBC.
	INC	DE
	DJNZ	.loop
	RET

; OPADD and OPSUB add and subtract, refusing the result if it overflows 24
; signed bits. C gets the sign of the value that adds, opposite for subtraction.
OPADD:	LD	A,(VR+2)
	LD	C,A		; C is what the left is added to.
	LD	A,$8E		; Opcode of ADC A,(HL).
	JR	ADDSUB

; OPSUB is OPADD with the right sign turned over.
OPSUB:	LD	A,(VR+2)
	CPL			; Subtracting adds the opposite sign.
	LD	C,A
	LD	A,$9E		; Opcode of SBC A,(HL).

; ADDSUB runs opcode A and checks the sign: only two values of one sign can
; overflow, and they do if the result's sign differs.
ADDSUB:	CALL	BYTEOP
	LD	A,(VL+2)	; Left sign against the other sign.
	XOR	C		; Different signs cannot overflow.
	RET	M
	LD	A,(VL+2)	; Same input signs: compare with the result.
	LD	HL,VR+2
	XOR	(HL)		; Same sign kept: no overflow.
	RET	P
	JP	ERRNG

; SHCNT requires the right value to be a shift count, 0 to 23, as Atom does.
; Returns it in B, with Z if it is 0.
SHCNT:	LD	HL,(VR+1)	; Bits 8 to 23 of the count must be zero.
	LD	A,H
	OR	L
	JP	NZ,ERRNG
	LD	A,(VR)		; Then the low byte must be below 24.
	CP	24
	JP	NC,ERRNG
	LD	B,A		; The caller loops on B.
	OR	A
	RET

; OPSHL shifts left, refusing any step that changes the sign.
OPSHL:	CALL	SHCNT		; Zero count: the value is unchanged.
	JR	Z,COPYV
.loop:	LD	A,(VL+2)	; Keep the sign to compare after shifting.
	LD	C,A
	LD	HL,VL
	CALL	SHL3		; One bit of the left value, in place.
	LD	A,(VL+2)
	XOR	C
	JP	M,ERRNG		; Atom refuses any change of sign in a shift.
	DJNZ	.loop

; COPYV sets VR to VL.
COPYV:	LD	HL,VL		; Then the shared copy to the result.

; COPYR sets VR to the three bytes at HL.
COPYR:	LD	DE,VR
	LD	BC,3
	LDIR
	RET

; OPSHR shifts right arithmetically: the sign copies down.
OPSHR:	CALL	SHCNT		; Zero count: the value is unchanged.
	JR	Z,COPYV
.loop:	LD	HL,VL+2
	SRA	(HL)		; Bit 23 stays, and carry runs on down.
	DEC	HL
	RR	(HL)		; Each byte takes the bit from the one above.
	DEC	HL
	RR	(HL)
	DJNZ	.loop		; One bit per loop.
	JR	COPYV

; SHL3 shifts the three bytes at HL left, with carry the bit out.
SHL3:	OR	A

; RL3 rotates them left through carry instead.
RL3:	RL	(HL)
	INC	HL
	RL	(HL)		; Middle and top bytes in turn.
	INC	HL
	RL	(HL)
	RET

; NEG3 negates the three bytes at HL.
NEG3:	LD	B,3
	OR	A
.loop:	LD	A,0		; LD keeps the borrow across the bytes.
	SBC	A,(HL)		; Subtract each byte from 0, with borrow.
	LD	(HL),A
	INC	HL		; On to the next byte up.
	DJNZ	.loop
	RET

; ABSV turns VL and VR to magnitudes for multiply and divide. LSIGN keeps the
; left sign, XSIGN the two signs' exclusive or. Clears VA and VQ.
ABSV:	LD	A,(VL+2)
	LD	(LSIGN),A	; Kept because VL is about to be negated.
	LD	HL,VR+2
	XOR	(HL)
	LD	(XSIGN),A	; Bit 7 of this byte is the sign of a product.
	LD	A,(LSIGN)
	OR	A		; Negate the left if it was negative.
	LD	HL,VL
	CALL	M,NEG3
	LD	A,(VR+2)
	OR	A		; And the right likewise.
	LD	HL,VR
	CALL	M,NEG3
	LD	HL,0		; VA and VQ are next to each other.
	LD	(VA),HL		; VA and VQ start at zero together.
	LD	(VA+2),HL
	LD	(VA+4),HL
	RET

; OPMUL multiplies magnitudes by shift and add, as Atom does: a carry out of the
; sum, or a multiplicand that cannot double while bits remain, is refused.
OPMUL:	CALL	ABSV
.loop:	LD	A,(VR)		; Bit 0 of the multiplier decides the add.
	RRA			; RRA moves bit 0 into carry.
	JR	NC,.skip
	LD	HL,VA
	LD	DE,VL		; VL has been doubled once per bit so far.
	LD	B,3		; Add VL into the sum, all three bytes.
	OR	A
.add:	LD	A,(DE)		; Carry-free start for a 24-bit add.
	ADC	A,(HL)
	LD	(HL),A
	INC	HL
	INC	DE
	DJNZ	.add		; All three bytes, carrying.
	JP	C,ERRNG		; Carry past bit 23 of the sum.
.skip:	LD	HL,VR+2		; Shift the multiplier right.
	SRL	(HL)
	DEC	HL		; Bit 16 to 8 through carry.
	RR	(HL)
	DEC	HL		; Bit 8 to 0 through carry.
	RR	(HL)
	LD	A,(HL)		; Anything left of the multiplier?
	INC	HL		; Test all three bytes of the multiplier.
	OR	(HL)
	INC	HL
	OR	(HL)
	JR	Z,.done		; Zero: every set bit has been added.
	LD	A,(VL+2)	; The multiplicand must double, and its top
	RLCA			; bit must be clear to do so.
	JP	C,ERRNG
	LD	HL,VL		; One place left for the next multiplier bit.
	CALL	SHL3
	JR	.loop
.done:	LD	HL,VA		; The sum, signed by the operands' signs.
	CALL	COPYR
	LD	A,(XSIGN)	; The product is negative if signs differed.

; SIGNV negates VR if A is negative.
SIGNV:	OR	A
	RET	P
	LD	HL,VR		; Negate the result in place.
	JP	NEG3

; OPDIV gives the quotient, signed by both operands.
OPDIV:	CALL	DIVIDE
	LD	HL,VQ		; Quotient magnitude to the result.
	CALL	COPYR
	LD	A,(XSIGN)	; Signed as the two operands' signs give.
	JR	SIGNV

; OPREM gives the remainder, signed by the dividend.
OPREM:	CALL	DIVIDE
	LD	HL,VA		; Remainder magnitude to the result.
	CALL	COPYR
	LD	A,(LSIGN)	; Signed as the dividend was.
	JR	SIGNV

; DIVIDE divides magnitudes by 24 rounds of restoring division: VQ the quotient,
; VA the remainder. Division by zero is refused.
DIVIDE:	LD	HL,(VR)
	LD	A,H		; Is the divisor zero, in all three bytes?
	OR	L
	LD	HL,VR+2
	OR	(HL)
	JP	Z,ERDIV0
	CALL	ABSV		; Divide magnitudes; signs come afterwards.
	LD	B,24		; One round for each bit of the dividend.
.loop:	PUSH	BC		; The count survives the calls below.
	LD	HL,VL		; The dividend's top bit moves into VA,
	CALL	SHL3
	LD	HL,VA		; Into the bottom of the partial remainder.
	CALL	RL3
	LD	HL,VQ		; and VQ makes room for a new bit.
	CALL	SHL3
	LD	HL,VA		; Trial subtraction into VT.
	LD	DE,VR
	LD	B,3
	LD	IY,VT		; IY walks the trial bytes.
	OR	A
.sub:	LD	A,(HL)
	EX	DE,HL		; The divisor is at DE; swap to subtract it.
	SBC	A,(HL)
	EX	DE,HL
	LD	(IY+0),A
	INC	HL		; Each pointer moves to the next byte up.
	INC	DE
	INC	IY
	DJNZ	.sub		; All three bytes, borrowing.
	JR	C,.next		; Borrow: VA is still less than the divisor.
	LD	HL,VT		; It went: VT is the new remainder.
	LD	DE,VA
	LD	BC,3		; VA takes the trial's three bytes.
	LDIR
	LD	HL,VQ		; And the new quotient bit is 1.
	SET	0,(HL)
.next:	POP	BC		; On to the next dividend bit.
	DJNZ	.loop
	RET
